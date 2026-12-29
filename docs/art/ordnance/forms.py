"""The guns the Thorn carry, as distance fields, in the frame of the
player's hand: -Z along the bore, Y up, metres. A form is form(p) -> Stuff.

Each has the same grip (GRIP) and, but for the one-handed Spitter, the same
saddle for the left palm (SADDLE). `u` is the distance forward, -z.
"""

from math import cos, pi, sin, tau

import numpy as np

from field import F, bump, cells, curve, fine, lerp, noise, smax, smin, step, tube, wrap

V = lambda *a: np.array(a, F)
GRIP = (V(0, -0.045, 0.0), V(0, -0.135, 0.028), 0.017, 0.024)   # from, to, half width, half depth
SADDLE = V(0, -0.058, -0.25)


def pack(*a):
    return np.stack(np.broadcast_arrays(*[np.asarray(x, F) for x in a]), 1)


def rows(x, *knots):
    """A smooth curve through (x, y) knots that never overshoots them, flat beyond."""
    k = np.array(knots, float)
    h, m = np.diff(k[:, 0]), np.diff(k[:, 1]) / np.diff(k[:, 0])
    t = np.zeros(len(k))
    for i in range(1, len(k) - 1):
        if m[i - 1] * m[i] > 0:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            t[i] = (a + b) / (a / m[i - 1] + b / m[i])
    t[0], t[-1] = m[0], m[-1]
    x = np.asarray(x, F)
    i = np.clip(np.searchsorted(k[:, 0], x) - 1, 0, len(h) - 1)
    w, y0, y1 = h[i].astype(F), k[i, 1].astype(F), k[i + 1, 1].astype(F)
    s = np.clip((x - k[i, 0].astype(F)) / w, 0, 1)
    d0, d1 = t[i].astype(F) * w, t[i + 1].astype(F) * w
    return ((2 * s - 3) * s * s + 1) * y0 + ((s - 2) * s + 1) * s * d0 + (3 - 2 * s) * s * s * y1 + (s - 1) * s * s * d1


class Stuff:
    """Distance, what the surface is made of and what the light in it does."""

    MADE = ("chitin", "horn", "metal", "sinew", "gland")
    KEYS = MADE + ("light", "tone", "mark", "slide", "swell")

    def __init__(self, d, made="metal", light=0.0, tone=0.5, mark=0.0, slide=0.0, swell=0.0):
        self.d = np.asarray(d, F)
        for k in self.MADE:
            setattr(self, k, np.full(self.d.shape, 1.0 if k == made else 0.0, F))
        for k, v in zip(self.KEYS[5:], (light, tone, mark, slide, swell)):
            setattr(self, k, np.broadcast_to(np.asarray(v, F), self.d.shape))

    def blend(self, o, w, d):
        out = Stuff.__new__(Stuff)
        out.d = d
        for k in self.KEYS:
            setattr(out, k, lerp(getattr(self, k), getattr(o, k), w))
        return out

    def join(self, o, k=0.0):
        """Union. k melts the forms together; what they are made of changes over a third of that."""
        if k <= 0.0:
            return self.blend(o, (o.d < self.d).astype(F), np.minimum(self.d, o.d))
        h = np.clip(0.5 + 0.5 * (self.d - o.d) / k, 0.0, 1.0)
        return self.blend(o, step(0.36, 0.64, h), lerp(self.d, o.d, h) - k * h * (1.0 - h))

    def turn(self, made, w):
        """Changes what it is made of where w is 1."""
        for k in self.MADE:
            setattr(self, k, getattr(self, k) * (1 - w) + (w if k == made else 0.0))
        return self

    def cut(self, d, k=0.0):
        """Takes away what lies inside d."""
        self.d = smax(self.d, -d, k) if k else np.maximum(self.d, -d)
        return self


def within(p, lo, hi, fn, pad=0.012):
    """Works out a part only near where it is. lo, hi: its bounds."""
    lo, hi = V(*lo) - F(pad), V(*hi) + F(pad)
    far = np.maximum(np.maximum(lo - p, p - hi), 0.0)
    out = Stuff(np.sqrt(np.einsum("ij,ij->i", far, far)) + F(pad))
    inside = np.all((p > lo) & (p < hi), 1)
    if inside.any():
        f = fn(p[inside])
        for k in ("d",) + Stuff.KEYS:
            a = np.array(getattr(out, k))
            a[inside] = getattr(f, k)
            setattr(out, k, a)
    return out


def all_of(p, parts):
    """parts: (blend, field) rows."""
    out = parts[0][1]
    for k, f in parts[1:]:
        out = out.join(f, k)
    return out


# ---------------------------------------------------------------- solids

def oval(x, y, rx, ry):
    """Distance to an ellipse whose radii may differ from point to point."""
    a, b = x / rx, y / ry
    k = np.sqrt(a * a + b * b) + F(1e-5)
    return k * (k - 1.0) / (np.sqrt(np.square(a / rx) + np.square(b / ry)) + F(1e-5))


def ends(d, u, a, b, r):
    """Closes a long form at u = a and b, with edges of radius r."""
    e = np.maximum(a - u, u - b) + r
    d = d + r
    return np.minimum(np.maximum(d, e), 0) + np.hypot(np.maximum(d, 0), np.maximum(e, 0)) - r


def lathe(rho, u, profile, r=0.002):
    """A turned part: (u, radius) rows, straight between them."""
    us = np.array([k[0] for k in profile], F)
    rs = np.array([k[1] for k in profile], F)
    i = np.clip(np.searchsorted(us, u) - 1, 0, len(us) - 2)
    slope = (rs[i + 1] - rs[i]) / (us[i + 1] - us[i])
    here = rs[i] + slope * np.clip(u - us[i], 0, us[i + 1] - us[i])
    return ends((rho - here) / np.sqrt(1 + np.minimum(slope * slope, 4.0)), u, us[0], us[-1], r)


def band(rho, u, at, r, w, h=None):
    """A ring of half width w and height h that sits on radius r."""
    h = h or w
    return ends(rho - r - h, u, at - w, at + w, min(w, h) * 0.8)


# ---------------------------------------------------------------- matter

def forged(p, d, seed, dents=0.00035):
    """Hammered, then rubbed smooth on what stands out."""
    c, edge = cells(p * F(130.0), seed)
    n = noise(p * F(55.0), seed + 1)
    scale = fine(1.0)
    d = d + scale * F(dents) * (np.square(np.clip(0.75 - c, 0, 1)) * 2.4 + 0.5 * n) + scale * F(0.00012) * noise(p * F(420.0), seed + 2)
    return d, np.clip(0.5 + 0.30 * n - 0.22 * c, 0, 1)


def fibres(p, across, along, d, seed, deep=0.0005):
    """Sinew: strands that run along, wet and torn."""
    n = noise(p * F(60.0), seed)
    f = noise(pack(across * 900.0 + 2.0 * n, along * 45.0, n * 0), seed + 1)
    g = noise(pack(across * 380.0 + 3.0 * n, along * 25.0, n * 0), seed + 2)
    return d - fine(F(deep)) * (0.6 * g + 0.4 * f), np.clip(0.45 + 0.33 * g + 0.22 * f, 0, 1)


def horn(p, across, along, d, seed, deep=0.0004):
    """Keratin: long fibres and slow rings of growth."""
    n = noise(p * F(45.0), seed)
    f = noise(pack(across * 520.0, along * 26.0 + n, n * 0 + seed), seed + 1)
    ring = np.sin(along * 620.0 + 3.5 * n)
    crack = np.power(np.clip(1.0 - np.abs(noise(pack(across * 330.0, along * 16.0 + 2.0 * n, n * 0 + seed), seed + 2)) * 2.4, 0, 1), 5.0)
    streak = noise(pack(across * 210.0, along * 9.0, n * 0 + seed), seed + 3)
    return d - fine(F(deep)) * (0.55 * f + 0.45 * ring - 1.3 * crack), np.clip(0.5 + 0.20 * f + 0.03 * ring + 0.22 * n + 0.32 * streak - 0.45 * crack, 0, 1)


def vessels(p, seed, f=90.0):
    """Branching veins: 1 on the line."""
    q = p + F(0.004) * pack(noise(p * F(110.0), seed), noise(p * F(110.0), seed + 1), noise(p * F(110.0), seed + 2))
    big = np.power(np.clip(1.0 - np.abs(noise(q * F(f), seed + 3)) * 2.3, 0, 1), 4.0)
    small = np.power(np.clip(1.0 - np.abs(noise(q * F(f * 2.7), seed + 4)) * 2.0, 0, 1), 4.0)
    return np.clip(big + 0.5 * small, 0, 1)


def gland(p, d, seed, light=1.0, deep=0.0011, swell=1.0, f=90.0):
    """A membrane with vessels under it, over what shines."""
    v = vessels(p, seed, f)
    cloud = noise(p * F(70.0), seed + 7)
    froth, _ = cells(p * F(300.0), seed + 8)
    d = d - fine(F(deep)) * (0.75 * v + 0.35 * cloud) - fine(F(0.00025)) * np.clip(0.6 - froth, 0, 1)
    return Stuff(d, "gland", light=light * (0.72 + 0.28 * cloud), tone=np.clip(0.70 + 0.30 * cloud - 0.62 * v + 0.12 * (0.5 - froth), 0, 1), swell=swell)


