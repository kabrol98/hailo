#!/usr/bin/env python3
"""Run the project's test suites the way CI does, in parallel, on a frozen copy.

    tools/test.sh [quick|changed|full|soak] [options]

  quick (default)   script check, every system test, and per level and zone the
                    navigation and layout tests and a short bot run
  changed           the cheapest jobs that between them run every function you
                    changed since main (tests/coverage.json knows which)
  full              what CI runs: quick plus every zone played to the end twice
                    (through the First Night; with every event on) and longer,
                    nightmare and easy-night waves
  soak              what runs at night: full plus the zones by day, and all of it
                    the way players run it: the engine's own threads, every enemy
                    animated, levels built from scratch, a new seed each time

  --only=REGEX      only jobs whose name matches       --level=a,b  only these levels
  --zone=a,b        only these zones
  --seed=N          the seed of every game run (default 1; soak: random)
  --repeat=N        every job N times, on seeds N apart from each other: is it
                    flaky, and on which seeds?
  --ref=REF         test a commit instead of your files: was main already broken?
  --no-packs        without assets/third_party, as in a fresh clone
  --force           run jobs that already passed on exactly these files
  -x                stop at the first failure
  -j N              parallel runs (default: every Godot slot, tools/slots.py)
  --shard=I/N       a share of the jobs, balanced by tests/timings.json
  --record          save this run's times to tests/timings.json
  --coverage        save which functions each job runs to tests/coverage.json,
                    and print the ones nothing runs
  --list            print the jobs and exit

The tree is cloned first (copy-on-write, 0.5 s), so you can keep editing while
tests run, and two runs in one worktree don't mix. Game runs are repeatable:
a failure comes back with the same seed, and the summary prints the command.

Logs: build/test-logs/<job>.log is the latest run; build/test-runs/ keeps the
last ten. Env: GODOT, LOG_DIR (write logs there instead).
"""
import concurrent.futures
import hashlib
import json
import os
import random
import re
import shutil
import subprocess
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import godot  # noqa: E402
import slots  # noqa: E402

ROOT = godot.ROOT
TIMINGS = os.path.join(ROOT, "tests/timings.json")
COVERAGE = os.path.join(ROOT, "tests/coverage.json")
GHA = bool(os.environ.get("GITHUB_ACTIONS"))
KEEP_RUNS = 10
# what a game run reads: everything else (docs, CI, skills) can't change a result
INPUTS = ["project.godot", "main.tscn", "scripts", "tests/*.gd", "tests/fixtures", "assets", "tools/*.gd",
          "docs/*.gd", "tools/bench", "tools/environment", "tools/godot.py", "tools/test.py", "tools/ci/check_scripts.gd"]
BOT = ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy", "--"]


class Job:
    def __init__(self, name, expect, args, tier="quick", limit=600, level="", zone=""):
        self.name = name
        self.expect = [expect] if isinstance(expect, str) else expect
        self.args = BOT + args.split() if isinstance(args, str) else args
        self.tier = tier   # the smallest suite it is in
        self.limit = limit
        self.level = level
        self.zone = zone
        self.seed = None


def read(path):
    with open(path) as f:
        return f.read()


# ------------------------------------------------------------------ the jobs

