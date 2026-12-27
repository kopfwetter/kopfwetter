# Moving Kopfwetter (app and blog) to another server

The Cloudflare Tunnel is the only way in from outside, which makes the move simple: you start both on the new server,
copy the database and change the targets in the tunnel. Nothing changes in DNS. The old server stays untouched until
everything works. The app is down for about a minute.

## What moves

| | Where | Note |
|---|---|---|
| **App database** | `kopfwetter-app/data/kopfwetter-app.db` | Accounts, entries, tests, medication. Contents are end-to-end encrypted. |
| **The app's `.env`** | `kopfwetter-app/.env` | **Take `APP_SECRET` with you.** Only change it via `APP_SECRET_PREVIOUS` (README, "Renewing APP_SECRET"), otherwise no authenticator app will work any more. |
| App code | `kopfwetter-app/` | rebuilt on the new server |
| Blog | `kopfwetter-blog/` | has no data and is rebuilt (or pulled from the GitLab registry) |

Sessions stay valid because they are stored in the database. Signed-in devices and the phone apps don't notice the move.

## 0. Preparation

- On the new server: Docker with the Compose plugin, `curl`, free ports `127.0.0.1:8085` (app) and `127.0.0.1:8086` (blog).
- On your computer: SSH access to both servers without a password prompt, for example as host aliases in `~/.ssh/config`.
- A backup of the old server, independent of this move.

The commands below use `alt` for the old server and `neu` for the new one.

## 1. Check

```bash
cd kopfwetter-app
OLD=alt NEW=neu ./deploy/migrate.sh check
```

The script checks SSH, Docker, `.env` and `APP_SECRET` and lists the accounts. If the directories are not at
`~/kopfwetter-app` and `~/kopfwetter-blog`, set `APP_DIR=…` and `BLOG_DIR=…`.

## 2. Trial run (no downtime)

```bash
OLD=alt NEW=neu ./deploy/migrate.sh copy
```

The script copies the code, `.env` and a consistent snapshot of the database and starts both on the new server.
The old server keeps running and users notice nothing.

Test on the new server without switching the tunnel:

```bash
ssh -L 8085:127.0.0.1:8085 -L 8086:127.0.0.1:8086 neu
# in the browser: http://localhost:8085 and http://localhost:8086
```

Note: without HTTPS the app doesn't set the login cookie (`COOKIE_SECURE=1`). The start page loads, but you can't sign
in this way. To test signing in, you can temporarily point a separate test hostname in the tunnel at the new server,
for example `test.kopfwetter.app`.

## 3. The actual move

```bash
OLD=alt NEW=neu ./deploy/migrate.sh cutover
```

The script stops the app on the old server so that no more entries can get lost, backs up the database, transfers it
and starts the new server. The previous database on the new server (from the trial run) is kept as
`kopfwetter-app.db.vor-umzug-<time>`.

## 4. Switch the tunnel

**Option A: same tunnel, new connector (easiest).** On the new server, install cloudflared with the token of the
existing tunnel (Cloudflare Zero Trust → Networks → Tunnels → your tunnel → *Install connector*).
The targets are still `http://localhost:8085` and `http://localhost:8086`. Then stop cloudflared on the old server so
that no more requests go there:

```bash
ssh alt 'sudo systemctl stop cloudflared'
```

If this tunnel serves more than Kopfwetter on the old server, use option B.

**Option B: a separate tunnel on the new server.** Add to its configuration:

```yaml
ingress:
  - hostname: kopfwetter.app
    service: http://localhost:8085
  - hostname: blog.kopfwetter.app
    service: http://localhost:8086
  - service: http_status:404
```

Point DNS at the new tunnel and remove the two entries from the old tunnel's configuration:

```bash
cloudflared tunnel route dns --overwrite-dns <new-tunnel> kopfwetter.app
cloudflared tunnel route dns --overwrite-dns <new-tunnel> blog.kopfwetter.app
```

## 5. Check afterwards

- `https://kopfwetter.app`: sign in, an entry is visible, and "End-to-end encrypted" is shown at the top.
- Save a test entry and reload on a second device.
- `https://blog.kopfwetter.app` loads.
- Open the phone app: it is still signed in.
- Set up **backups** on the new server (age + rclone), because the old backup job no longer saves anything new:
  ```bash
  docker compose exec -T kopfwetter-app python -c "import sqlite3;s=sqlite3.connect('/data/kopfwetter-app.db');d=sqlite3.connect('/data/backup.db');s.backup(d)"
  age -r <your-age-key> -o kopfwetter-app-$(date +%F).db.age data/backup.db && rm data/backup.db
  rclone copy kopfwetter-app-$(date +%F).db.age pcloud:backups/kopfwetter/
  ```
- If you changed hosting provider: adjust `HOSTER=` in `.env` (it appears in the privacy policy) and conclude a data
  processing agreement with the new provider.

## Going back if something goes wrong

The old server is unchanged. Start the app again and switch the tunnel back:

```bash
ssh alt 'cd ~/kopfwetter-app && docker compose start kopfwetter-app && sudo systemctl start cloudflared'
```

Entries saved on the new server in the meantime are then missing on the old one, so decide quickly.

## Cleaning up the old server (after a few days)

```bash
ssh alt 'cd ~/kopfwetter-app && docker compose down && cd ~/kopfwetter-blog && docker compose down'
```

The old database only contains encrypted content. Delete it anyway (`shred -u data/*.db*`), and also older plain-text
backups from version 1 if there still are any.
