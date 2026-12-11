#!/bin/zsh
# Gives the product a new name everywhere: plugin, Mac app, bundle id, docs, artwork.
#   scripts/rename.sh "New Name"
# Do it BEFORE the first public release: afterwards the bundle id would change, and users
# would have to grant Accessibility again (and the Figma Community name can be edited in Figma).
set -e
REPO="${0:A:h:h}"; cd "$REPO"
NEW="$1"; [[ -n "$NEW" ]] || { echo 'usage: scripts/rename.sh "New Name"'; exit 1; }
OLD=$(/usr/bin/plutil -extract pluginName raw -o - version.json)
OLDSLUG=${${OLD:l}// /-}; NEWSLUG=${${NEW:l}// /-}; NEWSLUG=${NEWSLUG//[^a-z0-9-]/}
[[ "$OLD" != "$NEW" ]] || { echo "already named $NEW"; exit 0; }
FILES=($(git ls-files 2>/dev/null || find . -type f -not -path './dist/*' -not -path './helper/build/*' -not -path './.git/*'))
for f in $FILES; do
  [[ "$f" == *.png || "$f" == *.icns || "$f" == ./scripts/rename.sh || "$f" == scripts/rename.sh ]] && continue
  grep -qI . "$f" 2>/dev/null || continue
  sed -i '' -e "s/$OLD/$NEW/g" -e "s/$OLDSLUG/$NEWSLUG/g" "$f"
done
scripts/build-assets.sh
echo "Renamed $OLD → $NEW (slug $NEWSLUG). Review with: git diff"
