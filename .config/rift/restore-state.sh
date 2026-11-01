#!/bin/bash
# Restore all virtual workspace layouts in the current macOS Space.
set -euo pipefail

STATE_FILE="$HOME/.config/rift/state.ron"
if [[ ! -s "$STATE_FILE" ]]; then
    echo "No saved layout found at $STATE_FILE" >&2
    exit 1
fi

exec "$HOME/.local/bin/rift-cli" execute load-layout "$STATE_FILE" --scope space