def scute(p, skin, s, u, wide, seed, thick=0.004, lift=None, lines=260.0, made="chitin", lip=0.0011, tip=0.55, keel=0.0):
    """A plate of chitin that has grown on a body. skin: distance to that body,
    s: metres round it from the middle of the plate, wide: (u, half width) rows
    that close to nothing at both ends, lift: (u, extra height) rows."""
    w = rows(u, *wide)
    n = noise(p * F(38.0), seed)
    e = (np.abs(s) - w - F(0.0016) * n - fine(F(0.0005)) * noise(p * F(260.0), seed + 1)) * F(0.9)
    e = np.maximum(e, np.maximum(wide[0][0] - u, u - wide[-1][0]))
    top = F(thick) + (rows(u, *lift) if lift is not None else 0.0)
    x = np.clip(s / np.maximum(w, 0.002), -1, 1)
    top = top * (1.0 - 0.30 * x * x) + F(lip) * bump(e + 0.0035, 0.0035) + F(keel) * np.exp(-np.square(s / 0.004))
    h = skin - top
    under = e + 0.40 * np.clip(-h, 0, 0.012)      # its edge stands off the body a little
    r = min(0.0016, thick * 0.45)
    a, b = h + r, under + r
    d = np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - r
    # it grew from the middle outwards, a line at a time
    line = np.sin((e + 0.0022 * n) * lines * tau)
    grown = step(-0.022, -0.002, e)
    pore, _ = cells(p * F(420.0), seed + 3)
    vein = np.power(np.clip(1.0 - np.abs(noise(pack(s * 170.0, u * 55.0, s * 0) + 0.8 * n[:, None], seed + 4)) * 2.2, 0, 1), 3.0)
    d = d - fine(F(0.00017)) * line * (0.10 + 0.90 * grown) - fine(F(0.00045)) * vein * (1 - 0.6 * grown) + fine(F(0.0003)) * np.square(np.clip(0.55 - pore, 0, 1)) * 3.0
    out = Stuff(d, made, tone=np.clip(0.48 + 0.30 * n + 0.07 * line * grown - 0.12 * vein - 0.25 * step(-0.004, 0.0, e), 0, 1), mark=np.clip(1.0 - np.abs(x), 0, 1))
    out.rim = e
    pale = np.clip(tip * step(0.35, 0.0, w / max(k[1] for k in wide)) + 0.38 * bump(e + 0.0025, 0.0035) * (0.5 + 0.6 * n), 0, 1)
    return out.turn("horn", pale)


def seam(under, over, wide=0.0050, light=1.0):
    """Light in the gap where one plate slides under the edge of the next."""
    w = step(wide, wide * 0.55, over.rim) * step(-0.004, 0.0, over.rim)
    under.d = under.d + F(0.0016) * w
    under.light = np.maximum(under.light, w * F(light))
    under.turn("gland", step(0.3, 0.7, w))


def cord(p, path, seed, made="sinew", reach=0.07, light=0.0, slide=0.0, rings=0.0, squash=0.0):
    """A tendon, duct or thorn along a path of (x, y, z, radius) rows."""
    path = np.asarray(path, F)
    d, t, a = tube(p, path, reach)
    size = np.interp(t, np.linspace(0, 1, len(path)), path[:, 3]).astype(F)
    long = t * F(np.linalg.norm(np.diff(path[:, :3], axis=0), axis=1).sum())
    round_ = a * size
    if made == "horn":
        d, tone = horn(p, round_, long, d, seed)
    elif made == "metal":
        d, tone = forged(p, d, seed)
    else:
        d, tone = fibres(p, round_ + 0.35 * long, long, d, seed)
    if rings:
        d = d - F(rings) * np.square(np.cos(long * 400.0 + 0.7 * np.cos(a + seed)))
    return Stuff(d, made, tone=tone, light=light, slide=slide), t


def curve_of(*knots, n=10):
    return curve(knots, n)


def grip(p, seed):
    """The post the right hand closes round, bound in sinew over horn."""
    a, b, rx, rz = GRIP
    axis = b - a
    long = float(np.linalg.norm(axis))
    axis = axis / long
    front = np.cross(axis, V(1, 0, 0))
    q = p - a
    t = q @ axis
    x, f = q[:, 0], q @ front
    k = (1.0 - 0.055 * bump(t / long - 0.55, 0.45) + 0.02 * step(0.9, 1.0, t / long)).astype(F)
    d = ends(oval(x, f, rx * k, rz * k), t, -0.035, long + 0.004, 0.008)
    ang = np.arctan2(x / rx, f / rz)
    # a strap wound round it, each turn over the last
    w = (t + 0.0035 * ang / pi) / 0.0092
    turn_ = w - np.floor(w)
    wrap_ = step(0.0, 0.10, turn_) * (1.0 - 0.35 * turn_) * step(0.0, 0.06, t / long) * step(1.0, 0.93, t / long)
    d2, tone = fibres(p, t, ang * 0.02, d, seed)
    out = Stuff(d2 - fine(F(0.0011)) * (wrap_ - 0.4), "sinew", tone=np.clip(tone * 0.85 + 0.25 * wrap_ - 0.05, 0, 1), mark=0.0)
    heel = ends(oval(x, f, rx * 1.10, rz * 1.10), t, long - 0.004, long + 0.010, 0.006)
    hd, ht = horn(p, ang * 0.02, t, heel, seed + 5)
    return out.join(Stuff(hd, "horn", tone=ht * 0.7), 0.002)


def spur(p, seed, y=-0.034):
    """What the finger pulls."""
    f, _ = cord(p, curve_of((0, y, -0.050, 0.0065), (0, -0.050, -0.0465, 0.0048), (0, -0.064, -0.0475, 0.0034), (0, -0.075, -0.0535, 0.0016)), seed, "horn")
    return f


def side(p, x):
    """p mirrored so that x is always on the right."""
    q = p.copy()
    q[:, 0] = np.abs(p[:, 0])
    return q


# ---------------------------------------------------------------- the Spitter

