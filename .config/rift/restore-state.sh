#!/bin/bash
# Restore all virtual workspace layouts in the current macOS Space.
set -euo pipefail

STATE_FILE="$HOME/.config/rift/state.ron"
if [[ ! -s "$STATE_FILE" ]]; then
    echo "No saved layout found at $STATE_FILE" >&2
    exit 1
fi

# The Homebrew CLI expects a different snapshot schema than the running Rift.
# Let Rift read its own snapshot rather than parsing it in the CLI first.
exec /usr/bin/python3 "$HOME/.config/rift/restore-layout.py" "$STATE_FILE"
