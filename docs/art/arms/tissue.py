"""What the two boss guns are sculpted from: distance fields that carry their
own colour and finish, and the parts both guns share.

Lengths are decimetres (the growths' tools, reused here, expect forms about a
metre across). Axes are the game's: +X right, +Y up, -Z down range.
"""

import sys
from math import pi, tau
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "growths"))
import field as fd  # noqa: E402
from field import F, bump, cells, creases, curve, fbm, fine, lerp, noise, step, tube, wrap  # noqa: E402

V = lambda *a: np.array(a, F)

# What a surface is made of: colour (linear), light from inside, roughness,
# metal, how clear it is (a membrane one sees into) and how wet.
LOOK = 8
GLOW, ROUGH, METAL, CLEAR, WET = 3, 4, 5, 6, 7


def look(n, colour, glow=0.0, rough=0.6, metal=0.0, clear=0.0, wet=0.0):
    out = np.zeros((n, LOOK), F)
    out[:, :3] = colour
    for i, v in ((GLOW, glow), (ROUGH, rough), (METAL, metal), (CLEAR, clear), (WET, wet)):
        out[:, i] = v
    return out


def blend(a, b, t):
    """Between two colours, by a weight per point."""
    return V(*a) + (V(*b) - V(*a)) * np.asarray(t, F)[:, None] if isinstance(a, tuple) else a + (V(*b) - a) * np.asarray(t, F)[:, None]


class Form:
    """A distance and, only when asked, the look of the surface there."""

    def __init__(self, d, skin):
        self.d, self.skin = d, skin

    def join(self, o, k=0.0, crease=0.0):
        """Union. k melts the forms together, crease darkens and wets the joint."""
        if k <= 0.0:
            take = o.d < self.d
            return Form(np.minimum(self.d, o.d), lambda: np.where(take[:, None], o.skin(), self.skin()))
        h = np.clip(0.5 + 0.5 * (o.d - self.d) / F(k), 0.0, 1.0)

        def skin():
            w = step(0.25, 0.75, h)[:, None]
            out = o.skin() * (1.0 - w) + self.skin() * w
            if crease:
                fold = 4.0 * h * (1.0 - h)
                out[:, :3] *= (1.0 - crease * fold)[:, None]
                out[:, WET] += crease * fold
            return out
        return Form(o.d + (self.d - o.d) * h - F(k) * h * (1.0 - h), skin)

    def cut(self, o, k=0.05):
        """Takes o away. The cut face is made of what o is made of."""
        h = np.clip(0.5 + 0.5 * (self.d + o.d) / F(k), 0.0, 1.0)

        def skin():
            w = step(0.2, 0.7, h)[:, None]
            return o.skin() * (1.0 - w) + self.skin() * w
        return Form(self.d * h - o.d * (1.0 - h) + F(k) * h * (1.0 - h), skin)


def within(p, lo, hi, fn, pad=0.14):
    """Sculpts only the points near a part. The rest get a safe distance."""
    lo, hi = V(*lo), V(*hi)
    away = np.maximum(np.maximum(lo - p, p - hi), 0.0)
    far = np.sqrt(np.einsum("ij,ij->i", away, away)) + F(0.002)
    near = far < pad
    if not near.any():
        return Form(far, lambda: np.zeros((len(p), LOOK), F))
    f = fn(p[near])
    d = far.copy()
    d[near] = f.d

    def skin():
        out = np.zeros((len(p), LOOK), F)
        out[near] = f.skin()
        return out
    return Form(d, skin)


def box_of(path, r=0.0):
    a = np.asarray(path, float)
    w = a[:, 3:4] + r
    return tuple((a[:, :3] - w).min(0)), tuple((a[:, :3] + w).max(0))


def pack(*a):
    return np.stack(np.broadcast_arrays(*[np.asarray(x, F) for x in a]), 1)


def pits(q, seed, r=0.33):
    """Pores: 1 in the middle of one."""
    c, _ = cells(q, seed)
    return bump(c, r)


# ---------------------------------------------------------------- materials

