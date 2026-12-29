"""Distance-field modelling. Everything Okafor wears is a function from points
to signed distance, so plates keep true rounded bevels, panel lines and gaps,
and the bake reads the exact surface instead of a high-poly mesh.

Points are (n, 3) float32 in Godot's axes: +X his right, +Y up, -Z forward.
"""
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
import os

import numpy as np

THREADS = int(os.environ.get("OKAFOR_THREADS", os.cpu_count()))
POOL = ThreadPoolExecutor(THREADS)
CHUNK = 32768
# Panel lines, bolts and stitches exist only for the bake. The meshes are cut
# from the same functions with FINE off, so detail costs texels, not triangles.
FINE = [False]


def fine():
    return FINE[0]


def run(fn, p, *more):
    """fn over chunks that fit in cache, on every core."""
    p = np.asarray(p, np.float32)
    if len(p) == 0:
        return fn(p, *more)
    cuts = range(0, len(p), CHUNK)
    parts = list(POOL.map(lambda i: fn(p[i:i + CHUNK], *(m[i:i + CHUNK] for m in more)), cuts))
    if isinstance(parts[0], tuple):
        return tuple(np.concatenate(x) for x in zip(*parts))
    return np.concatenate(parts)


# ---------------------------------------------------------------- scalars
def sat(x):
    return np.clip(x, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bump(x, c, w):
    """1 at c, 0 beyond c +- w."""
    return step(w, 0, np.abs(x - c))


@lru_cache(None)
def _pchip(xs, ys):
    from scipy.interpolate import PchipInterpolator
    x = np.linspace(xs[0], xs[-1], 512)
    return x.astype(np.float32), PchipInterpolator(xs, ys)(x).astype(np.float32)


def curve(x, xs, ys):
    """Monotone cubic through authored stations, constant past the ends."""
    order = np.argsort(xs)
    gx, gy = _pchip(tuple(float(xs[i]) for i in order), tuple(float(ys[i]) for i in order))
    return np.interp(x, gx, gy).astype(np.float32)


# ---------------------------------------------------------------- operators
def cut(a, b, r=0.0):
    """Intersection with a round edge of radius r."""
    if r <= 0:
        return np.maximum(a, b)
    return np.minimum(-r, np.maximum(a, b)) + np.hypot(np.maximum(r + a, 0), np.maximum(r + b, 0))


def cham(a, b, c):
    """Intersection with a flat chamfer c wide."""
    return np.maximum(np.maximum(a, b), (a + b + c) * 0.70710678)


def join(a, b, r=0.0):
    """Union with a round fillet of radius r."""
    if r <= 0:
        return np.minimum(a, b)
    return np.maximum(r, np.minimum(a, b)) - np.hypot(np.maximum(r - a, 0), np.maximum(r - b, 0))


def blend(a, b, k):
    """Muscle blend: a soft union that keeps both volumes."""
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def carve(a, b, r=0.0):
    return cut(a, -b, r)


# ---------------------------------------------------------------- solids
def rot(axis, deg):
    a = np.radians(deg)
    x, y, z = np.asarray(axis, float) / np.linalg.norm(axis)
    c, s = np.cos(a), np.sin(a)
    k = 1 - c
    return np.array([[c + x * x * k, x * y * k - z * s, x * z * k + y * s],
                     [y * x * k + z * s, c + y * y * k, y * z * k - x * s],
                     [z * x * k - y * s, z * y * k + x * s, c + z * z * k]], np.float32)


X, Y, Z = np.eye(3)


def frame(y, z):
    y = np.asarray(y, float) / np.linalg.norm(y)
    z = np.asarray(z, float) - y * np.dot(z, y)
    z /= np.linalg.norm(z)
    return np.column_stack([np.cross(y, z), y, z])


def to(p, at, r=None):
    """World points into a local frame."""
    q = p - np.asarray(at, np.float32)
    return q if r is None else q @ np.asarray(r, np.float32)


def box(p, half, r=0.0):
    q = np.abs(p) - np.asarray(half, np.float32) + r
    m = np.maximum(q, 0)
    return np.sqrt((m * m).sum(-1)) + np.minimum(q.max(-1), 0) - r


def cbox(p, half, c):
    """Box with chamfered edges, the machined look."""
    q = np.abs(p) - np.asarray(half, np.float32)
    x, y, z = q.T
    d = np.maximum(np.maximum(x, y), z)
    return np.maximum(d, np.maximum(np.maximum(x + y, y + z), x + z) * 0.7071 + c * 0.7071)


def ball(p, at, r):
    q = p - np.asarray(at, np.float32)
    return np.sqrt((q * q).sum(-1)) - r


def egg(p, at, radii, r=None):
    q = to(p, at, r)
    s = np.asarray(radii, np.float32)
    k0 = np.sqrt(((q / s) ** 2).sum(-1))
    k1 = np.sqrt(((q / (s * s)) ** 2).sum(-1))
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def cone(p, a, b, ra, rb=None):
    """Capsule whose radius runs from ra to rb."""
    rb = ra if rb is None else rb
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    ab = b - a
    q = p - a
    t = np.clip((q @ ab) / float(ab @ ab), 0, 1)
    e = q - t[:, None] * ab
    return np.sqrt((e * e).sum(-1)) - (ra + (rb - ra) * t)


def rod(p, a, b, r, edge=0.001):
    """Capped cylinder."""
    a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
    n = b - a
    h = float(np.linalg.norm(n))
    n = n / h
    q = p - a
    t = q @ n
    e = q - t[:, None] * n
    return cut(np.sqrt((e * e).sum(-1)) - r, np.abs(t - h / 2) - h / 2, edge)


def cable(p, pts, r):
    """Tube along a smoothed polyline."""
    from scipy.interpolate import CubicSpline
    pts = np.asarray(pts, float)
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    q = CubicSpline(s, pts)(np.linspace(0, s[-1], 6 * len(pts))).astype(np.float32)
    d = np.full(len(p), 9.0, np.float32)
    along = np.zeros(len(p), np.float32)
    step_ = s[-1] / (len(q) - 1)
    for i, (a, b) in enumerate(zip(q, q[1:])):
        ab = b - a
        t = np.clip(((p - a) @ ab) / float(ab @ ab), 0, 1)
        e = p - a - t[:, None] * ab
        k = np.sqrt((e * e).sum(-1))
        m = k < d
        d[m] = k[m]
        along[m] = (i + t[m]) * step_
    return d - r, along


# ---------------------------------------------------------------- outlines
def poly(u, v, pts, r=0.0):
    """Exact distance to a polygon in a plane, corners rounded by r."""
    pts = np.asarray(pts, np.float32)
    if r > 0:
        pts = inset(pts, r)
    d = np.full(u.shape, 1e9, np.float32)
    s = np.ones(u.shape, np.float32)
    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[i - 1]
        ex, ey = b - a
        wx, wy = u - a[0], v - a[1]
        t = np.clip((wx * ex + wy * ey) / (ex * ex + ey * ey), 0, 1)
        bx, by = wx - ex * t, wy - ey * t
        d = np.minimum(d, bx * bx + by * by)
        c1, c2, c3 = v >= a[1], v < b[1], ex * wy > ey * wx
        flip = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3)
        s = np.where(flip, -s, s)
    return s * np.sqrt(d) - r


