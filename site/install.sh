#!/bin/bash
# Installs Ruta, or updates it to the latest version:
#
#   curl -fsSL https://ceolson01.github.io/ruta/install.sh | bash
#
# It downloads the latest release from GitHub, checks that it's signed with
# Ruta's certificate, puts Ruta.app in Applications and opens it. It never asks
# for your password and changes nothing else. Your settings are kept.
#
# To remove Ruta, quit it and drag it from Applications to the Trash.
set -euo pipefail

# The certificate every release is signed with (its SHA-1 fingerprint). An app
# signed by anyone else is refused.
signer="0361EA0391FA74E9DE45AF27AC3EDA5264AC8FE5"

# Set these to install from or to somewhere else, such as when testing.
url="${RUTA_URL:-https://github.com/ceolson01/ruta/releases/latest/download/Ruta.zip}"
applications="${RUTA_APPLICATIONS:-/Applications}"

fail() {
    echo "Ruta wasn't installed: $1" >&2
    exit 1
}

# Quits Ruta if it's running, and waits up to 5 seconds for it to finish
# saving its settings.
quit_ruta() {
    lsappinfo find bundleid=com.curtisolson.Ruta | grep -q ASN || return 0
    echo "Quitting the running Ruta…"
    osascript -e 'tell application id "com.curtisolson.Ruta" to quit' \
        -e 'repeat 50 times' \
        -e 'if application id "com.curtisolson.Ruta" is not running then return' \
        -e 'delay 0.1' \
        -e 'end repeat' \
        -e 'error "still running"' >/dev/null 2>&1 \
        || fail "Ruta is still running. Quit it from its menu bar icon, then run this again."
}

# Everything runs from here, called on the last line, so a download of this
# script that's cut short does nothing.
main() {
    [[ "$(uname -s)" == Darwin ]] || fail "it's a Mac app."
    local version
    version="$(sw_vers -productVersion)"
    ((${version%%.*} >= 26)) || fail "it needs macOS 26 or later, and this Mac has $version."
    [[ -w "$applications" ]] || fail "this account can't add apps to $applications. Use an administrator account."

    work="$(mktemp -d)"
    trap 'rm -rf "$work"' EXIT

    echo "Downloading Ruta…"
    curl -fsSL -o "$work/Ruta.zip" "$url" || fail "the download didn't work. Check your connection, then try again."
    ditto -x -k "$work/Ruta.zip" "$work" || fail "the download is damaged. Try again."
    codesign --verify --strict \
        -R="identifier \"com.curtisolson.Ruta\" and certificate leaf = H\"$signer\"" "$work/Ruta.app" 2>/dev/null \
        || fail "the download isn't signed with Ruta's certificate, so it may have been changed."

    quit_ruta
    rm -rf "$applications/Ruta.app" \
        || fail "macOS didn't let Terminal replace the old copy. Drag Ruta from Applications to the Trash, then run this again."
    ditto "$work/Ruta.app" "$applications/Ruta.app" || fail "it couldn't be copied to $applications."

    open "$applications/Ruta.app"
    echo "Ruta $(plutil -extract CFBundleShortVersionString raw "$applications/Ruta.app/Contents/Info.plist") is installed and open. Look for its icon in the menu bar."
}

main
