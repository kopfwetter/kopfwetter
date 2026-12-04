# Kopfwetter bei Google Play veröffentlichen

Die Pipeline baut die signierte AAB bereits bei jedem Tag (`android-release`, siehe [android-release.md](android-release.md)).
Diese Anleitung beschreibt den Weg in den Play Store: Konto, App-Eintrag, Pflichtangaben, Testphase und – sobald ein
Dienstkonto eingerichtet ist – den automatischen Upload aus der Pipeline.

**Zeitplan für ein neues privates Konto:** etwa drei bis vier Wochen. Konto und Identitätsprüfung (einige Tage),
geschlossener Test mit mindestens 12 Personen über 14 Tage am Stück, Antrag auf Produktionszugang (einige Tage),
Prüfung der ersten Version (meist wenige Tage).

---

## 1. Entwicklerkonto

1. [play.google.com/console/signup](https://play.google.com/console/signup) mit einem Google-Konto öffnen, das du dauerhaft
   behältst (am besten eines nur für Kopfwetter bzw. dein Studio).
2. Kontotyp wählen:
   - **Privat:** schnell, aber für neue private Konten gilt die Testpflicht (Schritt 5). Name und Land werden öffentlich
     im Store angezeigt.
   - **Organisation:** braucht eine D-U-N-S-Nummer (kostenlos, kann einige Wochen dauern) und eine Firma, z. B. ein
     angemeldetes Einzelunternehmen. Für Organisationskonten entfällt die Testpflicht, und im Store steht der
     Firmenname. Ein privates Konto lässt sich später nicht umwandeln.
3. Einmalige Gebühr bezahlen (25 USD) und die Identitätsprüfung abschließen (Ausweis, Adresse, Telefonnummer).

## 2. App anlegen

*Alle Apps → App erstellen*:

| Feld | Eintrag |
|---|---|
| App-Name | `Kopfwetter` (max. 30 Zeichen; „Kopfwetter – Stimmungstagebuch“ geht auch) |
| Standardsprache | Deutsch – de-DE |
| App oder Spiel | App |
| Kostenlos oder kostenpflichtig | Kostenlos (lässt sich später nicht mehr auf kostenpflichtig ändern) |
| Erklärungen | Programmrichtlinien und US-Exportgesetze bestätigen |

Der Paketname `app.kopfwetter` wird mit der ersten hochgeladenen AAB festgelegt und ist danach unveränderlich.

**Play App Signing** bleibt eingeschaltet (Standard). Dein Schlüssel aus der Pipeline ist dann der *Upload-Schlüssel*,
Google signiert die Installationen mit einem eigenen App-Signaturschlüssel. Folge: Wer Kopfwetter aus Google Play
installiert, kann nicht auf die APK von GitLab oder F-Droid wechseln, ohne neu zu installieren – und umgekehrt.

## 3. Store-Eintrag

*Wachstum → Store-Präsenz → Haupteintrag im Play Store*. Alle Inhalte liegen schon im Repository:

| Feld | Datei (je `de-DE` und `en-US`) |
|---|---|
| Kurzbeschreibung (80 Zeichen) | `fastlane/metadata/android/<sprache>/short_description.txt` |
| Vollständige Beschreibung | `…/full_description.txt` |
| App-Symbol 512 × 512 | `…/images/icon.png` |
| Vorstellungsgrafik 1024 × 500 | `…/images/featureGraphic.png` |
| Smartphone-Screenshots | `…/images/phoneScreenshots/1.png` … `6.png` |

Englisch fügst du unter *Übersetzungen verwalten → Eigene Übersetzungen hinzufügen → Englisch (USA)* hinzu.
Später kann der Pipeline-Job `android-play-listing` das alles automatisch hochladen (Schritt 7).

*Store-Einstellungen*: Kategorie **Gesundheit & Fitness** (oder *Medizin* – nur wenn du das willst; Kopfwetter ist kein
Medizinprodukt), Kontakt-E-Mail, Website `https://kopfwetter.app`.

## 4. App-Inhalte (Pflichtangaben)

*Richtlinien → App-Inhalte*. Alle Punkte müssen grün sein, bevor eine Version in einen Test oder in Produktion geht.

| Punkt | Was eintragen |
|---|---|
| Datenschutzerklärung | `https://kopfwetter.app/datenschutz` |
| App-Zugriff | „Alle oder einige Funktionen sind eingeschränkt“ → Zugang für die Prüfer, siehe unten |
| Werbung | Keine Werbung |
| Einstufung der Inhalte | IARC-Fragebogen; Kategorie „Alle anderen App-Typen“, alle Fragen zu Gewalt, Sexualität, Glücksspiel usw. mit Nein. Kein Austausch zwischen Nutzern. |
| Zielgruppe | **18 Jahre und älter** (vermeidet die zusätzlichen Familien-Richtlinien; eine Entscheidung, die du bewusst triffst) |
| Datensicherheit | siehe unten |
| Gesundheits-Apps | Pflicht für alle Apps. Ankreuzen: *Gesundheit und Fitness → Stressbewältigung, Entspannung, geistige Leistungsfähigkeit* und *Medizin → Psychische Gesundheit und Verhaltensgesundheit*; kein Medizinprodukt. |
| Behörden-App, Finanzfunktionen, Nachrichten-App | Nein |

### Zugang für die Prüfer

Kopfwetter verlangt Anmeldung mit Passwort und Zwei-Faktor-Code. Lege auf kopfwetter.app ein **eigenes Prüfkonto** an
(z. B. `play-review`), trage einige Beispieltage ein und gib bei *App-Zugriff* an:

- Benutzername und Passwort
- den **TOTP-Schlüssel** (Base32-Text aus der 2FA-Einrichtung) mit dem Hinweis, dass jede Authenticator-App daraus den
  sechsstelligen Code erzeugt
- Hinweis: „Beim ersten Start unter *Server* nichts ändern (Standard kopfwetter.app).“

Das Prüfkonto enthält nur Beispieldaten. Nach der Freigabe kannst du das Passwort ändern – dann aber auch die
Angabe in der Play Console aktualisieren, sonst scheitert die Prüfung des nächsten Updates.

### Datensicherheit

Einträge werden auf dem Gerät verschlüsselt und sind für den Server unlesbar. Nach Googles Regeln müssen
Ende-zu-Ende-verschlüsselte Daten, die nur Absender und Empfänger lesen können, nicht angegeben werden. Bei Kopfwetter
sind Absender und Empfänger dieselbe Person.

| Frage | Antwort |
|---|---|
| Erhebt oder teilt die App Nutzerdaten? | **Ja** (der Benutzername ist nicht Ende-zu-Ende-verschlüsselt) |
| Daten bei der Übertragung verschlüsselt? | Ja |
| Kontoerstellung | Benutzername und Passwort (plus Zwei-Faktor) |
| Löschung beantragen | Ja: in der App (*Mehr → Sicherheit → Konto löschen*) und im Web unter `https://web.kopfwetter.app` |
| Datentyp | *Persönliche Daten → Nutzer-IDs* (Benutzername): erhoben, nicht geteilt, erforderlich, Zweck *Kontoverwaltung* und *Betrugsprävention, Sicherheit* |
| Gesundheitsdaten, Notizen, Fragebögen | **nicht angeben** – Ende-zu-Ende-verschlüsselt |
| Analyse, Absturzberichte, Werbe-ID, Standort | nicht vorhanden |

Die IP-Adresse nutzt der Server nur flüchtig im Arbeitsspeicher für die Begrenzung von Anmeldeversuchen; nach Googles
Regeln ist solche kurzzeitige Verarbeitung nicht anzugeben. Prüfe die Angaben trotzdem gegen deine Datenschutzerklärung
und deine Server-Konfiguration (z. B. ob ein vorgeschalteter Proxy IP-Adressen protokolliert). Für die Richtigkeit
bist du verantwortlich.

## 5. Geschlossener Test (12 Personen, 14 Tage)

Für neue private Konten Pflicht vor dem Produktionszugang:

1. *Testen → Geschlossene Tests → Track erstellen* (oder den vorhandenen „Alpha“-Track nutzen), Länder auswählen
   (z. B. Deutschland, Österreich, Schweiz).
2. *Tester*: E-Mail-Liste mit **mindestens 15** Google-Konten anlegen – ein Puffer, falls jemand abspringt. Familie,
   Freundeskreis, Mitstreiter aus deinen anderen Projekten.
3. Neues Release im Track: AAB hochladen (die erste von Hand, siehe Schritt 6) und Änderungsnotiz eintragen.
4. Den **Einladungslink** an die Tester schicken. Jede Person muss den Link öffnen, „Tester werden“ bestätigen und die
   App über Google Play installieren.
5. 14 Tage laufen lassen. Die Tester sollen die App wirklich nutzen und dabeibleiben – wer zwischendurch austritt,
   zählt nicht mehr. Feedback ernst nehmen und ggf. Updates nachschieben (neuer Tag → neue AAB im selben Track).
6. Danach im Dashboard *Produktionszugang beantragen* und die Fragen zum Test (wie gefunden, welches Feedback, was
   geändert) beantworten.

## 6. Erste AAB hochladen und veröffentlichen

1. Release-Seite der gewünschten Version öffnen (*Deploy → Releases*) und `kopfwetter-X.Y.Z.aab` herunterladen.
2. In der Play Console im Track (intern, geschlossen oder später Produktion) *Neuen Release erstellen* → AAB hochladen,
   Versionsname wird übernommen, Änderungsnotizen aus `fastlane/metadata/android/*/changelogs/<versionCode>.txt`.
3. *Prüfen und Release einführen*. Für Produktion: Länder unter *Produktion → Länder/Regionen* auswählen.

Die erste AAB muss von Hand hochgeladen werden; danach übernimmt das die Pipeline.

## 7. Automatischer Upload aus der Pipeline

### Dienstkonto einrichten (einmalig)

1. [console.cloud.google.com](https://console.cloud.google.com) → neues Projekt `kopfwetter-play`.
2. *APIs & Dienste → Bibliothek* → **Google Play Android Developer API** aktivieren.
3. *IAM & Verwaltung → Dienstkonten → Dienstkonto erstellen*, Name `gitlab-ci`, keine Projektrollen.
4. Im Dienstkonto *Schlüssel → Schlüssel hinzufügen → JSON* – die Datei wird heruntergeladen. Sofort in den
   Passwortmanager; sie ist ein Zugang zu deinem Play-Konto.
5. Play Console → *Nutzer und Berechtigungen → Neue Nutzer einladen* → E-Mail-Adresse des Dienstkontos
   (`gitlab-ci@kopfwetter-play.iam.gserviceaccount.com`), App Kopfwetter, Berechtigungen *Releases in Test-Tracks
   veröffentlichen*, *Releases verwalten* und *Store-Eintrag bearbeiten*. Bis die Berechtigung greift, kann es einige
   Stunden dauern.
6. GitLab → *Settings → CI/CD → Variables*: `PLAY_JSON_KEY`, Typ **File**, Inhalt der JSON-Datei, **Protected**.

### Was die Pipeline dann macht

| Job | Wann | Was |
|---|---|---|
| `android-play` | automatisch bei Tag `vX.Y.Z` | lädt die AAB und die Änderungsnotizen in den Track `PLAY_TRACK` |
| `android-play-listing` | von Hand | lädt Texte, Icon, Vorstellungsgrafik und Screenshots aus `fastlane/metadata/android` hoch |

Zwei Variablen steuern den Upload; sie stehen in `.gitlab-ci.yml` und lassen sich unter *Settings → CI/CD → Variables*
überschreiben:

| Variable | Standard | Bedeutung |
|---|---|---|
| `PLAY_TRACK` | `internal` | `internal` (interner Test), `alpha` (geschlossener Test), `beta` (offener Test), `production` |
| `PLAY_RELEASE_STATUS` | `draft` | Solange die App noch nie veröffentlicht war, akzeptiert Google nur Entwürfe. Danach `completed`, dann geht das Release direkt raus. |

Empfohlener Ablauf: Während des geschlossenen Tests `PLAY_TRACK=alpha`, `PLAY_RELEASE_STATUS=draft` – jedes Release
landet als Entwurf, du gibst es in der Console frei. Nach der Freigabe für Produktion `PLAY_TRACK=production` und
`PLAY_RELEASE_STATUS=completed`, wenn jeder Tag direkt veröffentlicht werden soll – oder bei `draft` bleiben und jedes
Release in der Console prüfen.

## 8. Fehlersuche

| Meldung | Ursache und Lösung |
|---|---|
| `Package not found: app.kopfwetter` | Die erste AAB wurde noch nicht von Hand hochgeladen (Schritt 6), oder das Dienstkonto hat keinen Zugriff auf die App. |
| `The caller does not have permission` | Berechtigungen des Dienstkontos in der Play Console fehlen oder greifen noch nicht. |
| `Only releases with status draft may be created on draft app` | `PLAY_RELEASE_STATUS=draft` lassen, bis die App einmal veröffentlicht ist. |
| `Version code … has already been used` | Höheren Tag mit `release.sh` anlegen. |
| `Your app must target Android 16 (API level 36)` | `targetSdkVersion` in `mobile/android/variables.gradle` erhöhen (aktuell 36). |
| Ablehnung wegen App-Zugriff | Prüfkonto, Passwort und TOTP-Schlüssel in *App-Zugriff* prüfen. |
| Ablehnung wegen Gesundheitsangaben | Beschreibung und Screenshots dürfen keine Heilversprechen enthalten; Hinweis „kein Medizinprodukt“ steht in der Beschreibung. |
