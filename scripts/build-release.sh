#!/bin/zsh
# MAINTAINERS ONLY. Builds everything a release needs into dist/:
#   dist/Snapfeel.dmg            the Mac app, for people (download, drag to Applications)
#   dist/Snapfeel-Helper.zip     the same app, for the built-in updater and install.sh
#   dist/Snapfeel-Community.zip  the Community plugin (to import and publish from Figma)
#   dist/SHA256SUMS              checksums of the above
# and keeps the repo's scripts in sync with version.json (GitHub repo, pinned signer).
#
# Requirements: Xcode Command Line Tools (swiftc), Node.js 18+.
# Optional (paid Apple Developer Program): SNAPFEEL_DEVELOPER_ID="Developer ID Application: …"
# and SNAPFEEL_NOTARY_PROFILE=<xcrun notarytool keychain profile> to sign and notarize.
set -e
REPO="${0:A:h:h}"; cd "$REPO"
V() { /usr/bin/plutil -extract "$1" raw -o - version.json; }
SLUG=$(V githubRepo); VERSION=$(V version); PRODUCT=$(V pluginName); HELPER=$(V helperName)

echo "== tests"
for t in tests/*.mjs; do node "$t" plugin/code.js | tail -1 | grep -q "PASS" || { echo "FAILED: $t"; exit 1; }; echo "  ok  $t"; done

echo "== sync repository links with version.json"
for f in scripts/install.sh scripts/uninstall.sh README.md PRIVACY.md docs/*.md(N); do
  [[ -f "$f" ]] && sed -i '' "s#OWNER/snapfeel#$SLUG#g" "$f"
done

echo "== plugin + helper"
node scripts/build-plugin.mjs
helper/build.sh
APP="helper/build/$HELPER.app"

# What install.sh requires in the app's signing requirement: the certificate or the Team ID.
SIGNDIR="${SNAPFEEL_SIGNING_DIR:-$REPO/../snapfeel-signing}"
if [[ -n "$SNAPFEEL_DEVELOPER_ID" ]]; then
  PIN=$(codesign -dv "$APP" 2>&1 | awk -F= '/^TeamIdentifier/{print $2}')
elif [[ -f "$SIGNDIR/certificate.sha1" ]]; then
  PIN=$(cat "$SIGNDIR/certificate.sha1")
fi
if [[ -n "$PIN" ]]; then
  sed -i '' -E "s/^EXPECTED_CERT=\".*\"/EXPECTED_CERT=\"$PIN\"/" scripts/install.sh
  echo "  install.sh pins signer $PIN"
else
  echo "  WARNING: no release identity; this is a development build"
fi

echo "== package"
rm -f dist/*.zip(N) dist/*.dmg(N) dist/SHA256SUMS
STAGE=$(mktemp -d)
ditto "$APP" "$STAGE/zip/$HELPER.app"
(cd "$STAGE/zip" && ditto -c -k --norsrc --keepParent "$HELPER.app" "$REPO/dist/Snapfeel-Helper.zip")
(cd dist/community && ditto -c -k --norsrc . "$REPO/dist/Snapfeel-Community.zip")

# Disk image: the app, a shortcut to Applications and a short guide.
mkdir -p "$STAGE/dmg"
ditto "$APP" "$STAGE/dmg/$HELPER.app"
ln -s /Applications "$STAGE/dmg/Applications"
cat > "$STAGE/dmg/How to install.txt" <<TXT
1. Drag "$HELPER" onto the Applications folder.
2. Open Applications and double-click "$HELPER".
   If macOS says it can't check the app for malicious software:
   open System Settings → Privacy & Security, scroll down, click "Open Anyway" and confirm.
   (Only the first time. Why: https://github.com/$SLUG/blob/main/docs/FAQ.md)
3. A setup window guides you through the rest.
TXT
hdiutil create -quiet -volname "$PRODUCT" -srcfolder "$STAGE/dmg" -fs HFS+ -format UDZO -ov "dist/$PRODUCT.dmg"
rm -rf "$STAGE"
if [[ -n "$SNAPFEEL_DEVELOPER_ID" ]]; then
  codesign --force --timestamp --sign "$SNAPFEEL_DEVELOPER_ID" "dist/$PRODUCT.dmg"
  if [[ -n "$SNAPFEEL_NOTARY_PROFILE" ]]; then
    xcrun notarytool submit "dist/$PRODUCT.dmg" --keychain-profile "$SNAPFEEL_NOTARY_PROFILE" --wait
    xcrun stapler staple "dist/$PRODUCT.dmg"
  fi
fi

(cd dist && shasum -a 256 "$PRODUCT.dmg" Snapfeel-Helper.zip Snapfeel-Community.zip > SHA256SUMS)
cat dist/SHA256SUMS
echo "== release $VERSION ready in dist/ — attach these 4 files to a GitHub release tagged v$VERSION"