class Hide:
    """Colours of one creature's shell, flesh and horn."""

    def __init__(self, deep, mid, bright, rim, flesh, raw, horn=(0.60, 0.52, 0.38), root=(0.10, 0.045, 0.025), metal=(0.10, 0.085, 0.08),
                 edge=1.0, sheen=0.0):
        """edge: how wide the pale rim of a plate is. sheen: how polished it is."""
        self.edge, self.sheen = edge, sheen
        self.deep, self.mid, self.bright, self.rim, self.flesh, self.raw, self.horn, self.root, self.metal = deep, mid, bright, rim, flesh, raw, horn, root, metal


def plate(p, h, hide, at, tip, out, long, wide, seed, thick=0.055, tuck=-0.03, lift=0.10, shape=None, light=0.0, keel=0.5, bend=0.0):
    """One chitin plate lying over a body whose distance is h. It runs from its
    root (tucked under the plate before it) to a raised point along `tip`."""
    at, t, n = V(*at), V(*tip), V(*out)
    t = t / np.linalg.norm(t)
    n = n - t * (n @ t)
    n = n / np.linalg.norm(n)
    s = np.cross(t, n)
    r = max(long, wide) + 0.12

    def body(q, hh):
        v = q - at
        u = (v @ t) / F(long)
        x = v @ s + F(bend) * u * u
        soft = noise(q * F(2.6), seed)
        w = F(wide) * piece(u, *(shape or ((-1.0, 0.70), (-0.35, 1.0), (0.25, 0.86), (0.75, 0.42), (1.06, 0.0))))
        w = np.maximum(w * (1.0 + 0.10 * soft + fine(0.05) * noise(pack(u * 9.0, seed, np.sign(x)), seed + 1)), 0.0)
        slope = 0.84
        e = fd.smax((np.abs(x) - w) * slope, (-1.0 - u) * F(long), F(0.35 * wide))      # a rounded root
        e = np.maximum(e, (v @ n) * -1.0 - 0.95 * F(r))
        inward = np.clip(-e / F(wide), 0.0, 1.0)            # 0 on the edge, 1 along the middle
        ridge = np.exp(-np.square(x / (0.30 * wide)))
        mid = lerp(tuck, lift, step(-1.0, 0.9, u)) + 0.055 * keel * ridge + 0.05 * keel * inward
        half = F(thick) * (0.26 + 0.64 * step(0.0, 0.45, inward)) + F(0.007) * bump(inward - 0.08, 0.10)
        rnd = 0.8 * half
        a, b = np.abs(hh - mid) - half + rnd, e + rnd
        d = np.minimum(np.maximum(a, b), 0.0) + np.hypot(np.maximum(a, 0.0), np.maximum(b, 0.0)) - rnd
        # it grew from its root: ridges run parallel to its edge, fibres to its point
        warp = 0.13 * noise(q * F(4.5), seed + 2) + 0.05 * noise(q * F(12.0), seed + 3)
        lines = (inward * 10.0 + 0.9 * (1.0 - u) + 3.0 * warp) % 1.0
        ring = lines * step(1.0, 0.80, lines) * (0.30 + 0.70 * step(0.75, 0.25, inward)) * (0.55 + 0.45 * noise(q * F(5.0), seed + 12))
        fibre = noise(pack(x / wide * 13.0 + seed, u * 2.2, hh * 3.0), seed + 4)
        hair = noise(pack(x / wide * 34.0 + seed, u * 4.0, hh * 5.0), seed + 5)
        pore = pits(q * F(11.0), seed + 6) * step(-0.1, 0.4, noise(q * F(3.0), seed + 7)) * step(0.10, 0.30, inward)
        nick = step(0.42, 0.62, noise(q * F(9.0), seed + 8)) * step(0.16, 0.0, inward)
        d = d - 0.009 * ring * step(0.02, 0.2, inward) - fine(0.007) * fibre - fine(0.0035) * hair + fine(0.016) * pore + fine(0.020) * nick
        top = step(-0.4, 0.4, (hh - mid) / half)

        def skin():
            blot = fbm(q * F(3.2) + F(seed), seed + 9, 3)
            tone = np.clip(0.42 + 0.75 * blot + 0.22 * fibre + 0.20 * hair + 0.24 * (ring - 0.5), 0.0, 1.0)
            c = blend(hide.deep, hide.mid, step(0.12, 0.60, tone))
            c = blend(c, hide.bright, 0.85 * step(0.55, 0.98, tone))
            edge = step(0.095 * hide.edge, 0.010, inward + (0.09 * warp + 0.05 * fibre) * F(hide.edge) + 0.02 * hair)
            if hide.edge < 1.0:
                edge = edge * (0.15 + 0.85 * top)        # the side of it is dark
            vein = step(0.72, 0.95, 1.0 - np.abs(noise(q * F(5.5) + F(3.0), seed + 10))) * step(0.5, 0.1, inward)
            c = blend(c, tuple(0.45 * np.array(hide.deep) + 0.10 * np.array(hide.rim)), 0.75 * step(0.34, 0.12, inward + 0.12 * warp) * (1.0 - edge))
            c = blend(c, hide.rim, np.clip(0.92 * edge + 0.40 * hide.edge * vein, 0, 1))
            worn = np.clip(1.3 * step(0.10 * hide.edge, 0.0, inward) * (0.4 + 0.7 * hair) + 0.35 * ridge * step(0.5, 1.0, lines) * step(0, 0.5, hair), 0, 1) * top
            c = blend(c, tuple(1.7 * np.array(hide.rim) + 0.04), 0.70 * worn)
            c = c * (0.35 + 0.65 * top)[:, None] * (1.0 - 0.65 * pore)[:, None]
            rough = np.clip(0.36 - 0.13 * hide.sheen + 0.14 * fibre + 0.10 * hair + 0.16 * edge + 0.25 * pore - 0.10 * blot, 0.16, 0.9)
            return look(len(q), c, light * step(0.25, -0.6, (hh - mid) / half) * step(0.5, 0.1, inward), rough, 0.0, 0.0, (0.30 + 0.45 * hide.sheen) * (1.0 - edge))
        return Form(d, skin)
    lo, hi = at - r, at + r
    mask = np.abs(h) < 0.55
    far = np.maximum(np.abs(h) - 0.30, 0.20)

    def fn(q, keep):
        return body(q, h[keep])
    return _masked(p, lo, hi, mask, far, fn)


