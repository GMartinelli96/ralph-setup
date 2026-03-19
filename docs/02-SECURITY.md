# Security & GDPR

## Tokens

| Secret | Purpose | Risk if Leaked | Mitigation |
|---|---|---|---|
| `CLAUDE_CODE_OAUTH_TOKEN` | Authenticates Claude Code | Unauthorized API usage | Dedicated account, rotate regularly |
| `GH_READ_TOKEN` | Reads issues via `gh` CLI | Read access to private repo | Minimal scope, rotate every 90 days |
| `GITHUB_TOKEN` | Pushes branches, creates PRs | Scoped to workflow run | Auto-provided, no setup needed |

### What to NEVER Expose

The `ralph-work.yml` workflow must NEVER have access to:

- `DATABASE_URL` (any environment)
- API keys for external services (Stripe, SendGrid, etc.)
- Authentication secrets (`NEXTAUTH_SECRET`, etc.)
- Cloud provider credentials (AWS, GCP, Vercel tokens)

RALPH only needs: code access, Claude auth, and GitHub auth.

## Prompt Injection

**Risk**: A malicious issue body could contain instructions that override RALPH's behavior.

**Mitigations**:
1. Private repo — only trusted collaborators create issues
2. Label gating — only `ralph`-labeled issues are processed
3. Only team members add the `ralph` label
4. Branch protection — PR requires human review before merge
5. In-app reports go through `needs-triage`, never auto-labeled `ralph` from production users

## Runner Security

The GitHub Actions runner where RALPH executes:
- Is ephemeral (destroyed after the job)
- Is isolated (no access to other jobs or repos)
- Has no network access to your databases
- Has `--dangerously-skip-permissions` enabled (Claude can run any command)

The `--dangerously-skip-permissions` flag is acceptable here because:
- The runner is ephemeral
- No production secrets are exposed
- All output goes through PR review

## Database Protection

RALPH must NEVER access real databases. Tests in the runner should use:
- In-memory test databases (SQLite, PGlite, or similar)
- Test containers (e.g., Testcontainers with PostgreSQL)
- Mocked database layers

RALPH can write migration files but must NOT execute them.

## GDPR (for In-App Reporting)

When using the in-app report button with production users (EU/Italy):

### Data Minimization
- Do NOT capture: email, name, personal identifiers
- Use anonymous user IDs (internal, non-reversible)
- Auto-captured data: route, browser, timestamp, error messages (technical only)

### Consent
- Display notice: "This creates an internal development ticket"
- No personal data collection notice if truly no PII is captured
- Screenshots are opt-in (user chooses what to show)

### Storage
- Reports become GitHub Issues in a private repository
- Accessible only to repo collaborators
- GitHub's DPA covers data processing: https://github.com/customer-terms

### Right to Deletion
- If a user requests data deletion, search issues for their anonymous ID
- Close and delete relevant issues

## Branch Protection

Configure on your target branch (default: `dev`, configurable via `RALPH_TARGET_BRANCH`):
- Require pull request before merging
- Require status checks (typecheck, tests)
- Do not allow bypassing settings

This ensures RALPH's code always goes through human review.

## Install Safety

The installer uses safe merge strategies:
- `.claude/settings.json` hooks are **merged**, not overwritten — existing hooks are preserved
- `.claude/settings.local.json` is only created if **missing** — existing permissions are never touched
- `.husky/pre-commit` lines are **appended** — existing hooks are preserved
- Config files (`.prettierrc`, `.editorconfig`, `.gitattributes`, `.lintstagedrc`) are only created if **missing**
- A `.bak` backup is created before any file is overwritten
