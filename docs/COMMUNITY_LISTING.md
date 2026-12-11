# Figma Community listing (copy for the publish form)

Publish from the **Figma desktop app**: Plugins → Manage plugins → Development → Snapfeel →
⋯ → Publish. Import `dist/community/manifest.json` first (run `node scripts/build-plugin.mjs`).
Figma assigns the plugin ID on first publish: save it in `version.json` → `communityPluginId`,
rebuild, and always publish updates from that build.

**Name**
Snapfeel

**Tagline** (max 100 characters)
Feel alignments with haptic ticks on the Logitech MX Master 4 while you design.

**Category**
Design tools

**Description**

Feel your alignments. When you move or resize something and it lines up with another object,
a frame's center, a layout grid column or a ruler guide, your Logitech MX Master 4 gives a small
tick under your thumb.

WHAT YOU NEED
• A Logitech MX Master 4 (the only mouse with a haptic motor)
• Logi Options+ with the free HapticWebPlugin (MX Master 4 → Haptic Feedback → Install and uninstall plugins)
• The Figma desktop app

HOW TO USE
1. Plugins → Snapfeel → Run in background
2. Move things around and feel the ticks
3. Plugins → Snapfeel → Open panel to choose which alignments you feel, the waveform for each, tolerance and cooldown

FEATURES
• Object edges and centers, frame edges and center, equal spacing, layout grids, uniform grids, ruler guides
• Different waveform for each alignment type
• Per-axis toggles, tolerance and cooldown
• Small movable indicator while it runs in the background
• Settings are saved for all your files

PRIVACY
Nothing leaves your computer. Snapfeel talks only to HapticWebPlugin on your own machine
(local.jmw.nz points to 127.0.0.1). It reads positions to detect alignments and never edits your files.

On a Mac you can also start Snapfeel automatically in every file with the free, open-source
Snapfeel Helper: https://github.com/visionthecreator/snapfeel (optional; this plugin works fully without it).

Snapfeel is free and open source (MIT), a personal project by Vision, not affiliated with Figma or Logitech.
Haptics bridge: HapticWebPlugin by Jasper M-W.

**Support contact**
https://github.com/visionthecreator/snapfeel/issues

**Network access** (shown on the listing; comes from the manifest)
Domain: `wss://local.jmw.nz:41443`. Reasoning: see `scripts/build-plugin.mjs`.

**Data security disclosure** (optional form): the plugin does not collect, store or transmit
user data; no third-party services; no authentication.

**Assets**
- Icon: `assets/icon-128.png` (128 × 128)
- Cover: `assets/cover-1920x1080.png` (1920 × 1080)

**Publishing requirements:** two-factor authentication on the Figma account; review takes from a
few days to a couple of weeks.
