# Kopfwetter Labs – test app for new features

Kopfwetter Labs is a second Android app (`app.kopfwetter.labs`, amber icon) alongside the regular one.
Test features such as the journal are visible in it from the start. It is never published: no release, no F-Droid,
no Play Store. The release build and reproducible builds are not affected (separate build type `labs`).

## One-off setup

1. Create the branch: `git switch -c labs && git push -u origin labs`
2. In GitLab under **Settings → Repository → Protected branches**, protect the branch `labs`
   (Allowed to merge / push: Maintainers). Without protection the job doesn't get the keystore variables
   and doesn't appear at all.

The app is signed with the same release key as the regular app. Because it has its own app ID, the two don't interfere.

## Building a new test version

```sh
git switch labs
git merge main          # or: merge a feature branch
git push
```

The job `android-labs` builds `kopfwetter-labs.apk`. Download it under **Build → Pipelines → pipeline → android-labs →
Job artifacts**, or always the latest one at

    https://gitlab.com/kopfwetter/kopfwetter/-/jobs/artifacts/labs/raw/kopfwetter-labs.apk?job=android-labs

Open the APK on the phone and allow installation from this source. Every pipeline has a higher `versionCode`
(pipeline number), so updates install over the previous Labs version.
Version name: `<version from mobile/version.properties>-labs.<pipeline number>`.

## Test features

The new layout was a test feature until 1.3.0 and is now on for everyone.

| Test feature | What it does | In Labs |
| --- | --- | --- |
| Journal | Entries with prompts, on-device search, "only for me" | off, switch on under More → Add-ons |
| Reminders | Appointments and tasks on one day or on weekdays, tick them off on Today, optionally with a notification | off, switch on under More → Add-ons |
| Notifications | Medication at the planned time (as long as it isn't recorded) and reminders. Scheduled on the device for the next 8 days, without names on the lock screen unless chosen otherwise. In the browser only while Kopfwetter is open | off, switch on per device under More → Notifications |
| Own activities | Enter your own activities in the check-out; recently used ones are suggested | on |
| Nothing preselected | New accounts without saved settings start in Labs without any add-ons switched on | on |

## What is different

- Its own name and icon (`mobile/android/app/src/labs/res`).
- Its own local storage: you set up sign-in, lock and biometric unlock separately in Labs.
- Same account and same data: what you write in Labs is stored encrypted on your server. Test add-ons (e.g. journal) are
  only shown by Labs or by the web app after `?labs=1`; the regular app hides them even if you switched them on in Labs.
  `?labs=0` only hides them, entries and switches are kept.
- The web app recognises the Labs build by `<meta name="kw-labs">`, which `build-www.mjs` inserts when `KW_LABS=1`.

## Notes

- If the project is public and pipelines are publicly visible, anyone can download the Labs APK. The code is public
  anyway. If you don't want this, set the visibility of artifacts under **Settings → CI/CD → General pipelines** or add
  `artifacts: access: developer` to the job android-labs.
- Test features can create data that older app versions don't show. It isn't lost.
- iOS: there is no Labs app. It would need a second bundle ID and its own TestFlight entry.

## A note on permissions

For notifications, the plugin `@capacitor/local-notifications` is included in all Android builds. That puts
`POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` and `WAKE_LOCK` in the manifest of the regular app too; permission is only
requested when someone switches on notifications in Labs. `SCHEDULE_EXACT_ALARM` is deliberately removed
(`tools:node="remove"`): reminders then arrive within a few minutes of the set time.
