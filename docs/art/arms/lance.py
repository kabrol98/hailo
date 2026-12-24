"""The Hive Lance: a length of the Lancer Spire. Leaves of its shell over a
spine that never stopped growing, a clear core lit from inside with forged
strands coiled round it, three lenses along the back, and a forked end."""

from tissue import *  # noqa: F403

NAME = "hive_lance"
LO, HI = (-1.05, -1.75, -9.05), (1.05, 1.05, 2.25)
TRIS, SIZE, CELL = 22000, 2048, 0.0135
ITS = Hide(deep=(0.008, 0.007, 0.024), mid=(0.036, 0.028, 0.100), bright=(0.105, 0.080, 0.225), rim=(0.27, 0.150, 0.060),
           flesh=(0.155, 0.030, 0.045), raw=(0.038, 0.006, 0.018), horn=(0.40, 0.35, 0.32), root=(0.050, 0.036, 0.050), metal=(0.075, 0.065, 0.080), edge=0.45, sheen=1.0)
LENSES = [((0, 0.47, -1.20), 0.225), ((0, 0.355, -3.02), 0.185), ((0, 0.285, -4.82), 0.150)]
HEARTS = [(*c, r) for c, r in LENSES] + [(0, 0, 9.0, 0.001)] * 3
COIL = (-3.25, -7.10)


def core_d(p):
    d = fd.ellipsoid(p, (0, 0.04, -0.75), (0.345, 0.37, 1.45))
    shaft, _, _ = tube(p, curve([(0, 0.02, -1.2, 0.30), (0, 0.0, -2.4, 0.265), (0, 0.0, -3.3, 0.235)], 6), 0.6)
    tail, _, _ = tube(p, curve([(0, 0.05, 0.20, 0.27), (0, 0.045, 0.80, 0.205), (0, -0.02, 1.35, 0.155), (0, -0.17, 1.80, 0.10)], 8), 0.6)
    return fd.smin(fd.smin(d, shaft, F(0.14)), tail, F(0.14)) + F(0.016) * noise(p * F(3.0), 11)


def flesh(p, d):
    n = noise(p * F(3.6), 21)
    a = np.arctan2(p[:, 0], p[:, 1])
    band = np.cos(p[:, 2] * tau / 0.21 + 1.2 * n + 0.5 * np.cos(2 * a))
    fibre = noise(pack(np.cos(a) * 7.0, np.sin(a) * 7.0, p[:, 2] * 1.7), 22)
    hair = noise(pack(np.cos(a) * 20.0, np.sin(a) * 20.0, p[:, 2] * 4.0), 23)
    v = np.power(np.clip(1.0 - np.abs(noise(p * F(3.4) + F(0.2) * n[:, None], 24)) * 2.2, 0, 1), 5.0)
    d = d - 0.014 * band - fine(0.012) * fibre - fine(0.005) * hair - fine(0.012) * v

    def skin():
        c = blend(ITS.raw, ITS.flesh, np.clip(0.38 + 0.30 * band + 0.4 * fibre + 0.2 * hair, 0, 1))
        # vessels of its light run along just under the flesh
        return look(len(p), c, 0.32 * v * step(0.2, 0.8, np.clip(-band, 0, 1)) + 0.10 * v, 0.30 + 0.1 * fibre, 0, 0, 0.8)
    return Form(d, skin)


