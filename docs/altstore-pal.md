# Publishing Kopfwetter via AltStore PAL

AltStore PAL is an official alternative app marketplace for iPhone and iPad in the EU (also in Japan and Brazil). It only
installs apps that Apple has **notarised**. The app itself and the source, a JSON file with the app details, live on your
own server; AltStore shows them to users who add the source.

Kopfwetter serves both itself: `https://kopfwetter.app/altstore/source.json` and, below it, the Apple packages
(ADP, *Alternative Distribution Package*). The script `mobile/scripts/altstore.py` stores new versions and maintains the
source.

**What you need**

- membership in the Apple Developer Program, the app ID `app.kopfwetter` and the app in App Store Connect
  (steps 1–3 in [ios-release.md](ios-release.md))
- an iOS build in App Store Connect; the pipeline job `ios-release` uploads one for every tag
- access to the server Kopfwetter runs on (the script only needs Python 3)

**Cost:** for apps from alternative marketplaces, Apple only charges a commission on digital sales in the app.
Kopfwetter sells nothing, so nothing is due. You don't need to live or have a company in the EU.

---

## 1. Once: EU terms in App Store Connect

In App Store Connect under *Business* (or *Agreements*), accept the current terms for apps in the EU and enable
distribution through alternative marketplaces. Since October 2026 uniform terms apply to all EU apps; the exact name of
the step may change, so go by what App Store Connect shows.

## 2. Once: register AltStore PAL as a marketplace

1. **Look up the developer ID:** App Store Connect → your name at the top right → *Edit Profile*. This means the long ID
   (UUID) there, **not** the ten-character team ID. With the team ID, registration fails without a message.
2. **Register with AltStore** (terminal, any computer):
   ```bash
   curl -X POST https://api.altstore.io/register \
     --header "Content-Type: application/json" \
     --data '{ "developerID": "YOUR-DEVELOPER-ID", "email": "you@example.org" }'
   ```
   The response contains a `token` with an expiry date.
3. **Enter the token:** App Store Connect → *Users and Access* → *Integrations* → *Marketplace* → **+** → paste the
   token, select the app Kopfwetter, choose *Yes, send notifications*. AltStore then processes every notarised build by
   itself.
4. **Enter the app's Apple ID:** App Store Connect → Kopfwetter → *App Information* → *Apple ID* (digits only). Put this
   number in `marketplaceID` in `mobile/altstore/app.json` (replacing `APPLE_ID_DER_APP`) and commit. Without it the
   script refuses to work.

## 3. Notarise a version

For every version that should appear on AltStore:

1. Create a release as usual (`sh mobile/scripts/release.sh X.Y.Z`, push, tag). `ios-release` uploads the build.
2. App Store Connect → Kopfwetter → new version (same version number) → select the build.
3. In the *App Review* section, at *Review Type*, click **Edit** → **Notarization** → save → submit for review.
   Notarisation is a basic check for security, function and correct information, not an App Store content review;
   it usually takes from hours to a few days.

If the same version is also published in the App Store, this step isn't needed: App Store approval notarises automatically.

## 4. Fetch the package to the server

1. Look up the **ADP ID** of the notarised version in App Store Connect (Apple help: *Get an alternative distribution
   package ID*).
2. On the server, in the Kopfwetter directory (where `compose.yaml` is):
   ```bash
   git pull
   python3 mobile/scripts/altstore.py --dir ./data/altstore fetch ADP-ID
   ```
   The script asks AltStore for the processed package, downloads it and stores it **unchanged** under
   `data/altstore/kopfwetter/X.Y.Z/`. It then puts the version at the front of `data/altstore/source.json`: it reads
   version and build number, minimum iOS, size, permissions and privacy texts directly from the package (AltStore refuses
   to install if these don't match exactly), and the change note from
   `fastlane/metadata/android/de-DE/changelogs/<build>.txt`.
3. If it reports `Paket noch nicht fertig` (package not ready yet), AltStore hasn't finished. Run it again later or
   trigger the processing by hand:
   ```bash
   curl -X POST https://api.altstore.io/adps --header "Content-Type: application/json" --data '{ "adpID": "ADP-ID" }'
   ```
4. Check:
   ```bash
   python3 mobile/scripts/altstore.py --dir ./data/altstore check
   curl -sI https://kopfwetter.app/altstore/kopfwetter/X.Y.Z/signature | grep -i content-type   # application/octet-stream
   ```

If you already have the package as a file (e.g. downloaded from App Store Connect):
`python3 mobile/scripts/altstore.py --dir ./data/altstore add package.zip`.

The files of a package must not be changed after notarisation, not even by reformatting `manifest.json`. That is why the
script never overwrites a version number once published; for corrections, build a new version.

## 5. Once: offer the source on the landing page

In the server's `.env`:

```
ALTSTORE_SOURCE=https://kopfwetter.app/altstore/source.json
```

and restart Kopfwetter. The landing page then shows the button **AltStore PAL (EU)** for iOS. It opens
`https://altstore.io/source/kopfwetter.app/altstore/source.json`, where users add the source to AltStore PAL.

Optionally, so that Kopfwetter also shows up in AltStore's search:

```bash
curl -X POST https://api.altstore.io/federate --header "Content-Type: application/json" \
  --data '{ "source": "https://kopfwetter.app/altstore/source.json" }'
```

## Updates

For every new version: step 3 (notarise) and step 4 (fetch). AltStore PAL then offers users the update by itself. Don't
delete old version folders while they are listed in the source.

## Troubleshooting

| Problem | Cause and fix |
|---|---|
| Registration returns no token, or AltStore sees no builds | Team ID used instead of the developer ID (UUID from *Edit Profile*) |
| `marketplaceID … eintragen` | The app's Apple ID is missing in `mobile/altstore/app.json` (step 2.4) |
| `Paket noch nicht fertig` | Notarisation or AltStore processing still running; if needed `POST /adps` (step 4.3) |
| `… gibt es schon` | Version already published; build a new version |
| AltStore: app can't be installed, permissions don't match | Generate the source with the script, don't edit it by hand; fetch a new package after native changes |
| Users see nothing | AltStore PAL 2.2 or later required; app only available in the EU, Japan and Brazil |

Sources: [AltStore – Distribute with AltStore PAL](https://faq.altstore.io/developers/distribute-with-altstore-pal),
[AltStore – REST API](https://faq.altstore.io/developers/rest-api), [AltStore – Make a Source](https://faq.altstore.io/developers/make-a-source),
[Apple – Changes for apps in the EU](https://developer.apple.com/support/dma-and-apps-in-the-EU).
