# Known limitations

These come from Figma, macOS or the haptics bridge, not from bugs we can fix in Snapfeel.

## Figma

- **Plugins can't start themselves.** Without the Mac helper, you run Snapfeel once in each file
  (*Plugins → Snapfeel → Run in background*). Figma has no "always on" plugins.
- **No access to Figma's own smart guides.** Figma doesn't tell plugins when its pink guides
  appear, so Snapfeel calculates alignments itself. It matches Figma closely, but not always
  pixel for pixel (for example, with rotated objects or very dense layouts).
- **Haptics follow the selection, not the cursor.** Snapfeel reacts to what you move or resize.
- **Running the plugin again restarts it.** That's Figma's behavior; your settings are kept.
- **One plugin per tab.** Figma runs one plugin at a time in each file. Running another plugin
  stops Snapfeel in that file (the Mac helper restarts it when you come back to the tab).
- **A start that hangs inside Figma blocks plugins in that tab** ("Cannot create two CppVm
  objects"). The Mac helper avoids it and tries to recover; otherwise, close and reopen that file.
- **FigJam, Slides and Dev Mode** aren't supported, only Figma Design.

## Mac helper

- **macOS only.** On Windows, [install the plugin by itself](../README.md#2-install-on-windows).
- **Needs the Accessibility permission** to press Figma's menu (see [FAQ](FAQ.md#why-does-the-helper-need-accessibility)).
- **Depends on Figma's menus.** If Figma renames or moves the Plugins menu, the helper may need
  an update. Figma in languages other than English is supported but less tested.
- **Plugins menu fills late.** Just after Figma launches, the helper can take up to a minute to
  start the plugin in the first file.
- **Not notarized** (that requires a paid Apple Developer account, about US$99 a year). The
  first time, macOS asks you to confirm in *System Settings → Privacy & Security → Open Anyway*.
  On Macs managed by a company, that button may be hidden; ask IT, or
  [install the plugin without the helper](../README.md#2-install-on-windows).
- **The plugin is a "development" plugin.** The helper's copy of the plugin is imported into
  Figma once by hand (Figma has no way for an app to add it); Figma lists it under
  *Plugins → Development*.

## Haptics bridge (HapticWebPlugin)

- **Needs Logi Options+ running**, with HapticWebPlugin installed from its Marketplace.
- **Uses the name `local.jmw.nz`**, which points to your own computer. Some company networks,
  VPNs or DNS filters block it.
- **Any local program can trigger vibrations.** HapticWebPlugin has no access control by design.
  It can only play vibrations.
- **Fixed set of 15 waveforms.** Intensity is set in Logi Options+.
- Snapfeel depends on a third-party project. If its address or protocol changes, Snapfeel needs
  an update.
