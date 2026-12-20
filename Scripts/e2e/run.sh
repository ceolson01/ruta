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
#
# It's wrapped twice, under two bundle IDs, so Ruta sees two different apps and
# the harness can tile across apps without touching the user's windows.
wrap_host() {
    local app="$1" bundle_id="$2" name="$3"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS"
    cp "$bin/WindowHost" "$app/Contents/MacOS/WindowHost"
    cp WindowHost/Info.plist "$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy \
        -c "Set :CFBundleIdentifier $bundle_id" \
        -c "Set :CFBundleName $name" "$app/Contents/Info.plist"
    codesign --force --sign - "$app"
}

host=".build/WindowHost.app"
host2=".build/WindowHost2.app"
wrap_host "$host" com.curtisolson.ruta-e2e-host "Ruta E2E Host"
wrap_host "$host2" com.curtisolson.ruta-e2e-host2 "Ruta E2E Host 2"

if [[ "${1:-}" == "--build-only" ]]; then
    echo "Built $PWD/$host, $PWD/$host2 and $bin/ruta-e2e"
    exit 0
fi

exec "$bin/ruta-e2e" --host "$PWD/$host" --host2 "$PWD/$host2"
