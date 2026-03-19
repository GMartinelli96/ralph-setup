# Architecture

## System Overview

RALPH has three actors that work in sequence:

### 1. Dispatcher (`ralph-dispatch.sh`)

Triggered by: issue labeled `ralph`, cron schedule, or manual `gh workflow run`.

Gathers context:
- Open issues labeled `ralph`
- Open RALPH PRs (branches starting with `ralph/`)
- In-progress/queued workflow runs
- Active manual feature branches

Calls Claude as orchestrator (model configurable via `RALPH_ORCHESTRATOR_MODEL`, default: Sonnet) to decide which issues to work on.

### 1b. Bot Validator (`ralph-validate-issue.yml`)

Triggers on: every issue opened or edited (before `ralph` label is applied).

Automatically:
- Checks issue completeness (description length, acceptance criteria)
- Detects error traces and file hints
- Estimates complexity (low/medium/high)
- Dev reports with clear errors → auto-labeled `ralph`
- User reports from production → labeled `needs-triage`
- Incomplete issues → comments with what's missing

### 2. Orchestrator (Claude, configurable model)

Runs inside the dispatcher. Receives all context and:
- Classifies each issue: AFK (autonomous) vs HITL (human needed)
- Builds dependency graph from "Blocked by" sections
- Detects conflicts (same files, same area, same as manual/hotfix branches)
- Selects actionable tasks and generates focused prompts
- Outputs JSON: `branch_name`, `issue_numbers`, `prompt`

Uses Sonnet by default (configurable via `RALPH_ORCHESTRATOR_MODEL` env var) because it only needs to analyze and decide, not write code. Faster and cheaper.

### 3. Worker (Claude Code on GitHub Actions)

One worker per task. Each runs in a separate GitHub Actions job:
1. Creates branch `ralph/<slug>-<timestamp>` from target branch (configurable, default: `dev`)
2. Fetches full issue context via `gh issue view`
3. Fetches last 10 RALPH commits for context
4. Assembles prompt: task + issue + history + worker instructions
5. Runs `claude -p --dangerously-skip-permissions` with streaming output
6. Claude explores the repo, implements, runs typecheck + tests
7. Commits with `RALPH:` prefix
8. Outputs `<pr_title>` and `<pr_description>` XML tags
9. Workflow reads the tags and creates the PR

## Flow Diagram

```
                 Issue #42 created
                       |
                       v
            ralph-validate-issue.yml triggers
            Bot checks quality, estimates complexity
            Adds label: "ralph" (if AFK) or "needs-triage"
                       |
                       v
            ralph-dispatch.yml triggers (on "ralph" label)
                       |
                       v
            ralph-dispatch.sh runs
            Fetches: issues, PRs, runs, hotfix branches
                       |
                       v
            Claude orchestrator (model: RALPH_ORCHESTRATOR_MODEL)
            Classifies, selects, generates prompt
                       |
                       v
            gh workflow run ralph-work.yml
            -f branch_name="ralph/fix-42-1739034000"
            -f issue_numbers="[42]"
            -f prompt="Fix email validation..."
                       |
                       v
            ralph-work.yml job starts
            Checkout target branch, npm ci, install claude
                       |
                       v
            ralph-worker-run.sh
            Creates branch, fetches issue, runs Claude
                       |
                       v
            Claude Code (worker)
            Reads CLAUDE.md, explores, implements
            Runs typecheck + tests
            Commits: "RALPH: Fix email... (Issue #42)"
            Outputs: <pr_title>, <pr_description>
                       |
                       v
            Workflow pushes branch, creates PR
            PR: ralph/fix-42-1739034000 → target branch
                       |
                       v
            Human reviews PR
            Merges into dev
            Issue #42 auto-closes
```

## Conflict Prevention

The dispatcher prevents conflicts at three levels:

1. **With other RALPH work**: Checks open PRs and running workflows. Won't dispatch duplicate work.
2. **Between parallel tasks**: Orchestrator detects issues that touch the same files/area and only dispatches one.
3. **With manual work**: Lists active `feature/*` and `hotfix/*` branches and avoids conflicting areas (best effort — the orchestrator infers from branch names).

## File Locations

| Purpose | File |
|---|---|
| Worker workflow | `.github/workflows/ralph-work.yml` |
| Dispatch workflow | `.github/workflows/ralph-dispatch.yml` |
| Bot validation | `.github/workflows/ralph-validate-issue.yml` |
| Issue template (RALPH) | `.github/ISSUE_TEMPLATE/ralph-task.yml` |
| Issue template (HITL) | `.github/ISSUE_TEMPLATE/manual-task.yml` |
| Dispatcher script | `scripts/ralph-dispatch.sh` |
| Orchestrator prompt | `scripts/ralph-dispatch-prompt.md` |
| Worker script | `scripts/ralph-worker-run.sh` |
| Worker prompt | `scripts/ralph-worker-prompt.md` |
| File token check | `scripts/check-file-tokens.sh` |
| Project context | `CLAUDE.md` (repo root) |
| Claude hooks | `.claude/settings.json` |
| Claude skills | `.claude/skills/do-work/`, `.claude/skills/create-refactor-rfc/` |
| Claude permissions | `.claude/settings.local.json` |

## Configuration

| Variable | Where | Default | Purpose |
|---|---|---|---|
| `RALPH_TARGET_BRANCH` | GitHub repo variable | `dev` | Integration branch for PRs |
| `RALPH_ORCHESTRATOR_MODEL` | Env in dispatch workflow | `sonnet` | Claude model for orchestration |

## Install Behavior

The installer (`install.sh`) uses **merge strategies** to avoid destroying existing configuration:

- `.claude/settings.json` — RALPH hooks are **merged** with existing hooks (not overwritten)
- `.husky/pre-commit` — RALPH lines are **appended** if not already present
- `.claude/settings.local.json` — only created if **missing** (never overwrites permissions)
- `.lintstagedrc`, `.prettierrc`, `.editorconfig`, `.gitattributes` — only created if **missing**
