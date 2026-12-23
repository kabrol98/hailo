"""Measures the gloves against the gun on every recorded tick (look.gd).

    uv run --with numpy --with numba --with pillow python docs/art/vk9/contact.py [TAKE ...] [--all]

For each take: how deep any support-hand vertex sinks into each solid
(the firing hand's fingers included), and how close each digit's pads are to
what the hand is holding. Then how deep the firing hand sinks into the gun.
The solids are the analytic ones the grasps were solved against (anatomy.py).
"""
import json
import sys

import numpy as np

import anatomy as A
from look import mat
from meshio import load

NAMES = [b["name"] for b in json.loads((A.OUT / "rig.json").read_text())["bones"]]


def inverse(f, v):
    r, p = mat(f)
    return (v - p) @ np.linalg.inv(r).T


def skin(m, frame, keep):
    b = np.array(frame["bones"]).reshape(-1, 3, 4)
    x = np.einsum("ij,ijkl->ikl", m["weights"][keep], b[m["bones"][keep]])
    return np.einsum("ikl,il->ik", x[:, :, :3], m["vertex"][keep]) + x[:, :, 3]


def solids(frame, v):
    g = inverse(frame["parts"]["Body"], v)
    slide = inverse(frame["parts"]["Body"], mat(frame["parts"]["Handle"])[1][None])[0, 2]
    q = inverse(frame["parts"]["Magazine"], v)
    c = A.MAG["corner"]
    half = np.array([A.MAG["half"][0], A.MAG["length"] / 2, A.MAG["half"][1]])
    return dict(magazine=A.rounded(np.abs(q + [0, A.MAG["length"] / 2, 0]) - half + c, c), well=A.well_sdf(g), guard=A.guard_sdf(g),
                receiver=A.receiver_sdf(g), grip=A.grip_sdf(g), handle=A.knob_sdf(g, slide))


def firing_hand(frame, v):
    """Distance to the firing hand's digits, as capsules."""
    q = inverse(frame["bones"][NAMES.index("hand_r")], v) * [-1, 1, 1]
    gap = np.full(len(q), 1.0)
    for d in A.DIGITS:
        e = GRASPS["grip"]["pose"][d]
        points, tip = A.chain(d, e["angles"], e["spread"], e["aim"])
        ends = [o for _, o in points] + [tip]
        for a, b, ra, rb in zip(ends, ends[1:], A.spec(d)["r"], A.spec(d)["r"][1:]):
            u = np.clip((q - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
            gap = np.minimum(gap, np.linalg.norm(q - a - u[:, None] * (b - a), axis=1) - ra - (rb - ra) * u)
    return gap


if __name__ == "__main__":
    GRASPS = A.solve(verbose=False)
    data = json.loads((A.OUT / "look.json").read_text())
    m = load(A.OUT / "mesh")["Gloves"]
    top = m["bones"][np.arange(len(m["bones"])), m["weights"].argmax(1)]
    left = np.array([NAMES[i].endswith("_l") for i in top])
    digits = {d: np.array([NAMES[i] in (f"{d}2_l", f"{d}3_l") for i in top])[left] for d in A.DIGITS}
    takes = [a for a in sys.argv[1:] if not a.startswith("-")] or ["idle", "aim", "partial", "empty", "burst", "aim_burst", "sprint", "melee", "draw"]
    for take in takes:
        worst = {}
        for f in data[take]:
            v = skin(m, f, left)
            s = solids(f, v)
            s["firing hand"] = firing_hand(f, v)
            row = {k: -float(d.min()) * 1000 for k, d in s.items()}
            for k, d in row.items():
                if d > worst.get(k, (-1e9,))[0]:
                    worst[k] = (d, f["t"])
            if "--all" in sys.argv:
                hold = {d: round(float(min(s["magazine"][i].min(), s["guard"][i].min())) * 1000, 1) for d, i in digits.items()}
                print(f"{take} {f['t']:.3f}  deepest " + " ".join(f"{k} {d:.1f}" for k, d in row.items() if d > 0.3) + "   pad gaps " + str(hold))
        print(take, "deepest mm (at s):", {k: (round(d, 1), round(t, 2)) for k, (d, t) in worst.items() if d > 0})
    right = np.array([NAMES[i].endswith("_r") and not NAMES[i].startswith("fore") for i in top])
    print("firing hand, deepest mm:", {k: round(-float(d.min()) * 1000, 1) for k, d in solids(data["idle"][0], skin(m, data["idle"][0], right)).items() if d.min() < 0})
