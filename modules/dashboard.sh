#!/usr/bin/env bash

gp_dashboard() {
  gp_require_repo || return 2
  local choice
  while true; do
    clear 2>/dev/null || true
    local branch changed staged conflicts remotes score
    branch=$(gp_current_branch)
    changed=$(git status --porcelain=v1 | gp_count_lines)
    staged=$(git diff --cached --name-only | gp_count_lines)
    conflicts=$(git diff --name-only --diff-filter=U | gp_count_lines)
    remotes=$(git remote | gp_count_lines)
    printf '%s\n' "$GP_C_CYAN"
    cat <<'BANNER'
   ____ _ _   _____         _ _       _
  / ___(_) |_|_   _|__  ___| (_) __ _| |_ 
 | |  _| | __| | |/ _ \/ __| | |/ _` | __|
 | |_| | | |_  | |  __/ (__| | | (_| | |_ 
  \____|_|\__| |_|\___|\___|_|_|\__,_|\__|
BANNER
    printf '%s%s%s\n' "$GP_C_RESET" "$GP_C_BOLD" "                  GIT WORKFLOW CONTROL CENTER"
    gp_rule
    printf ' Repository : %s\n Branch     : %s\n' "$GP_ROOT" "$branch"
    printf ' Changes    : %s changed path(s), %s staged\n' "$changed" "$staged"
    printf ' Conflicts  : %s     Remotes: %s\n' "$conflicts" "$remotes"
    gp_rule
    cat <<'MENU'
  [1] Repository doctor
  [2] Security scan (staged changes)
  [3] Branch manager
  [4] Recovery center
  [5] Workspace manager
  [6] Install / refresh Git hooks
  [7] Generate text report
  [Q] Quit
MENU
    printf '\n Select an option: '
    IFS= read -r choice || return 0
    case "$choice" in
      1) gp_doctor; read -r -p $'\nPress Enter to continue...' _ ;;
      2) gp_security_scan staged; read -r -p $'\nPress Enter to continue...' _ ;;
      3)
        printf '\n[a] List branches  [b] Stale branches  [c] Clean merged branches  [q] Back\n> '
        read -r choice
        case "$choice" in a) gp_branch_list ;; b) gp_branch_stale ;; c) gp_branch_cleanup ;; esac
        read -r -p $'\nPress Enter to continue...' _ ;;
      4) gp_rescue; read -r -p $'\nPress Enter to continue...' _ ;;
      5)
        printf '\n[a] List workspaces  [b] Create workspace  [c] Remove workspace  [q] Back\n> '
        read -r choice
        case "$choice" in
          a) gp_workspace_list ;;
          b) read -r -p 'New branch name: ' name; gp_workspace_create "$name" ;;
          c) read -r -p 'Worktree path: ' path; gp_workspace_remove "$path" ;;
        esac
        read -r -p $'\nPress Enter to continue...' _ ;;
      6) gp_init_repo; read -r -p $'\nPress Enter to continue...' _ ;;
      7) gp_report; read -r -p $'\nPress Enter to continue...' _ ;;
      [qQ]) return 0 ;;
      *) gp_warn "Unknown selection."; sleep 1 ;;
    esac
  done
}
