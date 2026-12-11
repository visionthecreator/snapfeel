#!/bin/zsh
# Installs the current code as YOUR local copy (plugin + helper) so you can try a change before
# releasing it. Same source as the public builds; only identity and paths differ.
#
#   scripts/dev-install.sh          tests → build → backup → install → verify (→ roll back)
#
# Machine-specific settings live in local.config.json (git-ignored). Without it, a generic
# local flavour is used (bundle io.github.snapfeel.helper.dev, ad-hoc signature, plugin in
# ~/Library/Application Support/Snapfeel Local), which needs its own Accessibility grant.
#
# Your local copy never updates itself from GitHub (SFUpdates=false); this script updates it.
set -e
REPO="${0:A:h:h}"; cd "$REPO"
CFG="$REPO/local.config.json"
J() { [[ -f "$CFG" ]] && /usr/bin/plutil -extract "$1" raw -o - "$CFG" 2>/dev/null || echo "$2"; }
X() { echo "${1/#\~/$HOME}"; }
BUNDLE=$(J bundleId io.github.snapfeel.helper.dev)
HNAME=$(J helperName "Snapfeel Local")
APPPATH=$(X "$(J appPath "~/Applications/Snapfeel Local.app")")
PLUGIN_ID=$(J pluginId snapfeel-local)
PLUGIN_NAME=$(J pluginName "Snapfeel (Local)")
PLUGIN_DIR=$(X "$(J pluginDir "~/Library/Application Support/Snapfeel Local/Figma Plugin")")
BACKUP=$(X "$(J backupDir "$REPO/../snapfeel-local-backup")")
KC=$(X "$(J keychain '')"); KCPW=$(X "$(J keychainPassword '')"); CERT=$(J cert '')
UID_=$(id -u); AGENT="$HOME/Library/LaunchAgents/$BUNDLE.plist"
LOG="$HOME/Library/Logs/$HNAME.log"

echo "== tests"
for t in tests/*.mjs; do node "$t" plugin/code.js | tail -1 | grep -q PASS || { echo "FAILED: $t — nothing installed"; exit 1; }; done
echo "  all passed"

echo "== build"
node scripts/build-plugin.mjs >/dev/null
rm -rf dist/local; ditto dist/companion dist/local
node -e '
  const fs = require("fs"), f = "dist/local/manifest.json", m = JSON.parse(fs.readFileSync(f));
  m.id = process.argv[1]; m.name = process.argv[2];
  fs.writeFileSync(f, JSON.stringify(m, null, 2) + "\n");' "$PLUGIN_ID" "$PLUGIN_NAME"
SF_BUNDLE="$BUNDLE" SF_NAME="$HNAME" SF_PLUGIN_TITLE="$PLUGIN_NAME" SF_PLUGIN_SRC="$REPO/dist/local" \
SF_PLUGIN_DIR="$PLUGIN_DIR" SF_UPDATES=0 SF_OUT="$REPO/helper/build/local" \
SF_KEYCHAIN="$KC" SF_KEYCHAIN_PW="$KCPW" SF_CERT="$CERT" SIGN=$([[ -z "$KC" ]] && echo adhoc) \
  helper/build.sh | tail -1
NEW="$REPO/helper/build/local/$HNAME.app"

echo "== backup of the installed copy → $BACKUP"
rm -rf "$BACKUP"; mkdir -p "$BACKUP/plugin"
[[ -d "$APPPATH" ]] && ditto "$APPPATH" "$BACKUP/app.app"
[[ -f "$AGENT" ]] && cp "$AGENT" "$BACKUP/agent.plist"
for f in manifest.json code.js ui.html; do [[ -f "$PLUGIN_DIR/$f" ]] && cp "$PLUGIN_DIR/$f" "$BACKUP/plugin/"; done

restore() {
  echo "!! rolling back to the previous copy"
  launchctl bootout "gui/$UID_/$BUNDLE" 2>/dev/null || true
  [[ -d "$BACKUP/app.app" ]] && { rm -rf "$APPPATH"; ditto "$BACKUP/app.app" "$APPPATH"; }
  [[ -f "$BACKUP/agent.plist" ]] && cp "$BACKUP/agent.plist" "$AGENT"
  for f in "$BACKUP"/plugin/*(N); do cp "$f" "$PLUGIN_DIR/"; done
  launchctl bootstrap "gui/$UID_" "$AGENT" 2>/dev/null || open "$APPPATH"
}

echo "== install"
launchctl bootout "gui/$UID_/$BUNDLE" 2>/dev/null || true
pkill -f "$APPPATH/Contents/MacOS/" 2>/dev/null || true
sleep 0.5
mkdir -p "$PLUGIN_DIR" "${APPPATH:h}"
for f in manifest.json code.js ui.html; do cp "dist/local/$f" "$PLUGIN_DIR/$f"; done   # in place: Figma hot-reloads
rm -rf "$APPPATH"; ditto "$NEW" "$APPPATH"
EXE=$(/usr/bin/plutil -extract CFBundleExecutable raw -o - "$APPPATH/Contents/Info.plist")
cat > "$AGENT" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$BUNDLE</string>
  <key>ProgramArguments</key><array><string>$APPPATH/Contents/MacOS/$EXE</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict></plist>
PL
defaults write "$BUNDLE" didSetupLogin -bool true
defaults write "$BUNDLE" pluginSeen -bool true
starts() { [[ -f "$LOG" ]] && grep -c "started from" "$LOG" | head -1 || echo 0; }
BEFORE=$(starts)
launchctl bootstrap "gui/$UID_" "$AGENT"

echo "== verify"
for i in {1..30}; do (( $(starts) > BEFORE )) && break; sleep 0.5; done
LINE=$(grep "started from" "$LOG" 2>/dev/null | tail -1)
echo "  $LINE"
if ! pgrep -f "$APPPATH/Contents/MacOS/$EXE" >/dev/null; then echo "!! helper is not running"; restore; exit 1; fi
if [[ -n "$KC" && "$LINE" != *"AX=true"* ]]; then echo "!! Accessibility permission not active"; restore; exit 1; fi
echo "== installed $(/usr/bin/plutil -extract version raw -o - version.json) as \"$PLUGIN_NAME\" + \"$HNAME\" (previous copy kept in $BACKUP)"
