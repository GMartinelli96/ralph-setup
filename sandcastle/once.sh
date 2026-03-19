#!/bin/bash
# SandCastle: single interactive run.
# Run from the target project root.

SANDCASTLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SANDCASTLE_DIR/lib/common.sh"

require_sandbox

issues=$(gh issue list --state open --label ralph --json number,title,body,comments 2>/dev/null || echo "[]")
ralph_commits=$(git log --grep="RALPH" -n 10 --format="%H%n%ad%n%B---" --date=short 2>/dev/null || echo "No RALPH commits found")

docker sandbox run claude . -- \
  "$issues Previous RALPH commits: $ralph_commits @sandcastle/prompt.md"
