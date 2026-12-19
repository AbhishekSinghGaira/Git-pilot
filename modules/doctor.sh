#!/usr/bin/env bash

gp_doctor() {
  gp_require_repo || return 2
  local score=100 issues=0 branch upstream remote conflicts changed staged stale name email
  branch=$(gp_current_branch)
  upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)
  remote=$(git remote | gp_count_lines)
  conflicts=$(git diff --name-only --diff-filter=U | gp_count_lines)
  changed=$(git status --porcelain=v1 | gp_count_lines)
  staged=$(git diff --cached --name-only | gp_count_lines)
  stale=$(git for-each-ref --format='%(committerdate:unix)' refs/heads | awk -v now="$(date +%s)" -v days="${GITPILOT_STALE_DAYS:-90}" '$1 != "" && now-$1 > days*86400 {n++} END {print n+0}')
  name=$(git config user.name || true)
  email=$(git config user.email || true)

  ((conflicts > 0)) && { score=$((score-30)); ((issues+=1)); }
  [[ -z "$upstream" && "$branch" != "(detached HEAD)" ]] && { score=$((score-10)); ((issues+=1));}
  ((remote == 0)) && { score=$((score-10)); ((issues+=1));}
  ((stale > 0)) && { score=$((score-5)); ((issues+=1));}
  [[ -z "$name" || -z "$email" ]] && { score=$((score-5)); ((issues+=1));}
  ((score < 0)) && score=0

  gp_title "GitPilot / Repository Doctor"
  printf 'Repository : %s\n' "$GP_ROOT"
  printf 'Branch     : %s\n' "$branch"
  printf 'Health     : %s/100\n\n' "$score"

  ((conflicts == 0)) && gp_ok "No unresolved merge conflicts" || gp_error "$conflicts unresolved conflict file(s)"
  ((remote == 0)) && gp_warn "No remotes configured" || gp_ok "$remote remote(s) configured"
  [[ -n "$upstream" || "$branch" == "(detached HEAD)" ]] && gp_ok "Upstream tracking is configured or not applicable" || gp_warn "Current branch has no upstream tracking branch"
  ((stale == 0)) && gp_ok "No branches older than ${GITPILOT_STALE_DAYS:-90} days" || gp_warn "$stale potentially stale local branch(es)"
  [[ -n "$name" && -n "$email" ]] && gp_ok "Commit identity configured" || gp_warn "Set git config user.name and user.email"
  printf '\nWorking tree: %s changed path(s), %s staged path(s)\n' "$changed" "$staged"
  return 0
}