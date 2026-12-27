# Publishing Kopfwetter on Google Play

The pipeline already builds the signed AAB for every tag (`android-release`, see [android-release.md](android-release.md)).
This guide describes the way into the Play Store: account, app entry, mandatory declarations, test phase and, once a
service account is set up, the automatic upload from the pipeline. Menu names in the Play Console may differ slightly.

**Schedule for a new personal account:** about three to four weeks. Account and identity verification (a few days), closed
test with at least 12 people over 14 consecutive days, application for production access (a few days), review of the first
version (usually a few days).

---

## 1. Developer account

1. Open [play.google.com/console/signup](https://play.google.com/console/signup) with a Google account you will keep
   permanently (ideally one just for Kopfwetter or your studio).
2. Choose the account type:
   - **Personal:** quick, but new personal accounts are subject to the testing requirement (step 5). Name and country are
     shown publicly in the store.
   - **Organisation:** needs a D-U-N-S number (free, can take a few weeks) and a business, e.g. a registered sole
     proprietorship. Organisation accounts have no testing requirement, and the store shows the business name. A personal
     account can't be converted later.
3. Pay the one-off fee (25 USD) and complete identity verification (ID, address, phone number).

## 2. Create the app

*All apps → Create app*:

| Field | Entry |
|---|---|
| App name | `Kopfwetter` (max. 30 characters; "Kopfwetter – Stimmungstagebuch" works too) |
| Default language | German – de-DE |
| App or game | App |
| Free or paid | Free (can't be changed to paid later) |
| Declarations | Confirm the programme policies and US export laws |

The package name `app.kopfwetter` is fixed with the first uploaded AAB and can't be changed afterwards.

**Play App Signing** stays on (default). Your key from the pipeline is then the *upload key*, and Google signs the
installations with an app signing key of its own. As a result, anyone who installs Kopfwetter from Google Play can't switch
to the APK from GitLab or F-Droid without reinstalling, and vice versa.

## 3. Store listing

*Grow → Store presence → Main store listing*. All content is already in the repository:

| Field | File (in `de-DE` and `en-US`) |
|---|---|
| Short description (80 characters) | `fastlane/metadata/android/<language>/short_description.txt` |
| Full description | `…/full_description.txt` |
| App icon 512 × 512 | `…/images/icon.png` |
| Feature graphic 1024 × 500 | `…/images/featureGraphic.png` |
| Phone screenshots | `…/images/phoneScreenshots/1.png` … `6.png` |

Add English under *Manage translations → Add your own translations → English (United States)*.
Later the pipeline job `android-play-listing` can upload all of this automatically (step 7).

*Store settings*: category **Health & Fitness** (or *Medical*, only if you want that; Kopfwetter is not a medical device),
contact email, website `https://kopfwetter.app`.

## 4. App content (mandatory declarations)

*Policy → App content*. All items must be green before a version goes into a test or into production.

| Item | What to enter |
|---|---|
| Privacy policy | `https://kopfwetter.app/datenschutz` |
| App access | "All or some functionality is restricted" → access for the reviewers, see below |
| Ads | No ads |
| Content rating | IARC questionnaire; category "All other app types", answer No to all questions about violence, sexuality, gambling etc. No interaction between users. |
| Target audience | **18 and over** (avoids the additional Families policies; a decision you make deliberately) |
| Data safety | see below |
| Health apps | Mandatory for all apps. Tick: *Health and fitness → Stress management, relaxation, mental acuity* and *Medical → Mental and behavioural health*; not a medical device. |
| Government app, financial features, news app | No |

### Access for the reviewers

Kopfwetter requires sign-in with a password and a two-factor code. Create a **dedicated review account** on kopfwetter.app
(e.g. `play-review`), enter a few sample days and state under *App access*:

- username and password
- the **TOTP key** (Base32 text from the 2FA setup), noting that any authenticator app generates the six-digit code from it
- note: "On first start, change nothing under *Server* (default kopfwetter.app)."

The review account only contains sample data. After approval you can change the password, but then also update the details in
the Play Console, otherwise the review of the next update fails.

### Data safety

Entries are encrypted on the device and unreadable for the server. Under Google's rules, end-to-end encrypted data that only
sender and recipient can read doesn't have to be declared. With Kopfwetter, sender and recipient are the same person.

| Question | Answer |
|---|---|
| Does the app collect or share user data? | **Yes** (the username is not end-to-end encrypted) |
| Data encrypted in transit? | Yes |
| Account creation | Username and password (plus two-factor) |
| Request deletion | Yes: in the app (*More → Security → Delete account*) and on the web at `https://web.kopfwetter.app` |
| Data type | *Personal info → User IDs* (username): collected, not shared, required, purpose *Account management* and *Fraud prevention, security* |
| Health data, notes, questionnaires | **don't declare**, end-to-end encrypted |
| Analytics, crash reports, advertising ID, location | not present |

The server uses the IP address only briefly in memory to limit sign-in attempts; under Google's rules, such ephemeral
processing doesn't have to be declared. Still check the details against your privacy policy and your server configuration
(e.g. whether an upstream proxy logs IP addresses). You are responsible for their accuracy.

## 5. Closed test (12 people, 14 days)

Mandatory for new personal accounts before production access:

1. *Testing → Closed testing → Create track* (or use the existing "Alpha" track), choose countries (e.g. Germany, Austria,
   Switzerland).
2. *Testers*: create an email list with **at least 15** Google accounts, as a buffer in case someone drops out. Family,
   friends, people from your other projects.
3. New release in the track: upload the AAB (the first one by hand, see step 6) and enter the change note.
4. Send the testers the **invitation link**. Each person has to open the link, confirm "Become a tester" and install the app
   through Google Play.
5. Let it run for 14 days. The testers should really use the app and stay in; anyone who leaves in between no longer counts.
   Take feedback seriously and ship updates if needed (new tag → new AAB in the same track).
6. Then *Apply for production access* in the dashboard and answer the questions about the test (how you found testers, what
   feedback, what changed).

## 6. Upload the first AAB and publish

1. Open the release page of the version you want (*Deploy → Releases*) and download `kopfwetter-X.Y.Z.aab`.
2. In the Play Console, in the track (internal, closed or later production), *Create new release* → upload the AAB. The
   version name is taken over; change notes from `fastlane/metadata/android/*/changelogs/<versionCode>.txt`.
3. *Review and roll out the release*. For production: choose countries under *Production → Countries/regions*.

The first AAB must be uploaded by hand; after that the pipeline takes over.

## 7. Automatic upload from the pipeline

### Set up a service account (once)

1. [console.cloud.google.com](https://console.cloud.google.com) → new project `kopfwetter-play`.
2. *APIs & Services → Library* → enable the **Google Play Android Developer API**.
3. *IAM & Admin → Service accounts → Create service account*, name `gitlab-ci`, no project roles.
4. In the service account, *Keys → Add key → JSON*. The file is downloaded. Put it in the password manager right away; it
   gives access to your Play account.
5. Play Console → *Users and permissions → Invite new users* → email address of the service account
   (`gitlab-ci@kopfwetter-play.iam.gserviceaccount.com`), app Kopfwetter, permissions *Release apps to testing tracks*,
   *Manage releases* and *Edit store listing*. It can take a few hours for the permission to take effect.
6. GitLab → *Settings → CI/CD → Variables*: `PLAY_JSON_KEY`, type **File**, content of the JSON file, **Protected**.

### What the pipeline does then

| Job | When | What |
|---|---|---|
| `android-play` | automatically for a tag `vX.Y.Z` | uploads the AAB and the change notes to the track `PLAY_TRACK` |
| `android-play-listing` | by hand | uploads texts, icon, feature graphic and screenshots from `fastlane/metadata/android` |

Two variables control the upload; they are in `.gitlab-ci.yml` and can be overridden under *Settings → CI/CD → Variables*:

| Variable | Default | Meaning |
|---|---|---|
| `PLAY_TRACK` | `internal` | `internal` (internal test), `alpha` (closed test), `beta` (open test), `production` |
| `PLAY_RELEASE_STATUS` | `draft` | As long as the app has never been published, Google only accepts drafts. After that `completed`, and the release goes straight out. |

Recommended: during the closed test `PLAY_TRACK=alpha`, `PLAY_RELEASE_STATUS=draft`. Every release arrives as a draft and you
release it in the console. After approval for production, `PLAY_TRACK=production` and `PLAY_RELEASE_STATUS=completed` if every
tag should be published directly, or stay with `draft` and check every release in the console.

## 8. Troubleshooting

| Message | Cause and fix |
|---|---|
| `Package not found: app.kopfwetter` | The first AAB hasn't been uploaded by hand yet (step 6), or the service account has no access to the app. |
| `The caller does not have permission` | The service account's permissions in the Play Console are missing or not yet in effect. |
| `Only releases with status draft may be created on draft app` | Leave `PLAY_RELEASE_STATUS=draft` until the app has been published once. |
| `Version code … has already been used` | Create a higher tag with `release.sh`. |
| `Your app must target Android 16 (API level 36)` | Increase `targetSdkVersion` in `mobile/android/variables.gradle` (currently 36). |
| Rejection because of app access | Check the review account, password and TOTP key in *App access*. |
| Rejection because of health information | Description and screenshots must not promise healing; the note "not a medical device" is in the description. |
