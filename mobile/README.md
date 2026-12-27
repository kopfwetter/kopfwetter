# Kopfwetter for iOS and Android (Capacitor 8)

The app contains the same interface as the website (`../static`). It is copied into the app when building, instead of
merely displaying the website. The app talks to your server over HTTPS. As in the browser, entries and tests are
end-to-end encrypted.

| | Web | App |
|---|---|---|
| Sign-in | HttpOnly cookie, 12 h | Bearer token in the **Keychain / Android Keystore**, 7 days (`NATIVE_SESSION_HOURS`) |
| Encryption | WebCrypto | WebCrypto, with a bit-identical replacement if needed (noble, audited) |
| PDF/CSV | Download | Share menu (Files, Mail, AirDrop, Print …). The copy in the app cache is deleted after 2 minutes |
| Cloud backup | – | switched off on Android (keys stay on the device) |

## Requirements

- Node.js 20 or later
- **iOS:** a Mac with a current Xcode. For real devices and the App Store: Apple Developer Program (99 USD/year). The simulator is free.
- **Android:** Android Studio (SDK 36). For Google Play: 25 USD once.
- Your server must be reachable over **HTTPS with a valid certificate** (for example through the Cloudflare Tunnel).

## Setup

1. **Server address** in `app.config.json`: the default is `"server": "https://kopfwetter.app"`.
2. Check the **app ID** in `capacitor.config.json` (`app.kopfwetter`). Use a domain you own, in reverse notation. It can't
   be changed after the first release. If you change it, also change it in `android/app/build.gradle` (`applicationId`,
   `namespace`) and in the Xcode project (bundle identifier).
3. Build and open:

```bash
npm install
npm run ios        # builds www/, syncs and opens Xcode
npm run android    # builds www/, syncs and opens Android Studio
```

In Xcode: choose the team under *Signing & Capabilities*, then Run (simulator or iPhone).
In Android Studio: Run (emulator or device).

**Test in the simulator first** that signing in works and "End-to-end encrypted" is shown at the top.

After every change to the web interface (`../static`), `npm run sync` and a new build are enough.

## Building the Android app (GitLab CI)

The Android app is built in the GitLab pipeline; you don't need Android Studio locally. The full guide (signing key, CI/CD
variables, debug and release builds, version numbers from the tag, Google Play, troubleshooting) is in
[`docs/android-release.md`](../docs/android-release.md), Google Play in [`docs/play-store.md`](../docs/play-store.md), F-Droid in [`docs/fdroid.md`](../docs/fdroid.md).

In short: debug APK via the manual job `android-debug`; release with `git tag -a v1.2.3 -m "…" && git push origin v1.2.3`
(gives versionName `1.2.3`, versionCode `10203`).

## Building the iOS app (GitLab CI)

The pipeline builds the iOS app on GitLab's macOS runners, with fastlane for signing and the TestFlight upload.
Apple account, API key, certificates and publishing: [`docs/ios-release.md`](../docs/ios-release.md).
Without an Apple account, the manual job `ios-simulator` checks whether the app builds. AltStore PAL (EU): [`docs/altstore-pal.md`](../docs/altstore-pal.md).

## Server settings for the app

By default the app connects to the server in `app.config.json` (`https://kopfwetter.app`). On the start screen, your own
Kopfwetter server can be entered under **Server → Change** (`https://` only, without a path). Before switching, the app
checks whether a Kopfwetter server answers there; when switching, it signs out and forgets the stored keys. For the app
to reach a self-hosted server, the app origins must be listed there in `NATIVE_ORIGINS` (default below).

In the server's `.env` (the defaults usually fit):

```
NATIVE_ORIGINS=capacitor://localhost,https://localhost   # iOS and Android
NATIVE_SESSION_HOURS=168                                 # how long you stay signed in in the app
```

**Cloudflare Access:** if there is an Access policy with a browser login in front of your server, the app can't get through.
Exclude `/api/*` from the policy (or do without Access). The app has its own sign-in with 2FA anyway.

## Icons and splash screen

The sources are in `assets/` and are derived from the favicon design. After changes:

```bash
npm run assets && npx cap sync
```

## Getting into the stores: what to watch for

- **Privacy policy URL:** `https://kopfwetter.app/datenschutz` (required by Apple and Google).
- **Deleting the account in the app:** available (Security → Delete account). Apple requires this for apps with registration.
- **Access for the review:** create an approved test account beforehand and give the username, password and a
  **recovery code** or the 2FA secret in the review notes. Otherwise the reviewers can't test the app. Delete the account afterwards.
- **Health:** declare health data under *App Privacy* in App Store Connect. For Google Play, fill in the declaration for
  health apps and the *Data safety* section. The app states that it makes no diagnosis and replaces no treatment, and it
  lists crisis numbers. That is expected of mental health apps.
- **Age rating:** because of the topics depression and suicidal thoughts (PHQ-9, question 9), answer the questionnaires accordingly.
- If the app is only meant for you and a few people, **TestFlight** (iOS) or an **internal test track** (Android) is
  simpler than a public release.

## What could not be tested here

Native compilation (Xcode, Gradle) could not run here because it needs macOS and the Android SDK. Tested are:
the connection from a foreign origin with a bearer token and without cookies, the CORS rules, saving through the
platform layer, and that the crypto replacement is bit-identical to WebCrypto, also in the real app flow.

## Possible next steps

- a daily reminder via local notification (`@capacitor/local-notifications`), e.g. every 14 days for the PHQ-9
