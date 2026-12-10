#!/bin/bash
# Assembles build/LogiGroupForMac.app. Same shape as NoiXdev/mac-commander's script:
#   -c debug    host-only build, ad-hoc signed (CI, local)
#   -c release  universal (arm64 + x86_64), signed with LG_SIGN_IDENTITY if set
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=debug
OPEN=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        -c) CONFIG="$2"; shift 2 ;;
        --open) OPEN=1; shift ;;
        *) echo "usage: $0 [-c debug|release] [--open]" >&2; exit 2 ;;
    esac
done

if [[ "$CONFIG" == "release" ]]; then
    # Two single-arch builds joined with lipo. `--build-system native`: Swift Build (default since 6.4)
    # writes both triples to the same products folder, so the second slice would overwrite the first.
    FLAGS=(-c release --build-system native)
    swift build "${FLAGS[@]}" --triple arm64-apple-macosx
    swift build "${FLAGS[@]}" --triple x86_64-apple-macosx
    BIN_PATH="$(swift build "${FLAGS[@]}" --triple arm64-apple-macosx --show-bin-path)"
    X86_BIN_PATH="$(swift build "${FLAGS[@]}" --triple x86_64-apple-macosx --show-bin-path)"
else
    swift build -c "$CONFIG"
    BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)"
fi

APP=build/LogiGroupForMac.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ -n "${X86_BIN_PATH:-}" ]]; then
    lipo -create "$BIN_PATH/LogiGroupForMac" "$X86_BIN_PATH/LogiGroupForMac" -output "$APP/Contents/MacOS/LogiGroupForMac"
    ARCHS="$(lipo -archs "$APP/Contents/MacOS/LogiGroupForMac")"
    if [[ "$ARCHS" != *arm64* || "$ARCHS" != *x86_64* ]]; then
        echo "error: expected a universal binary, got: $ARCHS" >&2
        exit 1
    fi
else
    cp "$BIN_PATH/LogiGroupForMac" "$APP/Contents/MacOS/LogiGroupForMac"
fi
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

if [[ -n "${LG_SIGN_IDENTITY:-}" ]]; then
    SIGN=(--force --options runtime --timestamp --sign "$LG_SIGN_IDENTITY")
else
    SIGN=(--force --options runtime --sign -)
fi
codesign "${SIGN[@]}" "$APP"

if [[ -n "${LG_NOTARY_PROFILE:-}" && "$CONFIG" == "release" ]]; then
    ditto -c -k --keepParent "$APP" build/LogiGroupForMac.zip
    xcrun notarytool submit build/LogiGroupForMac.zip --keychain-profile "$LG_NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
fi

if [[ $OPEN -eq 1 ]]; then
    open "$APP"
fi