def tail(p):
    """Vertebrae, each with a spur, that hook under the arm."""
    out = None
    line = [(0, 0.10, 0.42, 0.250), (0, 0.10, 0.72, 0.225), (0, 0.07, 1.00, 0.200), (0, 0.015, 1.27, 0.175), (0, -0.065, 1.52, 0.150), (0, -0.17, 1.74, 0.125)]
    for i, (x, y, z, r) in enumerate(line):
        c = V(x, y, z)
        drop = -0.02 * i * i * 0.28

        def fn(q, c=c, r=r, i=i, drop=drop):
            v = q - c
            v = fd.turn(v, "x", -0.10 * i)
            a = np.arctan2(v[:, 0], v[:, 1])
            rho = np.hypot(v[:, 0], v[:, 1])
            n = noise(q * F(6.0), 31 + i)
            wide = 0.105 * (1 + 0.35 * np.cos(a)) - 0.004 * i
            rr = r * (1.0 + 0.10 * np.cos(2 * a) + 0.05 * np.cos(5 * a))
            e = np.sqrt(np.square(np.maximum(rho - rr * 0.80, 0) / (0.22 * r)) + np.square((v[:, 2] - 0.05 * np.cos(a)) / wide))
            e = np.where(rho < rr * 0.80, np.abs(v[:, 2] - 0.05 * np.cos(a)) / wide, e)
            d = (e - 1.0) * 0.050
            groove_ = np.cos(rho / r * 30.0 + 2 * n)
            d = d - fine(0.004) * groove_ - fine(0.006) * n - fine(0.003) * noise(q * F(24.0), 37)

            def skin():
                g = noise(q * F(21.0), 38)
                t = np.clip(0.5 + 0.5 * n + 0.25 * g, 0, 1)
                c_ = blend(ITS.deep, ITS.mid, t)
                rim = step(0.92, 1.10, rho / rr)
                c_ = blend(c_, ITS.bright, 0.6 * rim * t)
                c_ = blend(c_, ITS.rim, np.clip(0.75 * step(0.55, 0.15, np.abs(v[:, 2] - 0.05 * np.cos(a)) / wide) * rim * (0.6 + 0.5 * g), 0, 1))
                return look(len(q), c_, 0.0, np.clip(0.42 + 0.12 * g, 0.2, 0.8), 0, 0, 0.35)
            return Form(d, skin)
        m = r * 1.18
        b = within(p, tuple(c - V(m, m, 0.19)), tuple(c + V(m, m, 0.19)), fn)
        out = b if out is None else out.join(b, 0.02)
        k = 1.0 - 0.09 * i
        spur = horn(p, [(0, y + r * 0.85, z - 0.03, 0.055 * k), (0, y + r * 1.20 + 0.02, z + 0.08, 0.044 * k), (0, y + r * 1.42 + 0.02, z + 0.22 * k, 0.010)], ITS, 41 + i, tip=0.4, dark=0.8)
        out = out.join(spur, 0.03, 0.4)
    hook = horn(p, [(0, -0.17, 1.72, 0.10), (0, -0.30, 1.92, 0.075), (0, -0.48, 2.02, 0.045), (0, -0.64, 2.00, 0.012)], ITS, 49, dark=0.7, tip=0.3)
    return out.join(hook, 0.03, 0.4)


def rod(p):
    """The core: a clear column with a filament in it. It ends in the emitter."""
    def fn(q):
        z = q[:, 2]
        rho = np.hypot(q[:, 0], q[:, 1])
        a = np.arctan2(q[:, 0], q[:, 1])
        r = piece(-z, (2.9, 0.205), (4.0, 0.185), (6.0, 0.150), (7.2, 0.135), (7.75, 0.170), (8.05, 0.155), (8.40, 0.118))
        n = noise(q * F(4.0), 51)
        node = np.cos(z * tau / 0.62 + 0.6 * n)
        d = (rho - r - 0.014 * node - 0.010 * n) * 0.92
        d = fd.smax(d, -8.40 - z, F(0.03))
        flaw = np.power(np.clip(1.0 - np.abs(noise(pack(np.cos(a) * 1.5, np.sin(a) * 1.5, z * 1.3) + F(3.0), 52)) * 2.6, 0, 1), 4.0)
        d = d - fine(0.010) * flaw
        # the end is a bud of forged petals, lit between them
        end = step(-7.20, -7.42, z)
        petal = np.abs(np.sin(a * 2.5 + 0.9 * (z + 7.4)))
        gap = step(0.30, 0.06, petal) * step(-7.25, -7.45, z) * step(-8.36, -8.22, z)
        d = d + 0.055 * gap - end * 0.020 * np.sqrt(petal + F(1e-4)) - end * fine(0.006) * noise(q * F(14.0), 53)
        d = d - 0.030 * bump(z + 7.40, 0.09) - 0.020 * bump(z + 8.30, 0.08)
        bore = np.maximum(rho - 0.066, (z + 7.95) * 0.8)

        def skin():
            clear = np.clip(1.0 - 0.6 * flaw, 0, 1) * (1 - 0.95 * end)
            c = blend((0.030, 0.012, 0.060), (0.018, 0.010, 0.022), flaw)
            c = c * (1 - 0.95 * end[:, None]) + blend(ITS.metal, (0.26, 0.17, 0.10), np.clip(petal * 1.3 - 0.45, 0, 1)) * 0.95 * end[:, None]
            hard = end * (1 - gap)
            return look(len(q), c * (1 - 0.8 * gap[:, None]), np.where(end > 0.5, 0.95 * gap, 0.95 - 0.8 * flaw), 0.14 + 0.25 * hard + 0.1 * flaw, 0.9 * hard, clear, 0.9 - 0.6 * hard)

        def inside():
            return look(len(q), (0.03, 0.012, 0.06), 1.0, 0.3, 0, 0.0, 0.5)
        return Form(d, skin).cut(Form(bore, inside), 0.015)
    return within(p, (-0.26, -0.26, -8.42), (0.26, 0.26, -2.75), fn)


