#!/bin/bash
#
# Removes StillOn completely: restores normal sleep behaviour, unloads and
# deletes the privileged helper, removes preferences and the app itself.
#
# Usage: Tools/uninstall.sh [/Applications/StillOn.app]
#
set -euo pipefail

APP_PATH="${1:-/Applications/StillOn.app}"

echo "This will:"
echo "  1. Restore normal sleep behaviour (pmset disablesleep 0)"
echo "  2. Remove /Library/LaunchDaemons/com.stillon.helper.plist"
echo "  3. Remove /Library/PrivilegedHelperTools/com.stillon.helper"
echo "  4. Remove ~/Library/Application Support/StillOn and preferences"
echo "  5. Move $APP_PATH to the Trash"
echo
read -r -p "Continue? [y/N] " REPLY
case "$REPLY" in
  [yY]*) ;;
  *) echo "Cancelled."; exit 0 ;;
esac

echo "▸ Stopping the helper"
sudo launchctl bootout system/com.stillon.helper 2>/dev/null || true
sudo pmset -a disablesleep 0 2>/dev/null || true

echo "▸ Removing helper files"
sudo rm -f /Library/LaunchDaemons/com.stillon.helper.plist
sudo rm -f /Library/PrivilegedHelperTools/com.stillon.helper
sudo rm -f /var/run/com.stillon.helper.state

echo "▸ Removing user data"
rm -rf "$HOME/Library/Application Support/StillOn"
defaults delete com.stillon.StillOn 2>/dev/null || true

if [ -d "$APP_PATH" ]; then
  echo "▸ Moving the app to the Trash"
  osascript -e "tell application \"Finder\" to delete POSIX file \"$APP_PATH\"" >/dev/null || rm -rf "$APP_PATH"
fi

echo "Done. Claude Code hooks in ~/.claude/settings.json are left untouched;"
echo "remove them from StillOn ▸ Settings ▸ Agents before uninstalling, or edit"
echo "the file manually and delete entries containing '--hook claude'."
