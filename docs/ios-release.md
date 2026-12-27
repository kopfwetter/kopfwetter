# Building and publishing the iOS app

The iOS app is built in the GitLab pipeline on GitLab's macOS runners (available through GitLab for Open Source).
On the Mac you need neither Xcode nor a certificate, only a browser, a terminal for `base64` and your password manager.
For distribution in the EU via AltStore PAL see [altstore-pal.md](altstore-pal.md). The Android guide is in
[android-release.md](android-release.md); version numbers and tags work the same for both platforms.

**Overview**

| Job | When | What for | Apple account needed |
|---|---|---|---|
| `ios-simulator` | by hand | checks whether the app builds; produces a simulator app | no |
| `ios-certs` | by hand, once a year | creates certificate and provisioning profile | yes |
| `ios-release` | automatically for a tag `vX.Y.Z` | signed `.ipa`, upload to TestFlight | yes |

As with Android, the app loads its interface from `https://kopfwetter.app`. A new build is only needed for native changes
(Capacitor, plugins, icon, permissions, app name).

Unlike Android, iOS has **no file you can install directly**. The app only gets onto an iPhone through TestFlight (testing)
or the App Store.

---

## 0. Without an Apple account: check whether the app builds

In **Build → Pipelines**, start the job **`ios-simulator`** in a pipeline with ▶. If it runs green, the iOS project compiles.
If there are errors, an excerpt is in the log and the full protocol is `xcodebuild.log` in the artifacts. This is the
sensible first step before you spend money on the Apple account.

## 1. Once: create the Apple account and the app (in the browser)