def suite_jobs(tree):
    jobs = []

    def add(*a, **kw):
        jobs.append(Job(*a, **kw))

    def test(name, args="", job=None, **kw):
        add(job or name, name.upper() + " DONE: 0 failure", ("--test=%s %s" % (name, args)).strip(), **kw)

    scripts = sorted(os.path.relpath(os.path.join(d, f), tree) for top in ("scripts", "tests", "tools", "docs")
                     for d, _, fs in os.walk(os.path.join(tree, top)) for f in fs if f.endswith(".gd"))
    add("scripts", "SCRIPTS CHECKED: .* 0 broken",
        ["--headless", "--script", "res://tools/ci/check_scripts.gd", "--"] + scripts)

    test("weapontest")
    test("weapontest", "--models=procedural", job="weapontest-procedural")
    test("padtest")
    # in real time: the mixer runs on its own thread, at the clock on the wall
    add("audiotest", "AUDIOTEST DONE: 0 failure", ["--headless", "--audio-driver", "Dummy", "--", "--test=audiotest",
                                                  "--zone=jungle", "--at=landing"])
    test("thorntest")
    test("shottest", "--level=jungle")
    test("blasttest", "--level=jungle")
    test("armstest", "--level=jungle")
    test("armstest", "--level=jungle --models=procedural", job="armstest-procedural")
    test("shearjawtest", "--level=jungle --difficulty=nightmare --deploy --wave=10")
    test("shearjawtest", "--models=procedural", job="shearjawtest-procedural")
    test("rostertest")
    test("charactertest")
    test("rostertest", "--models=procedural", job="rostertest-procedural")
    test("ordnancetest")
    test("ordnancetest", "--models=procedural", job="ordnancetest-procedural")
    test("arsenaltest", "--level=jungle --deploy")
    test("arsenaltest", "--level=jungle --deploy --models=procedural", job="arsenaltest-procedural")
    test("growthtest")
    test("growthtest", "--level=arctic", job="growthtest-arctic")
    test("apexarttest")
    test("apexarttest", "--models=procedural", job="apexarttest-procedural")
    # The same seed twice, once building the level and once from the build cache,
    # must be the same game tick for tick: every other game run relies on it.
    add("replay", "AUTOTEST DONE", "--autotest --godmode --zone=hulk --clock=0.599 --event-odds=1 --no-first-night --seconds=120")
    add("fieldguide", "FIELD GUIDE OK", "--thorn-guide --test")
    add("practice", "PRACTICE OK", "--thorn-practice --test --level=jungle --models=kit --deploy")
    test("gamerules")
    test("menutest", "--level=jungle")

    levels = re.findall(r'"(\w+)"', re.search(r"^const ORDER := \[(.*)\]", read(tree + "/scripts/levels.gd"), re.M).group(1))
    for l in levels:
        kw = {"level": l}
        if l in ("city", "ship", "desert"):
            test("stucktest", "--level=" + l, job="stucktest-" + l, **kw)
        test("navtest", "--level=" + l, job="navtest-" + l, **kw)
        test("contacttest", "--level=" + l, job="contacttest-" + l, **kw)   # what boots and bullets land on
        test("leveltest", "--level=" + l, job="leveltest-" + l, **kw)
        # from wave 3: bulwarks (wave 3+) and lancers (wave 4+), the enemies
        # most likely to wedge or misbehave
        add("bot-" + l, "AUTOTEST DONE: .*kills=[1-9]", "--autotest --godmode --wave=3 --level=%s --seconds=120" % l, **kw)
        add("bot-waves-" + l, "AUTOTEST DONE: .*kills=[1-9]", "--autotest --godmode --level=%s --seconds=300" % l, tier="full", **kw)
        add("bot-nightmare-" + l, "AUTOTEST DONE", "--autotest --difficulty=nightmare --wave=6 --level=%s --seconds=120" % l,
            tier="full", **kw)
        add("bot-easy-night-" + l, "AUTOTEST DONE", "--autotest --godmode --difficulty=easy --tod=night --level=%s --seconds=90" % l,
            tier="full", **kw)

    # Campaign zones (scripts/campaign/zones.gd). Every zone has "landing",
    # "hive_approach" and "holdout" points and a hive with id "ruins".
    # What only one zone has (its boss, objective kinds, hazards) is a test of
    # its own; the shared systems run on the jungle's data.
    own = {
        "jungle": ["awaretest", "elitetest", "objtest", "savetest", "progtest", "fieldtest", "flytest", "apextest", "growthtest",
                   "shottest", "scenetest",
                   ("eventtest", "--clock=0.495")],   # from just before the first dusk
        "desert": ["desertsystems", "stucktest", "scenetest"],     # sandstorms, sabotage, the Lancer Spire; a ledge under the rim
        "frost": ["frosttest", "shottest", "scenetest"],           # the escort, the cold and blizzards, Rime; frost on his lake
        "hulk": ["colossustest", "gatetest", "shottest", "scenetest"],   # the finale; membrane gates and acid pools; acid under it
        "meridian": ["spinetest", "meridiantest", "stucktest", "scenetest"],    # the Spine; weak floors and fires
    }
    # game seconds the bot needs, at most: a tier-3 capstone is five waves from
    # wave 7, and Frost has 22 objectives
    hold = {"desert": 900, "frost": 1000}
    loop = {"frost": 4800, "hulk": 3600}
    zones = re.findall(r'^\t"([a-z_]+)": \{$', read(tree + "/scripts/campaign/zones.gd"), re.M)
    for z in zones:
        kw = {"zone": z}
        test("zonetest", "--zone=" + z, job="zonetest-" + z, **kw)
        test("blighttest", "--zone=" + z, job="blighttest-" + z, **kw)
        test("contacttest", "--zone=" + z, job="contacttest-zone-" + z, **kw)
        for t in own.get(z, []):
            t, extra = t if isinstance(t, tuple) else (t, "")
            at = "" if t in ("savetest", "flytest") else "--at=landing"
            test(t, " ".join(["--zone=" + z, at, extra]), job="%s-%s%s" % (t, "zone-" if z == "desert" and t == "stucktest" else "", z), **kw)   # the wave level has that name
        # a person at every prompt, on displays slower and faster than physics
        for fps in ("30", "240"):
            add("prompttest-%s-%s" % (z, fps), "PROMPTTEST DONE: 0 failure",
                ["--headless", "--fixed-fps", fps, "--audio-driver", "Dummy", "--", "--test=prompttest", "--zone=" + z, "--at=landing"], **kw)
        bot = "--autotest --godmode --zone=%s " % z
        # the campaign from the start: the bot follows the tracked objective
        add("campaign-bot-" + z, "AUTOTEST DONE: .*objectives=[1-9]", bot + "--seconds=300", **kw)
        # straight to one place: for working on it. The whole-zone runs below
        # clear every hive and holdout too, so full leaves these to soak.
        add("bot-hive-" + z, "AUTOTEST DONE: .*kills=[1-9]", bot + "--at=hive_approach --track=hive.ruins --seconds=240",
            tier="soak", **kw)
        add("bot-holdout-" + z, "HOLDOUT .* COMPLETE",
            bot + "--at=holdout --holdout --seconds=%d" % hold.get(z, 360), tier="soak", limit=900, **kw)
        add("practice-" + z, "HUNT OK " + z, "--thorn-practice --test --models=kit --deploy --zone=%s --at=%s" % (
            z, "landing" if z == "hulk" else "apex"), tier="full", **kw)
        # The whole zone, ending when its last objective is done: from just
        # before the first dusk (the First Night at home); from nightfall with
        # every random event certain and the First Night played; and by day.
        # No function runs in only one of the three (tests/coverage.json).
        done, secs = ["AUTOTEST DONE: .*zone_done=true", "HOLDOUT .* COMPLETE", "HIVE .* CLEARED"], loop.get(z, 2400)
        for kind, flags, s, tier in (("night", "--clock=0.499 ", max(secs, 3600), "full"),
                                     ("events", "--clock=0.599 --event-odds=1 --no-first-night ", max(secs, 3600), "full"),
                                     ("loop", "", secs, "soak")):
            add("campaign-%s-%s" % (kind, z), done, bot + flags + "--seconds=%d" % s, tier=tier, limit=1500, **kw)
    return jobs


