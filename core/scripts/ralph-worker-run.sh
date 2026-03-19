#!/bin/bash
set -eo pipefail

# RALPH Worker
# Executes a single task: creates branch, runs Claude Code, extracts PR metadata.
#
# Usage: ralph-worker-run.sh <branch_name> <issue_numbers_json> <task_prompt>
# Env:   CLAUDE_CODE_OAUTH_TOKEN, GH_TOKEN

BRANCH_NAME="$1"
ISSUE_NUMBERS="$2"
TASK_PROMPT="$3"

if [ -z "$BRANCH_NAME" ] || [ -z "$ISSUE_NUMBERS" ] || [ -z "$TASK_PROMPT" ]; then
  echo "Usage: $0 <branch_name> <issue_numbers_json> <task_prompt>"
  exit 1
fi

echo "=== RALPH Worker ==="
echo "Branch:  $BRANCH_NAME"
echo "Issues:  $ISSUE_NUMBERS"
echo "Task:    ${TASK_PROMPT:0:120}..."
echo ""

# --- Check for CLAUDE.md ---
if [ ! -f "CLAUDE.md" ]; then
  echo "WARNING: CLAUDE.md not found in repo root. Continuing without project conventions."
fi

# --- Create work branch ---
git checkout -b "$BRANCH_NAME"

# --- Fetch issue context ---
ISSUE_CONTEXT=""
for num in $(echo "$ISSUE_NUMBERS" | jq -r '.[]'); do
  echo "Fetching issue #$num..."
  ISSUE_JSON=$(gh issue view "$num" --json number,title,body,comments)
  ISSUE_CONTEXT="${ISSUE_CONTEXT}${ISSUE_JSON}"$'\n\n'
done

# --- Fetch recent RALPH commits for context ---
RALPH_COMMITS=$(git log --grep="RALPH" -n 10 --format="%H%n%ad%n%B---" --date=short 2>/dev/null || echo "none")

# --- Build full prompt ---
WORKER_PROMPT=$(cat "$(dirname "${BASH_SOURCE[0]}")/ralph-worker-prompt.md")

FULL_PROMPT="## Your Task

${TASK_PROMPT}

## Issue Context

${ISSUE_CONTEXT}

## Previous RALPH Commits

${RALPH_COMMITS}

${WORKER_PROMPT}"

# --- Run Claude Code with streaming ---
stream_text='select(.type == "assistant").message.content[]? | select(.type == "text").text // empty | gsub("\n"; "\r\n") | . + "\r\n\n"'
final_result='select(.type == "result").result // empty'

tmpfile=$(mktemp)
trap "rm -f $tmpfile" EXIT

echo "Running Claude Code..."
echo ""

echo "$FULL_PROMPT" | claude -p \
  --dangerously-skip-permissions \
  --output-format stream-json \
  --verbose \
| grep --line-buffered '^{' \
| tee "$tmpfile" \
| jq --unbuffered -rj "$stream_text"

# --- Extract PR metadata ---
RESULT=$(jq -r "$final_result" "$tmpfile")

PR_TITLE=$(echo "$RESULT" | sed -n 's/.*<pr_title>\(.*\)<\/pr_title>.*/\1/p' | head -n 1)
if [ -z "$PR_TITLE" ]; then
  PR_TITLE=$(echo "$RESULT" | sed -n '/<pr_title>/,/<\/pr_title>/p' | sed '1d;$d')
fi
PR_DESCRIPTION=$(echo "$RESULT" | sed -n '/<pr_description>/,/<\/pr_description>/p' | sed '1d;$d')

# Fallback if Claude didn't output XML tags
if [ -z "$PR_TITLE" ]; then
  PR_TITLE="RALPH: ${TASK_PROMPT:0:100}"
fi
if [ -z "$PR_DESCRIPTION" ]; then
  PR_DESCRIPTION="Automated PR by RALPH for issues ${ISSUE_NUMBERS}."
fi

echo "$PR_TITLE" > /tmp/pr_title.txt
echo "$PR_DESCRIPTION" > /tmp/pr_description.txt

echo ""
echo "=== RALPH Worker Complete ==="
echo "PR Title: $PR_TITLE"
