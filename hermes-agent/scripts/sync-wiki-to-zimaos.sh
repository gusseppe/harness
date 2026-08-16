#!/bin/bash
# sync-wiki-to-zimaos.sh
# ============================================================
# Sync the local Obsidian wiki vault to the ZimaOS homelab.
# The ZimaOS workspace (/DATA/AppData/hermes/life/wiki) is
# accessible to the Hermes WebUI as /workspace, so the wiki
# becomes browsable from anywhere via Tailscale.
#
# Usage:
#   ./sync-wiki-to-zimaos.sh              # sync entire wiki
#   ./sync-wiki-to-zimaos.sh path/to/file.md [more files...]
#
# Requires:
#   - rsync
#   - ssh access to the ZimaOS host
#   - read access to the local wiki at $LOCAL_WIKI
# ============================================================

set -e

ZIMAOS_HOST="${ZIMAOS_HOST:-zimaos-ssh.tailXXXXX.ts.net}"   # TODO: replace with your ZimaOS hostname
ZIMAOS_USER="${ZIMAOS_USER:-guess}"
LOCAL_WIKI="${LOCAL_WIKI:-$HOME/life/wiki}"   # your local Obsidian vault
REMOTE_BASE="${REMOTE_BASE:-/DATA/AppData/hermes/life/wiki}"

SSH_OPTS="-o StrictHostKeyChecking=no -o ConnectTimeout=10"

if ! command -v rsync >/dev/null 2>&1; then
    echo "❌ rsync not found. Install with: sudo apt install rsync"
    exit 1
fi

if [ ! -d "$LOCAL_WIKI" ]; then
    echo "❌ Local wiki not found at $LOCAL_WIKI"
    exit 1
fi

# Test SSH connectivity first
if ! ssh $SSH_OPTS "$ZIMAOS_USER@$ZIMAOS_HOST" true 2>/dev/null; then
    echo "❌ Cannot SSH to $ZIMAOS_USER@$ZIMAOS_HOST"
    echo "   Make sure Tailscale is connected and SSH keys/passwords are set up"
    exit 1
fi

if [ $# -eq 0 ]; then
    echo "→ Syncing entire wiki from $LOCAL_WIKI/"
    echo "  to $ZIMAOS_USER@$ZIMAOS_HOST:$REMOTE_BASE/"
    rsync -avz --progress \
        -e "ssh $SSH_OPTS" \
        --delete \
        "$LOCAL_WIKI/" \
        "$ZIMAOS_USER@$ZIMAOS_HOST:$REMOTE_BASE/"
else
    echo "→ Syncing $# file(s) to $ZIMAOS_HOST"
    for file in "$@"; do
        # Strip leading ./ and ensure path is relative to wiki root
        rel_path="${file#./}"
        if [ ! -f "$LOCAL_WIKI/$rel_path" ]; then
            echo "❌ File not found: $LOCAL_WIKI/$rel_path"
            exit 1
        fi
        echo "  • $rel_path"
        rsync -avz --progress \
            -e "ssh $SSH_OPTS" \
            "$LOCAL_WIKI/$rel_path" \
            "$ZIMAOS_USER@$ZIMAOS_HOST:$REMOTE_BASE/$rel_path"
    done
fi

echo ""
echo "✅ Wiki sync complete"
echo ""
echo "Verify on ZimaOS:"
echo "  ssh $ZIMAOS_USER@$ZIMAOS_HOST 'ls -la $REMOTE_BASE/'"
