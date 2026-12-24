"""Sculpts the Thorn growths and bakes them for package.gd.

  blender -b --factory-startup --python-exit-code 1 -P docs/art/growths/sculpt.py -- pod [--draft]

The hive parts are in collider units: the game's sphere is radius 1 round
(0, 1, 0) and the ground crosses at about y = 0.2. The hatchery and the
conduit are in metres round a cylinder of radius 0.9 and height 3.
Writes build/growths/<name>.{json,bin} and <name>_{form,mask}.png.
"""

import heapq
import json
import sys
import time
from math import cos, pi, sin, sqrt, tau
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from field import *  # noqa: E402,F403

REPO = Path(__file__).resolve().parents[3]
OUT = REPO / "build" / "growths"
V = lambda *a: np.array(a, F)


def pack(*a):
    """Columns to points."""
    return np.stack(np.broadcast_arrays(*[np.asarray(x, F) for x in a]), 1)


def polar(p):
    rho = np.hypot(p[:, 0], p[:, 2])
    r = np.hypot(rho, p[:, 1]) + F(1e-6)
    return r, np.arctan2(p[:, 1], rho), np.arctan2(p[:, 2], p[:, 0]), rho


def piece(x, *knots):
    """Smooth interpolation through (x, y) knots."""
    out = np.full(len(x), knots[0][1], F)
    for (a, va), (b, vb) in zip(knots, knots[1:]):
        out = np.where(x > a, lerp(va, vb, step(a, b, x)), out)
    return out


# ---------------------------------------------------------------- parts

def leaf_skin(d, s, u, along, p, seed, rib=0.012, tone=0.5):
    """Growth plates, grain and wear of a chitin leaf. s: -1..1 across."""
    n = noise(p * F(3.1), seed + 2)
    grain = noise(pack(s * 11.0 + seed, along * 2.0, u * 0.7), seed)
    fibre = noise(pack(s * 34.0 + seed, along * 3.5, u), seed + 3)
    grit = noise(p * F(23.0), seed + 5)
    # overlapping plates, pointing up the keel
    f = (along * 2.6 - 0.62 * np.abs(s) + 0.12 * n + 0.07 * grain) % 1.0
    plate = f * step(1.0, 0.9, f)
    keel = np.exp(-np.square(s * 4.2))
    d = d - 0.4 * rib * keel - fine(rib) * (2.3 * plate * (1.0 - 0.45 * np.abs(s)) + 0.55 * grain + 0.45 * fibre + 0.3 * grit)
    lip = step(0.72, 0.9, f) * step(1.0, 0.95, f)
    wear = np.clip(0.55 * lip * (0.6 + 0.8 * n) + 0.3 * keel * plate + 0.22 * np.maximum(fibre, 0) * plate, 0, 1)
    return d, wear, np.clip(tone - 0.28 + 0.42 * plate + 0.25 * grain + 0.25 * n, 0, 1)


def veins(p, seed, f=2.3):
    """Branching vessels under a membrane: 1 on the line."""
    q = p + 0.16 * pack(noise(p * F(2.7), seed), noise(p * F(2.7), seed + 1), noise(p * F(2.7), seed + 2))
    big = np.power(np.clip(1.0 - np.abs(noise(q * F(f), seed + 3)) * 2.1, 0, 1), 5.0)
    small = np.power(np.clip(1.0 - np.abs(noise(q * F(f * 2.4), seed + 4)) * 1.9, 0, 1), 5.0)
    return np.clip(big + 0.55 * small, 0, 1)


def jelly(q, seed, f=1.0):
    """The look of a lit membrane: dark vessels, clouds, and froth caught in it.
    Returns its vessels and its tone."""
    v = veins(q * F(f), seed)
    cloud = noise(q * F(1.9 * f), seed + 5)
    c, _ = cells(q * F(5.0 * f) + F(0.35) * cloud[:, None], seed + 6)
    c2, _ = cells(q * F(12.0 * f), seed + 7)
    few = step(-0.1, 0.35, noise(q * F(2.6 * f), seed + 8))
    froth = few * (0.75 * bump(c - 0.34, 0.075) + 0.25 * step(0.34, 0.2, c)) + (1 - few) * 0.55 * bump(c2 - 0.30, 0.12)
    return v, np.clip(0.60 + 0.38 * cloud - 0.62 * v + 0.42 * froth, 0, 1)


def clasp(q, leaves, seed, half, twist=0.42, crown=0.24, body=0.93, thick=0.075, lap=0.05, flare=0.0, bulge=0.075, tilt=0.0, top=1.42, light=0.62, hide=0.5):
    """An egg held in overlapping leaves. q is relative to its centre, in radii.
    half: knots of the leaf half width (1 = leaves just touch) over latitude."""
    if tilt:
        q = turn(q, "z", tilt)
    r, lat, th, rho = polar(q)
    a = th + twist * lat + 0.05 * np.sin(lat * 3.0 + seed)
    up = step(0.5, 1.5, lat)
    rad = body * (1.0 + crown * up * up + 0.018 * np.sin(3 * th + seed) * np.cos(lat))
    h = (r - rad) * 0.93
    c = np.maximum(rho, 0.02)
    d = np.full(len(q), 9.0, F)
    wear = np.zeros(len(q), F)
    tone = np.zeros(len(q), F)
    glow = np.zeros(len(q), F)
    gap = np.full(len(q), 9.0, F)
    rng = np.random.default_rng(seed)
    base = piece(lat, *half) * pi / leaves
    for l in range(leaves):
        off, wide, tall = rng.uniform(-0.13, 0.13), rng.uniform(0.9, 1.1), rng.uniform(-0.09, 0.07)
        s = wrap(a - tau * l / leaves - off)
        w = base * wide + 0.045 * noise(pack(lat * 3.7, lat * 0 + l * 3.1, lat * 0 + seed), seed) + fine(0.018) * noise(pack(lat * 13.0, lat * 0 + l * 5.7, s * 0), seed + 1)
        w = np.maximum(w * (1.0 - step(top - 0.35 + tall, top + tall, lat)), 0.004)
        x = s / w
        e = (np.abs(s) - w) * c
        gap = np.minimum(gap, e)
        lip = bump(np.abs(x) - 0.95, 0.42)
        keel = np.exp(-np.square(x * 2.6))
        # one edge lies over the next leaf, the other tucks under
        mid = 0.02 + lap * np.clip(x, -1, 1) + 0.035 * lip * step(-0.4, 0.5, lat) + flare * np.square(step(0.75, 1.4, lat))
        half_t = thick * (0.62 + 0.55 * keel + 0.12 * lip) * (1.0 - 0.45 * step(0.9, 1.4, lat))
        soft = 0.8 * half_t   # a rolled lip
        dh = np.abs(h - mid) - half_t + soft
        dl = e + soft
        dd = np.minimum(np.maximum(dh, dl), 0) + np.hypot(np.maximum(dh, 0), np.maximum(dl, 0)) - soft
        dd, we, to = leaf_skin(dd, np.clip(x, -1.2, 1.2), l * 1.0, lat, q, seed + 11 * l, tone=hide)
        # blunt studs down the keel
        stud = keel * np.power(np.clip(np.cos(lat * 9.5 + l), 0, 1), 6) * step(-0.5, 0.1, lat) * (1 - step(0.95, 1.25, lat))
        dd = dd - 0.05 * stud
        near = dd < d
        d = np.where(near, dd, d)
        wear = np.where(near, np.clip(we * step(-0.9, 0.2, lat) + 0.30 * lip * step(0, 0.6, lat) * (0.5 + 0.5 * noise(q * F(9.0), seed + 61)) + 0.8 * stud + 0.55 * step(1.1, 1.4, lat), 0, 1), wear)
        tone = np.where(near, to, tone)
        # light falls on the lips from within and dies away over their edge
        inner = step(0.35, -0.9, (h - mid) / half_t)
        glow = np.where(near, 0.62 * inner * inner * step(0.70, 1.0, np.abs(x)) * step(-0.75, 0.2, lat) * (0.7 + 0.5 * noise(pack(x * 9.0, lat * 12.0, l * 3.0), seed + 60)), glow)
    open_ = step(0.0, 0.16, gap)
    v, wet_ = jelly(q, seed + 40)
    m = h + 0.050 - bulge * open_ - fine(0.024) * v * open_ - fine(0.018) * noise(q * F(6.0), seed + 50) * open_ - fine(0.005) * noise(q * F(17.0), seed + 51) * open_
    leaf = Field(d, 0.0, glow, wear, tone)
    sac = Field(m, 1.0, light * (0.45 + 0.55 * open_) * (1.0 + 0.35 * noise(q * F(3.7), seed + 52)), 0.0, wet_)
    return sac.join(leaf, 0.012), gap


def root_path(a, start, out, reach, rng, r0, r1, sway=0.25, drop=0.9, arch=0.0):
    """From the body, over the ground and steeply into it."""
    y0, rs = start
    b = a + rng.uniform(-sway, sway)
    c = b + rng.uniform(-sway, sway)
    e = lambda ang, rr, y, w: (cos(ang) * rr, y, sin(ang) * rr, w)
    return curve([e(a, rs, y0, r0 * 0.9), e(a, out * 0.93, y0 * 0.72 + arch, r0), e(b, lerp(out, reach, 0.45), 0.3 + arch * 0.5, r0 * 0.82),
                  e(c, reach * 0.93, 0.02, lerp(r0, r1, 0.6)), e(c, reach * 1.04, -drop, r1)], 11)


def arc(path):
    """Where along the path (0..1) its points lie."""
    far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(np.asarray(path)[:, :3], axis=0), axis=1))])
    return far / far[-1]


def limb(p, path, seed, rib=0.012, light=0.0, wear=0.55, tone=0.42, rings=0.0, flat=0.0):
    """A gnarled root or vessel."""
    d, t, a = tube(p, path)
    size = np.interp(t, arc(path), path[:, 3]).astype(F)
    n = noise(pack(np.cos(a) * 2.2, np.sin(a) * 2.2, t * 9.0) + seed, seed)
    ridge = np.cos(a * 4.0 + 5.0 * t + 2.2 * n)
    d = d - size * (fine(0.13) * ridge + fine(0.05) * np.cos(a * 9.0 + 9.0 * t + 4 * n) + 0.16 * n) * (1 - flat) - fine(rib) * 0.5 * noise(p * F(17.0), seed + 1)
    if rings:
        d = d - size * fine(rings) * np.square(np.cos(t * 30.0 + n))
    return Field(d, 0.0, light * np.clip(-ridge, 0, 1), np.clip(wear * np.maximum(ridge, 0) * (0.4 + 0.6 * np.maximum(n, 0)) * step(0.0, 0.3, t), 0, 1), np.clip(tone + 0.3 * n, 0, 1)), t


def mound(p, r, top, seed, lumps=0.09, tone=0.3, ground=0.25):
    """The flesh and turned earth a growth sits in. top: its height at the
    body, r: where it meets the ground."""
    rr = np.hypot(p[:, 0], p[:, 2])
    a = np.arctan2(p[:, 2], p[:, 0])
    flat = pack(p[:, 0], 0.3 * p[:, 1], p[:, 2])
    n = fbm(flat * F(2.3), seed)
    c = creases(flat * F(2.7), seed + 4)
    # matted strands run out from the body and fray the rim
    ridge = np.square(0.5 + 0.5 * np.cos(17 * a + 3.8 * n + 1.6 * rr + seed))
    hair = np.cos(53 * a + 11.0 * n + 4.0 * rr)
    out = step(0.45, 1.0, rr / r)
    x = rr / r * (1.0 - 0.10 * np.cos(5 * a + seed) - 0.07 * np.cos(9 * a + 2 * seed) - 0.14 * n - 0.09 * (ridge - 0.35) * out)
    h = piece(x, (0.0, top), (0.5, top), (1.0, ground + 0.03), (1.20, ground - 0.16), (1.45, ground - 0.55), (2.0, ground - 1.2))
    h = h + lumps * n - (0.02 + fine(0.035)) * c + fine(0.010) * noise(p * F(15.0), seed + 7) + fine(0.022) * noise(p * F(6.0), seed + 8)
    h = h + out * (0.045 * ridge + fine(0.030) * ridge + fine(0.012) * hair)
    return Field((p[:, 1] - h) * 0.72, 0.0, 0.0, np.clip(0.22 * np.maximum(n, 0) + 0.42 * ridge * out * (0.6 + 0.4 * hair), 0, 1), np.clip(tone + 0.35 * n - 0.3 * c + 0.22 * ridge * out + 0.08 * hair, 0, 1))


# ---------------------------------------------------------------- growths

def near(p, centre, reach, fn):
    """Sculpts only the points a form can touch; the rest get a safe distance."""
    v = p - V(*centre)
    r = np.sqrt(np.einsum("ij,ij->i", v, v))
    inside = r < reach
    out = Field((r - reach + 0.35 * reach).astype(F))
    if inside.any():
        f = fn(p[inside])
        for key in ("d",) + Field.KEYS:
            a = np.array(getattr(out, key))
            a[inside] = getattr(f, key)
            setattr(out, key, a)
    return out


