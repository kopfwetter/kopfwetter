**English** · [Deutsch](README.de.md)

# Kopfwetter – mood diary (self-hosted)

Daily mood diary: mood, anxiety, drive (each 1–10), activities, medication and a note,
plus a chart (7 days, 30 days or 3 months), a history and a CSV backup.
FastAPI + SQLite in one container, **with multiple accounts, registration with approval, two-factor login and end-to-end encryption**.

> **Not a medical device.** Kopfwetter is a diary and does not replace diagnosis or treatment. In a crisis in Germany: Telefonseelsorge 0800 111 0 111 or 0800 111 0 222, emergency number 112. In other countries: [findahelpline.com](https://findahelpline.com).

**More documents:** [Cryptography and threat model](docs/CRYPTO.md) · [Reporting security issues](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Third-party licences](THIRD_PARTY_NOTICES.md) · [Release checklist](docs/RELEASE-CHECKLIST.md)

**App releases** (in German): [Android](docs/android-release.md) · [Google Play](docs/play-store.md) · [F-Droid](docs/fdroid.md) · [iOS](docs/ios-release.md) · [AltStore PAL](docs/altstore-pal.md) · [Labs test app](docs/labs.md)


**Repositories:** the app (this repository, AGPL-3.0) and **kopfwetter/crypto** with the specification, test vectors and drafts for sharing and post-quantum cryptography (Apache-2.0).

## Security model

| | |
|---|---|
| **Sign-in** | Password **and** a 6-digit code from an authenticator app (TOTP). Each code is valid only once (replay protection). There are also 10 recovery codes in case your phone is gone. |
| **Brute force** | After 5 failed attempts sign-in is locked for 15 minutes. |
| **Encryption** | All content is encrypted in the browser with a random **data key** (AES-256-GCM) **before** it is sent. The server only stores the data key wrapped: with a key derived from the password (Argon2id with 64 MiB, then HKDF) and optionally with the recovery key. |
| **Metadata** | All content lives in one table with random-looking identifiers (HMAC) and is padded to fixed sizes. The server sees neither the date nor the type of a record nor the length of a note. |
| **Lock** | After 5, 15 or 60 minutes of inactivity or on closing, the app locks. It is unlocked with the password, in the iOS and Android apps optionally by fingerprint or Face ID. |
| **Biometrics (apps only)** | Off by default, switched on under "Security" with the password. The data key is then also kept in the Android Keystore or the iOS Keychain, on this device only. It becomes unusable as soon as new fingerprints or a new face are enrolled. The server is not involved. |
| **Recovery** | A recovery key (160 bits, 32 characters) together with the second factor can set a new password. The server only stores an Argon2id hash of it and the wrapped data key. |
| **Password** | The password itself never reaches the server. It only receives a login key derived from it and stores an Argon2id hash of that. |
| **2FA secret** | Stored encrypted in the DB (key from `APP_SECRET`). |
| **Session** | `__Host-` cookie with HttpOnly, Secure and SameSite=Strict, valid for 12 h. The database only knows the token's hash. |
| **Browser hardening** | Strict CSP (own scripts only, no external sources; `wasm-unsafe-eval` only for Argon2), HSTS, no framing, CSRF protection via header and origin checks. |
| **Container** | read-only, all capabilities dropped, `no-new-privileges`, port on 127.0.0.1 only. |

What the server **still sees**: how many records there are, their size class and the time of your last sign-in. Details in [docs/CRYPTO.md](docs/CRYPTO.md).

> ⚠️ **Forgotten password and no recovery key = entries lost.** Nobody, not even an admin, can
> restore them then. After sign-in the app reminds you to create a recovery key
> ("Security" section). With it and the code from the authenticator app (or one of the ten recovery codes)
> you can set a new password under "Forgot password?". The entries stay unchanged.

## Setup

```bash
cp .env.example .env
# enter APP_SECRET and SETUP_TOKEN:
openssl rand -hex 32      # -> APP_SECRET
openssl rand -base64 24   # -> SETUP_TOKEN
mkdir -p data && chown 1000:1000 data     # rootless Podman: use ./data:/data:U in the volume instead
docker compose up -d --build              # or: podman compose up -d --build
```

1. Open the page over **HTTPS**. Encryption in the browser needs a secure context; for testing `http://localhost` also works.
2. **First account:** enter username, password and setup code (`SETUP_TOKEN`), scan the QR code and confirm with the first code. This account is an admin and active immediately.
3. Save the recovery codes.
4. Then clear `SETUP_TOKEN` in `.env` and run `docker compose up -d`.

## Accounts and registration

- **Registration:** anyone can create an account with username, password and mandatory 2FA (`REGISTRATION_OPEN=1`).
- **Approval:** new accounts can only be used once an admin approves them in the "Administration" section (`REQUIRE_APPROVAL=1`). Unapproved accounts disappear after `PENDING_DAYS` days.
- **Administration (admins):** approve, reject, lock, unlock, make admin, delete. Admins see **no** entries of other accounts, because those are encrypted with their passwords.
- **Self-deletion:** every account can delete itself under "Security" with password and code, including all entries.
- **Abuse protection:** at most 5 registrations per hour and IP address, at most 20 sign-in attempts per 15 minutes and IP address, 15-minute lock after 5 failed attempts per account, limits `MAX_USERS` and `MAX_PENDING`.
- **No username probing:** at sign-in there is no way to tell whether a username exists. At registration this is unavoidable ("already taken").

### Legal notice, privacy policy, consent

The app ships both pages: **`/impressum`** (legal notice) and **`/datenschutz`** (privacy policy). They are generated from your details in `.env`
(`OPERATOR_NAME`, `OPERATOR_STREET`, `OPERATOR_CITY`, `OPERATOR_EMAIL`, optionally `OPERATOR_PHONE`, `HOSTER`, `USE_CLOUDFLARE`,
`BACKUP_RETENTION_DAYS`, `SUPERVISORY_AUTHORITY`). If a mandatory detail is missing, the page shows a placeholder highlighted in yellow,
and a notice appears in the log on startup. The texts are in `legal.py`.

At registration, everyone must **explicitly consent to the storage of their health data**
(Art. 9(2)(a) GDPR). The time and the version of the privacy policy are stored with the account as proof
(`consent_at`, `consent_version`). Consent is withdrawn via "Delete account". If you change the substance of the policy,
increase `PRIVACY_VERSION` in `legal.py`.

The app writes no access logs (`--no-access-log`). IP addresses are only kept in memory for up to an hour for rate limiting.

Please check before going live:
- Conclude **data processing agreements** with your hoster and with Cloudflare (possible in the customer account with both).
- The policy only describes Cloudflare if `USE_CLOUDFLARE=1` is set.
- This is a carefully written template, **not legal advice**. With open registration for health data, having experts look at it is worthwhile.

### Legal aspects of open registration

As soon as other people create accounts, you are the **controller within the meaning of the GDPR**, and health data is involved (Art. 9 GDPR).
The entries are end-to-end encrypted, but usernames, timestamps and IP addresses in logs are personal data.
Legal notice and privacy policy are built in (see above). To use your own pages, set `PRIVACY_URL` and `IMPRINT_URL`.
Don't present the project as a medical service. This is not legal advice. Get advice if in doubt.

## Going online (Cloudflare Tunnel)

```yaml
# cloudflared config.yml – all addresses point to the same container
ingress:
  - hostname: kopfwetter.app
    service: http://localhost:8085
  - hostname: web.kopfwetter.app
    service: http://localhost:8085
  - hostname: gefuehle.kopfwetter.app
    service: http://localhost:8085
  - hostname: fragebogen.kopfwetter.app
    service: http://localhost:8085
  - hostname: tabletten.kopfwetter.app
    service: http://localhost:8085
  - hostname: muster.kopfwetter.app
    service: http://localhost:8085
  - hostname: therapie.kopfwetter.app
    service: http://localhost:8085
  - hostname: journal.kopfwetter.app
    service: http://localhost:8085
  - hostname: teilen.kopfwetter.app
    service: http://localhost:8085
  - service: http_status:404
```

Each hostname also needs a DNS record pointing to the tunnel, e.g.
`cloudflared tunnel route dns <tunnel> muster.kopfwetter.app`. Then `sudo systemctl restart cloudflared`.

- Do **not** set `httpHostHeader`, because the app compares `Origin` with `Host`.
- Optionally, as an extra layer: a **Cloudflare Access** policy for your email only. Then an attacker first has to get past Cloudflare and then still defeat password and 2FA.
- With another reverse proxy (Caddy, Traefik): terminate TLS there and set `X-Forwarded-*`.

## Landing page and web app

One container, two addresses:

- **`kopfwetter.app`** shows the landing page with features, security, apps, roadmap and FAQ (`landing.py`,
  `static/landing.css`, no JavaScript). Legal notice and privacy policy are available on both addresses.
- **`web.kopfwetter.app`** shows the web app. For that, set `WEB_URL=https://web.kopfwetter.app` in `.env` and in the
  Cloudflare tunnel point a second public hostname `web.kopfwetter.app` at **the same service**
  (don't rewrite the host header). `kopfwetter.app/app` then permanently redirects there.
- **`SITE_URL=https://kopfwetter.app`** sets the target of the "About Kopfwetter" link in the app.
- Without `WEB_URL` the app lives under `/app` (handy for self-hosting with a single address).
- The API stays under `/api` on both addresses. The iOS/Android apps don't need to change.
- Sign-in and keys in the browser are per address: after moving to `web.` you sign in there once again.
- On a demo instance (`DEMO_MODE=1`) `/` leads straight to the app.
- **Links on the landing page** come from `.env` and only appear when set: `DEMO_URL`, `BLOG_URL`,
  `SOURCE_URL` (source code), `PLAY_URL`, `FDROID_URL`, `APPSTORE_URL`. Without store links it says "Coming soon".
- **Roadmap and texts** are in `landing.py` (German and English). The screenshots in `static/landing/` come from the demo.

## A day in the app

Since version 1.3.0 a bar at the bottom leads to all areas:

| Area | Content |
|---|---|
| **Today** | week strip, "What would you like to note?", daily overview |
| **History** | chart and entries for 7 days, 30 days or 3 months; questionnaires and patterns, if switched on |
| **Medication** | medication and intakes, if switched on |
| **More** | add-ons, notes for the session, PDF report, account, security, administration |

The buttons for crisis mode and safety plan are always at the top. If you prefer the previous layout, switch off
"New layout" under **More → Add-ons**. Your data stays the same.

"Today" is deliberately short and follows the day. Tapping a tile opens the form:

- **Morning check-in:** mood, anxiety and drive (each 1–10, as in the evening) and optionally an intention, "the one thing that matters today".
  Chart, patterns and report use the evening values; if the check-out is missing, the morning values. Older check-ins with
  mood and energy (1–5) stay readable but don't feed into the chart.
- **Feelings:** during the day tap a feeling, choose its intensity (mild, moderate, strong) and optionally note the trigger. Each feeling is saved with the time. The selection emphasises feelings that are common in depression (empty, hopeless, exhausted, overwhelmed …), plus lighter feelings and a free field. For "hopeless", "worthless" or "empty" at strong intensity, a pointer to the Telefonseelsorge crisis line appears.
- **Evening check-out:** mood, anxiety and drive (1–10), intention achieved?, activities, medication and note. It is due from 5 pm but can be filled in earlier.
- **Daily overview:** everything of the day in chronological order, including medication intakes. Feelings can be tapped and changed there.
- **My history** (in the "History" area): PHQ-9 and GAD-7 as monthly bars (last questionnaire of the month) with a note on when the next one is due.

Feelings appear in the PDF report (overview and per day) and can be downloaded as CSV.

## Add-ons

The core stays simple: account and encryption, morning check-in and evening check-out, daily overview, history,
safety plan and crisis mode, export. Everything else is switched on under **More → Add-ons**:

| Add-on | Info page | Content |
|---|---|---|
| Feelings | `gefuehle.kopfwetter.app` | Feelings with intensity, trigger and time, CSV |
| Questionnaires | `fragebogen.kopfwetter.app` | PHQ-9 and GAD-7 with monthly history |
| Medication | `tabletten.kopfwetter.app` | Medication, intakes, daily overview in the check-out, CSV |
| Patterns | `muster.kopfwetter.app` | Year overview, weekdays, activities |
| Therapy | `therapie.kopfwetter.app` | Notes for the session, PDF report |
| Journal (test) | `journal.kopfwetter.app` | Longer diary entries, prompts, on-device search, entries "only for me" |
| Reminders (test) | – | Appointments and tasks on one day or on weekdays, optionally with a notification |
| Sharing (planned) | `teilen.kopfwetter.app` | Encrypted link with a second code for clinicians, PQC-ready |

- The selection is **saved** encrypted in the `prefs` record, so it applies in the app and in the browser.
- **New accounts:** all add-ons off, except the new layout. Accounts from before the add-ons: on, where data already exists.
- **Switching off** only hides; the entries remain stored, encrypted. The PDF report only contains data from enabled add-ons.
- **Info pages:** set `ADDON_DOMAIN=kopfwetter.app` and in the Cloudflare tunnel point the five hostnames at the same service.
  Without `ADDON_DOMAIN` they live under `/addon/<name>`. "Enable in Kopfwetter" leads to
  `WEB_URL/?addon=<name>`: after sign-in the add-on settings open with the add-on highlighted.
- The texts of the info pages are in `landing.py` (`ADDON_INFO`). Add-ons marked `"planned": True` (journal and sharing) have an info page without "Enable", with a pointer to the roadmap; `journal.` and `teilen.` also need a hostname in the Cloudflare tunnel.

### Test features (Labs)

Journal, reminders, notifications and your own activities in the check-out are still being tested. They are only visible
if test features are switched on:

- **Per account:** open the app once with `?labs=1` appended to the address; `?labs=0` hides them again. Entries are kept.
- **Kopfwetter Labs:** a separate Android test app with its own icon, in which they are visible from the start. It is built from the `labs` branch.

Details in [docs/labs.md](docs/labs.md) (German).

## Crisis mode

For hard phases, such as a depressive episode. One tap on "Crisis mode" at the top
is enough, no reason needed; "End crisis mode" turns it off just as easily. The state is stored
encrypted (`crisis-<date>-…` with start and end) and applies on all devices.

- **Only the essentials:** the bottom bar, check-ins, feelings, questionnaires, chart, patterns and medication are hidden, not deleted.
  Larger text, calm colours, no due dates or ratings.
- **Help at the very top:** contacts from the safety plan with a call button, "What helps you" and "What matters to you" from the
  safety plan, Telefonseelsorge and emergency number. Without a safety plan, a suggestion to create one in calmer times.
- **"I'm in danger":** immediately opens emergency number 112, Telefonseelsorge and the contacts with a phone number. Nothing is saved.
- **How are you right now?** Five large buttons (saved as 1, 3, 5, 7, 9 on the 1–10 scale), anxiety and drive only on request.
  Without a morning check-in the values go there, otherwise into the evening, so chart and report still fit.
- **One small step:** drank something, ate something, medication, daylight, teeth or shower, messaged someone. To tick off,
  none of it is mandatory (field `steps` in the daily entry).

## Medication: intakes with time

In the "Medication" area, under "Manage medication", you add your medication: name, dose and optionally the planned
times (e.g. `08:00, 20:00`; empty = as needed). Then:

- **"Taken now"** records the intake with the current time. For past days a form opens with the
  next open planned time.
- **"Record another intake"** records an intake with a freely chosen time, date, dose and note (e.g. side effects).
- For each day you see the planned times: ✓ with the actual time, "still open" (overdue) or "not recorded".
- Tap intakes to change or delete them. Medication can be archived; old intakes are kept.
- The card follows the day selected at the top of the diary.
- **Export:** "Download intakes (CSV)" and a dedicated section in the PDF report. The section shows an overview per
  medication (number and share of planned intakes) and all intakes with times.
- Everything is end-to-end encrypted. The server sees neither date nor time nor medication.

The previous daily "Medication" overview in the diary entry is kept as a rough indication.

## Safety plan

Reachable via the **"Safety plan"** button at the top right, and directly from the notice for question 9 of the PHQ-9. Structured after
the Safety Plan by Stanley & Brown in seven steps: warning signs, what I can do myself, people and places for
distraction, people I can ask for help, professional help, making the environment safer, what matters to me.
Phone numbers are tappable. Telefonseelsorge, 116 117 and 112 are always included automatically. "Save as PDF" creates
a page to print, so the plan is at hand even without a phone. It is saved encrypted (`items`, ID `plan-crisis`).

## Patterns

The "Patterns" card shows, computed only on the device:
- a **year overview** as a calendar (one cell per day, coloured by mood),
- the average mood **by weekday** (30 days, 3 months or 1 year),
- **activities**: mood on days with and without the activity, sorted by difference. Only shown once there are at least three days with and three without.

Deliberately descriptive only: no diagnoses, no recommendations.

## For the next session

A list of points you want to raise in therapy. Ticking one off moves it to "Discussed". Open points
appear at the very top of the PDF report, which can be turned off via "Include open points". Encrypted in `items` (`sess-…`).

## Anxiety self-test (GAD-7)

Alongside the PHQ-9 and with the same controls: seven questions in the wording of the German version (Löwe et al.), total 0–21
(0–4 minimal, 5–9 mild, 10–14 moderate, 15–21 severe), history, reminder after 14 days and a dedicated section in the PDF report.
Stored in `assessments` with the ID `gad7-…` and `gad7:<id>` as AAD.

## Depression self-test (PHQ-9)

In the "Depression self-test" section you answer the nine questions of the PHQ-9 (German version PHQ-D) about the last two weeks,
plus the optional question on impairment in everyday life. Scoring happens only on the device:

| Total | Severity |
|---|---|
| 0–4 | minimal |
| 5–9 | mild |
| 10–14 | moderate |
| 15–19 | moderately severe |
| 20–27 | severe |

- If **question 9** (thoughts of death or self-harm) is answered with anything other than "not at all", a clear notice with
  Telefonseelsorge, 116 117 and 112 appears regardless of the total (in the app as directly dialable numbers).
- Answers and result are stored **end-to-end encrypted** (table `assessments`, the ID is bound as AAD).
- History with a chart, "due again" reminder after 14 days, comparison with the previous test.
- The **PDF report** has a dedicated section with date, total, severity, question 9 and impairment.
- On a password change, tests are re-encrypted as well.
- The PHQ-9 is free to use (Kroenke, Spitzer & Williams; German version Löwe, Spitzer, Zipfel & Herzog).

The test changed the consent (`PRIVACY_VERSION` in `legal.py`). Existing accounts are asked once at their next sign-in.
Without consent they can only view or export their data, or delete the account.

## Apps for iOS and Android

The `mobile/` folder contains a Capacitor 8 project. Instructions are in [`mobile/README.md`](mobile/README.md) (German).

## Icon and home screen

Favicon, Apple touch icon and a web app manifest are included (`static/icons/`). On a phone you can launch the page like an app via "Add to Home Screen".

## Report for therapy (PDF)

In the "Report for therapy" section you choose a period (14 days, 30 days, 3 months, everything or a custom period),
optionally your name and whether the notes should be included. The PDF contains:

- average, range and trend (older vs. newer half) for mood, anxiety and drive
- entries per period, medication adherence in percent, days with low mood and strong anxiety
- a chart of the history
- activities with the average mood on days with and without the activity
- all daily entries as a table, without notes if you prefer

The PDF is created in the browser (jsPDF, served locally from `static/vendor/`, MIT licence), so the entries stay
end-to-end encrypted. The finished PDF is **unencrypted**: preferably don't send it by regular email,
but bring it along, hand it in printed or use your practice's secure channel.
Emojis and other special characters outside Windows-1252 are left out of the PDF.

## Maintenance (in the container)

```bash
docker compose exec kopfwetter-app python app.py list-users
docker compose exec kopfwetter-app python app.py approve <name>      # approve account
docker compose exec kopfwetter-app python app.py disable <name>      # lock account
docker compose exec kopfwetter-app python app.py make-admin <name>
docker compose exec kopfwetter-app python app.py reset-2fa <name>    # new phone: QR code in the terminal + new recovery codes
docker compose exec kopfwetter-app python app.py unlock <name>       # lift lock after failed attempts
docker compose exec kopfwetter-app python app.py logout-all
```

`reset-2fa` doesn't touch the encryption, because that only depends on the password. **Nobody** can reset a forgotten
password, not even you as admin. The account can then only be deleted and recreated.

## Backup

Everything is in `data/kopfwetter-app.db`, and it is ciphertext. So the backup is fine even for untrusted storage,
as long as `APP_SECRET` is kept separately:

```bash
sqlite3 data/kopfwetter-app.db ".backup 'backup/kopfwetter-app-$(date +%F).db'"
```

To restore you need the DB and `APP_SECRET`; each person also needs their password and authenticator app (or a recovery code).

## Renewing APP_SECRET

Necessary if `APP_SECRET` may have been exposed (e.g. in Git, in a chat or a screenshot).
The diary contents don't depend on it. It protects the 2FA secrets and the salts for unknown usernames.
With this procedure nobody needs to set up their authenticator app again:

```bash
cp .env .env.bak && cp data/kopfwetter-app.db data/vor-secret-wechsel.db    # backup (stop the app first)
# in .env: enter the previous value as APP_SECRET_PREVIOUS and set a new APP_SECRET:
#   APP_SECRET_PREVIOUS=<old value>
#   APP_SECRET=<output of: openssl rand -hex 32>
docker compose up -d --build && docker compose logs kopfwetter-app | tail
#   -> "… TOTP-Geheimnis(se) auf den aktuellen Schlüssel umgestellt." (TOTP secret(s) moved to the current key)
# Then remove APP_SECRET_PREVIOUS from .env and restart:
docker compose up -d
```

If a secret can't be read with either value, startup aborts and **changes nothing**.
The old backups (`.env.bak`, `vor-secret-wechsel.db` and earlier backups) contain the old secret or data encrypted with it.
Delete them after a successful test (`shred -u`). If the old `APP_SECRET` was in Git, also
clean up the history (see [docs/RELEASE-CHECKLIST.md](docs/RELEASE-CHECKLIST.md)).

## Languages

The UI is available in **German and English**, including the PDF report, error messages, demo data and the
questionnaires. PHQ-9 and GAD-7 appear in the original English wording. The language follows the browser setting
(German for `de`, otherwise English) and can be switched at the bottom of the page. The choice is stored in the cookie `kw-lang`.
The apps follow the device language. The privacy policy and legal notice are available as English translations
(`?lang=en`); the German version is authoritative.

For crisis numbers, the English version names not only 112 and the German Telefonseelsorge but also
[findahelpline.com](https://findahelpline.com) for other countries.

## Demo instance

A separate instance with `DEMO_MODE=1` shows a "Start demo" button instead of the sign-in. Every visit gets
its **own** throwaway account with made-up sample data from four weeks: entries, patterns, PHQ-9, GAD-7, medication,
safety plan and a note. Encryption works as in the real app, only password and 2FA are skipped. Nobody sees
other visitors' data. That matters, because some people do type in real things.

- Accounts are deleted after `DEMO_HOURS` (default 24) or immediately via "End demo".
- Registration, sign-in, password, recovery and administration are disabled.
- At most 10 demo accounts per hour and IP address, at most `DEMO_MAX` in total.
- The privacy policy automatically mentions the demo.
- **Separate database:** the demo doesn't start if the database contains real accounts.

```bash
cp .env.demo.example .env.demo          # enter your own APP_SECRET and legal notice details
mkdir -p data-demo && sudo chown 1000:1000 data-demo
docker compose -f compose.demo.yaml up -d --build
```

Then point `demo.kopfwetter.app` at `http://127.0.0.1:8087` in the Cloudflare tunnel. So that both sites link to each other, set `DEMO_URL=https://demo.kopfwetter.app` in the real app's `.env` (link on the sign-in and registration pages) and `APP_URL=https://kopfwetter.app` in `.env.demo` (link back). The demo database
needs no backup.

## Moving via export

Under **Security → Export or import everything** you download all your data as a JSON file:
entries, PHQ-9 and GAD-7, medication and intakes, safety plan and notes. In another account or on another
server you import the file there, and everything is re-encrypted with the key there.
Identical days or identifiers are overwritten, the rest stays.

This is also the way out of versions before 11/2026 (database `stimmung.db`, identifiers `stimmung/…/v1`). This
version won't start with such a database and leaves it unchanged:

1. Sign in to the **old** version and choose "Export everything (JSON)". The transitional version already has this button.
2. Start the new version with an **empty** `data/` folder and a new `APP_SECRET`, then create an account (set up 2FA again).
3. Import the file under Security and then create a new recovery key.
4. Delete the export file and the old database (`shred -u`), because the export file is **unencrypted**.

## API (ciphertext only)

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/auth/state` | Status, signed-in account |
| POST | `/api/auth/salt` | KDF salt for a username (also for unknown names) |
| POST | `/api/auth/register/begin`, `/finish` | Registration with 2FA |
| POST | `/api/auth/login`, `/logout` | Sign-in |
| POST | `/api/auth/change-password` | New password, data key re-wrapped (entries stay unchanged) |
| GET | `/api/account/keys` | Wrapped data key and status of the recovery key |
| POST | `/api/account/recovery` | Create or replace the recovery key (password and 2FA required) |
| POST | `/api/auth/recover/begin`, `/finish` | Forgot password: check key and 2FA, set a new password |
| POST | `/api/account/delete` | Delete your own account |
| GET | `/api/records` | `[{id, iv, ct}]`: all content of your own account (entries, tests, medication, intakes, notes, safety plan) |
| PUT / DELETE | `/api/records/{id}` | `{iv, ct}`; `id` = 32 hex characters (HMAC), AAD `kopfwetter-app/record/v1:<id>` |
| POST | `/api/account/kdf` | One-time switch from PBKDF2 to Argon2id directly after sign-in |
| GET / DELETE | `/api/legacy` | One-time migration of records from protocol v1 |
| GET / POST | `/api/admin/users`, `/api/admin/users/{id}` | Administration (admins only) |
| POST | `/api/account/consent` | Confirm updated consent |

The apps send `X-Client: native` and `Authorization: Bearer <token>` instead of a cookie.

Write requests need the header `X-Requested-With: kopfwetter-app`.

## Tests

```bash
pip install -r requirements.txt pytest httpx && pytest -q          # server: CSRF, sign-in with TOTP, account separation
(cd mobile && npm ci) && node tests/vectors/check.mjs              # test vectors: WebCrypto and noble replacement
```

GitLab CI (`.gitlab-ci.yml`) runs both on every push and also scans for secrets with gitleaks.

## Licence

Copyright © 2026 Torsten Albrecht. Kopfwetter is free software under the
[GNU Affero General Public License v3.0 or later](LICENSE). Anyone running a modified version as a web service
must make the source code of that version available to its users. Third-party components and their licences
are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
