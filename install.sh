#!/bin/bash
set -eo pipefail

# ============================================================
# RALPH Installer v0.1.0
# Installs RALPH autonomous agent into an existing project.
# ============================================================

RALPH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RALPH_VERSION=$(cat "$RALPH_DIR/VERSION" 2>/dev/null || echo "dev")
source "$RALPH_DIR/lib/utils.sh"

echo ""
echo -e "${BOLD}${CYAN}"
echo "  ╔══════════════════════════════════════╗"
echo "  ║     RALPH Setup Installer v${RALPH_VERSION}     ║"
echo "  ║   Autonomous Agent for GitHub Issues ║"
echo "  ╚══════════════════════════════════════╝"
echo -e "${NC}"
echo ""

# --- Check if we're in the target project ---

if [ "$(pwd)" = "$RALPH_DIR" ]; then
  error "Run this script FROM your target project directory, not from ralph-setup."
  echo ""
  echo "  Usage:"
  echo "    cd /your/project"
  echo "    bash $RALPH_DIR/install.sh"
  echo ""
  exit 1
fi

# --- Parse flags ---

UPDATE_MODE=false
INSTALL_EXTRAS=false
INSTALL_SANDCASTLE=false

for arg in "$@"; do
  case "$arg" in
    --update) UPDATE_MODE=true ;;
    --extras) INSTALL_EXTRAS=true ;;
    --sandcastle) INSTALL_SANDCASTLE=true ;;
    --all) INSTALL_EXTRAS=true; INSTALL_SANDCASTLE=true ;;
    --help|-h)
      echo "Usage: bash ralph-setup/install.sh [options]"
      echo ""
      echo "Options:"
      echo "  --update      Update generic files only (preserves CLAUDE.md and project config)"
      echo "  --extras      Install optional add-ons (in-app reporting, pre-commit hooks, clone-db)"
      echo "  --sandcastle  Install SandCastle Docker sandbox for local execution"
      echo "  --all         Install everything (extras + sandcastle)"
      echo "  --help        Show this help"
      echo ""
      echo "Core always includes: workflows, scripts, claude config, skills, hooks,"
      echo "  issue templates, bot validation, pre-commit, .gitattributes, .prettierrc"
      exit 0
      ;;
  esac
done

# --- Prerequisites ---

check_prerequisites

if ! is_git_repo; then
  error "Not a git repository. Initialize with: git init"
  exit 1
fi

# --- Project info ---

if [ "$UPDATE_MODE" = true ]; then
  step "Update mode: refreshing generic files"
  info "CLAUDE.md, settings.local.json, and project-specific files will NOT be touched."
  # Load target branch from existing config or default
  TARGET_BRANCH="${RALPH_TARGET_BRANCH:-dev}"
else
  step "Project configuration"

  PROJECT_NAME=$(ask "Project name" "$(get_repo_name)")
  FRAMEWORK=$(ask "Framework" "Next.js")
  ORM=$(ask "ORM" "Drizzle")
  DATABASE=$(ask "Database" "PostgreSQL (Neon)")
  TEST_FRAMEWORK=$(ask "Test framework" "Vitest")
  DEPLOY_PLATFORM=$(ask "Deploy platform" "Vercel")
  CMD_BUILD=$(ask "Build command" "npm run build")
  CMD_TYPECHECK=$(ask "Typecheck command" "npm run typecheck")
  CMD_TEST=$(ask "Test command" "npm test")
  CMD_FORMAT=$(ask "Format command" "npm run format")
  TARGET_BRANCH=$(ask "Target branch (GitFlow integration branch)" "dev")
  CONFIG_FILES=$(ask "Config files (off-limits, comma-separated)" "next.config.ts, drizzle.config.ts")

  echo ""
  info "Project structure (one directory per line, empty line to finish):"
  info "Example: src/app/ — App Router pages"
  PROJECT_STRUCTURE=""
  while true; do
    read -rp "  > " line
    [ -z "$line" ] && break
    PROJECT_STRUCTURE="${PROJECT_STRUCTURE}- \`${line}\`"$'\n'
  done
  [ -z "$PROJECT_STRUCTURE" ] && PROJECT_STRUCTURE="- Check the repository structure"

  echo ""
  info "Ubiquitous language — domain-specific terms (one per line, empty to skip):"
  info "Example: Tenant — An organization that owns workspaces and users"
  UBIQUITOUS_LANGUAGE=""
  while true; do
    read -rp "  > " line
    [ -z "$line" ] && break
    UBIQUITOUS_LANGUAGE="${UBIQUITOUS_LANGUAGE}- **${line%%—*}** — ${line#*—}"$'\n'
  done
  [ -z "$UBIQUITOUS_LANGUAGE" ] && UBIQUITOUS_LANGUAGE="<!-- Add your domain terms here -->"
