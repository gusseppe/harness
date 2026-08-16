#!/bin/bash
# extract-hermes-agent-source.sh
# ============================================================
# Pre-seeds the hermes-agent bind mount with the image's source
# code. REQUIRED before first `docker compose up` on ZimaOS,
# otherwise the empty host dir overlays the image's /opt/hermes
# and the agent container crashes with:
#   /opt/hermes/docker/main-wrapper.sh: not found
#
# Usage:
#   ./extract-hermes-agent-source.sh [target-dir]
#
# Default target-dir: /DATA/AppData/hermes/src
# Override DOCKER_CONFIG to point to a writable empty dir
# (the ZimaOS default /DATA/.docker/config.json is root-owned).
# ============================================================

set -e

TARGET_DIR="${1:-/DATA/AppData/hermes/src}"
DOCKER_CONFIG="${DOCKER_CONFIG:-/tmp/empty}"
IMAGE="${HERMES_AGENT_IMAGE:-nousresearch/hermes-agent:latest}"

# Sanity: target dir must be writable
if ! mkdir -p "$TARGET_DIR" 2>/dev/null; then
    echo "❌ Cannot write to $TARGET_DIR"
    echo "   On ZimaOS, /DATA/ root is not user-writable. Use /DATA/AppData/..."
    exit 1
fi

# Idempotent: skip if already extracted
if [ -f "$TARGET_DIR/docker/main-wrapper.sh" ]; then
    echo "✅ Source already extracted at $TARGET_DIR (main-wrapper.sh present)"
    exit 0
fi

# Create a throwaway container from the image (does NOT run it)
TEMP_NAME="hermes-extract-$$"
echo "→ Creating temp container from $IMAGE..."
docker --config "$DOCKER_CONFIG" create --name "$TEMP_NAME" "$IMAGE"

# Copy the source tree out
echo "→ Extracting /opt/hermes/ from container to $TARGET_DIR/..."
docker --config "$DOCKER_CONFIG" cp "$TEMP_NAME:/opt/hermes/." "$TARGET_DIR/"

# Cleanup the throwaway container
docker --config "$DOCKER_CONFIG" rm "$TEMP_NAME" >/dev/null

# Verify
if [ -f "$TARGET_DIR/docker/main-wrapper.sh" ]; then
    echo "✅ Source extracted successfully"
    echo "   Verified: $TARGET_DIR/docker/main-wrapper.sh exists"
else
    echo "❌ Extraction appeared to succeed but main-wrapper.sh not found"
    echo "   Check the image's source layout with:"
    echo "     docker --config $DOCKER_CONFIG create --name probe $IMAGE"
    echo "     docker --config $DOCKER_CONFIG run --rm --volumes-from probe ls /opt/hermes"
    exit 1
fi
