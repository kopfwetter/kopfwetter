#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Torsten Albrecht
# SPDX-License-Identifier: AGPL-3.0-or-later
# Moving Kopfwetter (app + blog) to another server.
# Runs on your computer and needs SSH access to both servers (host aliases from ~/.ssh/config).
#
#   ./deploy/migrate.sh check    # only check, changes nothing
#   ./deploy/migrate.sh copy     # trial run: transfer a copy and start it on NEW, OLD keeps running
#   ./deploy/migrate.sh cutover  # real move: stop OLD, transfer the last copy, start NEW
#
# Then switch the Cloudflare tunnel (see deploy/MIGRATION.md). OLD is never deleted.
set -euo pipefail

OLD="${OLD:?please set OLD=<ssh host of the old server>}"
NEW="${NEW:?please set NEW=<ssh host of the new server>}"
# Directories with compose.yaml. They may have different names on the new server (e.g. after renaming the repo).
OLD_APP_DIR="${OLD_APP_DIR:-${APP_DIR:-~/kopfwetter-app}}"
NEW_APP_DIR="${NEW_APP_DIR:-$OLD_APP_DIR}"
OLD_BLOG_DIR="${OLD_BLOG_DIR:-${BLOG_DIR:-~/kopfwetter-blog}}"
NEW_BLOG_DIR="${NEW_BLOG_DIR:-$OLD_BLOG_DIR}"
# Service name of the app in compose.yaml and database file. This script does not work for a move from a version
# before 11/2026 (stimmung.db): use export/import for that (README, "Moving via export").
NEW_SERVICE="${NEW_SERVICE:-kopfwetter-app}"
OLD_SERVICE="${OLD_SERVICE:-$NEW_SERVICE}"
DB=kopfwetter-app.db
OLD_DB=$DB
STAMP="$(date +%Y%m%d-%H%M%S)"
LOCAL_TMP="$(mktemp -d)"
trap 'rm -rf "$LOCAL_TMP"' EXIT

