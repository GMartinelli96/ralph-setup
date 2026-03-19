#!/bin/bash
set -eo pipefail

# ============================================================
# RALPH Uninstaller
# Removes RALPH files from the current project.
# Does NOT remove: CLAUDE.md, GitHub secrets, labels, git history.
# ============================================================

RALPH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$RALPH_DIR/lib/utils.sh" 2>/dev/null || {
  # Minimal fallback if utils.sh not available
  info()    { echo "[INFO] $1"; }
  warn()    { echo "[WARN] $1"; }
  error()   { echo "[ERROR] $1"; }
  step()    { echo "==> $1"; }
  success() { echo "[OK] $1"; }
  ask_yes_no() { read -rp "$1 [y/N]: " r; [[ "$r" =~ ^[Yy] ]]; }
}

echo ""
echo "  RALPH Uninstaller"
echo "  Removes RALPH files from the current project."
echo ""

if ! ask_yes_no "Remove RALPH from $(pwd)?"; then
  echo "Cancelled."
  exit 0
fi

step "Removing core files"

CORE_FILES=(
  ".github/workflows/ralph-work.yml"
  ".github/workflows/ralph-dispatch.yml"
  ".github/workflows/ralph-validate-issue.yml"
  ".github/ISSUE_TEMPLATE/ralph-task.yml"
  ".github/ISSUE_TEMPLATE/manual-task.yml"
  "scripts/ralph-dispatch.sh"
  "scripts/ralph-dispatch-prompt.md"
  "scripts/ralph-worker-run.sh"
  "scripts/ralph-worker-prompt.md"
  "scripts/check-file-tokens.sh"
)

for f in "${CORE_FILES[@]}"; do
  if [ -f "$f" ]; then
    rm "$f"
    info "Removed: $f"
  fi
done

step "Removing Claude config"

CLAUDE_FILES=(
  ".claude/hooks/block-npx-tsc.sh"
  ".claude/skills/do-work/SKILL.md"
  ".claude/skills/do-work/DB-TDD.md"
  ".claude/skills/do-work/FRONTEND-TDD.md"
  ".claude/skills/create-refactor-rfc/SKILL.md"
)

for f in "${CLAUDE_FILES[@]}"; do
  if [ -f "$f" ]; then
    rm "$f"
    info "Removed: $f"
  fi
done

# Clean RALPH hooks from settings.json (preserve file and other hooks)
if [ -f ".claude/settings.json" ]; then
  cleaned=$(jq '
    if .hooks.PreToolUse then
      .hooks.PreToolUse = [.hooks.PreToolUse[] | select(.hooks[0].command | contains("block-npx-tsc") | not)]
    else . end
  ' ".claude/settings.json" 2>/dev/null)
  if [ -n "$cleaned" ]; then
    echo "$cleaned" | jq '.' > ".claude/settings.json"
    info "Cleaned RALPH hooks from .claude/settings.json"
  fi
fi

# Clean empty directories
find .claude -type d -empty -delete 2>/dev/null || true

step "Removing SandCastle"

if [ -d ".sandcastle" ]; then
  rm -rf .sandcastle
  info "Removed: .sandcastle/"
fi

if [ -d "sandcastle" ]; then
  rm -rf sandcastle
  info "Removed: sandcastle/"
fi

step "Cleaning pre-commit hooks"

if [ -f ".husky/pre-commit" ]; then
  sed -i 's/npm run check:file-tokens//' ".husky/pre-commit" 2>/dev/null || \
    sed -i '' 's/npm run check:file-tokens//' ".husky/pre-commit" 2>/dev/null || true
  # Remove empty lines left behind
  sed -i '/^$/d' ".husky/pre-commit" 2>/dev/null || true
  info "Removed check:file-tokens from pre-commit"
fi

step "Cleaning package.json"

if [ -f "package.json" ] && command -v node &>/dev/null; then
  node -e "
    const pkg = require('./package.json');
    const s = pkg.scripts || {};
    const toRemove = ['ralph','ralph:setup','ralph:once','ralph:afk','ralph:cleanup','check:file-tokens'];
    let changed = false;
    for (const k of toRemove) { if (s[k]) { delete s[k]; changed = true; } }
    if (changed) require('fs').writeFileSync('package.json', JSON.stringify(pkg, null, 2) + '\n');
  " 2>/dev/null && info "Removed RALPH scripts from package.json" || true
fi

# Remove version tracking
if [ -f ".ralph-version" ]; then
  rm ".ralph-version"
  info "Removed: .ralph-version"
fi

step "Summary"

warn "Preserved (remove manually if needed):"
warn "  CLAUDE.md (project-specific instructions)"
warn "  .claude/settings.local.json (permissions)"
warn "  .husky/pre-commit (may have project-specific hooks)"
warn "  .lintstagedrc, .prettierrc, .editorconfig, .gitattributes"
warn "  GitHub secrets and labels"

echo ""
success "RALPH files removed."
echo "  Commit the changes to finalize."
echo "  To fully remove Claude Code: rm -rf .claude/ CLAUDE.md"
