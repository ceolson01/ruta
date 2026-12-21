#!/bin/bash
# Records the running Ruta Dev in Instruments while you use it, then opens the
# recording. `make profile` calls this. See README.md, "Performance".
#
#   Scripts/profile.sh        record for 30 seconds
#   Scripts/profile.sh 2m     record for another length (ms, s, m)
#
# It attaches to Ruta Dev as it runs, so whatever you do with it during the
# recording is in the trace: press hotkeys, tile, drag windows to snap zones.
#
# What's recorded:
#   Time Profiler       where Ruta's CPU time goes, by function
#   Points of Interest  each command, drop, size restore and drag, start to end
#   os_signpost         the steps inside: each app's windows read or moved,
#                       Accessibility notifications, mouse events
#   Hangs               any moment Ruta's main thread was stuck for 250 ms or more
set -euo pipefail

cd "$(dirname "$0")/.."

duration="${1:-30s}"
if [[ ! "$duration" =~ ^[0-9]+(ms|s|m)$ ]]; then
    echo "Give the length as a number and a unit, such as 30s or 2m." >&2
    exit 2
fi

# The debug build: Release has the same signposts, but its hotkeys clash with
# Ruta Dev's, and the debug build is the one under development.
pid="$(pgrep -x "Ruta Dev" | head -n 1 || true)"
if [[ -z "$pid" ]]; then
    echo "Ruta Dev isn't running. Start it with make run, then run this again." >&2
    exit 2
fi

mkdir -p .build/profiles
trace=".build/profiles/ruta-dev-$(date +%Y%m%d-%H%M%S).trace"

echo "Recording Ruta Dev for $duration. Use it now: press hotkeys, tile, drag windows to snap zones."
xcrun xctrace record --quiet \
    --template 'Time Profiler' --instrument 'os_signpost' --instrument 'Hangs' \
    --attach "$pid" --time-limit "$duration" --output "$trace" --no-prompt
echo "Saved $PWD/$trace"
open "$trace"
