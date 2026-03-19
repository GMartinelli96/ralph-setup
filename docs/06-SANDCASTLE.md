# SandCastle: Docker Sandbox for Local Execution

SandCastle runs Claude Code in isolated Docker microVMs locally. It's an alternative to GitHub Actions for development and testing.

## When to Use SandCastle vs GitHub Actions

| | GitHub Actions | SandCastle |
|---|---|---|
| Where | Cloud (GitHub runners) | Local (Docker Desktop) |
| Trigger | Issue label / manual dispatch | Manual command |
| Orchestration | Dispatcher + Sonnet | Agent picks task itself |
| Parallelism | Multiple workflows | Sequential iterations |
| Best for | Production automation | Development, testing, iteration |

## Prerequisites

- Docker Desktop with sandbox support enabled
- Docker Hub account (for pushing the template image)
- `docker login` completed

## Setup

```bash
# Install SandCastle files
cd /your/project
bash ~/ralph-setup/install.sh --sandcastle

# Create .env in sandcastle/
cp sandcastle/.env.example sandcastle/.env
# Edit sandcastle/.env with your tokens

# Build image and create sandbox
bash sandcastle/setup.sh
```

## Usage

### Single interactive run

```bash
bash sandcastle/once.sh
```

Opens an interactive Claude Code session inside the sandbox with issue context.

### AFK mode (N iterations)

```bash
bash sandcastle/afk.sh 10
```

Runs 10 iterations autonomously. Each iteration:
1. Fetches open issues
2. Picks the highest priority task
3. Implements it
4. Commits with `RALPH:` prefix
5. Moves to next iteration (or stops if all done)

Failed iterations are logged but don't stop the loop. Logs are saved to `sandcastle/logs/` with timestamps. A summary of successes/failures is printed at the end.

### Cleanup

```bash
bash sandcastle/cleanup.sh
```

Removes the sandbox and local Docker image.

## How Authentication Works

The sandbox Dockerfile solves authentication with two mechanisms:

### 1. BASH_ENV for subprocess env vars (GH_TOKEN)

```
ENV BASH_ENV=/home/agent/.env_loader
```

The `gh` CLI runs as a bash subprocess of Claude. `BASH_ENV` is sourced for non-interactive shells, making `GH_TOKEN` available to `gh` commands.

### 2. Claude binary wrapper for OAuth token

```
/usr/local/bin/claude  (wrapper — reads .env, exports token)
    → exec /home/agent/.local/bin/claude  (real binary)
```

The sandbox daemon launches `claude` by name. The wrapper at `/usr/local/bin/` is found first in PATH, reads `CLAUDE_CODE_OAUTH_TOKEN` from `.env`, and `exec`s the real binary.

## Known Limitations

- Docker sandbox CLI has no `-e` or `--env-file` flags
- `~/.claude/settings.json` is overwritten by the sandbox daemon on creation
- Images must be pullable from a registry (push to Docker Hub)
- WSL2: the sandbox daemon runs on the Windows side, not in WSL2
- Claude auto-updates don't affect the wrapper (it's in a separate path)

## npm Scripts

If installed with the package.json option:

```bash
npm run ralph:setup    # Build image, create sandbox
npm run ralph:once     # Single run
npm run ralph:afk      # 10 iterations
npm run ralph:cleanup  # Remove sandbox
```