def spitter(p):
    """A venom gland in a cage of ribs behind a short iron throat."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    slide = step(0.285, 0.325, u)
    parts = []

    # the gland, and the core it hangs on
    cy = rows(u, (-0.08, 0.016), (0.03, 0.010), (0.13, 0.002), (0.20, -0.012))
    rx = rows(u, (-0.085, 0.004), (-0.05, 0.020), (0.0, 0.0375), (0.07, 0.0445), (0.13, 0.036), (0.165, 0.030))
    ry = rows(u, (-0.085, 0.004), (-0.05, 0.018), (0.0, 0.0375), (0.07, 0.0470), (0.13, 0.037), (0.165, 0.030))
    a = np.arctan2(x, y - cy)
    skin = ends(oval(x, y - cy, rx, ry), u, -0.083, 0.166, 0.006)
    ribs = 7
    ra = wrap((a + 0.0) * ribs) / ribs
    lobes = np.square(np.cos(a * ribs / 2.0))              # 1 on a rib, 0 between two
    low = step(1.9, 2.5, np.abs(a))
    sac = gland(p, skin - 0.0032 * (1 - lobes) * step(-0.02, 0.03, u) * step(0.15, 0.11, u), 101, light=(1.0 - 0.45 * lobes) * step(-0.05, 0.0, u) * step(0.155, 0.10, u) * (1 - low), swell=(1 - lobes))
    parts.append((0, sac))
    d, tone = fibres(p, a * 0.04, u, skin + 0.02 * (1 - low) - 0.0022, 111)
    parts.append((0.002, Stuff(d, "sinew", tone=tone)))

    # its cage: horn ribs that swell where they bend
    def cage(q):
        i = np.clip(np.round(np.arctan2(q[:, 0], q[:, 1] - 0.008) / (tau / ribs)), -3, 3)
        qa, qu = np.arctan2(q[:, 0], q[:, 1] - rows(-q[:, 2], (-0.08, 0.016), (0.03, 0.010), (0.13, 0.002), (0.20, -0.012))), -q[:, 2]
        s = wrap(qa - i * tau / ribs) * 0.042
        w = rows(qu, (-0.055, 0.0040), (-0.01, 0.0060), (0.06, 0.0042), (0.12, 0.0062), (0.165, 0.0075))
        rise = rows(qu, (-0.055, -0.004), (-0.01, 0.0045), (0.07, 0.0050), (0.13, 0.0060), (0.165, 0.004))
        sk = ends(oval(q[:, 0], q[:, 1] - rows(qu, (-0.08, 0.016), (0.03, 0.010), (0.13, 0.002), (0.20, -0.012)),
                       rows(qu, (-0.085, 0.004), (-0.05, 0.020), (0.0, 0.0375), (0.07, 0.0445), (0.13, 0.036), (0.165, 0.030)),
                       rows(qu, (-0.085, 0.004), (-0.05, 0.018), (0.0, 0.0375), (0.07, 0.0470), (0.13, 0.037), (0.165, 0.030))), qu, -0.083, 0.166, 0.006)
        s = s + 0.0014 * np.sin(qu * 70.0 + i * 2.1)
        d = np.hypot(np.maximum(np.abs(s) - w * 0.35, 0) , (sk - rise * 0.25) * 0.8) - w * 0.72
        d = ends(d, qu, -0.06, 0.158, 0.004)
        d, tone = horn(q, s, qu, d, 121)
        knot = np.exp(-np.square((qu - 0.055 - 0.012 * np.cos(i * 2.7)) / 0.008))
        return Stuff(d - 0.0012 * knot, "horn", tone=tone * 0.75, mark=0.3)
    parts.append((0.0025, within(p, (-0.06, -0.06, -0.165), (0.06, 0.07, 0.065), cage)))

    # three scutes that slide over each other down the back, to a blunt sting
    def hood(q):
        qu = -q[:, 2]
        qy = rows(qu, (-0.08, 0.016), (0.03, 0.010), (0.13, 0.002))
        qa = np.arctan2(q[:, 0], q[:, 1] - qy)
        sk = ends(oval(q[:, 0], q[:, 1] - qy, rows(qu, (-0.085, 0.004), (-0.05, 0.020), (0.0, 0.0375), (0.07, 0.0445)), rows(qu, (-0.085, 0.004), (-0.05, 0.018), (0.0, 0.0375), (0.07, 0.0470))), qu, -0.083, 0.166, 0.006)
        s = qa * rows(qu, (-0.08, 0.016), (-0.05, 0.024), (0.0, 0.040), (0.07, 0.046))
        one = scute(q, sk, s, qu, [(-0.096, 0.0), (-0.085, 0.022), (-0.06, 0.046), (-0.040, 0.044), (-0.022, 0.0)], 131, 0.005, [(-0.09, 0.0015), (-0.05, 0.0), (-0.02, 0.0015)], keel=0.0018)
        two = scute(q, sk, s, qu, [(-0.062, 0.0), (-0.050, 0.030), (-0.028, 0.058), (-0.006, 0.050), (0.012, 0.0)], 132, 0.0065, [(-0.055, 0.0045), (-0.02, 0.0010), (0.01, 0.0015)], keel=0.0018)
        three = scute(q, sk, s, qu, [(-0.030, 0.0), (-0.018, 0.034), (0.002, 0.050), (0.016, 0.026), (0.040, 0.006), (0.056, 0.0)], 133, 0.0080, [(-0.025, 0.0055), (0.01, 0.0015), (0.05, 0.0)], keel=0.0022)
        seam(one, two)
        seam(two, three)
        return one.join(two, 0.0005).join(three, 0.0005)
    parts.append((0.001, within(p, (-0.062, -0.052, -0.062), (0.062, 0.075, 0.100), hood)))
    sting, _ = cord(p, curve_of((0, 0.012, 0.066, 0.013), (0, 0.016, 0.082, 0.0095), (0, 0.026, 0.097, 0.0055), (0, 0.038, 0.105, 0.0015)), 134, "horn")
    parts.append((0.005, sting))

    # throat: collar, bound neck, iron barrel, a mouth with hooks
    d, tone = forged(p, lathe(rho, u, [(0.128, 0.034), (0.140, 0.0395), (0.158, 0.0395), (0.170, 0.033), (0.176, 0.030)]) + fine(0.0006) * np.cos(th * 24.0) * bump(u - 0.149, 0.007), 141)
    parts.append((0.0015, Stuff(d, "metal", tone=tone)))
    lay = (u + 0.0032 * np.sin(th + 0.7)) / 0.0105
    coil = np.abs(np.sin(lay * pi))
    d, tone = fibres(p, u, th * 0.03, lathe(rho, u, [(0.165, 0.0285), (0.21, 0.0305), (0.30, 0.0270)]) - 0.0030 * np.sqrt(coil + 0.02), 142, 0.0007)
    parts.append((0.0015, Stuff(d, "sinew", tone=tone * (0.55 + 0.45 * coil), slide=slide)))
    d, tone = forged(p, lathe(rho, u, [(0.285, 0.0290), (0.300, 0.0300), (0.312, 0.0252), (0.40, 0.0232), (0.470, 0.0236), (0.484, 0.0295), (0.516, 0.0320), (0.530, 0.0300)]), 143)
    flute = np.square(np.cos(th * 3.0 + 14.0 * (u - 0.3)))
    d = d - 0.0016 * flute * step(0.31, 0.33, u) * step(0.475, 0.455, u)
    for at, r in ((0.330, 0.0250), (0.402, 0.0240), (0.462, 0.0245)):
        d = smin(d, band(rho, u, at, r, 0.0032, 0.0018), 0.001)
    barrel = Stuff(d, "metal", tone=tone, mark=step(0.40, 0.53, u), slide=1.0)
    parts.append((0.0015, barrel))

    def under(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], -(q[:, 1] - b)), -q[:, 2]
        out = scute(q, qr - 0.0235, qt * 0.027, qu, [(0.300, 0.0), (0.315, 0.020), (0.36, 0.026), (0.42, 0.018), (0.468, 0.0)], 151, 0.0055, keel=0.0015)
        top = scute(q, qr - 0.0235, wrap(qt + pi) * 0.027, qu, [(0.302, 0.0), (0.318, 0.011), (0.35, 0.014), (0.40, 0.009), (0.440, 0.0)], 152, 0.0045, keel=0.0016)
        out = out.join(top, 0.0005)
        out.slide = np.ones(len(q), F)
        return out
    parts.append((0.0008, within(p, (-0.036, -0.05, -0.47), (0.036, 0.024, -0.298), under)))
    for i in range(5):
        c, s = sin(tau * (i + 0.5) / 5), cos(tau * (i + 0.5) / 5)
        hook, _ = cord(p, curve_of((c * 0.026, b + s * 0.026, -0.474, 0.0045), (c * 0.0335, b + s * 0.0335, -0.496, 0.0050), (c * 0.0325, b + s * 0.0325, -0.520, 0.0036), (c * 0.0245, b + s * 0.0245, -0.537, 0.0012)), 160 + i, "horn", 0.05, slide=1.0)
        parts.append((0.0015, hook))

    # ducts carry it from the gland to the barrel
    q = side(p, x)
    duct, t = cord(q, curve_of((0.033, 0.026, -0.105, 0.0065), (0.051, 0.030, -0.140, 0.0078), (0.053, 0.022, -0.195, 0.0068), (0.040, 0.002, -0.245, 0.0060), (0.024, -0.008, -0.290, 0.0055)), 171, "sinew", rings=0.0009)
    parts.append((0.0030, duct))

    parts.append((0.007, grip(p, 181)))
    parts.append((0.002, spur(p, 182, -0.030)))
    out = all_of(p, parts)
    bore = lathe(rho, u, [(0.40, 0.010), (0.485, 0.0165), (0.53, 0.0195), (0.56, 0.0200)], 0.001) - fine(0.0006) * np.cos(u * 900.0)
    return throat(out, bore, u, 0.40, 0.53)


def throat(out, bore, u, a, b, light=1.0):
    """Bores it out. The far end of the bore shines."""
    wall = np.abs(bore) < 0.0015
    deep = np.where(wall & (out.d < 0.001), step(b - 0.01, a + 0.01, u), 0.0).astype(F)
    out.cut(bore)
    out.light = np.maximum(out.light * (1 - (deep > 0)), light * deep)
    return out.turn("gland", (deep * step(0.35, 0.7, deep)).astype(F))


# ---------------------------------------------------------------- the Repeater

def repeater(p):
    """Two wing cases closed over a ribbed iron back, and three quills that feed the bore."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    slide = step(0.43, 0.46, u)
    parts = []
    CY = [(-0.06, 0.016), (0.04, 0.010), (0.16, 0.002), (0.27, -0.012)]
    RX = [(-0.066, 0.008), (-0.045, 0.024), (-0.01, 0.036), (0.06, 0.041), (0.16, 0.040), (0.24, 0.038), (0.29, 0.034)]
    RY = [(-0.066, 0.010), (-0.045, 0.028), (-0.01, 0.043), (0.06, 0.050), (0.16, 0.050), (0.24, 0.045), (0.29, 0.036)]

    def skin(q):
        qu = -q[:, 2]
        qy = rows(qu, *CY)
        return ends(oval(q[:, 0], q[:, 1] - qy, rows(qu, *RX), rows(qu, *RY)), qu, -0.064, 0.292, 0.007), np.arctan2(q[:, 0], q[:, 1] - qy), qu

    sk, a, _ = skin(p)
    # iron vertebrae, light in the joints between them
    link = (u + 0.010 * np.abs(a) + 0.066) / 0.0215
    f = link - np.floor(link)
    joint = 1.0 - step(0.06, 0.17, np.minimum(f, 1 - f))
    back = step(1.0, 0.45, np.abs(a))
    d, tone = forged(p, sk - 0.0035 * np.sqrt(np.clip(np.sin(f * pi), 0, 1)) * step(1.6, 0.9, np.abs(a)) - 0.004 * np.exp(-np.square(a / 0.11)) * (1 - joint), 201, 0.0006)
    # each link was drawn out in the forge: grooves along the bore, and a filed edge
    draw = noise(pack(a * 34.0, u * 30.0 + np.floor(link) * 7.0, u * 0), 202)
    d = d + fine(F(0.00055)) * np.square(np.clip(1.0 - np.abs(draw) * 2.2, 0, 1)) * (1 - joint) - fine(F(0.0005)) * bump(np.minimum(f, 1 - f) - 0.22, 0.05)
    tone = np.clip(tone + 0.25 * draw, 0, 1)
    core = Stuff(d, "metal", tone=tone, light=joint * back * step(-0.05, -0.02, u) * step(0.235, 0.21, u))
    core.turn("gland", joint * back * 0.85)
    parts.append((0, core))

    # the slits in the wing cases show the same light
    SLITS = ((0.030, 0.019), (0.062, 0.023), (0.094, 0.020))

    def wings(q):
        s_, qa, qu = skin(q)
        s = (np.abs(qa) - 1.42) * 0.047
        out = scute(q, s_, s + 0.003, qu, [(-0.088, 0.0), (-0.078, 0.013), (-0.050, 0.034), (0.02, 0.0445), (0.12, 0.043), (0.19, 0.028), (0.245, 0.008), (0.262, 0.0)], 211, 0.0062,
                    [(-0.085, 0.006), (-0.04, 0.0025), (0.05, 0.0010), (0.16, 0.0015), (0.25, 0.0045)], keel=0.0)
        # a ridge from shoulder to tip
        out.d = out.d - 0.0022 * np.exp(-np.square((s + 0.010 - 0.05 * (qu - 0.1)) / 0.0045)) * step(-0.07, -0.02, qu) * step(0.24, 0.15, qu)
        lip = np.zeros(len(q), F)
        for at, long in SLITS:
            v = qu - at - 0.35 * (s + 0.002)
            slit = np.hypot(np.maximum(np.abs(s + 0.002) - long + 0.004, 0), v) - 0.0052 * (1 - 0.5 * np.square(np.clip((s + 0.002) / long, -1, 1)))
            lip = np.maximum(lip, bump(slit - 0.0014, 0.0030))
            out.d = smax(out.d - 0.0009 * bump(slit - 0.0016, 0.0026), -slit, 0.001)
        return out.turn("horn", 0.45 * lip)
    parts.append((0.0008, within(p, (-0.062, -0.056, -0.265), (0.062, 0.070, 0.092), wings)))
    # what lies under them
    qa = np.abs(a)
    s = (qa - 1.42) * 0.047
    glow = np.zeros(len(p), F)
    for at, long in SLITS:
        v = u - at - 0.35 * (s + 0.002)
        glow = np.maximum(glow, step(0.009, 0.003, np.hypot(np.maximum(np.abs(s + 0.002) - long + 0.004, 0), v) - 0.003))
    under = gland(p, sk - 0.0030 + 0.02 * (1 - glow), 215, light=glow, swell=0.6)
    parts.append((0.0, under))

    # tail: the spine runs out between the wing tips and thins to an upright blade
    ax, cy = np.abs(x), rows(z, (0.02, 0.027), (0.05, 0.025), (0.08, 0.030), (0.10, 0.036))
    wide, tall = rows(z, (0.02, 0.021), (0.045, 0.0165), (0.072, 0.0080), (0.106, 0.0020)), rows(z, (0.02, 0.022), (0.045, 0.0205), (0.075, 0.0155), (0.106, 0.0070))
    up = np.abs(y - cy)
    lean = np.sqrt(1.0 + np.square(wide / tall))
    hull = np.maximum((ax + up * wide / tall - wide) / lean, ax - 0.72 * wide)      # a keel above and below, flat cheeks
    cut = z - 0.104 + 0.75 * np.abs(y - cy - 0.004)
    hull = smax(smax(hull, cut, 0.002), 0.020 - z, 0.003)
    scale = (z + 0.55 * ax - 0.25 * (y - cy) - 0.030) / 0.0175
    k = scale - np.floor(scale)
    gap = (1.0 - step(0.07, 0.18, np.minimum(k, 1 - k))) * step(0.030, 0.036, z) * step(0.078, 0.072, z)
    d, tone = forged(p, hull - 0.0024 * step(0.0, 0.25, k) * step(1.0, 0.75, k) * step(0.088, 0.080, z + 0.55 * ax), 221, 0.0006)
    d = d + fine(F(0.0004)) * np.square(np.clip(1.0 - np.abs(noise(pack(up * 420.0, z * 40.0, z * 0), 222)) * 2.2, 0, 1)) * (1 - gap)
    tail = Stuff(d, "metal", tone=tone, light=(gap * step(0.004, 0.0, y - cy - tall)).astype(F))
    parts.append((0.0015, tail.turn("gland", 0.85 * gap)))
    # and under it a plate over the rump
    def rump(q):
        s_, qa, qu = skin(q)
        return scute(q, s_, wrap(qa - pi) * 0.036, qu, [(-0.080, 0.0), (-0.070, 0.026), (-0.045, 0.046), (-0.02, 0.050), (0.03, 0.036), (0.07, 0.0)], 225, 0.0035, lip=0.0004)
    parts.append((0.001, within(p, (-0.05, -0.055, -0.075), (0.05, 0.03, 0.078), rump)))

    # belly of horn: the saddle
    def belly(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], -(q[:, 1] - b)), -q[:, 2]
        out = scute(q, qr - rows(qu, (0.05, 0.034), (0.19, 0.0405), (0.31, 0.0405), (0.34, 0.036)), qt * 0.045, qu, [(0.065, 0.0), (0.09, 0.020), (0.18, 0.040), (0.29, 0.038), (0.325, 0.024), (0.350, 0.0)], 231, 0.0055, keel=0.0)
        return out
    parts.append((0.0012, within(p, (-0.052, -0.062, -0.352), (0.052, 0.012, -0.063), belly)))

    # breech ring, barrel and the bound neck between
    d, tone = forged(p, lathe(rho, u, [(0.255, 0.036), (0.268, 0.0435), (0.282, 0.0435), (0.292, 0.036), (0.42, 0.0305), (0.445, 0.030)]), 241)
    d = d + fine(0.0007) * np.cos(th * 30.0) * bump(u - 0.275, 0.006)
    parts.append((0.001, Stuff(d, "metal", tone=tone)))
    lay = (u + 0.0025 * np.sin(th)) / 0.0088
    coil = np.abs(np.sin(lay * pi))
    d, tone = fibres(p, u, th * 0.03, lathe(rho, u, [(0.300, 0.030), (0.42, 0.0305), (0.47, 0.0290)]) - 0.0026 * np.sqrt(coil + 0.02), 242, 0.0006)
    parts.append((0.001, Stuff(d, "sinew", tone=tone * (0.5 + 0.5 * coil), slide=slide)))

    # three quills full of charge, held in iron clasps
    for i in range(3):
        ang = tau * i / 3
        c, s_ = sin(ang), cos(ang)
        R = 0.0455

        def quill(q, c=c, s_=s_, i=i):
            qx, qy, qu = q[:, 0] - c * R, q[:, 1] - b - s_ * R, -q[:, 2]
            r = np.hypot(qx, qy)
            d = lathe(r, qu, [(0.288, 0.0095), (0.300, 0.0140), (0.36, 0.0150), (0.42, 0.0125), (0.436, 0.0085)], 0.003)
            out = gland(q, d, 250 + i, light=1.0, swell=0.8, f=120.0)
            for at, rr, w in ((0.292, 0.0130, 0.0050), (0.333, 0.0148, 0.0028), (0.386, 0.0142, 0.0028), (0.430, 0.0110, 0.0055)):
                dd, tone = forged(q, band(r, qu, at + 0.0015 * np.cos(np.arctan2(qx, qy)), rr, w, 0.0026), 255 + i)
                out = out.join(Stuff(dd, "metal", tone=tone), 0.0006)
            # a rib of horn along its back
            back_ = np.hypot(np.arctan2(qx * s_ - qy * c, qx * c + qy * s_) * 0.015, (r - 0.0155) * 0.9) - 0.0032
            hd, ht = horn(q, qx, qu, ends(back_, qu, 0.290, 0.432, 0.002), 258 + i)
            return out.join(Stuff(hd, "horn", tone=ht * 0.6), 0.0008)
        at = (c * R, b + s_ * R)
        parts.append((0.0015, within(p, (at[0] - 0.021, at[1] - 0.021, -0.438), (at[0] + 0.021, at[1] + 0.021, -0.284), quill, 0.010)))

    # muzzle: iron with three vanes folded over it
    d, tone = forged(p, lathe(rho, u, [(0.445, 0.0310), (0.458, 0.0365), (0.475, 0.0365), (0.486, 0.0325), (0.545, 0.0335), (0.560, 0.0390), (0.585, 0.0400), (0.5925, 0.0375)]), 261)
    d = d + 0.0016 * step(0.45, 0.65, np.square(np.cos(th * 4.5))) * bump(u - 0.515, 0.024)
    parts.append((0.001, Stuff(d, "metal", tone=tone, slide=1.0, mark=step(0.46, 0.59, u))))

    def vanes(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], q[:, 1] - b), -q[:, 2]
        s = wrap(qt * 3.0) / 3.0 * 0.040
        out = scute(q, qr - rows(qu, (0.44, 0.032), (0.47, 0.0355), (0.55, 0.0345), (0.60, 0.040)), s, qu, [(0.436, 0.0), (0.452, 0.018), (0.49, 0.027), (0.54, 0.020), (0.585, 0.008), (0.604, 0.0)], 271, 0.0060, [(0.44, 0.001), (0.50, 0.003), (0.60, 0.0)], keel=0.0032)
        out.slide = np.ones(len(q), F)
        return out
    parts.append((0.0008, within(p, (-0.055, -0.065, -0.606), (0.055, 0.045, -0.434), vanes)))

    parts.append((0.007, grip(p, 281)))
    parts.append((0.002, spur(p, 282, -0.034)))
    out = all_of(p, parts)
    bore = lathe(rho, u, [(0.45, 0.012), (0.55, 0.0215), (0.5925, 0.0255), (0.62, 0.0260)], 0.001) - fine(0.0007) * np.cos(u * 800.0)
    return throat(out, bore, u, 0.45, 0.5925)


