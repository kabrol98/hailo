"""The Brood Launcher: a swollen brood sac under the Brood Mother's own plates.
Eggs wait in a groove along its back, and a throat of ringed muscle, bound to
the sac by a forged collar, throws them out between two of her tusks."""

from tissue import *  # noqa: F403

NAME = "brood_launcher"
LO, HI = (-1.55, -1.75, -4.95), (1.55, 1.25, 1.05)
TRIS, SIZE, CELL = 21000, 2048, 0.0135
HER = Hide(deep=(0.028, 0.007, 0.014), mid=(0.135, 0.022, 0.060), bright=(0.30, 0.075, 0.150), rim=(0.27, 0.125, 0.040),
           flesh=(0.200, 0.040, 0.040), raw=(0.050, 0.008, 0.013), horn=(0.66, 0.57, 0.41), root=(0.13, 0.055, 0.028))
BORE = 0.10         # height of the bore
EGG = V(3.0, 0, 0)  # one egg is sculpted beside the gun; package.gd's mesh holds four of it
# where an egg rests, from the one still inside to the one about to be swallowed
GROOVE = [(0, 0.52, 0.42, 0.31), (0, 0.52, 0.04, 0.315), (0, 0.50, -0.62, 0.31), (0, 0.40, -1.24, 0.30), (0, 0.24, -1.72, 0.26), (0, 0.12, -2.05, 0.21)]
# where an egg rests: still inside, the three places in the groove, swallowed. Middle and size
SLOTS = [(0, 0.0, 0.0, 0.62), (0, 0.475, 0.02, 1.0), (0, 0.455, -0.62, 1.0), (0, 0.365, -1.24, 0.97), (0, 0.10, -1.95, 0.80)]
# and what grows in the sac under them
HEARTS = [(-0.44, 0.16, -0.10, 0.25), (0.46, 0.14, -0.22, 0.26), (-0.50, 0.08, -0.72, 0.28), (0.50, 0.06, -0.86, 0.26), (-0.36, 0.0, -1.32, 0.24), (0.36, -0.04, -1.42, 0.24)]


def ellipsoid(p, c, r):
    return fd.ellipsoid(p, c, r)


def sac_d(p):
    d = ellipsoid(p, (0, 0.10, -0.50), (0.80, 0.55, 1.00))
    d = fd.smin(d, ellipsoid(p, (0, -0.08, -1.32), (0.60, 0.54, 0.66)), F(0.22))
    return d + F(0.022) * noise(p * F(2.4), 11)


def sac(p, d):
    """The membrane: taut, wet, full of vessels; dark flesh where it is anchored."""
    q = p
    v = fd_veins(q, 21)
    small = fd_veins(q * F(2.3) + F(5.0), 24)
    wr = creases(q * V(2.0, 2.0, 5.0), 26, 2)
    n = noise(q * F(3.0), 27)
    # flesh gathers round the groove, along the belly line and at both ends
    up = p[:, 1] - 0.10
    thick = np.maximum(step(0.36, 0.52, up) * step(0.60, 0.40, np.abs(p[:, 0])), step(-0.34, -0.46, up + 0.05 * n))
    thick = np.maximum(thick, np.maximum(step(-1.50, -1.85, p[:, 2] + 0.12 * n), step(0.22, 0.42, p[:, 2] + 0.1 * n)))
    clear = 1.0 - thick
    d = d - fine(0.030) * v * (0.4 + 0.6 * clear) - fine(0.012) * small - fine(0.016) * (wr - 0.4) * (1 - 0.6 * clear) - 0.02 * n

    def skin():
        fl = blend(HER.raw, HER.flesh, np.clip(0.45 + 0.6 * n - 0.4 * wr + 0.25 * small, 0, 1))
        mem = blend((0.055, 0.060, 0.012), (0.012, 0.007, 0.004), np.clip(0.9 * v + 0.5 * small, 0, 1))
        c = blend(fl, (0, 0, 0), clear) + mem * clear[:, None]
        return look(len(p), c, (0.95 - 0.80 * v - 0.35 * small) * clear + 0.006, 0.24 + 0.22 * thick + 0.06 * n, 0, clear, 0.85)
    return Form(d, skin)


def fd_veins(p, seed, f=2.0):
    q = p + F(0.16) * pack(noise(p * F(2.7), seed), noise(p * F(2.7), seed + 1), noise(p * F(2.7), seed + 2))
    big = np.power(np.clip(1.0 - np.abs(noise(q * F(f), seed + 3)) * 2.3, 0, 1), 5.0)
    small = np.power(np.clip(1.0 - np.abs(noise(q * F(f * 2.4), seed + 4)) * 2.0, 0, 1), 5.0)
    return np.clip(big + 0.55 * small, 0, 1)


