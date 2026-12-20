# Kopfwetter Labs – Test-App für neue Funktionen

Kopfwetter Labs ist eine zweite Android-App (`app.kopfwetter.labs`, bernsteinfarbenes Icon) neben der normalen App.
Darin sind Testfunktionen wie das Journal ab Werk sichtbar. Sie wird nie veröffentlicht: kein Release, kein F-Droid,
kein Play Store. Release-Build und Reproducible Builds bleiben unberührt (eigener Build-Typ `labs`).

## Einmalig einrichten

1. Branch anlegen: `git switch -c labs && git push -u origin labs`
2. In GitLab unter **Settings → Repository → Protected branches** den Branch `labs` schützen
   (Allowed to merge / push: Maintainers). Ohne Schutz bekommt der Job die Keystore-Variablen nicht
   und erscheint gar nicht.

Die App wird mit demselben Release-Schlüssel signiert wie die normale App. Weil sie eine eigene App-ID hat,
stören sich beide nicht.

## Neue Test-Version bauen

```sh
git switch labs
git merge main          # oder: Feature-Branch hineinmergen
git push
```

Der Job `android-labs` baut `kopfwetter-labs.apk`. Herunterladen unter **Build → Pipelines → Pipeline → android-labs →
Job artifacts**, oder immer die neueste über

    https://gitlab.com/kopfwetter/kopfwetter/-/jobs/artifacts/labs/raw/kopfwetter-labs.apk?job=android-labs

Auf dem Telefon die APK öffnen und Installation aus dieser Quelle erlauben. Jede Pipeline hat einen höheren
`versionCode` (Pipeline-Nummer), Updates installieren sich deshalb über die vorige Labs-Version.
Versionsname: `<Version aus mobile/version.properties>-labs.<Pipeline-Nummer>`.

## Testfunktionen

Die neue Oberfläche war bis 1.3.0 eine Testfunktion und ist jetzt für alle an.

| Testfunktion | Was sie tut | In Labs |
| --- | --- | --- |
| Journal | Einträge mit Impulsen, Suche nur auf dem Gerät, „nur für mich“ | aus, unter Mehr → Add-ons einschalten |
| Erinnerungen | Termine und Aufgaben an einem Tag oder an Wochentagen, auf Heute abhakbar, optional mit Benachrichtigung | aus, unter Mehr → Add-ons einschalten |
| Benachrichtigungen | Tabletten zur geplanten Zeit (solange nicht eingetragen) und Erinnerungen. Geplant auf dem Gerät für die nächsten 8 Tage, ohne Namen auf dem Sperrbildschirm, wenn nicht anders gewählt. Im Browser nur, solange Kopfwetter offen ist | aus, unter Mehr → Benachrichtigungen pro Gerät einschalten |
| Eigene Aktivitäten | Im Check-out eigene Aktivitäten eintragen; zuletzt benutzte werden vorgeschlagen | an |
| Nichts voreingestellt | Neue Konten ohne gespeicherte Einstellungen starten in Labs ohne eingeschaltete Add-ons | an |

## Was anders ist

- Eigener Name und eigenes Icon (`mobile/android/app/src/labs/res`).
- Eigener lokaler Speicher: Anmeldung, Sperre und biometrisches Entsperren richtest du in Labs getrennt ein.
- Gleiches Konto und gleiche Daten: Was du in Labs schreibst, liegt verschlüsselt auf deinem Server. Test-Add-ons
  (z. B. Journal) zeigt nur Labs oder die Web-App nach `?labs=1`; die normale App blendet sie aus, auch wenn du
  sie in Labs eingeschaltet hast. `?labs=0` blendet sie nur aus, Einträge und Schalter bleiben erhalten.
- Die Web-App erkennt den Labs-Build am `<meta name="kw-labs">`, das `build-www.mjs` bei `KW_LABS=1` einfügt.

## Hinweise

- Ist das Projekt öffentlich und sind Pipelines öffentlich sichtbar, kann jede Person die Labs-APK herunterladen.
  Der Code ist ohnehin öffentlich. Wer das nicht will, stellt unter **Settings → CI/CD → General pipelines** die
  Sichtbarkeit der Artefakte ein oder setzt `artifacts: access: developer` im Job android-labs.
- Testfunktionen können Daten anlegen, die ältere App-Versionen nicht anzeigen. Sie gehen dabei nicht verloren.
- iOS: Es gibt keine Labs-App. Dafür wären eine zweite Bundle-ID und ein eigener TestFlight-Eintrag nötig.

## Hinweis zu Berechtigungen

Für Benachrichtigungen ist das Plugin `@capacitor/local-notifications` in allen Android-Builds enthalten. Dadurch stehen
`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` und `WAKE_LOCK` auch im Manifest der normalen App; abgefragt wird die
Erlaubnis aber nur, wenn jemand in Labs Benachrichtigungen einschaltet. `SCHEDULE_EXACT_ALARM` ist bewusst entfernt
(`tools:node="remove"`): Erinnerungen kommen dann mit wenigen Minuten Spielraum.
