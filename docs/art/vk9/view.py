"""Turntable stills of the sculpt or of the finished mesh, in software.

    uv run --with numpy --with numba --with pillow python docs/art/vk9/view.py high|low OUT.png
"""
import sys

import numpy as np

import anatomy as A
from look import render, sheet
from meshio import load

TINT = np.array([[0.150, 0.165, 0.120], [0.300, 0.215, 0.130], [0.045, 0.047, 0.050], [0.060, 0.062, 0.055], [0.120, 0.130, 0.098], [0.45, 0.42, 0.30], [0.120, 0.130, 0.098], [0.080, 0.060, 0.045]])


def normals(v, f):
    n = np.zeros_like(v, dtype=float)
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    for k in range(3):
        for a in range(3):
            n[:, a] += np.bincount(f[:, k], c[:, a], len(v))
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def around(parts, center, angles, size=(560, 560), dist=0.62, fov=28):
    ims = []
    for yaw, pitch in angles:
        r = A.rot(A.X, np.radians(pitch)) @ A.rot(A.Y, np.radians(yaw))
        ims.append(render({k: ((v - center) @ r.T + [0, 0, -dist], n @ r.T, f, c) for k, (v, n, f, c) in parts.items()}, fov, size))
    return ims


if __name__ == "__main__":
    if sys.argv[1] == "high":
        d = np.load(A.OUT / "glove_high.npz")
        v, f = d["v"].astype(float), d["f"]
        parts = dict(g=(v, normals(v, f), f, TINT[d["ids"]] * 1.6))
        if "--sleeve" in sys.argv:
            v, f = d["sv"], d["sf"]
            parts["s"] = (v, normals(v, f), f, TINT[d["sids"]] * 1.6)
        c = np.array([0.02, 0.055, -0.02])
    else:
        m = load(A.OUT / "mesh")
        r, o = A.mag_frame()
        parts = {}
        for name in ("Body", "Handle", "Magazine", "Round", "Dots"):
            v, n = m[name]["vertex"].astype(float), m[name]["normal"].astype(float)
            if name in ("Magazine", "Round"):
                v, n = v @ r.T + o, n @ r.T
            parts[name] = (v, n, m[name]["index"], m[name]["color"].astype(float) * 1.5)
        c = np.array([0, 0.0, -0.11])
        ims = around(parts, c, [(90, 0), (-90, 0), (120, 25), (40, 20)], (960, 560), 1.5, 26)
        ims += around(parts, np.array([0, 0.03, 0.0]), [(75, 25)], (960, 560), 0.5, 32)
        ims += around(parts, np.array([0, 0.09, -0.1]), [(12, 12)], (960, 560), 0.5, 32)
        sheet(ims, ["left", "right", "", "", "", ""], 2).save(sys.argv[2])
        sys.exit()
    ims = around(parts, c, [(0, 0), (180, 0), (65, 0), (-70, 0), (20, 55), (150, -35)])
    sheet(ims, ["back", "palm", "thumb side", "outside", "from above", "under"], 3).save(sys.argv[2])
