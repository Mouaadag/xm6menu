#!/bin/bash
# Builds a SwiftPM executable product and wraps it in a signed .app bundle.
# Usage: scripts/bundle-app.sh <product> <AppName>
# Reads Resources/<AppName>-Info.plist, writes build/<AppName>.app.
set -euo pipefail

if [ $# -ne 2 ]; then
    echo "usage: $0 <product> <AppName>" >&2
    exit 64
fi
PRODUCT=$1
APP_NAME=$2

cd "$(dirname "$0")/.."

PLIST="Resources/$APP_NAME-Info.plist"
if [ ! -f "$PLIST" ]; then
    echo "error: $PLIST not found" >&2
    exit 1
fi
if [ ! -f build/libmdr/lib/libmdr.a ]; then
    echo "error: static libraries missing. Run scripts/build-libmdr.sh first." >&2
    exit 1
fi

swift build -c release --product "$PRODUCT"
BIN_DIR=$(swift build -c release --show-bin-path)

APP="build/$APP_NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/$PRODUCT" "$APP/Contents/MacOS/$APP_NAME"
cp "$PLIST" "$APP/Contents/Info.plist"

# Sign with the local certificate named below when the keychain has one:
# the signature then stays the same from one build to the next, and macOS
# keeps the Bluetooth permission. Without it, fall back to an ad-hoc
# signature: enough to run locally, but macOS asks again for the Bluetooth
# permission after each rebuild. See the README, "Signature stable".
SIGN_IDENTITY="${XM6_SIGN_IDENTITY:-XM6Menu Local Signing}"
if security find-identity -p codesigning 2>/dev/null | grep -qF "\"$SIGN_IDENTITY\"" \
    && codesign --force --sign "$SIGN_IDENTITY" "$APP" 2>/dev/null; then
    echo "Signed with \"$SIGN_IDENTITY\""
else
    codesign --force --sign - "$APP"
    echo "Signed ad hoc (no usable \"$SIGN_IDENTITY\" certificate in the keychain)"
fi

echo "Built $APP"
