#!/bin/bash
set -eo pipefail

# Shorthand for: install.sh --update
# Updates generic RALPH files without touching CLAUDE.md or project-specific config.

RALPH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$RALPH_DIR/install.sh" --update
