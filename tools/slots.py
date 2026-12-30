#!/usr/bin/env python3
"""The machine's headless Godot slots, shared by every worktree and thread.

    tools/slots.py          who holds the slots now

One run keeps about one core busy. Each test run used to choose its own number
of parallel jobs from the load at that moment, so runs that started together
each took the whole machine. Now tools/godot.py takes a slot for every headless
run and waits when there is none.

The lock is held by Godot itself, so it goes when Godot does, however that ends
and whatever happened to the script that started it. Processes queue, and one
has a single place in the queue however many jobs it still has to start: a short
run gets its turn in the middle of a full suite. A suite can still fill every
slot with games of a minute or more, so there is one slot more that suites
can't take: a probe or a single test starts at once.

Pictures and timing runs have locks of their own (tools/gpu.py).

Env: HAILO_SLOTS (how many; every process must agree, so change the default
     here rather than setting it for one run), HAILO_SLOTS_LOCK (path prefix).
"""
import contextlib
import fcntl
import os
import sys
import threading
import time

POLL = 0.02   # only the head of the queue polls
_queue = threading.Lock()   # this process's one place in the queue
_told = False


def count():
    """Two thirds of the cores. On the 12-core M4 Pro 24 equal games took 77 s
    four at a time, 52 s six, 45 s eight, 47 s ten and 44 s twelve: past eight
    they only cost more CPU, and the desktop and a render need the rest.
    All of the cores in CI, where nothing else runs."""
    n = os.environ.get("HAILO_SLOTS")
    if n:
        return max(1, int(n))
    cores = os.cpu_count() or 4
    return cores if os.environ.get("GITHUB_ACTIONS") else max(2, cores * 2 // 3)


def prefix():
    return os.environ.get("HAILO_SLOTS_LOCK") or "/tmp/hailo-godot-%d" % os.getuid()


def _open(path):
    return open(path, "a+")


def _try(path):
    """The slot's file, locked, or None. A file that was deleted while we
    opened it (a /tmp cleaner) locks nothing: someone else makes a new one."""
    f = _open(path)
    try:
        fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if os.path.samestat(os.fstat(f.fileno()), os.stat(path)):
            return f
    except (BlockingIOError, FileNotFoundError):
        pass
    f.close()
    return None


@contextlib.contextmanager
def acquire(label="", suite=False):
    """Wait for a slot. Yields the file descriptors to pass to Godot, which
    keeps the slot until it ends. suite: one of more jobs than there are slots."""
    n, base = count(), prefix()
    mine = range(n) if suite else [n, *range(n)]
    slot, waited = None, False
    with _queue:
        with _open(base + (".suites" if suite else ".queue")) as queue:
            try:
                fcntl.flock(queue, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                waited = _tell(n)
                fcntl.flock(queue, fcntl.LOCK_EX)
            while slot is None:
                slot = next(filter(None, (_try("%s.%d" % (base, i)) for i in mine)), None)
                if slot is None:
                    waited = _tell(n)
                    time.sleep(POLL)
        if waited:
            time.sleep(0.01)   # let the next process in the queue in before our own next job
    with slot:
        slot.truncate(0)
        slot.write("%d\t%s\t%s\n" % (time.time(), label, os.getcwd()))
        slot.flush()
        yield [slot.fileno()]


def _tell(n):
    global _told
    if not _told:
        _told = True
        print("Waiting for a Godot slot (all %d in use; tools/slots.py lists them)" % n, file=sys.stderr, flush=True)
    return True


def holders():
    """[(slot, seconds held, label, directory)]"""
    out = []
    for i in range(count() + 1):
        try:
            with open("%s.%d" % (prefix(), i)) as f:
                try:
                    fcntl.flock(f, fcntl.LOCK_SH | fcntl.LOCK_NB)
                except BlockingIOError:
                    since, label, cwd = (f.read().rstrip("\n").split("\t") + ["", ""])[:3]
                    out.append((i, time.time() - float(since or time.time()), label, cwd))
        except FileNotFoundError:
            pass
    return out


def main():
    if len(sys.argv) > 1:
        print(__doc__)
        return 0 if sys.argv[1] in ("-h", "--help") else 2
    held = holders()
    print("%d of %d Godot slots in use, and the one suites can't take is %s" % (
        sum(h[0] < count() for h in held), count(), "taken" if held and held[-1][0] == count() else "free"))
    for i, secs, label, cwd in held:
        print("  %2d  %5.0fs  %-28s %s" % (i, secs, label, cwd))
    return 0


if __name__ == "__main__":
    sys.exit(main())
