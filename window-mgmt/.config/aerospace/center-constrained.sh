#!/bin/bash
set -eu

cache="$HOME/Library/Caches/aerospace-center-constrained"
mkdir -p "$cache"
dir="$(cd "$(dirname "$0")" && pwd)"
binary="$cache/aerospace-constrained-events"

running_pid() {
    local pid command
    [ -f "$cache/events.pid" ] || return 1
    pid="$(cat "$cache/events.pid")"
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    command="$(/bin/ps -p "$pid" -o comm= 2>/dev/null)" || return 1
    [ "$command" = "$binary" ] || return 1
    printf '%s' "$pid"
}

if [ -x "$binary" ] && [ ! "$dir/center-constrained-events.swift" -nt "$binary" ]; then
    if pid="$(running_pid)"; then
        kill -USR1 "$pid"
        exit 0
    fi
fi
# Compile/start just once even when several focus callbacks arrive together.
if ! mkdir "$cache/build-lock" 2>/dev/null; then
    exit 0
fi
trap 'rmdir "$cache/build-lock"' EXIT
if [ ! -x "$binary" ] || [ "$dir/center-constrained-events.swift" -nt "$binary" ]; then
    if pid="$(running_pid)"; then kill -TERM "$pid"; fi
    /usr/bin/xcrun swiftc -O "$dir/center-constrained-events.swift" -o "$binary"
fi

/usr/bin/nohup "$binary" "$dir/center-constrained.js" "$cache" \
    >> "$cache/events.log" 2>&1 < /dev/null &
