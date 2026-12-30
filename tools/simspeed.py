#!/usr/bin/env python3
"""Is my change faster, and does the game still play the same?

    tools/simspeed.py [--ref=origin/main] [--seeds=3] [--build] [-- <game args>]
    tools/simspeed.py -- --autotest --godmode --zone=hulk --seconds=300

Plays the same seeded runs on a commit and on your files (both frozen copies)
and compares:

  work   CPU instructions, which other programs hardly change, unlike seconds
         (CPU time where the system doesn't count them)
  play   the sim= fingerprint on each AUTOTEST line. "same" is a proof: every
         fighter was in the same place with the same health all along. After a
         change that only makes code faster it must say so. "differs from t=N"
         is what to expect after a change to the game itself

  --build   build the levels from scratch in every run (default: from the cache)

Default run: 200 s of bot play in the jungle zone. For frame times on a GPU use
tools/bench.sh; to see where the time goes, tools/profile_godot.py.
"""
import concurrent.futures
import os
import re
import shutil
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import godot  # noqa: E402
import slots  # noqa: E402
import test as suites  # noqa: E402

PLAY = ["--autotest", "--godmode", "--zone=jungle", "--seconds=200"]


def play(tree, label, seed, args, cache, log_dir):
    r = godot.run("%s-%d" % (label, seed), ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy", "--"] + args
                  + ["--seed=%d" % seed], 1800, log_dir=log_dir, cwd=tree, cache=cache, repeatable=True, count=True)
    with open(r.log, errors="replace") as f:
        text = f.read()
    sims = re.findall(r"^AUTOTEST t=([\d.]+) .*sim=(\w+)", text, re.M)
    return r, sims


def main(argv):
    ref, seeds, cache, args = "origin/main", 3, True, PLAY
    while argv:
        a = argv.pop(0)
        if a == "--":
            args = argv or PLAY
            break
        if a.startswith("--ref="):
            ref = a[6:]
        elif a.startswith("--seeds="):
            seeds = int(a[8:])
        elif a == "--build":
            cache = False
        else:
            print(__doc__)
            return 0 if a in ("-h", "--help") else 2
    here = tempfile.mkdtemp(prefix="simspeed.", dir=os.path.join(suites.ROOT, "build"))
    log_dir = os.path.join(suites.ROOT, "build/simspeed")
    os.makedirs(log_dir, exist_ok=True)
    packs = os.path.isdir(suites.ROOT + "/assets/third_party")
    try:
        trees = {"base": os.path.join(here, "base"), "mine": os.path.join(here, "mine")}
        for label, r in (("base", ref), ("mine", "")):
            suites.snapshot(trees[label], packs, r)
            suites.import_project(trees[label], log_dir, r or "your files")
        with concurrent.futures.ThreadPoolExecutor(slots.count()) as pool:
            runs = {(label, s): pool.submit(play, trees[label], label, s, args, cache, log_dir)
                    for s in range(1, seeds + 1) for label in ("base", "mine")}
            done = {k: f.result() for k, f in runs.items()}
    finally:
        shutil.rmtree(here, ignore_errors=True)

    ok, ratios = True, []
    print("base: %s   mine: your files   %s" % (ref, " ".join(args)))
    for s in range(1, seeds + 1):
        (a, sa), (b, sb) = done["base", s], done["mine", s]
        for r in (a, b):
            if not r.ok:
                ok = False
                print("  %s failed: %s (%s)" % (r.name, r.errors[0], os.path.relpath(r.log)))
        off = next((x[0] for x, y in zip(sa, sb) if x != y), None)
        same = "can't tell: base prints no sim=" if not sa else "differs from t=%s" % off if off else "same (%d checks)" % len(sa)
        wa, wb = a.instructions or a.cpu, b.instructions or b.cpu
        unit = (1e9, "G instructions") if a.instructions and b.instructions else (1, "s CPU")
        ratios.append(wb / wa)
        print("  seed %d   work %6.1f -> %6.1f %s (%+.1f%%)   play %s" % (
            s, wa / unit[0], wb / unit[0], unit[1], 100 * (wb / wa - 1), same))
    print("mean %+.1f%%   (logs: build/simspeed)" % (100 * (sum(ratios) / len(ratios) - 1)))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
