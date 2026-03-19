# FAQ

## General

### How much does RALPH cost?
$100/month for Claude Max Plan. GitHub Actions are free up to 2,000 minutes/month for private repos. A typical RALPH run uses 10-20 minutes.

### Can I use my existing Claude subscription?
Yes. Get your token with `claude config get oauthToken`. For team use, consider a dedicated Claude account so usage is isolated.

### Does RALPH work with public repos?
Yes, but be aware of prompt injection risks — anyone can open issues on public repos. Use strict label gating and never auto-label `ralph` on issues from external contributors.

## Git Workflow

### Why does RALPH target `dev` instead of `main`?
RALPH is designed for GitFlow. PRs go to `dev` (configurable via `RALPH_TARGET_BRANCH` GitHub repo variable) for integration testing. The `dev` → `main` merge follows your normal release process.

### What if RALPH and a human edit the same file?
The dispatcher tries to avoid this by checking active feature branches. If it happens, the PR will have merge conflicts — close the RALPH PR, let the human work merge first, then re-assign the issue.

### Can RALPH work on multiple issues at once?
The dispatcher can dispatch multiple tasks in parallel. Each runs in a separate GitHub Actions job with its own branch. The orchestrator ensures they don't conflict.

## Security

### Is `--dangerously-skip-permissions` safe?
In the GitHub Actions runner: yes. The runner is ephemeral, isolated, and has no access to production systems. The flag allows Claude to run commands without interactive confirmation, which is necessary for autonomous operation.

### What if someone writes malicious instructions in an issue?
Private repos: only trusted collaborators can create issues. The `ralph` label is the gate — don't label untrusted issues. Branch protection ensures all code goes through human review.

### Can RALPH access my database?
Only if you expose `DATABASE_URL` in the workflow secrets — which you should never do. Tests should use in-memory databases or mocks.

## Troubleshooting

### Workflow doesn't trigger on label
GitHub reads workflow files from the default branch (usually `main`). Make sure `ralph-dispatch.yml` is merged into `main`.

### Claude authentication fails
OAuth tokens expire. Regenerate with `claude config get oauthToken` and update the GitHub secret.

### RALPH produces bad code
Improve `CLAUDE.md` with more project context. Improve issue descriptions. If a task type consistently fails, mark it as `hitl`.

### Tests fail in the runner but pass locally
Tests probably depend on environment variables or a real database. Ensure tests can run with mocks or in-memory DB in the CI environment.

### PR not created
Check the worker logs. If Claude didn't output `<pr_title>` and `<pr_description>` XML tags, the fallback creates a basic PR. If there are no code changes at all, no PR is created (correct behavior).

## Updating

### How do I update RALPH across all my projects?
```bash
cd ~/ralph-setup
git pull  # get latest changes

cd /project-a
bash ~/ralph-setup/install.sh --update

cd /project-b
bash ~/ralph-setup/install.sh --update
```

`--update` refreshes generic files (workflows, scripts, prompts) without touching `CLAUDE.md`.

### How do I uninstall RALPH from a project?

```bash
cd /project
bash ~/ralph-setup/uninstall.sh
```

This removes all RALPH files but preserves: `CLAUDE.md`, `.claude/settings.local.json`, `.prettierrc`, `.editorconfig`, `.gitattributes`, and pre-commit hooks (except the `check:file-tokens` line).

### What if my project already has `.claude/settings.json`?

The installer **merges** RALPH hooks with your existing hooks — it never overwrites. Your existing `PreToolUse`, `PostToolUse`, or other hooks are preserved. Similarly, `.claude/settings.local.json` (permissions) is only created if missing.

### What if my project already has `.husky/pre-commit`?

RALPH appends its lines (`npm run typecheck`, `npm run check:file-tokens`) to your existing hook. It checks for duplicates and only adds what's missing.

### What version of RALPH is installed?

Check `.ralph-version` in the project root. Update with `bash ~/ralph-setup/install.sh --update`.
