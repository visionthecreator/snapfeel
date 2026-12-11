#!/bin/zsh
# Regenerates the artwork from assets/source/make-art.swift with the name in version.json:
#   assets/icon-128.png, assets/cover-1920x1080.png (Figma Community), helper/AppIcon.icns (Mac app)
set -e
REPO="${0:A:h:h}"; cd "$REPO"
NAME=$(/usr/bin/plutil -extract pluginName raw -o - version.json)
TMP=$(mktemp -d)
swiftc -O assets/source/make-art.swift -o "$TMP/make-art" 2>/dev/null
"$TMP/make-art" "$TMP" "$NAME"
cp "$TMP/icon-128.png" "$TMP/cover-1920x1080.png" assets/
iconutil -c icns "$TMP/AppIcon.iconset" -o helper/AppIcon.icns
rm -rf "$TMP"
echo "assets updated for \"$NAME\""