def gullet_r(z):
    return piece(-z, (1.5, 0.50), (2.05, 0.375), (2.90, 0.345), (3.32, 0.455), (3.72, 0.485), (4.12, 0.375), (4.34, 0.40), (4.50, 0.47))


def gullet(p):
    """Neck, crop and lips: rings of muscle round a wet bore."""
    x, y, z = p[:, 0], p[:, 1] - BORE, p[:, 2]
    y = y + 0.05 * bump(z + 2.5, 0.8)          # the neck sags where it is held
    rho = np.hypot(x, y)
    a = np.arctan2(x, y)
    n = noise(pack(np.cos(a) * 1.6, np.sin(a) * 1.6, z * 1.8), 41)
    ring = np.sin(pi * (z + 0.05 * n + 0.025 * np.cos(2 * a + 1.0) + 0.05 * np.sin(z * 2.6)) / 0.175)
    bands = np.power(np.abs(ring) + F(1e-4), 0.6) - 0.65
    where = step(-1.7, -2.0, z) * step(-4.42, -4.30, z)
    # the fibres run round it, with the rings
    fibre = noise(pack(np.cos(a) * 1.8, np.sin(a) * 1.8, z * 16.0 + 1.2 * n), 42)
    hair = noise(pack(np.cos(a) * 4.0, np.sin(a) * 4.0, z * 38.0 + 2.0 * n), 43)
    lobes = np.cos(7.0 * a + 0.8)
    lip = step(-4.16, -4.46, z)
    r = gullet_r(z) + 0.034 * bands * where + 0.030 * lobes * lip + 0.02 * n
    slope = 0.86
    d = (rho - r) * slope
    face = -4.50 - z                            # the lips end where the shot leaves
    d = fd.smax(d, face + 0.05 * step(0.20, 0.50, rho) + 0.03 * np.clip(-lobes, 0, 1), F(0.09))
    hole = 0.265 + 0.055 * step(-4.25, -4.52, z) - 0.05 * step(-3.9, -3.5, z)
    fold = 0.016 * np.cos(11.0 * a + 5.0 * z) + 0.022 * np.cos(tau * z / 0.21)
    inner = (rho - hole + fold) * slope
    inner = np.maximum(inner, (z + 3.05) * 0.8)
    d = d - fine(0.010) * fibre - fine(0.005) * hair

    def skin():
        tone = np.clip(0.42 + 0.45 * bands * where + 0.35 * fibre + 0.18 * hair + 0.3 * n, 0, 1)
        c = blend(HER.raw, HER.flesh, tone)
        c = blend(c, HER.rim, 0.30 * np.clip(fibre, 0, 1) * np.clip(bands, 0, 1) * where)
        c = blend(c, (0.050, 0.012, 0.016), 0.75 * lip)
        # the lips glow a little from the throat behind them
        return look(len(p), c, 0.16 * step(0.40, 0.28, rho) * step(-4.2, -4.45, z), 0.34 - 0.10 * lip + 0.08 * fibre, 0, 0, 0.75)

    def lining():
        deep = step(-4.45, -3.5, z)
        wet = noise(pack(np.cos(a) * 3.0, np.sin(a) * 3.0, z * 3.0), 47)
        c = blend((0.10, 0.018, 0.020), (0.035, 0.030, 0.008), deep)
        return look(len(p), c, np.clip(0.10 + 0.75 * deep * (0.75 + 0.5 * wet) + 0.12 * np.cos(11.0 * a + 5.0 * z), 0, 1), 0.24, 0, 0.25 * deep, 1.0)
    return Form(d, skin).cut(Form(inner, lining), 0.03)


def groove(p):
    """The channel along the back, and the two rolls of flesh that hold the eggs in it."""
    path = np.array(GROOVE, F)
    lo, hi = box_of(path)

    def cutter(q):
        d, t, a = tube(q, curve(path, 14), 0.5)
        n = noise(q * F(5.0), 61)
        d = d + 0.012 * np.cos(q[:, 2] * tau / 0.16) + 0.012 * n

        def skin():
            c = blend((0.045, 0.010, 0.014), (0.15, 0.035, 0.030), np.clip(0.5 + 0.5 * n, 0, 1))
            return look(len(q), c, 0.012, 0.26, 0, 0, 0.8)
        return Form(d, skin)
    return within(p, lo, hi, cutter, 0.25)