# ---------------------------------------------------------------- the Spore Launcher

def spore_launcher(p):
    """Six tusks clenched round ripening spores, and a gullet that opens like a flower."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.048)
    CY = [(-0.06, 0.026), (0.04, 0.018), (0.12, 0.014), (0.22, 0.006), (0.292, 0.0045), (0.354, -0.046), (0.40, -0.048)]
    R = [(-0.062, 0.016), (-0.03, 0.034), (0.02, 0.047), (0.10, 0.056), (0.18, 0.060), (0.24, 0.0605), (0.295, 0.0605), (0.352, 0.068), (0.50, 0.071)]
    cy = rows(u, *CY)
    r = np.hypot(x, y - cy)
    a = np.arctan2(x, y - cy)
    core = rows(u, *R)
    parts = []

    # hide over the whole length, folded where the gullet bends
    fold = np.sin(u * 330.0 + 1.6 * np.cos(a) + 1.2 * noise(p * F(25.0), 300))
    n = noise(p * F(48.0), 301)
    pore, edge = cells(p * F(170.0), 302)
    wrinkled = step(0.19, 0.24, u) * step(0.40, 0.34, u)
    d = ends(r - core, u, -0.060, 0.505, 0.008) * F(0.88)
    d = d - 0.0022 * fold * wrinkled - fine(F(0.0007)) * step(0.02, 0.2, edge) - fine(F(0.0004)) * n
    hide = Stuff(d, "chitin", tone=np.clip(0.42 + 0.25 * n + 0.2 * step(0.02, 0.25, edge) - 0.25 * wrinkled * (0.5 - 0.5 * fold), 0, 1), slide=step(0.33, 0.37, u))
    hide.turn("sinew", 0.75 * wrinkled)
    # behind, where the spores ripen, it is thin enough for their light
    thin = step(0.175, 0.13, u) * step(2.75, 2.1, np.abs(a)) * step(-0.056, -0.044, u)
    sac = gland(p, ends(r - core, u, -0.060, 0.505, 0.008) * F(0.88), 303, light=0.62 * thin, f=60.0, swell=0.7)
    parts.append((0, hide.blend(sac, thin, lerp(hide.d, sac.d, thin))))

    # spores between the tusks
    def spores(q):
        qu = -q[:, 2]
        qy = rows(qu, *CY)
        qa = np.arctan2(q[:, 0], q[:, 1] - qy)
        i = np.round(qa / (tau / 6))
        ca = i * tau / 6
        big = np.where(np.abs(i) >= 3, 0.0, 1.0) * (0.93 + 0.08 * np.cos(i * 2.3))
        at = 0.092 + 0.007 * np.sin(i * 1.9)
        cx, cy_ = np.sin(ca) * 0.0425, 0.0125 + np.cos(ca) * 0.0425
        k = pack((q[:, 0] - cx), (q[:, 1] - cy_), (qu - at))
        # the long axis lies along the bore
        e = np.sqrt(np.square(k[:, 0] / 0.0320) + np.square(k[:, 1] / 0.0320) + np.square(k[:, 2] / 0.0600)) + F(1e-5)
        d = (e - big) * 0.0320
        return gland(q, d, 310, light=0.95, deep=0.0012, f=80.0)
    parts.append((0.0035, within(p, (-0.085, -0.050, -0.165), (0.085, 0.096, -0.02), spores)))

    # tusks: from a knot behind, out and over, closing in front
    for i in range(6):
        ang = tau * (i + 0.5) / 6
        c, s = sin(ang), cos(ang)
        low = s < -0.5
        fat = 0.88 if low else 1.0
        out_ = 0.80 if low else 1.0
        at = lambda rr, zz, w: (c * rr * out_, rows(np.array([-zz], F), *CY)[0] + s * rr * out_, zz, w * fat)
        tusk, t = cord(p, curve_of(at(0.010, 0.062, 0.0085), at(0.034, 0.047, 0.0094), at(0.0585, 0.008, 0.0100), at(0.0705, -0.058, 0.0098), at(0.0725, -0.115, 0.0084), at(0.0650, -0.170, 0.0056), at(0.0585, -0.196, 0.0015), n=14), 320 + i, "horn", 0.06)
        tusk.mark = t * 1.1
        tusk.d = tusk.d - 0.0008 * np.square(np.sin(t * 26.0)) * step(0.5, 0.1, t)
        parts.append((0.0022, tusk))
    # sinew binds their roots
    d, tone = fibres(p, u, a * 0.04, lathe(np.hypot(x, y - 0.024), u, [(-0.060, 0.022), (-0.052, 0.027), (-0.044, 0.030)], 0.003) - 0.0024 * np.abs(np.sin(u * 290.0 + 1.3 * np.sin(a))), 331, 0.0007)
    parts.append((0.0035, Stuff(d, "sinew", tone=tone)))

    # the knot itself, puckered shut over the light
    kx, ky = x, y - 0.027
    rr, ka = np.hypot(kx, ky), np.arctan2(kx, ky)
    pucker = np.power(np.abs(np.cos(ka * 3.5 + 9.0 * rr)), 9.0) * step(0.0015, 0.006, rr) * step(0.021, 0.013, rr)
    pit = bump(rr, 0.010)
    d, tone = horn(p, ka * 0.02, rr, ends(rr - 0.020, u, -0.075, -0.045, 0.011) + 0.0035 * pucker + 0.0045 * pit, 332)
    shut = np.clip(pucker + bump(rr, 0.005), 0, 1) * step(-0.055, -0.062, u)
    parts.append((0.004, Stuff(d, "horn", tone=tone * 0.55, light=0.9 * shut).turn("gland", step(0.35, 0.7, shut))))

    # saddle
    def belly(q):
        qu = -q[:, 2]
        qr, qt = np.hypot(q[:, 0], q[:, 1] - 0.004), np.arctan2(q[:, 0], -(q[:, 1] - 0.004))
        return scute(q, qr - 0.0565, qt * 0.060, qu, [(0.165, 0.0), (0.185, 0.030), (0.24, 0.044), (0.285, 0.036), (0.306, 0.0)], 341, 0.0055)
    parts.append((0.0012, within(p, (-0.066, -0.070, -0.308), (0.066, 0.02, -0.163), belly)))

    # iron hoops on the gullet
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    for at, rad, w in ((0.352, 0.0690, 0.0065), (0.497, 0.0705, 0.0075)):
        d, tone = forged(p, band(rho, u, at + 0.002 * np.cos(th * 3.0), rad, w, 0.0042), 351)
        parts.append((0.001, Stuff(d + fine(0.0007) * np.cos(th * 36.0), "metal", tone=tone, slide=1.0, mark=step(0.40, 0.51, u))))

    # petals
    def petals(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], q[:, 1] - b), -q[:, 2]
        out = None
        for off, grow in ((0.5, 0.0), (0.0, 0.0035)):
            s = (wrap((qt - off * tau / 6) * 6.0) / 6.0) * 0.074
            lay = scute(q, qr - rows(qu, (0.33, 0.066), (0.36, 0.0690), (0.50, 0.0715)) , s, qu, [(0.336, 0.0), (0.352, 0.022), (0.40, 0.0335), (0.45, 0.028), (0.49, 0.014), (0.513 + grow, 0.0)], 361 + int(off * 2), 0.0050 + grow, [(0.35, 0.0), (0.44, 0.0030), (0.51, 0.0060)], keel=0.0022)
            out = lay if out is None else out.join(lay, 0.0006)
        out.slide = np.ones(len(q), F)
        return out
    parts.append((0.0008, within(p, (-0.092, -0.140, -0.519), (0.092, 0.044, -0.334), petals)))
    d, tone = forged(p, lathe(rho, u, [(0.500, 0.072), (0.5085, 0.0735), (0.5146, 0.0700)], 0.002), 371)
    parts.append((0.0012, Stuff(d, "horn", tone=tone, slide=1.0)))

    # veins stand out from the spores to the gullet
    q = side(p, x)
    for path, seed in ((((0.050, 0.044, -0.140, 0.0052), (0.058, 0.040, -0.215, 0.0060), (0.055, 0.020, -0.285, 0.0055), (0.050, 0.004, -0.350, 0.0045)), 381),
                       (((0.012, 0.070, -0.150, 0.0046), (0.018, 0.069, -0.220, 0.0055), (0.017, 0.052, -0.290, 0.0050), (0.016, 0.022, -0.352, 0.0040)), 382)):
        duct, _ = cord(q, curve_of(*path), seed, "sinew", rings=0.0004)
        parts.append((0.0045, duct))

    parts.append((0.007, grip(p, 391)))
    parts.append((0.002, spur(p, 392, -0.030)))
    out = all_of(p, parts)
    ribs_ = 0.0022 * np.square(np.sin(u * 150.0))
    bore = lathe(rho, u, [(0.375, 0.030), (0.40, 0.046), (0.46, 0.053), (0.5146, 0.0600), (0.54, 0.0610)], 0.004) + ribs_
    return throat(out, bore, u, 0.375, 0.5146)


# ---------------------------------------------------------------- the Lance

def lance(p):
    """A coil of iron under two shell wings. A film of light is stretched between its prongs."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    CY = [(-0.06, 0.018), (0.05, 0.010), (0.18, 0.000), (0.27, -0.012)]
    RX = [(-0.066, 0.008), (-0.04, 0.026), (0.0, 0.037), (0.08, 0.041), (0.20, 0.040), (0.28, 0.036), (0.33, 0.030)]
    RY = [(-0.066, 0.010), (-0.04, 0.029), (0.0, 0.045), (0.08, 0.048), (0.20, 0.044), (0.28, 0.037), (0.33, 0.030)]
    parts = []

    def skin(q):
        qu = -q[:, 2]
        qy = rows(qu, *CY)
        return ends(oval(q[:, 0], q[:, 1] - qy, rows(qu, *RX), rows(qu, *RY)), qu, -0.064, 0.332, 0.007), np.arctan2(q[:, 0], q[:, 1] - qy), qu

    sk, a, _ = skin(p)
    # windings of iron, and in the furrow down its back the glow of what they hold
    lay = (u + 0.0030 * np.sin(a * 1.0) + 0.02) / 0.0125
    coil = np.abs(np.sin(lay * pi))
    furrow = np.exp(-np.square(a / 0.24)) * step(-0.045, -0.01, u) * step(0.27, 0.22, u)
    d, tone = forged(p, sk - 0.0032 * np.sqrt(coil + 0.01) + 0.0065 * furrow, 401)
    core = Stuff(d, "metal", tone=np.clip(tone - 0.25 * (1 - coil), 0, 1), light=furrow * (0.7 + 0.3 * (1 - coil)))
    parts.append((0, core.turn("gland", step(0.25, 0.6, furrow))))
    # small plates close in on it from both sides, each over the next
    def teeth(q):
        s_, qa, qu = skin(q)
        s = (np.abs(qa) - 0.47) * 0.046
        out = None
        for i in range(9):
            at = 0.262 - 0.0345 * i
            lay = scute(q, s_ + 0.0016, s + 0.35 * (qu - at), qu, [(at - 0.031, 0.0), (at - 0.024, 0.0062), (at - 0.008, 0.0102), (at + 0.010, 0.0088), (at + 0.021, 0.0)], 410 + i, 0.0036,
                        [(at - 0.03, 0.0030), (at, 0.0006), (at + 0.02, 0.0)], keel=0.0009, tip=0.35)
            out = lay if out is None else out.join(lay, 0.0004)
        return out.turn("horn", 0.55)
    parts.append((0.0008, within(p, (-0.036, 0.004, -0.286), (0.036, 0.068, 0.049), teeth)))

    # the wings
    def wings(q):
        s_, qa, qu = skin(q)
        s = (np.abs(qa) - 1.40) * 0.046
        out = scute(q, s_, s + 0.002 - 0.05 * np.clip(qu - 0.2, 0, 1), qu, [(-0.098, 0.0), (-0.085, 0.010), (-0.050, 0.030), (0.01, 0.0405), (0.12, 0.043), (0.22, 0.031), (0.30, 0.013), (0.345, 0.0)], 421, 0.0065,
                    [(-0.09, 0.008), (-0.04, 0.0030), (0.06, 0.0010), (0.18, 0.0020), (0.33, 0.0110)], lines=230.0)
        for k, c in enumerate((-0.012, 0.004)):
            out.d = out.d - 0.0017 * np.exp(-np.square((s - c - 0.04 * (qu - 0.1)) / 0.0032)) * step(-0.08, -0.02, qu) * step(0.29, 0.2, qu)
        return out
    parts.append((0.0008, within(p, (-0.066, -0.054, -0.350), (0.066, 0.076, 0.102), wings)))
    tail, _ = cord(p, curve_of((0, 0.026, 0.028, 0.019), (0, 0.022, 0.054, 0.0160), (0, 0.022, 0.078, 0.0110), (0, 0.030, 0.104, 0.0020)), 431, "horn", rings=0.0011)
    tail.tone = tail.tone * 0.5
    parts.append((0.005, tail))
    def rump(q):
        s_, qa, qu = skin(q)
        return scute(q, s_, wrap(qa - pi) * 0.036, qu, [(-0.084, 0.0), (-0.072, 0.026), (-0.045, 0.046), (-0.02, 0.050), (0.03, 0.036), (0.07, 0.0)], 435, 0.0035, lip=0.0004)
    parts.append((0.001, within(p, (-0.05, -0.055, -0.075), (0.05, 0.03, 0.082), rump)))

    # saddle
    def belly(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], -(q[:, 1] - b)), -q[:, 2]
        return scute(q, qr - rows(qu, (0.05, 0.034), (0.19, 0.0405), (0.31, 0.0405), (0.34, 0.032)), qt * 0.045, qu, [(0.060, 0.0), (0.085, 0.020), (0.18, 0.040), (0.29, 0.038), (0.325, 0.022), (0.356, 0.0)], 441, 0.0055)
    parts.append((0.0012, within(p, (-0.052, -0.062, -0.358), (0.052, 0.012, -0.058), belly)))
    d, tone = forged(p, lathe(rho, u, [(0.296, 0.032), (0.308, 0.0405), (0.322, 0.0405), (0.332, 0.034), (0.350, 0.026)]) + fine(0.0007) * np.cos(th * 28.0), 442)
    parts.append((0.001, Stuff(d, "metal", tone=tone)))

    # two prongs of iron. X(u): how far out they stand
    PX = [(0.27, 0.034), (0.34, 0.0460), (0.46, 0.0455), (0.62, 0.0385), (0.80, 0.0290), (0.87, 0.0215), (0.893, 0.0170)]
    PR = [(0.27, 0.014), (0.34, 0.0140), (0.60, 0.0105), (0.82, 0.0078), (0.88, 0.0055), (0.896, 0.0025)]

    def prongs(q):
        qu = -q[:, 2]
        ax = np.abs(q[:, 0]) - rows(qu, *PX)
        ay = q[:, 1] - b
        rad = rows(qu, *PR)
        d = ends(oval(ax, ay, rad * 0.82, rad * 1.15), qu, 0.272, 0.8936, 0.002)
        t_ = np.arctan2(ay, ax)
        d = d - 0.0010 * np.cos(t_ * 4.0 + 20.0 * qu) - fine(0.0006) * np.square(np.sin(qu * 260.0))
        d, tone = forged(q, d, 451)
        out = Stuff(d, "metal", tone=tone, mark=step(0.6, 0.89, qu), slide=step(0.36, 0.40, qu))
        # its inner side is raw and lit
        inner = step(0.25, 0.75, -ax / rad) * step(0.335, 0.36, qu) * step(0.885, 0.86, qu)
        out.light = inner * 0.9
        return out.turn("gland", step(0.3, 0.7, inner))
    parts.append((0.002, within(p, (-0.066, -0.034, -0.896), (0.066, 0.010, -0.270), prongs, 0.010)))

    # scales down each prong, every one over the next
    def scales(q):
        qu = -q[:, 2]
        px = rows(qu, *PX)
        ax, ay = np.abs(q[:, 0]) - px, q[:, 1] - b
        rad = rows(qu, *PR)
        sk_ = oval(ax, ay, rad * 0.82, rad * 1.15)
        t_ = np.arctan2(ay, ax)                   # 0 points outwards, + up
        out = None
        for i in range(6):
            at, k = 0.352 + 0.083 * i, 1.0 - 0.105 * i
            s = (t_ - 0.55) * 0.0135 * k
            lay = scute(q, sk_, s, qu, [(at - 0.028, 0.0), (at - 0.015, 0.012 * k), (at + 0.02, 0.0200 * k), (at + 0.058, 0.0135 * k), (at + 0.088, 0.0)], 460 + i, 0.0042 * k,
                        [(at - 0.02, 0.0002), (at + 0.03, 0.0016), (at + 0.085, 0.0098 * k)], keel=0.0016, tip=0.75)
            out = lay if out is None else out.join(lay, 0.0006)
        out.slide = step(0.36, 0.40, qu)
        return out
    parts.append((0.0008, within(p, (-0.082, -0.040, -0.862), (0.082, 0.030, -0.322), scales, 0.010)))

    # the film between them, sagging, thick at its rim
    def film(q):
        qu = -q[:, 2]
        px = rows(qu, *PX)
        f = np.clip(np.abs(q[:, 0]) / np.maximum(px, 0.004), 0, 1.2)
        sag = b - 0.0115 * (1 - f * f) * step(0.87, 0.6, qu) - 0.0010 * np.sin(qu * 90.0) * (1 - f)
        th_ = 0.0016 + 0.0016 * f * f
        d = ends(np.maximum(np.abs(q[:, 1] - sag) - th_, np.abs(q[:, 0]) - px), qu, 0.325, 0.842 - 0.030 * (1 - f * f), 0.001) * F(0.85)
        strand = np.power(np.clip(np.cos(q[:, 0] * 420.0 + 5.0 * noise(q * F(30.0), 471)), 0, 1), 5.0)
        out = gland(q, d - fine(0.0005) * strand, 470, light=0.35 + 0.65 * f * f, deep=0.0006, f=70.0, swell=0.0)
        out.tone = np.clip(out.tone - 0.35 * strand, 0, 1)
        out.slide = step(0.36, 0.40, qu)
        return out
    parts.append((0.0010, within(p, (-0.050, -0.032, -0.846), (0.050, 0.0, -0.322), film)))
    # clasps across
    for at, w in ((0.475, 0.0052), (0.655, 0.0045), (0.836, 0.0042)):
        px = float(rows(np.array([at], F), *PX)[0])
        q = side(p, x)
        clasp, _ = cord(q, curve_of((px, 0.000, -at, w * 1.15), (px + 0.008, -0.013, -at, w * 1.1), (px * 0.7, -0.0285, -at + 0.002, w), (0.0, -0.0325, -at + 0.004, w * 0.95)), 480, "metal", 0.04, slide=1.0)
        parts.append((0.0020, clasp))
    # the eye: a ring at the very end, held by both
    ring = np.hypot(rho - 0.0165, (u - 0.8845) * 0.8) - 0.0052
    d, tone = forged(p, ring, 491, 0.0002)
    parts.append((0.0022, Stuff(d, "metal", tone=tone, slide=1.0, mark=1.0)))
    bead = np.sqrt(np.square(rho) + np.square((u - 0.852) * 0.55)) - 0.0080
    parts.append((0.0010, gland(p, bead, 492, light=1.0, f=160.0, swell=0.0)))
    parts[-1][1].slide = np.ones(len(p), F)

    parts.append((0.007, grip(p, 495)))
    parts.append((0.002, spur(p, 496, -0.034)))
    return all_of(p, parts)