def inset(pts, r):
    """Moves every edge inwards by r, so rounding gives the authored size back."""
    pts = np.asarray(pts, float)
    area = 0.5 * np.sum(pts[:, 0] * np.roll(pts[:, 1], -1) - np.roll(pts[:, 0], -1) * pts[:, 1])
    e = np.roll(pts, -1, 0) - pts
    e /= np.linalg.norm(e, axis=1, keepdims=True)
    n = np.column_stack([-e[:, 1], e[:, 0]]) * np.sign(area)
    out = []
    for i in range(len(pts)):
        a, b = n[i - 1], n[i]
        k = a + b
        k = k / max(0.35, 1 + a @ b)
        out.append(pts[i] + k * r)
    return np.asarray(out, np.float32)


def line(u, v, pts):
    """Unsigned distance to an open polyline."""
    d = np.full(u.shape, 1e9, np.float32)
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        ex, ey = bx - ax, by - ay
        t = np.clip(((u - ax) * ex + (v - ay) * ey) / (ex * ex + ey * ey), 0, 1)
        d = np.minimum(d, np.hypot(u - ax - ex * t, v - ay - ey * t))
    return d


def mirror(pts):
    """Right half of a symmetric outline, top to bottom, completed on the left."""
    pts = list(pts)
    return pts + [(-x, y) for x, y in reversed(pts) if abs(x) > 1e-6]


