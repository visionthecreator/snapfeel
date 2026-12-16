# FAQ

## How does it work?

```
 Figma ── Snapfeel plugin ── one byte per tick ──▶ HapticWebPlugin ──▶ Logi Options+ ──▶ MX Master 4
 (your Mac/PC)                (wss://local.jmw.nz:41443 = 127.0.0.1)
```

While you move or resize something, the plugin compares the selection's edges and center with
nearby objects, the parent frame, layout grids and ruler guides. When one lines up, it sends the
number of a waveform (0–14) to HapticWebPlugin, which plays it on the mouse.

On Mac, the optional **Snapfeel Helper** opens the plugin in each file for you and adds the
menu-bar switch.

## Why two ways to install?

Figma Community plugins can't start by themselves: Figma requires you to run them in each file.
The Mac helper does that click for you. Figma's rules don't allow Community plugins to depend on
extra programs, so the helper is a separate, optional download, used with its own copy of the
plugin ("Snapfeel (Auto-start)").

|  | Plugin only | Mac helper |
|---|---|---|
| Haptics, settings, on/off switch, small indicator | ✓ | ✓ |
| Starts by itself in every file | — | ✓ |
| Menu-bar switch and status | — | ✓ |
| Windows | ✓ | — |
| Updates | replace the files (automatic once it's in Figma Community) | built in: asks before installing |

You can install both; you don't need to. The plugin isn't in Figma Community yet (it's in review):
until then, [load it from a folder](../README.md#2-install-on-windows), on Windows or Mac.

## Why does the helper need Accessibility?

To start the plugin, the helper presses Figma's menu item **Plugins → … → Start automatically**,
exactly as you would. macOS only lets an app press another app's menus with the Accessibility
permission. To know when a document is ready, or whether a start got stuck, it also looks at
the controls in Figma's window (toolbar, Snapfeel's "Running… Cancel" bar), and presses that
Cancel if needed. It stores nothing from them, and doesn't read your keyboard or other apps. The source code is in [`helper/Sources/main.swift`](../helper/Sources/main.swift).

## Is it safe?

- **Nothing leaves your computer.** Both connections go to `127.0.0.1` (your own machine).
- **The plugin can't change your files.** It only reads positions and never edits documents.
- **The helper** only listens on `localhost:41445`, so other computers can't reach it, and it
  refuses connections from web pages. The most anything connecting to it can do is switch
  haptics on or off. It sends nothing to the internet. It doesn't need admin rights and installs only
  into your user folder.
- **Updates are verified:** the app checks the SHA-256 checksum and that the new version is signed
  with the same certificate before installing it.
- **About HapticWebPlugin:** it's a third-party open-source plugin. Any app or web page on your
  computer can ask it to vibrate your mouse (that's how it's designed). It can't do anything else.

## Why does macOS warn the first time?

macOS checks apps downloaded from the internet against Apple's notarization service. Notarizing
requires a paid Apple Developer membership, and Snapfeel is entirely free, so macOS can't vouch
for it and asks you to confirm once in **System Settings → Privacy & Security → Open Anyway**.
After that it opens normally, and updates don't ask again.

What protects you instead:
- The app is open source: anyone can read exactly what it does.
- Every release is signed with Snapfeel's own certificate. The app's built-in updater only
  installs a new version if its checksum matches and it's signed with that same certificate,
  so nobody else can push a fake update.
- If you prefer, the [Terminal install](../README.md#install) verifies the download the same way
  and skips the warning.

## Does it slow Figma down?

No noticeable effect. The plugin only works while objects are selected and moving; with nothing
selected it idles. The helper uses no CPU while Figma is in the background.

## Which Macs and mice?

macOS 13 Ventura or later, Apple silicon or Intel. Mice: Logitech MX Master 4 and MX Master 4
for Mac, the only ones with a haptic motor as of December 2026.

## Can I use it with other mice?

No. It needs the MX Master 4's haptic motor and HapticWebPlugin.
