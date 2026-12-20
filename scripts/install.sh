#!/bin/bash
# Builds XM6Menu and installs it, then starts it.
# Usage: scripts/install.sh [destination folder]   (default: /Applications)
# Run scripts/build-libmdr.sh once before the first install.
set -euo pipefail

cd "$(dirname "$0")/.."
DEST="${1:-/Applications}"
TARGET="$DEST/XM6Menu.app"

if [ ! -d "$DEST" ] || [ ! -w "$DEST" ]; then
    echo "error: cannot write to $DEST" >&2
    exit 1
fi

scripts/bundle-app.sh XM6Menu XM6Menu

# A running copy would keep the old code, and its files cannot be replaced
# cleanly while it runs.
if pgrep -x XM6Menu >/dev/null; then
    echo "Stopping the running XM6Menu"
    pkill -x XM6Menu || true
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        pgrep -x XM6Menu >/dev/null || break
        sleep 0.5
    done
fi

rm -rf "$TARGET"
ditto build/XM6Menu.app "$TARGET"
codesign --verify "$TARGET"
echo "Installed $TARGET"
open "$TARGET"