def scaled(p, centre, r, fn):
    f = fn((p - V(*centre)) / F(r))
    f.d = f.d * F(r)
    return f


def blade(p, path, across, thick, seed, light=0.0, wear=0.5, cup=0.35):
    """A flat, ribbed leaf along a path. across: its width direction."""
    flat = np.asarray(path, F)
    line = flat.copy()
    line[:, 3] = 0.0
    inside, bound, u, v, tt, _ = trace(p, line, 0.45)
    out = Field(np.maximum(bound - flat[:, 3].max() * 1.1, 0.02).astype(F))
    if not inside.any():
        return out
    q = p[inside]
    w = np.maximum(spline(flat, u)[0][:, 3], 0.004)
    t = np.interp(u, np.arange(len(flat)), arc(flat))
    tt = tt / (np.linalg.norm(tt, axis=1, keepdims=True) + F(1e-9))
    x = np.array(across, F) - tt * (tt @ np.array(across, F))[:, None]
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    y = np.cross(tt, x)
    s = np.einsum("ij,ij->i", v, x) / w
    along = np.einsum("ij,ij->i", v, tt)
    h = np.einsum("ij,ij->i", v, y) + cup * w * s * s   # cupped
    th = np.minimum(thick * (0.5 + 0.7 * np.exp(-np.square(s * 3.0))), w * 0.8)
    soft = 0.45 * th   # its edges are rolled, not cut
    dl = (np.abs(s) - 1.0) * w + soft
    dh = np.abs(h) - th + soft
    dd = np.minimum(np.maximum(dh, dl), 0) + np.sqrt(np.square(np.maximum(dh, 0)) + np.square(np.maximum(dl, 0)) + np.square(np.maximum(np.abs(along) - 0.02, 0))) - soft
    ribs = np.cos(s * 14.0)
    dd = dd - fine(0.22) * th * ribs - fine(0.004) * noise(q * F(19.0), seed)
    n = noise(pack(s * 3.0, t * 6.0, seed), seed)
    for key, val in dict(d=dd, light=light * np.clip(0.35 + 0.65 * np.abs(s), 0, 1) * (1 - 0.6 * np.maximum(ribs, 0)),
                         wear=np.clip(wear * (0.4 * np.maximum(ribs, 0) + 0.8 * step(0.55, 1.0, t) + 0.3 * n), 0, 1), tone=np.clip(0.45 + 0.35 * n, 0, 1)).items():
        a = np.array(getattr(out, key), F)
        a[inside] = val
        setattr(out, key, a)
    return out


def ring(a, r, y, w=None):
    return (cos(a) * r, y, sin(a) * r) + ((w,) if w is not None else ())


def runners(p, low, count, seed, reach, r0, r1, body=(0.62, 0.72), out=0.92, ground=0.25, k=0.07, forks=True, sway=0.3):
    """Roots that leave the body, bow over the ground and plunge into it: a root
    that sinks in slowly shows a ragged edge wherever the ground isn't flat."""
    rng = np.random.default_rng(seed)
    for i in range(count):
        a = tau * i / count + rng.uniform(-0.22, 0.22)
        w = rng.uniform(*r0)
        far = rng.uniform(*reach)
        t = rng.uniform(-sway, sway)
        knee = lerp(out, far, 0.62)
        high = ground + rng.uniform(0.02, 0.08)
        pts = [ring(a, body[1], body[0], w * 0.95), ring(a, out, lerp(ground, body[0], 0.55), w), ring(a + 0.45 * t, knee, high, w * 0.80),
               ring(a + 0.8 * t, lerp(knee, far, 0.6), ground - 0.09, lerp(w, r1, 0.62)), ring(a + t, far, ground - 0.30, r1), ring(a + 1.05 * t, far * 1.02, ground - 0.55, r1 * 0.8)]
        low = low.join(limb(p, curve(pts, 16), seed + i)[0], k)
        if forks and i % 2 == 0:
            b = a + 0.3 * t + rng.choice([-1, 1]) * rng.uniform(0.30, 0.46)
            fork = [ring(a + 0.2 * t, lerp(out, knee, 0.45), lerp(high, body[0], 0.25), w * 0.7), ring(lerp(a, b, 0.7), knee * 1.02, high - 0.01, w * 0.62),
                    ring(b, lerp(knee, far, 0.55), ground - 0.10, w * 0.45), ring(b, lerp(knee, far, 0.8), ground - 0.40, r1 * 0.8)]
            low = low.join(limb(p, curve(fork, 10), seed + 40 + i)[0], k * 0.7)
    return low


def pod(p):
    """A closed, swollen egg straining at its leaves."""
    q = turn(p - V(0.0, 1.0, 0.0), "z", 0.05)
    out, gap = clasp(q, 5, 31, [(-1.2, 1.2), (-0.35, 1.02), (0.25, 0.7), (0.75, 0.74), (1.15, 0.86)])
    low = mound(p, 0.98, 0.54, 3)
    low = runners(p, low, 9, 60, (1.36, 1.72), (0.095, 0.15), 0.035, body=(0.56, 0.66), out=0.88)
    return out.join(low, 0.1)


def swell(centre, out=0.05, open_=0.05, low=-0.35, high=1.2):
    """How far a point moves at the height of the beat: leaves part, the sac swells."""
    def stir(p):
        q = p - V(*centre)
        r, lat, th, rho = polar(q)
        up = step(low, high, lat)[:, None]
        flat = pack(q[:, 0], 0, q[:, 2]) / np.maximum(rho, 0.05)[:, None]
        return out * up * q / r[:, None] + open_ * up * up * flat
    return stir


# centre and radii of each chamber, the axis its fibres wind round and how many bands they form
CHAMBERS = [((-0.28, 0.84, 0.12), (0.68, 0.84, 0.74), (0.35, 1.0, 0.20), 7), ((0.37, 0.92, -0.14), (0.57, 0.78, 0.70), (-0.45, 1.0, -0.15), 6),
            ((-0.38, 1.40, -0.28), (0.47, 0.36, 0.45), (-0.59, -0.15, 0.8), 5), ((0.34, 1.42, 0.30), (0.46, 0.34, 0.44), (-0.65, -0.15, 0.75), 5),
            ((0.03, 0.96, -0.52), (0.58, 0.68, 0.45), (-0.5, 1.0, 0.3), 6), ((0.16, 0.74, 0.52), (0.55, 0.52, 0.43), (0.6, 1.0, -0.2), 6)]


def heart(p):
    """Chambers of living muscle knotted round a light, its vessels running into
    the ground."""
    mid = p - V(0, 1, 0)
    ball, lat, th, rho = polar(mid)
    swirl, small = noise(p * F(1.5), 7), noise(p * F(4.6), 8)
    full = len(p)
    best, second = np.full(full, 9.0, F), np.full(full, 9.0, F)
    turn_, along, poles, mine = (np.zeros(full, F) for _ in range(4))
    d = None
    for i, (c, r, axis, bands) in enumerate(CHAMBERS):
        e = ellipsoid(p, c, r) + F(0.03) * noise(p * F(2.2), 20 + i)
        d = e if d is None else smin(d, e, 0.035)
        axis = V(*axis) / F(np.linalg.norm(axis))
        q = p - V(*c)
        s = q @ axis
        x = np.cross(axis, V(0.3, 0.1, 1.0))
        x /= np.linalg.norm(x)
        fx, fy = q @ x, q @ np.cross(axis, x)
        first = e < best
        second = np.where(first, best, np.minimum(second, e))
        best = np.where(first, e, best)
        turn_ = np.where(first, bands * (np.arctan2(fy, fx) + 0.9 * s + 0.55 * swirl + 0.10 * small) + i, turn_)
        along = np.where(first, s, along)
        poles = np.where(first, step(0.12, 0.40, np.hypot(fx, fy) / max(r)), poles)
        mine = np.where(first, i, mine)
    gap = second - best                       # 0 in the furrow between two chambers
    # bands of muscle, rounded with a crease between them, over fine cross-grained fibre
    furrow = np.square(step(0.26, 0.0, gap))
    band = np.power(np.abs(np.sin(turn_ * 0.5)) + F(1e-4), 0.75) * poles
    fibre = noise(pack(np.cos(turn_ * 0.5) * 5.5, np.sin(turn_ * 0.5) * 5.5, along * 5.0 + mine * 3.7), 18) * poles
    pucker = creases(pack(turn_ * 0.35, along * 8.0, mine * 2.3), 22, 2) * poles - 0.45
    grain = noise(p * F(24.0), 10)
    red = d - (0.016 + fine(0.018)) * (band - 0.5) - fine(0.0045) * fibre - fine(0.012) * pucker * band - fine(0.003) * grain - 0.018 * small + 0.105 * furrow
    # between the chambers the skin is thin: a taut membrane with the light behind it
    core = ellipsoid(p, (0.0, 0.95, 0.0), (0.875, 0.82, 0.875)) + 0.03 * swirl
    v, wet_ = jelly(p, 26, 1.15)
    sag = noise(p * V(3.1, 5.2, 3.1) + 0.4 * swirl[:, None], 30)
    film = core - fine(0.020) * v - 0.022 * sag - fine(0.006) * noise(p * F(15.0), 31)
    open_ = step(-0.012, 0.022, red - film)
    d = smax(smin(red, film, 0.03), ball - 0.995, 0.06)
    # pale fat gathers along the furrows
    lump, _ = cells(p * F(8.5), 27)
    fat = step(0.30, 0.10, gap) * step(-0.15, 0.35, noise(p * F(2.7), 28) + 0.25 * small) * (1 - open_)
    d = d - fat * (0.012 + fine(0.022) * (0.75 - lump))
    seam = step(0.045, 0.0, gap) * (1 - open_) * step(-0.3, 0.3, noise(p * F(3.1), 29))
    out = Field(d, np.maximum(open_, 0.8 * seam), np.clip(open_ * (0.16 + 0.62 * step(0.0, 0.10, red - film)) * (0.85 + 0.35 * sag) + 0.42 * seam, 0, 1),
                np.clip(0.62 * fat * (0.6 + 0.6 * (0.8 - lump)) + 0.10 * np.maximum(fibre, 0) * band, 0, 1),
                np.clip(np.where(open_ > 0.5, wet_, 0.42 + 0.17 * (band - 0.55) + 0.30 * swirl + 0.10 * fibre - 0.12 * pucker * band - 0.22 * furrow + 0.10 * small + 0.25 * fat), 0, 1))
    # coronaries: lit vessels creeping over the muscle, too fine for the mesh itself
    if DETAIL[0]:
        crooked = p + 0.030 * pack(noise(p * F(4.3), 14), noise(p * F(4.3), 15), noise(p * F(4.3), 16))
        m = crooked - V(0, 1, 0)
        on_ball = V(0, 1, 0) + m * (F(0.965) / np.maximum(np.sqrt(np.einsum("ij,ij->i", m, m)), F(0.05)))[:, None]
        on = lambda l, t, w: (0.965 * cos(l) * cos(t), 1 + 0.965 * sin(l), 0.965 * cos(l) * sin(t), w)
        deep_ = np.abs(np.minimum(red, film))
        for j, (l0, t0, dt) in enumerate(((1.10, 0.35, 0.45), (1.0, 1.75, 0.30), (1.15, 2.95, 0.42), (1.0, 4.20, 0.25), (0.9, 5.35, 0.38))):
            ls = np.linspace(l0, -0.65, 7)
            way = lambda i: t0 + dt * i * 0.5 + 0.15 * sin(i * 2.1 + j)
            paths = [curve([on(l, way(i), lerp(0.026, 0.009, i / 6)) for i, l in enumerate(ls)], 26)]
            for i in (1, 2, 4):
                sgn, l, t = 1 if (i + j) % 2 else -1, ls[i], way(i)
                paths.append(curve([on(l, t, 0.016), on(l - 0.13, t + sgn * 0.16, 0.012), on(l - 0.30, t + sgn * 0.26, 0.008), on(l - 0.52, t + sgn * 0.30, 0.003)], 14))
            for k, path in enumerate(paths):
                dd, t, a = tube(on_ball, path, 0.2)
                w = np.interp(t, arc(path), path[:, 3]).astype(F)
                line = step(1.35, 0.55, (dd + w) / w) * step(0.06, 0.03, deep_)
                out.d = out.d - 0.55 * w * np.sqrt(np.clip(1 - np.square((dd + w) / (1.3 * w)), 0, 1)) * step(0.06, 0.03, deep_)
                out.tissue = np.maximum(out.tissue, line)
                out.light = np.maximum(out.light * (1 - line), line * 0.72)
                out.wear = out.wear * (1 - line)
                out.tone = out.tone * (1 - line) + line * (0.80 + 0.2 * small)
    # the great vessels rise out of the muscle, round it and go to ground
    rng = np.random.default_rng(3)
    for j, (a, da, top, w) in enumerate(((0.55, 0.85, 1.62, 0.120), (1.75, -0.45, 1.20, 0.085), (2.75, 0.60, 1.50, 0.105), (3.85, -0.60, 1.66, 0.125), (5.35, 0.45, 1.38, 0.100))):
        far = rng.uniform(1.62, 1.82)
        b = a + da
        shell = lambda y, k: k * sqrt(max(0.05, 1.0 - (y - 1.0) ** 2))
        path = [ring(a - 0.35 * da, shell(top + 0.12, 0.70), top + 0.12, w * 0.6), ring(a - 0.1 * da, shell(top, 0.90), top, w * 0.9), ring(lerp(a, b, 0.25), shell(lerp(top, 0.62, 0.35), 0.96), lerp(top, 0.62, 0.35), w),
                ring(lerp(a, b, 0.62), 0.97, 0.78, w * 1.08), ring(lerp(a, b, 0.9), 0.99, 0.46, w * 1.2), ring(b, 1.17, 0.215, w * 1.0), ring(b + 0.06, lerp(1.17, far, 0.5), 0.12, w * 0.72), ring(b + 0.10, far, 0.0, w * 0.42), ring(b + 0.11, far + 0.07, -0.30, w * 0.25)]
        out = out.join(artery(p, curve(path, 34), 90 + j), 0.055)
        for sgn in (-1, 1):
            c = b + sgn * rng.uniform(0.30, 0.42)
            fork = curve([ring(b, 1.05, 0.33, w * 0.7), ring(lerp(b, c, 0.55), 1.26, 0.17, w * 0.62), ring(c, 1.50, 0.075, w * 0.42), ring(c + sgn * 0.05, 1.68, -0.04, w * 0.28), ring(c + sgn * 0.05, 1.74, -0.30, w * 0.2)], 16)
            out = out.join(artery(p, fork, 110 + 2 * j + sgn), 0.05)
    # one arches over the crown from chamber to chamber
    arch = curve([(-0.44, 1.30, -0.42, 0.10), (-0.40, 1.60, -0.30, 0.135), (-0.20, 1.83, -0.12, 0.145), (0.08, 1.88, 0.04, 0.14), (0.31, 1.74, 0.20, 0.135), (0.40, 1.48, 0.34, 0.125), (0.42, 1.2, 0.42, 0.09)], 30)
    out = out.join(artery(p, arch, 130), 0.06)
    # two torn vessels gape beside it, their lips rolled back
    for j, (c, lean_, to, wide) in enumerate((((-0.30, 1.70, 0.30), 0.50, 2.35, 1.0), ((0.34, 1.66, -0.30), 0.60, -0.75, 0.80))):
        q = turn(turn(p - V(*c), "y", to), "z", -lean_) / F(wide)
        h, rr, aa = q[:, 1], np.hypot(q[:, 0], q[:, 2]), np.arctan2(q[:, 2], q[:, 0])
        lip = 0.012 * np.cos(3 * aa + 1 + j) + 0.007 * np.cos(7 * aa)
        outer = piece(h, (-0.85, -0.30), (-0.38, 0.36), (-0.10, 0.205), (0.02, 0.195), (0.10, 0.225)) + lip
        bore = piece(h, (-0.32, 0.02), (-0.10, 0.10), (0.04, 0.125), (0.13, 0.165)) + lip
        dd = smax(smax((rr - outer) * 0.9, h - 0.105 - 0.6 * lip, 0.075), bore - rr, 0.055)
        fold = np.cos(9 * aa + 3 * h)
        dd = dd - fine(0.006) * np.cos(h * 70 + 2 * small) - fine(0.006) * fold - 0.008 * small
        hole = step(0.045, -0.01, rr - bore)
        mouth = Field(dd * F(wide), hole, hole * (0.35 + 0.5 * step(0.05, -0.18, h)), 0.40 * bump(rr - 0.19, 0.06) * step(-0.02, 0.08, h) * (1 - hole), np.clip(0.52 + 0.2 * small - 0.25 * hole * fold, 0, 1))
        out = out.join(mouth, 0.07)
    low = mound(p, 0.98, 0.30, 23, lumps=0.05, tone=0.36, ground=0.14)
    return out.join(low, 0.12)


