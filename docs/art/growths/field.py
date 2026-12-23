"""Signed distance sculpting for the Thorn growths: forms, meshing and baking.

Y up, like the game. A form is a function form(p) -> Field on an (n, 3) array.
"""

from concurrent.futures import ThreadPoolExecutor
from math import cos, pi, sin, tau

import numpy as np

F = np.float32


# ---------------------------------------------------------------- blending

def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b + (a - b) * h - k * h * (1.0 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def bump(x, w):
    """1 at 0, 0 beyond w."""
    return np.square(np.clip(1.0 - np.square(x / w), 0.0, 1.0))


def wrap(a):
    return (a + pi) % tau - pi


DETAIL = [1.0]


def fine(x):
    """Relief that belongs in the maps: left out of the mesh itself."""
    return x * F(DETAIL[0])


class Field:
    """Distance plus what the surface is made of, blended with it."""

    KEYS = ("tissue", "light", "wear", "tone")

    def __init__(self, d, tissue=0.0, light=0.0, wear=0.0, tone=0.5):
        self.d = d
        for k, v in zip(self.KEYS, (tissue, light, wear, tone)):
            setattr(self, k, np.broadcast_to(np.asarray(v, F), d.shape))

    def join(self, o, k=0.0, seam=0.0):
        """Union. k melts the forms together, seam darkens and lights the crease."""
        if k <= 0.0:
            take = o.d < self.d
            out = Field(np.minimum(self.d, o.d))
            for key in self.KEYS:
                setattr(out, key, np.where(take, getattr(o, key), getattr(self, key)))
            return out
        h = np.clip(0.5 + 0.5 * (o.d - self.d) / k, 0.0, 1.0)
        out = Field(o.d + (self.d - o.d) * h - k * h * (1.0 - h))
        h2 = step(0.2, 0.8, h)
        for key in self.KEYS:
            setattr(out, key, getattr(o, key) * (1.0 - h2) + getattr(self, key) * h2)
        if seam:
            out.light = out.light + seam * 4.0 * h * (1.0 - h)
        return out


# ---------------------------------------------------------------- noise

def _hash(x, y, z, s):
    h = (x * np.uint32(374761393) + y * np.uint32(668265263) + z * np.uint32(2147483647 - 1274126177) + np.uint32(s * 974711 + 13))
    h = (h ^ (h >> np.uint32(13))) * np.uint32(1274126177)
    h = (h ^ (h >> np.uint32(16))) * np.uint32(2654435761)
    return h ^ (h >> np.uint32(15))


def _cell(p):
    i = np.floor(p)
    f = (p - i).astype(F)
    i = i.astype(np.int32).astype(np.uint32)
    return i, f


def noise(p, s=0):
    """Smooth value noise in -1..1."""
    i, f = _cell(p)
    u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0)
    out = 0.0
    one = np.uint32(1)
    c = []
    for dz in (0, 1):
        for dy in (0, 1):
            for dx in (0, 1):
                h = _hash(i[:, 0] + one * np.uint32(dx), i[:, 1] + one * np.uint32(dy), i[:, 2] + one * np.uint32(dz), s)
                c.append((h & np.uint32(0xFFFF)).astype(F) * F(1.0 / 32767.5) - F(1.0))
    x, y, z = u[:, 0], u[:, 1], u[:, 2]
    a = lerp(lerp(c[0], c[1], x), lerp(c[2], c[3], x), y)
    b = lerp(lerp(c[4], c[5], x), lerp(c[6], c[7], x), y)
    out = lerp(a, b, z)
    return out


def fbm(p, s=0, octaves=3, gain=0.5):
    out = 0.0
    a = 1.0
    n = 0.0
    for k in range(octaves):
        out = out + a * noise(p * F(2.03**k) + F(17.3 * k), s + k)
        n += a
        a *= gain
    return out / n


def creases(p, s=0, octaves=2):
    """Sharp creases (1 on the line, 0 away from it)."""
    out = 0.0
    a = 0.65
    for k in range(octaves):
        out = out + a * np.square(1.0 - np.abs(noise(p * F(2.1**k) + F(9.1 * k), s + k)))
        a *= 0.5
    return out


