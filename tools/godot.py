#!/usr/bin/env python3
"""Run Godot once, keep its log, and fail on anything that looks broken.

Godot exits 0 even when a script throws, a shader fails to compile or a
resource is missing, and hangs forever on a parse error in a script it loads
at startup. So a run here also fails on an error line in its log, on an enemy
that got stuck, a stalled wave or a FAIL line, on a timeout, or when an
expected line never shows up; and it is stopped as soon as a script fails to
parse instead of at the timeout.

    tools/godot.py [--name=N] [--timeout=SECS] [--expect=REGEX]... [options] -- <godot args>
    tools/godot.py --name=x --expect='AUTOTEST DONE' -- --headless --fixed-fps 60 \\
        --audio-driver Dummy -- --autotest --godmode --zone=hulk --seed=7 --seconds=300

  --name=N          log name (default godot): $LOG_DIR/N.log, default build/ci-logs
  --timeout=SECS    wall-clock limit (default 600)
  --expect=REGEX    a line that must appear (repeatable)
  --home=DIR        HOME for the run (default: the caller's if it isn't your
                    login one, else a throwaway one, so your settings, scores
                    and saved run are never read or written)
  --repeatable      one worker thread and synchronous navigation maps. With
                    --fixed-fps and --seed=N the game is then a pure function of
                    the code and the seed: compare the sim= numbers of two runs.
                    It is also about 40% less CPU than the engine's default.
                    On by default for --headless --fixed-fps runs.
  --engine-threads  the engine's own threading, as players get it
  --no-cache        build terrain and navmeshes from scratch (scripts/build_cache.gd)
  --quiet           print the verdict, not the log

A headless run first takes one of the machine's Godot slots (tools/slots.py),
any other one of the picture slots (tools/gpu.py). Waiting for it doesn't count
towards --timeout.

Env: GODOT (binary; default: godot on PATH, then /Applications/Godot.app),
     LOG_DIR, HAILO_CACHE (default ~/.cache/verdant-hold).
Exit: 0 passed, 1 failed, 2 bad usage. tools/test.py runs every suite through run().
"""
import os
import pwd
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

import gpu
import slots

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MAC_APP = "/Applications/Godot.app/Contents/MacOS/Godot"
APP_NAME = "Verdant Hold"  # config/name in project.godot: the user dir's name
# Terrain and navmeshes (scripts/build_cache.gd) and the jobs that already passed
# (tools/test.py). Every entry is named by a hash of what went into it, so all
# worktrees share one, and a fresh one starts warm.
CACHE = os.environ.get("HAILO_CACHE") or os.path.join(pwd.getpwuid(os.getuid()).pw_dir, ".cache/verdant-hold")

# Known engine noise that isn't a bug in this project. Keep it short and specific.
ALLOWED = ('Parameter "m" is null',)
# Lines that mean something went wrong. Navmesh edge errors are a WARNING, but
# every level syncs without them since the bulwark map takes its merge cell
# scale from the project settings (arena._bake_nav()), so one now means a
# broken navigation map setup.
BAD = re.compile(
    r"^(SCRIPT |SHADER |USER )?ERROR:|Program crashed|Parse Error"
    r"|^WARNING: Navigation (region|map) synchronization had [0-9]+ edge error")
# After one of these the run can't pass and may never end.
FATAL = re.compile(r"Parse Error|Failed to load script|handle_crash: Program crashed")
FATAL_GRACE = 3.0  # seconds to let the rest of the message out
DONE = re.compile(r"^AUTOTEST DONE:.* stuck=(\d+) stalls=(\d+)")

# project.godot reads user://override.cfg, which only these runs have.
REPEATABLE = """[threading]
worker_pool/max_threads=1
[navigation]
world/map_use_async_iterations=false
world/region_use_async_iterations=false
avoidance/thread_model/avoidance_use_multiple_threads=false
"""


def find_godot():
    g = os.environ.get("GODOT") or shutil.which("godot") or (MAC_APP if os.path.exists(MAC_APP) else "")
    if not g:
        sys.exit("no Godot found; set GODOT=/path/to/godot")
    return g


def user_dir(home):
    if sys.platform == "darwin":
        return os.path.join(home, "Library/Application Support/Godot/app_userdata", APP_NAME)
    return os.path.join(home, ".local/share/godot/app_userdata", APP_NAME)


def login_home():
    return pwd.getpwuid(os.getuid()).pw_dir


