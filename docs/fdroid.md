# Kopfwetter bei F-Droid veröffentlichen

F-Droid baut die App selbst aus dem Quellcode. Weil Kopfwetter **reproduzierbar** gebaut wird, vergleicht F-Droid seinen
Bau mit der signierten APK von deiner GitLab-Release-Seite und veröffentlicht bei Gleichheit **deine** Signatur. So können
Nutzer zwischen F-Droid und der GitLab-APK wechseln. Du lieferst trotzdem keine APK ein, sondern eine Bauanleitung (`metadata/app.kopfwetter.yml`) im Repository
[fdroiddata](https://gitlab.com/fdroid/fdroiddata). Beschreibung, Screenshots und Änderungsnotizen liest F-Droid aus
diesem Repository (`fastlane/metadata/android/`).

## Was dafür im Code schon vorbereitet ist

| Punkt | Wo |
|---|---|
| Keine Google-Bibliotheken (kein `google-services`-Plugin, kein Firebase, keine Play Services) | `mobile/android/build.gradle`, `mobile/android/app/build.gradle` |
| Server in der App wählbar, damit kein Anti-Feature *TetheredNet* | Startbildschirm → *Server* → *Ändern* |
| Version im Quellcode lesbar (F-Droid kennt die GitLab-Variablen nicht) | `mobile/version.properties`, gesetzt von `mobile/scripts/release.sh` |
| Titel, Kurz- und Langbeschreibung, Icon, sechs Screenshots, Änderungsnotizen (Deutsch, Englisch) | `fastlane/metadata/android/de-DE/`, `en-US/` |
| Gleiche Bauumgebung wie F-Droid (Debian trixie, Debian-OpenJDK 21, identisches Node-Archiv) | `.gitlab-ci.yml`, Vorlage `.android` |
| APK ohne verschlüsselte Abhängigkeitsdaten, Git-Infos und Baseline-Profile (sonst nicht bytegleich) | `mobile/android/app/build.gradle` |
| Feste Download-Adresse je Version: `…/-/releases/vX.Y.Z/downloads/kopfwetter-X.Y.Z.apk` | Job `android-gitlab-release` |
| Vorlage der Bauanleitung | `docs/fdroid/app.kopfwetter.yml` |

## 1. Version mit allen Änderungen veröffentlichen

F-Droid baut einen bestimmten Tag. Der muss die oben genannten Änderungen enthalten:

```bash
git switch main && git pull
git add -A && git commit -m "F-Droid: Reproducible Builds"
git push
sh mobile/scripts/release.sh 1.1.1
git push && git push origin v1.1.1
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

Außerdem verlangt F-Droid im Feld `commit` den vollständigen Commit-Hash statt des Tags:

```bash
git rev-list -n 1 v1.1.1
```

Die Ausgabe (40 Zeichen) statt `FULL_COMMIT_HASH` eintragen. Bei automatischen Updates trägt F-Droid den Hash selbst ein.

### Signatur-Fingerabdruck eintragen

`AllowedAPKSigningKeys` ist der SHA-256-Fingerabdruck deines Signaturzertifikats, klein geschrieben und ohne
Doppelpunkte:

```bash
keytool -list -v -keystore ~/Sicher/kopfwetter/kopfwetter-release.jks -alias kopfwetter \
  | sed -n 's/.*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f'
```

Die Ausgabe (64 Zeichen) statt `SIGNING_KEY_SHA256` eintragen. Der Fingerabdruck ist öffentlich und kein Geheimnis.

### Reproducible Builds vorab testen

Die Pipeline deines `fdroiddata`-Forks baut auch ohne Merge Request: Datei im Fork committen und die Pipeline des
Branches ansehen. Im Job `fdroid build` steht am Ende, ob die APK mit der von der Release-Seite übereinstimmt
(`… is identical` / `verified`). Unterscheiden sie sich, listet das Log die abweichenden Dateien im APK – dieses Log
brauche ich dann.

Häufige Ursachen für Abweichungen und was hier schon dagegen getan ist:

| Ursache | Gegenmaßnahme |
|---|---|
| anderes JDK oder andere Node-Version | CI nutzt Debian trixie mit Debian-OpenJDK 21 und dasselbe Node-Archiv wie das Rezept. Neue Node-Version → in `.gitlab-ci.yml` **und** im Rezept ändern. |
| verschlüsselte Abhängigkeitsdaten von Google im APK | `dependenciesInfo.includeInApk = false` |
| Git-Informationen im APK | `vcsInfo.include = false` |
| Baseline-Profile | Tasks `*ArtProfile*` abgeschaltet |
| Debian-Sicherheitsupdate des JDK zwischen deinem und F-Droids Bau | selten relevant; dann neue Patch-Version veröffentlichen |

## 4. Merge Request bei fdroiddata

**Wann:** F-Droid nimmt nur Apps auf, die seit mehr als drei Monaten gepflegt werden (der erste Antrag wurde deshalb
geschlossen). Erst einreichen, wenn das Repository und die ersten Releases deutlich älter als drei Monate sind, und im
Merge Request auf den geschlossenen ersten Antrag verweisen.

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

**Signatur:** F-Droid veröffentlicht nur, wenn sein Bau mit deiner signierten APK übereinstimmt, und verteilt dann deine
Signatur. Wer Kopfwetter aus F-Droid installiert hat, kann deshalb auch Updates von der GitLab-Release-Seite installieren
und umgekehrt. Google Play ist davon ausgenommen (Play App Signing signiert mit Googles Schlüssel). Weicht ein Bau ab,
erscheint die Version bei F-Droid nicht, bis der Unterschied behoben ist. Release-Seiten und ihre APKs deshalb nie
löschen.

## Screenshots erneuern

Die Bilder in `fastlane/metadata/android/*/images/phoneScreenshots/` stammen aus der Demo (Beispieldaten). Nach
größeren Änderungen an der Oberfläche neu aufnehmen; Größe 1078 × 2338 Pixel, PNG.
