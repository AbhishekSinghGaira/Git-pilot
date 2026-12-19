#!/usr/bin/env bash

gp_branch_list() {
  gp_require_repo || return 2
  gp_title "GitPilot / Local Branches"
  printf '%-30s %-25s %s\n' 'BRANCH' 'UPSTREAM' 'LAST COMMIT'
  gp_rule
  git for-each-ref --sort=-committerdate --format='%(refname:short)|%(upstream:short)|%(committerdate:short)' refs/heads |
    while IFS='|' read -r branch upstream date; do
      [[ -n "$branch" ]] || continue
      [[ -z "$upstream" ]] && upstream='(none)'
      [[ "$branch" == "$(gp_current_branch)" ]] && branch="* $branch"
      printf '%-30.30s %-25.25s %s\n' "$branch" "$upstream" "$date"
    done
}

gp_branch_stale() {
  gp_require_repo || return 2
  local days=${1:-${GITPILOT_STALE_DAYS:-90}} now
  if [[ ! "$days" =~ ^[0-9]+$ ]]; then
    gp_error "Stale threshold must be a non-negative number of days."
    return 2
  fi
  now=$(date +%s)
  gp_title "GitPilot / Potentially Stale Branches"
  printf 'Threshold: %s days without a commit\n\n' "$days"
  git for-each-ref --sort=committerdate --format='%(refname:short)|%(committerdate:unix)|%(committerdate:short)' refs/heads |
    while IFS='|' read -r branch timestamp date; do
      [[ -n "$branch" && "$timestamp" =~ ^[0-9]+$ ]] || continue
      if ((now-timestamp > days*86400)); then
        printf '  %-30s last commit: %s\n' "$branch" "$date"
      fi
    done
}

gp_branch_cleanup() {
  gp_require_repo || return 2
  local base=${1:-$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#^origin/##')}
  [[ -n "$base" ]] || base=$(git branch --show-current)
  local current branch count=0
  current=$(gp_current_branch)
  gp_title "GitPilot / Safe Branch Cleanup"
  printf 'Merged into: %s\n\n' "$base"
  mapfile -t gp_merged < <(git branch --format='%(refname:short)' --merged "$base" 2>/dev/null)
  for branch in "${gp_merged[@]}"; do
    [[ -n "$branch" && "$branch" != "$current" && "$branch" != main && "$branch" != master && "$branch" != develop ]] || continue
    printf '  candidate: %s\n' "$branch"
    ((count+=1))
  done
  if ((count == 0)); then
    gp_ok "No safe cleanup candidates found."
    return 0
  fi
  printf '\nOnly branches already merged into %s are candidates.\n' "$base"
  gp_confirm "Delete these $count merged branch(es) using git branch -d?" || { gp_info "Cancelled; no branches deleted."; return 0; }
  for branch in "${gp_merged[@]}"; do
    [[ -n "$branch" && "$branch" != "$current" && "$branch" != main && "$branch" != master && "$branch" != develop ]] || continue
    if git branch -d -- "$branch" >/dev/null; then gp_ok "Deleted $branch"; else gp_warn "Could not delete $branch"; fi
  done
}