def strands(p):
    """Two forged strands wound round the core, one thicker than the other."""
    def fn(q):
        z = q[:, 2]
        rho = np.hypot(q[:, 0], q[:, 1]) + F(1e-5)
        a = np.arctan2(q[:, 0], q[:, 1])
        s = (z - COIL[0]) / (COIL[1] - COIL[0])
        R = lerp(0.265, 0.185, np.clip(s, 0, 1)) + 0.03 * step(0.06, -0.02, s) - 0.045 * step(0.96, 1.05, s)
        # it winds tighter toward the end
        turn_ = 5.4 * np.clip(s, -0.1, 1.1) + 1.7 * np.square(np.clip(s, 0, 1.1))
        rate = (5.4 + 3.4 * np.clip(s, 0, 1)) * tau / abs(COIL[1] - COIL[0])
        lean = 1.0 / np.sqrt(1.0 + np.square(R * rate))
        out = None
        for i, (ph, w) in enumerate(((0.0, 0.066), (0.5, 0.040))):
            w_ = w * lerp(1.0, 0.72, np.clip(s, 0, 1)) * (1.0 + 0.10 * noise(q * F(5.0), 61 + i))
            off = wrap(a - tau * (turn_ + ph)) * R * lean
            d = np.hypot(rho - R, off) - w_
            d = np.maximum(d, np.maximum(-s - 0.02, s - 1.02) * 3.0)
            twist = np.cos(5.0 * np.arctan2(rho - R, off) + z * 34.0)
            d = d * 0.9 - fine(0.10) * w * twist
            f = forged(q, d, ITS, 63 + i, (0.24, 0.165, 0.10) if i == 0 else (0.14, 0.10, 0.20))
            out = f if out is None else out.join(f, 0.02)
        return out
    return within(p, (-0.36, -0.36, -7.25), (0.36, 0.36, -3.12), fn)


def lens(p, i):
    """A clear eye in a socket of horn, with lids of shell."""
    (x, y, z), r = LENSES[i]
    c = V(x, y, z)

    def ball(q):
        v = (q - c) / V(0.90, 0.92, 1.18)
        k = np.linalg.norm(v, axis=1)
        d = (k - r) * 0.92

        def skin():
            slit = np.exp(-np.square(v[:, 0] / (0.10 * r))) * step(1.0, 0.7, np.abs(v[:, 2]) / r)
            return look(len(q), blend((0.026, 0.010, 0.050), (0.004, 0.002, 0.006), 0.7 * slit), 1.0 - 0.85 * slit, 0.10, 0, 1.0, 1.0)
        return Form(d, skin)

    def socket(q):
        v = q - c + V(0, 0.38 * r, 0)
        a = np.arctan2(v[:, 0], -v[:, 2])
        e = np.hypot(v[:, 0] / 0.96, v[:, 2] / 1.25)
        n = noise(q * F(7.0), 71 + i)
        tooth = np.power(0.5 + 0.5 * np.cos(9 * a + n), 2.0)
        d = np.hypot(e - r * 1.06, (v[:, 1] - r * 0.10 * np.cos(2 * a)) * 0.85) - r * (0.30 + 0.07 * tooth)
        d = d - fine(0.008) * n - fine(0.012) * np.cos(27 * a + 3 * n)

        def skin():
            g = noise(q * F(24.0), 75)
            c_ = blend(ITS.deep, ITS.mid, np.clip(0.5 + 0.5 * n + 0.3 * g, 0, 1))
            c_ = blend(c_, ITS.rim, np.clip(0.75 * tooth * step(-0.02, 0.10, v[:, 1] / r) * (0.7 + 0.5 * g), 0, 1))
            return look(len(q), c_, 0.0, 0.38 + 0.1 * g, 0, 0, 0.4)
        return Form(d, skin)
    m = r * 1.62
    base = within(p, tuple(c - V(m, m, m * 1.1)), tuple(c + V(m, r * 0.6, m * 1.1)), socket)
    return base.join(within(p, tuple(c - V(r, r, 1.2 * r)), tuple(c + V(r, r, 1.2 * r)), ball), 0.012, 0.6)


