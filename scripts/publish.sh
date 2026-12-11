#!/bin/zsh
# Makes a prepared release public (only after the owner approves it):
#
#   scripts/publish.sh v1.2.0
#
# - GitHub: the draft release becomes the latest release. From that moment the README's
#   download link serves the new Snapfeel.dmg and installed apps offer the update (daily check).
# - The repository is made public the first time, if it is still private.
# - Figma Community can't be published from a script (Figma has no API for it): this prints
#   the remaining steps, which are done in the Figma desktop app.
set -e
REPO="${0:A:h:h}"; cd "$REPO"
export PATH="$HOME/.local/bin:$PATH"
V() { /usr/bin/plutil -extract "$1" raw -o - version.json; }
SLUG=$(V githubRepo); TAG="${1:-v$(V version)}"

gh release view "$TAG" --repo "$SLUG" >/dev/null || { echo "No release $TAG. Run scripts/release.sh first."; exit 1; }
if [[ "$(gh repo view "$SLUG" --json visibility --jq .visibility)" != PUBLIC ]]; then
  gh repo edit "$SLUG" --visibility public --accept-visibility-change-consequences
  echo "repository is now public: https://github.com/$SLUG"
fi
gh release edit "$TAG" --repo "$SLUG" --draft=false --latest
echo "published: https://github.com/$SLUG/releases/tag/$TAG"

# Check what users will get.
sleep 2
LATEST=$(gh api "repos/$SLUG/releases/latest" --jq .tag_name)
[[ "$LATEST" == "$TAG" ]] && echo "update feed now serves $TAG ✓" || echo "WARNING: latest release is $LATEST"

cat <<TXT

Figma Community (only if the plugin changed in this release):
  1. Figma desktop → Plugins → Manage plugins → Development → $(V pluginName)
     (imported once from $REPO/dist/community/manifest.json; it already has this version's files)
  2. ⋯ → Publish new version → paste the changelog → Publish.
TXT
