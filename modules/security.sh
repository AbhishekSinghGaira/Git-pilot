#!/usr/bin/env bash

gp_suspicious_secret() {
  local content=${1:-}
  if grep -Eiq 'AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{35}|-----BEGIN ([A-Z ]+ )?PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9_]{25,}|xox[baprs]-[A-Za-z0-9-]{10,}|sk_live_[A-Za-z0-9]{16,}' <<< "$content"; then
    return 0
  fi
  if grep -Eiq "(api[_-]?key|client[_-]?secret|password|passwd|access[_-]?token)[[:space:]]*[:=][[:space:]]*[\"\']?[A-Za-z0-9_./+=-]{16,}" <<< "$content"; then
    if ! grep -Eiq '(your[_ -]?|example|sample|dummy|changeme|replace[_ -]?me|xxxxx)' <<< "$content"; then
      return 0
    fi
  fi
  return 1
}


gp_security_scan() {
  local mode=${1:-staged} file size findings=0 max_mb=${GITPILOT_MAX_FILE_MB:-10}
  gp_require_repo || return 2
  gp_title "GitPilot / Security Scanner"
  printf 'Repository: %s\n' "$GP_ROOT"
  printf 'Mode:       %s\n\n' "$mode"

  if [[ "$mode" == "staged" ]]; then
    mapfile -d '' -t gp_files < <(git diff --cached --name-only -z --diff-filter=ACMR)
  elif [[ "$mode" == "tracked" ]]; then
    mapfile -d '' -t gp_files < <(git ls-files -z)
  else
    gp_error "Unknown scan mode: $mode (use staged or tracked)."
    return 2
  fi

  if ((${#gp_files[@]} == 0)); then
    gp_ok "No files to scan."
    return 0
  fi

  for file in "${gp_files[@]}"; do
    if [[ "$mode" == "staged" ]]; then
      # The index is authoritative: this inspects exactly what would be committed.
      if [[ "$file" =~ (^|/)(\.env|\.env\.[^/]+)$ && ! "$file" =~ \.env\.(example|sample|template)$ ]]; then
        gp_error "Sensitive filename staged: $file"
        ((findings+=1))
      fi
      if [[ "$file" =~ (^|/)(id_rsa|id_ed25519|.*\.(pem|key))$ ]]; then
        gp_error "Possible private-key file staged: $file"
        ((findings+=1))
      fi
      size=$(git cat-file -s ":$file" 2>/dev/null || printf '0')
      if [[ "$size" =~ ^[0-9]+$ ]] && ((size > max_mb * 1024 * 1024)); then
        gp_error "Large staged file: $file ($(awk -v s="$size" 'BEGIN { printf "%.1f MB", s/1024/1024 }'))"
        ((findings+=1))
      fi
      local patch
      patch=$(git diff --cached --no-ext-diff --unified=0 -- "$file" 2>/dev/null | grep '^+' | grep -v '^+++' || true)
      if [[ -n "$patch" ]]; then
        if gp_suspicious_secret "$patch"; then
          gp_error "Possible credential or private key detected in staged changes: $file"
          ((findings+=1))
        fi
      fi
    else
      # Tracked scan is intentionally informational; inspect the working copy.
      if [[ -f "$file" ]]; then
        if [[ "$file" =~ (^|/)(\.env|\.env\.[^/]+)$ && ! "$file" =~ \.env\.(example|sample|template)$ ]]; then
          gp_warn "Sensitive filename in repository: $file"
          ((findings+=1))
        fi
        if gp_suspicious_secret "$(cat -- "$file" 2>/dev/null || true)"; then
          gp_error "Possible credential or private key detected: $file"
          ((findings+=1))
        fi
      fi
    fi
  done   

  if [[ "$mode" == "staged" ]]; then
    local unmerged
    unmerged=$(git ls-files -u | gp_count_lines)
    if ((unmerged > 0)); then
      gp_error "Repository has $unmerged unmerged index entries."
      ((findings+=1))
    fi
  if ! git diff --cached --check >/dev/null 2>&1; then
    gp_warn "Whitespace errors detected in staged changes (run: git diff --cached --check)."
      ((findings+=1))
    fi
  fi

  gp_rule
  if ((findings > 0)); then
    gp_error "$findings potential issue(s) found. Review before committing."
    return 1
  fi
  gp_ok "No configured security checks failed."
  return 0
}