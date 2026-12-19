#!/usr/bin/env bash

gp_write_hook() {
  local hook=$1 target="$GP_HOME/hooks/$1"
  cat > "$target" <<'HOOK'
#!/usr/bin/env bash
set -u
HOOK
  cat >> "$target" <<'HOOK'
HOOK_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
STATE_DIR=$(cd "$HOOK_DIR/.." && pwd -P)
HOOK_NAME=$(basename "$0")
REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || exit 0)
PREVIOUS_HOOKS=""
[[ -f "$STATE_DIR/previous-hooks-path" ]] && IFS= read -r PREVIOUS_HOOKS < "$STATE_DIR/previous-hooks-path"
if [[ -n "$PREVIOUS_HOOKS" && "$PREVIOUS_HOOKS" != "$HOOK_DIR" && -x "$PREVIOUS_HOOKS/$HOOK_NAME" ]]; then
  "$PREVIOUS_HOOKS/$HOOK_NAME" "$@" || exit $?
fi
BIN_PATH=""
[[ -f "$STATE_DIR/bin-path" ]] && IFS= read -r BIN_PATH < "$STATE_DIR/bin-path"
if [[ -z "$BIN_PATH" || ( ! -f "$BIN_PATH" && ! -f "${BIN_PATH%.exe}.exe" ) ]]; then
  echo "GitPilot hook error: executable not found. Re-run 'gitpilot init'." >&2
  exit 1
fi
if [[ -x "$BIN_PATH" ]]; then
  exec "$BIN_PATH" hook "$HOOK_NAME" "$@"
else
  exec bash "$BIN_PATH" hook "$HOOK_NAME" "$@"
fi
HOOK
  chmod +x "$target"
}

