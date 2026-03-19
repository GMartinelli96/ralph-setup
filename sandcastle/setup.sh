#!/bin/bash
set -eo pipefail
# SandCastle Setup: builds Docker image, pushes to Hub, creates sandbox.
# Run from the target project root.

SANDCASTLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SANDCASTLE_DIR/lib/common.sh"

require_docker_user

echo "=== SandCastle Setup ==="
echo "Repo:    $REPO_NAME"
echo "Image:   $IMAGE"
echo "Sandbox: $SANDBOX_NAME"
echo ""

# Build and push image if needed
if docker image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "Template image already exists, skipping build."
else
  echo "Building sandbox template..."
  docker build -t "$IMAGE" "$SANDCASTLE_DIR"
  echo "Pushing to Docker Hub..."
  docker push "$IMAGE"
fi

# Create sandbox if needed
if docker sandbox ls 2>/dev/null | grep -q "$SANDBOX_NAME"; then
  echo "Sandbox '$SANDBOX_NAME' already exists."
else
  echo "Creating sandbox '$SANDBOX_NAME'..."
  docker sandbox run \
    -t "$IMAGE" \
    claude . -- \
    --print "Setup complete. Reply with only: Sandbox initialized successfully."
fi

echo ""
echo "Setup complete. Run with:"
echo "  bash $SANDCASTLE_DIR/once.sh       # Single run"
echo "  bash $SANDCASTLE_DIR/afk.sh <N>    # N iterations"
