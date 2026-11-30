# Kopfwetter bei F-Droid veröffentlichen

F-Droid baut die App selbst aus dem Quellcode und signiert sie mit einem eigenen Schlüssel. Du lieferst keine APK,
sondern eine Bauanleitung (`metadata/app.kopfwetter.yml`) im Repository
[fdroiddata](https://gitlab.com/fdroid/fdroiddata). Beschreibung, Screenshots und Änderungsnotizen liest F-Droid aus
diesem Repository (`fastlane/metadata/android/`).

## Was dafür im Code schon vorbereitet ist

| Punkt | Wo |
|---|---|
| Keine Google-Bibliotheken (kein `google-services`-Plugin, kein Firebase, keine Play Services) | `mobile/android/build.gradle`, `mobile/android/app/build.gradle` |
| Server in der App wählbar, damit kein Anti-Feature *TetheredNet* | Startbildschirm → *Server* → *Ändern* |
| Version im Quellcode lesbar (F-Droid kennt die GitLab-Variablen nicht) | `mobile/version.properties`, gesetzt von `mobile/scripts/release.sh` |
| Titel, Kurz- und Langbeschreibung, Icon, sechs Screenshots, Änderungsnotizen (Deutsch, Englisch) | `fastlane/metadata/android/de-DE/`, `en-US/` |
| Vorlage der Bauanleitung | `docs/fdroid/app.kopfwetter.yml` |

## 1. Version mit allen Änderungen veröffentlichen

F-Droid baut einen bestimmten Tag. Der muss die oben genannten Änderungen enthalten:

```bash
git switch main && git pull
git add -A && git commit -m "F-Droid: ohne Google-Services, Serverwahl, Versionsdatei, Store-Texte"
git push
sh mobile/scripts/release.sh 1.1.0
git push && git push origin v1.1.0
```

Die Pipeline baut daraus wie gewohnt APK, AAB und die iOS-Version. Das ist unabhängig von F-Droid.

## 2. Selbst prüfen, ob der Bau ohne deine Pipeline klappt

F-Droid hat weder deine CI-Variablen noch deinen Schlüssel. Der Job `android-debug` baut ohne beides; läuft er für den
Tag-Commit grün durch, stehen die Chancen gut. Zusätzlich lohnt ein Blick, ob in `mobile/android/` keine
`google-services.json` liegt.

## 3. Node-Version für die Bauanleitung festlegen

Die App braucht Node.js 22 (Capacitor 8). F-Droids Bauserver hat eine ältere Version, deshalb lädt die Anleitung das
offizielle Node-Archiv und prüft seine Prüfsumme. Auf [nodejs.org/dist/latest-v22.x](https://nodejs.org/dist/latest-v22.x/)
die aktuelle Version ablesen, dann:

```bash
V=22.X.Y   # aktuelle 22er-Version eintragen
curl -fsSL https://nodejs.org/dist/v$V/SHASUMS256.txt | grep "linux-x64.tar.xz"
```

In `docs/fdroid/app.kopfwetter.yml` `NODE_VERSION` (zweimal) durch die Version und `NODE_SHA256` durch die Prüfsumme
ersetzen.

## 4. Merge Request bei fdroiddata

1. Auf GitLab [fdroid/fdroiddata](https://gitlab.com/fdroid/fdroiddata) öffnen und **Fork** klicken (in deinen
   persönlichen Namespace).
2. Im Fork einen Branch `app.kopfwetter` anlegen und die Datei `metadata/app.kopfwetter.yml` mit dem Inhalt aus
   `docs/fdroid/app.kopfwetter.yml` anlegen (die zwei Kommentarzeilen oben dürfen weg). Das geht komplett in der
   Weboberfläche: *Code → Repository → + → New file*.
3. **Merge Request** gegen `fdroid/fdroiddata:master` öffnen, Vorlage *App inclusion* wählen und die Checkliste
   ausfüllen. In die Beschreibung gehört:
   - die App sammelt keine Daten außer verschlüsselten Einträgen auf dem gewählten Server, kein Tracking
   - die App braucht einen Kopfwetter-Server; Standard ist kopfwetter.app, ein eigener Server ist in der App einstellbar,
     der Server-Code liegt im selben Repository unter AGPL-3.0
   - ob KI beim Erstellen geholfen hat, wenn die Vorlage danach fragt
4. Die Pipeline des Merge Requests prüft Format und Lizenz und versucht den Bau. Schlägt sie fehl, steht im Job-Log,
   woran; Fixes im Kopfwetter-Repo brauchen einen neuen Tag (`release.sh 1.1.1`) und die neue Version in der Vorlage.
5. Ein F-Droid-Maintainer prüft danach von Hand. Rückfragen kommen als Kommentar im Merge Request. Das dauert oft
   einige Wochen.

Nach dem Merge erscheint Kopfwetter nach dem nächsten Baulauf unter
`https://f-droid.org/packages/app.kopfwetter/`. Diese Adresse dann in der `.env` des Servers als `FDROID_URL` eintragen,
damit die Landingpage darauf verlinkt.

## Mögliche Rückfragen der Prüfer

- **Vorgebaute Bibliotheken in `static/vendor/`** (Argon2 mit eingebettetem WebAssembly, jsPDF): Herkunft und Versionen
  stehen in `THIRD_PARTY_NOTICES.md`. Verlangt F-Droid einen Bau aus dem Quellcode, lassen sich die Dateien beim Bauen
  aus npm erzeugen statt sie mitzuliefern.
- **esbuild** bringt über npm ein vorgebautes Programm für den Bau mit. Falls das nicht akzeptiert wird, kann der
  Bündelschritt auf eine reine JavaScript-Lösung umgestellt werden.
- **Kategorie:** Die Vorlage nutzt *Sports & Health*. Schlägt ein Prüfer eine andere vor, einfach übernehmen.

## Updates

Nach der Aufnahme musst du nichts mehr einreichen. F-Droid prüft regelmäßig auf neue Tags `vX.Y.Z`, liest die Version
aus `mobile/version.properties` und baut nach. Für jede Version eine Änderungsnotiz anlegen, Dateiname ist der
versionCode:

```
fastlane/metadata/android/de-DE/changelogs/10200.txt
fastlane/metadata/android/en-US/changelogs/10200.txt
```

höchstens 500 Zeichen, dann wie gewohnt `sh mobile/scripts/release.sh 1.2.0`. Bis eine neue Version bei F-Droid
erscheint, vergehen meist einige Tage.

**Signatur:** F-Droid signiert mit eigenem Schlüssel. Wer Kopfwetter aus F-Droid installiert hat, bekommt Updates nur
von dort; eine APK aus GitLab oder Google Play lässt sich nicht darüber installieren (und umgekehrt). Später kann man
auf *reproduzierbare Builds* umstellen, dann veröffentlicht F-Droid die APK mit deiner Signatur – das ist ein eigener,
aufwendigerer Schritt.

## Screenshots erneuern

Die Bilder in `fastlane/metadata/android/*/images/phoneScreenshots/` stammen aus der Demo (Beispieldaten). Nach
größeren Änderungen an der Oberfläche neu aufnehmen; Größe 1078 × 2338 Pixel, PNG.