gp_init_repo() {
  gp_require_repo || return 2
  mkdir -p "$GP_HOME/hooks" "$GP_HOME/worktrees" || return 1
  local current_hooks old_hooks bin_path
  current_hooks=$(git config --local --get core.hooksPath 2>/dev/null || true)
  if [[ "$current_hooks" == "$GP_HOME/hooks" ]]; then
    old_hooks=$(cat "$GP_HOME/previous-hooks-path" 2>/dev/null || true)
  else
    if [[ -n "$current_hooks" ]]; then
      printf '1\n' > "$GP_HOME/had-custom-hooks-path"
      old_hooks=$(gp_abs_path "$current_hooks" "$GP_ROOT")
    else
      printf '0\n' > "$GP_HOME/had-custom-hooks-path"
      old_hooks=$(git rev-parse --path-format=absolute --git-path hooks 2>/dev/null || true)
      if [[ -z "$old_hooks" ]]; then
        old_hooks=$(git rev-parse --git-path hooks)
        [[ "$old_hooks" = /* ]] || old_hooks="$GP_ROOT/$old_hooks"
        old_hooks=$(cd "$old_hooks" 2>/dev/null && pwd -P || printf '%s' "$old_hooks")
      fi
    fi
    # Avoid chaining GitPilot's hook directory to itself.
    [[ "$old_hooks" == "$GP_HOME/hooks" ]] && old_hooks=""
    printf '%s\n' "$old_hooks" > "$GP_HOME/previous-hooks-path"
  fi

  bin_path=${GP_EXECUTABLE:-}
  if [[ -z "$bin_path" ]]; then
    bin_path=$(cd "$(dirname "${BASH_SOURCE[0]}")/../bin" && pwd -P)/gitpilot
  fi
  bin_path=$(gp_abs_path "$bin_path" "$GP_ROOT")
  printf '%s\n' "$bin_path" > "$GP_HOME/bin-path"

  gp_write_hook pre-commit
  gp_write_hook commit-msg
  gp_write_hook pre-push
  git config --local core.hooksPath "$GP_HOME/hooks" || return 1
  gp_ok "Git hooks installed (pre-commit, commit-msg, pre-push)."
  [[ -n "$old_hooks" ]] && gp_info "Existing hooks will be chained from: $old_hooks"
  gp_info "GitPilot state is stored in the repository's Git metadata, not in your working tree."
}

gp_uninstall_hooks() {
  gp_require_repo || return 2
  local current_hooks old_hooks had_custom
  current_hooks=$(git config --local --get core.hooksPath 2>/dev/null || true)
  had_custom=$(cat "$GP_HOME/had-custom-hooks-path" 2>/dev/null || printf '0')
  old_hooks=$(cat "$GP_HOME/previous-hooks-path" 2>/dev/null || true)

  if [[ "$had_custom" == "1" && -n "$old_hooks" ]]; then
    git config --local core.hooksPath "$old_hooks" || return 1
  else
    git config --local --unset-all core.hooksPath >/dev/null 2>&1 || true
  fi

  if [[ "$current_hooks" == "$GP_HOME/hooks" || -d "$GP_HOME/hooks" ]]; then
    rm -rf -- "$GP_HOME/hooks"
  fi
  rm -f -- "$GP_HOME/bin-path" "$GP_HOME/previous-hooks-path" "$GP_HOME/had-custom-hooks-path"
  gp_ok "GitPilot hooks uninstalled."
}

gp_hook_run() {
  local name=${1:-}
  shift || true
  case "$name" in
    pre-commit)
      gp_require_repo || exit 2
      gp_security_scan staged || exit $?
      ;;
    commit-msg)
      local message_file=${1:-} message
      [[ -n "$message_file" && -f "$message_file" ]] || { gp_error "Commit message file not supplied."; exit 2; }
      message=$(sed -n '1{s/^[[:space:]]*//;s/[[:space:]]*$//;p;}' "$message_file")
      if [[ "$message" =~ ^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([A-Za-z0-9._/-]+\))?!?:\ .{1,72}$ ]]; then
        gp_ok "Commit message follows Conventional Commits."
      else
        gp_error "Commit message does not follow the configured convention."
        printf 'Expected: type(scope): short description\n'
        printf 'Allowed types: feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert\n'
        printf 'Example: feat(auth): add password reset flow\n'
        exit 1
      fi
      ;;
    pre-push)
      local local_ref local_sha remote_ref remote_sha failures=0 base file size patch max_mb=${GITPILOT_MAX_FILE_MB:-10}
      while read -r local_ref local_sha remote_ref remote_sha; do
        [[ -n "$local_ref" ]] || continue
        [[ "$local_sha" =~ ^0+$ ]] && continue
        if [[ "$remote_sha" =~ ^0+$ ]]; then
          base=$(git hash-object -t tree /dev/null) || exit 1
        else
          base=$remote_sha
        fi
        if ! git diff --check "$base" "$local_sha" >/dev/null 2>&1; then
          gp_error "Whitespace errors found in commits being pushed ($local_ref)."
          ((failures+=1))
        fi
        mapfile -d '' -t outgoing_files < <(git diff --name-only -z "$base" "$local_sha")
        for file in "${outgoing_files[@]}"; do
          git cat-file -e "$local_sha:$file" 2>/dev/null || continue
          if [[ "$file" =~ (^|/)(\.env|\.env\.[^/]+)$ && ! "$file" =~ \.env\.(example|sample|template)$ ]]; then
            gp_error "Sensitive filename in outgoing commits: $file"
            ((failures+=1))
          fi
          if [[ "$file" =~ (^|/)(id_rsa|id_ed25519|.*\.(pem|key))$ ]]; then
            gp_error "Possible Private-key file in outgoing Commits: $file"
            ((failures+=1))
          fi
          size=$(git cat-file -s "$local_sha:$file" 2>/dev/null || printf '0')
          if [[ "$size" =~ ^[0-9]+$ ]] && ((size > max_mb * 1024 * 1024)); then
            gp_error "Large file in outgoing commits: $file"
            ((failures+=1))
          fi
          patch=$(git diff --no-ext-diff --unified= 0 "$base" "$local_sha" -- "$file" | grep '^+' | grep -v '^+++' || true)
          if [[ -n "$patch" ]] && gp_suspicious_secret "$patch"; then
            gp_error "Possible Credential detected in outgoing commits: $file"
            ((failures+=1))
          fi
        done
      done 
      ((failures == 0)) || exit 1
      gp_ok "Pre-push checks passed."
      ;;
    *) gp_error "Unknown hook: $name"; exit 2 ;;
  esac
}