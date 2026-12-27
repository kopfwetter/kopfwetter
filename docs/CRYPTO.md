# Cryptography and threat model

> The specification is also maintained on its own, with test vectors and drafts for sharing and post-quantum
> cryptography: repository **kopfwetter/crypto** (Apache-2.0).

Status: protocol `kopfwetter-app/v2` (in the database under `meta.protocol`).
The test vectors in [`tests/vectors/vectors.json`](../tests/vectors/vectors.json) pin down every algorithm to the byte.
They are generated independently with Python (`argon2-cffi`, `cryptography`). They are verified with WebCrypto and with the
noble replacement (`node tests/vectors/check.mjs`), with Argon2id coming from hash-wasm in both cases, as in the app.

## Goal

The server should **never see in plain text** any diary content, questionnaires, medication, safety plan or session notes;
neither should the operator, a backup or an attacker with access to the database. It should also learn as little as possible
about **when** someone enters **what**. Encryption and decryption happen exclusively on the device.

## Key hierarchy

```
password ──NFKC──► Argon2id (m = 64 MiB, t = 3, p = 1, 16-byte salt per account) ──► master (32 B)
master ──HKDF-SHA256 "kopfwetter-app/auth/v1"──► authKey ──► server only stores Argon2id(authKey)
master ──HKDF-SHA256 "kopfwetter-app/kek/v1" ──► KEK (AES-256-GCM)

DEK (32 random bytes) ── wrappedKey      = AES-GCM(KEK,         DEK, AAD "kopfwetter-app/dek/v1")  ── on the server
                      └─ recoveryWrapped = AES-GCM(recoveryKEK, DEK, AAD "kopfwetter-app/dek/v1")  ── optional
DEK ──► encKey = AES-256-GCM (not exportable)                     ── encrypts all content
DEK ──HKDF "kopfwetter-app/record-id/v1"──► idKey = HMAC-SHA256   ── forms the identifiers of the records

Recovery key: 160 random bits, 32 characters from ABCDEFGHJKLMNPQRSTUVWXYZ23456789, groups of four
recovery ──HKDF "kopfwetter-app/recovery-auth/v1"──► recoveryAuth ──► server only stores Argon2id(recoveryAuth)
recovery ──HKDF "kopfwetter-app/recovery-kek/v1" ──► recoveryKEK
```

HKDF uses an empty salt (equivalent to 32 zero bytes according to RFC 5869). Every AES-GCM encryption gets a fresh 96-bit IV
from `crypto.getRandomValues`; the 128-bit tag is appended to the ciphertext.

The derivation parameters are stored per account in `users.kdf` and come from the server together with the salt. The client
only accepts Argon2id with at least m = 64 MiB and t = 3 or, solely for signing in to v1 accounts, PBKDF2-SHA256 with at
least 600,000 rounds. It rejects weaker parameters from a manipulated server.

## Records

All content is in one table `records(user_id, id, iv, ct)`, without timestamps.

```
id         = hex(HMAC-SHA256(idKey, kind + ":" + key)[0:16])          e.g. kind "entry", key "2026-11-04"
plain text = JSON {"k": kind, "key": key, "d": content}, padded with spaces
ct         = AES-GCM(encKey, plain text, AAD "kopfwetter-app/record/v1:" + id)
```

| Kind | Key | Content |
| --- | --- | --- |
| `entry` | date `YYYY-MM-DD` | mood, anxiety, drive, activities, note |
| `assess` | identifier of the test (contains date and type) | answers, score, time |
| `item` | `med-…`, `dose-<date>-…`, `feel-<date>-…`, `crisis-<date>-…`, `jour-<date>-…`, `rem-…`, `sess-…`, `plan-crisis`, `prefs` | medication, intake, feeling, crisis mode, journal entry, reminder, note, safety plan, settings (add-ons, test features) |

- **Identifier:** it is deterministic. Saving therefore overwrites the entry of the same day without the server knowing the date. Without `idKey` it can't be reversed.
- **Swapping:** the identifier is part of the AAD. When loading, the client also checks that `HMAC(kind:key)` from the decrypted content yields the identifier again. So a record can be moved neither to another day nor to another kind.
- **Padding:** the plain text is padded to 256 bytes, above that to the next power of two up to 64 KiB, above that to multiples of 16 KiB. JSON allows trailing spaces.

## Flows

- **Registration:** the client generates the DEK and sends `authKey` and `wrappedKey`. The server derives the salt from `APP_SECRET` and the username (HMAC). That way the salt request doesn't reveal whether an account exists.
- **Sign-in:** `authKey` and a TOTP code (replay protection per time step) or one of ten one-time codes. The server returns `wrappedKey`. The client unwraps the DEK and stores `encKey` and `idKey` as non-exportable `CryptoKey`s in IndexedDB, unless the lock is set to "on closing".
- **Lock:** after the configured time without use (5, 15 or 60 minutes, on closing or never), the client deletes both keys and reloads the page. The session stays valid. It is unlocked with the password: the client derives the KEK and unwraps `wrappedKey`. After five wrong passwords it signs out.
- **Password change:** new `authKey` and re-wrapped DEK, the content stays unchanged. Only allowed with the old password and the second factor.
- **Recovery:** recovery key and second factor yield `recoveryWrapped` and thus the DEK. The client then sets a new password and wraps the DEK again. Without password and without recovery key the data is lost. That is intentional; there is no back door.
- **Export and import:** the client decrypts everything into a JSON file and re-encrypts it with the target account's DEK on import. The server only sees ciphertext, but the file itself is plain text.

