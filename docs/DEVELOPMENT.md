# Development

## Layout

```
plugin/        code.js (main thread: alignment engine) + ui.html (iframe: haptics socket, panel)
helper/        Snapfeel Helper (Swift, AppKit, no dependencies) + build.sh
scripts/       build-plugin.mjs, build-release.sh, install.sh, uninstall.sh, create-release-identity.sh
tests/         Node tests that run code.js against a mock of the Figma API
docs/          user docs, Community listing copy
version.json   version, names, bundle id, GitHub repo (single source for builds)
```

## Plugin variants

`node scripts/build-plugin.mjs` writes:

- `dist/community/`: the Community plugin. `HELPER_ENABLED = false`, network access only to
  HapticWebPlugin, no "Start automatically" command.
- `dist/companion/`: "Snapfeel (Auto-start)", used with the helper. Also allows
  `ws://localhost:41445` and has the `auto` command the helper presses.

To develop, import either `dist/*/manifest.json` in Figma (Plugins → Development → Import plugin
from manifest…). Figma hot-reloads the plugin when the files change.

## Tests

```bash
for t in tests/*.mjs; do node "$t" plugin/code.js; done
```

- `enginetest2.mjs`: alignment detection.
- `clocktest.mjs`: sampling clock selection.
- `removaltest.mjs`: deleted nodes during moves (the `in get_parent` class of errors).
- `uilifecycletest.mjs`: UI not ready or closed (the `No UI to send a message to` class).
- `indicatortest.mjs`: indicator ⇄ panel, remembered position.

## Helper

```bash
SIGN=adhoc helper/build.sh     # universal build, ad-hoc signature
```

Needs the Xcode Command Line Tools. With an ad-hoc signature macOS treats each build as a new
app, so the Accessibility permission must be granted again after each build.

Diagnostics: `kill -USR1 $(pgrep -x SnapfeelHelper)` writes Figma's tab and menu state to the log;
`kill -USR2` toggles haptics.

Protocol on `ws://localhost:41445` (JSON):
- plugin → helper: `hello {id, file, command, enabled}`, `enabled {value}`, `haptic {ok}`,
  `chipPos {anchor}`, `where`, `visible {value}` (`hello` carries `visible` too)
- helper → plugin: `enabled {value}`, `figmaWindow {w, h, top, help}`, `chipPos {anchor}`,
  `where?` (is your tab on screen? Tells same-named tabs apart)

## Helper internals

- `Sources/main.swift`: Figma watcher, menu-bar UI, local WebSocket server.
- `Sources/Setup.swift`: install location check, copying the embedded companion plugin to
  `~/Library/Application Support/Snapfeel/Figma Plugin`, the setup window.
- `Sources/Updater.swift`: GitHub Releases updater (checksum + designated-requirement check).

Test hooks: `--version`; `--render-setup out.png` draws the setup window and quits;
`defaults write io.github.snapfeel.helper updateFeedURL <url>` and
`installUpdatesSilently -bool true` let a local feed exercise the updater without dialogs.

Starting the plugin (`ensureActiveDocument` → `attempt` → `checkStarted`): the command appears in
Figma's menu before the document has loaded, and pressing it then hangs the start inside Figma. So the
helper waits for the toolbar, allows one start at a time, expects the plugin's `hello` within 8 s,
and otherwise cancels that start before trying again. Keep those rules when changing this code.

## Releasing

Day-to-day workflow and releases: [MAINTENANCE.md](MAINTENANCE.md). First-time setup: [PUBLISHING.md](PUBLISHING.md) for the full checklist, naming, icon, GitHub and Figma Community.
Releases are built and signed locally on purpose: the signing key never goes to CI.
CI (`.github/workflows/ci.yml`) only runs the tests and an ad-hoc build.