def artery(p, path, seed):
    """A great vessel: smooth and round, with soft swellings along it."""
    d, t, a = tube(p, path)
    size = np.interp(t, arc(path), path[:, 3]).astype(F)
    n = noise(pack(np.cos(a) * 1.3, np.sin(a) * 1.3, t * 13.0) + seed, seed)
    fibre = noise(pack(np.cos(a) * 5.0, np.sin(a) * 5.0, t * 11.0), seed + 1)
    v = np.power(np.clip(1 - np.abs(noise(pack(np.cos(a) * 1.8, np.sin(a) * 1.8, t * 16.0), seed + 2)) * 3.0, 0, 1), 3)
    d = d - size * (0.09 * n + fine(0.045) * np.cos(t * 150.0 + 3 * n) + fine(0.05) * fibre + fine(0.08) * v)
    return Field(d, 0.0, 0.0, np.clip(0.34 * np.maximum(n + 0.2, 0) + 0.2 * np.maximum(fibre, 0), 0, 1), np.clip(0.52 + 0.26 * n + 0.14 * fibre - 0.25 * v, 0, 1))


def heart_stir(p):
    q = p - V(0, 1, 0)
    r, lat, th, rho = polar(q)
    up = step(-0.8, 0.0, lat)[:, None]
    # a wringing squeeze: the waist draws in, the crown lifts, chambers bulge
    lobes = np.cos(2 * th + 1.0)[:, None]
    return up * (q / r[:, None]) * (0.045 + 0.065 * lobes) + up * pack(-q[:, 2], 0, q[:, 0]) * 0.09


def alarm(p):
    """A horn on a breathing sac, waiting to be blown."""
    y = p[:, 1]
    # it cranes its neck to listen
    bend = 0.16 * np.square(np.clip(y - 0.9, 0, 2))
    q = pack(p[:, 0] - bend, y + 0.22 * p[:, 0] * step(1.2, 1.9, y), p[:, 2] - 0.45 * bend)
    y = q[:, 1]
    rho = np.hypot(q[:, 0], q[:, 2])
    th = np.arctan2(q[:, 2], q[:, 0])
    small = noise(p * F(3.1), 9)
    ribs = 9
    prof = piece(y, (-0.6, 0.45), (0.25, 0.66), (0.74, 0.91), (1.04, 0.86), (1.34, 0.58), (1.50, 0.43), (1.62, 0.43), (1.80, 0.59), (1.93, 0.73), (2.0, 0.77))
    slope = piece(y, (0.2, 0.9), (0.70, 0.9), (1.15, 0.70), (1.45, 0.88), (1.65, 0.75), (1.95, 0.60))
    fold = np.cos(ribs * th + 0.7 * np.sin(y * 2.6))
    sac, bell = step(1.44, 0.95, y), step(1.50, 1.70, y)
    # the sac is drawn in between its ribs, the bell is ribbed like a trumpet flower
    amp = 0.012 + 0.052 * sac + 0.022 * bell
    wall = (rho - prof - amp * (np.sqrt(np.abs(0.5 + 0.5 * fold)) * 2 - 1.15)) * slope
    grain = noise(pack(np.cos(th) * 5, np.sin(th) * 5, y * 1.6), 5)
    neck = bump(y - 1.50, 0.24)
    hoops = np.cos(y * 62.0 + 2.0 * grain)
    wall = wall - fine(0.011) * hoops * neck - fine(0.009) * grain - fine(0.004) * noise(p * F(18), 6) * (1 - bell) - 0.012 * small * sac
    edge = 1.90 + 0.028 * np.cos(ribs * th) + 0.02 * np.cos(4 * th + 1) - 0.05 * step(0.60, 0.80, rho)
    bore = rho - piece(y, (1.26, 0.02), (1.42, 0.24), (1.60, 0.33), (1.80, 0.50), (1.93, 0.645), (2.0, 0.70)) + 0.018 * fold * bell
    d = smax(smax(wall, -bore * slope, 0.05), y - edge, 0.05)
    inside = step(0.035, -0.01, bore) * step(1.18, 1.30, y)
    # lit slits between the ribs of the sac; the whole bell is a taut lit skin over dark ribs
    slit = np.power(np.clip(0.5 - 0.5 * fold, 0, 1), 5) * step(0.42, 0.62, y) * step(1.36, 1.10, y)
    skin = bell * step(0.75, 0.25, 0.5 + 0.5 * fold) * (1 - inside)
    v, wet_ = jelly(q, 55, 1.5)
    throat = step(1.62, 1.35, y)
    tissue = np.clip(np.maximum(np.maximum(inside, step(0.25, 0.6, slit)), step(0.15, 0.55, skin)), 0, 1)
    light = inside * (0.42 + 0.42 * throat + 0.16 * np.cos(y * 38.0)) + (1 - inside) * (0.62 * slit + 0.50 * skin + 0.16 * bell)
    lip = bump(y - edge, 0.05) * bell
    out = Field(d, tissue, np.clip(light, 0, 1), np.clip(0.45 * lip * (1 - 0.5 * inside) + (1 - tissue) * (0.42 * np.maximum(fold, 0) * bell + 0.30 * np.maximum(fold, 0) * sac * (0.5 + 0.5 * grain) + 0.35 * neck * np.maximum(hoops, 0)), 0, 1),
                np.clip(np.where(tissue > 0.5, wet_, 0.36 + 0.22 * grain + 0.20 * fold * sac + 0.15 * small), 0, 1))
    rng = np.random.default_rng(8)
    tip = lambda a: (-sin(a), 0, cos(a))
    for j in range(ribs):   # dark scales clasp the foot of the sac
        a = tau * j / ribs + rng.uniform(-0.06, 0.06)
        h_ = rng.uniform(0.98, 1.16)
        pts = [ring(a, 0.70, 0.36, 0.20), ring(a, 0.90, 0.60, 0.25), ring(a, 0.965, lerp(0.60, h_, 0.6), 0.19), ring(a, 1.0, h_, 0.02)]
        out = out.join(blade(p, curve(pts, 12), tip(a), 0.045, 40 + j, light=0.0, wear=0.45, cup=0.25), 0.03)
    low = mound(p, 1.0, 0.52, 13, lumps=0.05, ground=0.36)
    low = runners(p, low, 7, 160, (1.35, 1.75), (0.08, 0.12), 0.03, body=(0.54, 0.62), out=0.88, ground=0.36)
    out = out.join(low, 0.08)
    out.d = out.d * F(0.85)
    return out


def alarm_stir(p):
    y = p[:, 1]
    rho = np.maximum(np.hypot(p[:, 0], p[:, 2]), 0.05)
    flat = pack(p[:, 0], 0, p[:, 2]) / rho[:, None]
    sac = bump(y - 0.80, 0.50) * step(0.40, 0.6, y)
    bell = step(1.50, 1.95, y)
    return flat * (0.08 * sac + 0.13 * bell)[:, None] + pack(0, 0.06 * step(0.9, 1.7, y), 0)