1. Join the **Apple Developer Program**: [developer.apple.com/programs](https://developer.apple.com/programs/) (annual fee).
   As an individual, your legal name appears as the seller in the App Store; for a company name you need an organisation
   with a D-U-N-S number. Activation can take one to two days.
2. **Note the team ID:** developer.apple.com → *Account* → *Membership details* → *Team ID* (10 characters).
3. **Register the app ID:** *Certificates, Identifiers & Profiles* → *Identifiers* → **+** → *App IDs* → *App* →
   Description `Kopfwetter`, Bundle ID **Explicit** `app.kopfwetter`. No additional capabilities needed.
4. **Create the app in App Store Connect:** [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → *Apps* → **+** →
   *New App*: platform iOS, name `Kopfwetter` (must be free in the store, otherwise e.g. "Kopfwetter Stimmungstagebuch"),
   Primary Language German, Bundle ID `app.kopfwetter`, SKU `kopfwetter`, User Access *Full Access*.

## 2. Once: keys for the pipeline

### App Store Connect API key

With it the pipeline uploads builds and creates certificates, without your Apple password and without a 2FA prompt.

1. App Store Connect → *Users and Access* → *Integrations* → *App Store Connect API* → *Team Keys* → **+**.
   Name `GitLab CI`, Access **Admin** (creating certificates requires high privileges; after the first `ios-certs` run you
   can create a second key with *App Manager* and replace this one).
2. Note the **Key ID** and, at the top of the page, the **Issuer ID**.
3. **Download API Key:** the file `AuthKey_XXXXXXXXXX.p8` can be downloaded **only once**. Put it in the password manager
   right away.

### Password for match

fastlane *match* encrypts the certificate and profile before they are stored in GitLab:

```bash
openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 32; echo
```

Save it in the password manager ("Kopfwetter match").

### GitLab token (only for the first run)

Storing the certificates as *Secure Files* needs write access that the normal job token doesn't have:
project `kopfwetter/kopfwetter` → *Settings → Access tokens* → **Add new token**: name `ios-certs`, role **Maintainer**,
scope **api**, expiry in one week. Delete the token after step 3.

### CI/CD variables

*Settings → CI/CD → Variables*, all **Protected**, with *Expand variable reference* unticked:

| Key | Content | Visibility |
|---|---|---|
| `ASC_KEY_ID` | Key ID | Visible |
| `ASC_ISSUER_ID` | Issuer ID | Visible |
| `ASC_KEY_CONTENT` | `.p8` as Base64: `base64 -i AuthKey_XXXXXXXXXX.p8 \| pbcopy` | Masked and hidden |
| `APPLE_TEAM_ID` | team ID | Visible |
| `MATCH_PASSWORD` | password from above | Masked and hidden |
| `KW_GITLAB_TOKEN` | project token from above | Masked and hidden |

Then clear the clipboard: `pbcopy < /dev/null`.

## 3. Once: create certificate and profile

1. *Build → Pipelines* → **Run pipeline** on `main` (the branch must be protected; on gitlab.com `main` is by default).
2. Start the job **`ios-certs`** with ▶. fastlane creates an *Apple Distribution* certificate and an App Store profile for
   `app.kopfwetter` and stores both encrypted under *Settings → CI/CD → Secure Files*.
3. Check that files have appeared there.
4. Delete the variable `KW_GITLAB_TOKEN` and revoke the token under *Access tokens*. From now on the pipeline reads the
   Secure Files with its own short-lived job token.

An Apple account may only have a few distribution certificates at a time. Don't start the job repeatedly "to be safe"; it
reuses existing files.

## 4. Publishing a version

One tag builds Android **and** iOS:

```bash
git switch main && git pull
sh mobile/scripts/release.sh 1.1.0
git push && git push origin v1.1.0
```

`ios-release` sets `CFBundleShortVersionString` = `1.1.0` and `CFBundleVersion` = `10100` (same formula as for Android, see
the version table in the Android guide), signs, uploads to TestFlight and keeps the `.ipa` in the artifacts for 90 days. The
job doesn't wait for Apple's processing.

Then in App Store Connect:

1. *TestFlight*: the build appears after 10–30 minutes. For the first build Apple asks about **export compliance
   (encryption)**. Kopfwetter encrypts user data with standard algorithms (AES-256-GCM, Argon2id, HKDF, HMAC) and uses
   HTTPS. How to classify this is a question of US export law; read Apple's explanations in the dialogue and answer
   accordingly. Once the answer is settled, it can be stored as `ITSAppUsesNonExemptEncryption` in
   `ios/App/App/Info.plist`, and Apple no longer asks for every build.
2. **Internal tests:** *TestFlight → Internal Testing* → create a group and add yourself. Install the *TestFlight* app on the
   iPhone, accept the invitation, install Kopfwetter. Internal tests need no review.
3. **External tests** (up to 10,000 people via a link): the first build of each version goes through a short beta review.
4. **App Store:** create the version, select the build, store listing, privacy details, access for the review (see *Getting
   into the stores* in `mobile/README.md`) and submit for review.

`CFBundleVersion` must go up with every version. A new tag with a higher number is enough; the same tag can't be uploaded
to Apple twice.

## 5. Once a year

- The **certificate** expires after a year. `ios-release` then fails with a signing error: create a new `KW_GITLAB_TOKEN`
  (step 2), delete the old files under *Secure Files*, start `ios-certs` again, remove the token. App Store versions already
  installed are not affected.
- Renew the **Apple Developer Program** and **GitLab for Open Source**. Without the Apple membership the app disappears from
  the store; without the GitLab programme the macOS runners are no longer available.

## 6. Troubleshooting

| Message in the job log | Cause and fix |
|---|---|
| Job `ios-…` stays on *pending* for a long time | macOS machines are scarce, waiting is normal. Cancel and restart after an hour. |
| `ios-certs` / `ios-release` doesn't appear | Variables missing or not *Protected*, or the branch/tag isn't protected. |
| `Authentication credentials are missing or invalid` | `ASC_KEY_CONTENT` not entered as Base64, or Key ID and Issuer ID swapped. |
| `Could not find App ID with bundle identifier` | Step 1.3 is missing. |
| `No matching profiles found` / `Could not find certificate` | `ios-certs` hasn't run yet, or Secure Files deleted. |
| `Maximum number of certificates generated` | Revoke old distribution certificates in the developer portal under *Certificates*, restart `ios-certs`. |
| `401 Unauthorized` when saving the Secure Files | `KW_GITLAB_TOKEN` missing, expired, without scope `api` or not Maintainer. |
| `The bundle version must be higher than the previously uploaded version` | Set a higher tag. |
| `No suitable application records were found` | App missing in App Store Connect (step 1.4) or different bundle identifier. |
| Swift or Capacitor errors when compiling | Run `ios-simulator` first; `xcodebuild.log` from the artifacts shows where. |

If you're stuck: the last 50 lines of the job log are usually enough for a diagnosis.