# ------------------------------------------------------------ which of them

def load(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


FUNC = re.compile(r"^(?:static )?func (\w+)")


def functions(text):
    """[(name, first line, last line)] of a script's top-level functions."""
    out, lines = [], text.split("\n")
    for i, line in enumerate(lines, 1):
        m = FUNC.match(line)
        if m:
            out.append([m.group(1), i, i])
        elif out and line[:1] == "\t":
            out[-1][2] = i
    return out


def changed_since_main():
    """{path: set of changed functions, or None for the whole file}"""
    base = git("merge-base", "HEAD", "origin/main").strip()
    out = {}
    for path in git("ls-files", "--others", "--exclude-standard").split("\n"):
        if path:
            out[path] = None
    path = ""
    for line in git("diff", "-U0", base).split("\n"):
        if line.startswith("--- a/"):
            path = line[6:]
        elif line.startswith("+++ b/"):
            path = line[6:]
            out.setdefault(path, set())
            now = functions(read(os.path.join(ROOT, path))) if path.endswith(".gd") else []
        elif line.startswith("+++ /dev/null"):
            out[path] = None
        elif line.startswith("@@") and out.get(path) is not None:
            m = re.match(r"@@ -\S+ \+(\d+)(?:,(\d+))? @@", line)
            a = int(m.group(1))
            b = a + max(int(m.group(2) or 1), 1) - 1
            hit = [f[0] for f in now if f[1] <= b and a <= f[2]]
            if hit and any(f[1] <= a and b <= f[2] for f in now):
                out[path].update(hit)
            else:
                out[path] = None   # a constant, a variable, a signature's comment: anything in the file
    return out


def pick_changed(jobs, timings):
    """The cheapest jobs that between them run every changed function, twice
    where two jobs do; and every job of a changed test."""
    known = load(COVERAGE, {"jobs": [], "functions": {}})
    names, table = known["jobs"], known["functions"]
    have = {j.name for j in jobs}
    ran_by = {k: [n for i, n in enumerate(names) if int(m, 16) >> i & 1 and n in have] for k, m in table.items()}
    picked, everything, wanted = {"scripts"}, [], set()
    for path, funcs in changed_since_main().items():
        if path.startswith("tests/") and path.endswith(".gd"):
            stem = os.path.basename(path)[:-3]
            picked.update(j.name for j in jobs if "--test=" + stem in j.args)
        elif path.startswith("scripts/") and path.endswith(".gd"):
            of_file = {k.split("::")[1] for k in table if k.startswith(path + "::")}
            if funcs is None or funcs - of_file:   # all of it, or something new in it
                funcs = of_file
            if not funcs:
                everything.append(path)
            wanted |= {"%s::%s" % (path, f) for f in funcs}
        elif path in ("project.godot", "main.tscn") or path.startswith("assets/"):
            everything.append(path)
    if everything:
        print("changed: nothing recorded for %s, so the quick suite runs as well" % ", ".join(sorted(everything)[:5]))
        picked.update(j.name for j in jobs if j.tier == "quick")
    need = {k: min(2, len(ran_by[k])) - len(picked & set(ran_by[k])) for k in wanted}
    while True:
        gain = {}
        for k, n in need.items():
            if n > 0:
                for name in ran_by[k]:
                    if name not in picked:
                        gain[name] = gain.get(name, 0) + 1
        if not gain:
            break
        best = max(sorted(gain), key=lambda n: gain[n] / (timings.get(n, 20) + 1))
        picked.add(best)
        for k in need:
            need[k] -= best in ran_by[k]
    if wanted:
        print("changed: %d functions; `full` plays them in every zone" % len(wanted))
    return [j for j in jobs if j.name in picked]


def balanced(jobs, timings, i, n):
    """Longest first, each to the lightest shard."""
    load_of, mine = [0.0] * n, []
    for j in sorted(jobs, key=lambda j: (-timings.get(j.name, 20), j.name)):
        k = load_of.index(min(load_of))
        load_of[k] += timings.get(j.name, 20) + 1
        if k == i - 1:
            mine.append(j)
    return mine


# ----------------------------------------------------------------- the tree

def git(*args):
    return subprocess.run(["git", "-C", ROOT] + list(args), stdout=subprocess.PIPE, check=True).stdout.decode()


def tree_key():
    """A hash of every file a game run reads, as it is on disk now."""
    h = hashlib.sha256()
    dirty = set(git("diff", "--name-only", "HEAD").split("\n"))
    dirty |= set(git("ls-files", "--others", "--exclude-standard").split("\n"))
    entries = {}
    for line in git("ls-files", "-s", "--", *INPUTS).split("\n"):
        if line:
            meta, path = line.split("\t", 1)
            entries[path] = meta.split()[1]
    for path in git("ls-files", "--others", "--exclude-standard", "--", *INPUTS).split("\n"):
        if path:
            entries[path] = ""
    for path in sorted(entries):
        if path in dirty:
            try:
                with open(os.path.join(ROOT, path), "rb") as f:
                    entries[path] = hashlib.sha256(f.read()).hexdigest()
            except OSError:
                continue   # deleted
        h.update(("%s %s\n" % (path, entries[path])).encode())
    return h.hexdigest()[:24]


def clone(src, dst):
    if not os.path.exists(src):
        return
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if sys.platform == "darwin" and subprocess.run(["cp", "-cR", src, dst], stderr=subprocess.DEVNULL).returncode == 0:
        return
    if os.path.isdir(src):
        shutil.copytree(src, dst, dirs_exist_ok=True)
    else:
        shutil.copy2(src, dst)


def snapshot(dst, packs, ref):
    os.makedirs(dst)
    if ref:
        tar = subprocess.Popen(["git", "-C", ROOT, "archive", ref], stdout=subprocess.PIPE)
        subprocess.run(["tar", "-x", "-C", dst], stdin=tar.stdout, check=True)
        if tar.wait():
            sys.exit("test.py: git archive %s failed" % ref)
        if packs:
            clone(ROOT + "/assets/third_party", dst + "/assets/third_party")
        clone(ROOT + "/.godot", dst + "/.godot")
        return
    for f in ("project.godot", "main.tscn", "scripts", "tests", "tools", "docs", ".godot"):
        clone(os.path.join(ROOT, f), os.path.join(dst, f))
    if packs:
        clone(ROOT + "/assets", dst + "/assets")
    else:
        for f in os.listdir(ROOT + "/assets"):
            if f not in ("third_party", ".cache"):
                clone(os.path.join(ROOT, "assets", f), os.path.join(dst, "assets", f))


def import_project(cwd, log_dir, what):
    r = godot.run("import", ["--headless", "--import"], timeout=1200, log_dir=log_dir, cwd=cwd, repeatable=False)
    if not r.ok:
        print("✗ importing %s failed:" % what)
        for e in r.errors[:20]:
            print("    " + e)
        sys.exit(1)


# -------------------------------------------------------------------- a run

def options(argv):
    o = {"suite": "quick", "seed": None, "repeat": 1, "j": 0, "level": "", "zone": "", "only": "", "shard": "", "ref": "",
         "packs": True, "force": False, "x": False, "record": False, "coverage": False, "list": False}
    argv = list(argv)
    while argv:
        a = argv.pop(0)
        key, eq, val = a.partition("=")
        if a in ("quick", "changed", "full", "soak"):
            o["suite"] = a
        elif eq and key in ("--only", "--level", "--zone", "--shard", "--ref"):
            o[key[2:]] = val
        elif eq and key in ("--seed", "--repeat"):
            o[key[2:]] = int(val)
        elif a in ("--force", "--record", "--coverage", "--list"):
            o[a[2:]] = True
        elif a == "--no-packs":
            o["packs"] = False
        elif a == "-x":
            o["x"] = True
        elif a.startswith("-j"):
            o["j"] = int(a[2:] or argv.pop(0))
        elif a in ("-h", "--help"):
            print(__doc__)
            sys.exit(0)
        else:
            print("test.py: unknown argument %s (see --help)" % a, file=sys.stderr)
            sys.exit(2)
    if o["shard"] and not re.match(r"^[1-9]\d*/[1-9]\d*$", o["shard"]):
        print("test.py: --shard wants I/N, e.g. 1/3", file=sys.stderr)
        sys.exit(2)
    return o


def choose(o, tree, timings):
    jobs = suite_jobs(tree)
    if o["suite"] == "changed":
        jobs = pick_changed(jobs, timings)
    elif not o["only"]:
        tiers = {"quick": ["quick"], "full": ["quick", "full"], "soak": ["quick", "full", "soak"]}[o["suite"]]
        jobs = [j for j in jobs if j.tier in tiers]
        if o["suite"] != "quick":
            # the opening of a whole-zone run, which these have
            jobs = [j for j in jobs if not j.name.startswith("campaign-bot-")]
    if o["level"] or o["zone"]:
        want_l, want_z = o["level"].split(","), o["zone"].split(",")
        jobs = [j for j in jobs if j.level in want_l and j.level or j.zone in want_z and j.zone]
    if o["only"]:
        jobs = [j for j in jobs if re.search(o["only"], j.name)]
    if o["shard"]:
        i, n = map(int, o["shard"].split("/"))
        jobs = balanced(jobs, timings, i, n)
    return jobs


def replay(first, again):
    """first, failed if the two runs were not the same game."""
    if first.ok and again.ok:
        a, b = [re.findall(r"^AUTOTEST t=([\d.]+) .*sim=(\w+)", read(r.log), re.M) for r in (first, again)]
        at = next((x[0] for x, y in zip(a, b) if x != y), None)
        if at or not a or len(a) != len(b):
            first.errors.append("two runs with one seed differ from t=%s: something reads the clock, an instance id or an "
                                "unseeded RandomNumberGenerator, or the build cache gave back another level (%s, %s)" % (
                                    at, os.path.basename(first.log), os.path.basename(again.log)))
    first.errors += again.errors
    first.cpu += again.cpu
    first.secs += again.secs
    first.waited += again.waited
    return first


def with_seeds(jobs, o):
    out = []
    for k in range(o["repeat"]):
        for j in jobs:
            if j.name == "scripts":
                if k == 0:
                    out.append(j)
                continue
            r = Job(j.name + ("@%d" % (o["seed"] + k) if o["repeat"] > 1 else ""), j.expect,
                    j.args + ["--seed=%d" % (o["seed"] + k)], j.tier, j.limit, j.level, j.zone)
            if o["suite"] == "soak" and "--autotest" in r.args:
                r.args.append("--seen")
            r.seed = o["seed"] + k
            out.append(r)
    return out


def main():
    o = options(sys.argv[1:])
    timings = load(TIMINGS, {})
    soak = o["suite"] == "soak"
    if o["seed"] is None:
        o["seed"] = random.randrange(1, 1000000) if soak else 1
    if o["list"]:
        for j in with_seeds(choose(o, ROOT, timings), o):
            args = j.args if j.name != "scripts" else j.args[:3] + ["<every .gd>"]
            print("%-28s %4ds  godot %s" % (j.name, timings.get(j.name, 0), " ".join(args)))
        return 0

    began = time.time()
    build = os.path.join(ROOT, "build")
    runs = os.path.join(build, "test-runs")
    run_id = "%s-%s-%d" % (time.strftime("%m%d-%H%M%S"), o["suite"], os.getpid())
    here = os.path.join(runs, run_id)
    os.makedirs(here)
    open(os.path.join(build, ".gdignore"), "a").close()
    log_dir = os.environ.get("LOG_DIR") or os.path.join(here, "logs")
    log_dir = os.path.abspath(log_dir)
    os.makedirs(log_dir, exist_ok=True)
    for old in sorted(os.listdir(runs))[:-KEEP_RUNS]:
        if time.time() - os.path.getmtime(os.path.join(runs, old)) > 3600:   # not one still running
            shutil.rmtree(os.path.join(runs, old), ignore_errors=True)
    godot.prune_cache()

    packs = o["packs"] and os.path.isdir(ROOT + "/assets/third_party")
    if o["packs"] and not packs:
        print("note: no assets/third_party, so this tests the procedural fallback (tools/setup_worktree.sh gets the packs)")
    # what was already checked on exactly these files
    key = git("rev-parse", o["ref"] + "^{tree}").strip() if o["ref"] else tree_key()
    store = os.path.join(godot.CACHE, "passed", key + ("" if packs else "-nopacks"))
    passed = load(store, {})

    # (in CI, .github/actions/setup-godot has just done this)
    if not o["ref"] and not GHA:
        # Import the worktree itself: it writes the .uid and .import files that
        # belong in your commit. Nothing to do when nothing changed since.
        stamp = os.path.join(build, "imported")
        if not (os.path.exists(stamp) and read(stamp) == key and os.path.isdir(ROOT + "/.godot/imported")):
            if packs:
                f = subprocess.run([sys.executable, ROOT + "/tools/fetch_assets.py"], stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
                if f.returncode:
                    print("✗ tools/fetch_assets.py failed:\n" + f.stdout.decode()[-2000:])
                    return 1
            import_project(ROOT, log_dir, "the project")
            key = tree_key()
            with open(stamp, "w") as f:
                f.write(key)
    # CI's checkout is nobody's to edit, so it runs in place
    tree = ROOT
    if not GHA or o["ref"] or not o["packs"]:
        tree = os.path.join(here, "tree")
        snapshot(tree, packs, o["ref"])
        if o["ref"] or not packs:
            import_project(tree, log_dir, o["ref"] or "the tree without the packs")
    if not os.environ.get("LOG_DIR"):
        link = os.path.join(build, "test-logs")
        if os.path.isdir(link) and not os.path.islink(link):
            shutil.rmtree(link)
        tmp = link + ".%d" % os.getpid()
        os.symlink(os.path.relpath(log_dir, build), tmp)
        os.replace(tmp, link)

    jobs = with_seeds(choose(o, tree, timings), o)
    if not jobs:
        print("test.py: no job matches")
        return 2
    jobs.sort(key=lambda j: -timings.get(j.name.split("@")[0], 20))
    todo = jobs
    if not (o["force"] or soak or o["coverage"] or o["record"]):
        todo = [j for j in jobs if passed.get(j.name) != j.args]
    n = min(o["j"] or slots.count(), slots.count())
    print("%s: %d jobs%s, %d at a time, seed %d%s%s" % (
        o["suite"], len(todo), " (+ %d that already passed on these files; --force reruns them)" % (len(jobs) - len(todo))
        if len(todo) < len(jobs) else "", n, o["seed"], ", " + o["ref"] if o["ref"] else "", "" if packs else ", no asset packs"), flush=True)

    many = len(todo) > n   # leave the last slot to those who run one thing
    lock = threading.Lock()
    results, stop, seen_funcs = {}, threading.Event(), {}

    def one(j):
        if stop.is_set():
            return
        kw = {}
        if o["coverage"] and j.name != "scripts":
            import profile_godot
            kw["listener"] = profile_godot.Functions()
        r = godot.run(j.name, j.args, j.limit * (2 if soak or o["coverage"] else 1), j.expect, log_dir=log_dir, cwd=tree,
                      repeatable=not soak, cache=not soak, suite=many, **kw)
        if j.name.startswith("replay") and not soak and not kw:
            r = replay(r, godot.run(j.name + "-uncached", j.args, j.limit, j.expect, log_dir=log_dir, cwd=tree,
                                    repeatable=True, cache=False, suite=many))
        with lock:
            results[j.name] = r
            if kw:
                seen_funcs[j.name] = kw["listener"].names
            print("  %s %-28s %5.0fs%s" % ("✓" if r.ok else "✗", j.name, r.secs,
                                           "" if r.ok else "  " + r.errors[0][:150]), flush=True)
            if not r.ok and o["x"]:
                stop.set()

    with concurrent.futures.ThreadPoolExecutor(n) as pool:
        try:
            for f in [pool.submit(one, j) for j in todo]:
                f.result()
        except KeyboardInterrupt:
            stop.set()
            os._exit(130)
    if tree != ROOT:
        shutil.rmtree(tree, ignore_errors=True)

    # remember what passed
    if not soak and not GHA:
        done = load(store, {})
        done.update({j.name: j.args for j in todo if j.name in results and results[j.name].ok})
        os.makedirs(os.path.dirname(store), exist_ok=True)
        with open(store + ".%d" % os.getpid(), "w") as f:
            json.dump(done, f)
        os.replace(store + ".%d" % os.getpid(), store)

    failed = [j for j in todo if j.name in results and not results[j.name].ok]
    for j in failed:
        r = results[j.name]
        print("\n%s── %s ── %s" % ("::group::" if GHA else "", j.name, os.path.relpath(r.log)))
        for e in r.errors[:25]:
            print("    " + e)
        with open(r.log, errors="replace") as f:
            for line in [x for x in f if x.startswith(("STUCK", "STALL"))][:8]:
                print("    " + line.rstrip())
        print("    again: tools/test.sh --only='^%s$'%s%s%s" % (
            j.name.split("@")[0], " --seed=%d" % j.seed if j.seed not in (None, 1) else "", " --no-packs" if not packs else "",
            " soak" if soak else ""))
        if GHA:
            print("::endgroup::")
            for e in r.errors[:5]:
                print("::error title=%s::%s" % (j.name, e))
    if o["repeat"] > 1:
        print()
        for name in sorted({j.name.split("@")[0] for j in todo}):
            of = [j for j in todo if j.name.split("@")[0] == name and j.name in results]
            bad = [str(j.seed) for j in of if not results[j.name].ok]
            print("  %-28s %d/%d failed%s" % (name, len(bad), len(of), " (seeds %s)" % ", ".join(bad) if bad else ""))
    if o["record"]:
        timings.update({k: round(r.cpu, 1) for k, r in results.items() if r.ok and "@" not in k})
        with open(TIMINGS, "w") as f:
            json.dump(timings, f, indent=0, sort_keys=True)
            f.write("\n")
    if o["coverage"]:
        write_coverage(seen_funcs)

    cpu = sum(r.cpu for r in results.values())
    skipped = len(todo) - len(results)
    # how long this run stood still in all, had its jobs waited together
    waited = sum(r.waited for r in results.values()) / max(1, min(n, len(results)))
    line = "%s: %d jobs in %.0fs%s, %.0fs of CPU (logs: %s)" % (
        "FAILED %s" % " ".join(j.name for j in failed) if failed else "ALL PASSED", len(results), time.time() - began,
        " (about %.0fs of it waiting for other runs)" % waited if waited >= 5 else "", cpu,
        os.path.relpath(log_dir))
    print("\n" + line + (" — %d not run" % skipped if skipped else ""))
    step = os.environ.get("GITHUB_STEP_SUMMARY")
    if step:
        with open(step, "a") as f:
            f.write("- %s %s\n" % ("❌" if failed else "✅", line))
            for r in sorted(results.values(), key=lambda r: -r.secs)[:8]:
                f.write("  - %s %.0fs\n" % (r.name, r.secs))
    return 1 if failed or skipped else 0


# ----------------------------------------------------------------- coverage

def write_coverage(seen):
    """tests/coverage.json: each function of scripts/ and the jobs that ran it,
    as a hex bit mask over "jobs". Functions, not lines: it is what the script
    profiler reports."""
    old = load(COVERAGE, {"jobs": [], "functions": {}})
    jobs = sorted(set(old["jobs"]) | set(seen))
    table = {}
    for k, m in old["functions"].items():
        had = [old["jobs"][i] for i in range(len(old["jobs"])) if int(m, 16) >> i & 1]
        table[k] = {n for n in had if n not in seen}
    for job, names in seen.items():
        for path, _line, func in names:
            if path.startswith("scripts/"):
                table.setdefault("%s::%s" % (path, func), set()).add(job)
    per_file, missing = {}, []
    alive = set()
    for d, _, fs in os.walk(ROOT + "/scripts"):
        for f in fs:
            if f.endswith(".gd"):
                path = os.path.relpath(os.path.join(d, f), ROOT)
                own = functions(read(os.path.join(ROOT, path)))
                for name, a, b in own:
                    k = "%s::%s" % (path, name)
                    alive.add(k)
                    hit = bool(table.get(k))
                    row = per_file.setdefault(path, [0, 0])
                    row[0] += hit
                    row[1] += 1
                    if not hit:
                        missing.append((b - a + 1, "%s:%d %s" % (path, a, name)))
    index = {n: i for i, n in enumerate(jobs)}
    with open(COVERAGE, "w") as f:
        json.dump({"jobs": jobs, "functions": {k: "%x" % sum(1 << index[n] for n in v)
                                                for k, v in sorted(table.items()) if v and k in alive}}, f, indent=0)
        f.write("\n")
    hit, total = sum(r[0] for r in per_file.values()), sum(r[1] for r in per_file.values())
    print("\nFunctions run by some job: %d of %d (%.0f%%)" % (hit, total, 100.0 * hit / max(total, 1)))
    for path, (h, t) in sorted(per_file.items(), key=lambda kv: kv[1][0] - kv[1][1])[:25]:
        if h < t:
            print("  %3.0f%%  %3d not run  %s" % (100.0 * h / t, t - h, path))
    print("Longest functions nothing runs:")
    for lines, what in sorted(missing, reverse=True)[:40]:
        print("  %4d lines  %s" % (lines, what))


if __name__ == "__main__":
    sys.exit(main())
