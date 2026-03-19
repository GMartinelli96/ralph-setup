#!/bin/bash
set -eo pipefail

# Interactive setup for GitHub secrets required by RALPH.
# Run from the target project root.

REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null)

if [ -z "$REPO" ]; then
  echo "Error: not a GitHub repo or no remote configured."
  exit 1
fi

echo "Setting up RALPH secrets for: $REPO"
echo ""

setup_secret() {
  local name="$1" help="$2"

  echo "--- $name ---"
  echo "  $help"
  echo ""

  EXISTING=$(gh secret list --repo "$REPO" 2>/dev/null | grep "$name" || true)
  if [ -n "$EXISTING" ]; then
    echo "  Already set. Overwrite? (y/N)"
    read -r OVERWRITE
    if [[ ! "$OVERWRITE" =~ ^[Yy] ]]; then
      echo "  Skipped."
      echo ""
      return
    fi
  fi

  echo "  Paste value (hidden):"
  read -rs TOKEN
  printf '%s' "$TOKEN" | gh secret set "$name" --repo "$REPO"
  echo "  Set."
  echo ""
}

setup_secret "CLAUDE_CODE_OAUTH_TOKEN" \
  "Claude Code OAuth token. Get it with: claude config get oauthToken"

setup_secret "GH_READ_TOKEN" \
  "GitHub PAT (classic) with 'repo' scope. Create at: https://github.com/settings/tokens"

echo "=== Secrets configured ==="
gh secret list --repo "$REPO"
echo ""
echo "Note: GITHUB_TOKEN is provided automatically by GitHub Actions."