def seed(p):
    """A scorched husk that came down hard and split."""
    q = turn(turn(p - V(0.0, 1.0, 0.0), "z", 0.38), "x", -0.16)
    r, lat, th, rho = polar(q)
    c = np.maximum(rho, 0.03)
    # it struck on one side: flattened there, scorched all round the blow
    way = np.array([0.42, -0.30, -0.86], F)
    hit_ = (q @ way) / r
    egg = 0.945 + 0.035 * np.cos(3 * th + 1) * np.cos(lat) + 0.10 * np.square(step(0.9, 1.5, lat)) - 0.085 * np.square(step(0.45, 1.0, hit_)) - 0.03 * noise(q * F(1.5), 40)
    h = r - egg
    warp = 0.30 * pack(noise(q * F(2.3), 1), noise(q * F(2.3), 2), noise(q * F(2.3), 3)) + 0.07 * pack(noise(q * F(7.0), 1), noise(q * F(7.0), 2), noise(q * F(7.0), 3))
    # broad plates over the nose, small ones up by the stubs
    grow_ = F(0.62) + F(0.62) * step(-0.6, 0.9, q[:, 1] - 0.7 * hit_)
    f1, edge = cells(q * V(2.7, 1.25, 2.7) * grow_[:, None] + 1.35 * warp, 4)
    crack = step(0.05 + 0.06 * step(-0.2, 0.5, noise(q * F(1.7), 18)), 0.01, edge)
    flute = np.cos(17 * th + 2.6 * noise(q * F(2.0), 6) + 3.0 * lat)
    ash = noise(q * F(7.0), 7)
    pit = np.square(np.clip(noise(q * F(11.0), 19), 0, 1))
    scale = noise(pack(th * 6.0, lat * 3.0, 0 * th), 20)
    # charred timber: the plates are crazed, and ash lies on some of the scales
    c2, e2 = cells(q * V(10.0, 6.5, 10.0) + 1.6 * warp, 31)
    craze = step(0.11, 0.0, e2) * step(-0.45, 0.15, noise(q * F(2.9), 32) + 0.25)
    grey = np.clip(0.5 + 0.9 * noise(q * F(2.1), 33), 0, 1) * np.clip(1.25 - 1.6 * c2, 0, 1)
    # soot, streaming back from the blow
    soot = step(-0.10, 0.55, hit_ + 0.30 * noise(pack(th * 3.0, lat * 1.2, 0 * th), 41))
    # two splits: the great one from the crown down, a second behind it
    def split(t0, w0, lo, hi, bow, k):
        t = wrap(th - t0 - bow * np.sin(lat * 2.0))
        jag = 0.07 * noise(pack(lat * 5.0, k, 0), 12) + fine(0.04) * noise(pack(lat * 14.0, k, np.sign(t)), 13)
        w = (w0 + jag) * step(lo, lo + 0.75, lat) * (1.0 - 0.7 * step(hi - 0.5, hi, lat))
        return np.where(lat > lo, (np.abs(t) - np.maximum(w, 0.0)) * c, 0.3), step(lo, lo + 0.5, lat)
    s1, l1 = split(1.15, 0.42, -0.45, 1.75, 0.22, 3.0)
    s2, l2 = split(4.1, 0.19, -0.1, 1.5, -0.3, 8.0)
    s = np.minimum(s1, s2)
    deep_ = np.maximum(l1, l2)
    peel = 0.115 * bump(s - 0.06, 0.26) * deep_ * (0.7 + 0.8 * noise(pack(lat * 3, 5, 0), 14))
    husk_r = 0.045 - (0.02 + fine(0.075)) * crack * step(0.0, 0.1, s) + peel + fine(0.020) * flute * np.cos(lat) + 0.02 * noise(q * F(4.0), 8) + fine(0.012) * noise(q * F(15.0), 9) - fine(0.035) * pit + fine(0.012) * scale + 0.018 * (1 - np.clip(f1 * 1.6, 0, 1)) - fine(0.016) * craze + fine(0.010) * (0.5 - c2)
    v, wet_ = jelly(q, 71, 0.9)
    pulp_r = -0.10 + 0.11 * step(0.0, 0.32, -s) + fine(0.03) * v + 0.030 * np.cos(9 * lat + 4 * noise(q * F(2.5), 15)) + fine(0.014) * noise(q * F(7.0), 16)
    inside = step(0.015, -0.015, s)
    d = (h - lerp(husk_r, pulp_r, inside)) * 0.85
    vent = crack * step(-0.1, 0.35, noise(q * F(1.7), 18)) * (1 - inside)
    edge_ = bump(s - 0.02, 0.05) * deep_ * (1 - inside)
    out = Field(d, np.clip(inside + 0.9 * vent, 0, 1), np.clip(inside * (0.45 + 0.5 * step(0.02, 0.25, -s)) + 0.95 * np.power(vent, 1.6) + 0.35 * edge_, 0, 1),
                np.clip((0.75 * np.maximum(ash + 0.25, 0) * (0.25 + 0.75 * np.maximum(flute, 0)) * (1 - pit) + 0.35 * bump(edge - 0.12, 0.07) + 0.42 * grey * (1 - craze) + 0.75 * bump(s - 0.05, 0.10) * deep_) * (1 - inside), 0, 1),
                np.clip(np.where(inside > 0.5, wet_, 0.46 + 0.35 * noise(q * F(2.6), 17) + 0.18 * flute + 0.2 * f1 - 0.5 * pit - 0.45 * craze + 0.25 * grey - 0.42 * soot), 0, 1))
    out.wear = out.wear * (1 - 0.75 * soot)
    # stubs of the tendrils that burned off on the way down
    rng = np.random.default_rng(12)
    inv = lambda v: turn(turn(np.array([v], F), "x", 0.16), "z", -0.38)[0]
    for j in range(5):
        a = tau * j / 5 + rng.uniform(-0.3, 0.3)
        b = [inv(np.array(ring(a, 0.45, 0.80), F)), inv(np.array(ring(a, 0.52, 1.12), F)), inv(np.array(ring(a + 0.3, 0.50 + rng.uniform(0, 0.2), rng.uniform(1.3, 1.6)), F))]
        path = curve([(*(b[0] + V(0, 1, 0)), 0.13), (*(b[1] + V(0, 1, 0)), 0.085), (*(b[2] + V(0, 1, 0)), 0.02)], 7)
        out = out.join(limb(p, path, 130 + j, wear=0.9, tone=0.3)[0], 0.06)
    # turned earth: a crater lip thrown up ahead of the fall, in clods
    line = 0.19
    ang = np.arctan2(p[:, 2], p[:, 0])
    rr = np.hypot(p[:, 0], p[:, 2])
    flat = pack(p[:, 0], 0.4 * p[:, 1], p[:, 2])
    n = fbm(flat * F(2.6), 21)
    clod, ce = cells(flat * F(4.6), 22)
    big_, be = cells(flat * F(2.5), 25)
    ahead = 0.5 + 0.5 * np.cos(ang - 3.3)
    thrown = 0.5 + 0.5 * np.cos(7 * ang + 2.5 * n)
    lipr = 0.98 + 0.06 * np.cos(3 * ang + 1) + 0.07 * n
    # one heap, highest ahead of the seed, that goes under the ground all round
    rim_ = rr / (1.0 + 0.12 * thrown + 0.10 * n + 0.12 * ahead)
    earth = line + piece(rim_, (0.5, 0.08), (0.85, 0.08), (1.10, 0.00), (1.30, -0.13), (1.75, -0.19), (2.05, -0.6)) + (0.02 + 0.10 * ahead) * bump(rr - lipr, 0.30)
    crumb, _ = cells(flat * F(11.0) + F(0.4) * n[:, None], 28)
    earth = earth + step(0.6, 0.9, rr) * step(1.55, 1.20, rim_) * (0.13 * step(0.0, 0.30, be) * (0.72 - big_) + (0.03 + fine(0.05)) * (0.55 - clod)) + fine(0.030) * (0.6 - crumb) + fine(0.016) * noise(p * F(14.0), 23) + fine(0.010) * noise(p * F(31.0), 24)
    low = Field((p[:, 1] - earth) * 0.6, 0.0, 0.0, np.clip(0.30 * step(0.45, 0.1, clod) * (0.5 + 0.5 * noise(p * F(9.0), 26)), 0, 1), np.clip(0.58 + 0.30 * n + 0.25 * (0.5 - crumb) + 0.2 * noise(p * F(19.0), 27) - 0.25 * step(0.2, 0.0, ce) - 0.25 * step(0.15, 0.0, be), 0, 1))
    # clods that rolled off it, the big ones first to stop
    for j in range(44):
        a, size = tau * (j * 0.618034 + rng.uniform(-0.03, 0.03)), rng.uniform(0.06, 0.10) + 0.09 * rng.uniform(0, 1) ** 3
        rad = lerp(1.06, 1.80 - size, (j / 43) ** 0.8)
        c = ring(a, rad, line + rng.uniform(-0.30, 0.20) * size)
        lump = lambda q, c=c, size=size: Field(ellipsoid(q, c, (size * 1.15, size * 0.8, size)) - (0.18 + fine(0.10)) * size * noise(q * F(0.55 / size) + F(j), 29) - fine(0.012) * noise(q * F(17.0), 23), 0.0, 0.0, 0.0, np.clip(0.60 + 0.3 * noise(q * F(9.0), 30), 0, 1))
        low = low.join(near(p, c, 2.5 * size, lump), 0.03)
    for j, (a, rad, up, size) in enumerate(((0.3, 1.30, 0.42, 1.0), (1.25, 1.42, 0.55, 0.7), (2.5, 1.36, 0.50, 0.95), (3.9, 1.44, 0.45, 0.8), (5.2, 1.34, 0.60, 1.1))):
        # shell thrown off, lying a third deep where it fell
        tw = rng.uniform(-0.6, 0.6)
        run_ = lambda k: (cos(a) * rad + cos(a + tw) * k * size, line - 0.09 + up * k * size * 0.8, sin(a) * rad + sin(a + tw) * k * size)
        pts = [(*run_(-0.08), 0.13 * size), (*run_(0.12), 0.19 * size), (*run_(0.32), 0.15 * size), (*run_(0.46), 0.05 * size)]
        low = low.join(blade(p, curve(pts, 9), (-sin(a + tw), 0.25, cos(a + tw)), 0.060 * size, 140 + j, wear=0.4, cup=0.45), 0.02)
    return out.join(low, 0.03)


def egg_cluster(p, items, seed):
    out = None
    for i, (c, r, leaves, half, kw) in enumerate(items):
        def one(q, kw=kw, leaves=leaves, half=half, i=i, r=r):
            kw = dict(kw)
            hollow = kw.pop("hollow", False)
            tip = kw.pop("lean", (0.0, 0.0))
            q = turn(turn(q, "z", tip[0]), "x", tip[1])
            f, gap = clasp(q, leaves, seed + i * 7, half, **kw)
            if hollow:   # hatched: an empty cup with torn sheets in it
                rr, lat, th, rho = polar(q)
                cup = np.sqrt(np.square(q[:, 0]) + np.square((q[:, 1] - 0.62) * 0.80) + np.square(q[:, 2])) - 0.80
                cup = cup - 0.03 * np.cos(6 * th) - 0.02 * noise(q * F(5), seed)
                f.d = smax(f.d, -cup, 0.03)
                inn = step(0.06, 0.0, cup)
                f.tissue = np.maximum(f.tissue * (1 - inn), inn)
                f.light = np.clip(f.light * (1 - inn) + inn * 0.34, 0, 1)
                f.tone = np.clip(f.tone * (1 - inn) + inn * 0.25, 0, 1)
            return f
        kw.setdefault("hide", 0.74)
        kw.setdefault("light", 0.85)
        f = near(p, c, 1.75 * r, lambda q, c=c, r=r, one=one: scaled(q, c, r, one))
        out = f if out is None else out.join(f, 0.03)
    return out


TIGHT = [(-1.2, 1.25), (-0.3, 1.1), (0.3, 0.92), (0.8, 0.93), (1.2, 1.0)]
READY = [(-1.2, 1.2), (-0.35, 1.0), (0.25, 0.66), (0.75, 0.70), (1.15, 0.84)]
WIDE = [(-1.2, 1.2), (-0.35, 1.0), (0.2, 0.74), (0.7, 0.60), (1.15, 0.5)]


def hatchery(p):
    """A clutch of every age on one fleshy mound."""
    y = p[:, 1]
    rho = np.hypot(p[:, 0], p[:, 2])
    th = np.arctan2(p[:, 2], p[:, 0])
    n = fbm(p * F(1.9), 33)
    prof = piece(y, (-0.4, 1.32), (0.06, 1.12), (0.4, 0.90), (1.1, 0.82), (1.75, 0.70), (2.2, 0.46), (2.6, 0.2))
    fold = np.cos(8 * th + 2.6 * y + 1.8 * n)
    d = (rho - prof - 0.045 * fold - 0.10 * n) * 0.85
    d = smax(d, y - 2.45, 0.2)
    # stringy flesh, puckered where it is drawn tight
    string = noise(pack(np.cos(th + 0.25 * n) * 9.0, np.sin(th + 0.25 * n) * 9.0, y * 1.7), 36)
    pucker = creases(p * V(5.0, 2.6, 5.0), 37, 2)
    d = d - fine(0.012) * noise(p * F(9.0), 34) - fine(0.020) * string - fine(0.016) * (0.4 - pucker) - fine(0.004) * noise(p * F(27.0), 38)
    gut = np.power(np.clip(-fold, 0, 1), 3.0)
    v, wet_ = jelly(p, 39, 1.3)
    skin = step(0.35, 0.75, gut)
    out = Field(d - fine(0.012) * v * skin, skin, 0.55 * gut * step(0.15, 0.6, y), np.clip(0.30 * np.maximum(fold, 0) * step(0.0, 0.5, noise(p * F(7.0), 35)) + 0.22 * np.maximum(string, 0) * (1 - skin), 0, 1),
                np.clip(np.where(skin > 0.5, wet_, 0.34 + 0.22 * fold + 0.25 * n + 0.26 * string - 0.22 * pucker), 0, 1))
    items = [((0.04, 2.32, -0.02), 0.62, 5, READY, dict(lean=(0.10, -0.06), crown=0.2)),
             (ring(0.35, 0.46, 1.42), 0.45, 5, READY, dict(lean=(0.42, 0.10), twist=-0.4)),
             (ring(2.5, 0.47, 1.50), 0.43, 4, TIGHT, dict(lean=(-0.35, 0.28))),
             (ring(4.4, 0.45, 1.36), 0.50, 5, WIDE, dict(lean=(-0.20, -0.55), hollow=True, flare=0.5, top=1.18)),
             (ring(1.45, 0.60, 0.80), 0.33, 4, TIGHT, dict(lean=(0.08, 0.5))),
             (ring(3.45, 0.62, 0.82), 0.31, 4, TIGHT, dict(lean=(-0.5, -0.15), twist=-0.5)),
             (ring(5.5, 0.60, 0.72), 0.34, 5, READY, dict(lean=(0.35, -0.4))),
             (ring(0.55, 0.78, 0.40), 0.24, 4, TIGHT, dict(lean=(0.5, 0.3))),
             (ring(2.55, 0.80, 0.36), 0.22, 4, TIGHT, dict(lean=(-0.5, 0.4))),
             (ring(4.35, 0.80, 0.38), 0.25, 4, TIGHT, dict(lean=(-0.2, -0.6)))]
    out = out.join(egg_cluster(p, items, 210), 0.06)
    rng = np.random.default_rng(9)
    for j in range(6):   # sinews holding the clutch to the mound
        a = tau * j / 6 + 0.5 + rng.uniform(-0.2, 0.2)
        b = a + rng.choice([-1, 1]) * rng.uniform(0.5, 0.9)
        path = curve([ring(a, 1.72 + rng.uniform(-0.1, 0.2), -0.55, 0.04), ring(a, 1.42, -0.03, 0.10), ring(lerp(a, b, 0.2), 0.98, 0.32, 0.12), ring(lerp(a, b, 0.55), 0.80, 0.98, 0.085),
                      ring(lerp(a, b, 0.85), 0.62, 1.62, 0.07), ring(b, 0.48, 2.1, 0.03)], 16)
        out = out.join(limb(p, path, 230 + j, wear=0.5)[0], 0.06)
    low = mound(p, 1.22, 0.14, 36, lumps=0.05, ground=0.0)
    return out.join(low, 0.14)


