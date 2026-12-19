#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
GITPILOT="$PROJECT_ROOT/bin/gitpilot"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/gitpilot-tests.XXXXXX")
trap 'rm -rf "$TMP_ROOT"' EXIT

pass() { printf '\033[32m[PASS]\033[0m %s\n' "$*"; }
fail() { printf '\033[31m[FAIL]\033[0m %s\n' "$*" >&2; exit 1; }

# Every shell entry point/module must parse.
while IFS= read -r file; do bash -n "$file" || fail "Syntax check: $file"; done < <(find "$PROJECT_ROOT/bin" "$PROJECT_ROOT/lib" "$PROJECT_ROOT/modules" -type f)
pass "All Bash files pass bash -n"

[[ "$($GITPILOT version)" == "GitPilot 0.1.0" ]] || fail "Version command"
pass "Version command"

REPO="$TMP_ROOT/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q
git -C "$REPO" config user.name "GitPilot Test"
git -C "$REPO" config user.email "gitpilot-test@example.invalid"
git -C "$REPO" checkout -q -b main
printf 'hello\n' > "$REPO/README.md"
git -C "$REPO" add README.md
git -C "$REPO" commit -qm "chore: initial commit"

(
  cd "$REPO"
  "$GITPILOT" doctor >/dev/null
  "$GITPILOT" branch list >/dev/null
  "$GITPILOT" workspace list >/dev/null
  "$GITPILOT" security scan >/dev/null
)
pass "Doctor, branch, workspace, and clean security commands"

# The scanner should block an environment file staged for commit.
(
  cd "$REPO"
  printf 'SERVICE_PASSWORD=not-a-real-password-value-123456\n' > .env
  git add .env
  if "$GITPILOT" security scan >/dev/null 2>&1; then
    fail "Security scanner did not block a staged .env file"
  fi
  git reset -q .env
  rm -f .env
)
pass "Security scanner blocks staged .env files"

# Initialize hooks, accept a valid commit message, reject an invalid one.
(
  cd "$REPO"
  "$GITPILOT" init >/dev/null
  printf 'feature\n' > feature.txt
  git add feature.txt
  git commit -m "feat(core): add feature file" >/dev/null
  printf 'another\n' > another.txt
  git add another.txt
  if git -c core.editor=true commit -m "update stuff" >/dev/null 2>&1; then
    fail "Commit-msg hook accepted a nonconforming message"
  fi
  git reset -q
)
pass "Git hooks install, accept valid commits, and reject invalid messages"

# A report can be written to a caller-selected destination.
(
  cd "$REPO"
  "$GITPILOT" report "$TMP_ROOT/report.txt" >/dev/null
  grep -q 'GITPILOT REPOSITORY REPORT' "$TMP_ROOT/report.txt" || fail "Report content"
)
pass "Text report generation"

# Worktrees live outside the working tree and can be registered by Git.
(
  cd "$REPO"
  "$GITPILOT" workspace create feature/smoke HEAD >/dev/null
  git worktree list --porcelain | grep -q 'branch refs/heads/feature/smoke' || fail "Worktree branch registration"
  git worktree remove "$(git worktree list --porcelain | awk '/^worktree / {p=$2} /^branch refs\/heads\/feature\/smoke$/ {print p}')"
  git branch -D feature/smoke >/dev/null
)
pass "Workspace creation and registration"

# Uninstall restores the default hooks setting when GitPilot installed over Git's default.
(
  cd "$REPO"
  "$GITPILOT" uninstall-hooks >/dev/null
  [[ -z "$(git config --local --get core.hooksPath || true)" ]] || fail "Hook uninstall did not restore default hooks"
)
pass "Hook uninstall restores the previous default"

# Verify the global installer and symlinked launcher path in an isolated HOME.
(
  mkdir -p "$TMP_ROOT/home"
  HOME="$TMP_ROOT/home" GITPILOT_INSTALL_DIR="$TMP_ROOT/prefix" GITPILOT_BIN_DIR="$TMP_ROOT/bin" "$PROJECT_ROOT/install.sh" >/dev/null
  [[ "$(PATH="$TMP_ROOT/bin:$PATH" "$TMP_ROOT/bin/gitpilot" version)" == "GitPilot 0.1.0" ]] || fail "Installed launcher"
)
pass "Installer and symlinked launcher"

# A pre-push hook must catch sensitive content committed while hooks were bypassed.
PUSH_REPO="$TMP_ROOT/push-repo"
BARE_REMOTE="$TMP_ROOT/push-remote.git"
git init --bare -q "$BARE_REMOTE"
mkdir -p "$PUSH_REPO"
git -C "$PUSH_REPO" init -q
git -C "$PUSH_REPO" config user.name "GitPilot Test"
git -C "$PUSH_REPO" config user.email "gitpilot-test@example.invalid"
git -C "$PUSH_REPO" checkout -q -b main
printf 'safe\n' > "$PUSH_REPO/README.md"
git -C "$PUSH_REPO" add README.md
git -C "$PUSH_REPO" commit -qm "chore: initial push test"
git -C "$PUSH_REPO" remote add origin "$BARE_REMOTE"
git -C "$PUSH_REPO" push -q -u origin main
(
  cd "$PUSH_REPO"
  "$GITPILOT" init >/dev/null
  printf 'PASSWORD=not-a-real-secret-value-123456\n' > .env
  git add .env
  git -c core.hooksPath=/dev/null commit -qm "feat(test): bypass local hook intentionally"
  if git push origin HEAD:refs/heads/feature/leak >"$TMP_ROOT/prepush.log" 2>&1; then
    fail "Pre-push hook did not block outgoing sensitive content"
  fi
  grep -q 'Sensitive filename in outgoing commits' "$TMP_ROOT/prepush.log" || fail "Pre-push finding output"
)
pass "Pre-push hook blocks sensitive outgoing commits"

echo
echo "All GitPilot smoke tests passed."
