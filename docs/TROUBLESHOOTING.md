# Troubleshooting

Start with the **hand icon in your menu bar** (Mac helper). Its menu shows what's working:

| The menu says | What to do |
|---|---|
| *HapticWebPlugin: not found* | See [No vibration at all](#no-vibration-at-all). |
| *Needs Accessibility permission* | See [Accessibility permission](#accessibility-permission). |
| *Figma is not open* / *Waiting for a Figma document* | Open a design file in the Figma desktop app. |
| *Close and reopen this Figma tab to start* | See [An error occurred while running this plugin](#an-error-occurred-while-running-this-plugin). |
| *Active in N documents* | All good. |

In Figma, the Snapfeel panel's dot is **green** when connected to the mouse, **red** when not.

## No vibration at all

If you imported the plugin from a folder, Snapfeel's menu is under **Plugins → Development → Snapfeel**.

1. **Is it an MX Master 4?** Only that model has a haptic motor.
2. **Is Logi Options+ running?** HapticWebPlugin lives inside it. Open Logi Options+ once.
3. **Is HapticWebPlugin installed?** Logi Options+ → MX Master 4 → *Haptic Feedback* →
   *Install and uninstall plugins* → *Haptic Web Plugin*.
4. **Is haptic feedback on in Logi Options+?** Its intensity must not be zero.
5. **Test it:** Plugins → Snapfeel → *Open panel* → **Test**. You should feel a pulse.
6. **Is Snapfeel switched on?** The switch at the top of the panel, or the menu-bar icon → *Haptic Feedback*.
7. **Company network or VPN?** Snapfeel connects to `local.jmw.nz`, a name that points back to
   your own computer (127.0.0.1). Some company DNS filters block such names. Ask IT to allow
   `local.jmw.nz`, or try without the VPN.
8. **Figma in the browser?** Browsers may block the connection to a local program. Use the desktop app.

## It vibrates, but not where I expect

- Open the panel and check which alignments are turned on, and on which axis.
- **Tolerance** is in screen pixels: a bigger value catches alignments sooner.
- **Cooldown** stops repeated ticks on the same line; lower it for quicker repeats.
- Snapfeel follows the selected objects. With nothing selected there's nothing to align.

## The plugin doesn't start by itself (Mac helper)

- The helper starts Snapfeel by clicking Figma's menu **Plugins → Development → Snapfeel (Auto-start)
  → Start automatically**, so that menu item must exist:
  - Did you import the plugin? Menu-bar icon → *Set Up Snapfeel…* → step 3 shows how, and
    **Show Plugin File** reveals the file to import.
- Right after Figma opens, its Plugins menu can take up to a minute to fill in. The helper keeps
  trying while Figma is in front.
- Menu-bar icon → **Start in Current Document** forces a start in the open file.
- Is the helper running? You should see the hand icon. If not, open **Snapfeel Helper** from
  *Applications*.
- Is Figma in another language? The helper looks for the plugin in every menu, but if it still
  fails, open an issue with your Figma language.

## "An error occurred while running this plugin"

Figma shows this when an earlier start is stuck in that tab (its console says *Cannot create two
CppVm objects at the same time*). Up to version 1.0.1 the Mac helper could cause it by starting
Snapfeel while a file was still loading: update to 1.0.2 or later.

To fix a tab that already shows it, close that tab and open the file again.

## Accessibility permission

The helper needs it only to click Figma's menu for you ([why](FAQ.md#why-does-the-helper-need-accessibility)).

1. **System Settings → Privacy & Security → Accessibility.**
2. Turn on **Snapfeel Helper**. If it's not listed, click **+** and choose it in *Applications*.
3. If it's on but the menu still says *Needs Accessibility permission*: select it, click **−**
   to remove it, quit Snapfeel Helper, open it again and click **Allow…** in the setup window.

macOS keeps the permission across updates. It only asks again if you install a copy signed
differently (for example, one you built yourself).

## "Snapfeel Helper can't be opened" / "can't check it for malicious software"

That's the first-launch check for apps that aren't notarized. Open System Settings →
Privacy & Security, scroll to *Security* and click **Open Anyway** (it appears for about an hour
after you tried to open the app). See [why](FAQ.md#why-does-macos-warn-the-first-time).

## "Move Snapfeel Helper to Applications first"

You opened it from the disk image or Downloads. Drag it into Applications, eject the disk image,
and open it from Applications.

## "Plugin error" messages

Snapfeel recovers by itself from deleted objects and closed panels. If an error persists:

- Close the file's tab and open it again (this resets Figma's plugin engine for that tab).
- Please [open an issue](https://github.com/visionthecreator/snapfeel/issues) with the exact message.

## Collect information for a bug report

- Plugins → Snapfeel → *Open panel* → **Diagnostics ▸** (copy the numbers).
- Helper log: `~/Library/Logs/Snapfeel Helper.log`
- Your macOS, Figma and Logi Options+ versions.
