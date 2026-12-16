#!/bin/bash
#
# Rebuilds StillOn without leaving stale copies behind. It deletes every
# previous build, recompiles, runs the tests, and launches the fresh binary.
# After launching it removes the build from LaunchServices so only the installed
# copy in /Applications shows up in Launchpad.
#
# Usage:
#   Tools/rebuild.sh          # Debug build + tests, then launch
#   Tools/rebuild.sh release  # Universal Release build (does not auto-launch)
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
MODE="${1:-debug}"

echo "▸ Quitting any running StillOn…"
pkill -f "StillOn.app/Contents/MacOS/StillOn" 2>/dev/null || true
sleep 1

echo "▸ Removing previous builds…"
rm -rf "$ROOT/build.noindex"

echo "▸ Building ($MODE)…"
"$ROOT/Tools/build.sh" "$MODE"

if [ "$MODE" = "debug" ]; then
  APP="$ROOT/build.noindex/Build/Products/Debug/StillOn.app"
  echo "▸ Launching…"
  "$APP/Contents/MacOS/StillOn" >/dev/null 2>&1 &

  # xcodebuild and the launch itself both register the bundle with
  # LaunchServices. Wait for that to settle, then remove the build so only
  # /Applications/StillOn.app remains in Launchpad.
  ( sleep 2; "$LSREG" -u "$APP" 2>/dev/null ) &

  echo "Done. Only /Applications/StillOn.app shows in Launchpad."
else
  echo "App: $ROOT/build.noindex/Build/Products/Release/StillOn.app"
fi