def cells(p, s=0):
    """Worley: distance to the nearest point and to the nearest border."""
    i, f = _cell(p)
    d1 = np.full(len(p), 9.0, F)
    d2 = np.full(len(p), 9.0, F)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                h = _hash(i[:, 0] + np.uint32(dx & 0xFFFFFFFF), i[:, 1] + np.uint32(dy & 0xFFFFFFFF), i[:, 2] + np.uint32(dz & 0xFFFFFFFF), s)
                q = np.stack([(h & np.uint32(1023)), (h >> np.uint32(10)) & np.uint32(1023), (h >> np.uint32(20)) & np.uint32(1023)], 1).astype(F) / F(1023.0)
                v = np.array([dx, dy, dz], F) + 0.15 + 0.7 * q - f
                d = np.einsum("ij,ij->i", v, v)
                near = d < d1
                d2 = np.where(near, d1, np.minimum(d2, d))
                d1 = np.where(near, d, d1)
    d1 = np.sqrt(d1)
    return d1, np.sqrt(d2) - d1


# ---------------------------------------------------------------- forms

def turn(p, axis, a):
    c, s = F(cos(a)), F(sin(a))
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    if axis == "x":
        return np.stack([x, c * y - s * z, s * y + c * z], 1)
    if axis == "y":
        return np.stack([c * x + s * z, y, -s * x + c * z], 1)
    return np.stack([c * x - s * y, s * x + c * y, z], 1)


def ellipsoid(p, c, r):
    q = (p - np.array(c, F)) / np.array(r, F)
    k = np.sqrt(np.einsum("ij,ij->i", q, q)) + F(1e-6)
    g = q / np.array(r, F)
    m = np.sqrt(np.einsum("ij,ij->i", g, g)) + F(1e-6)
    return k * (k - 1.0) / m


def curve(points, n=12):
    """Catmull-Rom through (x, y, z, radius) rows."""
    p = np.array(points, float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    spans = len(p) - 3
    for j in range(n + 1):
        t = j / n * spans
        i = min(int(t), spans - 1)
        t -= i
        a, b, c, d = p[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t**3))
    return np.array(out, F)


def spline(path, u):
    """The rows of `path` as one smooth curve: value and slope at u (0 to the last row)."""
    p = np.vstack([2 * path[0] - path[1], path, 2 * path[-1] - path[-2]]).astype(F)
    i = np.clip(u.astype(int), 0, len(path) - 2)
    t = (u - i)[:, None].astype(F)
    a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
    k1, k2, k3 = c - a, 2 * a - 5 * b + 4 * c - d, 3 * b - a - 3 * c + d
    return 0.5 * (2 * b + t * (k1 + t * (k2 + t * k3))), 0.5 * (k1 + t * (2 * k2 + 3 * t * k3))


def frames(c):
    """A direction across the curve at each of its points, carried along it without a twist."""
    tan = np.gradient(c, axis=0)
    tan /= np.linalg.norm(tan, axis=1, keepdims=True)
    side = np.cross(tan[0], (0.31, 0.9, 0.22) if abs(tan[0][1]) < 0.9 else (0.9, 0.1, 0.42))
    out = []
    for t in tan:
        side = side - t * (side @ t)
        side = side / np.linalg.norm(side)
        out.append(side)
    return np.array(out, F)


