#!/bin/bash
# Snapfeel Helper — installer and updater for macOS.
#
#   curl -fsSL https://raw.githubusercontent.com/visionthecreator/snapfeel/main/scripts/install.sh | bash
#
# Running it again updates to the latest release. Nothing needs admin rights: everything
# goes into your user folder.
#
# What it does:
#   1. Checks macOS, Figma, Logi Options+ and HapticWebPlugin (warns, never installs them).
#   2. Downloads the latest release from GitHub and verifies its SHA-256 checksum and code
#      signature (pinned below).
#   3. Installs "Snapfeel Helper.app" in ~/Applications.
#   4. Starts it. On first run it opens its setup guide, copies the companion Figma plugin to
#      ~/Library/Application Support/Snapfeel/Figma Plugin and adds itself as a login item.
#
# Most people don't need this: download Snapfeel.dmg from the releases page instead.
#
# For testing with a local build: SNAPFEEL_ZIP=/path/to/Snapfeel-Helper.zip bash install.sh
set -euo pipefail

REPO="visionthecreator/snapfeel"
BUNDLE_ID="io.github.snapfeel.helper"
APP_NAME="Snapfeel Helper"
EXE="SnapfeelHelper"
# SHA-1 of the release signing certificate (set by scripts/build-release.sh).
EXPECTED_CERT="3C6C55192CABFD8B8D2E0D927F498896651FA415"
ASSET="Snapfeel-Helper.zip"

APPDIR="$HOME/Applications"
SUPPORT="$HOME/Library/Application Support/Snapfeel"
AGENT="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"

bold() { printf '\n\033[1m%s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
die()  { printf '\n\033[31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

bold "Snapfeel Helper installer"

# ---- 1. Requirements ---------------------------------------------------------------
[ "$(uname -s)" = Darwin ] || die "Snapfeel Helper only runs on macOS."
MAJOR=$(sw_vers -productVersion | cut -d. -f1)
[ "$MAJOR" -ge 13 ] || die "macOS 13 Ventura or later is required (you have $(sw_vers -productVersion))."
ok "macOS $(sw_vers -productVersion) ($(uname -m))"

if [ -d "/Applications/Figma.app" ] || [ -d "$HOME/Applications/Figma.app" ]; then
  ok "Figma desktop app found"
else
  warn "Figma desktop app not found. Snapfeel needs it (the browser version can't load the helper's plugin)."
  warn "Get it at https://www.figma.com/downloads/"
fi

if [ -d "/Applications/logioptionsplus.app" ] || [ -d "/Applications/Logi Options+.app" ]; then
  ok "Logi Options+ found"
else
  warn "Logi Options+ not found. Install it from https://www.logitech.com/software/logi-options-plus.html"
fi

HAPTIC=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 https://local.jmw.nz:41443/ || true)
if [ "$HAPTIC" = 200 ]; then
  ok "HapticWebPlugin is running"
else
  warn "HapticWebPlugin is not responding. In Logi Options+: MX Master 4 → Haptic Feedback →"
  warn "Install and uninstall plugins → Haptic Web Plugin. (Snapfeel will connect once it runs.)"
fi

# ---- 2. Download and verify ------------------------------------------------------------
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
if [ -n "${SNAPFEEL_ZIP:-}" ]; then
  cp "$SNAPFEEL_ZIP" "$TMP/$ASSET"
  SUMS="$(dirname "$SNAPFEEL_ZIP")/SHA256SUMS"
  [ -f "$SUMS" ] && cp "$SUMS" "$TMP/SHA256SUMS"
  ok "Using local package $SNAPFEEL_ZIP"
else
  BASE="https://github.com/$REPO/releases/latest/download"
  curl -fsSL "$BASE/$ASSET" -o "$TMP/$ASSET" || die "Download failed. Check your connection and try again."
  curl -fsSL "$BASE/SHA256SUMS" -o "$TMP/SHA256SUMS" || die "Could not download the checksum file."
  ok "Downloaded the latest release"
fi

if [ -f "$TMP/SHA256SUMS" ]; then
  WANT=$(grep " $ASSET\$" "$TMP/SHA256SUMS" | awk '{print $1}')
  HAVE=$(shasum -a 256 "$TMP/$ASSET" | awk '{print $1}')
  [ -n "$WANT" ] && [ "$WANT" = "$HAVE" ] || die "Checksum mismatch: the download is damaged or was altered. Nothing was installed."
  ok "Checksum verified"
else
  [ -n "${SNAPFEEL_ZIP:-}" ] || die "Missing checksum file."
  warn "No SHA256SUMS next to the local package: checksum not verified"
fi

ditto -x -k "$TMP/$ASSET" "$TMP/pkg"
NEW_APP="$TMP/pkg/$APP_NAME.app"
[ -d "$NEW_APP" ] || die "The package does not contain $APP_NAME.app."
[ -f "$NEW_APP/Contents/Resources/Figma Plugin/manifest.json" ] || die "The package does not contain the Figma plugin."
codesign --verify --strict "$NEW_APP" 2>/dev/null || die "The app's code signature is invalid. Nothing was installed."
REQ=$(codesign -d -r- "$NEW_APP" 2>&1 || true)
case "$EXPECTED_CERT" in
  __*) warn "Development installer: signing certificate not pinned" ;;
  *) echo "$REQ" | grep -qi "$EXPECTED_CERT" || die "The app is not signed by the Snapfeel release certificate. Nothing was installed."
     ok "Signature verified" ;;