# ---------------------------------------------------------------- shared by the three below

def pod(q, cy, rx, ry, a, b, r=0.007):
    """A body along the bore: distance, angle round it from the top, distance forward."""
    qu = -q[:, 2]
    qy = rows(qu, *cy)
    return ends(oval(q[:, 0], q[:, 1] - qy, rows(qu, *rx), rows(qu, *ry)), qu, a, b, r), np.arctan2(q[:, 0], q[:, 1] - qy), qu


def saddle(p, seed, b=-0.012, made="chitin"):
    """The keel under the left palm: the same on every gun held in two hands."""
    def belly(q):
        qr, qt, qu = np.hypot(q[:, 0], q[:, 1] - b), np.arctan2(q[:, 0], -(q[:, 1] - b)), -q[:, 2]
        return scute(q, qr - rows(qu, (0.05, 0.034), (0.19, 0.0405), (0.31, 0.0405), (0.34, 0.034)), qt * 0.045, qu,
                     [(0.075, 0.0), (0.095, 0.022), (0.18, 0.040), (0.28, 0.038), (0.315, 0.022), (0.338, 0.0)], seed, 0.0055, made=made)
    return within(p, (-0.052, -0.062, -0.342), (0.052, 0.012, -0.072), belly)


def rump(p, seed, skin):
    """The plate over the hand."""
    def plate(q):
        s_, qa, qu = skin(q)
        return scute(q, s_, wrap(qa - pi) * 0.036, qu, [(-0.080, 0.0), (-0.070, 0.026), (-0.045, 0.046), (-0.02, 0.050), (0.03, 0.036), (0.07, 0.0)], seed, 0.0035, lip=0.0004)
    return within(p, (-0.055, -0.058, -0.080), (0.055, 0.03, 0.082), plate)