def groove(d, w=0.0011, depth=0.0016):
    """How far a panel line along |d| = 0 sinks the surface."""
    return depth * step(w, w * 0.45, np.abs(d)) if fine() else np.float32(0)


# ---------------------------------------------------------------- lofts
class Loft:
    """A faceted hull along an axis: each row is a station and the distance of
    every facet from the centre line, facets given by their compass angle.
    `m` sets how crisp the edges between the facets are."""

    def __init__(self, angles, rows, m=12.0, center=None, sym=True, soft=None):
        self.angles = np.radians(np.asarray(angles, float)).astype(np.float32)
        rows = np.asarray(rows, float)
        order = np.argsort(rows[:, 0])
        self.t = rows[order, 0]
        self.h = rows[order, 1:]
        self.m = m
        self.sym = sym
        self.center = center

    def __call__(self, x, t, f):
        """x sideways, t along, f toward angle zero. Radial distance."""
        if self.center is not None:
            ts, cx, cf = zip(*self.center)
            x = x - curve(t, ts, cx)
            f = f - curve(t, ts, cf)
        if self.sym:
            x = np.abs(x)
        r = np.sqrt(x * x + f * f) + 1e-6
        k = np.zeros_like(r)
        for i, a in enumerate(self.angles):
            h = curve(t, self.t, self.h[:, i])
            g = np.maximum((x * np.sin(a) + f * np.cos(a)) / h, 0)
            k += g ** self.m
        k = np.maximum(k ** (1 / self.m), 1e-4)
        return r * (1 - 1 / k)


# ---------------------------------------------------------------- noise
def _hash(i, j, k):
    n = (i * np.int32(-1918454973)) ^ (j * np.int32(-669632447)) ^ (k * np.int32(-887442657))
    n = (n ^ ((n >> 16) & 0xFFFF)) * np.int32(2146121005)
    n = (n ^ ((n >> 15) & 0x1FFFF)) * np.int32(-2073254261)
    return ((n ^ ((n >> 16) & 0xFFFF)) & 0xFFFFFF).astype(np.float32) * (1 / 16777216.0)


def noise(p, freq, seed=0, stretch=None):
    """Value noise in 0..1."""
    q = p * np.float32(freq)
    if stretch is not None:
        q = q * np.asarray(stretch, np.float32)
    f = np.floor(q)
    i = f.astype(np.int32)
    u = q - f
    u = u * u * (3 - 2 * u)
    i[:, 0] += seed * 131
    x, y, z = i.T
    a, b, c = u.T
    with np.errstate(over="ignore"):
        def row(dy, dz):
            lo = _hash(x, y + dy, z + dz)
            return lo + (_hash(x + 1, y + dy, z + dz) - lo) * a
        near = row(0, 0)
        near += (row(1, 0) - near) * b
        far = row(0, 1)
        far += (row(1, 1) - far) * b
    return near + (far - near) * c


def fbm(p, freq, octaves=4, seed=0, stretch=None):
    v = 0
    a = 0.5
    for o in range(octaves):
        v = v + a * noise(p, freq * 2.03 ** o, seed + 17 * o, stretch)
        a *= 0.5
    return v / (1 - 0.5 ** octaves)
