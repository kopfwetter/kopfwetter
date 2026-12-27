# Checklist before publishing

## Once: making the repository public

- [ ] Delete the old nested copy `stimmung-app/` in the GitLab repo (`git rm -r stimmung-app && git commit`)
- [ ] Check that `.env`, `data/` and `*.db` were never committed:
      `git log --all --full-history --oneline -- .env data '*.db'` (must be empty)
- [ ] Scan the entire history for secrets:
      `docker run --rm -v "$PWD:/repo" zricethezav/gitleaks:latest detect --source /repo --config /repo/.gitleaks.toml -v`
- [ ] If something is found: **renew** the secret (for `APP_SECRET` see below) and clean the history with `git filter-repo`. Deleting alone isn't enough.
- [ ] Replace a leaked `APP_SECRET` via `APP_SECRET_PREVIOUS` (README, "Renewing APP_SECRET"). 2FA stays valid for all accounts.
- [ ] Legal notice details only in `.env` on the server, not in the code
- [ ] Set the project to **Public** in GitLab, set description and topics (`e2ee`, `mental-health`, `fastapi`, `capacitor`)
- [ ] Optional: a mirror on Codeberg or GitHub for more visibility

## For every release

- [ ] `pytest -q` and `node tests/vectors/check.mjs` green (CI)
- [ ] Increase `PRIVACY_VERSION` in `legal.py` if the substance of the privacy policy changes
- [ ] Increase the version number in `mobile/package.json`, `versionCode`/`versionName` (Android) and build/version (Xcode)
- [ ] Set the tag: `git tag -a v1.x.y -m "…" && git push --tags`
- [ ] Release notes mentioning migrations and security fixes