def clutch_stir(p):
    move = np.zeros((len(p), 3), F)
    for c, r, w in (((0.04, 2.32, -0.02), 0.62, 1.0), (ring(0.35, 0.46, 1.42), 0.45, 0.8), (ring(5.5, 0.60, 0.72), 0.34, 0.7)):
        q = p - V(*c)
        rr = np.sqrt(np.einsum("ij,ij->i", q, q))
        k = step(1.35 * r, 0.95 * r, rr) * step(-0.4 * r, 0.6 * r, q[:, 1]) * w
        move += (0.07 * r * k / np.maximum(rr, 0.05))[:, None] * q
    return move


def conduit(p):
    """Roots braided into one trunk round the light they carry."""
    y = p[:, 1]
    rho = np.hypot(p[:, 0], p[:, 2])
    v, wet_ = jelly(p, 90)
    core = (rho - piece(y, (0.0, 0.62), (1.2, 0.56), (1.9, 0.52), (2.2, 0.3))) * 0.9 - 0.02 * noise(p * F(6), 91)
    core = smax(core, y - 2.3, 0.1)
    out = Field(core, 1.0, 0.55 + 0.3 * np.cos(y * 9.0 + 2 * noise(p * F(2), 92)), 0.0, wet_)
    bulb = ellipsoid(p, (0.0, 2.42, 0.0), (0.66, 0.66, 0.66)) - fine(0.02) * v - fine(0.012) * noise(p * F(7), 93)
    out = out.join(Field(bulb, 1.0, 0.85, 0.0, wet_), 0.05)
    rng = np.random.default_rng(4)
    for j in range(6):
        a0 = tau * j / 6
        w = rng.uniform(0.27, 0.33)
        tw = 0.62
        lift = rng.uniform(-0.1, 0.12)
        def at_(yy, r, ww, a0=a0):
            return ring(a0 + tw * yy, r, yy, ww)
        far = rng.uniform(1.75, 2.3)
        b = a0 - rng.uniform(0.05, 0.4)
        path = curve([ring(b, far * 1.05, -0.7, 0.07), ring(b, far, -0.04, 0.11), ring(lerp(b, a0, 0.5), lerp(far, 0.9, 0.5), 0.1, 0.17), ring(a0, 0.86, 0.32, w * 0.85),
                      at_(0.85, 0.57, w), at_(1.45, 0.52, w * 0.93), at_(1.95, 0.60, w * 0.74), at_(2.42, 0.74, w * 0.55), at_(2.85 + lift, 0.62, w * 0.36), at_(3.25 + lift, 0.36, 0.02)], 26)
        l, t = limb(p, path, 240 + j, rib=0.016, wear=0.6, tone=0.45, rings=0.05)
        out = out.join(l, 0.045, seam=0.0)
        if j % 2 == 0:   # side roots
            c = b + rng.choice([-1, 1]) * rng.uniform(0.35, 0.6)
            out = out.join(limb(p, curve([ring(lerp(b, a0, 0.5), 1.05, 0.2, 0.12), ring(c, 1.5, 0.05, 0.085), ring(c, 1.95, -0.03, 0.05), ring(c, 2.1, -0.6, 0.03)], 9), 260 + j)[0], 0.06)
    for j, (h0, r) in enumerate(((0.98, 0.80), (1.80, 0.80))):   # sinew lashings
        a = np.arctan2(p[:, 2], p[:, 0])
        for k in range(3):
            yy = h0 + 0.10 * k + 0.09 * np.sin(a + 2.1 * k + j) + 0.03 * np.sin(5 * a + k)
            lash = np.hypot((rho - r - 0.02 * np.cos(6 * (a - tw * h0))) * 0.8, y - yy) - 0.038 - fine(0.012) * noise(p * F(9), 270 + k)
            out = out.join(Field(lash, 0.0, 0.0, 0.45, 0.7), 0.05)
    low = mound(p, 1.15, 0.12, 95, lumps=0.05, ground=0.0)
    return out.join(low, 0.12)


def bulb_stir(p):
    q = p - V(0, 2.42, 0)
    r = np.sqrt(np.einsum("ij,ij->i", q, q))
    return (0.05 * step(1.0, 0.6, r) * step(1.9, 2.5, p[:, 1]) / np.maximum(r, 0.05))[:, None] * q


def leather(p, squash=1.0, lean_=0.0, dent=0.0, seed_=300, whole=True):
    """A nest egg's skin: radius 1, sunk a little, its crown puckered shut."""
    y = p[:, 1]
    q = turn(p - V(0, 0.92 * squash, 0), "z", lean_) / V(1.0, 1.36 * squash, 1.0)
    r, lat, th, rho = polar(q)
    n = noise(q * F(1.6), seed_)
    sag = step(0.5, -0.9, lat)
    rad = 0.94 + 0.05 * n + 0.07 * sag - 0.05 * step(0.6, 1.3, lat)
    if dent:
        rad = rad - dent * bump(np.hypot(wrap(th - 0.6) * np.cos(lat), lat - 0.45), 0.8)
    seam = np.exp(-np.square(np.sin(2 * th + 0.5 * np.sin(lat * 2)) * np.maximum(rho, 0.02) * 7.0)) * step(0.35, 0.95, lat)
    pucker = np.cos(13 * th + 2 * n) * step(0.45, 1.1, lat)
    wrinkle = creases(q * V(2.2, 7.0, 2.2) + 0.5 * pack(n, n, n), seed_ + 2)
    fine_ = noise(q * F(14.0), seed_ + 4)
    rad = rad + (0.03 if whole else 0) * step(0.75, 1.1, lat) - 0.06 * seam - fine(0.045) * wrinkle * step(0.9, 0.1, lat) + fine(0.02) * pucker + fine(0.012) * fine_ - 0.10 * bump(rho, 0.20) * step(0.8, 1.2, lat)
    d = (r - rad) * 0.86
    v = veins(q, seed_ + 6, 1.7)
    thin = step(0.10, 0.45, noise(q * F(1.35) + 4.0, seed_ + 9) + 0.25 * np.cos(lat * 2.0) - 0.15) * step(0.95, 0.5, lat) * step(-0.75, -0.3, lat)
    f = Field(d, 0.85 * thin, np.clip(0.36 * thin * (0.6 + 0.4 * (1 - v)) + 0.26 * seam, 0, 1), np.clip(0.4 * np.maximum(pucker, 0) + 0.25 * np.maximum(fine_, 0), 0, 1) * (1 - thin),
              np.clip(np.where(thin > 0.5, 1 - 0.8 * v, 0.55 + 0.3 * n - 0.5 * wrinkle + 0.2 * fine_), 0, 1))
    rr = np.hypot(p[:, 0], p[:, 2])
    a = np.arctan2(p[:, 2], p[:, 0])
    foot = piece(rr, (0.6, 0.42), (1.0, 0.16), (1.35, 0.0), (1.8, -0.5)) + 0.13 * np.cos(5 * a + seed_) * step(0.8, 1.3, rr) + 0.08 * noise(p * F(2.3), seed_ + 11) + fine(0.02) * noise(p * F(9.0), seed_ + 12)
    slime = Field((y - foot) * 0.7, 0.0, 0.0, 0.1, np.clip(0.25 + 0.4 * noise(p * F(2.5), seed_ + 13), 0, 1))
    return f.join(slime, 0.16), q


def egg_whole(p):
    return leather(p)[0]


def egg_slack(p):
    return leather(p, 0.80, 0.20, 0.34, 320)[0]


def egg_hatched(p):
    """Burst from the crown, its sheets peeled back."""
    f, q = leather(p, 0.86, -0.07, 0.0, 340, False)
    y = p[:, 1]
    th = np.arctan2(p[:, 2], p[:, 0])
    rim = 1.42 + 0.16 * np.cos(4 * th + 0.4) + 0.05 * np.cos(9 * th) + fine(0.03) * noise(pack(np.cos(th) * 6, np.sin(th) * 6, 0), 5)
    cup = np.sqrt(np.square(q[:, 0]) + np.square((q[:, 1] - 0.45) * 0.72) + np.square(q[:, 2])) - 0.84 - fine(0.03) * noise(p * F(4), 7)
    f.d = smax(smax(f.d, y - rim, 0.05), -cup, 0.05)
    inn = step(0.10, 0.0, cup)
    f.tissue = np.maximum(f.tissue * (1 - inn), inn)
    f.light = np.clip(f.light * (1 - inn) * 0.4 + inn * 0.20, 0, 1)
    f.tone = np.clip(f.tone * (1 - inn) + inn * (0.35 + 0.4 * noise(p * F(4), 8)), 0, 1)
    rng = np.random.default_rng(6)
    for j in range(4):
        a = tau * j / 4 + 0.35 + rng.uniform(-0.15, 0.15)
        o = rng.uniform(1.25, 1.55)
        pts = [ring(a, 0.80, 1.10, 0.42), ring(a, 0.93, 1.50, 0.44), ring(a + 0.05, lerp(0.95, o, 0.55), 1.82, 0.30), ring(a + 0.1, o, rng.uniform(1.35, 1.7), 0.05)]
        f = f.join(blade(p, curve(pts, 9), (-sin(a), 0, cos(a)), 0.075, 350 + j, light=0.12, wear=0.5), 0.07)
    return f


def cache(p):
    """A pod that has opened, its leaves laid back from the bed inside."""
    y = p[:, 1]
    rr = np.hypot(p[:, 0], p[:, 2])
    th = np.arctan2(p[:, 2], p[:, 0])
    n = noise(p * F(2.4), 400)
    prof = piece(y, (-0.3, 0.42), (0.05, 0.45), (0.26, 0.50), (0.42, 0.46), (0.5, 0.42))
    rib = np.cos(12 * th + 2 * n)
    cup = (rr - prof - 0.022 * rib - 0.03 * n) * 0.9
    cup = smax(cup, y - 0.45 - 0.02 * rib, 0.05)
    cup = cup - fine(0.006) * noise(p * F(16.0), 401)
    v = veins(p, 402, 3.0)
    bed_h = 0.40 - 0.35 * np.square(np.clip(rr, 0, 0.6)) - 0.06 * step(0.30, 0.40, rr) + fine(0.02) * v + 0.02 * np.cos(8 * th) * bump(rr - 0.2, 0.2)
    lined = step(0.44, 0.38, rr) * step(0.2, 0.3, y)
    cup = np.where(rr < 0.43, np.maximum(cup, (y - bed_h) * 0.85), cup)
    out = Field(cup, lined, np.clip(lined * (0.42 + 0.3 * step(0.25, 0.1, rr)) + 0.10 * np.power(np.clip(-rib, 0, 1), 3), 0, 1), 0.35 * np.maximum(rib, 0) * (1 - lined), np.clip(np.where(lined > 0.5, 1 - 0.7 * v, 0.4 + 0.3 * rib + 0.2 * n), 0, 1))
    rng = np.random.default_rng(2)
    for j in range(7):   # the outer leaves lie open on the ground
        a = tau * j / 7 + 0.25 + rng.uniform(-0.12, 0.12)
        o = rng.uniform(0.92, 1.12)
        pts = [ring(a, 0.36, 0.12, 0.15), ring(a, 0.58, 0.33, 0.20), ring(a, 0.78, 0.36, 0.17), ring(a + 0.05, o, 0.12, 0.10), ring(a + 0.08, o + 0.10, -0.10, 0.03)]
        out = out.join(blade(p, curve(pts, 10), (-sin(a), 0, cos(a)), 0.034, 410 + j, light=0.10, wear=0.6), 0.03)
    for j in range(6):   # the inner ones stand round the bed like fingers, wide enough apart to see what they hold
        a = tau * j / 6 + 0.55 + rng.uniform(-0.08, 0.08)
        h_ = rng.uniform(0.86, 1.02)
        pts = [ring(a, 0.40, 0.20, 0.13), ring(a, 0.54, 0.44, 0.135), ring(a, 0.62, 0.66, 0.095), ring(a + 0.05, 0.60, h_ - 0.09, 0.055), ring(a + 0.10, 0.50, h_, 0.012)]
        out = out.join(blade(p, curve(pts, 14), (-sin(a), 0, cos(a)), 0.034, 420 + j, light=0.42, wear=0.45), 0.03)
    low = None
    for j in range(8):
        a = tau * j / 8 + rng.uniform(-0.2, 0.2)
        far = rng.uniform(0.95, 1.35)
        path = curve([ring(a, 0.36, 0.16, 0.06), ring(a, 0.52, 0.06, 0.07), ring(a + 0.1, lerp(0.52, far, 0.5), 0.02, 0.05), ring(a + 0.25, far, -0.01, 0.025), ring(a + 0.27, far * 1.05, -0.3, 0.018)], 11)
        r_ = limb(p, path, 430 + j, rib=0.006)[0]
        low = r_ if low is None else low.join(r_, 0.03)
    flat = pack(p[:, 0], 0.3 * y, p[:, 2])
    earth = piece(rr, (0.4, 0.17), (0.65, 0.07), (0.95, -0.08), (1.25, -0.4)) + 0.06 * fbm(flat * F(4.0), 440) + fine(0.012) * noise(p * F(17.0), 441)
    low = low.join(Field((y - earth) * 0.7, 0.0, 0.0, 0.1, np.clip(0.3 + 0.3 * n, 0, 1)), 0.06)
    return out.join(low, 0.05)


