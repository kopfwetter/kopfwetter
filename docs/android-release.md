# Android-App bauen und veröffentlichen

Für iOS siehe [ios-release.md](ios-release.md). Ein Tag `vX.Y.Z` baut beide Plattformen.

Die Android-App wird ausschließlich in der GitLab-Pipeline gebaut. Auf dem Mac brauchst du weder Android Studio noch
das Android-SDK – nur `git`, `keytool` (kommt mit einem JDK, siehe Schritt 1) und einen Passwortmanager.

**Überblick**

| Was | Wann | Ergebnis |
|---|---|---|
| Debug-Build | von Hand, bei jeder Pipeline | `kopfwetter-0.0.0-dev.<commit>-debug.apk` zum Testen |
| Release-Build | automatisch bei einem Tag `vX.Y.Z` | signierte `kopfwetter-X.Y.Z.apk`, `kopfwetter-X.Y.Z.aab`, Prüfsummen, Release-Seite |

**Wann brauche ich überhaupt einen neuen Build?** Die App lädt ihre Oberfläche von `https://kopfwetter.app`.
Änderungen an Seiten, Add-ons, Texten und Logik sind nach dem Server-Deploy sofort in der App – ohne neue APK.
Einen neuen Build brauchst du nur bei nativen Änderungen: Capacitor-Version oder -Plugins (z. B. Fingerabdruck,
Erinnerungen), Icon und Startbildschirm, Android-Berechtigungen, App-Name, Server-Adresse in `capacitor.config`.

---

## 1. Einmalig: Signaturschlüssel anlegen

Der Schlüssel beweist Android und Google Play, dass ein Update wirklich von dir kommt. **Geht er verloren, kannst du
die veröffentlichte App nie wieder aktualisieren.** Behandle ihn wie einen Generalschlüssel.

1. JDK für `keytool` installieren, falls `keytool -help` nichts ausgibt (als Admin-Benutzer):
   ```bash
   brew install --cask temurin
   ```
2. Passwort erzeugen und sofort im Passwortmanager speichern (Eintrag z. B. „Kopfwetter Android Keystore“):
   ```bash
   openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 32; echo
   ```
   Nur Buchstaben und Ziffern: GitLab kann es dann maskieren, und `$` würde in der Pipeline als Variable gelesen.
3. Schlüssel anlegen – in einem Ordner **außerhalb** des Repositorys:
   ```bash
   mkdir -p ~/Sicher/kopfwetter && cd ~/Sicher/kopfwetter
   keytool -genkeypair -v -keystore kopfwetter-release.jks -alias kopfwetter \
     -keyalg RSA -keysize 4096 -validity 10000
   ```
   - *Keystore-Passwort:* das Passwort aus Schritt 2 (zweimal).
   - *Name, Organisation, Ort …:* frei wählbar, wird nur im Zertifikat gespeichert (z. B. Vor- und Nachname, `Hannover`, `DE`).
   - Ein eigenes Schlüssel-Passwort fragt `keytool` meist nicht ab (Format PKCS12): Es ist dasselbe wie das Keystore-Passwort.
4. Prüfen:
   ```bash
   keytool -list -v -keystore kopfwetter-release.jks -alias kopfwetter
   ```
   Den SHA-256-Fingerabdruck notierst du im Passwortmanager dazu. Damit kann man später prüfen, ob eine APK von dir signiert ist.
5. Sichern: die `.jks`-Datei als Anhang in den Passwortmanager-Eintrag **und** in ein zweites, verschlüsseltes Backup
   (z. B. verschlüsseltes Disk-Image oder `age`-verschlüsselt auf einem externen Datenträger). GitLab gibt Datei-Variablen
   nicht mehr zum Download heraus – GitLab ist kein Backup.

Die `.jks`-Datei kommt **nie** ins Repository. `einrichten.sh` und `gitleaks` schlagen an, falls doch.

