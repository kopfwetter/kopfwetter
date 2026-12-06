# Kopfwetter über AltStore PAL veröffentlichen

AltStore PAL ist ein offizieller alternativer App-Marktplatz für iPhone und iPad in der EU (außerdem Japan und
Brasilien). Er installiert nur Apps, die Apple **notarisiert** hat. Die App selbst und die Quelle – eine JSON-Datei mit
den App-Angaben – liegen auf deinem eigenen Server; AltStore zeigt sie Nutzern an, die die Quelle hinzufügen.

Kopfwetter liefert beides selbst aus: `https://kopfwetter.app/altstore/source.json` und darunter die Apple-Pakete
(ADP, *Alternative Distribution Package*). Das Skript `mobile/scripts/altstore.py` legt neue Versionen ab und pflegt die
Quelle.

**Was du brauchst**

- Mitgliedschaft im Apple Developer Program, App-ID `app.kopfwetter` und die App in App Store Connect
  (Schritte 1–3 in [ios-release.md](ios-release.md))
- einen iOS-Build in App Store Connect – den lädt der Pipeline-Job `ios-release` bei jedem Tag hoch
- Zugang zum Server, auf dem Kopfwetter läuft (das Skript braucht nur Python 3)

**Kosten:** Apple berechnet für Apps aus alternativen Marktplätzen eine Provision nur auf digitale Verkäufe in der App.
Kopfwetter verkauft nichts, also fällt nichts an. Wohnsitz oder Firma in der EU sind nicht nötig.

---

## 1. Einmalig: EU-Bedingungen in App Store Connect

In App Store Connect unter *Business* (bzw. *Agreements*) die aktuellen Bedingungen für Apps in der EU akzeptieren und
die Verteilung über alternative Marktplätze aktivieren. Seit Oktober 2026 gelten dafür einheitliche Bedingungen für
alle EU-Apps; die genaue Bezeichnung des Schritts kann sich ändern – maßgeblich ist, was App Store Connect anzeigt.

## 2. Einmalig: AltStore PAL als Marktplatz eintragen

1. **Developer ID nachsehen:** App Store Connect → oben rechts dein Name → *Edit Profile*. Gemeint ist die lange ID
   (UUID) dort, **nicht** die zehnstellige Team-ID – mit der schlägt die Registrierung ohne Meldung fehl.
2. **Bei AltStore registrieren** (Terminal, beliebiger Rechner):
   ```bash
   curl -X POST https://api.altstore.io/register \
     --header "Content-Type: application/json" \
     --data '{ "developerID": "DEINE-DEVELOPER-ID", "email": "deine@adresse" }'
   ```
   Die Antwort enthält ein `token` mit Ablaufdatum.
3. **Token eintragen:** App Store Connect → *Users and Access* → *Integrations* → *Marketplace* → **+** → Token
   einfügen, App Kopfwetter auswählen, *Yes, send notifications* wählen. Dann verarbeitet AltStore jeden notarisierten
   Build von selbst.
4. **Apple-ID der App eintragen:** App Store Connect → Kopfwetter → *App Information* → *Apple ID* (nur Ziffern). Diese
   Zahl in `mobile/altstore/app.json` bei `marketplaceID` eintragen (statt `APPLE_ID_DER_APP`) und committen. Ohne sie
   verweigert das Skript die Arbeit.

## 3. Version notarisieren

Für jede Version, die über AltStore erscheinen soll:

1. Release wie gewohnt anlegen (`sh mobile/scripts/release.sh X.Y.Z`, Push, Tag). `ios-release` lädt den Build hoch.
2. App Store Connect → Kopfwetter → neue Version (gleiche Versionsnummer) → Build auswählen.
3. Im Bereich *App Review* bei *Review Type* auf **Edit** → **Notarization** → speichern → zur Prüfung einreichen.
   Notarisierung ist eine Grundprüfung auf Sicherheit, Funktion und korrekte Angaben, keine inhaltliche App-Store-Prüfung;
   sie dauert meist Stunden bis wenige Tage.

Erscheint dieselbe Version auch im App Store, entfällt der Schritt: Eine App-Store-Freigabe notarisiert automatisch.

## 4. Paket auf den Server holen

1. **ADP-ID** der notarisierten Version in App Store Connect nachsehen (Apple-Hilfe: *Get an alternative distribution
   package ID*).
