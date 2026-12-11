#!/bin/bash
# Removes Snapfeel Helper completely:
#   curl -fsSL https://raw.githubusercontent.com/visionthecreator/snapfeel/main/scripts/uninstall.sh | bash
# (The helper's menu also has "Uninstall Snapfeel Helper…", which does the same.)
set -u
BUNDLE_ID="io.github.snapfeel.helper"
APP_NAME="Snapfeel Helper"
EXE="SnapfeelHelper"

launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null
pkill -x "$EXE" 2>/dev/null
rm -f  "$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
rm -rf "$HOME/Applications/$APP_NAME.app"
rm -rf "$HOME/Library/Application Support/Snapfeel"
rm -f  "$HOME/Library/Logs/$APP_NAME.log"
defaults delete "$BUNDLE_ID" 2>/dev/null
tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1
echo "Snapfeel Helper was removed."
echo "To remove the plugin from Figma: Plugins → Manage plugins → Development → Snapfeel (Auto-start) → Remove."
