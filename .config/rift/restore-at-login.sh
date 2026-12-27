#!/bin/bash
# Restore the saved Rift layout once after login, when its apps have windows again.
# Started by ~/Library/LaunchAgents/local.rift-restore.plist. --dry-run only waits and reports.
set -uo pipefail
export PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin"

CONFIG="$HOME/.config/rift"
STATE_FILE="$CONFIG/state.ron"
WAIT_SECONDS="${RIFT_RESTORE_WAIT:-180}"
[[ -s "$STATE_FILE" ]] || { echo "No saved layout; nothing to restore"; exit 0; }

# Prints saved apps that do not have a window yet. Fails while Rift is not answering.
missing_apps() {
    rift-cli query workspaces 2>/dev/null | /usr/bin/python3 -c '
import json, re, sys
saved = set(re.findall(r"app_id:(?:Some\()?\"([^\"]+)\"", open(sys.argv[1]).read()))
if not saved:
    sys.exit("No app IDs in the saved layout")
present = {w.get("bundle_id") for s in json.load(sys.stdin) for w in s["windows"]}
print(" ".join(sorted(saved - present)))' "$STATE_FILE" 2>/dev/null
}

missing="Rift"
deadline=$((SECONDS + WAIT_SECONDS))
while ((SECONDS < deadline)); do
    if missing="$(missing_apps)"; then
        [[ -z "$missing" ]] && break
    else
        missing="Rift"
    fi
    sleep 2
done

[[ "$missing" == "Rift" ]] && { echo "Rift did not answer in time" >&2; exit 1; }
[[ -n "$missing" ]] && echo "Restoring without: $missing"
[[ "${1:-}" == "--dry-run" ]] && { echo "Dry run: ready after ${SECONDS}s"; exit 0; }
sleep 5 # let window titles settle
exec "$CONFIG/restore-state.sh"
