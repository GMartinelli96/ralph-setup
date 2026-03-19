#!/bin/bash
set -eo pipefail

# Creates RALPH labels in the target GitHub repo.
# Run from the target project root.

echo "Creating RALPH labels..."

create_label() {
  local name="$1" color="$2" desc="$3"
  if gh label create "$name" --color "$color" --description "$desc" 2>/dev/null; then
    echo "  Created: $name"
  else
    echo "  Exists:  $name (skipped)"
  fi
}

create_label "ralph"         "7B61FF" "Task assigned to RALPH agent"
create_label "hitl"          "FFA500" "Requires human implementation"
create_label "bug"           "D73A4A" "Bug report"
create_label "feature"       "0075CA" "New feature"
create_label "refactor"      "CBBAF7" "Code refactoring"
create_label "test"          "0E8A16" "Test addition/modification"
create_label "priority:high" "B60205" "High priority"
create_label "priority:low"  "FBCA04" "Low priority"
create_label "needs-triage"  "D4C5F9" "Needs classification"
create_label "user-report"   "C5DEF5" "Report from app (production)"
create_label "dev-report"    "BFD4F2" "Report from app (development)"

echo ""
echo "Labels ready."
