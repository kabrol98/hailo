#!/usr/bin/env python3
"""Ask the running game a question: a few lines of GDScript in a built level.

    tools/probe.sh [game flags] 'print(ground(0, 0))'
    tools/probe.sh --zone=hulk --at=landing 'print(path(player.global_position, arena.pois()["holdout"]).size())'
    tools/probe.sh --level=city snippet.gd
    tools/probe.sh --zone=frost - <<'EOF'
    var e := spawn("bulwark", on_nav(Vector3(20, 0, 80), true))
    await secs(20)
    check("it got to the player", e.global_position.distance_to(player.global_position) < 15.0, str(e.global_position))
    EOF

Headless, at a fixed frame rate, seeded (--seed=N, default 1): 20 s of game time
takes a second or two, and the same probe gives the same answer. The names it
can use are in tests/probe.gd: main, arena, player, waves, camp; secs(t),
until(cond, limit), check(what, ok), ground(x, z), ray(a, b), path(a, b, big),
on_nav(p, big), spawn(type, p), enemies(), move_player(p). There are no waves or
squads but the ones you spawn (--play leaves them on), and the player stands
still and can be hurt: add --godmode, or set player.autobot = true.

A file or snippet with functions of its own keeps them; the part to run is then
`func _probe() -> void:`.
  --timeout=SECS   (default 120)      --log   print the whole log
"""
import os
import re
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import godot  # noqa: E402


def main(argv):
    if not argv or "-h" in argv or "--help" in argv:
        print(__doc__)
        return 0 if argv else 2
    flags = [a for a in argv if a.startswith("--")]
    rest = [a for a in argv if not a.startswith("--")]
    timeout, log = 120.0, "--log" in flags
    for f in flags:
        if f.startswith("--timeout="):
            timeout = float(f.split("=")[1])
    flags = [f for f in flags if f != "--log" and not f.startswith("--timeout=")]
    if len(rest) != 1:
        print("probe: give one snippet, one file, or - for stdin", file=sys.stderr)
        return 2
    code = rest[0]
    if code == "-":
        code = sys.stdin.read()
    elif os.path.isfile(code):
        with open(code) as f:
            code = f.read()
    code = re.sub(r"^extends .*\n", "", code, flags=re.M).strip("\n")
    offset = 2
    if not re.search(r"^func _probe\b", code, re.M):
        code = "func _probe() -> void:\n" + "\n".join("\t" + line for line in code.split("\n"))
        offset += 1
    if not any(f.startswith("--seed=") for f in flags):
        flags.append("--seed=1")
    with tempfile.TemporaryDirectory(prefix="hailo-probe.") as d:
        path = os.path.join(d, "snippet.gd")
        with open(path, "w") as f:
            f.write('extends "res://tests/probe.gd"\n\n' + code + "\n")
        r = godot.run("probe", ["--headless", "--fixed-fps", "60", "--audio-driver", "Dummy", "--",
                                "--test=" + path] + flags, timeout, ["^PROBE DONE"])
    with open(r.log, errors="replace") as f:
        lines = f.read().split("\n")
    if not log:
        # from where the snippet starts to where it ends
        start = next((i + 1 for i, x in enumerate(lines) if x.startswith("TEST ")), 0)
        end = next((i for i, x in enumerate(lines) if x.startswith("PROBE DONE")), len(lines))
        lines = [x for x in lines[start:end]]
    print("\n".join(lines).rstrip())
    for e in r.errors:
        # line numbers as in the snippet
        e = re.sub(r"\(/\S*snippet\.gd:(\d+)\)", lambda m: "(line %d)" % (int(m.group(1)) - offset), e)
        if not e.startswith("FAIL "):
            print("✗ " + e)
    print("%s (%s)" % (r.summary, os.path.relpath(r.log)))
    return 0 if r.ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
