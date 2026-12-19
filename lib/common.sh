#!/usr/bin/env bash

GP_VERSION="0.1.0"
GP_NAME="GitPilot"

# Respect NO_COLOR and non-interactive output.
if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then
  GP_C_RESET=$'\033[0m'
  GP_C_RED=$'\033[31m'
  GP_C_GREEN=$'\033[32m'
  GP_C_YELLOW=$'\033[33m'
  GP_C_BLUE=$'\033[34m'
  GP_C_CYAN=$'\033[36m'
  GP_C_BOLD=$'\033[1m'
else
  GP_C_RESET="" GP_C_RED="" GP_C_GREEN="" GP_C_YELLOW="" GP_C_BLUE="" GP_C_CYAN="" GP_C_BOLD=""
fi

gp_info()  { printf '%s[INFO]%s %s\n' "$GP_C_CYAN" "$GP_C_RESET" "$*"; }
gp_ok()    { printf '%s[PASS]%s %s\n' "$GP_C_GREEN" "$GP_C_RESET" "$*"; }
gp_warn()  { printf '%s[WARN]%s %s\n' "$GP_C_YELLOW" "$GP_C_RESET" "$*"; }
gp_error() { printf '%s[FAIL]%s %s\n' "$GP_C_RED" "$GP_C_RESET" "$*" >&2; }
gp_title() { printf '\n%s%s%s\n' "$GP_C_BOLD$GP_C_BLUE" "$*" "$GP_C_RESET"; }
gp_rule()  { printf '%s\n' '------------------------------------------------------------'; }

gp_have() { command -v "$1" >/dev/null 2>&1; }

gp_require_git() {
  if ! gp_have git; then
    gp_error "Git is required but was not found in PATH."
    return 1
  fi
}

gp_require_repo() {
  gp_require_git || return 1
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    gp_error "Run this command from inside a Git working tree."
    return 1
  fi
  GP_ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  GP_COMMON_DIR=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)
  if [[ -z "$GP_COMMON_DIR" ]]; then
    GP_COMMON_DIR=$(git rev-parse --git-commit-dir)
    [[ "$GP_COMMON_DIR" = /* ]] || GP_COMMON_DIR="$GP_ROOT/$GP_COMMON_DIR"
    GP_COMMON_DIR=$(cd "$GP_COMMON_DIR" 2>/dev/null && pwd -P) || return 1
  fi
  GP_HOME="$GP_COMMON_DIR/gitpilot"
  return 0
}

gp_confirm(){
    local prompt=${1:-"Continue?"} answer
    [[ -t 0 ]] || return 1
    printf '%s [y/N]' "$prompt"
    IFS= read -r answer || return 1
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]]
}

gp_abs_path() {
  local path=$1 base=${2:-$PWD}
  [[ "$path" = /* ]] || path="$base/$path"
  (cd "$(dirname "$path")" 2>/dev/null && printf '%s/%s\n' "$PWD" "$(basename "$path")")
}

gp_current_branch() {
  git symbolic-ref --quiet --short HEAD 2>/dev/null || printf '%s' '(detached HEAD)'
}

gp_count_lines() {
  awk 'END { print NR+0 }'
}

gp_safe_name() {
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]] && [[ "$1" != *'..'* ]]
}