def cache_wilt(p):
    """Emptied, the standing leaves fold down over the bed."""
    y = p[:, 1]
    rr = np.maximum(np.hypot(p[:, 0], p[:, 2]), 0.05)
    k = step(0.40, 1.05, y)
    want_r = lerp(0.44, -0.16, k)
    want_y = 0.47 + 0.11 * np.sin(k * pi) + 0.02 * k
    pull = step(0.42, 0.75, y)
    flat = pack(p[:, 0], 0, p[:, 2]) / rr[:, None]
    # the laid-back leaves curl up at the rim and shrink
    curl = step(0.6, 0.95, rr) * step(0.42, 0.3, y) * step(0.02, 0.12, y)
    move = flat * ((want_r - rr) * pull)[:, None] + pack(0, (want_y - y) * pull, 0) - flat * (0.12 * curl)[:, None] + pack(0, 0.10 * curl, 0)
    return move


FROZEN_UP = np.array([0.2109, 0.8260, -0.5227], F)    # which way is up in its body


def frozen(p):
    """The seed that came down in the ice: a long husk, burst along its flanks.
    In radii of its capsule (half height 1.818), y along it."""
    y = p[:, 1]
    mid = p - pack(0 * y, np.clip(y, -0.818, 0.818), 0 * y)
    r = np.sqrt(np.einsum("ij,ij->i", mid, mid)) + F(1e-6)
    th = np.arctan2(p[:, 2], p[:, 0])
    rho = np.maximum(np.hypot(p[:, 0], p[:, 2]), 0.03)
    tip = step(0.8, 1.8, np.abs(y))
    s_ = y / 1.818
    n = noise(p * F(1.6), 701)
    warp = 0.28 * pack(noise(p * F(2.3), 702), noise(p * F(2.3), 703), noise(p * F(2.3), 704))
    f1, edge = cells(p * V(2.2, 0.75, 2.2) + warp, 705)
    crack = step(0.09, 0.015, edge)
    ribs = 0.5 + 0.5 * np.cos(8 * th + 0.7 * s_ + 0.5 * n)
    keel = np.power(ribs, 5.0)
    flute = np.cos(40 * th + 3.0 * n + 2.0 * y)
    pit = np.square(np.clip(noise(p * F(9.0), 706), 0, 1))
    grit = noise(p * F(13.0), 707)
    s = np.full(len(p), 9.0, F)
    for t0, w0, lo, hi, k in ((1.9, 0.30, -0.9, 1.55, 1.0), (4.6, 0.24, -0.6, 1.62, 5.0), (0.1, 0.13, 0.0, 1.5, 9.0)):
        t = wrap(th - t0 - 0.16 * np.sin(y * 2.1 + k))
        jag = 0.06 * noise(pack(y * 3.6, k, 0), 708) + fine(0.03) * noise(pack(y * 11.0, k, np.sign(t)), 709)
        w = (w0 + jag) * step(lo, lo + 0.7, y) * (1.0 - step(hi - 0.45, hi, y))
        s = np.minimum(s, np.where((y > lo) & (y < hi), (np.abs(t) - np.maximum(w, 0)) * rho, 0.3))
    inside = step(0.015, -0.015, s)
    lip = bump(s - 0.05, 0.13)
    v, wet_ = jelly(p, 710, 0.8)
    husk = 0.955 - 0.06 * tip + 0.05 * keel + 0.02 * n - (0.015 + fine(0.045)) * crack + 0.07 * lip - fine(0.03) * pit + fine(0.014) * flute + fine(0.010) * grit
    pulp = 0.86 + 0.08 * step(0.0, 0.25, -s) + 0.035 * np.cos(10 * y + 4 * noise(p * F(2.5), 711)) + fine(0.03) * v
    d = (r - lerp(husk, pulp, inside)) * 0.85
    glow = crack * step(0.05, 0.4, noise(p * F(1.3), 712)) * (1 - inside)
    out = Field(d, np.clip(inside + 0.9 * glow, 0, 1), np.clip(inside * (0.50 + 0.5 * step(0.02, 0.22, -s)) + 0.8 * np.power(glow, 1.5) + 0.3 * lip * (1 - inside), 0, 1),
                np.clip((0.7 * keel * (0.5 + 0.5 * grit) + 0.7 * lip + 0.4 * np.maximum(flute, 0) * np.maximum(n, 0) + 0.3 * bump(edge - 0.12, 0.07)) * (1 - inside), 0, 1),
                np.clip(np.where(inside > 0.5, wet_, 0.42 + 0.3 * n + 0.2 * flute * (1 - keel) + 0.2 * f1 - 0.5 * pit), 0, 1))
    rng = np.random.default_rng(71)
    for j in range(8):   # thorns along the ribs
        a = (tau * j - 0.7 * rng.uniform(-0.5, 0.7)) / 8
        h = rng.uniform(-0.5, 1.25)
        o = 1.0 if h < 0.8 else 0.9
        lift = rng.uniform(0.5, 0.9)
        path = curve([ring(a, o * 0.80, h - 0.10, 0.17), ring(a, o * 1.02, h + 0.02, 0.13), ring(a, o * 1.22, h + lift * 0.45, 0.075), ring(a, o * 1.30, h + lift, 0.012)], 9)
        out = out.join(limb(p, path, 720 + j, wear=0.8, tone=0.4)[0], 0.07)
    return out


def frost(p):
    """Snow lies on what faces up."""
    n = coarse(gradient)(frozen, p, 0.03)
    return 0.95 * step(0.18, 0.66, n @ FROZEN_UP + 0.35 * noise(p * F(2.4), 730)) * step(-0.5, 0.3, 1.4 / 2.2 + p @ FROZEN_UP)


def tendril(p):
    """A root creeping out over the ground: along +z from 0 to 6, 0.18 thick."""
    path = curve([(0, -0.25, -0.35, 0.26), (0, 0.0, 0.1, 0.25), (0.10, 0.03, 1.2, 0.21), (-0.09, 0.0, 2.4, 0.18), (0.07, 0.02, 3.6, 0.14), (-0.05, 0.0, 4.8, 0.10), (0.02, -0.02, 5.7, 0.05), (0.0, -0.18, 6.1, 0.02)], 24)
    out = limb(p, path, 740, rib=0.014, wear=0.6, tone=0.45, rings=0.06, light=0.35)[0]
    for j, (z, sgn, far) in enumerate(((0.9, 1, 1.5), (1.7, -1, 1.3), (2.8, 1, 1.2), (3.7, -1, 0.9), (4.5, 1, 0.7))):
        fork = curve([(0, 0.0, z, 0.10), (sgn * 0.22, 0.02, z + 0.35, 0.075), (sgn * 0.42, -0.02, z + 0.35 + 0.5 * far, 0.045), (sgn * 0.60, -0.16, z + far + 0.1, 0.02), (sgn * 0.70, -0.40, z + far + 0.25, 0.01)], 9)
        out = out.join(limb(p, fork, 750 + j, wear=0.5, tone=0.45)[0], 0.05)
    return out


def cell(p):
    """One charge: a lit spindle in a cage of four ribs."""
    y = p[:, 1]
    th = np.arctan2(p[:, 2], p[:, 0])
    amp = ellipsoid(p, (0, 0.70, 0), (0.36, 0.72, 0.36)) + 0.03 * np.cos(y * 14.0 + 1.5 * np.sin(2 * th))
    v = veins(p, 450, 2.0)
    out = Field(amp - fine(0.02) * v, 1.0, np.clip(0.62 + 0.38 * np.cos(y * 14.0 + 1.5 * np.sin(2 * th)), 0, 1), 0.0, np.clip(1 - 0.8 * v, 0, 1))
    for j in range(4):
        a = tau * j / 4 + 0.3
        path = curve([ring(a, 0.10, -0.18, 0.13), ring(a, 0.30, 0.10, 0.12), ring(a + 0.35, 0.40, 0.60, 0.08), ring(a + 0.8, 0.27, 1.12, 0.065), ring(a + 1.2, 0.07, 1.52, 0.035)], 10)
        out = out.join(limb(p, path, 460 + j, rib=0.02, wear=0.7, tone=0.5)[0], 0.05)
    stem = tube(p, curve([(0, -0.6, 0, 0.26), (0, -0.2, 0, 0.17), (0, 0.1, 0, 0.24)], 5))[0]
    return out.join(Field(stem, 0.0, 0.1, 0.2, 0.4), 0.1)


def cell_spent(p):
    """Taken: only the stub of its stalk is left."""
    y = p[:, 1]
    k = step(-0.15, 0.35, y)
    return pack(-p[:, 0] * 0.55 * k, (-0.10 + 0.13 * np.clip(y, 0, 2) - y) * k, -p[:, 2] * 0.55 * k)


def still(p):
    return np.zeros((len(p), 3), F)


def rim(r0, r1, k=0.8):
    """How much of the level's own soil lies on a growth's foot."""
    return lambda p: k * step(r0, r1, np.hypot(p[:, 0], p[:, 2]) + 0.08 * noise(p * F(5.0), 501)) * step(0.55, 0.3, p[:, 1])


def thrown_earth(p):
    q = p - V(0, 1, 0)
    return step(1.02, 1.09, np.sqrt(np.einsum("ij,ij->i", q, q))) * step(0.75, 0.6, p[:, 1])


# ---------------------------------------------------------------- the nest

NEST = 24.0     # metres across the maps


