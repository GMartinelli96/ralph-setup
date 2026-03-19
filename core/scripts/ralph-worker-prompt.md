# RALPH Worker Instructions

## 1. Parse Context

Issue context JSON is above. Extract: number, title, body, comments, acceptance criteria.
Review recent RALPH commits for context on completed work.

## 2. Read CLAUDE.md

Read the CLAUDE.md file in the repo root. Follow all conventions.

## 3. Explore

Use Read, Grep, Glob to understand the relevant code before changing anything.

## 4. Implement

- Keep changes minimal and focused on the task.
- Follow existing code style and patterns.
- Do not add dependencies unless the task requires it.
- Do not modify files listed as off-limits in CLAUDE.md.

## 5. Quality Checks

Use the project's standard commands as defined in CLAUDE.md. The examples below assume npm.

Before committing, run (in order):
1. Type checking (e.g. `npm run typecheck`)
2. Tests (e.g. `npm test`)

Fix any failures before proceeding. Do not commit with failing checks.

## 6. Commit

Single git commit with format:

```
RALPH: <description> (Issue #XX)

- Key decisions
- Files changed
- Blockers or notes
```

## 7. PR Output

After committing, output:

<pr_title>RALPH: Short description of the change</pr_title>
<pr_description>

## Summary

- What was done

## Related Issues

- Closes #XX

## Key Decisions

- Why this approach was chosen

</pr_description>

## Rules

- Work on a SINGLE task only.
- Do NOT modify .env files, CI/CD configs, or deploy settings.
- Do NOT run database migrations on real databases.
- Do NOT push to any remote (the workflow handles this).
- Include "Closes #XX" in the PR description.
