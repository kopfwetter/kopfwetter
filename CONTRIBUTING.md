# Contributing

Thank you for your interest. Kopfwetter is a small project, and contributions are welcome, whether bug reports,
translations, accessibility, tests or code.

## Principles

- **No plain-text data on the server.** Every new feature that stores content encrypts it on the device with the data key and a matching AAD (see [docs/CRYPTO.md](docs/CRYPTO.md)).
- **No external sources:** no CDNs, no trackers, no web fonts. The CSP stays `'self'`.
- **No promises of healing.** The app is a diary and does not replace treatment. Questionnaires are evaluated descriptively.
- **Stay small:** no frameworks in the frontend, few dependencies in the backend.

## Running locally

```bash
cp .env.example .env        # set APP_SECRET and SETUP_TOKEN, COOKIE_SECURE=0 for http://localhost
docker compose up --build   # or: pip install -r requirements.txt && DB_PATH=./data/dev.db uvicorn app:app --reload
```

## Translations

German is the source language of the interface. Texts in the code are written as `$t("…")` or `` $T`… ${value} …` ``, their
English versions are in `i18n/en_js.py`, and those of the interface (`static/index.html`) in `i18n/en-html.json`. After a change:

```bash
python3 i18n/en_js.py        # generates static/i18n/en.js
pytest -q tests/test_i18n.py # reports every text without a translation
```

Data values stay German and are only translated for display, e.g. the activities (`Bewegung` → "Exercise").
That way entries and exports fit both languages.

## Tests

```bash
pip install -r requirements.txt pytest httpx && pytest -q
(cd mobile && npm ci) && node tests/vectors/check.mjs
```

If you change anything in the cryptography, regenerate the test vectors with `python3 tests/vectors/generate.py` and give
the reason for the change in the merge request. If a format changes, the protocol version goes up (`…/v2`) and a
migration path is needed.

## Merge requests

- one topic per merge request, with a short description of what and why
- tests green, no secrets and no real data in the commit
- By submitting you agree that your contribution is licensed under AGPL-3.0-or-later.

Please don't report security problems as a merge request or issue, but as described in [SECURITY.md](SECURITY.md).
