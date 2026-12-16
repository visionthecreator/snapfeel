<p align="center"><img src="assets/icon-128.png" width="96" alt=""></p>

<h1 align="center">Snapfeel</h1>
<p align="center"><b>Feel your alignments.</b> Haptic feedback for Figma Design on the Logitech MX Master 4.</p>
<p align="center"><b>English</b> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="docs/images/demo.gif" width="720" alt="Animation: a card is dragged in Figma. When it lines up with the other cards, the mouse ticks."></p>

When you move something in Figma and it lines up with another object, the center of a frame,
a layout grid column or a ruler guide, your **MX Master 4 gives a small tick** under your thumb.
You can feel alignments without looking for the pink lines.

- Free and open source (MIT). No account, no tracking, nothing leaves your computer.
- For the Figma desktop app on **Mac** and **Windows**. (The automatic start is Mac only.)
- Doesn't change your files: Snapfeel only reads positions while you move things.

> [!NOTE]
> **Coming soon to Figma Community.** Snapfeel is in Figma's review. Until it's approved, install it
> from this page: it's the same plugin, and it's free.

> Snapfeel is a personal, independent project by Vision. It is not made by, affiliated with or endorsed by Figma or Logitech.

<!-- COMMUNITY_LINK: when approved, replace the "Coming soon" note with the link -->

## Choose your computer

