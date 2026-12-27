# Building and publishing the Android app

For iOS see [ios-release.md](ios-release.md). A tag `vX.Y.Z` builds both platforms.

The Android app is built exclusively in the GitLab pipeline. On the Mac you need neither Android Studio nor the Android
SDK, only `git`, `keytool` (comes with a JDK, see step 1) and a password manager.

**Overview**

| What | When | Result |
|---|---|---|
| Debug build | by hand, in any pipeline | `kopfwetter-0.0.0-dev.<commit>-debug.apk` for testing |
| Release build | automatically for a tag `vX.Y.Z` | signed `kopfwetter-X.Y.Z.apk`, `kopfwetter-X.Y.Z.aab`, checksums, release page |

**When do I need a new build at all?** The app loads its interface from `https://kopfwetter.app`. Changes to pages,
add-ons, texts and logic are in the app right after the server deploy, without a new APK. You only need a new build for
native changes: Capacitor version or plugins (e.g. fingerprint, reminders), icon and splash screen, Android permissions,
app name, server address in `capacitor.config`.

---

## 1. Once: create the signing key

The key proves to Android and Google Play that an update really comes from you. **If it is lost, you can never update the
published app again.** Treat it like a master key.

1. Install a JDK for `keytool` if `keytool -help` prints nothing (as the admin user):
   ```bash
   brew install --cask temurin
   ```
2. Generate a password and save it in the password manager right away (entry e.g. "Kopfwetter Android Keystore"):
   ```bash
   openssl rand -base64 32 | tr -dc 'A-Za-z0-9' | head -c 32; echo
   ```
   Letters and digits only: GitLab can then mask it, and `$` would be read as a variable in the pipeline.
3. Create the key, in a folder **outside** the repository:
   ```bash
   mkdir -p ~/Sicher/kopfwetter && cd ~/Sicher/kopfwetter
   keytool -genkeypair -v -keystore kopfwetter-release.jks -alias kopfwetter \
     -keyalg RSA -keysize 4096 -validity 10000
   ```
   - *Keystore password:* the password from step 2 (twice).
   - *Name, organisation, city …:* your choice, only stored in the certificate (e.g. first and last name, `Hannover`, `DE`).
   - `keytool` usually doesn't ask for a separate key password (PKCS12 format): it is the same as the keystore password.
4. Check:
   ```bash
   keytool -list -v -keystore kopfwetter-release.jks -alias kopfwetter
   ```
   Note the SHA-256 fingerprint in the password manager as well. It lets you check later whether an APK was signed by you.
5. Back up: the `.jks` file as an attachment in the password manager entry **and** in a second, encrypted backup
   (e.g. an encrypted disk image, or `age`-encrypted on an external drive). GitLab doesn't let you download file variables
   again. GitLab is not a backup.

The `.jks` file **never** goes into the repository. `einrichten.sh` and `gitleaks` raise an alarm if it does.

## 2. Once: set up GitLab

In the project `kopfwetter/kopfwetter`:

1. **Settings → CI/CD → Variables → Add variable**, four times:

   | Key | Type | Value | Protect | Mask |
   |---|---|---|---|---|
   | `KW_KEYSTORE_FILE` | **File** | content: the `.jks` file (see below) | ✔ | – |
   | `KW_KEYSTORE_PASSWORD` | Variable | password from step 1.2 | ✔ | ✔ (*Masked and hidden*) |
   | `KW_KEY_ALIAS` | Variable | `kopfwetter` | ✔ | – |
   | `KW_KEY_PASSWORD` | Variable | the same password | ✔ | ✔ (*Masked and hidden*) |

   Untick *Expand variable reference* for each of them.

   The `.jks` file is binary. A file variable takes text, so it is entered as Base64 and the pipeline converts it back.
   Copy the content to the clipboard:
   ```bash
   base64 -i ~/Sicher/kopfwetter/kopfwetter-release.jks | pbcopy
   ```
   and paste it as the value of `KW_KEYSTORE_FILE`. Then clear the clipboard (`pbcopy < /dev/null`).
2. **Settings → Repository → Protected tags → Add tag:** tag `v*`, *Allowed to create:* Maintainers.
   Only protected tags get the protected variables. Without this step no release build starts.
3. **Settings → CI/CD → Runners:** *Instance runners* must be enabled (default on gitlab.com).

## 3. Building a test version (debug)

