#!/bin/bash
#
# Builds StillOn, runs the tests and produces a distributable .app.
#
# Usage:
#   Tools/build.sh                 # Debug build + tests
#   Tools/build.sh release         # Release build (universal)
#   Tools/build.sh archive         # Archive + export with Developer ID
#
# Environment:
#   TEAM_ID   Developer Team ID for signing (optional; ad-hoc otherwise)
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

MODE="${1:-debug}"
# The ".noindex" suffix keeps Spotlight, and therefore Launchpad, from
# listing every build as another installed copy of StillOn.
DERIVED="$ROOT/build.noindex"
PROJECT="$ROOT/StillOn.xcodeproj"
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

# Xcode registers every build with LaunchServices, which makes Launchpad show
# duplicate copies of StillOn. The installed app lives in /Applications; builds
# produced here are only for testing, so keep them out of the index.
unregister_build() {
  local product="$1"
  [ -d "$product" ] && "$LSREG" -u "$product" 2>/dev/null || true
}

echo "▸ StillOn build ($MODE)"

case "$MODE" in
  debug)
    xcodebuild -project "$PROJECT" -scheme StillOn -configuration Debug \
      -destination 'platform=macOS' -derivedDataPath "$DERIVED" build
    xcodebuild -project "$PROJECT" -scheme StillOn -configuration Debug \
      -destination 'platform=macOS' -derivedDataPath "$DERIVED" test
    unregister_build "$DERIVED/Build/Products/Debug/StillOn.app"
    ;;
  release)
    if [ -n "${TEAM_ID:-}" ]; then
      SIGNING=(DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic)
    else
      SIGNING=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Automatic)
    fi
    xcodebuild -project "$PROJECT" -scheme StillOn -configuration Release \
      -destination 'generic/platform=macOS' \
      -derivedDataPath "$DERIVED" \
      ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
      "${SIGNING[@]}" build
    echo
    unregister_build "$DERIVED/Build/Products/Release/StillOn.app"
    echo "App: $DERIVED/Build/Products/Release/StillOn.app"
    lipo -info "$DERIVED/Build/Products/Release/StillOn.app/Contents/MacOS/StillOn"
    ;;
  archive)
    : "${TEAM_ID:?Set TEAM_ID to archive with a Developer ID}"
    xcodebuild -project "$PROJECT" -scheme StillOn -configuration Release \
      -destination 'generic/platform=macOS' \
      -archivePath "$ROOT/build.noindex/StillOn.xcarchive" \
      DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic \
      archive
    xcodebuild -exportArchive \
      -archivePath "$ROOT/build.noindex/StillOn.xcarchive" \
      -exportPath "$ROOT/build.noindex/export" \
      -exportOptionsPlist "$ROOT/Packaging/ExportOptions.plist"
    echo "Exported: $ROOT/build.noindex/export/StillOn.app"
    ;;
  *)
    echo "Unknown mode: $MODE" >&2
    exit 2
    ;;
esac