| | Mac | Windows |
|---|---|---|
| **Download** | **[Snapfeel.dmg](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel.dmg)** | **[Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip)** |
| **How it starts** | By itself, in every file | You start it once in each file you open |
| **Steps** | [Step 1](#1-turn-on-haptics-for-apps-hapticwebplugin), then [Mac](#2-install-on-a-mac) | [Step 1](#1-turn-on-haptics-for-apps-hapticwebplugin), then [Windows](#2-install-on-windows) |

## What you need

| | |
|---|---|
| **Mouse** | **Logitech MX Master 4** or **MX Master 4 for Mac**. They're the only Logitech mice with a haptic motor; other mice (MX Master 3S, MX Anywhere…) can't vibrate. |
| **Logi Options+** | Logitech's free app for the mouse. [Download](https://www.logitech.com/software/logi-options-plus.html) |
| **Figma desktop app** | Not the browser version. [Download](https://www.figma.com/downloads/) |
| **Computer** | Mac with macOS 13 Ventura or later (Apple silicon or Intel), or Windows 10/11. |

## Install

### 1. Turn on haptics for apps (HapticWebPlugin)

This step is the same on Mac and Windows. *Haptic Web Plugin* is a free add-on for Logi Options+
that lets apps like Snapfeel make the mouse vibrate.

**1.** Open **Logi Options+**, click your **MX Master 4** and choose **Haptic Feedback** ①.
Then click the **Haptic Feedback** box next to the mouse ②.

<img src="docs/images/logi-1-haptic-feedback.png" width="720" alt="Logi Options+, MX Master 4 page: 1, Haptic Feedback in the left menu; 2, the Haptic Feedback box over the mouse.">

**2.** In the panel that opens, check that **Haptic Feedback** is on. Open the section about haptics
for app plugins and click **Install and uninstall plugins** ③.

<img src="docs/images/logi-2-install-plugins.png" width="720" alt="Haptic Feedback settings panel: 3, Install and uninstall plugins.">

**3.** Click the Marketplace button at the bottom ④, find **Haptic Web Plugin** and click **Install**.

<img src="docs/images/logi-3-marketplace.png" width="720" alt="Plugin list: 4, the Marketplace button at the bottom. Haptic Web Plugin appears here once installed.">

When it's done, **Haptic Web Plugin** appears in the list, as in the picture.
(These screenshots are in Spanish; the buttons are in the same place in every language.)

**Can't find it in the Marketplace?** Download `HapticWeb.lplug4` from the
[HapticWebPlugin releases](https://github.com/Fallstop/HapticWebPlugin/releases/latest) and double-click it.

**Want to check it?** Open [haptics.jmw.nz](https://haptics.jmw.nz) and try a vibration.

### 2. Install on a Mac

**1. Download** **[Snapfeel.dmg](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel.dmg)**, open it
and drag **Snapfeel Helper** onto **Applications**.

<img src="docs/images/mac-1-drag-to-applications.png" width="560" alt="Illustration: drag Snapfeel Helper onto the Applications folder.">

**2. Open it the first time.** In **Applications**, double-click **Snapfeel Helper**. macOS says it
can't verify the app. That's expected for free apps that aren't registered with Apple
([why](docs/FAQ.md#why-does-macos-warn-the-first-time)). You only do this once:

- Click **Done** ① (not *Move to Trash*).
- Open the Apple menu → **System Settings** → **Privacy & Security** and scroll down to *Security*.
- Next to "Snapfeel Helper", click **Open Anyway** ② and enter your Mac password.

<img src="docs/images/mac-2-open-anyway.png" width="720" alt="Illustration: 1, click Done in the warning; 2, click Open Anyway in Privacy and Security.">

**3. Follow the setup window.** It opens by itself, and each step turns **green** when it's ready.
Step 1 of the window is the one you already did.

<img src="docs/images/setup-window.png" width="560" alt="Snapfeel's setup window with three steps: Haptics in Logi Options+, Accessibility permission and Snapfeel plugin in Figma.">

**4. Give the Accessibility permission.** In the setup window click **Allow…**, then turn on
**Snapfeel Helper** in the list. It lets the app open Figma's Plugins menu for you
([why](docs/FAQ.md#why-does-the-helper-need-accessibility)).

<img src="docs/images/mac-3-accessibility.png" width="560" alt="Illustration: turn on the switch next to Snapfeel Helper in Accessibility.">

**5. Add the plugin to Figma.** You do this only once:

- Open any design file in the Figma desktop app.
- In the menu bar choose **Plugins** ① → **Development** ② → **Import plugin from manifest…** ③.
  A window opens asking for a file.
- In Snapfeel's setup window click **Show Plugin File**. Finder shows a file called `manifest.json`.
- Drag that file into Figma's window and click **Open**.

<img src="docs/images/figma-import-manifest.png" width="560" alt="Figma menu: 1, Plugins; 2, Development; 3, Import plugin from manifest.">

**6. Try it.** In a Figma file, drag an object until it lines up with another one: you'll feel the tick.

From now on Snapfeel starts by itself in every file. A hand icon stays in your menu bar: click it to
turn haptics on or off, see the status or open the setup window again.

### 2. Install on Windows

You don't need Figma Community: the Figma desktop app can load the plugin from a folder.

> [!IMPORTANT]
> Everything Snapfeel uses supports Windows, but we haven't been able to test these steps on a
> Windows PC yet. If something doesn't match, please [tell us](https://github.com/visionthecreator/snapfeel/issues).

**1. Download** **[Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip)**.

**2. Unzip it into a folder you'll keep**, for example `Documents\Snapfeel`: right-click the file →
**Extract All…**. Figma reads the plugin from that folder, so don't delete or move it later.
Inside you'll see three files; the one you need is `manifest.json`.

<img src="docs/images/windows-unzipped-folder.png" width="640" alt="Illustration: the unzipped Snapfeel folder with code.js, manifest.json and ui.html. manifest.json is highlighted.">

**3. Add it to Figma.** You do this only once. Open any design file in the Figma desktop app, click the
**Figma logo** (top left) → **Plugins** → **Development** → **Import plugin from manifest…**
and choose that `manifest.json`.

**4. Start it.** In each file you open: Figma logo → **Plugins** → **Development** ① → **Snapfeel** ② →
**Run in background** ③.

<img src="docs/images/figma-run-in-background.png" width="720" alt="Figma menu, captured on a Mac: 1, Development; 2, Snapfeel; 3, Run in background.">

(Captured on a Mac; on Windows the same items are inside the Figma logo menu.)

**5. Try it.** Drag an object until it lines up with another one: you'll feel the tick.

This also works on a Mac if you'd rather not install the helper app.

## Use

- **Just design.** Move, resize or nudge objects; the mouse ticks when an edge or center aligns.
- **Small indicator:** while Snapfeel runs, a tiny indicator sits in the bottom-right corner. Drag it by
  its top bar anywhere; it remembers the place. Click **Settings** on it to open the panel.

<img src="docs/images/snapfeel-panel.png" width="330" alt="Snapfeel's settings panel: 1, on/off switch; 2, Test button; 3, alignments and their vibration; 4, tolerance and cooldown.">

| | What it does |
|---|---|
| ① **Switch** | Turns haptics on or off. The **–** next to it shrinks the panel back to the indicator. |
| ② **Test** | Sends one vibration. The dot next to *Snapfeel* is **green** when the mouse is connected. |
| ③ **Alignments** | Choose which alignments you feel and the vibration for each. |
| ④ **Tolerance and cooldown** | How close counts as aligned, and the minimum time between ticks. |

Settings are saved and shared by all your files.

## It doesn't vibrate?

1. Open **Logi Options+**: it must be running.
2. In Snapfeel's panel, click **Test**.
   - **You feel it:** all good. Check that the alignment you expect is turned on.
   - **You don't, and the dot is red:** repeat [step 1](#1-turn-on-haptics-for-apps-hapticwebplugin).
3. Still nothing? See [Troubleshooting](docs/TROUBLESHOOTING.md).

## Update

- **Mac app:** it checks for updates once a day and asks before installing (you can turn that off
  in the setup window). Or use the menu-bar icon → **Check for Updates…**. Settings and
  permissions are kept, and the plugin in Figma updates with it.
- **Windows, or without the helper:** download the new
  [Snapfeel-Community.zip](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel-Community.zip) and replace the files in the same folder.
  Then run Snapfeel again in Figma.

## Uninstall

- **Mac app:** menu-bar icon → **Uninstall Snapfeel Helper…**. It removes the app, its login item,
  its settings and its Accessibility entry.
- **Plugin:** in Figma, **Plugins → Manage plugins**, find Snapfeel and remove it. On Windows, then
  delete the folder.
- **HapticWebPlugin:** in Logi Options+, *Haptic Feedback → Install and uninstall plugins*.

<details><summary>For people who prefer Terminal (Mac)</summary>

Install or update: `curl -fsSL https://raw.githubusercontent.com/visionthecreator/snapfeel/main/scripts/install.sh | bash`
Uninstall: `curl -fsSL https://raw.githubusercontent.com/visionthecreator/snapfeel/main/scripts/uninstall.sh | bash`
The script verifies the checksum and signature, and avoids the first-launch warning.
</details>

## Help

- [Troubleshooting](docs/TROUBLESHOOTING.md): no vibration, the plugin doesn't start, permission questions.
- [FAQ](docs/FAQ.md): how it works, privacy, security.
- [Known limitations](docs/LIMITATIONS.md)
- Found a bug? [Open an issue](https://github.com/visionthecreator/snapfeel/issues).

## Privacy

Snapfeel collects nothing. It talks only to two programs on your own computer: HapticWebPlugin
(to make the mouse tick) and, on Mac, Snapfeel Helper. The Mac app's only internet access is a
daily update check on GitHub, which you can turn off.
Details in [PRIVACY.md](PRIVACY.md).

## For developers

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for the architecture, building, tests and releases.

## Credits

- [HapticWebPlugin](https://github.com/Fallstop/HapticWebPlugin) by Jasper M-W (MIT): the bridge between apps and the MX Master 4 motor.
  See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- Figma is a trademark of Figma, Inc. Logitech, Logi, MX Master and Logi Options+ are trademarks of Logitech.

## License

[MIT](LICENSE) © 2026 Vision
