# SandCastle Troubleshooting & Learnings

This document records what works, what doesn't, and why — saving hours of debugging.

Source: Matt Pocock's trial-and-error documented in `docker-sandbox-learnings.md`.

---

## The Problem

Docker sandboxes run Claude Code in isolated microVMs. By default:
- You must authenticate interactively every time
- There's no `-e` or `--env-file` flag on `docker sandbox run`
- Env vars from your host don't flow into the sandbox
- `~/.claude/settings.json` is overwritten by the sandbox daemon on creation

---

## What Doesn't Work (and Why)

### 1. `.bashrc` exports in the Dockerfile

**Approach**: Append `export TOKEN=...` to `/home/agent/.bashrc`.

**Why it fails**: Ubuntu's `.bashrc` has `[ -z "$PS1" ] && return` that exits for non-interactive shells. Claude Code runs commands as non-interactive bash, so `.bashrc` exports never execute.

### 2. `-e` flag on `docker sandbox run`

**Approach**: `docker sandbox run -e TOKEN=value ...`

**Why it fails**: The `-e` flag doesn't exist. Only flags: `--name`, `-t/--template`, `--pull-template`.

### 3. Setting API key in host `~/.bashrc` (WSL2)

**Approach**: Set `ANTHROPIC_API_KEY` in WSL2's `~/.bashrc` and restart Docker Desktop.

**Why it fails on WSL2**: The sandbox daemon runs on the Windows side. It doesn't read WSL2's `~/.bashrc`.

### 4. `apiKeyHelper` in `~/.claude/settings.json`

**Approach**: Write `apiKeyHelper` to settings during Docker build.

**Why it fails**: The sandbox daemon overwrites `~/.claude/settings.json` on creation. Anything written at build time is replaced.

### 5. `apiKeyHelper` in project `.claude/settings.local.json`

**Approach**: Put `apiKeyHelper` in project-level settings.

**Why it fails**: Project settings are read by ALL Claude Code instances, including the host. The helper breaks the host session.

---

## What Works

### Solution: Two-Part Authentication

#### Part 1: `BASH_ENV` for subprocess env vars (GH_TOKEN)

```dockerfile
ENV BASH_ENV=/home/agent/.env_loader
RUN cat > /home/agent/.env_loader <<'EOF'
if [ -f .env ]; then
  for _var in GH_TOKEN; do
    _val=$(grep "^${_var}=" .env | cut -d= -f2-)
    if [ -n "$_val" ]; then export "${_var}=${_val}"; fi
  done
fi
EOF
```

**Why it works**: `BASH_ENV` is sourced by bash for non-interactive shells (opposite of `.bashrc`). The `gh` CLI runs as a bash subprocess of Claude, so it picks up `GH_TOKEN`.

**Limitation**: Only works for commands Claude runs (subprocesses), NOT for the `claude` binary itself.

#### Part 2: Claude binary wrapper for OAuth token

```dockerfile
RUN cat > /usr/local/bin/claude <<'WRAPPER'
#!/bin/bash
if [ -z "$CLAUDE_CODE_OAUTH_TOKEN" ] && [ -f .env ]; then
  CLAUDE_CODE_OAUTH_TOKEN=$(grep "^CLAUDE_CODE_OAUTH_TOKEN=" .env | cut -d= -f2-)
  export CLAUDE_CODE_OAUTH_TOKEN
fi
exec /home/agent/.local/bin/claude "$@"
WRAPPER
RUN chmod +x /usr/local/bin/claude
ENV PATH=/usr/local/bin:$PATH
```

**Why it works**:
- The sandbox daemon launches `claude` by name from PATH
- Our wrapper at `/usr/local/bin/claude` is found first
- Reads `CLAUDE_CODE_OAUTH_TOKEN` from `.env` and exports it
- Then `exec`s the real binary at `/home/agent/.local/bin/claude`
- The real binary sees the env var and authenticates

**Why it's future-proof**: Claude auto-updates only touch `~/.local/`, not `/usr/local/bin/`.

---

## Architecture Details

### Docker Sandbox Internals

- Sandboxes run in microVMs, not regular containers
- A proxy at `host.docker.internal:3128` can inject API credentials
- The sandbox daemon injects `HTTP_PROXY`, `IS_SANDBOX`, `WORKSPACE_DIR` into PID 1
- `~/.claude/settings.json` is overwritten on every sandbox creation

### Docker Sandbox CLI Limitations

- No `-e` or `--env-file` flags
- Only flags: `--name`, `-t/--template`, `--pull-template`
- Cannot pass flags when running an existing sandbox
- Sandbox names auto-generate as `claude-<workdir-basename>`

### WSL2-Specific Issues

- Sandbox daemon runs on Windows side, not in WSL2
- WSL2's `~/.bashrc` is not read by the sandbox daemon
- Images built in WSL2's Docker may not be visible to Docker Desktop
- Transfer: `docker save | powershell.exe -Command "docker load"`

### Custom Template Workflow

- Templates must extend `docker/sandbox-templates:claude-code` (for the manual approach)
- Build locally, push to Docker Hub (must be pullable from registry)
- `docker sandbox save` can snapshot a running sandbox as a template

---

## Two SandCastle Modes

### Mode 1: Native `.sandcastle/` (simple)

```bash
sandcastle run  # or: pnpm ralph
```

Uses `.sandcastle/Dockerfile`, `.sandcastle/config.json`, `.sandcastle/prompt.md`.
Authentication handled by the sandcastle CLI tool.
Best for: quick local development.

### Mode 2: Manual `sandcastle/` scripts (robust)

```bash
bash sandcastle/setup.sh   # Build image with OAuth wrapper
bash sandcastle/once.sh    # Single run
bash sandcastle/afk.sh 10  # 10 iterations
```

Uses custom Dockerfile with OAuth wrapper + BASH_ENV.
Authentication handled by the wrapper.
Best for: automated runs, AFK mode, CI-like local execution.
