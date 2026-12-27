#!/bin/sh
# Create a new app version: sets mobile/version.properties, commits and sets the tag vX.Y.Z.
# Usage in the root directory of the repository:  sh mobile/scripts/release.sh 1.1.0
# Then:  git push && git push origin v1.1.0
set -eu
V="${1:-}"
if ! printf '%s' "$V" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "Usage: sh mobile/scripts/release.sh X.Y.Z   (e.g. 1.1.0)"; exit 1
fi
[ -f mobile/version.properties ] || { echo "Please run this in the root directory of the repository."; exit 1; }
MA=${V%%.*}; R=${V#*.}; MI=${R%%.*}; PA=${R#*.}
if [ "$MI" -gt 99 ] || [ "$PA" -gt 99 ] || [ "$MA" -gt 2000 ]; then echo "Minor and patch at most 99, major at most 2000."; exit 1; fi
CODE=$(( MA * 10000 + MI * 100 + PA ))
OLD=$(sed -n 's/^versionCode=//p' mobile/version.properties)
if [ "$CODE" -le "$OLD" ]; then echo "Version $V ($CODE) is not higher than the current one ($OLD)."; exit 1; fi
if [ -n "$(git status --porcelain)" ]; then echo "There are uncommitted changes. Commit or discard them first."; exit 1; fi
if git rev-parse -q --verify "refs/tags/v$V" >/dev/null; then echo "Tag v$V already exists."; exit 1; fi

for L in de-DE en-US; do
  F="fastlane/metadata/android/$L/changelogs/$CODE.txt"
  [ -f "$F" ] || echo "Note: $F is missing – without the file F-Droid shows no release notes for this version."
done

sed -i.bak -e "s/^versionName=.*/versionName=$V/" -e "s/^versionCode=.*/versionCode=$CODE/" mobile/version.properties
rm -f mobile/version.properties.bak
git add mobile/version.properties
git commit -q -m "release: Kopfwetter $V"
git tag -a "v$V" -m "Kopfwetter $V"
echo "Version $V (versionCode $CODE) created. Publish it now with:"
echo "  git push && git push origin v$V"