def rolls(p):
    out = None
    for s in (-1, 1):
        # pinched in between the eggs, bowed out round each
        path = [(0.02 * s, 0.38, 0.50, 0.085), (0.22 * s, 0.50, 0.43, 0.085), (0.34 * s, 0.61, 0.22, 0.085), (0.372 * s, 0.635, -0.02, 0.095), (0.285 * s, 0.67, -0.30, 0.105), (0.365 * s, 0.64, -0.62, 0.095),
                (0.275 * s, 0.615, -0.93, 0.105), (0.345 * s, 0.535, -1.24, 0.090), (0.25 * s, 0.47, -1.55, 0.10), (0.12 * s, 0.42, -1.82, 0.095)]
        r = sinew(p, path, HER, 70 + s, wet=0.9)
        out = r if out is None else out.join(r, 0.03)
    return out


def egg(p):
    """One egg, long axis along the gun. It is thin enough to see what is in it."""
    def fn(q):
        v = q - EGG
        e = v / V(0.238, 0.228, 0.300)
        k = np.sqrt(np.einsum("ij,ij->i", e, e)) + F(1e-6)
        lon = np.arctan2(e[:, 0], e[:, 1])
        n = noise(e * F(1.7), 81)
        rib = np.power(np.abs(np.cos(lon * 2.5 + 0.35 * np.sin(e[:, 2] * 3.0) + 0.3 * n)), 18.0) * step(0.98, 0.70, np.abs(e[:, 2]))
        rib = np.maximum(rib, 0.7 * step(0.962, 0.990, np.abs(e[:, 2])))    # where it hung
        v_ = fd_veins(e * F(1.5), 83)
        d = (k - 1.0) * 0.225 - 0.010 * rib - fine(0.006) * v_ + 0.008 * n

        def skin():
            clear = 1.0 - 0.92 * step(0.25, 0.8, rib)
            husk = blend((0.030, 0.020, 0.010), (0.20, 0.15, 0.06), np.clip(0.4 + 0.6 * n + 0.5 * noise(q * F(22.0), 85), 0, 1))
            c = blend(husk, (0.050, 0.075, 0.012), clear)
            return look(len(q), c, (1.0 - 0.55 * v_) * clear, 0.20 + 0.25 * rib, 0, clear, 0.9)
        return Form(d, skin)
    return within(p, tuple(EGG - V(0.26, 0.26, 0.33)), tuple(EGG + V(0.26, 0.26, 0.33)), fn)


def plates(p, h):
    # swept back toward the one who holds it, each lying over the next. The
    # sac shows between the rows.
    out = plate(p, h, HER, (0, -0.02, 0.44), (0, -1.0, 0.42), (0, 0.35, 1.0), 0.42, 0.42, 101, lift=0.10, thick=0.06, shape=((-1.0, 0.62), (-0.55, 0.98), (0.0, 1.0), (0.6, 0.58), (1.05, 0.0)))
    for s in (-1, 1):
        rows = [((0.58 * s, 0.33, -1.42), (0.10 * s, -0.02, 1.0), (0.85 * s, 0.62, -0.10), 0.46, 0.30, 0.10),
                ((0.70 * s, 0.36, -0.66), (0.02 * s, -0.10, 1.0), (0.80 * s, 0.75, 0.0), 0.56, 0.36, 0.12),
                ((0.58 * s, 0.30, 0.06), (-0.30 * s, -0.30, 1.0), (0.80 * s, 0.70, 0.45), 0.46, 0.34, 0.13),
                ((0.70 * s, -0.16, -1.06), (0.10 * s, 0.06, 1.0), (1.0 * s, -0.25, 0.0), 0.42, 0.22, 0.08),
                ((0.70 * s, -0.16, -0.28), (-0.22 * s, 0.05, 1.0), (1.0 * s, -0.35, 0.15), 0.46, 0.24, 0.09)]
        for i, (at, tip, n, long, wide, lift) in enumerate(rows):
            out = out.join(plate(p, h, HER, at, tip, n, long, wide, 110 + 10 * i + 5 * s, lift=lift), 0.0)
    return out


def collar(p, z, r, y, seed, wide=0.085):
    """A forged ring biting into the flesh, with studs."""
    def fn(q):
        x, v = q[:, 0], q[:, 1] - y
        rho = np.hypot(x, v)
        a = np.arctan2(x, v)
        e = pack(rho - r, q[:, 2] - z - 0.03 * np.cos(2 * a), 0.0)
        d = slab(e, (0, 0, 0), (0.045, wide, 1.0), 0.03)
        st = np.hypot((wrap(a * 9.0) / 9.0) * r, e[:, 1])
        d = np.minimum(d, np.hypot(np.maximum(st - 0.022, 0), np.maximum(np.abs(rho - r - 0.045) - 0.012, 0)) - 0.014)
        return forged(q, d, HER, seed)
    return within(p, (-r - 0.09, y - r - 0.09, z - wide - 0.05), (r + 0.09, y + r + 0.09, z + wide + 0.05), fn)