## 2. Einmalig: GitLab einrichten

Im Projekt `kopfwetter/kopfwetter`:

1. **Settings → CI/CD → Variables → Add variable**, viermal:

   | Key | Type | Value | Protect | Mask |
   |---|---|---|---|---|
   | `KW_KEYSTORE_FILE` | **File** | Inhalt: die `.jks`-Datei (siehe unten) | ✔ | – |
   | `KW_KEYSTORE_PASSWORD` | Variable | Passwort aus Schritt 1.2 | ✔ | ✔ (*Masked and hidden*) |
   | `KW_KEY_ALIAS` | Variable | `kopfwetter` | ✔ | – |
   | `KW_KEY_PASSWORD` | Variable | dasselbe Passwort | ✔ | ✔ (*Masked and hidden*) |

   Bei *Expand variable reference* jeweils den Haken entfernen.

   Die `.jks`-Datei ist binär. Eine File-Variable nimmt Text, deshalb wird sie als Base64 eingetragen und die Pipeline
   wandelt sie zurück. Inhalt in die Zwischenablage kopieren:
   ```bash
   base64 -i ~/Sicher/kopfwetter/kopfwetter-release.jks | pbcopy
   ```
   und als Value von `KW_KEYSTORE_FILE` einfügen. Danach Zwischenablage leeren (`pbcopy < /dev/null`).
2. **Settings → Repository → Protected tags → Add tag:** Tag `v*`, *Allowed to create:* Maintainers.
   Nur geschützte Tags bekommen die geschützten Variablen – ohne diesen Schritt startet kein Release-Build.
3. **Settings → CI/CD → Runners:** *Instance runners* müssen aktiv sein (Standard auf gitlab.com).

## 3. Testversion bauen (Debug)

1. Änderungen pushen. In **Build → Pipelines** die Pipeline öffnen.
2. Beim Job **`android-debug`** auf ▶ klicken. Der erste Lauf dauert ca. 10–15 Minuten (SDK-Download), danach
   hilft der Cache.
3. Im Job rechts **Job artifacts → Download**, ZIP entpacken: `kopfwetter-0.0.0-dev.<commit>-debug.apk`.
4. Auf das Handy bringen (AirDrop geht nicht – z. B. per Mail an dich, Cloud-Ordner, oder die Artefakt-Seite direkt
   im Handy-Browser öffnen) und antippen. Beim ersten Mal *Installation aus unbekannten Quellen* für die App erlauben,
   aus der du installierst.

Debug-Builds tragen immer `versionCode 1` und werden mit einem wechselnden Testschlüssel signiert. Vor dem nächsten
Debug-Build deshalb die alte App deinstallieren. Deine Einträge liegen verschlüsselt auf dem Server und sind nach dem
Anmelden wieder da; die Anmeldung auf dem Gerät musst du neu machen.

## 4. Version veröffentlichen (Release)

### Versionsnummern

Die Version steht in `mobile/version.properties` und im passenden Git-Tag `vX.Y.Z`. Beides setzt das Skript
`mobile/scripts/release.sh` in einem Schritt; von Hand änderst du nichts. Die Pipeline bricht ab, wenn Tag und Datei
nicht zusammenpassen. Die Datei braucht F-Droid, das die App selbst aus dem Quellcode baut (siehe [fdroid.md](fdroid.md)).

| Tag | versionName (sichtbar) | versionCode (für Android/Play) |
|---|---|---|
| `v0.9.0` | 0.9.0 | 900 |
| `v1.0.0` | 1.0.0 | 10000 |
| `v1.0.1` | 1.0.1 | 10001 |
| `v1.2.3` | 1.2.3 | 10203 |
| `v2.0.0` | 2.0.0 | 20000 |

Formel: `Major × 10000 + Minor × 100 + Patch`. Daraus folgen drei Regeln:

- Tags immer genau im Format `vX.Y.Z` – `v1.0` oder `1.0.0` lässt den Job mit einer Fehlermeldung abbrechen.
- Minor und Patch höchstens 99.
- Jede Version muss **höher** sein als die vorige. Google Play lehnt gleiche oder kleinere `versionCode` ab, Android
  installiert sie nicht als Update. Ein Tag, der schon einmal veröffentlicht war, wird nicht neu vergeben.

Faustregel für die Wahl: Patch (`1.0.1`) für Fehlerbehebungen, Minor (`1.1.0`) für neue Funktionen, Major (`2.0.0`)
für grundlegende Änderungen.

### Ablauf

```bash
git switch main && git pull
# optional: Änderungsnotizen für F-Droid, Dateiname = versionCode
#   fastlane/metadata/android/de-DE/changelogs/10100.txt und en-US/changelogs/10100.txt
sh mobile/scripts/release.sh 1.1.0
git push && git push origin v1.1.0
```

Das Skript prüft, dass die neue Version höher ist und keine ungespeicherten Änderungen vorliegen, setzt
`mobile/version.properties`, committet („release: Kopfwetter 1.1.0“) und legt den Tag an.

Die Pipeline baut dann:

1. `android-release` – signierte APK und AAB, dazu `kopfwetter-1.0.0.sha256`. Im Log steht
   `versionName=1.1.0 versionCode=10100` zur Kontrolle.
2. `android-gitlab-release` – legt unter **Deploy → Releases** die Seite „Kopfwetter 1.0.0“ mit Download-Links an.
   Die Dateien verfallen nicht.

Kein Release-Job zu sehen? Dann ist der Tag nicht geschützt oder `KW_KEYSTORE_FILE` fehlt (Schritt 2).

### Prüfen, bevor du verteilst

APK auf ein Handy installieren und kurz durchklicken: Anmelden, Tag eintragen, Verlauf öffnen. Wer die Signatur prüfen
will (Android-SDK nötig, also nicht auf dem Mac): `apksigner verify --print-certs kopfwetter-1.0.0.apk` – der
SHA-256-Fingerabdruck muss mit dem aus Schritt 1.4 übereinstimmen.

### Fehlerhaften Tag zurücknehmen

Nur solange die Version **nirgends hochgeladen** wurde:

1. In GitLab unter **Code → Tags** beim Tag auf das Papierkorb-Symbol klicken. Geschützte Tags lassen sich nur dort
   löschen, `git push origin :refs/tags/…` lehnt GitLab ab. Eine eventuell angelegte Release-Seite unter
   **Deploy → Releases** vorher löschen.
2. Lokal löschen und auf dem aktuellen Commit neu setzen (`mobile/version.properties` stimmt ja schon):
   ```bash
   git tag -d v1.1.0
   git tag -a v1.1.0 -m "Kopfwetter 1.1.0" && git push origin v1.1.0
   ```

Ist die Version schon bei Google Play oder F-Droid, nimm stattdessen die nächste Nummer
(`sh mobile/scripts/release.sh 1.1.1`).

## 5. Google Play

1. Entwicklerkonto in der Play Console anlegen (einmalige Gebühr, Identitätsprüfung). Neue private Konten müssen vor der
   Veröffentlichung einen geschlossenen Test mit mehreren Testerinnen und Testern über einige Wochen durchführen –
   aktuelle Bedingungen in der Play Console nachlesen.
2. App anlegen, Paketname ist `app.kopfwetter` (steht fest, sobald die erste Datei hochgeladen ist).
3. **Play App Signing** aktiviert lassen (Standard): Dein Schlüssel ist dann der *Upload-Schlüssel*, Google signiert für
   die Nutzer. Geht dein Schlüssel verloren, kann der Upload-Schlüssel über den Play-Support zurückgesetzt werden –
   das gilt aber nicht für APKs, die du direkt oder über andere Stores verteilst.
