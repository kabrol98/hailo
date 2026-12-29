#!/usr/bin/env python3
"""Tests of tools/godot.py and tools/test.py, with a stand-in for Godot (2 s).

A runner that calls a broken run green is worse than none, so every way a run
can go wrong is played through here once."""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import subprocess
import stat
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import gpu  # noqa: E402
import godot  # noqa: E402
import test as suites  # noqa: E402

FAKE = """#!/bin/sh
# prints its last argument, then does what the one before says
for last; do :; done
printf '%b' "$last"
case "$1" in
  hang) sleep 60 ;;
  crash) kill -SEGV $$ ;;
  fail) exit 3 ;;
  home) echo "$HOME"; find "$HOME" -name override.cfg -exec cat {} + ;;
esac
"""


class Runner(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        env = patch.dict(os.environ, BENCH_GPU_LOCK=os.path.join(self.dir.name, "gpu"))
        env.start()
        self.addCleanup(env.stop)
        fake = os.path.join(self.dir.name, "godot")
        with open(fake, "w") as f:
            f.write(FAKE)
        os.chmod(fake, os.stat(fake).st_mode | stat.S_IXUSR)
        before = os.environ.get("GODOT")
        os.environ["GODOT"] = fake
        self.addCleanup(lambda: os.environ.pop("GODOT") if before is None else os.environ.update(GODOT=before))

    def go(self, what, out, **kw):
        return godot.run("t", [what, out], kw.pop("timeout", 20), kw.pop("expects", ()), log_dir=self.dir.name, **kw)

    def test_a_clean_run_passes(self):
        r = self.go("ok", "PASS a\\nPASS b\\nX DONE: 0 failure(s)\\n", expects=["X DONE: 0 failure"])
        self.assertTrue(r.ok, r.errors)
        self.assertEqual(r.passes, 2)

    def test_what_fails_a_run(self):
        for out in ("SCRIPT ERROR: Invalid call\\n", "ERROR: x\\n", "SHADER ERROR: x\\n", "USER ERROR: x\\n", "FAIL  a check\\n",
                    "WARNING: Navigation map synchronization had 3 edge error(s)\\n",
                    "AUTOTEST DONE: wave=1 kills=3 score=1 alive=true nodes=9 stuck=1 stalls=0\\n",
                    "AUTOTEST DONE: wave=1 kills=3 score=1 alive=true nodes=9 stuck=0 stalls=2\\n"):
            self.assertFalse(self.go("ok", out).ok, out)

    def test_known_noise_passes(self):
        self.assertTrue(self.go("ok", 'ERROR: Parameter "m" is null.\\nWARNING: x\\n').ok)

    def test_a_missing_line_fails(self):
        self.assertFalse(self.go("ok", "nearly\\n", expects=["X DONE"]).ok)

    def test_exit_codes_and_crashes(self):
        self.assertIn("code 3", self.go("fail", "")  .errors[0])
        self.assertIn("SIGSEGV", self.go("crash", "").errors[0])

    def test_a_hang_ends_at_the_limit(self):
        t = time.time()
        r = self.go("hang", "", timeout=1)
        self.assertIn("timed out", r.errors[0])
        self.assertLess(time.time() - t, 20)

    def test_a_parse_error_ends_a_hang_early(self):
        t = time.time()
        r = self.go("hang", "SCRIPT ERROR: Parse Error: oh no\\n   at: GDScript::reload (res://a.gd:7)\\n", timeout=55)
        self.assertFalse(r.ok)
        self.assertIn("res://a.gd:7", " ".join(r.errors))
        self.assertLess(time.time() - t, 30)

    def test_flags_stuck_together_are_refused(self):
        with self.assertRaises(SystemExit):
            godot.run("t", ["--headless -- --autotest"], log_dir=self.dir.name)

    def test_a_run_has_a_home_of_its_own(self):
        for repeatable in (True, False):
            r = self.go("home", "", repeatable=repeatable)
            with open(r.log) as f:
                text = f.read()
            self.assertNotIn(godot.login_home() + "\n", text)
            self.assertEqual("max_threads=1" in text, repeatable)

    def test_your_own_user_dir_is_never_changed(self):
        override = os.path.join(godot.user_dir(godot.login_home()), "override.cfg")
        had = os.path.exists(override)
        self.go("ok", "", home=godot.login_home(), repeatable=True)
        self.assertEqual(os.path.exists(override), had)


class GPU(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.lock = Path(folder.name) / "gpu"
        env = patch.dict(os.environ, BENCH_GPU_LOCK=str(self.lock))
        env.start()
        self.addCleanup(env.stop)

    def blocked(self, timing=False):
        with self.assertRaises(TimeoutError), gpu.acquire(timing, timeout=0):
            self.fail("unexpected GPU admission")

    def test_picture_capacity_and_exclusion(self):
        with gpu.acquire(), gpu.acquire(), gpu.acquire():
            self.blocked()
            self.blocked(timing=True)
        with gpu.acquire(timing=True, timeout=5):
            self.blocked()
            self.blocked(timing=True)

    def test_waiting_bench_stops_new_readers(self):
        waiting = threading.Event()
        join = gpu.join

        def observed(lock, timing):
            if timing:
                waiting.set()  # timing owns the gate
            return join(lock, timing)

        def bench():
            with gpu.acquire(timing=True, timeout=5):
                self.blocked()

        with patch.object(gpu, "join", observed), ThreadPoolExecutor(1) as pool:
            with gpu.acquire():
                future = pool.submit(bench)
                self.assertTrue(waiting.wait(5))
                self.blocked()
                self.assertFalse(future.done())
            future.result()

    def test_legacy_and_dead_owner(self):
        self.lock.mkdir()
        pid = self.lock / "pid"
        pid.write_text(str(os.getpid()))
        self.blocked()
        self.blocked(timing=True)
        pid.write_text("99999999")
        with gpu.acquire(timeout=5):
            self.assertTrue(self.lock.is_dir())

    def test_render_outlives_launcher(self):
        with gpu.acquire() as fds:
            child = subprocess.Popen([sys.executable, "-c", "input()"], stdin=subprocess.PIPE, pass_fds=fds)
        try:
            with gpu.acquire(), gpu.acquire():
                self.blocked()
                self.blocked(timing=True)
        finally:
            child.communicate(b"done\n")
        with gpu.acquire(timing=True, timeout=5):
            self.assertTrue(self.lock.is_dir())


class Suites(unittest.TestCase):
    def test_shards_cover_every_job_once(self):
        jobs = suites.suite_jobs(suites.ROOT)
        timings = suites.load(suites.TIMINGS, {})
        parts = [[j.name for j in suites.balanced(jobs, timings, i, 4)] for i in range(1, 5)]
        self.assertEqual(sorted(sum(parts, [])), sorted(j.name for j in jobs))
        cost = [sum(timings.get(n, 20) for n in p) for p in parts]
        self.assertLess(max(cost), 1.5 * min(cost))

    def test_job_names_are_unique_and_tests_exist(self):
        jobs = suites.suite_jobs(suites.ROOT)
        self.assertEqual(len({j.name for j in jobs}), len(jobs))
        used = {a[7:] for j in jobs for a in j.args if a.startswith("--test=")}
        have = {f[:-3] for f in os.listdir(suites.ROOT + "/tests") if f.endswith(".gd")}
        self.assertEqual(used - have, set())
        # a new test script has to be put in the suite (or named here)
        self.assertEqual(have - used, {"views", "probe", "arsenal_dummy"})

    def test_functions(self):
        text = "var a := 1\nfunc f():\n\tpass\n\n\tpass\n\nstatic func g(x) -> int:\n\treturn 1\n"
        self.assertEqual(suites.functions(text), [["f", 2, 5], ["g", 7, 8]])


if __name__ == "__main__":
    unittest.main()
