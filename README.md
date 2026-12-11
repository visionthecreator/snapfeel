<p align="center"><img src="assets/icon-128.png" width="96" alt=""></p>

<h1 align="center">Snapfeel</h1>
<p align="center"><b>Feel your alignments.</b> Haptic feedback for Figma Design on the Logitech MX Master 4.</p>

---

When you move something in Figma and it lines up with another object, the center of a frame,
a layout grid column or a ruler guide, your **MX Master 4 gives a small tick** under your thumb.
You can feel alignments without looking for the pink lines.

- Free and open source (MIT). No account, no tracking, nothing leaves your computer.
- Works in the Figma desktop app on macOS and Windows. (The automatic start is Mac only.)
- Doesn't change your files: Snapfeel only reads positions while you move things.

> Snapfeel is a personal, independent project by Vision. It is not made by, affiliated with or endorsed by Figma or Logitech.

## What you need

| | |
|---|---|
| **Mouse** | **Logitech MX Master 4** or **MX Master 4 for Mac**. They're the only Logitech mice with a haptic motor; other mice (MX Master 3S, MX Anywhere…) can't vibrate. |
| **Logi Options+** | Logitech's free app for the mouse. [Download](https://www.logitech.com/software/logi-options-plus.html) |
| **HapticWebPlugin** | A free plugin for Logi Options+ that lets apps use the haptic motor. See step 1. |
| **Figma desktop app** | [Download](https://www.figma.com/downloads/). |
| **Computer** | Mac with macOS 13 Ventura or later (Apple silicon or Intel), or Windows 10/11 (Community plugin only). |

## Install

### 1. Turn on haptics for apps (HapticWebPlugin)

1. Open **Logi Options+** and click your **MX Master 4**.
2. Open **Haptic Feedback** and choose **Install and uninstall plugins**.
3. Find **Haptic Web Plugin** in the Marketplace and click **Install**.

Can't find it? Download `HapticWeb.lplug4` from the
[HapticWebPlugin releases](https://github.com/Fallstop/HapticWebPlugin/releases/latest) and double-click it.

### 2. Add Snapfeel

**On a Mac (recommended): Snapfeel starts by itself in every file.**

1. Download **[Snapfeel.dmg](https://github.com/visionthecreator/snapfeel/releases/latest/download/Snapfeel.dmg)** and open it.
2. Drag **Snapfeel Helper** onto **Applications**.
3. Open **Applications** and double-click **Snapfeel Helper**.
   The first time, macOS says it can't check the app for malicious software. That's expected
   for free apps that aren't sold through Apple ([why](docs/FAQ.md#why-does-macos-warn-the-first-time)):
   - Click **Done** (or **OK**).
   - Open the Apple menu → **System Settings** → **Privacy & Security**, scroll down to *Security*,
     click **Open Anyway** next to "Snapfeel Helper", and enter your Mac password.
4. The **setup window** guides you through the rest. Each step turns green when it's done:
   - **Haptics in Logi Options+**: checks that step 1 worked.
   - **Accessibility permission**: click **Allow…** and turn on *Snapfeel Helper*.
     [Why it needs this](docs/FAQ.md#why-does-the-helper-need-accessibility)
   - **Snapfeel plugin in Figma**: in Figma choose **Plugins → Development → Import plugin from manifest…**,
     then click **Show Plugin File** in the setup window and drag the file it shows into Figma's window.
5. Open a Figma file and drag something: you'll feel the ticks.

A hand icon stays in your menu bar: click it to turn haptics on or off, see the status, or
open the setup window again.

**On Windows, or without the helper:** install **Snapfeel** from Figma Community
<!-- COMMUNITY_LINK --> (link available after publication). Then, in each file you open:
**Plugins → Snapfeel → Run in background**.

## Use

- **Just design.** Move, resize or nudge objects; the mouse ticks when an edge or center aligns.
- **Settings:** click the indicator, or the menu-bar icon → *Snapfeel Settings…*, or *Plugins → Snapfeel → Open panel*.
  Choose which alignments you feel, the waveform for each, the tolerance and the cooldown.
  Settings are saved and shared by all your files.
- **Small indicator:** while Snapfeel runs, a tiny indicator sits in the bottom-right corner.
  Click **Settings** on it to open the panel; **–** (Minimize) in the panel shrinks it back. Drag it by its
  top bar anywhere; it remembers the place.
- **Turn it off:** the switch in the panel, or the menu-bar icon → *Haptic Feedback*.

## Update

- **Mac app:** it checks for updates once a day and asks before installing (you can turn that off
  in the setup window). Or use the menu-bar icon → **Check for Updates…**. Settings and
  permissions are kept, and the plugin in Figma updates with it.
- **Community plugin:** Figma updates it automatically.

## Uninstall

- **Mac app:** menu-bar icon → **Uninstall Snapfeel Helper…**. It removes the app, its login item,
  its settings and its Accessibility entry.
- **Plugin:** in Figma, **Plugins → Manage plugins**, find Snapfeel and remove it.
- **HapticWebPlugin:** in Logi Options+, *Haptic Feedback → Install and uninstall plugins*.

<details><summary>For people who prefer Terminal</summary>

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