def leaves(p, h):
    """Long pointed leaves of the spire's shell. They run toward the muzzle."""
    long_ = ((-1.0, 0.55), (-0.45, 1.0), (0.1, 0.82), (0.7, 0.36), (1.05, 0.0))
    out = plate(p, h, ITS, (0, 0.30, 0.10), (0, 0.10, -1.0), (0, 1, 0), 0.62, 0.23, 101, lift=0.12, shape=long_, keel=0.9)
    out = out.join(plate(p, h, ITS, (0, 0.28, -2.18), (0, 0.02, -1.0), (0, 1, 0), 0.62, 0.20, 107, lift=0.09, shape=long_, keel=0.9))
    for s in (-1, 1):
        rows = [((0.30 * s, 0.12, -0.10), (0.05 * s, 0.05, -1.0), (1.0 * s, 0.40, 0), 0.74, 0.25, 0.14),
                ((0.31 * s, 0.10, -1.18), (0.03 * s, 0.05, -1.0), (1.0 * s, 0.45, 0), 0.80, 0.24, 0.16),
                ((0.26 * s, 0.08, -2.35), (0.03 * s, 0.03, -1.0), (1.0 * s, 0.50, 0), 0.86, 0.20, 0.13),
                ((0.27 * s, -0.19, -0.72), (0.0, 0.02, -1.0), (0.9 * s, -0.75, 0), 0.66, 0.17, 0.07)]
        for i, (at, tip, n, long, wide, lift) in enumerate(rows):
            out = out.join(plate(p, h, ITS, at, tip, n, long, wide, 110 + 10 * i + 5 * s, lift=lift, shape=long_, keel=0.9, light=0.35))
    return out


def fins(p):
    """The swept blades that make its outline from above."""
    out = None
    for s in (-1, 1):
        for i, (path, across) in enumerate([
                ([(0.26 * s, 0.16, 0.30, 0.16), (0.50 * s, 0.24, -0.25, 0.17), (0.66 * s, 0.30, -0.95, 0.115), (0.70 * s, 0.33, -1.70, 0.015)], (1.0 * s, 0.35, 0.3)),
                ([(0.20 * s, 0.05, -3.25, 0.10), (0.36 * s, 0.09, -3.70, 0.11), (0.45 * s, 0.11, -4.30, 0.075), (0.44 * s, 0.11, -4.95, 0.012)], (1.0 * s, 0.25, 0.3))]):
            b = blade(p, path, across, 0.036, 131 + 7 * i + s)
            out = b if out is None else out.join(b)
    return out