2. Auf dem Server im Kopfwetter-Verzeichnis (dort, wo `compose.yaml` liegt):
   ```bash
   git pull
   python3 mobile/scripts/altstore.py --dir ./data/altstore fetch ADP-ID
   ```
   Das Skript fragt bei AltStore nach dem verarbeiteten Paket, lädt es herunter und legt es **unverändert** unter
   `data/altstore/kopfwetter/X.Y.Z/` ab. Dann trägt es die Version vorne in `data/altstore/source.json` ein: Version und
   Build-Nummer, Mindest-iOS, Größe, Berechtigungen und Datenschutz-Texte liest es direkt aus dem Paket (AltStore
   verweigert die Installation, wenn diese Angaben nicht genau passen), die Änderungsnotiz aus
   `fastlane/metadata/android/de-DE/changelogs/<Build>.txt`.
3. Meldet es „Paket noch nicht fertig“, ist AltStore noch nicht so weit. Später erneut starten, oder die Verarbeitung
   von Hand anstoßen:
   ```bash
   curl -X POST https://api.altstore.io/adps --header "Content-Type: application/json" --data '{ "adpID": "ADP-ID" }'
   ```
4. Prüfen:
   ```bash
   python3 mobile/scripts/altstore.py --dir ./data/altstore check
   curl -sI https://kopfwetter.app/altstore/kopfwetter/X.Y.Z/signature | grep -i content-type   # application/octet-stream
   ```

Hast du das Paket schon als Datei (z. B. aus App Store Connect heruntergeladen):
`python3 mobile/scripts/altstore.py --dir ./data/altstore add paket.zip`.

Die Dateien eines Pakets dürfen nach dem Notarisieren nicht verändert werden – auch kein Umformatieren der
`manifest.json`. Eine einmal veröffentlichte Versionsnummer überschreibt das Skript deshalb nie; für Korrekturen eine
neue Version bauen.

## 5. Einmalig: Quelle auf der Landingpage anbieten

In der `.env` des Servers:

```
ALTSTORE_SOURCE=https://kopfwetter.app/altstore/source.json
```

und Kopfwetter neu starten. Auf der Landingpage erscheint bei iOS der Knopf **AltStore PAL (EU)**. Er öffnet
`https://altstore.io/source/kopfwetter.app/altstore/source.json`, worüber Nutzer die Quelle in AltStore PAL hinzufügen.

Optional, damit Kopfwetter auch in der Suche von AltStore auftaucht:

```bash
curl -X POST https://api.altstore.io/federate --header "Content-Type: application/json" \
  --data '{ "source": "https://kopfwetter.app/altstore/source.json" }'
```

## Updates

Jede neue Version: Schritt 3 (notarisieren) und Schritt 4 (holen). AltStore PAL zeigt Nutzern das Update dann von
selbst an. Alte Versionsordner nicht löschen, solange sie in der Quelle stehen.

## Fehlersuche

| Problem | Ursache und Lösung |
|---|---|
| Registrierung liefert kein Token oder AltStore sieht keine Builds | Team-ID statt Developer-ID (UUID aus *Edit Profile*) verwendet |
| `marketplaceID … eintragen` | Apple-ID der App in `mobile/altstore/app.json` fehlt (Schritt 2.4) |
| `Paket noch nicht fertig` | Notarisierung oder AltStore-Verarbeitung läuft noch; ggf. `POST /adps` (Schritt 4.3) |
| `… gibt es schon` | Version ist schon veröffentlicht; neue Version bauen |
| AltStore: App lässt sich nicht installieren, Berechtigungen passen nicht | Quelle mit dem Skript erzeugen, nicht von Hand ändern; nach nativen Änderungen neues Paket holen |
| Nutzer sehen nichts | AltStore PAL ab Version 2.2 nötig; App nur in EU, Japan und Brasilien verfügbar |

Quellen: [AltStore – Distribute with AltStore PAL](https://faq.altstore.io/developers/distribute-with-altstore-pal),
[AltStore – REST API](https://faq.altstore.io/developers/rest-api), [AltStore – Make a Source](https://faq.altstore.io/developers/make-a-source),
[Apple – Changes for apps in the EU](https://developer.apple.com/support/dma-and-apps-in-the-EU).
