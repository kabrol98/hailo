#!/usr/bin/env python3
"""Machine-wide render leases. The file descriptors live as long as Godot.

A timing job holds the admission gate while pictures drain. Each picture takes
one of three slots. A separate process owns the old mkdir lock for the whole
group, so even killing the first picture can't let an old bench run early.
"""
import argparse
import contextlib
import fcntl
import os
from pathlib import Path
import subprocess
import sys
import threading
import time


def attempt(file, mode=fcntl.LOCK_EX):
    try:
        fcntl.flock(file, mode | fcntl.LOCK_NB)
        return True
    except BlockingIOError:
        return False


def legacy_owner(lock):
    # The creator already holds a lease. Poll instead of queuing a writer
    # that could keep subsequent shared leases from joining us.
    with (lock / "leases").open() as leases:
        while not attempt(leases):
            time.sleep(0.1)
        for name in ("leases", "owner", "pid"):
            (lock / name).unlink()
        lock.rmdir()


def stale(lock):
    try:
        pid = int((lock / "pid").read_text())
        os.kill(pid, 0)
    except ProcessLookupError:
        return True
    except (ValueError, FileNotFoundError):
        return lock.exists() and time.time() - lock.stat().st_mtime > 30
    except PermissionError:
        pass
    return False


def join(lock, timing):
    try:
        lock.mkdir(mode=0o700)
    except FileExistsError:
        try:
            if stale(lock):
                # Don't reclaim a live group if just its helper died.
                with contextlib.ExitStack() as stack:
                    if (lock / "leases").exists():
                        leases = stack.enter_context((lock / "leases").open())
                        if not attempt(leases):
                            return None
                    for name in ("leases", "owner", "pid"):
                        (lock / name).unlink(missing_ok=True)
                    lock.rmdir()
            elif not timing and (lock / "owner").read_text().strip() == "hailo pictures":
                file = (lock / "leases").open()
                if attempt(file, fcntl.LOCK_SH) and os.path.samestat(os.fstat(file.fileno()), (lock / "leases").stat()):
                    return file
                file.close()
        except FileNotFoundError:
            pass  # the last picture finished
        return None

    file = (lock / "leases").open("x+")
    fcntl.flock(file, fcntl.LOCK_EX if timing else fcntl.LOCK_SH)
    child = subprocess.Popen([sys.executable, __file__, "owner", str(lock)],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, start_new_session=True)
    threading.Thread(target=child.wait, daemon=True).start()
    (lock / "pid").write_text(f"{child.pid}\n")
    (lock / "owner").write_text("hailo timing\n" if timing else "hailo pictures\n")
    return file


@contextlib.contextmanager
def acquire(timing=False, timeout=900):
    lock = Path(os.environ.get("BENCH_GPU_LOCK", "/tmp/hailo-gpu.lock")).absolute()
    start = time.monotonic()
    announced = False

    def wait():
        nonlocal announced
        elapsed = time.monotonic() - start
        if elapsed >= timeout:
            raise TimeoutError(f"GPU lock {lock} busy after {timeout}s")
        if not announced:
            print(f"Waiting for GPU ({lock})", file=sys.stderr, flush=True)
            announced = True
        time.sleep(0.1)

    with contextlib.ExitStack() as stack:
        with open(f"{lock}.gate", "a") as gate:
            while not attempt(gate):
                wait()
            fds = []
            if not timing:
                slots = [stack.enter_context(open(f"{lock}.{i}", "a")) for i in range(3)]
                while True:
                    slot = next((s for s in slots if attempt(s)), None)
                    if slot is not None:
                        fds.append(slot.fileno())
                        break
                    wait()
            while True:
                lease = join(lock, timing)
                if lease is not None:
                    stack.enter_context(lease)
                    break
                wait()
        if announced:
            print(f"GPU wait {time.monotonic()-start:.1f}s", file=sys.stderr)
        yield [lease.fileno(), *fds]


def main():
    if sys.argv[1:2] == ["owner"]:
        legacy_owner(Path(sys.argv[2]))
        return
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--wait", type=float, default=900)
    parser.add_argument("mode", choices=["picture", "timing"])
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if not args.command:
        parser.error("expected a command")
    with acquire(timing=args.mode == "timing", timeout=args.wait) as fds:
        for fd in fds:
            os.set_inheritable(fd, True)
        os.execvp(args.command[0], args.command)


if __name__ == "__main__":
    main()