1. Push your changes. Open the pipeline in **Build → Pipelines**.
2. Click ▶ on the job **`android-debug`**. The first run takes about 10–15 minutes (SDK download), after that the cache helps.
3. In the job, on the right: **Job artifacts → Download**, unpack the ZIP: `kopfwetter-0.0.0-dev.<commit>-debug.apk`.
4. Get it onto the phone (AirDrop doesn't work; mail it to yourself, use a cloud folder or open the artifact page directly
   in the phone's browser) and tap it. The first time, allow *installation from unknown sources* for the app you install from.

Debug builds always have `versionCode 1` and are signed with a changing test key. So uninstall the old app before the next
debug build. Your entries are stored encrypted on the server and are back after signing in; you have to set up sign-in on
the device again.

## 4. Publishing a version (release)

### Version numbers

The version is in `mobile/version.properties` and in the matching Git tag `vX.Y.Z`. The script `mobile/scripts/release.sh`
sets both in one step; you change nothing by hand. The pipeline stops if tag and file don't match. F-Droid needs the file,
because it builds the app from source itself (see [fdroid.md](fdroid.md)).

| Tag | versionName (visible) | versionCode (for Android/Play) |
|---|---|---|
| `v0.9.0` | 0.9.0 | 900 |
| `v1.0.0` | 1.0.0 | 10000 |
| `v1.0.1` | 1.0.1 | 10001 |
| `v1.2.3` | 1.2.3 | 10203 |
| `v2.0.0` | 2.0.0 | 20000 |

Formula: `major × 10000 + minor × 100 + patch`. Three rules follow from it:

- Tags always have exactly the format `vX.Y.Z`; `v1.0` or `1.0.0` makes the job stop with an error message.
- Minor and patch at most 99.
- Every version must be **higher** than the previous one. Google Play rejects equal or lower `versionCode`s, and Android
  won't install them as an update. A tag that has been published is not reused.

Rule of thumb: patch (`1.0.1`) for bug fixes, minor (`1.1.0`) for new features, major (`2.0.0`) for fundamental changes.

### Steps

```bash
git switch main && git pull
# optional: change notes for F-Droid, file name = versionCode
#   fastlane/metadata/android/de-DE/changelogs/10100.txt and en-US/changelogs/10100.txt
sh mobile/scripts/release.sh 1.1.0
git push && git push origin v1.1.0
```

The script checks that the new version is higher and that there are no uncommitted changes, sets
`mobile/version.properties`, commits ("release: Kopfwetter 1.1.0") and creates the tag.

The pipeline then builds:

1. `android-release`: signed APK and AAB, plus `kopfwetter-1.0.0.sha256`. The log shows
   `versionName=1.1.0 versionCode=10100` for checking.
2. `android-gitlab-release`: creates the page "Kopfwetter 1.0.0" with download links under **Deploy → Releases**.
   The files don't expire.

No release job to be seen? Then the tag isn't protected or `KW_KEYSTORE_FILE` is missing (step 2).

### Check before you distribute

Install the APK on a phone and click through briefly: sign in, enter a day, open the history. To verify the signature
(needs the Android SDK, so not on the Mac): `apksigner verify --print-certs kopfwetter-1.0.0.apk`. The SHA-256
fingerprint must match the one from step 1.4.

### Withdrawing a faulty tag

Only as long as the version hasn't been **uploaded anywhere**:

1. In GitLab under **Code → Tags**, click the bin icon next to the tag. Protected tags can only be deleted there; GitLab
   rejects `git push origin :refs/tags/…`. If a release page was created under **Deploy → Releases**, delete it first.
2. Delete it locally and set it again on the current commit (`mobile/version.properties` is already right):
   ```bash
   git tag -d v1.1.0
   git tag -a v1.1.0 -m "Kopfwetter 1.1.0" && git push origin v1.1.0
   ```

If the version is already on Google Play or F-Droid, use the next number instead
(`sh mobile/scripts/release.sh 1.1.1`).

## 5. Google Play

Account, store listing, mandatory declarations, test phase and automatic upload: [play-store.md](play-store.md).

## 6. Distributing directly (without a store)

You can offer the signed `kopfwetter-X.Y.Z.apk` from the release page yourself, e.g. as a download link on kopfwetter.app.
Updates install over the old version as long as they are signed with the same key and the `versionCode` goes up. An app
installed from Google Play **can't** be updated with the directly distributed APK (different signature through Play App
Signing). Users stay with the route they installed from.

F-Droid builds apps from source itself and uses its own metadata for that; the pipeline files aren't needed.
See [fdroid.md](fdroid.md).

## 7. Troubleshooting

| Message in the job log | Cause and fix |
|---|---|
| `Tag '…' hat nicht das Format vX.Y.Z` | Tag has the wrong format. Delete it (see above) and set it correctly. |
| `mobile/version.properties (…) passt nicht zum Tag` | Tag was set by hand. Delete it and create it with `sh mobile/scripts/release.sh X.Y.Z`. |
| Release job doesn't appear | Tag `v*` not protected, or `KW_KEYSTORE_FILE` missing or not "Protected". |
| `Keystore was tampered with, or password was incorrect` | `KW_KEYSTORE_PASSWORD` wrong, or Base64 content pasted incompletely. |
| `Invalid keystore format` | `KW_KEYSTORE_FILE` not entered as Base64 (step 2.1). |
| `Cannot recover key` | `KW_KEY_PASSWORD` is wrong; with PKCS12 it equals the keystore password. |
| `No key with alias 'kopfwetter'` | `KW_KEY_ALIAS` misspelled. Check the alias with `keytool -list -keystore …`. |
| `SDK location not found` / licence errors | Clear the cache: *Build → Pipelines → Clear runner caches*, then restart. |
| Job stops after 60 minutes | First run without cache was too slow: *Settings → CI/CD → General pipelines → Timeout* to 90 minutes. |
| Google Play: "Version code … has already been used" | Set a higher tag. |
| Phone: "App not installed" | Uninstall the old version with a different signature (e.g. debug) first. |

If you're stuck: the last 50 lines of the job log are usually enough for a diagnosis.

## 8. Building locally (only if you must)

With the Android SDK and JDK 21 installed, in the folder `mobile/`:

```bash
npm ci --ignore-scripts && npm run build && npx cap sync android && cd android
export KW_VERSION_NAME=1.0.0 KW_VERSION_CODE=10000
export KW_KEYSTORE_FILE=~/Sicher/kopfwetter/kopfwetter-release.jks KW_KEY_ALIAS=kopfwetter
read -rs KW_KEYSTORE_PASSWORD && export KW_KEYSTORE_PASSWORD KW_KEY_PASSWORD="$KW_KEYSTORE_PASSWORD"
./gradlew bundleRelease assembleRelease
```

Here `KW_KEYSTORE_FILE` is an ordinary file path, not Base64.