### Migration from protocol v1

v1 used PBKDF2-SHA256 with 600,000 rounds and three tables. The date or identifier (`dose-2026-11-03-…`) was stored there in plain text and served as AAD.

- **Server:** on first start it upgrades the database to v2. It sets `users.kdf` to PBKDF2 and leaves the old tables in place.
- **Derivation:** at the next sign-in the client derives with PBKDF2 and unwraps the DEK. It then derives again with Argon2id and sends a new `authKey` and a new `wrappedKey` to `/api/account/kdf`. The server checks the old `authKey`. The DEK stays the same.
- **Records:** the client reads the old records via `/api/legacy`, creates them anew as `records` and then deletes them. Once no account has old data any more, the server drops the old tables.

### Missing WebCrypto support

`mobile/src/subtle-polyfill.js` reproduces the parts of `crypto.subtle` in use (PBKDF2, HKDF, HMAC, AES-GCM) with
`@noble/hashes` and `@noble/ciphers`. Both have been audited externally. The replacement only becomes active if the WebView
offers no WebCrypto. Argon2id always comes from hash-wasm (WebAssembly). For this the CSP allows `'wasm-unsafe-eval'`, which
only permits compiling WebAssembly, not `eval` of JavaScript.

## What the server sees

| The server sees | The server doesn't see |
| --- | --- |
| username, time of registration, consent and last sign-in, IP addresses (rate limits, in memory only) | password, `master`, KEK, DEK, `idKey` |
| number of records and their size class | date, kind and time of change of a record |
| when something is saved, as long as it records requests (a server that reads along sees the time of every save) | mood, notes, activities, medication, intake times |
| TOTP secret (Fernet, key = SHA-256(`kopfwetter-app/totp/v1:` + `APP_SECRET`), replaceable via `APP_SECRET_PREVIOUS`) | answers and scores of PHQ-9/GAD-7, safety plan, session notes |

## Threat model

**Protected against:**
- **Theft of the database or a backup:** the content stays encrypted. Offline, only the password can be guessed, and every attempt costs an Argon2id computation with 64 MiB of memory. That slows down graphics cards and special hardware much more than PBKDF2.
- Curious operators with database access, also regarding date and kind of the entries
- Swapping or moving encrypted records (AAD with identifier, check of the identifier when loading)
- **Online guessing of passwords:** Argon2id, rate limits per IP, lock after five failed attempts, second factor
- **An unattended, unlocked device:** automatic lock after a configurable time
- **CSRF:** custom header, origin check, `SameSite=Strict`, `__Host-` cookie
- **Foreign scripts:** strict CSP without inline code and without external sources

**Not protected against:**
- **A malicious or compromised server in web operation.** It can deliver modified JavaScript code that captures the password. This applies to end-to-end encryption in the browser in general. The apps ship their own code and are less affected.
- A compromised device (malware, keylogger)
- Very weak passwords if the database has been stolen
- **Traffic analysis:** a server or network operator that reads along sees when something is saved. Stored data no longer reveals this.

## Known limits and planned improvements

- **Security keys:** unlocking with a passkey or security key (WebAuthn PRF) would rule out password guessing entirely.
- **Audit:** there has been no external audit so far. Please report findings as described in [SECURITY.md](../SECURITY.md).

## Unlocking with biometrics (Android and iOS apps only, optional)

On request the app additionally stores the data key (DEK) on the device, so that the lock screen can be opened with a
fingerprint or Face ID. The server is not involved and doesn't learn about it.

- **Android:** an AES-256-GCM key in the Android Keystore (`kopfwetter-unlock-v1`) encrypts the DEK. The key can only be used
  after strong biometrics (class 3, `BiometricPrompt` with `CryptoObject`), individually for each use, and becomes invalid as
  soon as new biometrics are enrolled (`setInvalidatedByBiometricEnrollment`). Only the ciphertext is stored in the app
  settings; `allowBackup` is off.
- **iOS:** Keychain entry with `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` and `biometryCurrentSet`: not in the backup,
  not in iCloud, unusable after a change of Face ID / Touch ID.
- **Setting it up** requires the password: the app derives the KEK, unwraps the DEK and hands it to the plugin.
- **Check:** the app stores the first 128 bits of SHA-256(DEK) and compares them after reading, so that an outdated entry is
  never used as a key.
- **Deletion:** when signing out, deleting the account, changing the server and when the entry becomes invalid.

Security trade-off: whoever has the unlocked device and the person's finger or face can get into the diary, just as with the
password. If you don't want that risk, don't switch the feature on; it is off by default.
