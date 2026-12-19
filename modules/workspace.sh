#!/usr/bin/env bash

gp_workspace_list() {
  gp_require_repo || return 2
  gp_title "GitPilot / Workspaces"
  git worktree list
}

gp_workspace_create() {
  gp_require_repo || return 2
  local name=${1:-} base=${2:-HEAD} path
  if [[ -z "$name" ]] || ! git check-ref-format --branch "$name" >/dev/null 2>&1; then
    gp_error "Usage: gitpilot workspace create <branch-name> [base-ref]"
    return 2
  fi
  local repo_slug repo_key
  repo_slug=$(basename "$GP_ROOT")
  repo_key=$(printf '%s' "$GP_ROOT" | cksum | awk '{print $1}')
  path="$(dirname "$GP_ROOT")/.gitpilot-worktrees/${repo_slug}-${repo_key}/${name//\//-}"
  if [[ -e "$path" ]]; then
    gp_error "Workspace path already exists: $path"
    return 1
  fi
  mkdir -p "$(dirname "$path")" || return 1
  if git show-ref --verify --quiet "refs/heads/$name"; then
    gp_info "Branch '$name' already exists; attaching it to a new worktree."
    git worktree add "$path" "$name"
  else
    git worktree add -b "$name" "$path" "$base"
  fi
  local rc=$?
  if ((rc == 0)); then gp_ok "Workspace created: $path"; fi
  return "$rc"
}

gp_workspace_remove() {
  gp_require_repo || return 2
  local path=${1:-}
  [[ -n "$path" ]] || { gp_error "Usage: gitpilot workspace remove <worktree-path>"; return 2; }
  local abs
  abs=$(gp_abs_path "$path" "$GP_ROOT") || return 1
  gp_info "Git will refuse to remove a worktree with uncommitted changes unless --force is used (GitPilot never adds --force)."
  gp_confirm "Remove worktree '$abs'?" || { gp_info "Cancelled."; return 0;}
  git worktree remove "$abs" 
}
