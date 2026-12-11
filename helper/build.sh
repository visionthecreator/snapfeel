#!/bin/zsh
# Builds "Snapfeel Helper.app" (universal: Apple silicon + Intel, macOS 13+).
# Needs the Xcode Command Line Tools (swiftc). Users never run this: they get a prebuilt app.
#
#   helper/build.sh            signs with the release identity if present, else ad-hoc
#   SIGN=adhoc helper/build.sh forces an ad-hoc signature (contributors, local testing)
set -e
HERE="${0:A:h}"; REPO="${HERE:h}"
cd "$HERE"
V() { /usr/bin/plutil -extract "$1" raw -o - "$REPO/version.json"; }
VERSION=$(V version); NAME=$(V helperName); BUNDLE=$(V bundleId); REPOSLUG=$(V githubRepo)
PLUGIN=$(V companionPluginName); PRODUCT=$(V pluginName)
# The companion Figma plugin travels inside the app (Resources/Figma Plugin); the app copies it
# to ~/Library/Application Support/<product>/ on launch.
node "$REPO/scripts/build-plugin.mjs" >/dev/null
APP="build/$NAME.app"
EXE="SnapfeelHelper"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$BUNDLE</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Vision · MIT License</string>
  <key>SFReleasesURL</key><string>https://github.com/$REPOSLUG/releases</string>
  <key>SFPluginTitle</key><string>$PLUGIN</string>
  <key>SFProductName</key><string>$PRODUCT</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
</dict></plist>
PLIST

for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos13.0 \
    -framework AppKit -framework ApplicationServices -framework Network \
    Sources/*.swift -o "build/$EXE-$ARCH"
done
lipo -create "build/$EXE-arm64" "build/$EXE-x86_64" -output "$APP/Contents/MacOS/$EXE"
rm -f "build/$EXE-arm64" "build/$EXE-x86_64"
cp AppIcon.icns "$APP/Contents/Resources/"
ditto "$REPO/dist/companion" "$APP/Contents/Resources/Figma Plugin"

SIGNDIR="${SNAPFEEL_SIGNING_DIR:-$REPO/../snapfeel-signing}"
KC="$SIGNDIR/SnapfeelRelease.keychain-db"
if [[ -n "$SNAPFEEL_DEVELOPER_ID" && "$SIGN" != adhoc ]]; then
  # Optional, paid: Apple Developer ID ("Developer ID Application: Name (TEAMID)") in the login
  # keychain. With notarization (scripts/build-release.sh) macOS opens the app with no warning.
  codesign --force --options runtime --timestamp --sign "$SNAPFEEL_DEVELOPER_ID" --identifier "$BUNDLE" "$APP"
  echo "signed with Developer ID"
elif [[ "$SIGN" != adhoc && -f "$KC" ]]; then
  CERT=$(cat "$SIGNDIR/certificate.sha1")
  security unlock-keychain -p "$(cat "$SIGNDIR/keychain-password")" "$KC"
  codesign --force --options runtime --timestamp=none --keychain "$KC" --sign "$CERT" --identifier "$BUNDLE" \
    --requirements "=designated => identifier \"$BUNDLE\" and certificate leaf = H\"$CERT\"" "$APP"
  security lock-keychain "$KC"
  echo "signed with release identity $CERT"
else
  codesign --force --sign - --identifier "$BUNDLE" "$APP"
  echo "signed ad-hoc (Accessibility permission will be asked again after each rebuild)"
fi
codesign --verify --strict "$APP"
echo "built: helper/$APP ($VERSION, $(lipo -archs "$APP/Contents/MacOS/$EXE"))"
