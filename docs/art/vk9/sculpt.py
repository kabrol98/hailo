"""Sculpts the flexible dark techsuit undersuit hand (palm, fingers, wrist
bellows) as a signed distance field and meshes it.

    uv run --with numpy --with scipy --with scikit-image python docs/art/vk9/sculpt.py [--draft]

Writes build/vk9/glove_high.npz: a dense mesh in hand space (rest pose from
anatomy.REST) with a surface id per vertex (TECHSUIT vs GRIP_PAD).
Hard-surface powered-armour plates (dorsal carapace, knuckle bridge, finger
plates, wrist collar, forearm vambrace and elbow cowling) are built in
armour.py and combined in bake.py.
"""
import sys

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from skimage.measure import marching_cubes

import anatomy as A

STEP = 0.0011 if "--draft" in sys.argv else 0.00055
# Surface ids for the flexible undersuit (mapped to armour.py finishes in bake.py)
TECHSUIT, GRIP_PAD = 0, 1
LO = np.array([-0.056, -0.064, -0.098])
HI = np.array([0.112, 0.180, 0.044])


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def cone(p, a, b, ra, rb):
    """Rounded cone by linear radius along the axis: also returns 0..1 along it."""
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    d = b - a
    t = np.clip(((p - a) @ d) / (d @ d), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * d, axis=-1) - (ra * (1 - t) + rb * t), t


def digit(p, name):
    """One flexible techsuit finger. Keeps exact anatomy.py palm contact radii."""
    joints, tip = A.chain(name, A.REST[name])
    r = A.spec(name)["r"]
    d = None
    best = np.full(p.shape[:-1], 1e9, np.float32)
    seg = np.zeros(p.shape[:-1], np.int8)
    along = np.zeros(p.shape[:-1], np.float32)
    round_ = np.zeros(p.shape[:-1], np.float32)
    for i, (m, o) in enumerate(joints):
        q = (p - o) @ m
        n = A.spec(name)["len"][i]
        t = np.clip(q[..., 1] / n, 0, 1)
        rr = r[i] * (1 - t) + r[i + 1] * t
        flat = smooth(t, 0.0, 0.45) if i == 2 and name != "thumb" else 0.0 * t
        x, z = q[..., 0] / (1.03 + 0.11 * flat), q[..., 2] / (0.97 - 0.07 * flat)
        side = np.sqrt(x * x + z * z) + 1e-9
        y = q[..., 1] - t * n
        c = np.sqrt(side ** 2 + y * y) - rr
        if i == 2:
            box = (np.abs(x) ** 3 + np.abs(z) ** 3 + np.abs(y * 1.02) ** 3) ** (1 / 3) - rr * 0.97
            c = np.where(t >= 1, box, c)
        ang = np.arctan2(x, z)  # 0 on the back of the finger
        # subtle articulated elastomer flex creases at the joints
        if i > 0:
            c = c + 0.0009 * np.exp(-((q[..., 1] - 0.0004) / 0.0014) ** 2) * np.clip(-np.cos(ang), 0, 1)
            c = c + 0.0007 * np.exp(-((np.abs(q[..., 1]) - 0.0026) / 0.0011) ** 2) * np.clip(np.cos(ang), 0, 1)
        take = c < best
        best = np.where(take, c, best)
        seg = np.where(take, i, seg)
        along = np.where(take, t, along)
        round_ = np.where(take, ang, round_)
        d = c if d is None else smin(d, c, 0.0022)
    return d, seg, along, round_


def surface(p, full=False):
    p = np.asarray(p, np.float32)
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    palm = None
    for a, b, ra, rb in A.PALM:
        c, _ = cone(p, a, b, ra, rb)
        palm = c if palm is None else smin(palm, c, 0.0095)
    # solid heel & dorsal core under the armour carapace
    heel, _ = cone(p, (-0.015, 0.012, -0.002), (0.014, 0.012, -0.002), 0.0175, 0.0175)
    palm = smin(palm, heel, 0.012)
    # thicker pressurized techsuit wrist neck with corrugated accordion bellows
    # running into the heavy forearm wrist collar (y = 0..-0.056)
    rib = 0.0022 * np.sin((y + 0.006) * 2 * np.pi / 0.0085) * smooth(-y, 0.004, 0.014) * smooth(y, -0.058, -0.048)
    wrist_rx = 0.0355 + 0.0035 * smooth(-y, 0.005, 0.050) + rib
    wrist_rz = 0.0285 + 0.0030 * smooth(-y, 0.005, 0.050) + rib
    wrist = (np.sqrt((x / wrist_rx) ** 2 + ((z + 0.001) / wrist_rz) ** 2) - 1.0) * 0.030
    wrist = smax(wrist, y - 0.014, 0.012)
    wrist = smax(wrist, -y - 0.058, 0.002)
    palm = smin(palm, wrist, 0.012)
    body = palm
    near = np.full(x.shape, 1e9, np.float32)
    info = {}
    for name in A.DIGITS:
        d, seg, along, ang = digit(p, name)
        body = smin(body, d, 0.010 if name == "thumb" else 0.0055)
        if full:
            take = d < near
            near = np.where(take, d, near)
            for k, v in dict(who=A.DIGITS.index(name), seg=seg, along=along, ang=ang).items():
                info[k] = np.where(take, v, info.get(k, 0))
    if not full:
        return body
    ids = np.full(x.shape, TECHSUIT, np.int8)
    finger = near < palm - 0.0005
    ang = np.abs(info["ang"])
    # tactical high-grip rubberized pads on palm and palmar finger faces
    ids[(z < -0.0030 + 0.04 * x) & (y > 0.008) & ~finger] = GRIP_PAD
    ids[finger & (ang > 1.55)] = GRIP_PAD
    ids[finger & (info["seg"] == 2) & (info["along"] > 0.25) & (ang > 1.15)] = GRIP_PAD
    return body, ids


def sample(field, v):
    return map_coordinates(field, ((v - LO) / STEP).T, order=1, mode="nearest")


if __name__ == "__main__":
    A.OUT.mkdir(parents=True, exist_ok=True)
    n = np.ceil((HI - LO) / STEP).astype(int)
    print("grid", n, n.prod() // 10 ** 6, "M")
    field = np.empty(n, np.float32)
    ys, zs = LO[1] + STEP * np.arange(n[1]), LO[2] + STEP * np.arange(n[2])
    for i in range(0, n[0], 24):
        xs = LO[0] + STEP * np.arange(i, min(i + 24, n[0]))
        field[i:i + 24] = surface(np.stack(np.meshgrid(xs, ys, zs, indexing="ij"), -1))
    field = gaussian_filter(field, 0.7)
    v, f, _, _ = marching_cubes(field, 0.0, spacing=(STEP,) * 3)
    v += LO
    _, ids = surface(v, True)
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    g = np.stack([sample(field, v[f[:, 0]] + e * STEP) - sample(field, v[f[:, 0]] - e * STEP) for e in np.eye(3)], 1)
    if (c * g).sum() < 0:
        f = f[:, ::-1]
    np.savez(A.OUT / "glove_high.npz", v=v, f=f, ids=ids)
    print("undersuit glove", len(v), len(f), "ids", np.bincount(ids))