def default_home(args):
    """None (a throwaway one), unless the caller set HOME for this run, or the
    run is an export, which finds its templates in the real one."""
    home = os.environ.get("HOME") or login_home()
    if os.path.realpath(home) != os.path.realpath(login_home()) or any(a.startswith("--export") for a in args):
        return home
    return None


def is_repeatable(args):
    return "--headless" in args and "--fixed-fps" in args


def prune_cache(days=14):
    old = time.time() - days * 86400
    for d, _, files in os.walk(CACHE):
        for f in files:
            path = os.path.join(d, f)
            try:
                if os.path.getmtime(path) < old:
                    os.remove(path)
            except OSError:
                pass   # another run got there first


class Result:
    def __init__(self, name, log):
        self.name = name
        self.log = log
        self.errors = []
        self.secs = 0.0
        self.waited = 0.0   # for a slot, before it started
        self.cpu = 0.0
        self.instructions = 0
        self.passes = 0
        self.seed = None
        self.summary = ""

    @property
    def ok(self):
        return not self.errors


def run(name, args, timeout=600, expects=(), log_dir=None, home=None, repeatable=None,
        cache=True, cwd=ROOT, echo=False, env=None, listener=None, count=False, suite=False):
    """One Godot run with the pass/fail rules above. Returns a Result.
    listener: a debugger to attach (tools/profile_godot.py).
    count: count CPU instructions as well (macOS).
    suite: one of many jobs, see tools/slots.py."""
    for a in args:
        if re.search(r"\s--?\w", a):
            sys.exit("godot.py: one argument holds several flags: %r (zsh doesn't split $VAR; use an array or ${=VAR})" % a)
    log_dir = log_dir or os.environ.get("LOG_DIR") or os.path.join(ROOT, "build/ci-logs")
    os.makedirs(log_dir, exist_ok=True)
    build = os.path.join(cwd, "build")
    if os.path.isdir(build):
        open(os.path.join(build, ".gdignore"), "a").close()  # keep Godot's import out of it
    res = Result(name, os.path.join(log_dir, name + ".log"))
    if repeatable is None:
        repeatable = is_repeatable(args)

    e = dict(os.environ)
    e.update(env or {})
    temp_home = None
    if home is None:
        home = default_home(args)
    if home is None:
        home = temp_home = tempfile.mkdtemp(prefix="hailo-home.")
    udir = user_dir(home)
    os.makedirs(udir, exist_ok=True)
    e["HOME"] = home
    e["XDG_DATA_HOME"] = os.path.join(home, ".local/share")
    override = os.path.join(udir, "override.cfg")
    if os.path.realpath(home) == os.path.realpath(login_home()):
        pass  # your own user dir: never change how your game runs
    elif repeatable:
        with open(override, "w") as f:
            f.write(REPEATABLE)
    elif os.path.exists(override):
        os.remove(override)
    if cache:
        e.setdefault("HAILO_BUILD_CACHE", os.path.join(CACHE, "build"))
    else:
        e.pop("HAILO_BUILD_CACHE", None)

    count = count and sys.platform == "darwin"
    cmd = (["/usr/bin/time", "-l"] if count else []) + [find_godot()] + (listener.args if listener else []) + list(args)
    stopped = []  # why we killed it
    ended = []
    bad = {}
    last_bad = ""
    fails = []
    seen = [False] * len(expects)
    want = [re.compile(x) for x in expects]
    engine = args[:args.index("--")] if "--" in args else args
    asked = time.time()
    with (slots.acquire(name, suite) if "--headless" in engine else gpu.acquire()) as leases:
        t0 = time.time()
        res.waited = t0 - asked
        p = subprocess.Popen(cmd, cwd=cwd, env=e, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             stdin=subprocess.DEVNULL, start_new_session=True, pass_fds=leases)
    if listener:
        listener.start()

    def stop(why):
        if not ended and not stopped:
            stopped.append(why)
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass

    timers = [threading.Timer(timeout, stop, ["timed out after %ds" % timeout])]
    timers[0].start()
    try:
        with open(res.log, "w") as log:
            head = "$ %s\n" % " ".join(cmd)
            log.write(head)
            if echo:
                sys.stdout.write(head)
            for raw in p.stdout:
                line = raw.decode("utf-8", "replace")
                log.write(line)
                log.flush()
                if echo:
                    sys.stdout.write(line)
                    sys.stdout.flush()
                line = line.rstrip("\n")
                # the line after an error says where: keep the two together
                if last_bad and line.startswith("   ") and " at: " in line:
                    where = re.search(r"(?:res://|/)[^)]*\.gd:\d+", line)
                    if where:
                        bad[last_bad] -= 1
                        full = "%s (%s)" % (last_bad, where.group(0))
                        bad[full] = bad.get(full, 0) + 1
                last_bad = ""
                if BAD.search(line) and not any(a in line for a in ALLOWED):
                    bad[line] = bad.get(line, 0) + 1
                    last_bad = line
                if line.startswith("FAIL "):
                    fails.append(line)
                elif line.startswith("PASS "):
                    res.passes += 1
                elif line.startswith("SEED "):
                    res.seed = int(line.split()[1])
                elif count and line.endswith("  instructions retired"):
                    res.instructions = int(line.split()[0])
                m = DONE.match(line)
                if m and (m.group(1) != "0" or m.group(2) != "0"):
                    fails.append("%s stuck enemies, %s stalled waves (see the STUCK / STALL lines)" % m.groups())
                for i, w in enumerate(want):
                    seen[i] = seen[i] or bool(w.search(line))
                if FATAL.search(line) and len(timers) == 1:
                    timers.append(threading.Timer(FATAL_GRACE, stop, ["stopped early: a script failed to load"]))
                    timers[1].start()
        _, status, usage = os.wait4(p.pid, 0)  # for its CPU time
        ended.append(True)
        if listener:
            listener.close()
        code = -os.WTERMSIG(status) if os.WIFSIGNALED(status) else os.WEXITSTATUS(status)
        p.returncode = code
        res.cpu = usage.ru_utime + usage.ru_stime
    except BaseException:
        stop("interrupted")
        raise
    finally:
        for t in timers:
            t.cancel()
        p.stdout.close()
        if temp_home:
            shutil.rmtree(temp_home, ignore_errors=True)
    res.secs = time.time() - t0

    if stopped:
        res.errors.append(stopped[0])
    elif code < 0:
        res.errors.append("Godot was killed by signal %d (%s)" % (-code, signal.Signals(-code).name))
    elif code:
        res.errors.append("Godot exited with code %d" % code)
    for line, n in sorted((kv for kv in bad.items() if kv[1]), key=lambda kv: -kv[1])[:20]:
        res.errors.append("%s%s" % ("%dx " % n if n > 1 else "", line))
    res.errors += fails
    for i, w in enumerate(expects):
        if not seen[i]:
            res.errors.append("expected output matching /%s/ never appeared" % w)
    res.summary = "%s: %s in %.0fs%s%s" % (name, "ok" if res.ok else "FAILED", res.secs,
                                           " after %.0fs waiting for a slot" % res.waited if res.waited >= 1 else "",
                                           ", %d checks passed" % res.passes if res.passes else "")
    return res