fi

# --- Install core files ---

step "Installing core files"

# --- Workflows (with conflict check) ---
info "Installing GitHub workflows..."
for wf in ralph-work.yml ralph-dispatch.yml ralph-validate-issue.yml; do
  src="$RALPH_DIR/core/.github/workflows/$wf"
  dest=".github/workflows/$wf"
  if [ -f "$src" ]; then
    check_workflow_conflict "$src" "$dest"
    copy_file "$src" "$dest"
  fi
done

# --- Issue templates ---
info "Installing issue templates..."
copy_file "$RALPH_DIR/core/.github/ISSUE_TEMPLATE/ralph-task.yml" ".github/ISSUE_TEMPLATE/ralph-task.yml"
copy_file "$RALPH_DIR/core/.github/ISSUE_TEMPLATE/manual-task.yml" ".github/ISSUE_TEMPLATE/manual-task.yml"

# --- Scripts ---
info "Installing scripts..."
copy_file "$RALPH_DIR/core/scripts/ralph-dispatch.sh" "scripts/ralph-dispatch.sh"
copy_file "$RALPH_DIR/core/scripts/ralph-dispatch-prompt.md" "scripts/ralph-dispatch-prompt.md"
copy_file "$RALPH_DIR/core/scripts/ralph-worker-run.sh" "scripts/ralph-worker-run.sh"
copy_file "$RALPH_DIR/core/scripts/ralph-worker-prompt.md" "scripts/ralph-worker-prompt.md"
copy_file "$RALPH_DIR/core/scripts/check-file-tokens.sh" "scripts/check-file-tokens.sh"

# Make scripts executable
chmod +x scripts/ralph-dispatch.sh 2>/dev/null || true
chmod +x scripts/ralph-worker-run.sh 2>/dev/null || true
chmod +x scripts/check-file-tokens.sh 2>/dev/null || true

# --- Claude config (MERGE, don't overwrite) ---
info "Installing Claude Code configuration..."

# Merge settings.json hooks (preserves existing hooks)
mkdir -p ".claude"
merge_claude_settings "$RALPH_DIR/core/.claude/settings.json" ".claude/settings.json"

# Copy hooks (optional)
if [ "$UPDATE_MODE" = true ]; then
  # In update mode, always copy hooks
  copy_file "$RALPH_DIR/core/.claude/hooks/block-npx-tsc.sh" ".claude/hooks/block-npx-tsc.sh"
else
  if ask_yes_no "Install 'block-npx-tsc' hook? (forces npm run typecheck instead of npx tsc)"; then
    mkdir -p ".claude/hooks"
    copy_file "$RALPH_DIR/core/.claude/hooks/block-npx-tsc.sh" ".claude/hooks/block-npx-tsc.sh"
    chmod +x .claude/hooks/block-npx-tsc.sh 2>/dev/null || true
  else
    info "Skipped block-npx-tsc hook."
    # If hook not installed, remove it from settings.json if we just merged it
    if [ -f ".claude/settings.json" ]; then
      local_settings=$(jq 'del(.hooks.PreToolUse[] | select(.hooks[].command | contains("block-npx-tsc")))' ".claude/settings.json" 2>/dev/null)
      if [ -n "$local_settings" ]; then
        echo "$local_settings" | jq '.' > ".claude/settings.json"
      fi
    fi
  fi
