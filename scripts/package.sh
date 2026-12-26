#!/usr/bin/env bash
# Build the files for a release: a disk image that people can install by dragging
# the app, and the zip with its checksum that install.sh downloads.
#
# To share it without macOS blocking it, join the Apple Developer Program and set:
#   SILKY_SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)"
#   SILKY_NOTARY_PROFILE  a profile saved with: xcrun notarytool store-credentials
set -eu

ROOT="$(CDPATH='' cd -P "$(dirname "$0")/.." && pwd)"
/bin/bash "$ROOT/scripts/build-app.sh"
APP="$ROOT/dist/Silky Smooth Silicon.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
DMG="$ROOT/dist/Silky-Smooth-Silicon-$VERSION.dmg"

FOLDER="$(mktemp -d "${TMPDIR:-/tmp}/silky-dmg.XXXXXX")"
trap 'rm -rf "$FOLDER"' EXIT
ditto "$APP" "$FOLDER/Silky Smooth Silicon.app"
ln -s /Applications "$FOLDER/Applications"
rm -f "$DMG"
hdiutil create -quiet -volname "Silky Smooth Silicon" -srcfolder "$FOLDER" -format UDZO "$DMG"

if [ -n "${SILKY_SIGN_IDENTITY:-}" ]; then
  codesign --force --timestamp --sign "$SILKY_SIGN_IDENTITY" "$DMG"
fi
if [ -n "${SILKY_NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$SILKY_NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
else
  echo "NOTE  Not notarized. On other Macs, people must allow it once in System Settings, under Privacy & Security."
fi
echo "Built $DMG"

ZIP="Silky-Smooth-Silicon.zip" # no version, so the download link never changes
cd "$ROOT/dist"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
shasum -a 256 "$ZIP" >"$ZIP.sha256"
echo "$VERSION" >version.txt # what silky update --check reads
echo "Built $ROOT/dist/$ZIP"
