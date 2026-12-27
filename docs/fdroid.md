# Publishing Kopfwetter on F-Droid

F-Droid builds the app from source itself. Because Kopfwetter is built **reproducibly**, F-Droid compares its build with
the signed APK from your GitLab release page and, if they match, publishes **your** signature. That way users can switch
between F-Droid and the GitLab APK. You still don't submit an APK but a build recipe (`metadata/app.kopfwetter.yml`) in the
repository [fdroiddata](https://gitlab.com/fdroid/fdroiddata). F-Droid reads the description, screenshots and change notes
from this repository (`fastlane/metadata/android/`).

## What is already prepared in the code

| Item | Where |
|---|---|
| No Google libraries (no `google-services` plugin, no Firebase, no Play Services) | `mobile/android/build.gradle`, `mobile/android/app/build.gradle` |
| Server selectable in the app, so no anti-feature *TetheredNet* | start screen → *Server* → *Change* |
| Version readable in the source (F-Droid doesn't know the GitLab variables) | `mobile/version.properties`, set by `mobile/scripts/release.sh` |
| Title, short and long description, icon, six screenshots, change notes (German, English) | `fastlane/metadata/android/de-DE/`, `en-US/` |
| Same build environment as F-Droid (Debian trixie, Debian OpenJDK 21, identical Node archive) | `.gitlab-ci.yml`, template `.android` |
| APK without encrypted dependency data, Git info and baseline profiles (otherwise not byte-identical) | `mobile/android/app/build.gradle` |
| Fixed download address per version: `…/-/releases/vX.Y.Z/downloads/kopfwetter-X.Y.Z.apk` | job `android-gitlab-release` |
| Template of the build recipe | `docs/fdroid/app.kopfwetter.yml` |

## 1. Publish a version with all changes

F-Droid builds a particular tag. It must contain the changes listed above:

```bash
git switch main && git pull
git add -A && git commit -m "F-Droid: reproducible builds"
git push
sh mobile/scripts/release.sh 1.1.1
git push && git push origin v1.1.1
```

The pipeline builds APK, AAB and the iOS version from it as usual. That is independent of F-Droid.

## 2. Check that the build works without your pipeline

F-Droid has neither your CI variables nor your key. The job `android-debug` builds without either; if it runs green for the
tagged commit, the chances are good. Also check that there is no `google-services.json` in `mobile/android/`.

## 3. Set the Node version for the build recipe

The app needs Node.js 22 (Capacitor 8). F-Droid's build server has an older version, so the recipe downloads the official
Node archive and verifies its checksum. Look up the current version at
[nodejs.org/dist/latest-v22.x](https://nodejs.org/dist/latest-v22.x/), then:

```bash
V=22.X.Y   # enter the current 22 version
curl -fsSL https://nodejs.org/dist/v$V/SHASUMS256.txt | grep "linux-x64.tar.xz"
```

In `docs/fdroid/app.kopfwetter.yml`, replace `NODE_VERSION` (twice) with the version and `NODE_SHA256` with the checksum.

F-Droid also requires the full commit hash instead of the tag in the `commit` field:

```bash
git rev-list -n 1 v1.1.1
```

Enter the output (40 characters) in place of `FULL_COMMIT_HASH`. For automatic updates F-Droid fills in the hash itself.

### Enter the signature fingerprint

`AllowedAPKSigningKeys` is the SHA-256 fingerprint of your signing certificate, in lower case and without colons:

```bash
keytool -list -v -keystore ~/Sicher/kopfwetter/kopfwetter-release.jks -alias kopfwetter \
  | sed -n 's/.*SHA256: //p' | tr -d ':' | tr 'A-F' 'a-f'
```

Enter the output (64 characters) in place of `SIGNING_KEY_SHA256`. The fingerprint is public and not a secret.

### Test reproducible builds beforehand

The pipeline of your `fdroiddata` fork also builds without a merge request: commit the file in the fork and look at the
branch's pipeline. At the end of the job `fdroid build` it says whether the APK matches the one on the release page
(`… is identical` / `verified`). If they differ, the log lists the differing files in the APK. That log is what you need
for tracking down the cause.

Common causes of differences and what is already done about them:

| Cause | Countermeasure |
|---|---|
| different JDK or Node version | CI uses Debian trixie with Debian OpenJDK 21 and the same Node archive as the recipe. New Node version → change it in `.gitlab-ci.yml` **and** in the recipe. |
| Google's encrypted dependency data in the APK | `dependenciesInfo.includeInApk = false` |
| Git information in the APK | `vcsInfo.include = false` |
| baseline profiles | tasks `*ArtProfile*` disabled |
| Debian security update of the JDK between your build and F-Droid's | rarely relevant; then publish a new patch version |

## 4. Merge request at fdroiddata

**When:** F-Droid only accepts apps that have been maintained for more than three months (which is why the first request was
closed). Only submit once the repository and the first releases are clearly older than three months, and refer to the closed
first request in the merge request.

1. Open [fdroid/fdroiddata](https://gitlab.com/fdroid/fdroiddata) on GitLab and click **Fork** (into your personal namespace).
2. In the fork, create a branch `app.kopfwetter` and the file `metadata/app.kopfwetter.yml` with the content of
   `docs/fdroid/app.kopfwetter.yml` (the two comment lines at the top can go). This works entirely in the web interface:
   *Code → Repository → + → New file*.
3. Open a **merge request** against `fdroid/fdroiddata:master`, choose the template *App inclusion* and fill in the
   checklist. The description should say:
   - the app collects no data apart from encrypted entries on the chosen server, no tracking
   - the app needs a Kopfwetter server; the default is kopfwetter.app, your own server can be set in the app, and the
     server code is in the same repository under AGPL-3.0
   - whether AI helped to create it, if the template asks
4. The merge request's pipeline checks format and licence and attempts the build. If it fails, the job log says why; fixes in
   the Kopfwetter repo need a new tag (`release.sh 1.1.1`) and the new version in the template.
5. An F-Droid maintainer then reviews by hand. Questions arrive as comments in the merge request. This often takes a few weeks.

After the merge, Kopfwetter appears after the next build run at `https://f-droid.org/packages/app.kopfwetter/`. Then enter
this address as `FDROID_URL` in the server's `.env` so that the landing page links to it.

## Questions the reviewers may ask

- **Prebuilt libraries in `static/vendor/`** (Argon2 with embedded WebAssembly, jsPDF): origin and versions are in
  `THIRD_PARTY_NOTICES.md`. If F-Droid requires a build from source, the files can be generated from npm during the build
  instead of being shipped.
- **esbuild** brings a prebuilt program for the build via npm. If that isn't accepted, the bundling step can be switched to a
  pure JavaScript solution.
- **Category:** the template uses *Sports & Health*. If a reviewer suggests another, just accept it.

## Updates

After inclusion you don't have to submit anything else. F-Droid regularly checks for new tags `vX.Y.Z`, reads the version
from `mobile/version.properties` and builds. Create a change note for each version; the file name is the versionCode:

```
fastlane/metadata/android/de-DE/changelogs/10200.txt
fastlane/metadata/android/en-US/changelogs/10200.txt
```

500 characters at most, then `sh mobile/scripts/release.sh 1.2.0` as usual. It usually takes a few days until a new version
appears on F-Droid.

**Signature:** F-Droid only publishes if its build matches your signed APK, and then distributes your signature. Anyone who
installed Kopfwetter from F-Droid can therefore also install updates from the GitLab release page and vice versa. Google
Play is the exception (Play App Signing signs with Google's key). If a build differs, the version doesn't appear on F-Droid
until the difference is fixed. So never delete release pages and their APKs.

## Renewing the screenshots

The images in `fastlane/metadata/android/*/images/phoneScreenshots/` come from the demo (sample data). Take new ones after
larger changes to the interface; size 1078 × 2338 pixels, PNG.
