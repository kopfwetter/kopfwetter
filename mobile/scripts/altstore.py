#!/usr/bin/env python3
"""Provide Kopfwetter for AltStore PAL (instructions: docs/altstore-pal.md).

Fetches the notarised Apple package (ADP), stores it unchanged under <ALTSTORE_DIR>/kopfwetter/<version>/ and
adds the version at the top of <ALTSTORE_DIR>/source.json. Version, build number, minimum iOS, permissions
(entitlements) and privacy texts are read from the package itself so that they match it exactly.

  python3 altstore.py fetch <ADP-ID> --dir /path/to/data/altstore      # fetch via the AltStore API
  python3 altstore.py add <adp.zip|adp-folder> --dir /path/to/data/altstore
  python3 altstore.py check --dir /path/to/data/altstore               # show and check the source

Python standard library only; runs on the server that Kopfwetter runs on.
"""
import argparse, datetime, glob, io, json, os, plistlib, shutil, struct, sys, tempfile, urllib.request, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "..", "altstore", "app.json")
CHANGELOGS = os.path.join(HERE, "..", "..", "fastlane", "metadata", "android", "de-DE", "changelogs")
API = "https://api.altstore.io"
SKIP_ENTITLEMENTS = {"application-identifier", "com.apple.developer.team-identifier"}


def die(msg):
    print("Error: " + msg, file=sys.stderr); sys.exit(1)


