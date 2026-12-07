#!/usr/bin/env python3
"""Add Poly Haven textures to the polyhaven_textures pack in assets/manifest.json.

Usage (from the repo root):
    python3 tools/add_polyhaven.py rock_face sand_01 --use="desert sand"
    python3 tools/add_polyhaven.py rock_face --res=1k --maps=diff,nor_gl,rough --dry-run

For each asset id it reads https://api.polyhaven.com/files/<id>, downloads
each map into assets/.cache/polyhaven_textures/ (the cache fetch_assets.py
uses, so the next fetch doesn't download again), checks Poly Haven's MD5,
computes the SHA-256 and adds or updates one manifest entry per map:

    {"url": ..., "sha256": ..., "size_bytes": ..., "path": "<id>/<id>_<map>.<fmt>"}

plus a line in the pack's "materials" table. Entries for an id stay grouped;
re-running with another --res or more --maps updates them in place. The
manifest is written back with json.dumps(indent=2), which is the exact
format it already uses (checked before writing).

Map names are the suffixes in Poly Haven's file names: diff, nor_gl, nor_dx,
arm, rough, ao, disp, mask, ... The game loads <id>_diff, <id>_nor_gl and
<id>_arm (AO/roughness/metal packed), the default. Then run
`python3 tools/fetch_assets.py` to copy them into assets/third_party/polyhaven.
Only the Python standard library is used.
"""
import argparse
import hashlib
import json
import os
import sys
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # also under python3 -I
sys.dont_write_bytecode = True   # no tools/__pycache__
from fetch_assets import CACHE, ROOT, download, sha256_of  # noqa: E402

MANIFEST = os.path.join(ROOT, "assets", "manifest.json")
PACK_ID = "polyhaven_textures"
API = "https://api.polyhaven.com"
USER_AGENT = "asset-manifest-tool/1.0 (python urllib)"
NEW_PACK = {
    "id": PACK_ID,
    "title": "Poly Haven PBR textures (2K: albedo, OpenGL normal, AO/rough/metal)",
    "author": "Poly Haven",
    "license": "CC0-1.0",
    "source": "https://polyhaven.com/textures",
    "homepage": "https://polyhaven.com/license",
    "dest": "assets/third_party/polyhaven",
    "materials": {},
    "files": [],
    "used_for": "Terrain and building materials",
}


