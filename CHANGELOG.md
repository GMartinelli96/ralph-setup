# Changelog

## [0.1.0] - 2026-03-19

### Added
- Core installer (`install.sh`) with interactive setup and merge strategy
- RALPH dispatcher + worker system (GitHub Actions)
- SandCastle Docker sandbox (native + manual modes)
- Claude Code skills: do-work (DB-TDD, Frontend-TDD), create-refactor-rfc
- Issue templates (RALPH task, Manual/HITL task)
- Bot validation workflow (auto-classifies issues) — included in core
- In-app reporting components (report button + API route)
- Clone DB to local script
- Pre-commit hooks (Husky + lint-staged + file token check)
- Documentation (7 docs covering architecture, security, best practices, FAQ)
- Uninstall script for clean removal
- Version tracking (.ralph-version in target projects)
- Configurable target branch (default: dev)
- Configurable orchestrator model (default: sonnet)
- .prettierrc, .editorconfig, .gitattributes templates

### Fixed
- Merge strategy for `.claude/settings.json` (preserves existing hooks)
- Merge strategy for `.husky/pre-commit` (appends, doesn't overwrite)
- Cross-platform line endings (`.gitattributes` with LF enforcement)
- Shell injection in SandCastle once.sh (temp file approach)
- Token exposure in setup-secrets.sh (printf instead of echo)
- Non-portable grep -oP in worker script (replaced with sed)
- Rate limiting removed from in-app reporting (serverless incompatible)
- PGLite reference replaced with generic test database in DB-TDD.md
- Error handling in afk.sh (logging, failure tracking, summary)
- Worker verifies CLAUDE.md existence before running
- Husky pre-commit header added for v9 compatibility