say()  { printf '\n\033[1m== %s\033[0m\n' "$*"; }
die()  { printf '\n\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }
rsh()  { local h="$1"; shift; ssh -o BatchMode=yes "$h" "$@"; }

check() {
  say "Check the connection and Docker"
  for h in "$OLD" "$NEW"; do
    rsh "$h" 'docker compose version >/dev/null' || die "$h: no SSH access or no 'docker compose'"
    echo "  $h: ok"
  done
  rsh "$OLD" "test -f $OLD_APP_DIR/.env" || die "$OLD: $OLD_APP_DIR/.env is missing"
  rsh "$OLD" "test -f $OLD_APP_DIR/data/$OLD_DB" || die "$OLD: $OLD_APP_DIR/data/$OLD_DB is missing (version before 11/2026? Then use export/import)"
  rsh "$OLD" "grep -q '^APP_SECRET=.\{32,\}' $OLD_APP_DIR/.env" || die "$OLD: APP_SECRET in the .env is missing or too short"
  if rsh "$NEW" "test -f $NEW_APP_DIR/data/$DB"; then
    echo "  Note: there is already a database on $NEW. It is backed up before it is overwritten."
  fi
  say "Accounts on $OLD"
  rsh "$OLD" "cd $OLD_APP_DIR && docker compose exec -T $OLD_SERVICE python app.py list-users" || true
}

snapshot() {
  # Consistent copy (SQLite backup API, takes the WAL into account), then an integrity check.
  # $1 = exec (the app keeps running) or run (the app is stopped, one-off container only for the backup)
  local how="exec -T"; [ "${1:-exec}" = run ] && how="run --rm --no-deps -T"
  say "Back up the database on $OLD"
  rsh "$OLD" "cd $OLD_APP_DIR && docker compose $how $OLD_SERVICE python -c \"
import sqlite3
src = sqlite3.connect('/data/$OLD_DB'); dst = sqlite3.connect('/data/migrate-$STAMP.db')
src.backup(dst); dst.close(); src.close()
c = sqlite3.connect('/data/migrate-$STAMP.db'); r = c.execute('PRAGMA integrity_check').fetchone()[0]
n = c.execute('SELECT COUNT(*) FROM users').fetchone()[0]; e = c.execute('SELECT COUNT(*) FROM records').fetchone()[0]
print(f'  integrity: {r}, accounts: {n}, records: {e}'); assert r == 'ok'
\""
}

transfer() {
  say "Transfer files from $OLD to $NEW"
  rsh "$OLD" "cd $OLD_APP_DIR && tar -czf - --exclude=./data --exclude=./mobile/node_modules . data/migrate-$STAMP.db" > "$LOCAL_TMP/app.tgz"
  rsh "$OLD" "cd $OLD_BLOG_DIR && tar -czf - --exclude=./public --exclude=./resources ." > "$LOCAL_TMP/blog.tgz" || echo "  (no blog found on $OLD, skipped)"
  ( cd "$LOCAL_TMP" && sha256sum app.tgz > app.sha256 )
  rsh "$NEW" "mkdir -p $NEW_APP_DIR/data $NEW_BLOG_DIR && cd $NEW_APP_DIR/data && if [ -f $DB ]; then mv $DB $DB.vor-umzug-$STAMP; rm -f $DB-wal $DB-shm; fi"
  rsh "$NEW" "cd $NEW_APP_DIR && tar -xzf -" < "$LOCAL_TMP/app.tgz"
  [ -s "$LOCAL_TMP/blog.tgz" ] && rsh "$NEW" "cd $NEW_BLOG_DIR && tar -xzf -" < "$LOCAL_TMP/blog.tgz"
  rsh "$NEW" "cd $NEW_APP_DIR && mv data/migrate-$STAMP.db data/$DB && chmod 600 .env"
  rsh "$NEW" "cd $NEW_APP_DIR && { chown -R 1000:1000 data 2>/dev/null || sudo -n chown -R 1000:1000 data; }" \
    || echo "  Note: please run on $NEW: sudo chown -R 1000:1000 $NEW_APP_DIR/data (Podman rootless: :U on the volume)"
  rsh "$OLD" "rm -f $OLD_APP_DIR/data/migrate-$STAMP.db"
  rm -f "$LOCAL_TMP"/*.tgz
}

start_new() {
  say "Build and start on $NEW"
  rsh "$NEW" "cd $NEW_APP_DIR && docker compose up -d --build"
  rsh "$NEW" "cd $NEW_BLOG_DIR && test -f compose.yaml && docker compose up -d --build" || echo "  (blog not started)"
  say "Check on $NEW"
  for _ in $(seq 1 30); do rsh "$NEW" 'curl -fsS http://127.0.0.1:8085/healthz >/dev/null' && break; sleep 2; done
  rsh "$NEW" 'curl -fsS http://127.0.0.1:8085/healthz' >/dev/null && echo "  App: ok (127.0.0.1:8085)" || die "The app does not respond on $NEW. Logs: docker compose logs $NEW_SERVICE"
  rsh "$NEW" 'curl -fsS http://127.0.0.1:8086/healthz' >/dev/null && echo "  Blog: ok (127.0.0.1:8086)" || echo "  Blog: does not respond"
  rsh "$NEW" "cd $NEW_APP_DIR && docker compose exec -T $NEW_SERVICE python app.py list-users"
}

case "${1:-}" in
  check)   check ;;
  copy)    check; snapshot exec; transfer; start_new
           say "Trial run finished. $OLD keeps running unchanged; changes made after this point are missing on $NEW." ;;
  cutover) check
           say "Stop the app on $OLD (short downtime from now on)"
           rsh "$OLD" "cd $OLD_APP_DIR && docker compose stop $OLD_SERVICE"
           snapshot run
           transfer; start_new
           say "Now switch the tunnel (deploy/MIGRATION.md, step 4). To go back: ssh $OLD 'cd $OLD_APP_DIR && docker compose start $OLD_SERVICE'" ;;
  *) sed -n '2,10p' "$0"; exit 1 ;;
esac
