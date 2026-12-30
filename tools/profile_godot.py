#!/usr/bin/env python3
"""GDScript profile of a headless run: which functions the time goes to.

Godot's own `--profiling` prints one sampled frame a second. This plays the
editor's side of the remote debugger instead, so it gets the script profiler's
numbers for every frame, and adds them up.

Usage:
  tools/profile_godot.py [--top=N] [--from=SECS] [--json=FILE] [--timeout=SECS] [--native] -- <game args>

  --top=N      functions to print (default 40)
  --from=SECS  leave out everything before this much game time (default 2, so
               the level build doesn't drown out the frames; 0 to keep it)
  --native     charge calls into the engine (physics queries, navigation, ...)
               to their own rows instead of to the script that made them

Examples:
  tools/profile_godot.py -- --autotest --godmode --zone=jungle --seconds=300
  tools/profile_godot.py --from=0 -- --autotest --godmode --level=city --seconds=1     # the level build

Runs headless at --fixed-fps 60 with a HOME of its own. The profiler slows
scripts down by a third or so, more for small functions called often: use the
numbers to find what to change, and tools/simspeed.py to measure the change.
"""
import collections
import json
import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

import slots

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT") or "/Applications/Godot.app/Contents/MacOS/Godot"

NIL, BOOL, INT, FLOAT, STRING, STRING_NAME, DICT, ARRAY = 0, 1, 2, 3, 4, 21, 27, 28


def decode(buf, at=0):
    """One Variant of the few types the messages here use. -> (value, next offset)"""
    head = struct.unpack_from("<I", buf, at)[0]
    kind, wide = head & 0xFF, head & 0x10000
    at += 4
    if kind == NIL:
        return None, at
    if kind == BOOL:
        return bool(struct.unpack_from("<I", buf, at)[0]), at + 4
    if kind == INT:
        return struct.unpack_from("<q" if wide else "<i", buf, at)[0], at + (8 if wide else 4)
    if kind == FLOAT:
        return struct.unpack_from("<d" if wide else "<f", buf, at)[0], at + (8 if wide else 4)
    if kind in (STRING, STRING_NAME):
        n = struct.unpack_from("<I", buf, at)[0]
        at += 4
        return buf[at:at + n].decode("utf-8", "replace"), at + n + (-n % 4)
    if kind == ARRAY:
        n = struct.unpack_from("<I", buf, at)[0] & 0x7FFFFFFF
        at += 4
        out = []
        for _ in range(n):
            v, at = decode(buf, at)
            out.append(v)
        return out, at
    raise ValueError("variant type %d" % kind)


def encode(v):
    if isinstance(v, bool):
        return struct.pack("<II", BOOL, v)
    if isinstance(v, int):
        return struct.pack("<Iq", INT | 0x10000, v)
    if isinstance(v, str):
        b = v.encode()
        return struct.pack("<II", STRING, len(b)) + b + b"\0" * (-len(b) % 4)
    return struct.pack("<II", ARRAY, len(v)) + b"".join(encode(x) for x in v)


class Peer:
    def __init__(self, sock):
        self.sock = sock
        self.buf = b""

    def send(self, msg, data):
        body = encode([msg, 1, data])
        self.sock.sendall(struct.pack("<I", len(body)) + body)

    def messages(self):
        while True:
            while len(self.buf) >= 4:
                n = struct.unpack_from("<I", self.buf)[0]
                if len(self.buf) < 4 + n:
                    break
                body, self.buf = self.buf[4:4 + n], self.buf[4 + n:]
                yield body
            try:
                more = self.sock.recv(1 << 20)
            except ConnectionResetError:
                return
            if not more:
                return
            self.buf += more


class Functions:
    """Listens to one run (godot.run(listener=)) for the script functions it
    called: names is a set of (path, line, function)."""

    def __init__(self):
        self.names = set()
        self.srv = socket.create_server(("127.0.0.1", 0))
        self.srv.settimeout(120)
        self.args = ["--remote-debug", "tcp://127.0.0.1:%d" % self.srv.getsockname()[1], "--ignore-error-breaks"]
        self.thread = threading.Thread(target=self._listen, daemon=True)

    def start(self):
        """Once Godot runs: it may have waited for a slot for longer than the timeout."""
        self.thread.start()

    def _listen(self):
        try:
            peer = Peer(self.srv.accept()[0])
        except OSError:
            return
        peer.send("profiler:servers", [True, [16384, False]])
        for body in peer.messages():
            if b"function_signature" not in body[:64]:
                if b"debug_enter" in body[:64]:
                    peer.send("continue", [])
                continue
            sig = decode(body)[0][2][0].split("::")
            if len(sig) >= 3 and sig[0].startswith("res://"):
                self.names.add((sig[0][6:], int(sig[1]), sig[-1].split(".")[-1]))

    def close(self):
        self.thread.join(20)
        self.srv.close()