def trace(p, path, reach=0.35):
    """The nearest place on a curve, for the points within `reach` of it: which
    points, u on its rows, the offset from it, its slope and row there. The
    rest get a cheap lower bound of their distance."""
    c, r = path[:, :3], path[:, 3]
    lo, hi = (c - r[:, None]).min(0) - reach, (c + r[:, None]).max(0) + reach
    inside = np.all((p > lo) & (p < hi), 1)
    bound = np.maximum(np.maximum(lo - p, p - hi).max(1), 0.0) + F(reach)
    q = p[inside]
    best = np.full(len(q), 1e9, F)
    u = np.zeros(len(q), F)
    for i in range(len(c) - 1):
        ab = c[i + 1] - c[i]
        ap = q - c[i]
        t = np.clip(ap @ ab / F(ab @ ab), 0.0, 1.0)
        v = ap - t[:, None] * ab
        d = np.sqrt(np.einsum("ij,ij->i", v, v)) - lerp(r[i], r[i + 1], t)
        near = d < best
        best = np.where(near, d, best)
        u = np.where(near, i + t, u)
    for _ in range(2):   # from the chord onto the curve, so that no bend shows its joints
        at, slope = spline(path, u)
        step_ = np.einsum("ij,ij->i", q - at[:, :3], slope[:, :3]) / (np.einsum("ij,ij->i", slope[:, :3], slope[:, :3]) + F(1e-9))
        u = np.clip(u + np.clip(step_, -0.6, 0.6), 0.0, len(c) - 1)
    at, slope = spline(path, u)
    return inside, bound, u, q - at[:, :3], slope[:, :3], at


def tube(p, path, reach=0.35):
    """Distance to a tapering tube, how far along it (0..1) and the angle round
    it. Points further than `reach` get a cheap lower bound."""
    path = np.asarray(path, F)
    inside, out, u, v, slope, at = trace(p, path, reach)
    along = np.zeros(len(p), F)
    around = np.zeros(len(p), F)
    if not inside.any():
        return out, along, around
    out[inside] = np.sqrt(np.einsum("ij,ij->i", v, v)) - np.maximum(at[:, 3], 0.002)
    knots = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path[:, :3], axis=0), axis=1))])
    along[inside] = np.interp(u, np.arange(len(path)), knots / knots[-1])
    slope = slope / (np.linalg.norm(slope, axis=1, keepdims=True) + F(1e-9))
    e1 = spline(np.column_stack([frames(path[:, :3]), path[:, 3]]), u)[0][:, :3]
    e1 = e1 - slope * np.einsum("ij,ij->i", e1, slope)[:, None]
    e2 = np.cross(slope, e1)
    around[inside] = np.arctan2(np.einsum("ij,ij->i", v, e2), np.einsum("ij,ij->i", v, e1))
    return out, along, around


# ---------------------------------------------------------------- meshing

POOL = ThreadPoolExecutor(8)


def _chunks(fn, p, n=60_000):
    return np.concatenate(list(POOL.map(lambda i: fn(p[i:i + n]), range(0, max(len(p), 1), n))))


def coarse(fn):
    """Runs fn on the form without its fine relief."""
    def run(*a, **k):
        DETAIL[0] = 0.0
        try:
            return fn(*a, **k)
        finally:
            DETAIL[0] = 1.0
    return run


