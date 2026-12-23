"""Sculpts the left glove and sleeve as signed distance fields and meshes them.

    uv run --with numpy --with scipy --with scikit-image python docs/art/vk9/sculpt.py [--draft]

Writes build/vk9/glove_high.npz: a dense mesh in hand space (rest pose from
anatomy.REST) with a surface id per vertex, and the sleeve as a dense grid.
bake.py turns both into the game mesh.
"""
import sys

import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from skimage.measure import marching_cubes

import anatomy as A

STEP = 0.0011 if "--draft" in sys.argv else 0.00055
FABRIC, LEATHER, RUBBER, WEB, CUFF, THREAD, SLEEVE, TIP = range(8)
# how far along each phalanx its armour runs, and where the last one is seamed
ARMOUR = ((0.30, 0.86), (0.20, 0.72), (0.34, 0.86))
TIP_SEAM = 0.20
STRAP = 0.30  # how far down the sleeve
LO = np.array([-0.062, -0.066, -0.098])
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
    """One finger of the glove. Returns distance and what the surface id needs."""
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
        # gloves are flatter than they are wide, most of all the finger pads
        flat = smooth(t, 0.0, 0.45) if i == 2 and name != "thumb" else 0.0 * t
        x, z = q[..., 0] / (1.03 + 0.11 * flat), q[..., 2] / (0.97 - 0.07 * flat)
        side = np.sqrt(x * x + z * z) + 1e-9
        y = q[..., 1] - t * n
        c = np.sqrt(side ** 2 + y * y) - rr
        if i == 2:
            box = (np.abs(x) ** 3 + np.abs(z) ** 3 + np.abs(y * 1.02) ** 3) ** (1 / 3) - rr * 0.97
            c = np.where(t >= 1, box, c * 0.5 + 0.5 * c)
        # padded phalanges, waisted joints
        c = c - 0.0007 * np.exp(-((t - 0.5) / 0.24) ** 2) * (np.abs(y) < 1e-6)
        ang = np.arctan2(x, z)  # 0 on the back of the finger
        # stitched-on armour over the back of each phalanx
        if name != "thumb" or i == 1:
            lo, hi = ARMOUR[i]
            patch = np.maximum(np.abs(t - (lo + hi) / 2) - (hi - lo) / 2, 0) * n + np.maximum(np.abs(ang) - 0.86, 0) * rr
            c = c - 0.0021 * (1 - np.clip(patch / 0.0016, 0, 1) ** 2)
        # seams down both sides, creases on the inside of each joint
        c = c + 0.0005 * np.exp(-((np.abs(ang) - 1.72) * rr / 0.0007) ** 2)
        if i == 2:  # the sewn-on fingertip: a groove all the way round
            c = c + 0.0010 * np.exp(-((t - TIP_SEAM) * n / 0.0008) ** 2)
        if i > 0:
            c = c + 0.0008 * np.exp(-((q[..., 1] - 0.0005) / 0.0012) ** 2) * np.clip(-np.cos(ang), 0, 1)
            c = c + 0.0005 * np.exp(-((np.abs(q[..., 1]) - 0.0028) / 0.0009) ** 2) * np.clip(np.cos(ang), 0, 1)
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
    # fill the hollow of the back of the hand and the heel
    heel, _ = cone(p, (-0.014, 0.012, -0.003), (0.012, 0.012, -0.003), 0.0165, 0.0165)
    palm = smin(palm, heel, 0.012)
    wrist = (np.sqrt((x / 1.22) ** 2 + ((z + 0.001) / 0.90) ** 2) - 0.0250) * 0.95
    wrist = smax(wrist, y - 0.012, 0.010)
    palm = smin(palm, wrist, 0.014)
    body = palm
    near = np.full(x.shape, 1e9, np.float32)
    info = {}
    fingers = np.full(x.shape, 1e9, np.float32)
    for name in A.DIGITS:
        d, seg, along, ang = digit(p, name)
        body = smin(body, d, 0.010 if name == "thumb" else 0.0055)
        # knit the four fingers' own surfaces only through the palm
        if full:
            take = d < near
            near = np.where(take, d, near)
            for k, v in dict(who=A.DIGITS.index(name), seg=seg, along=along, ang=ang).items():
                info[k] = np.where(take, v, info.get(k, 0))
        if name != "thumb":
            fingers = np.minimum(fingers, d)
    out = body
    # knuckle guard: one moulded shell with a dome over each joint
    k = np.full(x.shape, 1e9, np.float32)
    for name in list(A.FINGERS):
        a = np.array(A.FINGERS[name]["at"])
        k = smin(k, np.linalg.norm((p - a - [0, -0.001, 0.0035]) / [1.0, 1.25, 1.0], axis=-1) - 0.0136, 0.0030)
    rim = np.maximum(np.maximum(np.abs(x + 0.0006) - 0.0415, np.abs(y - 0.0855 - 0.10 * x) - 0.0165), -z + 0.0020)
    guard = smax(np.minimum(k, body - 0.0026), rim, 0.0022)
    guard += 0.0006 * np.exp(-((y - 0.0745 - 0.10 * x) / 0.0009) ** 2)
    out = np.where(guard < out, guard, out)
    guard_on = guard <= body + 1e-5
    # back-of-hand panel lines
    lines = np.exp(-((np.abs(x - 0.0005) - 0.018 - 0.06 * (y - 0.03)) / 0.0008) ** 2) * (y > 0.012) * (y < 0.070) * (z > 0.004)
    lines = np.maximum(lines, np.exp(-((z + 0.0015 - 0.05 * x) / 0.0009) ** 2) * (np.abs(x + 0.002) > 0.028) * (y < 0.075) * (y > 0.0))
    out = out + 0.0006 * lines * ~guard_on
    # gauntlet, strap and pull tab
    ring = np.sqrt((x / 1.20) ** 2 + ((z + 0.001) / 0.94) ** 2)
    wrinkle = 0.0006 * np.sin(y * 900 + 2.2 * np.sin(np.arctan2(x, z) * 2)) * np.exp(-((y + 0.004) / 0.012) ** 2)
    cuff = np.maximum(ring - 0.0268 + 0.05 * (y + 0.03) + wrinkle, np.maximum(y + 0.003, -y - 0.060))
    strap = smax(ring - 0.0292 + 0.05 * (y + 0.03), np.abs(y + 0.0245) - 0.0105, 0.0010)
    tab = smax(np.maximum(np.abs(x - 0.012) - 0.0150, np.abs(y + 0.0245) - 0.0085), np.abs(ring - 0.0306 + 0.05 * (y + 0.03)) - 0.0014 + (z < 0) * 0.05, 0.0010)
    out = smin(out, cuff, 0.0015)
    out = np.minimum(out, np.minimum(strap, tab))
    if not full:
        return out
    ids = np.full(x.shape, FABRIC, np.int8)
    finger = near < palm - 0.0005
    ang = np.abs(info["ang"])
    # leather: the whole palm side, a darker hide on the fingertips
    ids[(z < -0.0020 + 0.05 * x) & ~finger] = LEATHER
    ids[finger & (ang > 1.70)] = LEATHER
    ids[finger & (info["seg"] == 2) & (info["along"] > TIP_SEAM)] = TIP
    armour = np.zeros(x.shape, bool)
    for i, (lo, hi) in enumerate(ARMOUR):
        armour |= (info["seg"] == i) & (info["along"] > lo - 0.01) & (info["along"] < hi + 0.01) & ((info["who"] < 4) | (i == 1))
    armour &= finger & (ang < 0.90)
    ids[armour] = RUBBER
    ids[finger & (np.abs(ang - 1.72) < 0.05) & (np.sin(info["along"] * 55) > 0)] = THREAD
    ids[(lines > 0.6) & (np.sin(y * 2600) > 0)] = THREAD
    ids[(cuff < body - 0.0003) | (y < -0.004)] = CUFF
    ids[guard_on & (guard < cuff)] = RUBBER
    ids[strap < cuff] = WEB
    ids[tab < np.minimum(strap, cuff)] = RUBBER
    return out, ids