def form(p):
    h = sac_d(p)
    out = sac(p, h)
    out = out.join(within(p, (-0.60, -0.55, -4.56), (0.60, 0.72, -1.45), gullet, 0.2), 0.14, 0.4)
    out = out.cut(groove(p), 0.06)
    out = out.join(rolls(p), 0.05, 0.5)
    # tendons from the plates to the lips
    for i, (a, w, z1, r1) in enumerate([(0.55, 0.050, -4.22, 0.41), (-0.62, 0.056, -4.18, 0.41), (1.55, 0.060, -4.25, 0.42), (-1.50, 0.052, -4.24, 0.42), (2.35, 0.050, -4.10, 0.40), (-2.45, 0.056, -4.15, 0.40)]):
        pts = [(sin_(a) * r, BORE + cos_(a + b) * r - (0.05 if -3.0 < z < -2.0 else 0), z, w * k) for z, r, b, k in
               ((-1.50, 0.50, 0.10, 1.3), (-2.0, 0.40, 0.04, 1.0), (-2.5, 0.365, 0.0, 0.9), (-3.0, 0.385, -0.03, 1.0), (-3.5, 0.485, 0.03, 1.0), (-3.9, 0.455, 0.05, 0.9), (z1, r1, 0.0, 0.7))]
        out = out.join(sinew(p, pts, HER, 200 + i, tone=0.15), 0.035, 0.45)
    out = out.join(plates(p, h), 0.018, 0.5)
    out = out.join(collar(p, -1.93, 0.425, BORE - 0.02, 301), 0.012, 0.5)
    out = out.join(collar(p, -3.06, 0.395, BORE - 0.03, 302, 0.06), 0.012, 0.5)
    out = out.join(saddle(p, HER, 310), 0.05, 0.5)
    for s in (-1, 1):
        # her tusks, rooted in the crop
        out = out.join(horn(p, [(0.36 * s, -0.10, -3.12, 0.13), (0.60 * s, -0.17, -3.34, 0.135), (0.76 * s, -0.17, -3.75, 0.105), (0.70 * s, -0.09, -4.20, 0.072), (0.50 * s, 0.02, -4.66, 0.018)], HER, 320 + s, dark=0.42), 0.05, 0.6)
        # and the spurs of her back
        out = out.join(horn(p, [(0.58 * s, 0.38, -0.24, 0.100), (0.78 * s, 0.50, -0.12, 0.088), (0.93 * s, 0.64, 0.12, 0.058), (0.96 * s, 0.82, 0.42, 0.012)], HER, 330 + s, dark=0.85, tip=0.5), 0.04, 0.6)
    post, claw = grip(p, HER, 340)
    out = out.join(post, 0.09, 0.5).join(claw, 0.04, 0.5)
    return out.join(egg(p))


def cos_(a):
    return float(np.cos(a))


def sin_(a):
    return float(np.sin(a))


def moves(p):
    """How the surface moves. XYZ: with a breath. W: how much it swells as an
    egg goes by under it."""
    c = V(0, 0.08, -0.85)
    v = p - c
    r = np.linalg.norm(v / V(0.8, 0.6, 1.4), axis=1)
    soft = step(-2.0, -1.5, p[:, 2]) * step(-0.40, -0.05, p[:, 1]) * step(0.62, 0.45, np.abs(p[:, 0]) * 0 + np.maximum(p[:, 1] - 0.35, 0) * 1.6)
    breath = (0.030 * soft * step(0.4, 0.9, r))[:, None] * v / np.maximum(np.linalg.norm(v, axis=1), 0.2)[:, None]
    rho = np.hypot(p[:, 0], p[:, 1] - BORE)
    soft = step(-1.7, -2.05, p[:, 2]) * step(0.62, 0.50, rho) * step(-0.42, -0.30, p[:, 1])
    return np.column_stack([breath, soft])


def care(p):
    """Where triangles are worth most: the rear and the top, and the egg."""
    away = np.linalg.norm(p - V(-1.6, 2.0, 3.4), axis=1)
    near = np.clip(1.25 - 0.13 * away, 0.1, 1.0) * (0.45 + 0.55 * step(-0.5, 0.2, p[:, 1]))
    return np.where(p[:, 0] > 2.0, 0.9, np.maximum(near, 0.55 * step(-4.2, -4.4, p[:, 2])))
