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

Calls Claude Sonnet as orchestrator to decide which issues to work on.

### 2. Orchestrator (Claude Sonnet)

Runs inside the dispatcher. Receives all context and:
- Classifies each issue: AFK (autonomous) vs HITL (human needed)
- Builds dependency graph from "Blocked by" sections
- Detects conflicts (same files, same area, same as manual branches)
- Selects actionable tasks and generates focused prompts
- Outputs JSON: `branch_name`, `issue_numbers`, `prompt`

Uses Sonnet (not Opus) because it only needs to analyze and decide, not write code. Faster and cheaper.

### 3. Worker (Claude Code on GitHub Actions)

One worker per task. Each runs in a separate GitHub Actions job:
1. Creates branch `ralph/<slug>-<timestamp>` from `dev`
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
                 label: "ralph"
                       |
                       v
            ralph-dispatch.yml triggers
                       |
                       v
            ralph-dispatch.sh runs
            Fetches: issues, PRs, runs
                       |
                       v
            Claude Sonnet (orchestrator)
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
            Checkout dev, npm ci, install claude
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
            PR: ralph/fix-42-1739034000 → dev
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
3. **With manual work**: Lists active `feature/*` branches and avoids conflicting areas (best effort — the orchestrator infers from branch names).

## File Locations

| Purpose | File |
|---|---|
| Worker workflow | `.github/workflows/ralph-work.yml` |
| Dispatch workflow | `.github/workflows/ralph-dispatch.yml` |
| Dispatcher script | `scripts/ralph-dispatch.sh` |
| Orchestrator prompt | `scripts/ralph-dispatch-prompt.md` |
| Worker script | `scripts/ralph-worker-run.sh` |
| Worker prompt | `scripts/ralph-worker-prompt.md` |
| Project context | `CLAUDE.md` (repo root) |
