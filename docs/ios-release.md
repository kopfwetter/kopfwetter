# iOS-App bauen und veröffentlichen

Die iOS-App wird in der GitLab-Pipeline auf den macOS-Runnern von GitLab gebaut (verfügbar über GitLab for Open Source).
Auf dem Mac brauchst du weder Xcode noch ein Zertifikat – nur einen Browser, ein Terminal für `base64` und deinen
Passwortmanager. Für die Verteilung in der EU über AltStore PAL siehe [altstore-pal.md](altstore-pal.md). Die Android-Anleitung steht in [android-release.md](android-release.md); Versionsnummern und Tags
funktionieren für beide Plattformen gleich.

**Überblick**

| Job | Wann | Wofür | Apple-Konto nötig |
|---|---|---|---|
| `ios-simulator` | von Hand | prüft, ob die App baut; liefert eine Simulator-App | nein |
| `ios-certs` | von Hand, einmal pro Jahr | legt Zertifikat und Provisioning-Profil an | ja |
| `ios-release` | automatisch bei Tag `vX.Y.Z` | signierte `.ipa`, Upload zu TestFlight | ja |

Wie bei Android gilt: Die App lädt ihre Oberfläche von `https://kopfwetter.app`. Ein neuer Build ist nur bei nativen
Änderungen nötig (Capacitor, Plugins, Icon, Berechtigungen, App-Name).

Anders als bei Android gibt es bei iOS **keine Datei zum direkten Installieren**. Auf ein iPhone kommt die App nur über
TestFlight (Test) oder den App Store.

---

## 0. Ohne Apple-Konto: prüfen, ob die App baut

In **Build → Pipelines** bei einer Pipeline den Job **`ios-simulator`** mit ▶ starten. Läuft er grün durch, kompiliert
das iOS-Projekt. Bei Fehlern steht der Auszug im Log, das vollständige Protokoll liegt als `xcodebuild.log` in den
Artefakten. Das ist der sinnvolle erste Schritt, bevor du Geld für das Apple-Konto ausgibst.

## 1. Einmalig: Apple-Konto und App anlegen (im Browser)

