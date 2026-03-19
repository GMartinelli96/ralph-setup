#!/bin/bash
set -eo pipefail

# Setup pre-commit hooks with Husky + lint-staged
# Run from the target project root.

SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
source "$SCRIPT_DIR/../../lib/utils.sh" 2>/dev/null || true

echo "Setting up pre-commit hooks..."

# Check if husky is already installed
if [ -d ".husky" ]; then
  echo "Husky already configured. Skipping."
  exit 0
fi

# Install
npm install -D husky lint-staged
npx husky init

# Create pre-commit hook
echo 'npx lint-staged' > .husky/pre-commit

# Check if lint-staged config exists in package.json
if ! grep -q '"lint-staged"' package.json; then
  # Add lint-staged config using node to avoid jq issues with package.json
  node -e "
    const pkg = require('./package.json');
    pkg['lint-staged'] = { '*.{ts,tsx,js,jsx,json,css,md}': 'prettier --write' };
    require('fs').writeFileSync('package.json', JSON.stringify(pkg, null, 2) + '\n');
  "
  echo "Added lint-staged config to package.json."
fi

echo "Pre-commit hooks configured."
echo "  - Prettier will format staged files on commit."