def sleeve(rows, cols, detail):
    """Forearm in its own bone space, running from the wrist down -Y. A strap,
    a bow and deep folds keep it from reading as a straight pipe."""
    v = np.linspace(0, 1, rows)
    u = np.linspace(0, 1, cols)
    v, u = np.meshgrid(v, u, indexing="ij")
    a = u * 2 * np.pi
    y = -0.050 - 0.50 * v
    r = np.interp(v, [0, 0.03, 0.10, 0.30, 0.62, 1.0], [0.0328, 0.0334, 0.0326, 0.0358, 0.0402, 0.0430])
    # hem
    r = r + 0.0016 * (v < 0.055) - 0.0012 * np.exp(-((v - 0.056) / 0.004) ** 2) * detail
    # cloth bunched behind the hem and either side of the strap, long pulls toward the elbow
    w = 0.0032 * np.sin(38 * v + 1.3 * np.sin(a + 0.6) + 0.9 * np.sin(2 * a)) * np.exp(-((v - 0.13) / 0.085) ** 2)
    w = w + 0.0038 * np.sin(27 * v - 1.9 * np.sin(a - 0.8) + 1.0) * np.exp(-((v - 0.36) / 0.15) ** 2) * (0.6 + 0.4 * np.sin(a))
    w = w + 0.0044 * np.sin(17 * v + 2.4 * np.sin(a + 2.1)) * np.clip((v - 0.45) * 2.4, 0, 1)
    strap = np.clip(1.5 - np.abs(v - STRAP) / 0.018, 0, 1)
    r = r + w * np.clip((v - 0.06) * 25, 0, 1) * (1 - 0.8 * strap) - 0.0022 * strap
    if detail:
        r = r + 0.0008 * np.sin(83 * v + 3.1 * np.sin(2 * a + 1.0) + 2 * np.sin(3 * a)) * np.exp(-((v - 0.16) / 0.12) ** 2) * (1 - strap)
        # felled seam along the outside
        s = np.abs((a - 4.4 + np.pi) % (2 * np.pi) - np.pi) * r
        r = r + (0.0008 * (s < 0.0052) - 0.0008 * np.exp(-((s - 0.0052) / 0.0008) ** 2)) * (1 - strap)
        r = r + 0.0013 * (np.abs(v - STRAP) < 0.021)
    x = np.cos(a) * r * 1.05 + 0.010 * np.sin(np.pi * v)
    z = np.sin(a) * r * 0.97 + 0.016 * np.sin(np.pi * v)
    pos = np.stack([x, y, z], -1).reshape(-1, 3)
    # u runs clockwise seen from the hand; quads wind outward
    i = np.arange((rows - 1) * cols).reshape(rows - 1, cols)[:, :-1].ravel()
    f = np.concatenate([np.column_stack([i, i + 1, i + cols]), np.column_stack([i + 1, i + cols + 1, i + cols])])
    ids = np.where(np.abs(v - STRAP) < 0.021, WEB, SLEEVE).ravel()
    return pos, f, np.column_stack([v.ravel(), u.ravel()]), ids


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
    # marching_cubes' default winding points against the gradient
    c = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    g = np.stack([sample(field, v[f[:, 0]] + e * STEP) - sample(field, v[f[:, 0]] - e * STEP) for e in np.eye(3)], 1)
    if (c * g).sum() < 0:
        f = f[:, ::-1]
    sv, sf, _, sids = sleeve(420, 360, True)
    np.savez(A.OUT / "glove_high.npz", v=v, f=f, ids=ids, sv=sv, sf=sf, sids=sids)
    lv, lf, luv, _ = sleeve(27, 23, False)
    np.savez(A.OUT / "sleeve_low.npz", v=lv, f=lf, uv=luv)
    print("glove", len(v), len(f), "sleeve", len(sv), "ids", np.bincount(ids))