def _masked(p, lo, hi, mask, far, fn, pad=0.14):
    away = np.maximum(np.maximum(lo - p, p - hi), 0.0)
    box = np.sqrt(np.einsum("ij,ij->i", away, away)) + F(0.002)
    near = (box < pad) & mask
    d = np.where(mask, box, np.maximum(far, np.minimum(box, 0.3))).astype(F)
    if not near.any():
        return Form(d, lambda: np.zeros((len(p), LOOK), F))
    f = fn(p[near], near)
    d[near] = f.d

    def skin():
        out = np.zeros((len(p), LOOK), F)
        out[near] = f.skin()
        return out
    return Form(d, skin)


def piece(x, *knots):
    out = np.full(len(x), knots[0][1], F)
    for (a, va), (b, vb) in zip(knots, knots[1:]):
        out = np.where(x > a, lerp(va, vb, step(a, b, x)), out)
    return out


def horn(p, path, hide, seed, grow=0.055, dark=0.55, tip=0.0, flat=0.0, glow=0.0):
    """A curved horn: brown and scaly where it leaves the flesh, ivory and
    polished toward the point. path: x, y, z, radius rows."""
    path = curve(path, 14)
    lo, hi = box_of(path)

    def fn(q):
        d, t, a = tube(q, path, 0.4)
        size = np.interp(t, np.linspace(0, 1, len(path)), path[:, 3]).astype(F)
        n = noise(q * F(4.0), seed)
        rings = np.cos(t * tau * 9.0 + 2.6 * n + 0.6 * np.cos(a)) * step(0.75, 0.0, t)
        flute = noise(pack(np.cos(a) * 4.0, np.sin(a) * 4.0, t * 3.0) + F(seed), seed + 1)
        hair = noise(pack(np.cos(a) * 11.0, np.sin(a) * 11.0, t * 7.0) + F(seed), seed + 2)
        d = d - size * (0.5 * grow * rings + fine(0.09) * flute + fine(0.045) * hair) - F(flat) * size * np.cos(2 * a)

        def skin():
            u = np.clip(t + 0.10 * flute + 0.05 * hair, 0, 1)
            c = blend(hide.root, hide.horn, step(dark * 0.35, dark * 1.25, u))
            c = blend(c, hide.root, 0.55 * np.clip(rings, 0, 1) * step(0.75, 0.2, t))
            c = blend(c, tuple(0.35 * np.array(hide.root)), 0.8 * tip * step(0.72, 1.0, u))
            c = c * (0.86 + 0.20 * hair + 0.10 * flute)[:, None]
            return look(len(q), c, glow * np.exp(-np.square(wrap(a) * 2.6)), np.clip(0.52 - 0.22 * u + 0.12 * hair + 0.1 * np.maximum(rings, 0), 0.18, 0.9), 0, 0, 0.25)
        return Form(d, skin)
    return within(p, lo, hi, fn, 0.16)


