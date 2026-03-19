# Best Practices

## Writing Good Issues for RALPH

RALPH's output quality is directly proportional to issue quality.

### Good Issue

```
Title: Add email validation to registration form

## What
When a user enters an invalid email and clicks "Register",
show an inline error message under the email field.

## Acceptance Criteria
- [ ] Invalid email shows red error text below the field
- [ ] Form does not submit with invalid email
- [ ] Error clears when email becomes valid
- [ ] Unit test covers validation logic

## Files
- src/app/register/page.tsx (RegistrationForm component)
```

### Bad Issue

```
Title: Fix the form
The form doesn't work properly, please fix.
```

### Rules of Thumb

1. **One task per issue**. "Fix validation AND add dark mode" = two issues.
2. **Include acceptance criteria** as a checklist. RALPH uses these to verify its work.
3. **Name the files** if you know them. Saves RALPH exploration time.
4. **Be specific about behavior**, not implementation. "Show error below field" not "use useState with an error state".

## Labels

| Label | Purpose |
|---|---|
| `ralph` | Assign to RALPH |
| `hitl` | Assign to human |
| `priority:high` | Critical — RALPH processes these first |
| `needs-triage` | Needs human review before assignment |

## Review Checklist

When reviewing RALPH PRs:

- [ ] Does the code solve the issue?
- [ ] Is the logic correct (not just "compiles and tests pass")?
- [ ] Is the style consistent with the codebase?
- [ ] No unnecessary abstractions or dependencies added?
- [ ] No forbidden files modified?
- [ ] No PII or secrets in commit messages?

## When RALPH Fails

1. Check the Actions log for the workflow run
2. Was the issue clear? → Improve description, re-label `ralph`
3. Was the task too complex? → Split into smaller issues
4. Missing context? → Improve `CLAUDE.md`
5. After 2 failures → Label as `hitl`, assign to a human

## Team Conventions

- Only team members add the `ralph` label
- Every RALPH PR gets at least 1 human review
- Never auto-merge RALPH PRs
- RALPH handles: bug fixes, tests, refactoring, simple features
- Humans handle: architecture, design decisions, complex features, new integrations