def nest(x, z):
    """The Brood Mother's bed, a height field in metres on level ground: a wet
    sheet with a rolled, puffy edge, stretched out to its six clutches."""
    p = pack(x, 0 * x, z)
    rr = np.hypot(x, z)
    th = np.arctan2(z, x)
    n = fbm(p * F(0.55), 601)
    n2 = noise(p * F(2.1), 602)
    edge = 8.55 + 0.35 * np.cos(3 * th + 1) + 0.22 * np.cos(7 * th + 2) + 0.55 * n
    arm = np.zeros(len(x), F)
    for k in range(6):
        w = wrap(th - tau * k / 6 - 0.4 - 0.05 * np.sin(rr * 1.3 + k))
        arm = np.maximum(arm, np.power(bump(w, 0.34), 1.5))
    edge = edge + (2.75 + 0.3 * n2) * arm + 0.30 * noise(p * F(1.9), 611) + 0.04 * noise(p * F(5.0), 612)
    u = (rr - edge) * lerp(1.0, 0.45, arm * step(8.0, 9.5, rr))
    lobes = 0.5 + 0.5 * np.cos(34 * th + 3.5 * n + 1.2 * np.cos(5 * th))
    roll = bump(u + 0.42, 0.62) * (0.55 + 0.45 * lobes) * (1.0 - 0.45 * arm)
    # folds run round the rim and radiate from where she lies
    pull = np.square(0.5 + 0.5 * np.cos(19 * th + 5.0 * n + 0.5 * rr)) * step(1.5, 5.0, rr)
    ripple = 0.5 + 0.5 * np.cos(rr * 3.1 + 5.5 * n + 1.5 * np.cos(4 * th))
    q = p + 0.35 * pack(noise(p * F(0.9), 603), 0 * x, noise(p * F(0.9), 604))
    big = np.power(np.clip(1.0 - np.abs(noise(q * F(0.52), 605)) * 3.2, 0, 1), 2.0)
    small = np.power(np.clip(1.0 - np.abs(noise(q * F(1.55), 606)) * 2.8, 0, 1), 2.5)
    fibre = np.cos(61 * th + 14.0 * n + 5.0 * n2)
    h = 0.03 + 0.015 * n + 0.028 * pull + 0.014 * ripple + 0.045 * big + 0.02 * small + 0.21 * roll
    h = h + 0.006 * fibre * step(2.0, 5.0, rr) + 0.010 * noise(p * F(6.0), 607) + 0.004 * noise(p * F(15.0), 608)
    # its skin has dried and drawn together in fine wrinkles
    crease = creases(q * F(2.6) + 0.12 * pack(n2, 0 * x, n), 613, 3)
    h = h - 0.030 * np.power(crease, 3.0)
    # worn through to the soil in places, with a curled lip
    torn = np.full(len(x), 9.0, F)
    rng = np.random.default_rng(61)
    for k in range(9):
        a, c = tau * k / 9 + rng.uniform(-0.2, 0.2), rng.uniform(4.2, 7.4)
        e, f = rng.uniform(0.28, 0.62), rng.uniform(0, pi)
        dx, dz = x - c * cos(a), z - c * sin(a)
        a_, b_ = dx * cos(f) + dz * sin(f), dz * cos(f) - dx * sin(f)
        torn = np.minimum(torn, np.hypot(a_ / 1.7, b_) - e * (1.0 + 0.5 * noise(p * F(1.7), 610 + k)))
    h = h + 0.05 * bump(torn - 0.10, 0.20)
    gone = np.maximum(step(0.0, 0.30, u + 0.10 * n2), step(0.05, -0.12, torn))
    h = lerp(h, -0.34, gone)
    thin = step(0.15, 0.55, noise(q * F(0.8), 609) + 0.35 * roll) * (1.0 - np.maximum(big, 0.7 * small)) * step(0.05, 0.25, torn)
    light = np.clip(0.30 * thin * (0.5 + 0.5 * ripple) + 0.34 * big + 0.12 * small, 0, 1) * (1 - gone)
    wear = np.clip(0.35 * roll * lobes + 0.25 * pull * np.maximum(fibre, 0) + 0.5 * bump(torn - 0.08, 0.1), 0, 1)
    tone = np.clip(0.36 + 0.30 * n + 0.25 * pull + 0.25 * roll + 0.12 * fibre - 0.15 * ripple - 0.40 * np.power(crease, 3.0), 0, 1)
    dirt = np.clip(step(-0.42, 0.10, u + 0.22 * noise(p * F(2.7), 614)) + 0.8 * step(0.34, 0.0, torn), 0, 1)
    return h, (0.62 * thin + 0.5 * big) * (1 - dirt), light * (1 - dirt), wear, tone, dirt


def build_nest(draft):
    began = time.time()
    n = 340
    c = np.linspace(-NEST / 2, NEST / 2, n + 1).astype(F)
    x, z = (a.ravel() for a in np.meshgrid(c, c, indexing="ij"))
    h = nest(x, z)[0]
    v = pack(x, h, z)
    i = (np.arange(n)[:, None] * (n + 1) + np.arange(n)[None]).ravel()
    t = np.concatenate([np.stack([i, i + 1, i + n + 2], 1), np.stack([i, i + n + 2, i + n + 1], 1)])
    t = t[(h[t] > -0.12).any(1)]
    # the one sheet above ground, with the skirt round it and no loose tips
    dry = t[(h[t] > 0.0).all(1)]
    part = islands(dry, len(v))
    ours = np.zeros(len(v), bool)
    ours[dry[part == np.bincount(part).argmax()]] = True
    for _ in range(5):
        ours[t[ours[t].any(1)]] = True
    t = t[ours[t].all(1)]
    used = np.unique(t)
    remap = np.zeros(len(v), np.int64)
    remap[used] = np.arange(len(used))
    pos, tri, _ = reduce(v[used], remap[t], 5800, 0)
    uv = np.stack([pos[:, 0] / NEST + 0.5, pos[:, 2] / NEST + 0.5], 1)
    size = 1024 if draft else 2048
    c = ((np.arange(size) + 0.5) / size - 0.5).astype(F) * F(NEST)
    X, Z = np.meshgrid(c, c, indexing="xy")
    e = F(0.012)
    f = lambda a, b: np.concatenate([nest(a[k:k + 400_000], b[k:k + 400_000])[0] for k in range(0, len(a), 400_000)])
    x, z = X.ravel(), Z.ravel()
    nx, nz = f(x - e, z) - f(x + e, z), f(x, z - e) - f(x, z + e)
    m = np.stack([nx, np.full(len(x), 2 * e, F), nz], 1)
    m /= np.linalg.norm(m, axis=1, keepdims=True)
    parts = [nest(x[k:k + 400_000], z[k:k + 400_000]) for k in range(0, len(x), 400_000)]
    h, tissue, light, wear, tone, _ = (np.concatenate([a[k] for a in parts]) for k in range(6))
    grid = h.reshape(size, size).astype(float)
    low = grid.copy()
    for ax in (0, 1):
        w = size // 90
        s_ = np.cumsum(np.pad(low, [(w + 1, w) if k == ax else (0, 0) for k in (0, 1)], mode="edge"), ax)
        low = (np.take(s_, np.arange(2 * w + 1, size + 2 * w + 1), ax) - np.take(s_, np.arange(size), ax)) / (2 * w + 1)
    open_ = np.clip(0.80 + (grid - low) * 7.0, 0.25, 1.0).ravel()
    img = np.column_stack([m * 0.5 + 0.5, open_]).reshape(size, size, 4)
    png(OUT / "nest_form.png", img)
    half = np.column_stack([tissue, light, wear, tone]).reshape(size // 2, 2, size // 2, 2, 4).mean((1, 3))
    png(OUT / "nest_mask.png", half)
    g = np.stack([nest(pos[:, 0] - e, pos[:, 2])[0] - nest(pos[:, 0] + e, pos[:, 2])[0], np.full(len(pos), 2 * e, F), nest(pos[:, 0], pos[:, 2] - e)[0] - nest(pos[:, 0], pos[:, 2] + e)[0]], 1)
    g /= np.linalg.norm(g, axis=1, keepdims=True)
    rr = np.hypot(pos[:, 0], pos[:, 2])
    move = pack(0 * rr, 0.035 * step(0.02, 0.08, pos[:, 1]), 0 * rr)
    soil = 0.8 * nest(pos[:, 0], pos[:, 2])[5]
    data = dict(vertex=pos, normal=g, uv=uv, stir=np.column_stack([move, soil]), heart=np.zeros((len(pos), 4), F), index=tri)
    save("nest", data, coarsen(pos, tri, tri, [(2600, 0.05), (900, 0.14)]))
    print(f"SCULPTED nest: {len(tri)} triangles, {len(pos)} vertices, {time.time() - began:.0f} s", flush=True)


KINDS = {
    "pod": dict(form=pod, soil=rim(0.95, 1.4), stir=swell((0, 1, 0), 0.075, 0.12), lo=(-2.15, -0.5, -2.15), hi=(2.15, 2.45, 2.15), tris=5800, size=1024, heart=(0, 1.02, 0, 0.8), ground=0.25),
    "heart": dict(form=heart, soil=rim(1.0, 1.45, 0.85), stir=heart_stir, lo=(-2.05, -0.45, -2.05), hi=(2.05, 2.25, 2.05), tris=6000, size=2048, heart=(0, 1, 0, 0), ground=0.14),
    "alarm": dict(form=alarm, soil=rim(0.95, 1.4), stir=alarm_stir, lo=(-2.0, -0.35, -2.0), hi=(2.0, 2.3, 2.0), tris=5600, size=1024, cell=0.02, heart=(0, 1, 0, 0), ground=0.36),
    "seed": dict(form=seed, soil=thrown_earth, stir=swell((0, 1, 0), 0.055, 0.03), lo=(-2.0, -0.4, -2.0), hi=(2.0, 2.75, 2.0), tris=6000, size=1024, heart=(0, 1.02, 0, 0.8), ground=0.19, shards=True),
    "hatchery": dict(form=hatchery, soil=rim(1.15, 1.5), stir=clutch_stir, lo=(-2.3, -0.6, -2.3), hi=(2.3, 3.35, 2.3), tris=6000, size=2048, heart=(0.04, 2.32, -0.02, 0.5), patches=60, ground=0.0),
    "conduit": dict(form=conduit, soil=rim(1.3, 1.9), stir=bulb_stir, lo=(-2.6, -0.6, -2.6), hi=(2.6, 3.5, 2.6), tris=5800, size=1024, heart=(0, 1, 0, 0), patches=60, ground=0.0, wide=1.4),
    "egg_whole": dict(form=egg_whole, soil=rim(0.98, 1.3, 0.6), stir=swell((0, 0.92, 0), 0.04, 0.0), lo=(-1.7, -0.35, -1.7), hi=(1.7, 2.5, 1.7), tris=560, size=512, heart=(0, 0.95, 0, 0.85), patches=14, cell=0.03),
    "egg_slack": dict(form=egg_slack, soil=rim(0.98, 1.3, 0.6), stir=swell((0, 0.74, 0), 0.03, 0.0), lo=(-1.7, -0.35, -1.7), hi=(1.7, 2.2, 1.7), tris=560, size=512, heart=(0, 0.75, 0, 0.75), patches=14, cell=0.03),
    "egg_hatched": dict(form=egg_hatched, soil=rim(0.98, 1.3, 0.6), stir=still, lo=(-1.9, -0.35, -1.9), hi=(1.9, 2.3, 1.9), tris=900, size=512, heart=(0, 1, 0, 0), patches=22, cell=0.03),
    "frozen": dict(form=frozen, soil=frost, stir=still, lo=(-1.55, -1.95, -1.55), hi=(1.55, 2.5, 1.55), tris=5600, size=1024, heart=(0, 0.35, 0, 0.8), below=lambda p: 1.4 + 2.2 * (p @ FROZEN_UP) + 1.1),
    "tendril": dict(form=tendril, soil=lambda p: 0.75 * step(0.10, 0.2, p[:, 1] + 0.12 * noise(p * F(2.0), 760)), stir=still, lo=(-0.9, -0.5, -0.8), hi=(0.9, 0.5, 6.4), tris=900, size=512, heart=(0, 0, 0, 0), patches=20),
    "cache": dict(form=cache, soil=rim(0.55, 0.95), stir=cache_wilt, lo=(-1.45, -0.25, -1.45), hi=(1.45, 1.25, 1.45), tris=5600, size=1024, heart=(0, 0.4, 0, 0), patches=50, cell=0.016, unit=0.6),
    "cell": dict(form=cell, soil=rim(8, 9), stir=cell_spent, lo=(-0.8, -0.6, -0.8), hi=(0.8, 1.7, 0.8), tris=520, size=256, heart=(0, 0.6, 0, 0), patches=12, cell=0.022),
}


# ---------------------------------------------------------------- build

def islands(t, count):
    """The connected piece each triangle belongs to."""
    label = np.arange(count)
    while True:
        low = label[t].min(1)
        new = label.copy()
        for i in range(3):
            np.minimum.at(new, t[:, i], low)
        new = new[new]
        if (new == label).all():
            return label[t[:, 0]]
        label = new


def outside(v, t):
    """Drops loose crumbs and the shells of closed cavities."""
    part = islands(t, len(v))
    keep = np.zeros(len(t), bool)
    for l in np.unique(part):
        f = part == l
        a, b, c = v[t[f, 0]], v[t[f, 1]], v[t[f, 2]]
        if f.sum() > 0.01 * len(t) and np.einsum("ij,ij->", a, np.cross(b, c)) > 0:
            keep |= f
    return t[keep]


def charts(pos, tri, count, rounds=5):
    """Splits the surface into `count` connected, nearly flat patches (variational
    shape approximation), which unwrap with little stretch and few seams."""
    a, b, c = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    cr = np.cross(b - a, c - a)
    area = np.linalg.norm(cr, axis=1) * 0.5 + 1e-9
    nor = cr / (2 * area[:, None])
    mid = (a + b + c) / 3
    span = np.ptp(pos, axis=0).max()
    edge = {}
    near = [[] for _ in tri]
    for f, t in enumerate(tri.tolist()):
        for i in range(3):
            e = tuple(sorted((t[i], t[(i + 1) % 3])))
            if e in edge:
                near[f].append(edge[e])
                near[edge[e]].append(f)
            else:
                edge[e] = f
    rng = np.random.default_rng(1)
    seeds = list(rng.choice(len(tri), count, replace=False, p=area / area.sum()))
    axis = nor[seeds]
    for turn_ in range(rounds):
        label = np.full(len(tri), -1)
        home = mid[seeds]
        heap = [(0.0, int(f), i) for i, f in enumerate(seeds)]
        while heap:
            _, f, i = heapq.heappop(heap)
            if label[f] >= 0:
                continue
            label[f] = i
            for g in near[f]:
                away = 1.0 - nor[g] @ axis[i]
                if label[g] < 0 and away < 0.78:   # a chart never folds over
                    # it stops at a crease rather than cross it: that is where a seam hides
                    crease = max(0.0, float((mid[g] - mid[f]) @ nor[f])) / (np.linalg.norm(mid[g] - mid[f]) + 1e-9)
                    heapq.heappush(heap, (float(away * away * (6.0 if away > 0.75 else 1.0) + 0.9 * crease + 0.6 * np.linalg.norm(mid[g] - home[i]) / span), g, i))
        if turn_ < rounds - 1:
            fresh = []
            for i in range(len(seeds)):
                mine = np.flatnonzero(label == i)
                if len(mine):
                    m = (nor[mine] * area[mine, None]).sum(0)
                    m /= np.linalg.norm(m) + 1e-9
                    ctr = np.average(mid[mine], axis=0, weights=area[mine])
                    fresh.append((mine[np.argmin(np.linalg.norm(mid[mine] - ctr, axis=1) + 0.3 * span * (1 - nor[mine] @ m))], m))
            # what no chart could take starts charts of its own
            left = np.flatnonzero(label < 0)
            while len(left):
                f = int(left[np.argmax(area[left])])
                blob, todo = set(), [f]
                while todo:
                    x = todo.pop()
                    if x not in blob and label[x] < 0 and (x == f or nor[x] @ nor[f] > 0.3):
                        blob.add(x)
                        todo += near[x]
                for x in blob:
                    label[x] = 10**6
                fresh.append((f, nor[f]))
                left = np.flatnonzero(label < 0)
            seeds = [f for f, _ in fresh]
            axis = np.array([m for _, m in fresh])
    count = len(seeds)
    for f in np.flatnonzero(label < 0):
        count += 1
        todo = [f]
        while todo:
            x = todo.pop()
            if label[x] < 0 and (x == f or nor[x] @ nor[f] > 0.25):
                label[x] = count
                todo += near[x]
    # crumbs join whichever neighbour they face most nearly
    for limit in (0.25, 0.12, 0.03):
        for _ in range(6):
            axis = {}
            size = {}
            for l in np.unique(label):
                m = label == l
                size[l] = area[m].sum()
                axis[l] = (nor[m] * area[m, None]).sum(0) / (np.linalg.norm((nor[m] * area[m, None]).sum(0)) + 1e-9)
            small = {l for l in size if size[l] < 0.006 * area.sum()}
            moved = 0
            for f in np.flatnonzero(np.isin(label, list(small))):
                best, to = limit, label[f]
                for g in near[f]:
                    l = label[g]
                    if l != label[f] and size[l] > size[label[f]] and nor[f] @ axis[l] > best:
                        best, to = nor[f] @ axis[l], l
                if to != label[f]:
                    label[f] = to
                    moved += 1
            if not moved:
                break
    return merge(label, near, nor, area, mid, tri, pos)


def merge(label, near, nor, area, mid, tri, pos):
    """Joins neighbouring charts for as long as the two still unfold together:
    few seams, and room in the maps."""
    border = {}
    for f in range(len(tri)):
        for g in near[f]:
            a, b = label[f], label[g]
            if a < b:
                shared = [v for v in tri[f] if v in tri[g]]
                bend = 0.35 if (mid[g] - mid[f]) @ nor[f] > 0.0 else 1.0   # a crease keeps its seam longest
                border.setdefault(a, {}).setdefault(b, 0.0)
                border[a][b] += float(np.linalg.norm(pos[shared[0]] - pos[shared[-1]])) * lerp(bend, 1.0, max(0.0, float(nor[f] @ nor[g])))
                border.setdefault(b, {})[a] = border[a][b]
    faces = {l: np.flatnonzero(label == l) for l in np.unique(label)}
    stuck = set()
    while len(faces) > 1:
        l = min((k for k in faces if k not in stuck), key=lambda k: area[faces[k]].sum(), default=None)
        if l is None:
            break
        for g in sorted(border.get(l, {}), key=lambda k: -border[l][k]):
            both = np.concatenate([faces[l], faces[g]])
            n = nor[both]
            axis = (n * area[both, None]).sum(0)
            axis /= np.linalg.norm(axis) + 1e-9
            turned = n @ axis
            if area[both][turned < 0.42].sum() > 0.01 * area[both].sum() or turned.min() < 0.12:
                continue
            faces[g] = both
            del faces[l]
            for k, w in border.pop(l).items():
                border[k].pop(l, None)
                if k != g:
                    border[k][g] = border[g][k] = border[g].get(k, 0.0) + w
            stuck.discard(g)
            stuck -= set(border[g])
            break
        else:
            stuck.add(l)
    # what is left over are slivers in folds. The unwrap lays those flat too.
    whole = area.sum()
    for l in sorted(faces, key=lambda k: area[faces[k]].sum()):
        if border.get(l) and len(faces[l]) < 12 and area[faces[l]].sum() < 0.0015 * whole:
            g = max(border[l], key=border[l].get)
            faces[g] = np.concatenate([faces[g], faces.pop(l)])
            for k, w in border.pop(l).items():
                border[k].pop(l, None)
                if k != g:
                    border[k][g] = border[g][k] = border[g].get(k, 0.0) + w
    out = np.zeros(len(tri), int)
    for i, f in enumerate(faces.values()):
        out[f] = i
    return out


def squeeze(p, ground, wide, back=False):
    """Draws together what is buried and what lies far out on the roots, so that
    the reduction spends its triangles on what is looked at. `back` undoes it."""
    k = 2.2 if back else 1 / 2.2
    rr = np.hypot(p[:, 0], p[:, 2])
    near_ = np.where(rr > wide, wide + (rr - wide) * k, rr) / np.maximum(rr, 1e-6)
    y = np.where(p[:, 1] < ground, ground + (p[:, 1] - ground) * k, p[:, 1])
    return pack(p[:, 0] * near_, y, p[:, 2] * near_)


def bury(pos, tri, line):
    """Presses down whatever comes back out of the ground away from the body, on
    ground a little higher or lower than the model's own."""
    for level in (line + 0.10, line + 0.03, line - 0.04, line - 0.11):
        dry = tri[(pos[:, 1] > level)[tri].any(1)]
        part = islands(dry, len(pos))
        loose = np.unique(dry[part != np.bincount(part).argmax()])
        loose = loose[pos[loose, 1] > level]
        pos[loose, 1] = level - 0.03
        if len(loose):
            print(f"buried {len(loose)} loose vertices at {level:.2f}", flush=True)
    return pos


def reduce(v, t, count, patches, ground=0.0, wide=9.0, size=1024):
    """Quadric decimation and unwrapping, by Blender."""
    v = squeeze(v, ground, wide)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("growth")
    me.from_pydata(v.tolist(), [], t.tolist())
    ob = bpy.data.objects.new("growth", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = count / len(t)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="d")
    me = ob.data
    pos = squeeze(np.array([x.co for x in me.vertices], F), ground, wide, True)
    tri = np.array([list(f.vertices) for f in me.polygons], np.int32)
    me.vertices.foreach_set("co", pos.ravel())
    if not patches:
        return pos, tri, None
    label = charts(pos, tri, patches)
    pairs = {}
    for f, tt in enumerate(tri.tolist()):
        for i in range(3):
            pairs.setdefault(tuple(sorted((tt[i], tt[(i + 1) % 3]))), []).append(label[f])
    for e in me.edges:
        e.use_seam = len(set(pairs.get(tuple(sorted(e.vertices)), []))) > 1
    me.uv_layers.new(name="uv")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    flatten(ob.data, pos, tri, label)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    favour(ob.data, pos, tri, label, ground, wide)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, rotate_method="ANY", margin_method="FRACTION", margin=6.0 / size, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = np.array([x.uv for x in ob.data.uv_layers.active.data], F)
    return pos, tri, uv


def favour(me, pos, tri, label, ground, wide):
    """Charts of what is buried or far from the body get fewer texels."""
    data = me.uv_layers.active.data
    uv = np.zeros(len(data) * 2, F)
    data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    mid = pos[tri].mean(1)
    dull = (mid[:, 1] < ground) | (np.hypot(mid[:, 0], mid[:, 2]) > wide)
    for l in np.unique(label):
        m = label == l
        c = uv[m].mean((0, 1))
        uv[m] = c + (uv[m] - c) * F(lerp(1.0, 0.55, dull[m].mean()))
    data.foreach_set("uv", uv.ravel())


def flatten(me, pos, tri, label):
    """Charts the unwrap squeezed or folded are projected flat instead."""
    data = me.uv_layers.active.data
    uv = np.zeros(len(data) * 2, F)
    data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    a, b, c = (pos[tri[:, i]].astype(float) for i in range(3))
    cr = np.cross(b - a, c - a)
    area = np.linalg.norm(cr, axis=1) + 1e-12
    e, f = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    flat = e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]
    n = 0
    for l in np.unique(label):
        m = label == l
        ratio = flat[m] / area[m]
        mean = flat[m].sum() / area[m].sum()
        if area[m][ratio < 0.3 * abs(mean)].sum() < 0.01 * area[m].sum():
            continue
        z = cr[m].sum(0)
        z /= np.linalg.norm(z) + 1e-12
        x = np.cross((0.0, 1.0, 0.0) if abs(z[1]) < 0.9 else (1.0, 0.0, 0.0), z)
        x /= np.linalg.norm(x) + 1e-12
        y = np.cross(z, x)
        p = pos[tri[m]]
        uv[m] = np.stack([p @ x, p @ y], -1)
        n += 1
    data.foreach_set("uv", uv.ravel())
    print(f"{len(np.unique(label))} charts, {n} projected", flush=True)


