"""Okafor's clips, 60 Hz. Each is a function of time that returns a Pose."""
import json
import sys
from math import cos, pi, sin, tau

import numpy as np

import body
import rig
from body import Pose, unit
from rig import OUT

FPS = 60
CLIPS = {}


def clip(name, length, loop=False, **meta):
    def wrap(fn):
        CLIPS[name] = dict(fn=fn, length=length, loop=loop, **meta)
        return fn
    return wrap


def ease(t, a, b):
    x = min(1.0, max(0.0, (t - a) / (b - a)))
    return x * x * x * (x * (6 * x - 15) + 10)


v = lambda *a: np.array(a, float)


@clip("Idle", 4.0, loop=True)
def idle(t):
    """Low ready: the gun hangs across him, weight on one leg then the other."""
    w = tau * t / 4.0
    p = Pose()
    breath = sin(w * 1 - .5) + .18 * sin(2 * w)          # one deep breath a loop
    late = sin(w - 1.15) + .18 * sin(2 * w - .9)
    shift = sin(w + .9)
    p.foot = {"R": v(.165, 0, -.02), "L": v(-.150, 0, -.215)}
    p.foot_e = {"R": v(24, 0, 0), "L": v(-7, 0, 0)}
    p.knee = {"R": v(.42, 0, -1), "L": v(-.10, 0, -1)}
    p.hips = v(.012 + .013 * shift, .952 + .003 * breath - .003 * cos(2 * w), -.030 + .004 * sin(w * 2))
    p.hips_e = v(14 + 1.2 * shift, 2.0, -1.4 * shift)
    p.spine = v(4, 3.2 - .7 * breath, 1.0 * shift)
    p.chest = v(8 - .8 * shift, 5.0 - 1.4 * breath, .6 * shift)
    p.head = v(-2 + 3.0 * sin(w + 2.2) + 1.2 * sin(2 * w + .4), 4 + 1.1 * late, .8 * sin(w + 1.6))
    rise = .0065 * late
    p.gun = v(.022 + .006 * shift, 1.205 + rise, -.372 + .004 * breath)
    p.gun_e = v(-42 + .9 * shift, 31 - 1.1 * late, 7 + .7 * sin(w + 2.6))
    p.clav = {"R": v(6, 2 + 1.7 * breath), "L": v(16, 1 + 1.7 * breath)}
    p.elbow = {"R": v(.55, -.95, .55), "L": v(-.60, -.95, .10)}
    return p


def bake(name):
    c = CLIPS[name]
    n = round(c["length"] * FPS) + 1
    rots, root, hips, world, miss = [], [], [], [], []
    for i in range(n):
        R, P = body.solve(c["fn"](i / FPS), miss)
        a, b, h = body.locals_of(R, P)
        rots.append(a), root.append(b), hips.append(h)
        world.append((np.stack([R[k] for k in rig.NAMES]), np.stack([P[k] for k in rig.NAMES])))
    q = np.stack([body.quats(r) for r in np.stack(rots)])       # frame, bone, xyzw
    for i in range(1, n):                                       # shortest way round
        q[i] *= np.where((q[i] * q[i - 1]).sum(-1) < 0, -1, 1)[:, None]
    if c["loop"]:
        gap = np.abs((q[0] * q[-1]).sum(-1)).min()
        assert gap > 1 - 1e-7, f"{name} does not close: {gap}"
        assert np.allclose(hips[0], hips[-1], atol=1e-6), name
    keys = sorted({k for m in miss for k in m})
    worst = {k: float(max(abs(m[k]) for m in miss)) for k in keys}
    note = [f"{k} {x * 1000:.0f}mm" for k, x in worst.items() if not k.startswith("wrist") and x > .001] + [f"{k} {x:.0f}deg" for k, x in worst.items() if k.startswith("wrist") and x > 60]
    print(f"{name:10s} {c['length']:.2f}s", "; ".join(note) or "every hand and foot reached")
    return dict(q=q.astype(np.float32), root=np.array(root, np.float32), hips=np.array(hips, np.float32), world=world, miss=miss)


def rest_quats():
    return body.quats(np.stack([r for _, r, _ in rig.rest_local()]))


def main():
    only = next((a[7:].split(",") for a in sys.argv if a.startswith("--only=")), list(CLIPS))
    blob, index = bytearray(), {}
    for name in only:
        b = bake(name)
        e = {k: x for k, x in CLIPS[name].items() if k != "fn"}
        for k in ("q", "root", "hips"):
            e[k] = [len(blob), b[k].nbytes]
            blob += b[k].tobytes()
        index[name] = e
    (OUT / "clips.bin").write_bytes(blob)
    data = dict(fps=FPS, clips=index, bones=[dict(name=n, parent=int(p), rest=[float(x) for x in q], at=[float(x) for x in t])
                                             for n, (p, _, t), q in zip(rig.NAMES, rig.rest_local(), rest_quats())])
    (OUT / "rig.json").write_text(json.dumps(data))
    if (OUT / "mesh.npz").exists():
        export_mesh()


def export_mesh():
    """mesh.npz to flat buffers: one surface for the suit, one for the glass."""
    m = np.load(OUT / "mesh.npz")
    glass = list(m["names"]).index("Visor")
    blob, index = bytearray(), []
    for key, mask in (("suit", m["part"] != glass), ("visor", m["part"] == glass)):
        used, f = np.unique(m["f"][mask], return_inverse=True)
        f = f.reshape(-1, 3)[:, ::-1]                            # Godot's front faces wind clockwise
        e = dict(name=key)
        for k, a in (("vertex", m["v"][used]), ("normal", m["n"][used]), ("tangent", m["t"][used]), ("uv", m["uv"][used]),
                     ("bones", m["bones"][used].astype(np.int32)), ("weights", m["weights"][used]), ("index", f.astype(np.int32))):
            a = np.ascontiguousarray(a)
            e[k] = [len(blob), a.nbytes]
            blob += a.tobytes()
        index.append(e)
    (OUT / "mesh.bin").write_bytes(blob)
    (OUT / "mesh.json").write_text(json.dumps(index))


if __name__ == "__main__":
    main()