def http_open(url, timeout):
    """Only https: urllib would also open file:// and the package address comes from a server response."""
    if not url.lower().startswith("https://"):
        die(f"Address is not https: {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "kopfwetter-altstore/1"})
    # nosemgrep: dynamic-urllib-use-detected
    return urllib.request.urlopen(req, timeout=timeout)


def http_json(url):
    with http_open(url, 60) as r:
        return json.load(r)


def read_ipa(ipa_path):
    """Read Info.plist and the app's entitlements from an .ipa."""
    with zipfile.ZipFile(ipa_path) as z:
        names = z.namelist()
        plist_name = next((n for n in names if n.startswith("Payload/") and n.count("/") == 2 and n.endswith(".app/Info.plist")), None)
        if not plist_name:
            die(f"{ipa_path}: keine Payload/*.app/Info.plist gefunden")
        info = plistlib.loads(z.read(plist_name))
        app_dir = plist_name.rsplit("/", 1)[0]
        binary = z.read(app_dir + "/" + info["CFBundleExecutable"])
    return info, entitlements_from_binary(binary)


def entitlements_from_binary(data):
    """Read the XML entitlements from the code signature (blob 0xFADE7171)."""
    i = data.find(b"\xfa\xde\x71\x71")
    while i != -1:
        length = struct.unpack(">I", data[i + 4:i + 8])[0]
        blob = data[i + 8:i + length]
        if blob.lstrip().startswith(b"<?xml"):
            return plistlib.loads(blob)
        i = data.find(b"\xfa\xde\x71\x71", i + 4)
    die("keine Entitlements in der App gefunden – ist das Paket signiert?")


def find_root(folder):
    hits = glob.glob(os.path.join(folder, "**", "manifest.json"), recursive=True)
    if not hits:
        die("im Paket fehlt manifest.json – ist es ein Alternative Distribution Package?")
    return os.path.dirname(min(hits, key=len))


def install(src, base_dir):
    """Copy the ADP (zip or folder) unchanged to base_dir/kopfwetter/<version>/. Returns the target folder and metadata."""
    with tempfile.TemporaryDirectory() as tmp:
        if os.path.isdir(src):
            root = find_root(src)
        elif zipfile.is_zipfile(src):
            with zipfile.ZipFile(src) as z:
                for n in z.namelist():
                    if n.startswith("/") or ".." in n.split("/"):
                        die(f"verdächtiger Pfad im Archiv: {n}")
                z.extractall(tmp)
            root = find_root(tmp)
        else:
            die(f"{src} ist weder ein Ordner noch ein ZIP-Archiv")
        ipas = sorted(glob.glob(os.path.join(root, "**", "*.ipa"), recursive=True))
        if not ipas:
            die("im Paket fehlt eine .ipa-Variante")
        info, ents = read_ipa(ipas[0])
        version, build = info["CFBundleShortVersionString"], str(info["CFBundleVersion"])
        dest = os.path.join(base_dir, "kopfwetter", version)
        if os.path.exists(dest):
            die(f"{dest} gibt es schon. Eine veröffentlichte Version wird nicht überschrieben – neue Version bauen.")
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copytree(root, dest)                     # bytes and folder structure stay unchanged
        meta = {
            "info": info, "entitlements": ents, "version": version, "build": build,
            "size": os.path.getsize(ipas[0]),
        }
    return dest, meta


def load_source(base_dir, template=TEMPLATE):
    path = os.path.join(base_dir, "source.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    with open(template, encoding="utf-8") as f:
        t = json.load(f)
    src = dict(t["source"]); src["apps"] = [dict(t["app"], versions=[])]; src["news"] = []
    return src


def update_source(base_dir, base_url, meta, template=TEMPLATE):
    with open(template, encoding="utf-8") as f:
        t = json.load(f)
    if not t["app"]["marketplaceID"].isdigit():
        die("marketplaceID in mobile/altstore/app.json eintragen (Apple-ID der App aus App Store Connect).")
    src = load_source(base_dir, template)
    src.update({k: v for k, v in t["source"].items()})            # take over the texts from the template
    app = next((a for a in src["apps"] if a["bundleIdentifier"] == t["app"]["bundleIdentifier"]), None)
    if app is None:
        app = {"versions": []}; src["apps"].append(app)
    versions = app.get("versions", [])
    app.update(t["app"]); app["versions"] = versions
    info = meta["info"]
    app["appPermissions"] = {
        "entitlements": sorted(k for k in meta["entitlements"] if k not in SKIP_ENTITLEMENTS),
        "privacy": {k: v for k, v in sorted(info.items()) if k.endswith("UsageDescription")},
    }
    notes = ""
    cl = os.path.join(CHANGELOGS, meta["build"] + ".txt")
    if os.path.exists(cl):
        with open(cl, encoding="utf-8") as f:
            notes = f.read().strip()
    entry = {
        "version": meta["version"], "buildVersion": meta["build"],
        "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "localizedDescription": notes or f"Kopfwetter {meta['version']}",
        "downloadURL": f"{base_url.rstrip('/')}/kopfwetter/{meta['version']}/manifest.json",
        "size": meta["size"],
    }
    if info.get("MinimumOSVersion"):
        entry["minOSVersion"] = info["MinimumOSVersion"]
    app["versions"] = [entry] + [v for v in versions if v.get("version") != meta["version"]]   # latest first
    path = os.path.join(base_dir, "source.json")
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(src, f, ensure_ascii=False, indent=2); f.write("\n")
    os.replace(tmp, path)
    return path, entry


def check_template(template):
    with open(template, encoding="utf-8") as f:
        if not json.load(f)["app"]["marketplaceID"].isdigit():
            die("Enter marketplaceID in mobile/altstore/app.json (Apple ID of the app from App Store Connect).")


def cmd_add(a, src):
    check_template(a.template)                      # check before copying so that nothing is left half stored
    dest, meta = install(src, a.dir)
    path, entry = update_source(a.dir, a.base_url, meta, a.template)
    print(f"Version {entry['version']} (Build {entry['buildVersion']}) is in {dest}")
    print(f"Source updated: {path}")
    print(f"Package: {entry['downloadURL']}")


def cmd_fetch(a):
    check_template(a.template)
    r = http_json(f"{API}/adps/{a.adp_id}")
    url = r.get("downloadURL")
    if not url:
        die(f"Package not ready yet (status: {r.get('status')}). Try again later.")
    with tempfile.TemporaryDirectory() as tmp:
        target = os.path.join(tmp, "adp.zip")
        with http_open(url, 600) as resp, open(target, "wb") as f:
            shutil.copyfileobj(resp, f)
        cmd_add(a, target)


def cmd_check(a):
    src = load_source(a.dir, a.template)
    for app in src.get("apps", []):
        print(f"{app.get('name')} ({app.get('bundleIdentifier')}), marketplaceID {app.get('marketplaceID')}")
        for v in app.get("versions", []):
            ok = os.path.exists(os.path.join(a.dir, "kopfwetter", v["version"], "manifest.json"))
            print(f"  {v['version']} (Build {v['buildVersion']}) {v['date']}  {'ok' if ok else 'MISSING: ' + v['downloadURL']}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dir", required=True, help="ALTSTORE_DIR of the server (default in the container: /data/altstore)")
    p.add_argument("--base-url", default="https://kopfwetter.app/altstore", help="public address of this folder")
    p.add_argument("--template", default=TEMPLATE, help="app details (default: mobile/altstore/app.json)")
    sub = p.add_subparsers(dest="cmd", required=True)
    f = sub.add_parser("fetch"); f.add_argument("adp_id")
    ad = sub.add_parser("add"); ad.add_argument("path")
    sub.add_parser("check")
    a = p.parse_args()
    os.makedirs(a.dir, exist_ok=True)
    if a.cmd == "fetch":
        cmd_fetch(a)
    elif a.cmd == "add":
        cmd_add(a, a.path)
    else:
        cmd_check(a)


if __name__ == "__main__":
    main()