# ---------------------------------------------------------------- the Quillcaster

def quillcaster(p):
    """A narrow husk with its quills laid back like a porcupine's, and a beak that looses them."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    slide = step(0.40, 0.44, u)
    CY = [(-0.07, 0.020), (0.04, 0.010), (0.18, 0.000), (0.30, -0.010), (0.40, -0.012)]
    RX = [(-0.086, 0.004), (-0.06, 0.018), (-0.01, 0.029), (0.08, 0.034), (0.22, 0.036), (0.32, 0.032), (0.40, 0.021)]
    RY = [(-0.086, 0.004), (-0.06, 0.020), (-0.01, 0.039), (0.08, 0.050), (0.18, 0.051), (0.26, 0.044), (0.33, 0.034), (0.40, 0.022)]
    skin = lambda q: pod(q, CY, RX, RY, -0.084, 0.402)
    sk, a, _ = skin(p)
    parts = []
    # the bed the quills grow from: wet, lit from under, and dark between the plates
    lit = step(1.25, 0.95, np.abs(a)) * step(-0.05, -0.01, u) * step(0.335, 0.30, u)
    parts.append((0, gland(p, sk + 0.0010, 501, light=0.80 * lit, deep=0.0016, swell=0.8, f=75.0)))

    # three plates a side, each sliding under the one ahead
    def flank(q):
        s_, qa, qu = skin(q)
        s = (np.abs(qa) - 1.72) * 0.043
        out = None
        for i, (at, long, wide) in enumerate(((0.255, 0.105, 0.031), (0.150, 0.110, 0.036), (0.040, 0.120, 0.034))):
            v = qu + 0.55 * s            # they rake back as they rise
            lay = scute(q, s_, s, v, [(at - long, 0.0), (at - long * 0.75, wide * 0.55), (at - long * 0.2, wide), (at + long * 0.35, wide * 0.92), (at + long * 0.55, 0.0)], 510 + i, 0.0052,
                        [(at - long, 0.0060), (at - long * 0.4, 0.0018), (at + long * 0.5, 0.0002)], keel=0.0012)
            if out is not None:
                seam(lay, over, 0.0060, 0.9)
                out = out.join(lay, 0.0004)
            else:
                out = lay
            over = lay
        return out
    parts.append((0.0008, within(p, (-0.060, -0.066, -0.330), (0.060, 0.070, 0.110), flank)))
    parts.append((0.001, rump(p, 518, skin)))

    # the quills: two rows leaning out, one down the middle
    q = side(p, x)
    for i in range(6):
        at, k = 0.020 + 0.050 * i, 1.0 - 0.07 * abs(i - 2)
        root = float(rows(np.array([at], F), *CY)[0] + rows(np.array([at], F), *RY)[0])
        quill, t = cord(q, curve_of((0.013, root - 0.010, -at, 0.0050 * k), (0.026, root + 0.010 * k, -at + 0.018, 0.0046 * k), (0.045 * k, root + 0.0225 * k, -at + 0.052, 0.0032 * k), (0.066 * k, root + 0.030 * k, -at + 0.098, 0.0010)), 520 + i, "horn", 0.05)
        quill.light = step(0.42, 0.12, t)
        quill.mark = t
        quill.swell = np.zeros(len(p), F)
        parts.append((0.0018, quill.turn("gland", step(0.40, 0.18, t))))
    for i in range(5):
        at, k = 0.046 + 0.050 * i, 1.0 - 0.06 * abs(i - 2)
        root = float(rows(np.array([at], F), *CY)[0] + rows(np.array([at], F), *RY)[0])
        quill, t = cord(p, curve_of((0, root - 0.010, -at, 0.0052 * k), (0, root + 0.012 * k, -at + 0.022, 0.0046 * k), (0, root + 0.0215 * k, -at + 0.058, 0.0030 * k), (0, root + 0.0265 * k, -at + 0.104, 0.0010)), 530 + i, "horn", 0.05)
        quill.light = step(0.42, 0.12, t)
        quill.mark = t
        parts.append((0.0018, quill.turn("gland", step(0.40, 0.18, t))))
    tail, _ = cord(p, curve_of((0, 0.020, 0.060, 0.013), (0, 0.022, 0.084, 0.0085), (0, 0.030, 0.108, 0.0015)), 538, "horn", rings=0.0008)
    parts.append((0.005, tail))
    parts.append((0.0012, saddle(p, 540)))

    # collar, and the narrow iron the quills slide down
    d, tone = forged(p, lathe(rho, u, [(0.352, 0.026), (0.362, 0.0345), (0.378, 0.0345), (0.392, 0.026), (0.42, 0.0165), (0.545, 0.0150), (0.560, 0.0140)]) + fine(0.0006) * np.cos(th * 26.0) * bump(u - 0.370, 0.008), 541)
    parts.append((0.0015, Stuff(d, "metal", tone=tone, slide=slide, mark=step(0.45, 0.56, u))))
    # the beak: two long jaws of horn, parted, with the light between them
    for s_, seed in ((1.0, 545), (-1.0, 546)):
        jaw, t = cord(p, curve_of((0, b + s_ * 0.026, -0.366, 0.0120), (0, b + s_ * 0.034, -0.420, 0.0118), (0, b + s_ * 0.029, -0.490, 0.0088), (0, b + s_ * 0.0165, -0.552, 0.0052), (0, b + s_ * 0.0110, -0.585, 0.0015)), seed, "horn", 0.06, slide=1.0)
        jaw.mark = t * 0.9
        jaw.d = jaw.d - 0.0010 * np.square(np.sin(t * 30.0)) * step(0.6, 0.2, t)
        parts.append((0.0020, jaw))
    # and a quill waiting on either side of it
    for i, y_ in enumerate((0.010, -0.010)):
        quill, t = cord(q, curve_of((0.026, b + y_, -0.360, 0.0052), (0.0275, b + y_ * 1.1, -0.42, 0.0050), (0.0235, b + y_, -0.50, 0.0034), (0.0190, b + y_ * 0.6, -0.574, 0.0010)), 550 + i, "horn", 0.05, slide=1.0)
        quill.light = step(0.80, 0.55, t) * step(0.04, 0.10, t)
        quill.mark = t
        parts.append((0.0012, quill.turn("gland", step(0.78, 0.55, t) * step(0.05, 0.12, t))))

    parts.append((0.007, grip(p, 555)))
    parts.append((0.002, spur(p, 556, -0.034)))
    out = all_of(p, parts)
    bore = lathe(rho, u, [(0.44, 0.0060), (0.52, 0.0095), (0.56, 0.0110), (0.60, 0.0115)], 0.001)
    return throat(out, bore, u, 0.44, 0.56)


# ---------------------------------------------------------------- the Splinter Maw

def maw(p):
    """A throat with jaws: a swollen crop, a ring of fangs, and the marrow glowing behind them."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    CY = [(-0.06, 0.024), (0.05, 0.016), (0.16, 0.008), (0.26, 0.002), (0.33, -0.010), (0.42, -0.012)]
    RX = [(-0.072, 0.006), (-0.045, 0.028), (0.0, 0.043), (0.08, 0.058), (0.15, 0.064), (0.22, 0.056), (0.275, 0.049), (0.33, 0.060), (0.385, 0.071), (0.40, 0.072)]
    RY = [(-0.072, 0.006), (-0.045, 0.028), (0.0, 0.043), (0.08, 0.056), (0.15, 0.060), (0.22, 0.055), (0.275, 0.050), (0.33, 0.060), (0.385, 0.070), (0.40, 0.071)]
    skin = lambda q: pod(q, CY, RX, RY, -0.070, 0.398, 0.010)
    sk, a, _ = skin(p)
    slide = step(0.27, 0.31, u)
    parts = []
    # hide, in folds where the neck bends; stretched thin over the crop's flanks
    n = noise(p * F(48.0), 601)
    pore, edge = cells(p * F(150.0), 602)
    fold = np.sin(u * 300.0 + 1.8 * np.cos(a) + 1.3 * noise(p * F(25.0), 603))
    wrinkled = step(0.215, 0.255, u) * step(0.36, 0.31, u)
    d = sk * F(0.9) - 0.0022 * fold * wrinkled - fine(F(0.0008)) * step(0.02, 0.2, edge) - fine(F(0.0004)) * n
    hide = Stuff(d, "chitin", tone=np.clip(0.42 + 0.25 * n + 0.2 * step(0.02, 0.25, edge) - 0.25 * wrinkled * (0.5 - 0.5 * fold), 0, 1), slide=slide)
    hide.turn("sinew", 0.8 * wrinkled)
    parts.append((0, hide))
    # three blisters a side where the marrow shows
    q = side(p, x)
    for i, (at, up, big) in enumerate(((0.055, 0.020, 0.0175), (0.108, 0.026, 0.0215), (0.163, 0.022, 0.0185))):
        rx = float(rows(np.array([at], F), *RX)[0])
        c = V(rx * 0.90, float(rows(np.array([at], F), *CY)[0]) + up * 0.75, -at)
        k = (q - c) / V(0.62, 1.0, 1.15)
        d = (np.sqrt(np.einsum("ij,ij->i", k, k)) - F(big)) * F(0.7)
        parts.append((0.0075, gland(q, d, 610 + i, light=1.0, f=110.0)))

    # bone down its back, plate over plate, each with a blunt horn at its hind end
    def spine(q):
        s_, qa, qu = skin(q)
        out = None
        for i in range(5):
            at, k = 0.232 - 0.066 * i, 1.0 - 0.06 * abs(i - 1)
            lay = scute(q, s_, qa * 0.052, qu, [(at - 0.050, 0.0), (at - 0.040, 0.014 * k), (at - 0.012, 0.036 * k), (at + 0.016, 0.033 * k), (at + 0.034, 0.0)], 620 + i, 0.0058,
                        [(at - 0.050, 0.0125), (at - 0.020, 0.0028), (at + 0.03, 0.0002)], keel=0.0034, tip=0.7)
            if out is not None:
                seam(lay, over, 0.0045, 0.7)
                out = out.join(lay, 0.0005)
            else:
                out = lay
            over = lay
        return out.turn("horn", 0.65)
    parts.append((0.0010, within(p, (-0.055, 0.010, -0.275), (0.055, 0.095, 0.095), spine)))
    parts.append((0.001, rump(p, 628, skin)))
    parts.append((0.0012, saddle(p, 630)))
    # tendons that work the jaw
    for i, (y0, y1) in enumerate(((0.034, 0.044), (-0.010, -0.034))):
        tendon, _ = cord(q, curve_of((0.050, y0, -0.170, 0.0050), (0.061, y0 * 0.9, -0.225, 0.0074), (0.060, y1 * 0.95, -0.285, 0.0066), (0.058, y1, -0.345, 0.0050)), 632 + i, "sinew", rings=0.0004)
        parts.append((0.0045, tendon))

    # gums: a thick wet lip with the fangs rooted in it
    lip = np.hypot(rho - 0.0650, (u - 0.392) * 0.85) - 0.0105 - 0.0022 * np.cos(th * 9.0)
    d, tone = fibres(p, u, th * 0.06, lip, 640, 0.0006)
    parts.append((0.0050, Stuff(d, "sinew", tone=tone, slide=1.0)))
    for i in range(9):
        ang = tau * i / 9 + pi / 9
        c, s = sin(ang), cos(ang)
        big = (1.0, 0.82, 1.12)[i % 3]
        fang, t = cord(p, curve_of((c * 0.060, b + s * 0.060, -0.372, 0.0105 * big), (c * 0.0745, b + s * 0.0745, -0.402, 0.0098 * big), (c * 0.0735, b + s * 0.0735, -0.402 - 0.038 * big, 0.0066 * big), (c * 0.054, b + s * 0.054, -0.402 - 0.080 * big, 0.0014)), 645 + i, "horn", 0.06, slide=1.0)
        fang.mark = 0.25 + t
        parts.append((0.0026, fang))
    # a second row inside, small and close
    for i in range(12):
        ang = tau * i / 12
        c, s = sin(ang), cos(ang)
        fang, t = cord(p, curve_of((c * 0.053, b + s * 0.053, -0.378, 0.0062), (c * 0.047, b + s * 0.047, -0.402, 0.0044), (c * 0.034, b + s * 0.034, -0.418, 0.0012)), 660 + i, "horn", 0.04, slide=1.0)
        fang.mark = 0.2 + t
        parts.append((0.0016, fang))

    parts.append((0.007, grip(p, 680)))
    parts.append((0.002, spur(p, 681, -0.032)))
    bore = lathe(rho, u, [(0.26, 0.016), (0.31, 0.034), (0.37, 0.050), (0.405, 0.056), (0.43, 0.058)], 0.004) + 0.0020 * np.square(np.sin(u * 170.0))
    teeth = parts[-14:-2]
    out = throat(all_of(p, parts[:-14] + parts[-2:]), bore, u, 0.26, 0.40)
    return all_of(p, [(0, out)] + teeth)


