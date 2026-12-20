#!/bin/bash
# Builds the end-to-end harness and runs it against the Ruta Dev that's running.
# `make e2e` calls this. See README.md.
#
#   Scripts/e2e/run.sh               build, then run
#   Scripts/e2e/run.sh --build-only  build the driver and the host app, don't run
set -euo pipefail

cd "$(dirname "$0")"

swift build --configuration release --quiet
bin="$(swift build --configuration release --show-bin-path)"

# The host has to be an app bundle: macOS only treats a process as a regular
# app, with a bundle ID and windows that can be focused, when it's in one.
# Ad-hoc signed (`-`), which needs no certificate and is enough to run locally.
host=".build/WindowHost.app"
rm -rf "$host"
mkdir -p "$host/Contents/MacOS"
cp "$bin/WindowHost" "$host/Contents/MacOS/WindowHost"
cp WindowHost/Info.plist "$host/Contents/Info.plist"
codesign --force --sign - "$host"

if [[ "${1:-}" == "--build-only" ]]; then
    echo "Built $PWD/$host and $bin/ruta-e2e"
    exit 0
fi

exec "$bin/ruta-e2e" --host "$PWD/$host"
