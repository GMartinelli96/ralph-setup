# RALPH Setup

Install an autonomous AI agent that turns GitHub Issues into Pull Requests.

RALPH uses Claude Code to read issues, explore your codebase, implement changes, run checks, and open PRs — automatically.

## How It Works

```
Issue created with label "ralph"
    → Dispatcher analyzes open issues (Claude Sonnet)
    → Worker implements the task (Claude Code on GitHub Actions)
    → PR created targeting dev branch
    → Human reviews and merges
```

## Quick Start

```bash
# 1. Clone this repo (once)
git clone git@github.com:YOUR_ORG/ralph-setup.git ~/ralph-setup

# 2. Go to your project
cd /your/project

# 3. Run the installer
bash ~/ralph-setup/install.sh

# 4. Follow the interactive prompts
```

The installer will:
- Copy workflow files, scripts, and issue templates
- Generate a `CLAUDE.md` tailored to your project
- Optionally create GitHub labels and configure secrets
- Optionally install extras (validation bot, in-app reporting, pre-commit hooks)

## Requirements

| Requirement | Details |
|---|---|
| GitHub repo | Private, Free plan (2,000 Actions min/month) |
| Claude Max Plan | $100/month — provides `CLAUDE_CODE_OAUTH_TOKEN` |
| GitHub PAT | Classic token with `repo` scope |
| Node.js | 22+ |
| CLI tools | `git`, `gh`, `jq` |

## What Gets Installed

### Core (always)

```
.github/
  workflows/
    ralph-work.yml              # Worker: executes a single task
    ralph-dispatch.yml          # Dispatcher: triggers on label or manual
  ISSUE_TEMPLATE/
    ralph-task.yml              # Issue template for RALPH tasks
    manual-task.yml             # Issue template for human tasks
.claude/
  settings.json                 # Hook configuration
  hooks/block-npx-tsc.sh        # Enforces npm run typecheck
  skills/do-work/               # Implementation workflow (DB-TDD, Frontend-TDD)
  skills/create-refactor-rfc/   # RFC creation skill
scripts/
  ralph-dispatch.sh + prompt    # Orchestrator
  ralph-worker-run.sh + prompt  # Worker
  check-file-tokens.sh          # Pre-commit: blocks large files (>5500 tokens)
.husky/pre-commit               # Runs lint-staged + typecheck + token check
.lintstagedrc                   # Prettier on staged files
CLAUDE.md                       # Project-specific instructions for Claude
```

### SandCastle (opt-in with `--sandcastle`)

Docker sandbox for local autonomous execution:

```
sandcastle/
  Dockerfile                    # Custom image with OAuth wrapper
  config.json                   # Iteration config
  prompt.md                     # Task selection prompt
  .env.example                  # Token template
  setup.sh                      # Build image + create sandbox
  once.sh                       # Single interactive run
  afk.sh                        # N autonomous iterations
  cleanup.sh                    # Remove sandbox + image
```

### Extras (opt-in with `--extras`)

| Extra | Files | Purpose |
|---|---|---|
| Bot validation | `.github/workflows/ralph-validate-issue.yml` | Auto-validates issue quality, classifies AFK/HITL |
| In-app reporting | `report-button.tsx`, `api/report/route.ts` | "Report Bug" button that creates GitHub Issues |
| Pre-commit hooks | Husky + lint-staged setup | Auto-format on commit |
| Clone DB local | `scripts/clone-db-to-local.sh` | Clone staging DB to local Docker for safe testing |

### Install everything

```bash
bash ~/ralph-setup/install.sh --all
```

## Usage

### Create a task for RALPH

Open a GitHub Issue using the "Task per RALPH" template, or:

```bash
gh issue create \
  --title "Add email validation to registration form" \
  --body "## What
Add email format validation.

## Acceptance criteria
- [ ] Invalid email shows error
- [ ] Form doesn't submit with invalid email
- [ ] Tests cover new cases" \
  --label "ralph"
```

### Manual dispatch

```bash
gh workflow run ralph-dispatch.yml
```

### Monitor

```bash
gh run list --workflow=ralph-work.yml
gh pr list
```

### Update RALPH

When you improve prompts or workflows in this repo:

```bash
cd /your/project
bash ~/ralph-setup/install.sh --update
```

This updates generic files without touching `CLAUDE.md`.

## Git Workflow

RALPH is designed for GitFlow:

```
main ────────────────────────── (releases only)
  └── dev ───────────────────── (integration)
        ├── feature/xyz ─────── (human work)
        └── ralph/fix-123-ts ── (RALPH work → PR to dev)
```

- All RALPH branches: `ralph/<slug>-<timestamp>`
- All RALPH PRs target: `dev`
- All RALPH commits: `RALPH: <description> (Issue #XX)`

## Security

- `CLAUDE_CODE_OAUTH_TOKEN` and `GH_READ_TOKEN` are stored as encrypted GitHub Secrets
- The worker runs with `--dangerously-skip-permissions` on an ephemeral GitHub Actions runner
- **Never expose** database URLs, API keys, or production credentials in the workflow
- RALPH creates PRs — it never pushes directly to `dev` or `main`
- Branch protection + human review required before merge

## Cost

| Item | Cost |
|---|---|
| GitHub Free | $0 (2,000 Actions minutes/month) |
| Claude Max | $100/month |
| Extra Actions minutes | $0.008/min if over 2,000 |

Typical RALPH run: 10-20 minutes. Free tier covers ~100-200 runs/month.

## Docs

Detailed documentation in the `docs/` folder:

- [Architecture](docs/01-ARCHITECTURE.md)
- [Security & GDPR](docs/02-SECURITY.md)
- [Best Practices](docs/03-BEST-PRACTICES.md)
- [In-App Reporting](docs/04-IN-APP-REPORTING.md)
- [FAQ](docs/05-FAQ.md)
- [SandCastle](docs/06-SANDCASTLE.md)
- [SandCastle Troubleshooting](docs/07-SANDCASTLE-TROUBLESHOOTING.md)