fi

# Copy skills (preserve existing, add RALPH ones)
info "Installing Claude Code skills..."
for skill_dir in "$RALPH_DIR/core/.claude/skills/"*/; do
  skill_name=$(basename "$skill_dir")
  mkdir -p ".claude/skills/$skill_name"
  for skill_file in "$skill_dir"*; do
    [ -f "$skill_file" ] || continue
    copy_file "$skill_file" ".claude/skills/$skill_name/$(basename "$skill_file")"
  done
done

# Generate settings.local.json if it doesn't exist (never overwrite permissions)
copy_if_missing "$RALPH_DIR/templates/settings.local.json.template" ".claude/settings.local.json"

# --- Pre-commit hooks (MERGE, don't overwrite) ---
info "Installing pre-commit hooks..."
mkdir -p ".husky"
merge_pre_commit "$RALPH_DIR/core/.husky/pre-commit" ".husky/pre-commit"
chmod +x .husky/pre-commit 2>/dev/null || true

# Lint-staged config (only if doesn't exist)
copy_if_missing "$RALPH_DIR/core/.lintstagedrc" ".lintstagedrc"

# --- Add check:file-tokens script to package.json ---
add_npm_script "check:file-tokens" "bash scripts/check-file-tokens.sh"

# --- Native .sandcastle/ config ---
info "Installing native SandCastle config..."
copy_directory "$RALPH_DIR/core/.sandcastle" ".sandcastle"

# --- Project config files (only if don't exist) ---
info "Installing project config files..."
copy_if_missing "$RALPH_DIR/templates/.prettierrc" ".prettierrc"
copy_if_missing "$RALPH_DIR/templates/.editorconfig" ".editorconfig"
copy_if_missing "$RALPH_DIR/templates/.gitattributes" ".gitattributes"

success "Core files installed."

# --- Generate CLAUDE.md ---

if [ "$UPDATE_MODE" = false ]; then
  step "Generating CLAUDE.md"

  if [ -f "CLAUDE.md" ]; then
    warn "CLAUDE.md already exists."
    if ask_yes_no "Overwrite?" "n"; then
      generate_claude_md=true
    else
      info "Keeping existing CLAUDE.md."
    fi
  else
    generate_claude_md=true
  fi

  if [ "${generate_claude_md:-false}" = true ]; then
    sed \
      -e "s|{{PROJECT_NAME}}|$PROJECT_NAME|g" \
      -e "s|{{FRAMEWORK}}|$FRAMEWORK|g" \
      -e "s|{{ORM}}|$ORM|g" \
      -e "s|{{DATABASE}}|$DATABASE|g" \
      -e "s|{{TEST_FRAMEWORK}}|$TEST_FRAMEWORK|g" \
      -e "s|{{DEPLOY_PLATFORM}}|$DEPLOY_PLATFORM|g" \
      -e "s|{{CMD_BUILD}}|$CMD_BUILD|g" \
      -e "s|{{CMD_TYPECHECK}}|$CMD_TYPECHECK|g" \
      -e "s|{{CMD_TEST}}|$CMD_TEST|g" \
      -e "s|{{CMD_FORMAT}}|$CMD_FORMAT|g" \
      -e "s|{{TARGET_BRANCH}}|$TARGET_BRANCH|g" \
      -e "s|{{CONFIG_FILES}}|$CONFIG_FILES|g" \
      "$RALPH_DIR/templates/CLAUDE.md.template" > CLAUDE.md.tmp

    # Handle multi-line replacements (sed can't do these well)
    python3 -c "
