"""The first pass: capsule gloves on box guns. Enough to judge the reload's
timing and the grasps before any surface work. Same rig, same package step."""
import json

import numpy as np

import anatomy as A
from meshio import save


def box(c, half, r=np.eye(3)):
    v, n, f = [], [], []
    for a in range(3):
        for s in (-1, 1):
            q = np.zeros((4, 3))
            u, w = (a + 1) % 3, (a + 2) % 3
            q[:, a] = s
            q[:, u] = [-1, 1, 1, -1]
            q[:, w] = [-1, -1, 1, 1]
            i = len(v)
            v += list((q * half) @ r.T + c)
            e = np.zeros(3)
            e[a] = s
            n += [r @ e] * 4
            f += [[i, i + 1, i + 2], [i, i + 2, i + 3]] if s > 0 else [[i, i + 2, i + 1], [i, i + 3, i + 2]]
    return np.array(v), np.array(n), np.array(f)


def capsule(a, b, ra, rb, seg=10, ring=3):
    a, b = np.asarray(a, float), np.asarray(b, float)
    y = A.unit(b - a)
    x = A.unit(np.cross(y, [0.3, 0.1, 1.0]))
    z = np.cross(x, y)
    v, n, f = [], [], []
    rows = [(a, ra, -np.pi / 2 + np.pi / 2 * k / ring) for k in range(ring + 1)] + [(b, rb, np.pi / 2 * k / ring) for k in range(ring + 1)]
    for c, r, p in rows:
        for k in range(seg):
            t = 2 * np.pi * k / seg
            d = (x * np.cos(t) + z * np.sin(t)) * np.cos(p) + y * np.sin(p)
            v.append(c + d * r)
            n.append(d)
    for i in range(len(rows) - 1):
        for k in range(seg):
            p, q = i * seg + k, i * seg + (k + 1) % seg
            f += [[p, p + seg, q], [q, p + seg, q + seg]]
    return np.array(v), np.array(n), np.array(f)


def join(parts):
    v, n, f, extra = [], [], [], []
    at = 0
    for p in parts:
        v.append(p[0]); n.append(p[1]); f.append(p[2] + at)
        extra.append(np.full(len(p[0]), p[3] if len(p) > 3 else 0))
        at += len(p[0])
    v, n, f = np.concatenate(v), np.concatenate(n), np.concatenate(f)
    # wind outward
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    bad = (c * n[f[:, 0]]).sum(1) < 0
    f[bad] = f[bad][:, ::-1]
    return dict(vertex=v, normal=n, uv=np.zeros((len(v), 2)), index=f), np.concatenate(extra)


def gun():
    g = A.GUARD
    a, b = np.array(A.GRIP["top"]), np.array(A.GRIP["bottom"])
    body = [box([0, 0.028, -0.035], [0.0215, 0.028, 0.130]), box([0, -0.013, 0.004], [0.0170, 0.018, 0.074]),
            box([0, np.mean(A.WELL["y"]), A.WELL["z"]], [A.WELL["half"][0], np.ptp(A.WELL["y"]) / 2, A.WELL["half"][1]]),
            box([0, g["center_y"], np.mean(g["z"])], [g["half"][0], g["half"][1], np.ptp(g["z"]) / 2]),
            capsule([0, A.BORE_Y, -0.40], [0, A.BORE_Y, -0.49], 0.0105, 0.0105),
            box((a + b) / 2, [A.GRIP["half"][0], np.linalg.norm(a - b) / 2, A.GRIP["half"][1]], A.frame(a - b, (0, 0, 1))),
            box([0, 0.004, 0.19], [0.016, 0.036, 0.080]),
            box([0, 0.075, -0.375], [0.0021, 0.030, 0.003]), box([-0.0095, 0.098, 0.055], [0.0015, 0.010, 0.003]),
            box([0.0095, 0.098, 0.055], [0.0015, 0.010, 0.003]), box([0, 0.072, 0.055], [0.0095, 0.016, 0.003])]
    r, o = A.mag_frame()
    mag = [box([0, -A.MAG["length"] / 2, 0], [A.MAG["half"][0], A.MAG["length"] / 2, A.MAG["half"][1]])]
    k = A.HANDLE
    handle = [box(k["knob"], k["half"]), box([-0.025, k["knob"][1], k["knob"][2]], [0.006, 0.004, 0.005]),
              box([-0.0190, k["knob"][1], k["knob"][2] + 0.02], [0.0030, 0.006, 0.030])]
    return dict(Body=join(body)[0], Magazine=join(mag)[0], Handle=join(handle)[0])


def gloves(names):
    parts = []
    for side in "lr":
        s = np.diag([1 if side == "l" else -1, 1, 1])
        def put(p, bone):
            f = p[2] if side == "l" else p[2][:, ::-1]
            parts.append((p[0] @ s, p[1] @ s, f, names.index(bone + "_" + side)))
        for a, b, ra, rb in A.PALM:
            put(capsule(a, b, ra, rb), "hand")
        for d in A.DIGITS:
            joints, tip = A.chain(d, A.REST[d])
            ends = [j[1] for j in joints] + [tip]
            for j in range(3):
                put(capsule(ends[j], ends[j + 1], A.spec(d)["r"][j], A.spec(d)["r"][j + 1]), f"{d}{j + 1}")
        put(capsule([0, 0.0, 0], [0, -0.055, 0], 0.026, 0.029, 14), "fore")
        put(capsule([0, -0.045, 0], [0, -0.50, 0], 0.034, 0.052, 14), "fore")
    m, bone = join(parts)
    m["bones"] = np.column_stack([bone, bone * 0, bone * 0, bone * 0])
    m["weights"] = np.tile([1.0, 0, 0, 0], (len(bone), 1))
    return m


if __name__ == "__main__":
    A.OUT.mkdir(parents=True, exist_ok=True)
    data = A.export(A.solve(False))
    (A.OUT / "rig.json").write_text(json.dumps(data, indent=1))
    meshes = gun()
    meshes["Gloves"] = gloves([b["name"] for b in data["bones"]])
    save(A.OUT / "mesh", meshes)
    print({k: len(m["index"]) for k, m in meshes.items()})