def surface(form, lo, hi, h):
    """Surface nets over a sparse grid: only blocks near the surface are sampled
    at full resolution. Returns vertices and counter-clockwise triangles."""
    b = 8
    lo = np.array(lo, F)
    n = (np.ceil((np.array(hi) - lo) / h / b).astype(int)) * b
    blocks = n // b
    g = np.stack(np.meshgrid(*[np.arange(k) for k in blocks], indexing="ij"), -1).reshape(-1, 3)
    centre = lo + (g + 0.5).astype(F) * F(b * h)
    dist = lambda q: form(q).d
    d0 = _chunks(dist, centre)
    grid = np.repeat(np.repeat(np.repeat(d0.reshape(blocks), b, 0), b, 1), b, 2).astype(F)
    grid = np.pad(grid, ((0, 1),) * 3, mode="edge")
    near = g[np.abs(d0) < b * h * 1.25]
    o = np.stack(np.meshgrid(*[np.arange(b + 1)] * 3, indexing="ij"), -1).reshape(-1, 3)
    idx = (near[:, None, :] * b + o[None]).reshape(-1, 3)
    vals = _chunks(dist, lo + idx.astype(F) * F(h))
    grid[idx[:, 0], idx[:, 1], idx[:, 2]] = vals
    neg = grid < 0
    corner = np.stack(np.meshgrid([0, 1], [0, 1], [0, 1], indexing="ij"), -1).reshape(-1, 3)
    s = np.zeros(np.array(grid.shape) - 1, np.int8)
    for c in corner:
        s += neg[c[0]:c[0] + s.shape[0], c[1]:c[1] + s.shape[1], c[2]:c[2] + s.shape[2]]
    act = np.argwhere((s > 0) & (s < 8))
    where = np.full(s.shape, -1, np.int32)
    where[act[:, 0], act[:, 1], act[:, 2]] = np.arange(len(act))
    acc = np.zeros((len(act), 3), F)
    cnt = np.zeros(len(act), F)
    for a in corner:
        for ax in range(3):
            if a[ax]:
                continue
            e = a.copy()
            e[ax] = 1
            va = grid[act[:, 0] + a[0], act[:, 1] + a[1], act[:, 2] + a[2]]
            ve = grid[act[:, 0] + e[0], act[:, 1] + e[1], act[:, 2] + e[2]]
            cross = (va < 0) != (ve < 0)
            t = np.where(cross, va / np.where(cross, va - ve, 1.0), 0.0)
            pt = np.repeat(a[None].astype(F), len(act), 0)
            pt[:, ax] = t
            acc += pt * cross[:, None]
            cnt += cross
    v = lo + (act + acc / cnt[:, None]) * F(h)
    tris = []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        sl_a = [slice(1, k) for k in s.shape]
        sl_b = [slice(1, k) for k in s.shape]
        sl_a[ax], sl_b[ax] = slice(0, s.shape[ax]), slice(1, s.shape[ax] + 1)
        na, nb = neg[tuple(sl_a)], neg[tuple(sl_b)]
        e = np.argwhere(na != nb)
        flip = na[e[:, 0], e[:, 1], e[:, 2]]
        base = e + 1
        base[:, ax] -= 1
        q = []
        for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
            c = base.copy()
            c[:, u] -= du
            c[:, w] -= dw
            q.append(where[c[:, 0], c[:, 1], c[:, 2]])
        q = np.stack(q, 1)
        ok = (q >= 0).all(1)
        q, flip = q[ok], flip[ok]
        q[~flip] = q[~flip][:, ::-1]
        tris += [q[:, [0, 1, 2]], q[:, [0, 2, 3]]]
    t = np.concatenate(tris)
    return snap(form, v, h), t


def gradient(form, p, e):
    k = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], F)
    g = sum(row * _chunks(lambda q: form(q).d, p + row * F(e))[:, None] for row in k)
    return g / (np.linalg.norm(g, axis=1, keepdims=True) + F(1e-9))


def snap(form, p, limit, steps=2, e=None):
    start = p
    for _ in range(steps):
        g = gradient(form, p, e or limit * 0.4)
        p = p - g * np.clip(_chunks(lambda q: form(q).d, p), -limit, limit)[:, None]
    move = p - start
    far = np.linalg.norm(move, axis=1, keepdims=True)
    return start + move * np.minimum(1.0, 1.5 * limit / np.maximum(far, 1e-9)).astype(F)


# ---------------------------------------------------------------- baking

def raster(uv, tris, size):
    """Triangle and barycentrics of every covered texel."""
    tri = np.full((size, size), -1, np.int32)
    bary = np.zeros((size, size, 3), F)
    px = uv[tris] * size - 0.5
    for i, t in enumerate(px):
        lo = np.maximum(np.floor(t.min(0) - 0.7).astype(int), 0)
        hi = np.minimum(np.ceil(t.max(0) + 0.7).astype(int), size - 1)
        if (hi < lo).any():
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        a, b, c = t
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (x - c[0]) + (c[0] - b[0]) * (y - c[1])) / den
        w1 = ((c[1] - a[1]) * (x - c[0]) + (a[0] - c[0]) * (y - c[1])) / den
        w2 = 1.0 - w0 - w1
        # half a texel of slack, so no seam texel is left to the dilation
        slack = -0.7 / max(np.sqrt(abs(den)), 1.0)
        ok = (w0 >= slack) & (w1 >= slack) & (w2 >= slack)
        free = tri[y, x] < 0
        inner = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
        put = ok & (free | inner)
        tri[y[put], x[put]] = i
        bary[y[put], x[put]] = np.stack([w0[put], w1[put], w2[put]], 1)
    return tri, bary