1. **Apple Developer Program** beitreten: [developer.apple.com/programs](https://developer.apple.com/programs/)
   (Jahresgebühr). Als Einzelperson erscheint dein bürgerlicher Name als Anbieter im App Store; für einen Firmennamen
   brauchst du eine Organisation mit D-U-N-S-Nummer. Die Freischaltung kann ein bis zwei Tage dauern.
2. **Team-ID notieren:** developer.apple.com → *Account* → *Membership details* → *Team ID* (10 Zeichen).
3. **App-ID registrieren:** *Certificates, Identifiers & Profiles* → *Identifiers* → **+** → *App IDs* → *App* →
   Description `Kopfwetter`, Bundle ID **Explicit** `app.kopfwetter`. Keine zusätzlichen Capabilities nötig.
4. **App in App Store Connect anlegen:** [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → *Apps* → **+** →
   *New App*: Plattform iOS, Name `Kopfwetter` (muss im Store frei sein, sonst z. B. „Kopfwetter Stimmungstagebuch“),
   Primary Language Deutsch, Bundle ID `app.kopfwetter`, SKU `kopfwetter`, User Access *Full Access*.

## 2. Einmalig: Schlüssel für die Pipeline

### App-Store-Connect-API-Schlüssel

Damit lädt die Pipeline Builds hoch und legt Zertifikate an, ohne dein Apple-Passwort und ohne 2FA-Abfrage.

1. App Store Connect → *Users and Access* → *Integrations* → *App Store Connect API* → *Team Keys* → **+**.
   Name `GitLab CI`, Access **Admin** (Zertifikate anlegen erfordert hohe Rechte; nach dem ersten `ios-certs`-Lauf kannst
   du einen zweiten Schlüssel mit *App Manager* anlegen und diesen hier ersetzen).
2. **Key ID** und oben auf der Seite die **Issuer ID** notieren.
3. **Download API Key** – die Datei `AuthKey_XXXXXXXXXX.p8` lässt sich **nur einmal** herunterladen. Sofort in den
   Passwortmanager legen.

### Passwort für match

fastlane *match* verschlüsselt Zertifikat und Profil, bevor sie in GitLab gespeichert werden:

```bash
openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 32; echo
```

Im Passwortmanager speichern („Kopfwetter match“).

### GitLab-Token (nur für den ersten Lauf)

Das Ablegen der Zertifikate als *Secure Files* braucht Schreibrechte, die der normale Job-Token nicht hat:
Projekt `kopfwetter/kopfwetter` → *Settings → Access tokens* → **Add new token**: Name `ios-certs`, Role **Maintainer**,
Scope **api**, Ablaufdatum in einer Woche. Den Token nach Schritt 3 wieder löschen.

### CI/CD-Variablen

*Settings → CI/CD → Variables*, alle **Protected**, bei *Expand variable reference* den Haken entfernen:

| Key | Inhalt | Visibility |
|---|---|---|
| `ASC_KEY_ID` | Key ID | Visible |
| `ASC_ISSUER_ID` | Issuer ID | Visible |
| `ASC_KEY_CONTENT` | `.p8` als Base64: `base64 -i AuthKey_XXXXXXXXXX.p8 \| pbcopy` | Masked and hidden |
| `APPLE_TEAM_ID` | Team-ID | Visible |
| `MATCH_PASSWORD` | Passwort von oben | Masked and hidden |
| `KW_GITLAB_TOKEN` | Projekt-Token von oben | Masked and hidden |

Danach Zwischenablage leeren: `pbcopy < /dev/null`.

## 3. Einmalig: Zertifikat und Profil anlegen

1. *Build → Pipelines* → **Run pipeline** auf `main` (der Branch muss geschützt sein – auf gitlab.com ist `main` das
   standardmäßig).
2. Job **`ios-certs`** mit ▶ starten. fastlane legt ein *Apple Distribution*-Zertifikat und ein App-Store-Profil für
   `app.kopfwetter` an und speichert beides verschlüsselt unter *Settings → CI/CD → Secure Files*.
3. Prüfen, dass dort Dateien aufgetaucht sind.
4. Variable `KW_GITLAB_TOKEN` löschen und den Token unter *Access tokens* widerrufen. Ab jetzt liest die Pipeline die
   Secure Files mit ihrem eigenen, kurzlebigen Job-Token.

Ein Apple-Konto darf nur wenige Distribution-Zertifikate gleichzeitig haben. Den Job nicht mehrfach „zur Sicherheit“
starten; er verwendet vorhandene Dateien wieder.

## 4. Version veröffentlichen

Ein Tag baut Android **und** iOS:

```bash
git switch main && git pull
sh mobile/scripts/release.sh 1.1.0
git push && git push origin v1.1.0
```

`ios-release` setzt `CFBundleShortVersionString` = `1.1.0` und `CFBundleVersion` = `10100` (gleiche Formel wie bei
Android, siehe Versionstabelle in der Android-Anleitung), signiert, lädt zu TestFlight hoch und legt die `.ipa` für
90 Tage in die Artefakte. Der Job wartet nicht auf Apples Verarbeitung.

Danach in App Store Connect:

1. *TestFlight* – nach 10–30 Minuten erscheint der Build. Beim ersten Build fragt Apple nach der
   **Exportkonformität (Verschlüsselung)**. Kopfwetter verschlüsselt Nutzerdaten mit Standardverfahren (AES-256-GCM,
   Argon2id, HKDF, HMAC) und nutzt HTTPS. Die Einordnung ist eine Frage des US-Exportrechts; lies Apples Erläuterungen im
   Dialog und beantworte sie entsprechend. Wenn die Antwort feststeht, kann sie als `ITSAppUsesNonExemptEncryption`
   in `ios/App/App/Info.plist` hinterlegt werden, dann fragt Apple nicht mehr bei jedem Build.
2. **Interne Tests:** *TestFlight → Internal Testing* → Gruppe anlegen, dich selbst hinzufügen. Auf dem iPhone die App
   *TestFlight* installieren, Einladung annehmen, Kopfwetter installieren. Interne Tests brauchen kein Review.
3. **Externe Tests** (bis zu 10.000 Personen per Link): erster Build pro Version geht durch ein kurzes Beta-Review.
4. **App Store:** Version anlegen, Build auswählen, Store-Eintrag, Datenschutz-Angaben, Zugang für das Review –
   siehe *In die Stores bringen* in `mobile/README.md` – und zur Prüfung einreichen.

`CFBundleVersion` muss pro Version steigen. Ein neuer Tag mit höherer Nummer reicht; derselbe Tag kann nicht zweimal
zu Apple hochgeladen werden.

## 5. Einmal im Jahr

- **Zertifikat** läuft nach einem Jahr ab. Dann `ios-release` schlägt mit einem Signaturfehler fehl: neuen
  `KW_GITLAB_TOKEN` anlegen (Schritt 2), unter *Secure Files* die alten Dateien löschen, `ios-certs` erneut starten,
  Token wieder entfernen. Bereits installierte App-Store-Versionen sind davon nicht betroffen.
- **Apple Developer Program** und **GitLab for Open Source** verlängern. Ohne Apple-Mitgliedschaft verschwindet die App
  aus dem Store; ohne GitLab-Programm stehen die macOS-Runner nicht mehr zur Verfügung.

## 6. Fehlersuche

| Meldung im Job-Log | Ursache und Lösung |
|---|---|
| Job `ios-…` bleibt lange auf *pending* | macOS-Maschinen sind knapp, Wartezeit ist normal. Nach einer Stunde abbrechen und neu starten. |
| `ios-certs` / `ios-release` erscheint nicht | Variablen fehlen oder sind nicht *Protected*, oder der Branch/Tag ist nicht geschützt. |
| `Authentication credentials are missing or invalid` | `ASC_KEY_CONTENT` nicht als Base64 eingetragen, oder Key ID/Issuer ID vertauscht. |
| `Could not find App ID with bundle identifier` | Schritt 1.3 fehlt. |
| `No matching profiles found` / `Could not find certificate` | `ios-certs` noch nicht gelaufen, oder Secure Files gelöscht. |
| `Maximum number of certificates generated` | Im Developer-Portal unter *Certificates* alte Distribution-Zertifikate widerrufen, `ios-certs` neu starten. |
| `401 Unauthorized` beim Speichern der Secure Files | `KW_GITLAB_TOKEN` fehlt, abgelaufen, ohne Scope `api` oder nicht Maintainer. |
| `The bundle version must be higher than the previously uploaded version` | Höheren Tag setzen. |
| `No suitable application records were found` | App in App Store Connect fehlt (Schritt 1.4) oder anderer Bundle Identifier. |
| Swift- oder Capacitor-Fehler beim Kompilieren | Erst `ios-simulator` laufen lassen; `xcodebuild.log` aus den Artefakten zeigt die Stelle. |

Kommst du nicht weiter: die letzten 50 Zeilen des Job-Logs genügen meist zur Diagnose.