def weld(pos, tri, uv):
    """Split vertices where the unwrap cuts."""
    key = np.column_stack([tri.reshape(-1), np.round(uv * 65536).astype(np.int64)])
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    order = tri.reshape(-1)[first]
    return order, uv[first], inv.reshape(-1, 3).astype(np.int32)


def png(path, a):
    h, w = a.shape[:2]
    im = bpy.data.images.new(path.stem, w, h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(a[::-1].astype(F).ravel())   # row 0 is the bottom one
    im.filepath_raw = str(path)
    im.file_format = "PNG"
    im.save()


def save(name, data, levels):
    for i, (lod, error) in enumerate(levels):
        data[f"lod{i}"] = lod
    blob = bytearray()
    index = {"error": [e for _, e in levels]}
    for key, a in data.items():
        a = np.asarray(a, "<i4" if key == "index" or key.startswith("lod") else "<f4").reshape(-1)
        index[key] = [len(blob), a.nbytes]
        blob += a.tobytes()
    (OUT / f"{name}.bin").write_bytes(blob)
    (OUT / f"{name}.json").write_text(json.dumps(index))


def build(name, draft):
    began = time.time()
    k = KINDS[name]
    form = k["form"]
    unit = k.get("unit", 1.0)
    h = k.get("cell", 0.024) * (1.4 if draft else 1.0)
    v, t = coarse(surface)(form, k["lo"], k["hi"], h)
    low = k.get("below", lambda p: p[:, 1] - k["lo"][1] - 0.12 * unit)     # nobody sees what is buried
    t = t[(low(v) > 0)[t].any(1)]
    t = outside(v, t)
    print(f"{name}: {len(t)} sculpted triangles, {time.time() - began:.0f} s", flush=True)
    ground = k.get("ground", -9.0)
    size = k["size"] // (2 if draft else 1)
    pos, tri, uv = reduce(v, t, k["tris"], k.get("patches", 40), ground - 0.05, k.get("wide", 1.25), size)
    pos = coarse(snap)(form, pos, 0.02 * unit)
    n = coarse(gradient)(form, pos, 0.02 * unit)
    if ground > -9.0 and not k.get("shards"):
        pos = bury(pos, tri, ground)
    order, uv2, tri2 = weld(pos, tri, uv)
    img, mask, used = bake(form, pos[order], n[order], uv2, tri2, size, unit)
    img[..., :3] = np.clip(img[..., :3], 0, 1)
    png(OUT / f"{name}_form.png", img)
    png(OUT / f"{name}_mask.png", mask)
    p = pos[order]
    move, soil = k["stir"](p), k["soil"](p)
    data = dict(vertex=p, normal=n[order], uv=uv2, stir=np.column_stack([move, soil]),
                heart=np.broadcast_to(V(*k["heart"]), (len(p), 4)) if isinstance(k["heart"], tuple) else k["heart"](p), index=tri2)
    levels = coarsen(pos, tri, tri2, [(k["tris"] // 3, 0.05 * unit), (k["tris"] // 9, 0.14 * unit)])
    save(name, data, levels)
    print(f"SCULPTED {name}: {len(tri2)} triangles, {len(p)} vertices, {used:.0%} of a {size} atlas, far " + " ".join(f"{len(l)}@{e:.3f}" for l, e in levels) + f", {time.time() - began:.0f} s", flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    OUT.mkdir(parents=True, exist_ok=True)
    (REPO / "build" / ".gdignore").touch()
    for name in [a for a in args if not a.startswith("--")] or [*KINDS, "nest"]:
        build_nest("--draft" in args) if name == "nest" else build(name, "--draft" in args)