def blade(p, path, across, thick, seed):
    flat = np.asarray(curve(path, 12), F)
    lo, hi = box_of(flat, 0.04)

    def fn(q):
        line = flat.copy()
        line[:, 3] = 0.0
        inside, bound, u, v, tt, _ = fd.trace(q, line, 0.6)
        full = np.maximum(bound, 0.05).astype(F)
        qq = q[inside]
        w = np.maximum(fd.spline(flat, u)[0][:, 3], 0.006)
        t = u / (len(flat) - 1)
        tt = tt / (np.linalg.norm(tt, axis=1, keepdims=True) + F(1e-9))
        x = V(*across) - tt * (tt @ V(*across))[:, None]
        x /= np.linalg.norm(x, axis=1, keepdims=True)
        y = np.cross(tt, x)
        s = np.einsum("ij,ij->i", v, x) / w
        along = np.einsum("ij,ij->i", v, tt)
        hh = np.einsum("ij,ij->i", v, y)
        n = noise(pack(s * 2.0, t * 5.0, seed), seed)
        fibre = noise(pack(s * 9.0, t * 3.0, seed), seed + 1)
        hair = noise(pack(s * 26.0, t * 7.0, seed), seed + 2)
        s_ = s + 0.10 * n + 0.04 * hair
        th = thick * (0.30 + 0.90 * np.exp(-np.square(s * 1.7))) * step(1.08, 0.7, t)
        soft = 0.6 * th
        dl = np.maximum((np.abs(s_) - 1.0) * w, np.abs(along) - 0.02) + soft
        dh = np.abs(hh) - th + soft
        d = np.minimum(np.maximum(dh, dl), 0) + np.hypot(np.maximum(dh, 0), np.maximum(dl, 0)) - soft
        d = d - fine(0.006) * fibre - fine(0.003) * hair - 0.005 * np.cos(s * 9.0)
        full[inside] = d

        def skin():
            out = np.zeros((len(q), LOOK), F)
            tone = np.clip(0.45 + 0.4 * n + 0.35 * fibre + 0.2 * hair, 0, 1)
            c = blend(ITS.deep, ITS.mid, step(0.1, 0.7, tone))
            c = blend(c, ITS.bright, 0.7 * step(0.55, 1.0, tone))
            c = blend(c, ITS.rim, np.clip(step(0.86, 0.97, np.abs(s_)) * step(-0.4, 0.4, hh / th) * 0.9 + 0.3 * step(0.8, 1.0, t), 0, 1))
            out[inside] = look(len(qq), c, 0.0, np.clip(0.26 + 0.12 * fibre + 0.1 * hair, 0.16, 0.8), 0, 0, 0.7)
            return out
        return Form(full, skin)
    return within(p, lo, hi, fn)


def fork(p):
    """Two tines. The charge jumps between them, and their inner edges burn with it."""
    out = None
    for s in (-1, 1):
        path = curve([(0.10 * s, 0.0, -6.75, 0.100), (0.24 * s, 0.0, -7.05, 0.115), (0.40 * s, 0.01, -7.45, 0.105), (0.445 * s, 0.015, -7.90, 0.085), (0.36 * s, 0.01, -8.38, 0.058), (0.21 * s, 0.0, -8.86, 0.012)], 16)
        lo, hi = box_of(path, 0.05)

        def fn(q, path=path, s=s):
            d, t, a = tube(q, path, 0.4)
            size = np.interp(t, np.linspace(0, 1, len(path)), path[:, 3]).astype(F)
            line = np.column_stack([np.interp(q[:, 2], path[::-1, 2], path[::-1, i]) for i in (0, 1)]).astype(F)
            inner = (line[:, 0] - q[:, 0]) * s / np.maximum(size, 0.012)        # 1 on the side that faces the other tine
            up = (q[:, 1] - line[:, 1]) / np.maximum(size, 0.012)
            n = noise(q * F(5.0), 161)
            fibre = noise(pack(up * 4.0, inner * 4.0, q[:, 2] * 2.0), 162)
            hair = noise(pack(up * 11.0, inner * 11.0, q[:, 2] * 4.0), 163)
            # flattened to a blade with a channel along the inside
            d = d + size * (0.30 * np.square(np.clip(np.abs(up), 0, 1.4)) - 0.12)
            slot = np.exp(-np.square(up / 0.20)) * step(0.35, 0.75, inner)
            d = d + 0.36 * size * slot - size * (fine(0.08) * fibre + fine(0.04) * hair)
            barb = np.power(np.clip(np.cos((t - 0.38) * tau * 5.0), 0, 1), 8.0) * step(0.15, 0.3, t) * step(0.85, 0.7, t) * np.clip(-inner, 0, 1)
            d = d - 0.45 * size * barb

            def skin():
                tone = np.clip(0.45 + 0.4 * n + 0.3 * fibre + 0.2 * hair, 0, 1)
                c = blend(ITS.deep, ITS.mid, tone)
                c = blend(c, ITS.rim, np.clip(0.55 * step(0.45, 0.95, np.abs(up)) + 0.7 * barb, 0, 1))
                c = blend(c, ITS.horn, 0.55 * step(0.72, 1.0, t))
                c = blend(c, (0.02, 0.01, 0.035), slot)
                return look(len(q), c, 0.95 * slot, np.clip(0.34 + 0.12 * fibre, 0.2, 0.8), 0.25 * (1 - slot), 0, 0.3)
            return Form(d, skin)
        f = within(p, lo, hi, fn)
        out = f if out is None else out.join(f)
    return out


