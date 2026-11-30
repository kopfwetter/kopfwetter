#!/bin/sh
# Neue App-Version anlegen: setzt mobile/version.properties, committet und setzt den Tag vX.Y.Z.
# Aufruf im Wurzelverzeichnis des Repositorys:  sh mobile/scripts/release.sh 1.1.0
# Danach:  git push && git push origin v1.1.0
set -eu
V="${1:-}"
if ! printf '%s' "$V" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
  echo "Aufruf: sh mobile/scripts/release.sh X.Y.Z   (z. B. 1.1.0)"; exit 1
fi
[ -f mobile/version.properties ] || { echo "Bitte im Wurzelverzeichnis des Repositorys aufrufen."; exit 1; }
MA=${V%%.*}; R=${V#*.}; MI=${R%%.*}; PA=${R#*.}
if [ "$MI" -gt 99 ] || [ "$PA" -gt 99 ] || [ "$MA" -gt 2000 ]; then echo "Minor und Patch höchstens 99, Major höchstens 2000."; exit 1; fi
CODE=$(( MA * 10000 + MI * 100 + PA ))
OLD=$(sed -n 's/^versionCode=//p' mobile/version.properties)
if [ "$CODE" -le "$OLD" ]; then echo "Version $V ($CODE) ist nicht höher als die aktuelle ($OLD)."; exit 1; fi
if [ -n "$(git status --porcelain)" ]; then echo "Es gibt ungespeicherte Änderungen. Erst committen oder verwerfen."; exit 1; fi
if git rev-parse -q --verify "refs/tags/v$V" >/dev/null; then echo "Tag v$V gibt es schon."; exit 1; fi

for L in de-DE en-US; do
  F="fastlane/metadata/android/$L/changelogs/$CODE.txt"
  [ -f "$F" ] || echo "Hinweis: $F fehlt – ohne die Datei zeigt F-Droid für diese Version keine Änderungsnotiz."
done

sed -i.bak -e "s/^versionName=.*/versionName=$V/" -e "s/^versionCode=.*/versionCode=$CODE/" mobile/version.properties
rm -f mobile/version.properties.bak
git add mobile/version.properties
git commit -q -m "release: Kopfwetter $V"
git tag -a "v$V" -m "Kopfwetter $V"
echo "Version $V (versionCode $CODE) angelegt. Jetzt veröffentlichen mit:"
echo "  git push && git push origin v$V"
