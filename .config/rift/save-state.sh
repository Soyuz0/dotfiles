#!/bin/bash
# Save Rift's native layout, including window order and resize ratios.
set -euo pipefail

STATE_FILE="$HOME/.config/rift/state.ron"
TEMP_FILE="$(mktemp "$STATE_FILE.XXXXXX")"
trap 'rm -f "$TEMP_FILE"' EXIT

"$HOME/.local/bin/rift-cli" execute save-layout "$TEMP_FILE"
if [[ ! -s "$TEMP_FILE" ]]; then
    echo "Rift did not write a layout snapshot" >&2
    exit 1
fi
mv -f "$TEMP_FILE" "$STATE_FILE"
echo "Saved Rift layout to $STATE_FILE"