def api_get(path):
    req = urllib.request.Request(API + path, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def md5_of(path):
    h = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def find_maps(asset_id, files, res, fmt, wanted):
    """{map: {"url", "size", "md5"}} for the wanted maps, from /files/<id>."""
    found = {}
    for entry in files.values():
        f = entry.get(res, {}).get(fmt) if isinstance(entry, dict) else None
        if not isinstance(f, dict) or "url" not in f:
            continue
        name = os.path.basename(f["url"])
        prefix, suffix = asset_id + "_", "_%s.%s" % (res, fmt)
        if name.startswith(prefix) and name.endswith(suffix):
            found[name[len(prefix):-len(suffix)]] = f
    missing = [m for m in wanted if m not in found]
    if missing:
        raise SystemExit("%s: no %s %s for map(s) %s (available: %s)" % (
            asset_id, res, fmt, ", ".join(missing), ", ".join(sorted(found)) or "none"))
    return {m: found[m] for m in wanted}


def fetch_checked(asset_id, f):
    """Download (or reuse the cached copy of) one file; return its SHA-256."""
    cache = os.path.join(CACHE, PACK_ID)
    os.makedirs(cache, exist_ok=True)
    cpath = os.path.join(cache, os.path.basename(f["url"]))
    if not (os.path.exists(cpath) and md5_of(cpath) == f.get("md5")):
        sys.stdout.write("  get %s" % os.path.basename(f["url"]))
        download(f["url"], cpath, f.get("size"))
        if f.get("md5") and md5_of(cpath) != f["md5"]:
            os.remove(cpath)
            raise SystemExit("%s: MD5 mismatch for %s" % (asset_id, f["url"]))
    return sha256_of(cpath)


def upsert(pack, asset_id, entries):
    """Replace the id's entries with the same path, insert the rest after its group."""
    files = pack["files"]
    added = updated = 0
    for e in entries:
        idx = next((i for i, f in enumerate(files) if f["path"] == e["path"]), None)
        if idx is not None:
            if files[idx] != e:
                files[idx] = e
                updated += 1
            continue
        group = [i for i, f in enumerate(files) if f["path"].startswith(asset_id + "/")]
        files.insert(group[-1] + 1 if group else len(files), e)
        added += 1
    return added, updated


def main():
    ap = argparse.ArgumentParser(
        description="Add Poly Haven textures to the polyhaven_textures pack in assets/manifest.json.",
        epilog="Then run `python3 tools/fetch_assets.py`. Example: %(prog)s rock_face --use='cliff rock'")
    ap.add_argument("ids", nargs="+", metavar="asset_id", help="Poly Haven texture id, e.g. rock_face")
    ap.add_argument("--res", default="2k", help="resolution: 1k, 2k, 4k, 8k (default 2k, like the rest of the pack)")
    ap.add_argument("--maps", default="diff,nor_gl,arm",
                    help="comma-separated map suffixes (default diff,nor_gl,arm; also rough, ao, disp, nor_dx, ...)")
    ap.add_argument("--format", default="jpg", choices=["jpg", "png", "exr"], help="file format (default jpg)")
    ap.add_argument("--use", help="what the texture is for, for the pack's materials table "
                    "(default: keep the existing note, or the asset's Poly Haven name)")
    ap.add_argument("--dry-run", action="store_true", help="look the assets up and show the changes; download and write nothing")
    args = ap.parse_args()
    wanted = [m.strip() for m in args.maps.split(",") if m.strip()]

    with open(MANIFEST) as f:
        text = f.read()
    manifest = json.loads(text)
    if json.dumps(manifest, indent=2) + "\n" != text:
        raise SystemExit("assets/manifest.json isn't in json.dumps(indent=2) format any more; "
                         "updating it would reformat the whole file. Fix this script's writer first.")
    pack = next((p for p in manifest["packs"] if p["id"] == PACK_ID), None)
    if pack is None:
        pack = json.loads(json.dumps(NEW_PACK))
        manifest["packs"].append(pack)
        print("[new]  %s pack" % PACK_ID)

    total_added = total_updated = 0
    for asset_id in args.ids:
        info = api_get("/info/" + asset_id)
        if info is None:
            raise SystemExit("%s: no such Poly Haven asset (see https://polyhaven.com/textures)" % asset_id)
        if info.get("type") != 1:
            raise SystemExit("%s: is not a texture (Poly Haven type %s)" % (asset_id, info.get("type")))
        maps = find_maps(asset_id, api_get("/files/" + asset_id), args.res, args.format, wanted)
        print("[%s] %s  (%s, %s)" % ("plan" if args.dry_run else "add", asset_id, info.get("name", ""),
                                     ", ".join(sorted(info.get("authors", {})))))
        entries = []
        known = {e["url"]: e["sha256"] for e in pack["files"]}
        for m, f in maps.items():
            if args.dry_run:
                sha = known.get(f["url"], "(new; not downloaded in a dry run)")
            else:
                sha = fetch_checked(asset_id, f)
            entries.append({
                "url": f["url"],
                "sha256": sha,
                "size_bytes": f["size"],
                "path": "%s/%s_%s.%s" % (asset_id, asset_id, m, args.format),
            })
            print("       %-44s %6.1f MB  %s" % (entries[-1]["path"], f["size"] / 1e6, sha))
        added, updated = upsert(pack, asset_id, entries)
        total_added += added
        total_updated += updated
        note = args.use or pack["materials"].get(asset_id) or info.get("name", asset_id).lower()
        if pack["materials"].get(asset_id) != note:
            pack["materials"][asset_id] = note
        print("       %d new, %d updated; materials[%r] = %r" % (added, updated, asset_id, note))

    if args.dry_run:
        print("dry run: assets/manifest.json not changed (%d new, %d updated entries)" % (total_added, total_updated))
        return
    out = json.dumps(manifest, indent=2) + "\n"
    if out == text:
        print("assets/manifest.json already up to date")
        return
    with open(MANIFEST + ".tmp", "w") as f:
        f.write(out)
    os.replace(MANIFEST + ".tmp", MANIFEST)
    print("assets/manifest.json: %d new, %d updated entries. Next: python3 tools/fetch_assets.py" % (
        total_added, total_updated))


if __name__ == "__main__":
    main()
