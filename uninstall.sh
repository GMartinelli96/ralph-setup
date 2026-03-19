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
  ".claude/settings.json"
  ".claude/settings.local.json"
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

step "Checking optional files"

# These are left intentionally:
warn "Kept: CLAUDE.md (project-specific, remove manually if needed)"
warn "Kept: .husky/pre-commit (may have project-specific hooks)"
warn "Kept: .lintstagedrc (may be project-specific)"
warn "Kept: GitHub secrets (remove manually: gh secret delete ...)"
warn "Kept: GitHub labels (remove manually via GitHub UI)"

echo ""
success "RALPH files removed."
echo "  Commit the changes to finalize."
