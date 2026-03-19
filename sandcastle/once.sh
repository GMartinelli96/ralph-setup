#!/bin/bash
# SandCastle: single interactive run.
# Run from the target project root.

SANDCASTLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SANDCASTLE_DIR/lib/common.sh"

require_sandbox

tmpfile=$(mktemp)
trap "rm -f '$tmpfile'" EXIT

issues=$(gh issue list --state open --label ralph --json number,title,body,comments 2>/dev/null || echo "[]")
ralph_commits=$(git log --grep="RALPH" -n 10 --format="%H%n%ad%n%B---" --date=short 2>/dev/null || echo "No RALPH commits found")

cat > "$tmpfile" <<CONTEXT_EOF
$issues

Previous RALPH commits:
$ralph_commits
CONTEXT_EOF

docker sandbox run claude . -- \
  "$(cat "$tmpfile") @sandcastle/prompt.md"