# ---------------------------------------------------------------- the Gall Cannon

def gall_cannon(p):
    """A heavy trunk of iron and shell, and three talons closed on a drop of its own fire."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    u = -z
    b = F(-0.012)
    rho = np.hypot(x, y - b)
    th = np.arctan2(x, y - b)
    CY = [(-0.07, 0.022), (0.04, 0.012), (0.16, 0.002), (0.27, -0.010), (0.36, -0.012)]
    RX = [(-0.086, 0.006), (-0.055, 0.028), (0.0, 0.043), (0.09, 0.050), (0.20, 0.046), (0.30, 0.040), (0.36, 0.044)]
    RY = [(-0.086, 0.006), (-0.055, 0.028), (0.0, 0.043), (0.09, 0.049), (0.20, 0.046), (0.30, 0.040), (0.36, 0.044)]
    skin = lambda q: pod(q, CY, RX, RY, -0.084, 0.362)
    sk, a, _ = skin(p)
    parts = []
    # hoops of iron hammered over a hot core
    link = (u + 0.006 * np.cos(a) + 0.09) / 0.034
    f = link - np.floor(link)
    joint = 1.0 - step(0.05, 0.14, np.minimum(f, 1 - f))
    d, tone = forged(p, sk - 0.0040 * np.sqrt(np.clip(np.sin(f * pi), 0, 1)), 701, 0.0007)
    core = Stuff(d, "metal", tone=tone, light=joint * step(-0.055, -0.02, u) * step(0.32, 0.29, u))
    parts.append((0, core.turn("gland", 0.9 * joint)))

    # two bladders ride on its shoulders and feed the drop
    q = side(p, x)
    def bladder(k):
        c = V(0.034, 0.030, -0.105)
        e = (k - c) @ np.array([[0.93, 0.36, 0], [-0.36, 0.93, 0], [0, 0, 1]], F).T
        r = np.sqrt(np.square(e[:, 0] / 0.0265) + np.square(e[:, 1] / 0.0285) + np.square(e[:, 2] / 0.0780)) + F(1e-5)
        out = gland(k, (r - 1.0) * F(0.0260), 710, light=1.0, deep=0.0015, f=70.0)
        for i, at in enumerate((-0.052, -0.018, 0.018, 0.052)):    # and straps hold them down
            wide = np.abs(e[:, 2] - at) - 0.0040
            dd, tone = fibres(k, e[:, 2], np.arctan2(e[:, 0], e[:, 1]) * 0.03, smax((r - 1.0) * F(0.0260) - 0.0024, wide, 0.0015), 712 + i, 0.0005)
            out = out.join(Stuff(dd, "sinew", tone=tone), 0.0012)
        return out
    parts.append((0.0030, within(q, (0.0, -0.005, -0.190), (0.072, 0.072, -0.020), bladder)))
    duct, _ = cord(q, curve_of((0.036, 0.032, -0.175, 0.0085), (0.044, 0.030, -0.225, 0.0092), (0.043, 0.020, -0.285, 0.0082), (0.040, 0.008, -0.345, 0.0075)), 718, "sinew", rings=0.0011)
    parts.append((0.0040, duct))

    # shell over the flanks and down the back between the bladders
    def flank(k):
        s_, qa, qu = skin(k)
        s = (np.abs(qa) - 1.95) * 0.048
        one = scute(k, s_ - 0.002, s, qu, [(0.030, 0.0), (0.050, 0.024), (0.12, 0.034), (0.22, 0.031), (0.30, 0.016), (0.330, 0.0)], 721, 0.0062, [(0.03, 0.0060), (0.12, 0.0010), (0.33, 0.0045)], keel=0.0020)
        two = scute(k, s_ - 0.002, s + 0.004, qu, [(-0.100, 0.0), (-0.085, 0.018), (-0.045, 0.037), (0.02, 0.038), (0.075, 0.020), (0.100, 0.0)], 722, 0.0066, [(-0.1, 0.0080), (-0.03, 0.0015), (0.09, 0.0005)], keel=0.0020)
        seam(one, two, 0.0060, 1.0)
        return one.join(two, 0.0005)
    parts.append((0.0008, within(p, (-0.066, -0.066, -0.336), (0.066, 0.060, 0.104), flank)))
    def ridge(k):
        s_, qa, qu = skin(k)
        out = None
        for i in range(4):
            at = 0.020 - 0.030 * i
            lay = scute(k, s_ - 0.003, qa * 0.046, qu, [(at - 0.030, 0.0), (at - 0.022, 0.012), (at - 0.004, 0.030), (at + 0.010, 0.024), (at + 0.022, 0.0)], 725 + i, 0.0055, [(at - 0.03, 0.0090), (at, 0.0012), (at + 0.02, 0.0)], keel=0.0028)
            out = lay if out is None else out.join(lay, 0.0005)
        return out
    parts.append((0.0010, within(p, (-0.045, 0.010, -0.046), (0.045, 0.085, 0.105), ridge)))
    parts.append((0.001, rump(p, 730, skin)))
    parts.append((0.0012, saddle(p, 731)))

    # the crucible: a heavy ring the talons are riveted through
    d, tone = forged(p, lathe(rho, u, [(0.335, 0.042), (0.346, 0.0530), (0.374, 0.0560), (0.392, 0.0510), (0.400, 0.043)], 0.003) + fine(0.0008) * np.cos(th * 21.0) * bump(u - 0.360, 0.010), 740)
    parts.append((0.0015, Stuff(d, "metal", tone=tone, slide=1.0, mark=step(0.35, 0.40, u))))
    # the drop
    c = np.sqrt(np.square(rho) + np.square((u - 0.462) * 0.86)) - 0.0440
    drop = gland(p, c, 745, light=1.0, deep=0.0022, swell=1.0, f=48.0)
    drop.slide = np.ones(len(p), F)
    parts.append((0.0030, drop))
    # three talons, plated to the knuckle
    for i in range(3):
        ang = tau * i / 3
        cs, sn = sin(ang), cos(ang)
        at = lambda r, zz, w: (cs * r, b + sn * r, -zz, w)
        talon, t = cord(p, curve_of(at(0.046, 0.345, 0.0150), at(0.066, 0.385, 0.0158), at(0.0735, 0.440, 0.0135), at(0.0660, 0.505, 0.0100), at(0.0440, 0.552, 0.0062), at(0.0250, 0.576, 0.0016), n=14), 750 + i, "horn", 0.07, slide=1.0)
        talon.mark = np.clip(t * 1.2 - 0.1, 0, 1)
        talon.d = talon.d - 0.0016 * np.square(np.sin(t * 24.0)) * step(0.62, 0.15, t)
        parts.append((0.0026, talon))
        knuckle = np.sqrt(np.square(x - cs * 0.0745) + np.square(y - b - sn * 0.0745) + np.square(u - 0.424)) - 0.0145
        d, tone = forged(p, knuckle, 760 + i)
        parts.append((0.0050, Stuff(d, "metal", tone=tone, slide=1.0)))

    parts.append((0.007, grip(p, 770)))
    parts.append((0.002, spur(p, 771, -0.032)))
    return all_of(p, parts)


GUNS = {
    "spitter": dict(form=spitter, lo=(-0.085, -0.165, -0.56), hi=(0.085, 0.085, 0.125), bore=-0.012, muzzle=0.53, size=1.0),
    "repeater": dict(form=repeater, lo=(-0.085, -0.165, -0.62), hi=(0.085, 0.085, 0.115), bore=-0.012, muzzle=0.59285, size=0.81),
    "spore_launcher": dict(form=spore_launcher, lo=(-0.11, -0.165, -0.54), hi=(0.11, 0.115, 0.095), bore=-0.048, muzzle=0.51458, size=0.49),
    "lance": dict(form=lance, lo=(-0.10, -0.165, -0.92), hi=(0.10, 0.095, 0.125), bore=-0.012, muzzle=0.89362, size=0.79),
    "quillcaster": dict(form=quillcaster, lo=(-0.085, -0.165, -0.61), hi=(0.085, 0.105, 0.130), bore=-0.012, muzzle=0.560, size=0.85),
    "maw": dict(form=maw, lo=(-0.105, -0.165, -0.51), hi=(0.105, 0.105, 0.115), bore=-0.012, muzzle=0.420, size=0.75),
    "gall_cannon": dict(form=gall_cannon, lo=(-0.105, -0.165, -0.60), hi=(0.105, 0.105, 0.125), bore=-0.012, muzzle=0.560, size=0.62),
}