def sinew(p, path, hide, seed, knots=0.0, wet=0.7, tone=0.0):
    """A cord of tendon: twisted fibres, a sheen, pale where it is stretched."""
    path = curve(path, 16)
    lo, hi = box_of(path)

    def fn(q):
        d, t, a = tube(q, path, 0.35)
        size = np.interp(t, np.linspace(0, 1, len(path)), path[:, 3]).astype(F)
        n = noise(q * F(5.0), seed)
        twist = np.cos(3.0 * a + t * 26.0 + n)
        thread = np.cos(9.0 * a + t * 60.0 + 3.0 * n)
        d = d - size * (0.10 * twist + fine(0.07) * thread + 0.10 * n + knots * np.square(np.cos(t * pi * 6.0)))

        def skin():
            c = blend(hide.raw, hide.flesh, np.clip(0.5 + 0.4 * n + 0.3 * twist, 0, 1))
            c = blend(c, hide.horn, np.clip(tone + 0.28 * np.maximum(thread, 0) * np.maximum(twist, 0), 0, 1))
            return look(len(q), c, 0.0, np.clip(0.40 - 0.1 * twist + 0.1 * n, 0.2, 0.8), 0, 0, wet)
        return Form(d, skin)
    return within(p, lo, hi, fn)


def forged(q, d, hide, seed, tint=(0.16, 0.12, 0.09)):
    """Oil-dark metal beaten to shape, bronze where hands and flesh rub it."""
    beat = noise(q * F(5.5), seed)
    pit = pits(q * F(15.0), seed + 1, 0.30) * step(0.0, 0.5, noise(q * F(4.0), seed + 2))
    grain = noise(q * V(30.0, 30.0, 8.0), seed + 3)
    d = d - fine(0.010) * beat + fine(0.010) * pit - fine(0.002) * grain

    def skin():
        rub = step(0.0, 0.55, beat + 0.45 * grain)
        c = blend(hide.metal, tint, 0.25 + 0.65 * rub)
        c = blend(c, (0.015, 0.012, 0.012), 0.8 * pit)
        return look(len(q), c, 0.0, np.clip(0.40 - 0.10 * rub + 0.10 * grain + 0.3 * pit, 0.2, 0.9), np.clip(0.95 - 0.5 * pit, 0, 1), 0, 0.15)
    return Form(d, skin)


def slab(q, c, half, r):
    e = np.abs(q - V(*c)) - V(*half) + F(r)
    return np.sqrt(np.einsum("ij,ij->i", np.maximum(e, 0), np.maximum(e, 0))) + np.minimum(e.max(1), 0.0) - F(r)


