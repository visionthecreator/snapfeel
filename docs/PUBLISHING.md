# Publishing checklist (maintainers)

Nothing here happens automatically. Follow it in order for the first release.

## 1. Name and icon (before the first release)

- **Name:** `scripts/rename.sh "New Name"` renames the plugin, the Mac app, the bundle id, the
  docs and redraws the artwork. Figma doesn't allow its name in plugin names ("X for Figma" in
  descriptions is fine). Check that the name is free in Figma Community and on GitHub.
  After the first release, don't rename: a new bundle id makes every user grant Accessibility again.
- **Icon and cover:** edit colors or drawing in `assets/source/make-art.swift`, then run
  `scripts/build-assets.sh`. It writes `assets/icon-128.png` and `assets/cover-1920x1080.png`
  (Figma Community) and `helper/AppIcon.icns` (Mac app). You can also replace those files
  with your own designs at the same sizes.
- **Owner:** set `githubRepo` in `version.json` (`your-account/snapfeel`) and the name in `LICENSE`.

## 2. Signing identity (once)

`scripts/create-release-identity.sh` creates a free signing certificate **outside** the repo
(`../snapfeel-signing`). Back that folder up privately (password manager, encrypted drive).
Losing it means users must grant Accessibility again; leaking it lets others sign fake updates.

Optional, paid (Apple Developer Program, about US$99/year): sign with a Developer ID and notarize,
so macOS opens the app with no warning. Set `SNAPFEEL_DEVELOPER_ID` and `SNAPFEEL_NOTARY_PROFILE`
before `build-release.sh`. Decide before the first release: switching later changes the app's
signature once, and users re-grant Accessibility.

## 3. Build and test

```bash
scripts/build-release.sh
```

Produces `dist/Snapfeel.dmg`, `dist/Snapfeel-Helper.zip`, `dist/Snapfeel-Community.zip`,
`dist/SHA256SUMS`. Test the DMG on a Mac that never had Snapfeel (or a new macOS user account):
drag to Applications, Open Anyway, setup window, Accessibility, plugin import, haptics.

## 4. GitHub

1. Create a public repository named like `githubRepo`, push the code (the `.gitignore` keeps
   build output and signing material out).
2. Create a release tagged `v1.0.0`, title "Snapfeel 1.0.0", paste the CHANGELOG entry and attach
   the four files from `dist/`. The download link in the README and the app's updater use
   `releases/latest`, so they work as soon as the release is published.
3. Optional: enable Issues and add a short description and the topics `figma`, `haptics`,
   `logitech`, `mx-master`.

## 5. Figma Community

Requires the Figma desktop app and two-factor authentication on your Figma account.

1. In Figma: Plugins → Development → Import plugin from manifest… → `dist/community/manifest.json`.
2. Plugins → Manage plugins → Development → Snapfeel → ⋯ → **Publish**.
3. Fill in the form with `docs/COMMUNITY_LISTING.md`; upload `assets/icon-128.png` and
   `assets/cover-1920x1080.png`.
4. After publishing, Figma assigns a plugin ID: put it in `version.json` → `communityPluginId`,
   run `node scripts/build-plugin.mjs`, re-import `dist/community/manifest.json` and publish all
   future versions from that build. Add the Community link to the README (`COMMUNITY_LINK`).
5. Review takes from days to a couple of weeks. Do not publish `dist/companion`.

## 6. Later releases

Bump `version` in `version.json`, add a CHANGELOG entry, `scripts/build-release.sh`, new GitHub
release with the four files. Mac users get it through the in-app updater. Publish a new
Community version from Figma if the plugin changed.

---

# Figma policy review (December 2026)

Checked against Figma's plugin review guidelines, brand guidelines and plugin API docs.

| Requirement | Community plugin | Status |
|---|---|---|
| Official Plugin API only | Uses `figma.*` and `figma.ui` only | ✓ |
| No required external packages that manipulate Figma | Works fully alone; the helper is optional and published separately | ✓ (see note 1) |
| Network access declared with reasoning | `wss://local.jmw.nz:41443` + plain-language reasoning | ✓ |
| `documentAccess: "dynamic-page"` | Set | ✓ |
| Doesn't modify user files without being asked | Read-only | ✓ |
| No "Figma" in the name | Snapfeel | ✓ |
| Privacy policy if user data is processed | `PRIVACY.md` (no data leaves the computer) | ✓ |
| No developer error messages shown to users | Errors are caught; messages are written for users | ✓ |
| Performance / long-running work | Idles with no selection; samples only while moving | ⚠ note 2 |
| Works for reviewers | Needs an MX Master 4 to feel anything | ⚠ note 3 |

1. The listing mentions the helper as an optional extra with a link. If a reviewer objects,
   remove that paragraph from the description; the GitHub page still explains it.
2. "Run in background" keeps the plugin open while you work, which is its purpose. The
   description says so. Leave "Continuous sampling" off by default (it is).
3. Reviewers probably don't own the mouse. The panel's dot, the Test button and the
   "Haptics server not found" message show that the plugin works and what's missing. Say so in
   the "Notes for reviewers" field if the form offers one.

The Mac helper and the "Auto-start" plugin are not published in Community and aren't subject
to its review; they're distributed on GitHub under the MIT license. The helper uses public
macOS APIs and doesn't modify Figma's files or settings.
