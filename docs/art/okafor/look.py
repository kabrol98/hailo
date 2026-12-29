"""Stills, contact sheets and films of the packed character in the real game light.

    python look.py model  out.png [--tod=day,dusk]            1.5, 3 and 8 m
    python look.py strip  out.png --clip=Hold [--n=8] [--view=side]
    python look.py film   out.mp4 [--clips=Idle,Creep]        every clip, 30 fps
    python look.py shots  out.png --shot=name:clip,t,ex,ey,ez,ax,ay,az,fov ...

Offsets are metres in his own space: +X his right, -Z ahead of him.
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import rig

ROOT = rig.ROOT
ARGS = sys.argv[1:]
opt = lambda k, d="": next((a.split("=", 1)[1] for a in ARGS if a.startswith(f"--{k}=")), d)
VIEWS = dict(front=(1.5, 1.35, -4.6), side=(4.9, 1.15, -.4), left=(-4.9, 1.15, -.4), quarter=(-3.3, 1.45, -3.3), back=(2.2, 1.6, 4.3), high=(2.5, 3.6, -3.6))

# how the film looks at each clip; walkers cross in front of a camera that stays
CAMERA = dict(
    Idle=dict(eye=(-1.9, 1.5, -3.0), at=(0, 1.0, 0), fov=36),
    Creep=dict(eye=(3.5, 1.15, -1.2), at=(0, .85, 0), fov=58, still=True),
    Hold=dict(eye=(-1.9, 1.3, -3.6), at=(0, .85, 0), fov=34),
    Look=dict(eye=(2.7, 1.35, -1.9), at=(0, .95, 0), fov=36),
    Fire=dict(eye=(-2.5, 1.5, -2.9), at=(0, 1.05, -.1), fov=36),
    Backpedal=dict(eye=(3.3, 1.25, -2.4), at=(0, .95, 0), fov=62, still=True),
    Thrown=dict(eye=(-1.3, 1.45, -4.7), at=(-2.55, .8, 0), fov=52, stage=dict(turn=90, over=[-5, 0, .5])),
    Hurt=dict(eye=(1.0, 1.15, -3.3), at=(.05, .38, 0), fov=32, stage=dict(wall=.70)),
    Help=dict(eye=(3.3, 1.35, -3.0), at=(0, .85, -.25), fov=36),
    Walk=dict(eye=(3.5, 1.35, -1.6), at=(0, .95, 0), fov=58, still=True),
    Run=dict(eye=(4.6, 1.35, -1.2), at=(0, .95, 0), fov=66, still=True),
    Examine=dict(eye=(-2.6, 1.5, -2.4), at=(0, .75, -.2), fov=38),
    Radio=dict(eye=(-1.9, 1.5, -3.0), at=(0, 1.0, 0), fov=36),
    Wave=dict(eye=(-1.6, 1.5, -4.2), at=(0, 1.15, 0), fov=36),
    Sit=dict(eye=(-1.7, 1.3, -2.8), at=(0, .7, 0), fov=36),
    Reach=dict(eye=(-1.7, 1.3, -2.8), at=(0, .8, 0), fov=38))


def shot(clip, t, eye, at, fov, **kw):
    return dict(clip=clip, t=t, eye=list(eye), at=list(at), fov=fov, **kw)


def run(plan, tod, size):
    tmp = Path(tempfile.mkdtemp(prefix="okafor-", dir=rig.OUT))
    (tmp / "plan.json").write_text(json.dumps(plan))
    cmd = [sys.executable, str(ROOT / "tools/godot.py"), "--quiet", f"--name=look-{tmp.name}", "--timeout=600", "--expect=LOOK DONE", "--",
           "--embedded", "--debug", "--rendering-driver", "metal", "--audio-driver", "Dummy", "--resolution", size, "--fixed-fps", "60",
           "--script", "docs/art/okafor/look.gd", "--", "--level=jungle", f"--tod={tod}", "--preset=high", f"--plan={tmp / 'plan.json'}"]
    if opt("scene"):
        cmd.append("--scene=" + opt("scene"))
    r = subprocess.run(cmd, cwd=ROOT, env={**os.environ, "LOG_DIR": str(tmp)}, capture_output=True, text=True)
    if r.returncode:
        sys.exit(r.stdout[-2500:] + r.stderr[-1500:])
    for f in tmp.glob("*"):
        f.unlink()
    tmp.rmdir()


def sheet(images, labels, out, columns, width):
    tiles = [Image.open(i).convert("RGB") for i in images]
    h = round(tiles[0].height * width / tiles[0].width)
    rows = -(-len(tiles) // columns)
    page = Image.new("RGB", (columns * width, rows * h))
    for i, (t, l) in enumerate(zip(tiles, labels)):
        t = t.resize((width, h), Image.LANCZOS)
        ImageDraw.Draw(t).text((10, 8), l, fill=(255, 255, 255), stroke_width=2, stroke_fill=(0, 0, 0), font_size=18)
        page.paste(t, (i % columns * width, i // columns * h))
    page.save(out, **({"quality": 92} if str(out).endswith("jpg") else {}))
    for i in images:
        Path(i).unlink()


def main():
    kind, out = ARGS[0], Path(ARGS[1]).resolve()
    out.parent.mkdir(parents=True, exist_ok=True)
    tods = opt("tod", "day").split(",")
    stem = lambda i: str(out.parent / f".{out.stem}-{i}.png")
    clips = json.loads((rig.OUT / "rig.json").read_text())["clips"]
    size = opt("size", "1600x900")
    if kind == "model":
        c, t = opt("clip", "Idle"), float(opt("t", "0"))
        rows = [("1.5 m", (-.62, 1.62, -1.36), (0, 1.52, 0), 38), ("3 m", (1.25, 1.45, -2.73), (0, 1.0, 0), 42), ("8 m", (-2.6, 1.6, -7.5), (0, .95, 0), 30)]
        images, labels = [], []
        for tod in tods:
            plan = [shot(c, t, e, a, f, out=stem(tod + str(i))) for i, (_, e, a, f) in enumerate(rows)]
            run(dict(shots=plan, beside=opt("beside")), tod, size)
            images += [p["out"] for p in plan]
            labels += [f"{r[0]}, {tod}" for r in rows]
        sheet(images, labels, out, 3, int(opt("width", "1280")))
    elif kind == "strip":
        c, n = opt("clip"), int(opt("n", "8"))
        a, b = float(opt("from", "0")), float(opt("to", clips[c]["length"]))
        e = VIEWS[opt("view", "side")]
        at = [float(x) for x in opt("at", "0,.95,0").split(",")]
        ts = np.linspace(a, b, n, endpoint=not clips[c]["loop"])
        plan = [shot(c, float(t), np.array(e) + [at[0], 0, at[2]], at, float(opt("fov", "30")), out=stem(i)) for i, t in enumerate(ts)]
        run(dict(shots=plan, settle=4, turn=float(opt("turn", "0")), **({"over": [float(x) for x in opt("over").split(",")]} if opt("over") else {})), tods[0], opt("size", "800x900"))
        sheet([p["out"] for p in plan], [f"{c} {t:.2f}s" for t in ts], out, int(opt("columns", str(min(n, 4)))), int(opt("width", "600")))
    elif kind == "shots":
        plan = []
        for i, a in enumerate(a[7:] for a in ARGS if a.startswith("--shot=")):
            name, spec = a.split(":")
            c, *x = spec.split(",")
            x = [float(k) for k in x]
            plan.append(shot(c, x[0], x[1:4], x[4:7], x[7], out=stem(i), name=name))
        run(dict(shots=plan), tods[0], size)
        sheet([p["out"] for p in plan], [p["name"] for p in plan], out, int(opt("columns", str(min(3, len(plan))))), int(opt("width", "1280")))
    elif kind == "film":
        # every clip in a scene of its own, three at a time, then joined
        from concurrent.futures import ThreadPoolExecutor
        fps = 60
        ff = subprocess.run(["which", "ffmpeg"], capture_output=True, text=True).stdout.strip()

        def one(c):
            e, cam = clips[c], {**dict(eye=VIEWS["quarter"], at=(0, .95, 0), fov=32), **CAMERA.get(c, {})}
            length = max(1, round(3.4 / e["length"])) * e["length"] if e["loop"] else e["length"] + .5
            speed, shots = e.get("speed", 0.0), []
            for i in range(round(length * fps)):
                t = i / fps
                at = t % e["length"] if e["loop"] else min(t, e["length"])
                x = dict(along=speed * (t - length / 2), still=cam.get("still", False)) if speed else {}
                shots.append(shot(c, at, cam["eye"], cam["at"], cam["fov"], label=f"{c}   {at:.2f} s", **x))
            part = out.parent / f".{out.stem}-{c}.mp4"
            run(dict(shots=shots, settle=1, film=str(part), fps=fps, ffmpeg=ff, crf=int(opt("crf", "20")), **cam.get("stage", {})), tods[0], opt("size", "1280x720"))
            return part
        with ThreadPoolExecutor(3) as pool:
            parts = list(pool.map(one, opt("clips", ",".join(CAMERA)).split(",")))
        names = out.parent / f".{out.stem}.txt"
        names.write_text("".join(f"file '{p}'\n" for p in parts))
        subprocess.run([ff, "-nostdin", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(names), "-c", "copy", "-movflags", "+faststart", str(out)], check=True)
        for p in [*parts, names]:
            p.unlink()
    print(out)


main()