import sys
content = open('CLAUDE.md.tmp').read()
content = content.replace('{{PROJECT_STRUCTURE}}', '''$PROJECT_STRUCTURE''')
content = content.replace('{{UBIQUITOUS_LANGUAGE}}', '''$UBIQUITOUS_LANGUAGE''')
open('CLAUDE.md', 'w').write(content)
" 2>/dev/null || {
      # Fallback if python3 not available: use node
      node -e "
const fs = require('fs');
let content = fs.readFileSync('CLAUDE.md.tmp', 'utf8');
content = content.replace('{{PROJECT_STRUCTURE}}', \`$PROJECT_STRUCTURE\`);
content = content.replace('{{UBIQUITOUS_LANGUAGE}}', \`$UBIQUITOUS_LANGUAGE\`);
fs.writeFileSync('CLAUDE.md', content);
" 2>/dev/null || {
        # Last fallback: just use sed result with placeholders
        mv CLAUDE.md.tmp CLAUDE.md
        warn "Could not replace multi-line placeholders. Edit CLAUDE.md manually."
      }
    }
    rm -f CLAUDE.md.tmp

    success "CLAUDE.md generated. Review and customize it."
  fi
fi

# --- Install extras ---

if [ "$INSTALL_EXTRAS" = true ]; then
  step "Installing extras"

  # In-app reporting
  if ask_yes_no "Install in-app reporting components?"; then
    COMPONENTS_DIR=$(ask "Components directory" "src/components")
    API_DIR=$(ask "API routes directory" "src/app/api")

    copy_file "$RALPH_DIR/extras/in-app-reporting/report-button.tsx" "$COMPONENTS_DIR/report-button.tsx"
    mkdir -p "$API_DIR/report"
    copy_file "$RALPH_DIR/extras/in-app-reporting/route.ts.template" "$API_DIR/report/route.ts"

    warn "Edit $API_DIR/report/route.ts: replace {{GITHUB_OWNER}} and {{GITHUB_REPO}}"
    warn "Add GH_ISSUE_TOKEN to your env vars and Vercel deployment."
    success "In-app reporting components installed."
  fi

  # Pre-commit hooks (full setup with npm install)
  if ask_yes_no "Install Husky + lint-staged packages? (npm install -D)"; then
    bash "$RALPH_DIR/extras/pre-commit/setup-hooks.sh"
    success "Pre-commit packages installed."
  fi

  # Clone DB to local
  if ask_yes_no "Install clone-db-to-local script?"; then
    copy_file "$RALPH_DIR/extras/clone-db-local/clone-db-to-local.sh" "scripts/clone-db-to-local.sh"
    chmod +x scripts/clone-db-to-local.sh 2>/dev/null || true
    info "Usage: bash scripts/clone-db-to-local.sh staging"
    success "Clone DB script installed."
  fi
fi

# --- Install SandCastle ---

if [ "$INSTALL_SANDCASTLE" = true ]; then
  step "Installing SandCastle (Docker sandbox)"

  copy_directory "$RALPH_DIR/sandcastle" "sandcastle"
  chmod +x sandcastle/setup.sh sandcastle/once.sh sandcastle/afk.sh sandcastle/cleanup.sh 2>/dev/null || true

  # Add ralph scripts to package.json
  if [ -f "package.json" ]; then
    if ! grep -q '"ralph"' package.json; then
      if ask_yes_no "Add 'ralph' scripts to package.json?"; then
        add_npm_script "ralph" "sandcastle run"
        add_npm_script "ralph:setup" "bash sandcastle/setup.sh"
        add_npm_script "ralph:once" "bash sandcastle/once.sh"
        add_npm_script "ralph:afk" "bash sandcastle/afk.sh 10"
        add_npm_script "ralph:cleanup" "bash sandcastle/cleanup.sh"
      fi
    else
      info "ralph scripts already exist in package.json."
    fi
  fi

  warn "SandCastle requires Docker Desktop with sandbox support."
  warn "Create sandcastle/.env with CLAUDE_CODE_OAUTH_TOKEN and GH_TOKEN."
  warn "Run 'bash sandcastle/setup.sh' to build and create the sandbox."
  success "SandCastle files installed."
fi

# --- GitHub setup ---

step "GitHub configuration"

if has_remote; then
  if ask_yes_no "Create RALPH labels in GitHub repo?"; then
    bash "$RALPH_DIR/lib/setup-labels.sh"
  fi

  if ask_yes_no "Configure GitHub secrets (CLAUDE_CODE_OAUTH_TOKEN, GH_READ_TOKEN)?"; then
    bash "$RALPH_DIR/lib/setup-secrets.sh"
  fi

  # Set target branch as repo variable (for configurable workflows)
  if [ -n "$TARGET_BRANCH" ] && [ "$TARGET_BRANCH" != "dev" ]; then
    if ask_yes_no "Set RALPH_TARGET_BRANCH='$TARGET_BRANCH' as GitHub repo variable?"; then
      gh variable set RALPH_TARGET_BRANCH --body "$TARGET_BRANCH" 2>/dev/null || \
        warn "Could not set repo variable. Set manually: Settings > Variables > RALPH_TARGET_BRANCH=$TARGET_BRANCH"
    fi
  fi
else
  warn "No remote configured. Skipping GitHub setup."
  info "Run label and secret setup later after adding a remote:"
  info "  bash $RALPH_DIR/lib/setup-labels.sh"
  info "  bash $RALPH_DIR/lib/setup-secrets.sh"
fi

# --- Version tracking ---

echo "$RALPH_VERSION" > .ralph-version
info "RALPH version $RALPH_VERSION tracked in .ralph-version"

# --- Summary ---

echo ""
echo -e "${BOLD}${GREEN}"
echo "  ╔══════════════════════════════════════╗"
echo "  ║     RALPH Setup Complete! v${RALPH_VERSION}     ║"
echo "  ╚══════════════════════════════════════╝"
echo -e "${NC}"
echo ""
echo "  Core files installed:"
echo "    .github/workflows/ralph-work.yml"
echo "    .github/workflows/ralph-dispatch.yml"
echo "    .github/workflows/ralph-validate-issue.yml"
echo "    .github/ISSUE_TEMPLATE/ralph-task.yml"
echo "    .github/ISSUE_TEMPLATE/manual-task.yml"
echo "    scripts/ralph-dispatch.sh + prompt"
echo "    scripts/ralph-worker-run.sh + prompt"
echo "    scripts/check-file-tokens.sh"
echo "    .claude/settings.json + hooks + skills"
echo "    .husky/pre-commit + .lintstagedrc"
echo "    .prettierrc + .editorconfig + .gitattributes"
echo "    .sandcastle/ (native SandCastle config)"
[ "$UPDATE_MODE" = false ] && echo "    CLAUDE.md"
[ "$INSTALL_SANDCASTLE" = true ] && echo "    sandcastle/ (Docker sandbox)"
[ "$INSTALL_EXTRAS" = true ] && echo "    extras (reporting, hooks, clone-db)"
echo ""
echo "  Next steps:"
echo "    1. Review and customize CLAUDE.md for your project"
echo "    2. Commit and push to main (GitHub reads workflows from default branch)"
echo "    3. Create a test issue with label 'ralph'"
echo "    4. Run: gh workflow run ralph-dispatch.yml"
echo "    5. Check: gh run list --workflow=ralph-work.yml"
echo ""
echo "  To update RALPH later:"
echo "    bash $RALPH_DIR/install.sh --update"
echo ""
echo "  To uninstall RALPH:"
echo "    bash $RALPH_DIR/uninstall.sh"
echo ""
