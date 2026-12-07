#!/usr/bin/env python3
"""Download the third-party asset packs listed in assets/manifest.json.

Usage (from the repo root):
    python3 tools/fetch_assets.py            # fetch anything missing
    python3 tools/fetch_assets.py --force    # re-download and re-extract
    python3 tools/fetch_assets.py polyhaven_textures   # just these packs

Downloads are cached in assets/.cache/, verified against the pinned SHA-256,
and extracted into each pack's `dest` folder. Both folders are git-ignored.
Only the Python standard library is used.

A pack is either one zip (`url` + `sha256` + `extract`) or a list of single
`files`, each with its own `url`, `sha256` and `path` (used for the Poly Haven
textures). Loose textures get a Godot `.import` file next to them so they are
imported with mipmaps and GPU compression even in a headless CI import, where
Godot can't tell on its own that they are used in 3D.
"""
import argparse
import fnmatch
import hashlib
import json
import os
import shutil
import sys
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, "assets", ".cache")


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def download(url, path, expected_size=None):
    tmp = path + ".part"
    req = urllib.request.Request(url, headers={"User-Agent": "verdant-hold-asset-fetcher"})
    with urllib.request.urlopen(req) as r, open(tmp, "wb") as out:
        total = int(r.headers.get("Content-Length") or expected_size or 0)
        done = 0
        while True:
            chunk = r.read(1 << 20)
            if not chunk:
                break
            out.write(chunk)
            done += len(chunk)
            if total:
                sys.stdout.write("\r  %5.1f%%  %d / %d MB" % (100.0 * done / total, done >> 20, total >> 20))
                sys.stdout.flush()
    print()
    os.replace(tmp, path)


def safe_extract(zf, members, dest, strip=""):
    """Extract members into dest, removing an optional leading `strip` folder."""
    dest_abs = os.path.abspath(dest)
    for m in members:
        rel = m[len(strip):] if strip and m.startswith(strip) else m
        target = os.path.abspath(os.path.join(dest, rel))
        if not target.startswith(dest_abs + os.sep):
            raise RuntimeError("refusing to extract outside destination: " + m)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with zf.open(m) as src, open(target, "wb") as out:
            shutil.copyfileobj(src, out)


## Godot import settings for loose textures: VRAM-compressed with mipmaps;
## files ending in `_nor_gl` are imported as (OpenGL-convention) normal maps,
## and AO/roughness/metal (`_arm`) maps are halved to 1K, where the loss
## doesn't show, to keep the app download smaller.
IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality={hq}
compress/normal_map={normal}
compress/channel_pack=0
mipmaps/generate=true
roughness/mode=0
process/fix_alpha_border=false
process/size_limit={limit}
detect_3d/compress_to=0
"""


def write_import(path):
    stem = os.path.splitext(os.path.basename(path))[0]
    normal = stem.endswith("_nor_gl")
    with open(path + ".import", "w") as f:
        f.write(IMPORT_TEMPLATE.format(normal=1 if normal else 2, hq="false",
                                       limit=1024 if stem.endswith("_arm") else 0))


def pack_digest(pack):
    if "files" not in pack:
        return pack["sha256"]
    h = hashlib.sha256(IMPORT_TEMPLATE.encode())   # re-run when the import settings change
    for f in pack["files"]:
        h.update((f["path"] + f["sha256"]).encode())
    return h.hexdigest()


def fetch_files(pack, dest, force):
    cache = os.path.join(CACHE, pack["id"])
    os.makedirs(cache, exist_ok=True)
    print("[get]  %s  (%s, %s)" % (pack["title"], pack["author"], pack["license"]))
    if os.path.isdir(dest):
        shutil.rmtree(dest)
    for i, f in enumerate(pack["files"]):
        cpath = os.path.join(cache, os.path.basename(f["url"]))
        if force or not os.path.exists(cpath) or sha256_of(cpath) != f["sha256"]:
            sys.stdout.write("  [%d/%d] %s" % (i + 1, len(pack["files"]), os.path.basename(f["url"])))
            download(f["url"], cpath, f.get("size_bytes"))
        digest = sha256_of(cpath)
        if digest != f["sha256"]:
            os.remove(cpath)
            raise SystemExit("checksum mismatch for %s: got %s" % (f["url"], digest))
        target = os.path.abspath(os.path.join(dest, f["path"]))
        if not target.startswith(os.path.abspath(dest) + os.sep):
            raise RuntimeError("refusing to write outside destination: " + f["path"])
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(cpath, target)
        if target.lower().endswith((".jpg", ".jpeg", ".png")):
            write_import(target)
    return len(pack["files"])


def fetch(pack, force=False):
    dest = os.path.join(ROOT, pack["dest"])
    stamp = os.path.join(dest, ".fetched")
    if os.path.exists(stamp) and not force:
        with open(stamp) as f:
            if f.read().strip() == pack_digest(pack):
                print("[ok]   %s already present" % pack["id"])
                return
    os.makedirs(CACHE, exist_ok=True)
    if "files" in pack:
        n = fetch_files(pack, dest, force)
        with open(stamp, "w") as f:
            f.write(pack_digest(pack))
        print("[done] %s -> %s (%d files)" % (pack["id"], pack["dest"], n))
        return
    zpath = os.path.join(CACHE, pack["id"] + ".zip")
    if force or not os.path.exists(zpath) or sha256_of(zpath) != pack["sha256"]:
        print("[get]  %s  (%s, %s)" % (pack["title"], pack["author"], pack["license"]))
        download(pack["url"], zpath, pack.get("size_bytes"))
    digest = sha256_of(zpath)
    if digest != pack["sha256"]:
        os.remove(zpath)
        raise SystemExit("checksum mismatch for %s: got %s" % (pack["id"], digest))
    if os.path.isdir(dest):
        shutil.rmtree(dest)
    os.makedirs(dest)
    with zipfile.ZipFile(zpath) as zf:
        names = [n for n in zf.namelist() if not n.endswith("/")]
        strip = pack.get("strip", "")
        members = [n for n in names if any(fnmatch.fnmatch(n, strip + pat) for pat in pack["extract"])]
        safe_extract(zf, members, dest, strip)
    with open(stamp, "w") as f:
        f.write(pack["sha256"])
    print("[done] %s -> %s (%d files)" % (pack["id"], pack["dest"], len(members)))


def main():
    ap = argparse.ArgumentParser(
        description="Download the third-party asset packs listed in assets/manifest.json "
                    "into assets/third_party/ (cached in assets/.cache/, checked against the pinned SHA-256).",
        epilog="Add Poly Haven textures to the manifest with tools/add_polyhaven.py.")
    ap.add_argument("--force", action="store_true", help="re-download and re-extract every pack")
    ap.add_argument("packs", nargs="*", metavar="pack_id", help="only these packs (default: all)")
    args = ap.parse_args()
    with open(os.path.join(ROOT, "assets", "manifest.json")) as f:
        manifest = json.load(f)
    ids = [p["id"] for p in manifest["packs"]]
    unknown = [p for p in args.packs if p not in ids]
    if unknown:
        ap.error("unknown pack(s) %s (have: %s)" % (", ".join(unknown), ", ".join(ids)))
    for pack in manifest["packs"]:
        if not args.packs or pack["id"] in args.packs:
            fetch(pack, args.force)
    print("Open (or re-open) the project in Godot so it imports the new files.")


if __name__ == "__main__":
    main()
