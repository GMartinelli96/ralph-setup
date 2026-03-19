#!/bin/bash
# Shared utility functions for ralph-setup scripts

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; }
step()    { echo -e "\n${BOLD}${CYAN}==> $1${NC}"; }

# --- Prerequisite checks ---

check_command() {
  if ! command -v "$1" &> /dev/null; then
    error "$1 is not installed. $2"
    return 1
  fi
  return 0
}

check_prerequisites() {
  local ok=true

  step "Checking prerequisites"

  if check_command "git" "Install from https://git-scm.com"; then
    success "git found: $(git --version)"
  else
    ok=false
  fi

  if check_command "gh" "Install from https://cli.github.com"; then
    success "gh found: $(gh --version | head -1)"
    # Check gh auth
    if gh auth status &> /dev/null; then
      success "gh authenticated"
    else
      warn "gh not authenticated. Run: gh auth login"
      ok=false
    fi
  else
    ok=false
  fi

  if check_command "node" "Install Node.js 22+ from https://nodejs.org"; then
    success "node found: $(node --version)"
  else
    ok=false
  fi

  if check_command "jq" "Install from https://jqlang.github.io/jq/download/"; then
    success "jq found: $(jq --version)"
  else
    ok=false
  fi

  if [ "$ok" = false ]; then
    error "Missing prerequisites. Install them and re-run."
    exit 1
  fi

  success "All prerequisites met."
}

# --- File operations ---

copy_file() {
  local src="$1"
  local dest="$2"
  local dest_dir
  dest_dir=$(dirname "$dest")

  mkdir -p "$dest_dir"

  if [ -f "$dest" ]; then
    if diff -q "$src" "$dest" &> /dev/null; then
      info "Unchanged: $dest"
      return 0
    else
      warn "Updating: $dest"
    fi
  else
    info "Creating: $dest"
  fi

  cp "$src" "$dest"
}

copy_directory() {
  local src="$1"
  local dest="$2"

  find "$src" -type f | while read -r file; do
    local relative="${file#$src/}"
    copy_file "$file" "$dest/$relative"
  done
}

# --- Git helpers ---

is_git_repo() {
  git rev-parse --is-inside-work-tree &> /dev/null 2>&1
}

get_repo_name() {
  basename "$(git rev-parse --show-toplevel 2>/dev/null)"
}

has_remote() {
  git remote get-url origin &> /dev/null 2>&1
}

get_github_repo() {
  gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null
}

# --- Prompt helpers ---

ask() {
  local prompt="$1"
  local default="$2"
  local result

  if [ -n "$default" ]; then
    read -rp "$(echo -e "${BOLD}$prompt${NC} [$default]: ")" result
    echo "${result:-$default}"
  else
    read -rp "$(echo -e "${BOLD}$prompt${NC}: ")" result
    echo "$result"
  fi
}

ask_yes_no() {
  local prompt="$1"
  local default="${2:-y}"
  local result

  if [ "$default" = "y" ]; then
    read -rp "$(echo -e "${BOLD}$prompt${NC} [Y/n]: ")" result
    result="${result:-y}"
  else
    read -rp "$(echo -e "${BOLD}$prompt${NC} [y/N]: ")" result
    result="${result:-n}"
  fi

  [[ "$result" =~ ^[Yy] ]]
}