def spill(tri, bary, uv, tris, size, rounds):
    """Carries every chart on past its border, along the plane of its last
    triangle, so that both sides of a seam are baked from the same surface."""
    px = uv[tris] * size - 0.5
    for _ in range(rounds):
        free = tri < 0
        grown = tri.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            near = np.roll(tri, (dy, dx), (0, 1))
            grown = np.where(free & (grown < 0), near, grown)
        y, x = np.nonzero(free & (grown >= 0))
        a, b, c = px[grown[y, x]].transpose(1, 0, 2)
        den = (b[:, 1] - c[:, 1]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 1] - c[:, 1])
        den = np.where(np.abs(den) < 1e-3, 1e-3, den)
        w0 = ((b[:, 1] - c[:, 1]) * (x - c[:, 0]) + (c[:, 0] - b[:, 0]) * (y - c[:, 1])) / den
        w1 = ((c[:, 1] - a[:, 1]) * (x - c[:, 0]) + (a[:, 0] - c[:, 0]) * (y - c[:, 1])) / den
        w = np.clip(np.stack([w0, w1, 1.0 - w0 - w1], 1), -3.0, 4.0)
        tri, bary = grown, bary.copy()
        bary[y, x] = w / w.sum(1, keepdims=True)
    return tri, bary


def occlusion(form, p, n, reach):
    """How open the surface is: distance lost against a flat plane."""
    out = 0.0
    total = 0.0
    for f, w in ((0.08, 1.0), (0.2, 1.0), (0.45, 0.9), (1.0, 0.8)):
        d = _chunks(lambda q: form(q).d, p + n * F(f * reach))
        out = out + w * np.clip(1.0 - d / F(f * reach), 0.0, 1.0)
        total += w
    return np.clip(1.0 - out / total, 0.0, 1.0)


def fill(img, mask, rounds=24):
    """Bleed colours past the island borders so mipmaps stay clean."""
    img, mask = img.copy(), mask.copy()
    for _ in range(rounds):
        if mask.all():
            break
        acc = np.zeros_like(img)
        cnt = np.zeros(mask.shape, F)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            m = np.roll(mask, (dy, dx), (0, 1))
            acc += np.roll(img, (dy, dx), (0, 1)) * m[..., None]
            cnt += m
        new = ~mask & (cnt > 0)
        img[new] = acc[new] / cnt[new][:, None]
        mask |= new
    img[~mask] = img[mask].mean(0)
    return img


def bake(form, v, n, uv, tris, size, unit=1.0):
    """Object-space normal + openness, and tissue / light / wear / tone."""
    tri, bary = raster(uv, tris, size)
    used = (tri >= 0).mean()
    tri, bary = spill(tri, bary, uv, tris, size, 4)
    on = tri >= 0
    t = tris[tri[on]]
    b = bary[on]
    p = np.einsum("ij,ijk->ik", b, v[t]).astype(F)
    m = np.einsum("ij,ijk->ik", b, n[t]).astype(F)
    m /= np.linalg.norm(m, axis=1, keepdims=True)
    # along the coarse normal onto the sculpt
    start = p
    travel = np.zeros(len(p), F)
    for _ in range(4):
        d = _chunks(lambda q: form(q).d, p)
        travel = np.clip(travel - 0.9 * d, -0.09 * unit, 0.09 * unit)
        p = start + m * travel[:, None]
    g = gradient(form, p, 0.004 * unit)
    away = np.einsum("ij,ij->i", g, m) < 0.05   # slipped onto a back face
    g[away] = m[away]
    ao = occlusion(form, p, g, 0.4 * unit)
    look = _chunks(lambda q: (lambda f: np.stack([getattr(f, k) for k in Field.KEYS], 1))(form(q)), p)
    na = np.zeros((size, size, 4), F)
    na[on] = np.column_stack([g * 0.5 + 0.5, ao])
    mk = np.zeros((size, size, 4), F)
    mk[on] = np.clip(look, 0.0, 1.0)
    return fill(na, on), fill(mk, on), used


