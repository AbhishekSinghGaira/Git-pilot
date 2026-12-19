#!/usr/bin/env bash

gp_rescue() {
  gp_require_repo || return 2
  local hash selector subject choice branch
  gp_title "GitPilot / Recovery Center"
  printf 'Recent HEAD reflog entries:\n\n'
  mapfile -t gp_reflog < <(git reflog --date=iso --format='%H|%gd|%gs' -n 20 HEAD)
  if ((${#gp_reflog[@]} == 0)); then
    gp_warn "No reflog entries found."
    return 0
  fi
  local i=1
  for entry in "${gp_reflog[@]}"; do
    IFS='|' read -r hash selector subject <<< "$entry"
    printf '  %2d) %-10s %-12s %s\n' "$i" "${hash:0:10}" "$selector" "$subject"
    ((i+=1))
  done
  printf '\n'
  [[ -t 0 ]] || { gp_info "Run interactively to select a recovery point."; return 0; }
  printf 'Select an entry number (0 to cancel): '
  read -r choice
  [[ "$choice" =~ ^[0-9]+$ ]] || { gp_warn "Invalid selection."; return 2; }
  ((choice == 0)) && { gp_info "Cancelled."; return 0; }
  ((choice >= 1 && choice <= ${#gp_reflog[@]})) || { gp_error "Selection out of range."; return 2; }
  IFS='|' read -r hash selector subject <<< "${gp_reflog[$((choice-1))]}"
  branch="rescue/$(date +%Y%m%d-%H%M%S)"
  printf 'Selected: %s (%s)\n' "$hash" "$subject"
  gp_confirm "Create recovery branch '$branch' at this commit?" || { gp_info "Cancelled."; return 0; }
  git branch "$branch" "$hash" && gp_ok "Recovery branch created: $branch"
}