4. **Testen → Interner Test → Neuer Release:** `kopfwetter-X.Y.Z.aab` hochladen (nicht die APK).
5. Store-Eintrag, Datenschutz-URL `https://kopfwetter.app/datenschutz`, Datensicherheit-Formular (Gesundheitsdaten,
   Ende-zu-Ende-verschlüsselt, Konto löschbar), Zugangsdaten für das Review – siehe *In die Stores bringen* in
   `mobile/README.md`.
6. Jedes Update: neuer Tag → neue AAB → neuer Release im passenden Track.

## 6. Direkt verteilen (ohne Store)

Die signierte `kopfwetter-X.Y.Z.apk` von der Release-Seite kannst du selbst anbieten, z. B. als Download-Link auf
kopfwetter.app. Updates installieren sich über die alte Version, solange sie mit demselben Schlüssel signiert sind und
der `versionCode` steigt. Eine aus Google Play installierte App lässt sich **nicht** mit der direkt verteilten APK
aktualisieren (andere Signatur durch Play App Signing) – Nutzer bleiben bei dem Weg, über den sie installiert haben.

F-Droid baut Apps selbst aus dem Quellcode und nutzt dafür eigene Metadaten; die Pipeline-Dateien sind dafür nicht
nötig. Das ist ein eigener Schritt, wenn es so weit ist.

## 7. Fehlersuche

| Meldung im Job-Log | Ursache und Lösung |
|---|---|
| `Tag '…' hat nicht das Format vX.Y.Z` | Tag löschen (siehe oben) und korrekt neu setzen. |
| `mobile/version.properties (…) passt nicht zum Tag` | Tag wurde von Hand gesetzt. Tag löschen und mit `sh mobile/scripts/release.sh X.Y.Z` neu anlegen. |
| Release-Job erscheint nicht | Tag `v*` nicht geschützt, oder `KW_KEYSTORE_FILE` fehlt bzw. ist nicht „Protected“. |
| `Keystore was tampered with, or password was incorrect` | `KW_KEYSTORE_PASSWORD` falsch, oder Base64-Inhalt unvollständig eingefügt. |
| `Invalid keystore format` | `KW_KEYSTORE_FILE` ist nicht Base64-kodiert eingetragen (Schritt 2.1). |
| `Cannot recover key` | `KW_KEY_PASSWORD` stimmt nicht – bei PKCS12 = Keystore-Passwort. |
| `No key with alias 'kopfwetter'` | `KW_KEY_ALIAS` falsch geschrieben. Alias prüfen mit `keytool -list -keystore …`. |
| `SDK location not found` / Lizenzfehler | Cache leeren: *Build → Pipelines → Clear runner caches*, neu starten. |
| Job bricht nach 60 Minuten ab | Erster Lauf ohne Cache war zu langsam: *Settings → CI/CD → General pipelines → Timeout* auf 90 Minuten. |
| Google Play: „Version code … has already been used“ | Höheren Tag setzen. |
| Handy: „App nicht installiert“ | Alte Version mit anderer Signatur (z. B. Debug) zuerst deinstallieren. |

Kommst du nicht weiter: die letzten 50 Zeilen des Job-Logs genügen meist zur Diagnose.

## 8. Lokal bauen (nur falls doch nötig)

Mit installiertem Android-SDK und JDK 21 im Ordner `mobile/`:

```bash
npm ci && npm run build && npx cap sync android && cd android
export KW_VERSION_NAME=1.0.0 KW_VERSION_CODE=10000
export KW_KEYSTORE_FILE=~/Sicher/kopfwetter/kopfwetter-release.jks KW_KEY_ALIAS=kopfwetter
read -rs KW_KEYSTORE_PASSWORD && export KW_KEYSTORE_PASSWORD KW_KEY_PASSWORD="$KW_KEYSTORE_PASSWORD"
./gradlew bundleRelease assembleRelease
```

Hier ist `KW_KEYSTORE_FILE` ein normaler Dateipfad, kein Base64.
