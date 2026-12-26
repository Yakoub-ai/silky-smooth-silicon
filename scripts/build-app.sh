#!/usr/bin/env bash
# Build dist/Silky Smooth Silicon.app.
# Set SILKY_SIGN_IDENTITY to a Developer ID to sign it for sharing.
set -eu

ROOT="$(CDPATH='' cd -P "$(dirname "$0")/.." && pwd)"
BUNDLE="$ROOT/dist/Silky Smooth Silicon.app"
STAGE="$ROOT/dist/.build-$$.app"
IDENTITY="${SILKY_SIGN_IDENTITY:--}"

if ! xcode-select -p >/dev/null 2>&1; then
  echo "ERROR Apple's command line tools are missing. Run: xcode-select --install" >&2
  exit 1
fi

echo "Building Silky Smooth Silicon…"
swift build -c release --package-path "$ROOT/app" --product SilkySmoothSilicon
BIN="$(swift build -c release --package-path "$ROOT/app" --show-bin-path)/SilkySmoothSilicon"

trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "$BIN" "$STAGE/Contents/MacOS/"
cp "$ROOT/app/Resources/AppIcon.icns" "$STAGE/Contents/Resources/"
cp -R "$ROOT/cli" "$STAGE/Contents/Resources/cli"
# The root install.sh downloads this app, then runs the installer inside it.
mkdir "$STAGE/Contents/Resources/scripts"
cp "$ROOT/scripts/install.sh" "$STAGE/Contents/Resources/scripts/"
cp "$ROOT/install.sh" "$STAGE/Contents/Resources/" # used by silky update
find "$STAGE" -name .DS_Store -delete
chmod +x "$STAGE/Contents/Resources/cli/silky"
cp "$ROOT/app/Resources/Info.plist" "$STAGE/Contents/"
# The command's version is the only place the version is written.
VERSION="$(sed -n 's/^SILKY_VERSION="\(.*\)"/\1/p' "$ROOT/cli/lib/common.sh")"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$STAGE/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$VERSION" "$STAGE/Contents/Info.plist"

# Downloaded files carry attributes that codesign refuses.
xattr -cr "$STAGE"
if [ "$IDENTITY" = "-" ]; then
  codesign --force --sign - "$STAGE"
else
  codesign --force --options runtime --timestamp --entitlements "$ROOT/app/Resources/Silky.entitlements" --sign "$IDENTITY" "$STAGE"
fi
codesign --verify --deep --strict "$STAGE"

rm -rf "$BUNDLE"
mv "$STAGE" "$BUNDLE"
echo "Built $BUNDLE ($VERSION)"
