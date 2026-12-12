# Changelog

Add changes under "Unreleased" as you make them; `scripts/release.sh` turns it into the next version.

## Unreleased

## 1.0.2 — 2026-12-12

- Fixed "An error occurred while running this plugin" when opening a file (Mac helper). The helper
  could start Snapfeel while Figma was still loading the document, which left that start hanging
  inside Figma, and every later try in that tab failed. It now waits until the document is ready.
- If a start still hangs, the helper cancels it and tries again by itself. If that doesn't work it
  stops, instead of repeating the error, and the menu-bar icon tells you to reopen the tab.
- Only one start at a time, and no more needless restarts when several tabs have the same name
  (for example, several "Untitled").

## 1.0.1 — 2026-12-11

- The indicator now starts in the bottom-right corner, 12 px from the right and bottom edges,
  and stays there when the Figma window is resized. A spot you choose by dragging is still remembered.
- Clear **–** (Minimize) button in the panel: it returns to the indicator instantly, at the same
  spot, without restarting the plugin or touching the haptic connection. Figma's × still closes Snapfeel.
  The compact-panel toggle is now **↕**.

## 1.0.0 — first public release

- Haptic ticks on the MX Master 4 when the selection aligns with: object edges and centers,
  frame edges and center, equal spacing, layout grid columns, uniform grids and ruler guides.
- Separate waveform per alignment type, per-axis toggles, tolerance, cooldown, continuous
  low-latency sampling.
- Settings panel, background mode, and a small movable indicator that remembers its position:
  click it to open the settings in place, ⤓ to collapse it again.
- Recovers automatically from deleted objects and closed panels during long sessions.
- Optional Snapfeel Helper for macOS: auto-start in every file, menu-bar switch and status,
  launch at login, "Snapfeel Settings…" opens the running plugin's panel, setup guide, signed in-app updates, one-click uninstall. Distributed as a
  disk image (no Terminal needed).