def main(argv):
    name, timeout, expects, home = "godot", 600.0, [], None
    repeatable, cache, echo = None, True, True
    while argv:
        a = argv.pop(0)
        key, _, val = a.partition("=")
        if a == "--":
            break
        if key == "--name":
            name = val
        elif key == "--timeout":
            timeout = float(val)
        elif key == "--expect":
            expects.append(val)
        elif key == "--home":
            home = os.path.abspath(val)
        elif a == "--repeatable":
            repeatable = True
        elif a == "--engine-threads":
            repeatable = False
        elif a == "--no-cache":
            cache = False
        elif a == "--quiet":
            echo = False
        elif a in ("-h", "--help"):
            print(__doc__)
            return 0
        else:
            print("godot.py: unknown option %s (put Godot's args after --)" % a, file=sys.stderr)
            return 2
    if not argv:
        print("godot.py: nothing to run (put Godot's args after --)", file=sys.stderr)
        return 2
    gha = bool(os.environ.get("GITHUB_ACTIONS"))
    if gha:
        print("::group::%s" % name, flush=True)
    r = run(name, argv, timeout, expects, home=home, repeatable=repeatable, cache=cache,
            cwd=os.getcwd(), echo=echo)
    if gha:
        print("::endgroup::")
    for e in r.errors:
        print("::error title=%s::%s" % (name, e) if gha else "FAIL [%s] %s" % (name, e))
    print("%s (log: %s)" % (r.summary, os.path.relpath(r.log)))
    step = os.environ.get("GITHUB_STEP_SUMMARY")
    if step:
        with open(step, "a") as f:
            f.write("- %s %s\n" % ("✅" if r.ok else "❌", r.summary))
    return 0 if r.ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
