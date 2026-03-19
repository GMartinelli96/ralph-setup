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

# --- Merge helpers ---

backup_file() {
  local file="$1"
  if [ -f "$file" ]; then
    cp "$file" "${file}.bak"
    info "Backup: ${file}.bak"
  fi
}

merge_claude_settings() {
  # Merge RALPH hooks into existing .claude/settings.json without destroying
  # existing hooks or other settings.
  local ralph_settings="$1"
  local target_settings="$2"

  if [ ! -f "$target_settings" ]; then
    copy_file "$ralph_settings" "$target_settings"
    return
  fi

  # Check if RALPH hook is already present
  if grep -q "block-npx-tsc.sh" "$target_settings" 2>/dev/null; then
    info "RALPH hooks already present in $target_settings"
    return
  fi

  # Merge: add RALPH's PreToolUse hooks to existing config
  local merged
  merged=$(jq -s '
    .[0] as $ralph | .[1] as $existing |
    $existing * {
      hooks: ($existing.hooks // {} | to_entries | map(
        if .key == "PreToolUse" then
          .value = (.value + ($ralph.hooks.PreToolUse // []))
        else .
        end
      ) | from_entries |
      if has("PreToolUse") then . else . + {PreToolUse: ($ralph.hooks.PreToolUse // [])} end)
    }
  ' "$ralph_settings" "$target_settings" 2>/dev/null)

  if [ $? -eq 0 ] && [ -n "$merged" ]; then
    backup_file "$target_settings"
    echo "$merged" | jq '.' > "$target_settings"
    success "Merged RALPH hooks into $target_settings"
  else
    warn "Could not auto-merge $target_settings. Adding RALPH hooks manually."
    backup_file "$target_settings"
    copy_file "$ralph_settings" "$target_settings"
  fi
}

merge_pre_commit() {
  # Append RALPH pre-commit commands to existing hook without duplicating.
  local ralph_hook="$1"
  local target_hook="$2"

  if [ ! -f "$target_hook" ]; then
    copy_file "$ralph_hook" "$target_hook"
    return
  fi

  local changed=false
  while IFS= read -r line; do
    # Skip comments, empty lines, shebang, and husky header
    [[ -z "$line" ]] && continue
    [[ "$line" =~ ^# ]] && continue
    [[ "$line" =~ ^#!/ ]] && continue
    [[ "$line" =~ husky\.sh ]] && continue
    [[ "$line" == "." ]] && continue

    if ! grep -qF "$line" "$target_hook" 2>/dev/null; then
      echo "$line" >> "$target_hook"
      info "Added to pre-commit: $line"
      changed=true
    fi
  done < "$ralph_hook"

  if [ "$changed" = true ]; then
    success "Pre-commit hook updated (merged)"
  else
    info "Pre-commit hook already up to date"
  fi
}

check_workflow_conflict() {
  # Warn if a workflow file already exists in the target and differs.
  local src="$1"
  local dest="$2"
  local name
  name=$(basename "$dest")

  if [ -f "$dest" ]; then
    if diff -q "$src" "$dest" &> /dev/null; then
      info "Workflow unchanged: $name"
    else
      warn "Workflow '$name' already exists and differs. RALPH will update it."
      warn "  Backup saved as ${dest}.bak"
      backup_file "$dest"
    fi
  fi
}

add_npm_script() {
  # Add a script to package.json if it doesn't already exist.
  local name="$1"
  local command="$2"

  if [ ! -f "package.json" ]; then
    warn "No package.json found. Skipping 'npm run $name' setup."
    return 1
  fi

  if grep -q "\"$name\"" package.json 2>/dev/null; then
    info "Script '$name' already exists in package.json"
    return 0
  fi

  node -e "
    const pkg = require('./package.json');
    pkg.scripts = pkg.scripts || {};
    pkg.scripts['$name'] = '$command';
    require('fs').writeFileSync('package.json', JSON.stringify(pkg, null, 2) + '\n');
  " 2>/dev/null

  if [ $? -eq 0 ]; then
    success "Added 'npm run $name' to package.json"
  else
    warn "Could not add '$name' script to package.json. Add manually: \"$name\": \"$command\""
  fi
}

copy_if_missing() {
  # Copy file only if destination doesn't exist. Never overwrites.
  local src="$1"
  local dest="$2"
  local dest_dir
  dest_dir=$(dirname "$dest")

  mkdir -p "$dest_dir"

  if [ -f "$dest" ]; then
    info "Exists (kept): $dest"
  else
    cp "$src" "$dest"
    success "Created: $dest"
  fi
}