def grip(p, hide, seed):
    """The post in the firing hand, the same on every gun: from (0, -0.45, 0) to
    (0, -1.35, 0.28), 0.34 across and 0.48 deep, a little waisted. Horn, bound
    in a cord of gut. In front of it hangs the claw one pulls."""
    a, b = V(0, -0.45, 0.0), V(0, -1.35, 0.28)
    axis = (b - a) / np.linalg.norm(b - a)
    fore = V(0, axis[2], -axis[1])

    def post(q):
        v = q - a
        t = (v @ axis) / F(np.linalg.norm(b - a))
        x, z = v[:, 0], v @ fore
        waist = 1.0 - 0.07 * bump(t - 0.45, 0.6) + 0.20 * step(0.93, 1.10, t)
        swell = 0.04 * np.cos(t * tau * 2.0 + 0.5) * step(0.0, 0.3, -z)      # it fits the fingers
        k = np.sqrt(np.square(x / 0.17) + np.square((z + swell * 0.3) / 0.24)) / waist
        d = (k - 1.0) * 0.185
        end = (np.abs(t - 0.44) - 0.66) * F(np.linalg.norm(b - a))
        d = np.maximum(d, end + 0.10 * np.square(np.minimum(k, 1.3)))
        ang = np.arctan2(x / 0.17, z / 0.24)
        n = noise(q * F(6.0), seed)
        # two cords cross at the front and the back, with the horn between them
        lean = 0.10 * np.sin(ang)
        cord = np.zeros(len(q), F)
        thread = cord
        for i, way in enumerate((1.0, -1.0)):
            c_ = wrap((t + way * lean) * tau * 5.5 + i * 0.4) / (tau * 5.5) / 0.036
            one = np.sqrt(np.clip(1.0 - np.square(c_), 0, 1))
            thread = np.where(one > cord, np.cos(c_ * 5.0 + ang * way * 9.0 + t * 60.0), thread)
            cord = np.maximum(cord, one * (1.0 if i else 0.85))
        bound = step(0.02, 0.08, t) * step(0.98, 0.92, t) * step(0.05, 0.25, cord)
        grainy = noise(pack(ang * 6.0, t * 5.0, 0.0), seed + 1)
        d = d - bound * (0.016 * cord + fine(0.003) * thread) - fine(0.004) * n - fine(0.004) * grainy

        def skin():
            gut = blend((0.022, 0.010, 0.010), (0.115, 0.052, 0.036), np.clip(0.05 + 0.6 * cord + 0.25 * thread + 0.3 * n, 0, 1))
            bone = blend(tuple(0.5 * np.array(hide.root)), tuple(0.55 * np.array(hide.horn)), np.clip(0.22 + 0.45 * n + 0.35 * grainy, 0, 1))
            c = bone * (1 - bound[:, None]) + gut * bound[:, None]
            return look(len(q), c, 0.0, np.clip(0.62 - 0.12 * cord + 0.1 * n, 0.3, 0.9), 0.0, 0.0, 0.1)
        return Form(d, skin)
    out = within(p, (-0.26, -1.62, -0.36), (0.26, -0.28, 0.66), post)
    claw = horn(p, [(0, -0.30, -0.66, 0.085), (0, -0.46, -0.555, 0.075), (0, -0.62, -0.465, 0.055), (0, -0.80, -0.475, 0.022)], hide, seed + 5, tip=0.6, dark=0.7)
    return out, claw


def saddle(p, hide, seed, y=-0.58, z=(-2.98, -2.02), half=0.275):
    """The rest for the other hand: its underside passes through (0, -0.58, -2.5)."""
    mid = 0.5 * (z[0] + z[1])

    def fn(q):
        d = slab(q, (0, y + 0.20, mid), (half, 0.20, 0.5 * (z[1] - z[0])), 0.17)
        flute = np.cos((q[:, 2] - mid) * tau / 0.16)
        d = d + 0.007 * (1.0 - flute) * step(0.5, 0.35, np.abs(q[:, 2] - mid)) * step(-0.30, -0.42, q[:, 1])
        return forged(q, d, hide, seed)
    return within(p, (-half, y, z[0]), (half, y + 0.40, z[1]), fn)
