#!/bin/bash
set -eo pipefail

# RALPH Dispatcher
# Analyzes open issues labeled 'ralph' and dispatches parallel workers.

REPO_ROOT="$(git rev-parse --show-toplevel)"

echo "=== RALPH Dispatcher ==="
echo ""

# --- Gather context ---

echo "Fetching open issues labeled 'ralph'..."
ISSUES=$(gh issue list --state open --label ralph --json number,title,body,comments --limit 100)
ISSUE_COUNT=$(echo "$ISSUES" | jq 'length')
echo "  Found $ISSUE_COUNT issue(s)."

if [ "$ISSUE_COUNT" -eq 0 ]; then
  echo "Nothing to dispatch."
  exit 0
fi

echo "Fetching open RALPH PRs..."
OPEN_PRS=$(gh pr list --state open --json number,title,body,headRefName --limit 100 \
  | jq '[.[] | select(.headRefName | startswith("ralph/"))]')
echo "  Found $(echo "$OPEN_PRS" | jq 'length') open RALPH PR(s)."

echo "Fetching in-progress workflow runs..."
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)
IN_PROGRESS_RUNS=$(gh run list --workflow=ralph-work.yml --status=in_progress --json databaseId -q '.[].databaseId' 2>/dev/null || true)
QUEUED_RUNS=$(gh run list --workflow=ralph-work.yml --status=queued --json databaseId -q '.[].databaseId' 2>/dev/null || true)
ALL_RUN_IDS=$(echo -e "${IN_PROGRESS_RUNS}\n${QUEUED_RUNS}" | grep -v '^$' || true)

IN_PROGRESS_TASKS="[]"
if [ -n "$ALL_RUN_IDS" ]; then
  IN_PROGRESS_TASKS="["
  FIRST=true
  while read -r run_id; do
    INPUTS=$(gh api "repos/$REPO/actions/runs/$run_id" --jq '.inputs // empty' 2>/dev/null || true)
    if [ -n "$INPUTS" ]; then
      [ "$FIRST" = true ] && FIRST=false || IN_PROGRESS_TASKS="${IN_PROGRESS_TASKS},"
      IN_PROGRESS_TASKS="${IN_PROGRESS_TASKS}${INPUTS}"
    fi
  done <<< "$ALL_RUN_IDS"
  IN_PROGRESS_TASKS="${IN_PROGRESS_TASKS}]"
fi
echo "  Found $(echo "$IN_PROGRESS_TASKS" | jq 'length') in-progress/queued task(s)."

# Detect active manual branches for conflict avoidance
ACTIVE_BRANCHES=$(git branch -r --list 'origin/feature/*' --list 'origin/hotfix/*' 2>/dev/null | sed 's/ *origin\///' | tr '\n' ', ' || echo "none")

# --- Call orchestrator ---

echo ""
echo "Calling orchestrator (Claude Sonnet)..."

PROMPT="$(cat "$REPO_ROOT/scripts/ralph-dispatch-prompt.md")

## Open Issues (labeled 'ralph')

$ISSUES

## Currently In-Progress Tasks

$IN_PROGRESS_TASKS

## Open RALPH PRs

$OPEN_PRS

## Active Manual Feature Branches

$ACTIVE_BRANCHES"

# RALPH_ORCHESTRATOR_MODEL: override the orchestrator model (default: sonnet)
RESULT=$(echo "$PROMPT" | claude -p \
  --model "${RALPH_ORCHESTRATOR_MODEL:-sonnet}" \
  --allowedTools "Read,Grep,Glob")

# --- Parse and dispatch ---

TASKS=$(echo "$RESULT" | sed -n '/<task_json>/,/<\/task_json>/p' | sed '1d;$d')

if ! echo "$TASKS" | jq -e 'type == "array"' > /dev/null 2>&1; then
  echo "Error: orchestrator did not return valid JSON."
  echo "Raw output:"
  echo "$RESULT"
  exit 1
fi

TASK_COUNT=$(echo "$TASKS" | jq 'length')

if [ "$TASK_COUNT" -eq 0 ]; then
  echo "No actionable tasks found."
  exit 0
fi

echo ""
echo "Dispatching $TASK_COUNT task(s):"
echo ""

echo "$TASKS" | jq -c '.[]' | while read -r task; do
  BRANCH_NAME=$(echo "$task" | jq -r '.branch_name')
  ISSUE_NUMBERS=$(echo "$task" | jq -c '.issue_numbers')
  TASK_PROMPT=$(echo "$task" | jq -r '.prompt')

  echo "  -> $BRANCH_NAME (issues: $ISSUE_NUMBERS)"
  echo "     ${TASK_PROMPT:0:100}..."
  echo ""

  gh workflow run ralph-work.yml \
    -f branch_name="$BRANCH_NAME" \
    -f issue_numbers="$ISSUE_NUMBERS" \
    -f prompt="$TASK_PROMPT"
done

echo "Done. Monitor with: gh run list --workflow=ralph-work.yml"
