#!/bin/bash
#
# Removes duplicate LaunchServices/Spotlight entries for StillOn builds that are
# not the installed copy in /Applications. Xcode and Tools/build.sh register
# every build with LaunchServices, which makes Launchpad show the app several
# times.
#
# Usage: Tools/unregister-builds.sh
#
set -u

LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

echo "▸ Looking for StillOn copies…"
FOUND=0
while IFS= read -r path; do
  [ -z "$path" ] && continue
  case "$path" in
    /Applications/StillOn.app) continue ;;
  esac
  echo "  unregister $path"
  "$LSREG" -u "$path" 2>/dev/null || true
  FOUND=$((FOUND + 1))
done < <(mdfind "kMDItemCFBundleIdentifier == 'com.stillon.StillOn'" 2>/dev/null)

if [ "$FOUND" -eq 0 ]; then
  echo "  nothing to clean"
fi

echo "▸ Refreshing Launchpad…"
killall Dock 2>/dev/null || true
echo "Done. Only /Applications/StillOn.app should remain in Launchpad."
