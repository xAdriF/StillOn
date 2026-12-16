#!/bin/bash
#
# Packages the Release build as a ZIP and a DMG for GitHub Releases.
#
# Usage:
#   Tools/package.sh            # package build.noindex/Build/Products/Release
#   Tools/package.sh --build    # run Tools/build.sh release first
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build.noindex/Build/Products/Release/StillOn.app"
DIST="$ROOT/dist"

if [ "${1:-}" = "--build" ]; then
  "$ROOT/Tools/build.sh" release
fi

if [ ! -d "$APP" ]; then
  echo "Release build not found. Run Tools/build.sh release first." >&2
  exit 1
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Contents/Info.plist")

mkdir -p "$DIST"
ZIP="$DIST/StillOn-$VERSION.zip"
DMG="$DIST/StillOn-$VERSION.dmg"
rm -f "$ZIP" "$DMG"

echo "▸ Packaging StillOn $VERSION ($BUILD)"

# ditto preserves symlinks, permissions, and code signatures inside the bundle.
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

STAGE=$(mktemp -d "${TMPDIR:-/tmp}/stillon-dmg.XXXXXX")
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/StillOn.app"
ln -s /Applications "$STAGE/Applications"

hdiutil create \
  -volname "StillOn $VERSION" \
  -srcfolder "$STAGE" \
  -ov -format UDZO \
  "$DMG" >/dev/null

echo
ls -lh "$ZIP" "$DMG"
echo
codesign -dv --verbose=2 "$APP" 2>&1 | grep -E "Identifier|Signature|TeamIdentifier" || true
echo
echo "Upload both files to the GitHub release. The build is ad-hoc signed unless TEAM_ID was set."
