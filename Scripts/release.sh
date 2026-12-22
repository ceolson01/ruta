#!/bin/bash
# Builds the Ruta.app people download, as .build/release/Ruta.zip.
# `make release` calls this. See docs/RELEASING.md for publishing it.
#
# Why it doesn't sign with your development team, like `make install`: an Apple
# Development certificate is only for your own Macs, and it carries your Apple
# ID's email address, which every download would then show. Releases use a
# self-signed certificate made for this, kept in its own keychain.
#
# Why not sign ad hoc: macOS ties Accessibility permission to the signature. An
# ad-hoc signature changes with every build, so each update would lose the
# permission. With one certificate for every release, it lasts.
set -euo pipefail

cd "$(dirname "$0")/.."

identity="Ruta Release"
keychain="$HOME/Library/Keychains/ruta-release.keychain-db"
password_item="Ruta release keychain"
out=".build/release"
derived=".build/DerivedData"

# Makes the certificate and its keychain, once. The keychain's password is
# random and kept in the login keychain, so signing never stops to ask.
create_identity() {
    echo "Creating the \"$identity\" signing certificate (first release on this Mac)."
    local work password
    work="$(mktemp -d)"
    password="$(/usr/bin/openssl rand -hex 24)"
    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -subj "/CN=$identity" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=critical,codeSigning" \
        -addext "basicConstraints=critical,CA:false" \
        -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
    /usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" \
        -name "$identity" -out "$work/identity.p12" -passout "pass:$password"
    security add-generic-password -U -a "$USER" -s "$password_item" -w "$password"
    security create-keychain -p "$password" "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    security import "$work/identity.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign >/dev/null
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null 2>&1
    rm -rf "$work"
}

[[ -f "$keychain" ]] || create_identity
security unlock-keychain -p "$(security find-generic-password -s "$password_item" -w)" "$keychain"
certificate="$(security find-identity -p codesigning "$keychain" | awk -v name="\"$identity\"" 'index($0, name) { print $2; exit }')"

# The installer only accepts apps signed with this certificate. Check now that
# it names the right one: a mismatch would make every install fail.
if ! grep -qi "^signer=\"$certificate\"" site/install.sh; then
    echo "site/install.sh expects another certificate. Set its signer to:" >&2
    echo "  signer=\"$certificate\"" >&2
    exit 1
fi

make gen
# Universal, because macOS 26 still runs on some Intel Macs. Unsigned here, and
# signed below with the release certificate.
xcodebuild -quiet -project Ruta.xcodeproj -scheme Ruta -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    -clonedSourcePackagesDirPath "${SPM_CACHE:-$HOME/Library/Caches/Ruta/SourcePackages}" \
    ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build

rm -rf "$out"
mkdir -p "$out"
ditto "$derived/Build/Products/Release/Ruta.app" "$out/Ruta.app"
codesign --force --options runtime --timestamp=none --entitlements App/Ruta.entitlements \
    --keychain "$keychain" --sign "$certificate" "$out/Ruta.app"
codesign --verify --strict -R="identifier \"com.curtisolson.Ruta\" and certificate leaf = H\"$certificate\"" "$out/Ruta.app"
ditto -c -k --keepParent "$out/Ruta.app" "$out/Ruta.zip"

version="$(plutil -extract CFBundleShortVersionString raw "$out/Ruta.app/Contents/Info.plist")"
echo "Built $out/Ruta.zip: Ruta $version ($(lipo -archs "$out/Ruta.app/Contents/MacOS/Ruta"))"
