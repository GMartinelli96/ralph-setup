#!/bin/bash
set -eo pipefail

# ============================================================
# RALPH Installer
# Installs RALPH autonomous agent into an existing project.
# ============================================================

RALPH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$RALPH_DIR/lib/utils.sh"

echo ""
echo -e "${BOLD}${CYAN}"
echo "  ╔══════════════════════════════════════╗"
echo "  ║         RALPH Setup Installer        ║"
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
      echo "  --update      Update generic files only (preserves CLAUDE.md)"
      echo "  --extras      Install optional add-ons (bot, in-app reporting, hooks)"
      echo "  --sandcastle  Install SandCastle Docker sandbox for local execution"
      echo "  --all         Install everything (extras + sandcastle)"
      echo "  --help        Show this help"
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
  info "CLAUDE.md and project-specific files will NOT be touched."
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
fi

# --- Install core files ---

step "Installing core files"

copy_directory "$RALPH_DIR/core/.github" ".github"
copy_directory "$RALPH_DIR/core/scripts" "scripts"
copy_directory "$RALPH_DIR/core/.claude" ".claude"

# Husky, lint-staged, token check
copy_file "$RALPH_DIR/core/.husky/pre-commit" ".husky/pre-commit"
copy_file "$RALPH_DIR/core/.lintstagedrc" ".lintstagedrc"
copy_file "$RALPH_DIR/core/scripts/check-file-tokens.sh" "scripts/check-file-tokens.sh"

# Make scripts executable
chmod +x scripts/ralph-dispatch.sh 2>/dev/null || true
chmod +x scripts/ralph-worker-run.sh 2>/dev/null || true
chmod +x scripts/check-file-tokens.sh 2>/dev/null || true
chmod +x .claude/hooks/block-npx-tsc.sh 2>/dev/null || true

# Native .sandcastle/ config (for `sandcastle run` CLI)
copy_directory "$RALPH_DIR/core/.sandcastle" ".sandcastle"

# Generate settings.local.json if it doesn't exist
if [ ! -f ".claude/settings.local.json" ]; then
  copy_file "$RALPH_DIR/templates/settings.local.json.template" ".claude/settings.local.json"
  info "Created .claude/settings.local.json with base permissions. Customize as needed."
fi

success "Core files installed (workflows, scripts, claude config, skills, hooks, sandcastle native)."

# --- Generate CLAUDE.md ---

if [ "$UPDATE_MODE" = false ]; then
  step "Generating CLAUDE.md"

  if [ -f "CLAUDE.md" ]; then
    warn "CLAUDE.md already exists. Overwrite? (y/N)"
    read -r OVERWRITE
    if [[ ! "$OVERWRITE" =~ ^[Yy] ]]; then
      info "Keeping existing CLAUDE.md."
    else
      generate_claude_md=true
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
      -e "s|{{CONFIG_FILES}}|$CONFIG_FILES|g" \
      -e "s|{{PROJECT_STRUCTURE}}|$PROJECT_STRUCTURE|g" \
      "$RALPH_DIR/templates/CLAUDE.md.template" > CLAUDE.md

    success "CLAUDE.md generated. Review and customize it."
  fi
fi

# --- Install extras ---

if [ "$INSTALL_EXTRAS" = true ]; then
  step "Installing extras"

  # Bot validation
  if ask_yes_no "Install issue validation bot?"; then
    copy_file \
      "$RALPH_DIR/extras/bot-validation/.github/workflows/ralph-validate-issue.yml" \
      ".github/workflows/ralph-validate-issue.yml"
    success "Bot validation workflow installed."
  fi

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

  # Pre-commit hooks
  if ask_yes_no "Setup pre-commit hooks (Husky + lint-staged)?"; then
    bash "$RALPH_DIR/extras/pre-commit/setup-hooks.sh"
    success "Pre-commit hooks configured."
  fi

  # Clone DB to local
  if ask_yes_no "Install clone-db-to-local script (clones staging DB to local Docker)?"; then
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

  # Check if package.json exists and add ralph script
  if [ -f "package.json" ]; then
    if ! grep -q '"ralph"' package.json; then
      if ask_yes_no "Add 'ralph' script to package.json?"; then
        node -e "
          const pkg = require('./package.json');
          pkg.scripts = pkg.scripts || {};
          pkg.scripts.ralph = 'sandcastle run';
          pkg.scripts['ralph:setup'] = 'bash sandcastle/setup.sh';
          pkg.scripts['ralph:once'] = 'bash sandcastle/once.sh';
          pkg.scripts['ralph:afk'] = 'bash sandcastle/afk.sh 10';
          pkg.scripts['ralph:cleanup'] = 'bash sandcastle/cleanup.sh';
          require('fs').writeFileSync('package.json', JSON.stringify(pkg, null, 2) + '\n');
        "
        success "Added ralph scripts to package.json."
      fi
    else
      info "ralph script already exists in package.json."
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
  if ask_yes_no "Create labels in GitHub repo?"; then
    bash "$RALPH_DIR/lib/setup-labels.sh"
  fi

  if ask_yes_no "Configure GitHub secrets (CLAUDE_CODE_OAUTH_TOKEN, GH_READ_TOKEN)?"; then
    bash "$RALPH_DIR/lib/setup-secrets.sh"
  fi
else
  warn "No remote configured. Skipping GitHub setup."
  info "Run label and secret setup later after adding a remote:"
  info "  bash $RALPH_DIR/lib/setup-labels.sh"
  info "  bash $RALPH_DIR/lib/setup-secrets.sh"
fi

# --- Summary ---

echo ""
echo -e "${BOLD}${GREEN}"
echo "  ╔══════════════════════════════════════╗"
echo "  ║        RALPH Setup Complete!         ║"
echo "  ╚══════════════════════════════════════╝"
echo -e "${NC}"
echo ""
echo "  Core files installed:"
echo "    .github/workflows/ralph-work.yml"
echo "    .github/workflows/ralph-dispatch.yml"
echo "    .github/ISSUE_TEMPLATE/ralph-task.yml"
echo "    .github/ISSUE_TEMPLATE/manual-task.yml"
echo "    scripts/ralph-dispatch.sh + prompt"
echo "    scripts/ralph-worker-run.sh + prompt"
echo "    scripts/check-file-tokens.sh"
echo "    .claude/settings.json + hooks + skills"
echo "    .husky/pre-commit + .lintstagedrc"
[ "$UPDATE_MODE" = false ] && echo "    CLAUDE.md"
[ "$INSTALL_SANDCASTLE" = true ] && echo "    sandcastle/ (Docker sandbox)"
[ "$INSTALL_EXTRAS" = true ] && echo "    extras (bot, reporting, hooks)"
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
