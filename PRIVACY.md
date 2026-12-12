# Privacy Policy

_Last updated: December 11, 2026_

Snapfeel (the Figma plugin and the optional Snapfeel Helper for macOS) **does not collect,
store, sell or send any personal data or design content**. There are no accounts, analytics,
cookies, ads or crash reporters.

## What the plugin reads

While it runs, the plugin reads the position and size of the selected objects and of nearby
objects, frames, layout grids and ruler guides in the open page. It uses them only in memory, to
detect alignments. It never edits your files.

It saves your Snapfeel settings and the position of its small indicator with Figma's
`clientStorage`, which stays on your computer.

## Network connections

All connections stay on your own computer:

| To | Why | What is sent |
|---|---|---|
| `wss://local.jmw.nz:41443` (resolves to 127.0.0.1) | HapticWebPlugin, which plays vibrations on your mouse | One number (0–14) per vibration |
| `ws://localhost:41445` (Auto-start version only) | Snapfeel Helper on your Mac | The on/off switch, the open file's name and the indicator's position, so the helper knows where the plugin runs |

Nothing is sent to Snapfeel's authors or any other server.

## Snapfeel Helper (macOS)

The helper uses the macOS Accessibility permission only on Figma: to read its menus, document
tabs, window size and on-screen controls (to know when a document is ready or a start got stuck), and
to press the plugin's menu item or, if a start hangs, the Cancel button of Snapfeel's own bar. It writes a local log to
`~/Library/Logs/Snapfeel Helper.log` (file names and events, never design content), which you
can delete at any time. Its only internet connection is the update check: once a day (or when you choose *Check for
Updates…*) it asks GitHub (`api.github.com`) for the latest Snapfeel release, and downloads it
from GitHub if you accept. That request carries no information about you beyond what any web
request does (your IP address, seen by GitHub). Turn automatic checks off in the setup window.

## Contact

Questions: open an issue at https://github.com/visionthecreator/snapfeel/issues
