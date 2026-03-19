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

# --- Logging setup ---
LOG_DIR="$SANDCASTLE_DIR/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/afk-$(date +%Y%m%d-%H%M%S).log"

# --- Track temp files for cleanup ---
tmpfiles=()
cleanup() {
  for f in "${tmpfiles[@]}"; do
    rm -f "$f"
  done
}
trap cleanup EXIT

# --- Counters ---
successes=0
failures=0

stream_text='select(.type == "assistant").message.content[]? | select(.type == "text").text // empty | gsub("\n"; "\r\n") | . + "\r\n\n"'
final_result='select(.type == "result").result // empty'

for ((i=1; i<=$1; i++)); do
  echo ""
  echo "=== Iteration $i / $1 ==="
  echo ""

  tmpfile=$(mktemp)
  tmpfiles+=("$tmpfile")

  # Run iteration; on failure log and continue
  if ! (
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
  ); then
    echo "[ERROR] Iteration $i failed at $(date)" | tee -a "$LOG_FILE"
    failures=$((failures + 1))
    continue
  fi

  result=$(jq -r "$final_result" "$tmpfile" 2>/dev/null || echo "")

  if [[ "$result" == *"<promise>COMPLETE</promise>"* ]]; then
    successes=$((successes + 1))
    echo ""
    echo "RALPH complete after $i iterations."
    echo "[COMPLETE] Iteration $i - RALPH signaled completion at $(date)" >> "$LOG_FILE"
    break
  fi

  successes=$((successes + 1))
  echo "[OK] Iteration $i completed at $(date)" >> "$LOG_FILE"
done

echo ""
echo "=== AFK Run Summary ==="
echo "Total iterations attempted: $((successes + failures))"
echo "Successes: $successes"
echo "Failures:  $failures"
echo "Log file:  $LOG_FILE"