# ---------------------------------------------------------------- distance

def coarsen(pos, tri, wedge, targets):
    """Levels of detail over the same vertices: collapses edges onto one of
    their ends, along the unwrap's seams only. Returns [(triangles, error)]."""
    import heapq

    face = tri.tolist()
    corner = wedge.tolist()
    ring_ = [set() for _ in pos]
    quad = np.zeros((len(pos), 4, 4))
    P = pos.astype(float)
    count = {}
    for f, t in enumerate(face):
        n = np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])
        n /= np.linalg.norm(n) + 1e-12
        k = np.append(n, -n @ P[t[0]])
        for i in range(3):
            ring_[t[i]].add(f)
            quad[t[i]] += np.outer(k, k)
            e = (t[i], t[(i + 1) % 3])
            count[tuple(sorted(e))] = count.get(tuple(sorted(e)), []) + [(e, n)]
    for sides in count.values():   # open borders stay put
        if len(sides) == 1:
            (u, v), n = sides[0]
            m = np.cross(P[v] - P[u], n)
            m /= np.linalg.norm(m) + 1e-12
            k = np.append(m, -m @ P[u])
            quad[u] += 4 * np.outer(k, k)
            quad[v] += 4 * np.outer(k, k)
    heap = []

    def price(u, v):
        h = np.append(P[v], 1.0)
        return float(h @ (quad[u] + quad[v]) @ h) + 1e-4 * float(((P[u] - P[v]) ** 2).sum())

    def around(u):
        return {x for f in ring_[u] for x in face[f]} - {u}

    for u in range(len(pos)):
        for v in around(u):
            heapq.heappush(heap, (price(u, v), u, v))
    alive = len(face)
    dead = [False] * len(face)
    worst = 0.0
    out = []
    for goal, limit in targets:
        while alive > goal and heap and worst < (0.5 * limit) ** 2:
            cost, u, v = heapq.heappop(heap)
            if not ring_[u] or not ring_[v]:
                continue
            shared = ring_[u] & ring_[v]
            if not shared or len(shared) > 2:
                continue
            now = price(u, v)
            if now > cost * 1.001 + 1e-12:
                heapq.heappush(heap, (now, u, v))
                continue
            swap = {}
            for f in shared:
                swap[corner[f][face[f].index(u)]] = corner[f][face[f].index(v)]
            rest = ring_[u] - shared
            if any(corner[f][face[f].index(u)] not in swap for f in rest):
                continue
            # no pinching: the only common neighbours are across the edge
            if len(around(u) & around(v)) > len(shared):
                continue
            ok = True
            for f in rest:
                t = face[f]
                q = [P[v] if x == u else P[x] for x in t]
                n0 = np.cross(P[t[1]] - P[t[0]], P[t[2]] - P[t[0]])
                n1 = np.cross(q[1] - q[0], q[2] - q[0])
                if n0 @ n1 <= 0.25 * np.linalg.norm(n0) * np.linalg.norm(n1):
                    ok = False
                    break
            if not ok:
                continue
            for f in shared:
                dead[f] = True
                for x in face[f]:
                    ring_[x].discard(f)
            for f in rest:
                i = face[f].index(u)
                face[f][i] = v
                corner[f][i] = swap[corner[f][i]]
                ring_[v].add(f)
            ring_[u] = set()
            quad[v] += quad[u]
            alive -= len(shared)
            worst = max(worst, cost / (np.trace(quad[v][:3, :3]) + 1e-9))
            for x in around(v):
                heapq.heappush(heap, (price(x, v), x, v))
                heapq.heappush(heap, (price(v, x), v, x))
        out.append((np.array([corner[f] for f in range(len(face)) if not dead[f]], np.int32), float(2.0 * np.sqrt(worst))))
    return out
