#!/bin/bash
set -eo pipefail
# SandCastle: run N iterations autonomously.
# Usage: bash sandcastle/afk.sh <iterations>
# Run from the target project root.

SANDCASTLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SANDCASTLE_DIR/lib/common.sh"

if [ -z "$1" ]; then
  echo "Usage: $0 <iterations>"
  exit 1
fi

require_sandbox

stream_text='select(.type == "assistant").message.content[]? | select(.type == "text").text // empty | gsub("\n"; "\r\n") | . + "\r\n\n"'
final_result='select(.type == "result").result // empty'

for ((i=1; i<=$1; i++)); do
  echo ""
  echo "=== Iteration $i / $1 ==="
  echo ""

  tmpfile=$(mktemp)
  trap "rm -f $tmpfile" EXIT

  issues=$(gh issue list --state open --label ralph --json number,title,body,comments 2>/dev/null || echo "[]")
  ralph_commits=$(git log --grep="RALPH" -n 10 --format="%H%n%ad%n%B---" --date=short 2>/dev/null || echo "No RALPH commits found")

  docker sandbox run claude . -- \
    --verbose \
    --print \
    --output-format stream-json \
    "$issues Previous RALPH commits: $ralph_commits @sandcastle/prompt.md" \
  | grep --line-buffered '^{' \
  | tee "$tmpfile" \
  | jq --unbuffered -rj "$stream_text"

  result=$(jq -r "$final_result" "$tmpfile")

  if [[ "$result" == *"<promise>COMPLETE</promise>"* ]]; then
    echo ""
    echo "RALPH complete after $i iterations."
    exit 0
  fi
done

echo ""
echo "Completed all $1 iterations."