def main():
    argv = sys.argv[1:]
    if "--" not in argv or "-h" in argv or "--help" in argv:
        print(__doc__)
        return 2
    cut = argv.index("--")
    opts, game = argv[:cut], argv[cut + 1:]
    top, start, out, limit, native = 40, 2.0, None, 600, False
    for o in opts:
        key, _, val = o.partition("=")
        if key == "--top":
            top = int(val)
        elif key == "--from":
            start = float(val)
        elif key == "--json":
            out = val
        elif key == "--timeout":
            limit = float(val)
        elif key == "--native":
            native = True
        else:
            sys.exit("profile_godot.py: unknown option %s (game args go after --)" % o)

    srv = socket.create_server(("127.0.0.1", 0))
    srv.settimeout(60)
    home = tempfile.mkdtemp(prefix="hailo-profile-")
    log = open(os.path.join(home, "godot.log"), "w")
    with slots.acquire("profile") as lease:
        proc = subprocess.Popen(
            [GODOT, "--path", ROOT, "--headless", "--fixed-fps", "60", "--audio-driver", "Dummy",
             "--remote-debug", "tcp://127.0.0.1:%d" % srv.getsockname()[1], "--ignore-error-breaks", "--"] + game,
            stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, HOME=home), pass_fds=lease)
    names, calls = {}, collections.Counter()
    self_t, total_t = collections.Counter(), collections.Counter()
    engine = collections.Counter()
    frames = 0
    began = time.time()
    errors = []
    try:
        peer = Peer(srv.accept()[0])
        peer.sock.settimeout(limit)
        peer.send("profiler:servers", [True, [512, native]])
        for body in peer.messages():
            if time.time() - began > limit:
                print("profile_godot.py: stopped after %d s" % limit, file=sys.stderr)
                break
            try:
                msg, _thread, data = decode(body)[0]
            except (ValueError, struct.error):
                continue   # a message with types we don't read (performance, scene data)
            if msg == "servers:function_signature":
                names[data[1]] = data[0]
            elif msg == "debug_enter":
                errors.append(str(data[1]) if len(data) > 1 else "?")
                peer.send("continue", [])
            elif msg == "servers:profile_frame":
                if data[0] / 60.0 < start:
                    continue
                frames += 1
                engine["process"] += data[2]
                engine["physics"] += data[3]
                engine["script"] += data[5]
                at = 7
                for _ in range(data[6]):   # engine servers: name, 2N, then N pairs
                    server, n = data[at], data[at + 1]
                    for k in range(at + 2, at + 2 + n, 2):
                        engine["%s.%s" % (server, data[k])] += data[k + 1]
                    at += 2 + n
                n = data[at]
                row = data[at + 1:at + 1 + n]
                for k in range(0, n, 5):
                    sig, count, own, tot, _inner = row[k:k + 5]
                    calls[sig] += count
                    total_t[sig] += tot
                    self_t[sig] += own
    except (socket.timeout, TimeoutError):
        print("profile_godot.py: no debugger traffic; see %s" % log.name, file=sys.stderr)
    finally:
        if proc.poll() is None:
            try:
                proc.wait(10)
            except subprocess.TimeoutExpired:
                proc.kill()
    if not frames:
        print("profile_godot.py: no frames profiled; Godot's log is %s" % log.name, file=sys.stderr)
        return 1

    def label(sig):
        # res://scripts/enemy.gd::812::Enemy.move -> enemy.gd:812 move
        parts = names.get(sig, "?%s" % sig).split("::")
        if len(parts) < 3:
            return parts[0]
        return "%s:%s %s" % (parts[0].replace("res://scripts/", "").replace("res://", ""), parts[1], parts[-1])

    whole = sum(self_t.values())
    print("%d frames in %.0f s; %.3f ms of script a frame" % (frames, time.time() - began, 1000 * whole / frames))
    print("  engine, ms/frame: " + ", ".join("%s %.3f" % (k, 1000 * v / frames) for k, v in engine.most_common(10)))
    print("%6s %6s %9s %9s  %s" % ("self%", "total%", "calls/fr", "us/call", "function"))
    for sig, own in self_t.most_common(top):
        print("%6.1f %6.1f %9.2f %9.2f  %s" % (100 * own / whole, 100 * total_t[sig] / whole,
              calls[sig] / frames, 1e6 * total_t[sig] / max(calls[sig], 1), label(sig)))
    if errors:
        print("%d script errors, first: %s" % (len(errors), errors[0]))
    if out:
        json.dump({"frames": frames, "game": game, "engine": dict(engine),
                   "functions": [{"name": label(s), "self": self_t[s], "total": total_t[s], "calls": calls[s]}
                                 for s, _ in self_t.most_common()]}, open(out, "w"), indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())
