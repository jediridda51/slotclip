#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA_DIR="$HOME/Library/Developer/Xcode/DerivedData"
DIST_DIR="$ROOT_DIR/dist"
DIST_APP="$DIST_DIR/SlotClip.app"
DIST_ZIP="$DIST_DIR/SlotClip.zip"
INSTALL_APP="/Applications/SlotClip.app"
SCHEME="SlotClip"
PROJECT_PATH="$ROOT_DIR/SlotClip.xcodeproj"

identity="$(
    security find-identity -v -p codesigning |
        sed -n 's/.*"\(Apple Development: [^"]*\)"/\1/p' |
        head -n 1
)"

if [[ -z "$identity" ]]; then
    echo "No Apple Development signing identity was found in Keychain." >&2
    exit 1
fi

xcodebuild build \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME" \
    -configuration Release \
    CODE_SIGN_IDENTITY=- \
    AD_HOC_CODE_SIGNING_ALLOWED=YES \
    >/tmp/slotclip-release-build.log

release_app="$(
    find "$DERIVED_DATA_DIR" -path "*Build/Products/Release/$SCHEME.app" | tail -n 1
)"

if [[ -z "$release_app" || ! -d "$release_app" ]]; then
    echo "Release app bundle was not produced." >&2
    exit 1
fi

mkdir -p "$DIST_DIR"
rm -rf "$DIST_APP" "$DIST_ZIP" "$INSTALL_APP"

ditto "$release_app" "$DIST_APP"
xattr -cr "$DIST_APP"
codesign --remove-signature "$DIST_APP" 2>/dev/null || true
codesign --force --deep --sign "$identity" --timestamp=none --options=runtime "$DIST_APP"
codesign --verify --deep --strict --verbose=2 "$DIST_APP"

ditto "$DIST_APP" "$INSTALL_APP"
xattr -cr "$INSTALL_APP"
codesign --verify --deep --strict --verbose=2 "$INSTALL_APP"

ditto -c -k --sequesterRsrc --keepParent "$DIST_APP" "$DIST_ZIP"

echo "Packaged $DIST_APP"
echo "Installed $INSTALL_APP"
echo "Archive $DIST_ZIP"