esac
VERSION=$("$NEW_APP/Contents/MacOS/$EXE" --version 2>/dev/null) || die "The app does not run on this Mac."

# ---- 3. Install ------------------------------------------------------------------------
OLD_APP="$APPDIR/$APP_NAME.app"
OLD_REQ=""
if [ -d "$OLD_APP" ]; then
  OLD_REQ=$(codesign -d -r- "$OLD_APP" 2>&1 | grep designated || true)
  bold "Updating to $VERSION"
else
  bold "Installing $VERSION"
fi
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" 2>/dev/null || true
pkill -x "$EXE" 2>/dev/null || true
sleep 0.5

NEW_DR=$(echo "$REQ" | grep designated || true)
if [ -n "$OLD_REQ" ] && [ "$OLD_REQ" != "$NEW_DR" ]; then
  # Different signing identity than the installed copy: macOS would keep a stale
  # Accessibility entry that no longer matches. Reset it for this app only.
  tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
  defaults delete "$BUNDLE_ID" axPrompted 2>/dev/null || true
  warn "The app's signature changed: macOS will ask for the Accessibility permission once more."
fi

mkdir -p "$APPDIR" "$SUPPORT"
rm -rf "$OLD_APP"
ditto "$NEW_APP" "$OLD_APP"
xattr -dr com.apple.quarantine "$OLD_APP" 2>/dev/null || true
ok "Installed $OLD_APP"

# ---- 4. Start --------------------------------------------------------------------------
if [ -f "$AGENT" ]; then
  launchctl bootstrap "gui/$(id -u)" "$AGENT" 2>/dev/null || open "$OLD_APP"
else
  open "$OLD_APP"          # first run: the helper registers itself to open at login
fi
ok "Snapfeel Helper is running (hand icon in the menu bar)"

bold "Next steps"
if [ -z "$OLD_REQ" ]; then
  printf '  Follow the setup window that just opened (it also lives in the menu-bar icon).\n'
else
  printf '  Updated. Figma reloads the plugin by itself; nothing else to do.\n'
fi
[ "$HAPTIC" = 200 ] || printf '\n  Remember to install HapticWebPlugin in Logi Options+ (see above).\n'
printf '\n  Help: https://github.com/%s/blob/main/docs/TROUBLESHOOTING.md\n\n' "$REPO"