def ferrule(p, z, r, seed, wide=0.13):
    def fn(q):
        rho = np.hypot(q[:, 0], q[:, 1])
        a = np.arctan2(q[:, 0], q[:, 1])
        off = q[:, 2] - z - 0.04 * np.cos(3 * a)
        e = pack(rho - r, off, 0.0)
        d = slab(e, (0, 0, 0), (0.05, wide, 1.0), 0.035)
        d = d + 0.012 * step(0.05, 0.0, np.abs(np.abs(off) - wide * 0.45))
        return forged(q, d, ITS, seed, (0.22, 0.15, 0.09))
    return within(p, (-r - 0.08, -r - 0.08, z - wide - 0.07), (r + 0.08, r + 0.08, z + wide + 0.07), fn)


def form(p):
    h = core_d(p)
    out = flesh(p, h)
    out = out.join(tail(p), 0.03, 0.5)
    out = out.join(rod(p), 0.03, 0.5)
    out = out.join(strands(p), 0.006, 0.6)
    for i in range(3):
        out = out.join(lens(p, i), 0.05, 0.5)
    out = out.join(leaves(p, h), 0.018, 0.5)
    out = out.join(fins(p), 0.03, 0.5)
    out = out.join(ferrule(p, -3.18, 0.245, 171), 0.012, 0.5)
    out = out.join(ferrule(p, -6.98, 0.165, 172, 0.10), 0.012, 0.5)
    out = out.join(fork(p), 0.03, 0.5)
    out = out.join(saddle(p, ITS, 181), 0.06, 0.5)
    # gut from the belly plate back to the grip
    for s in (-1, 1):
        out = out.join(sinew(p, [(0.17 * s, -0.26, -0.55, 0.045), (0.21 * s, -0.36, -1.10, 0.042), (0.19 * s, -0.42, -1.70, 0.042), (0.17 * s, -0.40, -2.20, 0.05)], ITS, 191 + s, tone=0.2), 0.03, 0.4)
    post, claw = grip(p, ITS, 195)
    return out.join(post, 0.09, 0.5).join(claw, 0.04, 0.5)


def moves(p):
    """XYZ: how it draws itself up under a full charge. W: how far along a
    charge gets here before the end does (0 at the tail, 1 at the muzzle)."""
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    out = np.zeros((len(p), 4), F)
    s = np.sign(x)
    # the tines spread, the swept blades and the leaves lift
    tine = step(-6.95, -8.4, z)
    out[:, 0] += s * tine * 0.085
    fin = step(0.36, 0.62, np.abs(x)) * step(-5.1, -4.9, z) * step(0.4, 0.2, z)
    out[:, 0] += s * fin * 0.05
    out[:, 1] += fin * 0.075
    out[:, 3] = np.clip((1.8 - z) / 10.2, 0, 1)
    return out


def care(p):
    """Where triangles are worth most: the rear and the top, and the lenses."""
    away = np.linalg.norm(p - V(-1.6, 2.0, 3.4), axis=1)
    near = np.clip(1.1 - 0.10 * away, 0.15, 0.7) * (0.45 + 0.55 * step(-0.5, 0.1, p[:, 1]))
    for c, r in LENSES:
        near = np.maximum(near, step(1.30, 1.10, np.linalg.norm((p - V(*c)) / F(r), axis=1)))
    return near


def texels(p):
    """Where the maps are worth most: what fills the view when aiming."""
    away = np.linalg.norm(p - V(0, 1.05, 2.8), axis=1)
    return np.clip(1.9 - 0.27 * away, 0.30, 1.3) * (0.45 + 0.55 * step(-0.35, 0.15, p[:, 1]))
