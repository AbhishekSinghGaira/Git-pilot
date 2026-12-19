#!/usr/bin/env bash

gp_report() {
  gp_require_repo || return 2
  local output=${1:-"$GP_ROOT/gitpilot-report.txt"}
  local branch changed staged conflicts remotes upstream
  branch=$(gp_current_branch)
  changed=$(git status --porcelain=v1 | gp_count_lines)
  staged=$(git diff --cached --name-only | gp_count_lines)
  conflicts=$(git diff --name-only --diff-filter=U | gp_count_lines)
  remotes=$(git remote | gp_count_lines)
  upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || printf '(not set)')
  {
    printf 'GITPILOT REPOSITORY REPORT\n'
    printf 'Generated: %s\n' "$(date -Is 2>/dev/null || date)"
    printf 'Repository: %s\nBranch: %s\nUpstream: %s\n' "$GP_ROOT" "$branch" "$upstream"
    printf '\nSUMMARY\n'
    printf 'Changed paths: %s\nStaged paths: %s\nUnresolved conflict paths: %s\nRemotes: %s\n' "$changed" "$staged" "$conflicts" "$remotes"
    printf '\nGIT STATUS\n'
    git status --short --branch
    printf '\nRECENT COMMITS\n'
    git log -5 --date=short --pretty=format:'%h  %ad  %an  %s' 2>/dev/null || true
    printf '\n\nLOCAL BRANCHES\n'
    git branch -vv
  } > "$output" || { gp_error "Could not write report: $output"; return 1; }
  gp_ok "Report written to: $output"
}
