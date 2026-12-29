"""Reads the clips back as numbers: sliding feet, jumps, joints past their stops.

    python check.py [Clip ...]
"""
import sys

import numpy as np
from scipy.spatial.transform import Rotation as Q

import body
import motion
import rig
import skin

NAMES = [a for a in sys.argv[1:]] or list(motion.CLIPS)
for name in NAMES:
    c = motion.CLIPS[name]
    n = round(c["length"] * 60) + 1
    T = np.linspace(0, c["length"], n)
    poses = [c["fn"](t) for t in T]
    if "floor" in c:
        skin.settle(poses, T, *c["floor"])
    out = [body.solve(p) for p in poses]
    print(name)
    # planted balls against the floor, which moves back at the ground speed
    v = np.array([0, 0, c.get("speed", 0.0)])
    for s in body.SIDES:
        toe = np.array([P["Toe." + s] for _, P in out])
        on = np.array([p.planted[s] for p in poses])
        both = on[1:] & on[:-1]
        if both.any():
            d = np.linalg.norm((np.diff(toe, axis=0) - v * np.diff(T)[:, None])[both][:, [0, 2]], axis=1)
            print(f"  foot {s}: planted {on.mean():4.0%}, slides at most {d.max() * 1000:.2f} mm a frame, {d.sum() * 1000:.1f} mm in all")
    # a joint that jumps: how far a frame strays from the line through its neighbours
    worst = []
    for i, b in enumerate(rig.NAMES):
        parent = rig.JOINTS[b][0]
        q = Q.from_matrix(np.array([R[b] if parent is None else R[parent].T @ R[b] for R, _ in out]))
        w = np.degrees((q[:-1].inv() * q[1:]).as_rotvec())
        if c["loop"]:
            w = np.vstack([w, w[:1]])
        a = np.linalg.norm(np.diff(w, axis=0), axis=1)
        k = a.argmax()
        worst.append((a[k], b, T[min(k + 1, n - 1)], np.linalg.norm(w, axis=1).max()))
    worst.sort(reverse=True)
    print("  jerkiest: " + ", ".join(f"{b} {a:.1f} deg at {t:.2f} (fastest {f:.0f}/frame)" for a, b, t, f in worst[:5]))
