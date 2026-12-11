# Maintenance and updates

How Snapfeel is developed, tested and released. Written so work can continue from a new
conversation or by a new maintainer: read this file first.

## One source, three builds

Everything is built from this repository. Never edit the installed copies directly.

| Build | Made by | Who uses it | Identity |
|---|---|---|---|
| **Community plugin** | `scripts/build-plugin.mjs` → `dist/community` | Figma Community users | plugin id in `version.json` (`communityPluginId`) |
| **Mac app + Auto-start plugin** | `scripts/build-release.sh` → `dist/Snapfeel.dmg` | GitHub users | bundle `io.github.snapfeel.helper`, release certificate |
| **Your local copy** | `scripts/dev-install.sh` | the maintainer, to try changes | from `local.config.json` (git-ignored) |

The local copy keeps the maintainer's existing identity so nothing has to be granted again:
on the original maintainer's Mac it is `local.figmahaptics.helper` (installed at
`~/Applications/Figma Haptics Helper.app`, signed with the identity in
`~/Documents/Figma Haptics/Helper/signing`), and the plugin "Snapfeel (Local)" is written to
`~/Documents/Figma Haptics/Plugin`, which Figma imported once. It never updates itself from
GitHub. `dev-install.sh` backs up the previous copy, checks that the helper starts with its
Accessibility permission, and rolls back automatically if not.

## Day-to-day development

1. Change the code (`plugin/`, `helper/Sources/`).
2. Add a line to `CHANGELOG.md` under **## Unreleased** describing the change for users.
3. Add or update a test in `tests/` when the change affects behavior.
4. `scripts/dev-install.sh`: runs all tests, builds, installs your local copy. Figma
   hot-reloads the plugin; the helper restarts.
5. Try it in Figma. Repeat.

Commit as you go (`git commit`); push whenever you like (`git push`). Pushing alone publishes
nothing to users.

## Releasing ("Publicá una nueva actualización")

1. **Prepare** (nothing becomes public):
   ```bash
   scripts/release.sh patch      # 1.0.0 → 1.0.1 (fixes); minor = new features; major = big changes
   ```
   Tests → version bump → changelog dated → signed DMG/zip → local copy updated → commit, tag,
   push → **draft** GitHub release with notes and files.
2. **Review** the draft at https://github.com/visionthecreator/snapfeel/releases.
3. **Publish** (only with the owner's approval):
   ```bash
   scripts/publish.sh v1.0.1
   ```
   The release becomes "latest": the README's download link serves the new DMG, and installed
   Mac apps find it at their next daily check (or *Check for Updates…*). They download it,
   verify checksum + signature, replace themselves and relaunch; permissions and settings stay.
4. **Figma Community**, if the plugin changed: in the Figma desktop app, Plugins → Manage
   plugins → Development → **Snapfeel** (imported once from `dist/community/manifest.json`,
   which release.sh has already rebuilt) → ⋯ → **Publish new version**, paste the changelog.
   Figma has no API for this, so it's always this one manual step (Claude can do it through
   computer use with the owner's approval). Figma may review updates before users get them.

## What not to break

Every release must keep these working; the tests and `dev-install.sh` check most of them:

- Haptic engine and waveforms (`tests/enginetest2.mjs`, `clocktest.mjs`)
- Deleted nodes and UI lifecycle never crash the plugin (`removaltest.mjs`, `uilifecycletest.mjs`)
- Indicator: click → settings, – (Minimize) → back to the remembered spot; default 12 px from the bottom-right corner (`indicatortest.mjs`)
- Preferences persist (plugin `clientStorage`; the plugin id must never change)
- Auto-start and Accessibility permission (bundle id and signing certificate must never change)

## Important files outside the repository (never commit)

| Path | What | If lost |
|---|---|---|
| `../snapfeel-signing/` | release signing certificate + key | users must re-grant Accessibility after the next update; keep a private backup |
| `local.config.json` | local copy settings | recreate from this document |
| `~/Documents/Figma Haptics/Helper/signing/` | the local copy's identity | the local helper needs Accessibility again |
| `~/Documents/Figma Haptics/Copias de seguridad/` | backups (latest local install in `ultima-instalacion-local`) | — |

## Tools

- GitHub CLI: `~/.local/bin/gh` (account `visionthecreator`). Pushing workflow files needs the
  `workflow` scope: `gh auth refresh -s workflow`.
- Node.js 18+, Xcode Command Line Tools (`swiftc`), no other dependencies.

## Accounts and ids

- GitHub repository: `visionthecreator/snapfeel` (`version.json` → `githubRepo`)
- Figma Community plugin id: `1713332795207242868` (`version.json` → `communityPluginId`); the
  Development entry "Snapfeel" in Figma points to `dist/community` (imported 2026-12-11)
- License holder: Vision
