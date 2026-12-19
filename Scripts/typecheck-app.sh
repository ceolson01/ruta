#!/usr/bin/env bash
# Type-checks the app target's Swift files against the built RutaKit modules,
# using only the Command Line Tools. It's a fallback for machines (or agents)
# without Xcode: it catches compile errors, but it can't build, sign or run
# the app, and it skips files that import KeyboardShortcuts (a package only
# Xcode resolves for the app target).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MODULES="$(cd "$ROOT/Packages/RutaKit" && swift build --show-bin-path)"
SDK="$(xcrun --show-sdk-path)"

if [[ ! -d "$MODULES/RutaCore.swiftmodule" ]]; then
    echo "error: build RutaKit first (cd Packages/RutaKit && swift build)" >&2
    exit 1
fi

FILES=()
SKIPPED=()
while IFS= read -r -d '' file; do
    if grep -q '^import KeyboardShortcuts' "$file"; then
        SKIPPED+=("$file")
    else
        FILES+=("$file")
    fi
done < <(find "$ROOT/App" -name '*.swift' -print0)

if ((${#SKIPPED[@]})); then
    echo "note: skipping ${#SKIPPED[@]} file(s) that import KeyboardShortcuts; build them with Xcode:" >&2
    printf '  %s\n' "${SKIPPED[@]#$ROOT/}" >&2
fi

xcrun swiftc -typecheck \
    -sdk "$SDK" \
    -target arm64-apple-macos26.0 \
    -swift-version 6 \
    -default-isolation MainActor \
    -enable-upcoming-feature ExistentialAny \
    -enable-upcoming-feature MemberImportVisibility \
    -enable-upcoming-feature NonisolatedNonsendingByDefault \
    -enable-upcoming-feature InferIsolatedConformances \
    -I "$MODULES" \
    -parse-as-library \
    "${FILES[@]}"

echo "App target type-checks (${#FILES[@]} files)."
