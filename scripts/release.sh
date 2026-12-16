#!/bin/zsh
# Prepares a release end to end, WITHOUT making it public:
#
#   scripts/release.sh patch|minor|major      (or an explicit version: scripts/release.sh 1.2.0)
#   scripts/release.sh --current              (release the version already in version.json)
#
#  1. tests (any failure stops everything)
#  2. version.json bumped; CHANGELOG "## Unreleased" becomes "## X.Y.Z — date"
#  3. signed build: Snapfeel.dmg, Snapfeel-Helper.zip, Snapfeel-Community.zip, SHA256SUMS
#  4. your local copy updated (scripts/dev-install.sh), so you test exactly what ships
#  5. commit "Release vX.Y.Z", tag, push
#  6. GitHub release created as a DRAFT with the changelog and the four files
#
# Nothing is visible to users until scripts/publish.sh (GitHub) and the Figma publish step.
set -e
REPO="${0:A:h:h}"; cd "$REPO"
export PATH="$HOME/.local/bin:$PATH"
V() { /usr/bin/plutil -extract "$1" raw -o - version.json; }
SLUG=$(V githubRepo); OLD=$(V version)

case "${1:-}" in
  patch|minor|major)
    IFS=. read -r MA MI PA <<< "$OLD"
    case $1 in patch) PA=$((PA+1));; minor) MI=$((MI+1)); PA=0;; major) MA=$((MA+1)); MI=0; PA=0;; esac
    NEW="$MA.$MI.$PA";;
  --current) NEW="$OLD";;
  [0-9]*.[0-9]*.[0-9]*) NEW="$1";;
  *) echo "usage: scripts/release.sh patch|minor|major|X.Y.Z|--current"; exit 1;;
esac
TAG="v$NEW"
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && { echo "tag $TAG already exists"; exit 1; }
command -v gh >/dev/null || { echo "GitHub CLI (gh) not found in ~/.local/bin"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Not signed in to GitHub: gh auth login"; exit 1; }

echo "== $OLD → $NEW"
echo "== 1. tests"
for t in tests/*.mjs; do node "$t" plugin/code.js | tail -1 | grep -q PASS || { echo "FAILED: $t — nothing changed"; exit 1; }; echo "  ok  $t"; done

echo "== 2. version and changelog"
NOTES=$(awk '/^## Unreleased/{f=1;next} /^## /{f=0} f' CHANGELOG.md | sed '/^[[:space:]]*$/d')
if [[ "$NEW" != "$OLD" || -n "$NOTES" ]]; then
  [[ -n "$NOTES" ]] || { echo "CHANGELOG.md has no entries under '## Unreleased'. Add what changed first."; exit 1; }
  sed -i '' "s/\"version\": \"$OLD\"/\"version\": \"$NEW\"/" version.json
  sed -i '' "s/^## Unreleased.*/## Unreleased\\
\\
## $NEW — $(date +%Y-%m-%d)/" CHANGELOG.md
else
  NOTES=$(awk -v v="## $NEW" 'index($0,v)==1{f=1;next} /^## /{f=0} f' CHANGELOG.md | sed '/^[[:space:]]*$/d')
fi

echo "== 3. build"
scripts/build-release.sh 2>&1 | grep -E "FAILED|pins|ready|error" || true
[[ -f "dist/$(V pluginName).dmg" ]] || { echo "build failed"; exit 1; }

echo "== 4. update your local copy"
if [[ -f local.config.json ]]; then scripts/dev-install.sh | tail -2; else echo "  (no local.config.json: skipped)"; fi

echo "== 5. commit, tag, push"
git add -A
git commit -q -m "Release $TAG

$NOTES" || true
git tag -a "$TAG" -m "$(V pluginName) $NEW"
git push -q origin HEAD "$TAG"

echo "== 6. draft GitHub release"
{
  echo "$NOTES"; echo
  echo "**Mac:** download **$(V pluginName).dmg** below, drag *$(V helperName)* to Applications and open it. Already installed? The app updates itself."
  echo "**Windows (or Mac without the app):** download **Snapfeel-Community.zip** below and follow the [Windows steps](https://github.com/$(V githubRepo)#2-install-on-windows). Coming soon to Figma Community."
  echo; echo "See the [README](https://github.com/$SLUG#readme) for requirements and help."
} > "$TMPDIR/snapfeel-notes.md"
gh release create "$TAG" --repo "$SLUG" --draft --title "$(V pluginName) $NEW" --notes-file "$TMPDIR/snapfeel-notes.md" \
  "dist/$(V pluginName).dmg" dist/Snapfeel-Helper.zip dist/Snapfeel-Community.zip dist/SHA256SUMS
echo
echo "Draft ready: https://github.com/$SLUG/releases (not public yet)."
echo "Next: review it, then  scripts/publish.sh $TAG  and publish the Community update from Figma (docs/MAINTENANCE.md)."
