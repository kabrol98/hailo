"""Okafor's plates. Each one is a slab between two offsets of a faceted hull,
trimmed to an outline, with its rims, steps, slots and fasteners in the same
function. A plate belongs to exactly one bone.
"""
import numpy as np

import rig
from kit import (BOLT, CANVAS, CYAN, GLASS, GUNMETAL, OLIVE, OLIVE_DARK, RUBBER, SEAL, SUIT, WEBBING, Solids, arc, bolt,
                 pad, part, rim, shell)
from sdf import (Loft, ball, box, bump, cable, carve, cbox, cham, cone, curve, cut, egg, fbm, fine, frame, groove, join,
                 line, mirror, noise, poly, rod, rot, sat, step, to)


def globe(q, r):
    """Arc lengths across and along a dome of radius r: edges stay square to it."""
    x, y, z = q.T
    return r * np.arctan2(x, z), r * np.arctan2(y, np.hypot(x, z))


class Gem:
    """A faceted hull from planes through a centre: (normal, distance)."""

    def __init__(self, planes, m=10):
        self.n = np.array([np.asarray(n, float) / np.linalg.norm(n) for n, _ in planes], np.float32)
        self.h = np.array([h for _, h in planes], np.float32)
        self.m = m

    def __call__(self, q):
        k = np.zeros(len(q), np.float32)
        for n, h in zip(self.n, self.h):
            k += np.maximum(q @ (n / h), 0) ** self.m
        k = np.maximum(k ** (1 / self.m), 1e-4)
        r = np.sqrt((q * q).sum(-1)) + 1e-6
        return r * (1 - 1 / k)


def both(planes):
    """Adds the mirror image of every plane that leans sideways."""
    out = []
    for n, h in planes:
        out.append((n, h))
        if abs(n[0]) > 1e-6:
            out.append(((-n[0], n[1], n[2]), h))
    return out


def slots(d, u, v, x0, x1, y0, n, pitch, h, depth=.004):
    """A row of louvres."""
    if not fine():
        return np.float32(0)
    out = 0
    for i in range(n):
        s = poly(u, v, [(x0, y0 + i * pitch), (x1, y0 + i * pitch), (x1 - .003, y0 + i * pitch + h), (x0 + .003, y0 + i * pitch + h)], .001)
        out = out + depth * step(.0006, -.0012, s)
    return out


# ================================================================ helmet
HC = np.array([0, 1.790, -.006], np.float32)
SKULL = Gem(both([((1, .06, 0), .117), ((.86, .50, 0), .126), ((.42, .90, 0), .137), ((0, 1, .06), .138), ((0, .78, .62), .150), ((.52, .62, .58), .147),
                  ((0, .12, 1), .147), ((.70, .05, .72), .138), ((0, .70, -.70), .154), ((.55, .50, -.66), .146), ((0, .05, -1), .147),
                  ((.70, 0, -.70), .136), ((0, -.5, -.86), .150)]), 15)
JAW = Gem(both([((1, -.10, 0), .108), ((.80, -.15, .60), .117), ((0, -.10, 1), .160), ((.42, -.20, .9), .142), ((0, -1, .25), .136),
                ((.5, -.8, .4), .126), ((0, -.5, -.86), .120), ((1, 0, -.6), .108)]), 11)
# the opening, in (angle from straight ahead, height)
VISOR = mirror([(0, .036), (.62, .034), (1.10, .024), (1.36, .006), (1.33, -.016), (1.02, -.030), (.56, -.043), (.30, -.058), (0, -.060)])


def head(p):
    q = p - HC
    x, y, f = q[:, 0], q[:, 1], -q[:, 2]
    a = arc(x, f + .015)
    return q, x, y, f, a


@part("HelmetShell", "Head", (-.17, 1.64, -.20), (.17, 1.985, .20), 4000, local=False, density=1.5, res=.0014)
def helmet(p):
    q, x, y, f, a = head(p)
    s = Solids(len(p))
    g = np.stack([x, y, f], -1)
    d = SKULL(g)
    ax = np.abs(x)
    u = a * .135
    vis = poly(u, y, [(px * .135, py) for px, py in VISOR], .010)
    # crown: the skull down to the nape, open where the visor and jaw are
    low = np.where(f > .02, vis - .004, np.minimum(vis, 1))
    line_ = curve(f, (-.16, -.09, -.03, .02, .09, .17), (-.070, -.074, -.052, -.030, .030, .036))
    crown = cut(line_ - y, -(vis - .005), .004)
    keel = step(.026, .022, ax) * step(.125, .10, f) * step(-.150, -.11, f)
    lift = .0075 * keel * (y > .02)
    split = groove(ax - .058 - .10 * np.maximum(.10 - y, 0), .0013, .0022) * (y > .046) * (f < .125)
    split = split + groove(f + .046, .0013, .0022) * (ax > .026) * (y > -.05)
    side = poly(f, y, [(-.105, .020), (-.050, .036), (.040, .036), (.066, .060), (.020, .090), (-.070, .088)], .006)
    sunk = .0024 * step(.0008, -.0008, side) * (ax > .05)
    rear = poly(ax, y, [(.034, -.034), (.074, -.030), (.082, .010), (.066, .046), (.034, .056)], .005)
    sunk = sunk + (.0026 * step(.0008, -.0008, rear) + slots(d, ax, y, .044, .068, -.018, 5, .0105, .0050, .0040)) * (f < -.05)
    s.add(shell(d, -.010, .004 + lift - split - sunk, crown, .0030), OLIVE)
    s.paint((rear < 0) & (f < -.05) & (d > .000), OLIVE_DARK)
    s.paint((keel > .5) & (y > .02) & (np.abs(ax) < .0225), OLIVE_DARK)
    # brow: a heavy hood over the glass, notched in the middle
    brow = poly(u, y, mirror([(0, .044), (.030, .046), (.036, .040), (.084, .038), (.146, .029), (.176, .012), (.184, .034), (.150, .058), (.090, .074), (.034, .078), (.024, .068), (0, .068)]), .002)
    hood = .0165 - .0050 * sat((np.abs(u) - .10) / .08) + .004 * step(.060, .040, y)
    s.add(shell(d, -.006, hood, brow, .0032), OLIVE)
    lip = poly(u, y, mirror([(0, .032), (.085, .031), (.150, .021), (.186, .003), (.190, .014), (.150, .031), (.085, .041), (0, .043)]), .001)
    s.add(shell(d, -.012, .0125 - .004 * sat((np.abs(u) - .10) / .08), lip, .0018), GUNMETAL)
    # ear housings
    e = np.stack([ax - .121, y + .012, f + .006], -1)
    hub = np.hypot(e[:, 1], e[:, 2])
    s.add(cut(cut(hub - .040, np.abs(e[:, 0]) - .012, .003), -9 + 0 * hub, .001), GUNMETAL)
    six = np.maximum.reduce([np.abs(e[:, 1] * np.cos(k) + e[:, 2] * np.sin(k)) for k in (0, np.pi / 3, 2 * np.pi / 3)])
    s.add(cut(six - .0290, np.abs(e[:, 0] - .004) - .0135 + groove(hub - .019, .0010, .0018), .0024), OLIVE_DARK)
    s.add(cut(hub - .0125, np.abs(e[:, 0] - .006) - .0145, .0014), GUNMETAL)
    # nape: two lames that let him look up
    for i, (y0, y1, o) in enumerate(((-.052, -.092, .010), (-.082, -.128, .004))):
        back = cut(cut(y - y0, y1 - y, .002), np.maximum(f + .012 + .010 * i, -9), .003)
        s.add(shell(d, -.004 + o - .006, .004 + o - (.0 if i else .0), back, .0024), (OLIVE, OLIVE_DARK)[i])
    # sensor block on the left temple, lamp on the right
    c = to(g, (-.112, .056, .066), rot((0, 1, 0), 24) @ rot((0, 0, 1), -18))
    s.add(cbox(c, (.0150, .0130, .0330), .0050), GUNMETAL)
    s.add(cbox(c - np.array([0, .0135, -.002], np.float32), (.0095, .0035, .0220), .0020), OLIVE_DARK)
    lens = rod(c, (0, 0, .028), (0, 0, .0365), .0088, .0010)
    s.add(lens, GUNMETAL)
    s.add(rod(c, (0, 0, .028), (0, 0, .0372), .0060, .0010), CYAN)
    c = to(g, (.116, .040, .062), rot((0, 1, 0), -20))
    s.add(cbox(c, (.0095, .0075, .0260), .0030), GUNMETAL)
    if fine():
        s.d = s.d + slots(s.d, f, y, -.052, -.020, .046, 4, .0085, .0042, .003) * (ax > .07)
    for sx in (-1, 1):
        for bf, by in ((.020, .1005), (-.080, .100)):
            n = np.array([sx * .80, .62, 0])
            bolt(s, g, (sx * (.131 - by * .62) / .80 * .985, by, bf), n, .0040)
        bolt(s, g, (sx * .1365, -.012, -.006 + .0), (sx, 0, 0), .0050)
    return s.out()


@part("Visor", "Head", (-.15, 1.72, -.18), (.15, 1.86, .06), 900, local=False, density=1.1, res=.0014)
def visor(p):
    q, x, y, f, a = head(p)
    s = Solids(len(p))
    g = np.stack([x, y, f], -1)
    # one smooth curve, not the facets of the shell
    d = egg(g, (0, .004, .000), (.119, .190, .1500))
    vis = poly(a * .135, y, [(px * .135, py) for px, py in VISOR], .010)
    s.add(shell(d, -.008, -.0005, vis - .010, .002), GLASS)
    return s.out()


@part("HelmetJaw", "Head", (-.16, 1.64, -.22), (.16, 1.80, .10), 3000, local=False, density=1.5, res=.0013)
def jaw(p):
    q, x, y, f, a = head(p)
    s = Solids(len(p))
    g = np.stack([x, y + .030, f], -1)
    d = JAW(g)
    ax = np.abs(x)
    u = a * .135
    au = np.abs(u)
    # frame round the glass
    vis = poly(u, y, [(px * .135, py) for px, py in VISOR], .010)
    band = np.maximum(vis - .0105, -(vis - .0005))
    s.add(shell(SKULL(np.stack([x, y, f], -1)), -.012, .0030, cut(band, y - .020, .001), .0012), GUNMETAL)
    # cheek plates sweep from the ear to the chin
    cheek = poly(au, y, [(.030, -.071), (.060, -.056), (.108, -.041), (.150, -.028), (.196, -.030), (.200, -.068), (.176, -.096), (.120, -.112), (.062, -.124), (.036, -.112)], .004)
    step_ = pad(poly(au, y, [(.064, -.070), (.112, -.054), (.150, -.044), (.160, -.074), (.116, -.092), (.066, -.104)], .003), .0030)
    s.add(shell(d, -.006, .0060 + step_ - groove(au - .172, .0012, .002), cheek, .0030), OLIVE)
    # muzzle: a filter block between them
    muz = poly(u, y, mirror([(0, -.066), (.026, -.066), (.031, -.078), (.034, -.112), (.026, -.132), (0, -.134)]), .003)
    grille = 0
    if fine():
        grille = .0045 * step(.55, .80, .5 + .5 * np.cos((y + .083) * 2 * np.pi / .0092)) * step(.0215, .0195, ax) * step(.090 + .036, .034 + .088, -y) * step(.074, .077, -y)
    s.add(shell(d, -.008, .0115 - grille - .004 * step(.02, .034, ax), muz, .0030), GUNMETAL)
    # twin filter cans under the cheeks
    m = np.stack([ax, y, f], -1)
    n = np.array([.62, -.16, .77])
    n = n / np.linalg.norm(n)
    c = np.array([.062, -.098, .094])
    s.add(rod(m, c, c + n * .030, .0205, .0025), GUNMETAL)
    t = (m - c.astype(np.float32)) @ n.astype(np.float32)
    rad = np.linalg.norm(m - c.astype(np.float32) - t[:, None] * n.astype(np.float32), axis=1)
    knurl = .0010 * np.cos(np.arctan2(m[:, 1] - c[1], m[:, 0] - c[0]) * 18) if fine() else 0
    s.add(cut(rad - .0225 - knurl, np.abs(t - .0165) - .0055, .0012), OLIVE_DARK)
    if fine():
        s.d = np.where(t > .026, s.d + .003 * step(.0155, .0140, rad) * step(.4, .7, .5 + .5 * np.cos(rad * 2 * np.pi / .0048)), s.d)
    # under the chin
    s.add(shell(d, -.010, -.002, cut(y + .088, f * 0 - .01 - f, .002), .002), GUNMETAL)
    for sx in (-1, 1):
        bolt(s, g, (sx * .1155, -.026, .030), (sx, -.1, .25), .0038)
    return s.out()


# ================================================================ trunk
CUIRASS = Loft((0, 26, 55, 90, 122, 152, 180), [
    (1.180, .126, .140, .154, .164, .156, .144, .136),
    (1.250, .144, .158, .170, .176, .168, .154, .146),
    (1.340, .167, .183, .190, .190, .180, .166, .156),
    (1.425, .176, .194, .200, .197, .187, .172, .160),
    (1.500, .152, .174, .190, .195, .186, .170, .154),
    (1.565, .116, .138, .168, .185, .172, .148, .130),
], m=16)


def trunk(p):
    return p[:, 0], p[:, 1], -(p[:, 2] - .006)


def chest_top(x, y):
    """Relief of the breastplate over its hull."""
    ax = np.abs(x)
    pec = poly(ax, y, [(.026, 1.315), (.026, 1.500), (.060, 1.522), (.118, 1.522), (.142, 1.480), (.152, 1.400), (.128, 1.338), (.070, 1.306)], .008)
    h = .010 + pad(pec, .0075, .0030)
    h = h - .0050 * step(.022, .018, ax) * step(1.30, 1.31, y)
    return h, pec


@part("Breastplate", "Chest", (-.23, 1.20, -.25), (.23, 1.63, .06), 3700, local=False, density=1.15)
def breast(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = CUIRASS(x, y, f)
    out = poly(ax, y, [(-.05, 1.236), (.050, 1.240), (.110, 1.262), (.178, 1.300), (.215, 1.330), (.215, 1.395), (.172, 1.425), (.152, 1.470), (.146, 1.525), (.136, 1.556), (.092, 1.564), (.066, 1.546), (.030, 1.530), (-.05, 1.524)], .006)
    out = np.maximum(out, -.012 - f)
    h, pec = chest_top(x, y)
    h = h + rim(out, .010, .0028) * (pec > .002)
    lower = poly(ax, y, [(.030, 1.262), (.104, 1.282), (.168, 1.322), (.166, 1.348), (.126, 1.322), (.070, 1.290), (.030, 1.284)], .003)
    h = h - .0022 * step(.0008, -.0008, lower) - groove(pec - .0035, .0012, .0020)
    h = h - groove(y - 1.408 - .10 * (ax - .09), .0012, .0020) * (pec < -.002)
    s.add(shell(d, -.002, h, out, .0032), OLIVE)
    s.paint((lower < 0) & (d > .004), OLIVE_DARK)
    # sternum spine with its shield lights
    spine = poly(ax, y, [(-.02, 1.270), (.013, 1.274), (.016, 1.330), (.0125, 1.480), (.020, 1.505), (.020, 1.518), (-.02, 1.518)], .002)
    ridge = .0125 - groove((y - 1.29) % .036 - .018, .0011, .0022) * (y > 1.33) * (y < 1.49)
    s.add(shell(d, .000, ridge, spine, .0020), GUNMETAL)
    lamp = np.minimum(poly(x, y, [(-.0040, 1.294), (.0040, 1.294), (.0040, 1.322), (-.0040, 1.322)], .0015), 9)
    s.d = np.where(lamp < .0015, np.maximum(s.d, np.minimum(d - .0095, -(lamp - .0015))), s.d)
    s.add(shell(d, .004, .0100, lamp, .0005), CYAN)
    # collar bones: gunmetal hinge blocks where the shoulder straps meet the plate
    c = np.stack([ax - .112, y - 1.572, f - .088], -1)
    c = to(c, (0, 0, 0), rot((1, 0, 0), -38))
    s.add(cbox(c, (.022, .020, .0085), .0035), GUNMETAL)
    # vents low on the flanks
    if fine():
        s.d = s.d + slots(s.d, ax, y - .55 * (ax - .15), .150, .182, 1.336, 3, .0105, .0052, .0045)
    for sx in (-1, 1):
        for bx, by in ((.128, 1.500), (.040, 1.500), (.044, 1.324), (.136, 1.374)):
            bf = _surface(sx * bx, by, float(chest_top(np.array([bx]), np.array([by]))[0][0]))
            bolt(s, np.stack([x, y, f], -1), bf[0], bf[1], .0042)
    return s.out()


def _surface(x, y, h, hull=None):
    """Point and normal on a hull at (x, y), h above it."""
    hull = hull or CUIRASS
    f = np.linspace(.02, .30, 1200)
    d = hull(np.full(1200, x), np.full(1200, y), f) - h
    k = int(np.argmin(np.abs(d)))
    e = 2e-3
    g = [float(hull(np.array([x + a]), np.array([y + b]), np.array([f[k] + c]))[0] - hull(np.array([x - a]), np.array([y - b]), np.array([f[k] - c]))[0])
         for a, b, c in ((e, 0, 0), (0, e, 0), (0, 0, e))]
    return (x, y, float(f[k])), g


@part("Backplate", "Chest", (-.23, 1.18, .0), (.23, 1.63, .22), 1300, local=False)
def backplate(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = CUIRASS(x, y, f)
    out = poly(ax, y, [(-.05, 1.205), (.080, 1.212), (.150, 1.262), (.215, 1.320), (.215, 1.392), (.180, 1.420), (.158, 1.470), (.150, 1.530), (.138, 1.582), (.080, 1.600), (-.05, 1.596)], .006)
    out = np.maximum(out, f + .020)
    h = .010 + rim(out, .010, .0028) - groove(y - 1.300 - .2 * ax, .0012, .002) - groove(ax - .060, .0012, .002) * (y < 1.3)
    s.add(shell(d, -.002, h, out, .0032), OLIVE)
    return s.out()


BELLY = Loft((0, 30, 60, 90, 125, 155, 180), [
    (1.040, .128, .142, .160, .170, .158, .142, .136),
    (1.120, .122, .136, .150, .157, .146, .132, .124),
    (1.200, .126, .140, .154, .162, .152, .138, .130),
    (1.260, .134, .148, .162, .169, .160, .146, .138),
], m=14)


def _lame(i, y0, y1, bone, o):
    @part(f"Lame{i}", bone, (-.20, y0 - .02, -.20), (.20, y1 + .02, .16), 620, local=False)
    def lame(p):
        x, y, f = trunk(p)
        s = Solids(len(p))
        d = BELLY(x, y, f)
        a = np.abs(arc(x, f))
        sag = .012 * np.cos(np.clip(a, 0, 1.6)) + .010 * step(1.2, 1.9, a)
        out = cut(y - y1 + sag, y0 - sag - y, .003)
        out = out if i > 1 else np.maximum(out, a * .15 - .36)
        h = .0085 + o + rim(out, .0055, .0020) - groove(a - .62, .009, .002)
        s.add(shell(d, .0015 + o, h, out, .0026), OLIVE_DARK if i == 1 else OLIVE)
        for sx in (-1, 1):
            pt, n = _surface(sx * .118, (y0 + y1) / 2 - .004, .0085 + o, BELLY)
            bolt(s, np.stack([x, y, f], -1), pt, n, .0036)
        return s.out()


_lame(1, 1.190, 1.252, "Spine", .0000)
_lame(2, 1.136, 1.202, "Spine", .0030)
_lame(3, 1.086, 1.148, "Hips", .0004)

NECK = Loft((0, 45, 90, 135, 180), [
    (1.530, .118, .126, .134, .120, .108),
    (1.580, .106, .112, .116, .108, .100),
    (1.655, .112, .114, .114, .116, .116),
], m=14)


@part("Gorget", "Chest", (-.17, 1.51, -.17), (.17, 1.68, .19), 1700, local=False, density=1.2)
def gorget(p):
    x, y, f = p[:, 0], p[:, 1], -(p[:, 2] - .022)
    ax = np.abs(x)
    s = Solids(len(p))
    d = NECK(x, y, f)
    a = np.abs(arc(x, f))
    top = 1.622 + .032 * step(.9, 2.4, a) - .010 * step(.5, 0, a)
    ring = cut(y - top, 1.528 - y, .003)
    h = .009 + rim(ring, .009, .0030) - groove(a - 1.18, .012, .0022)
    s.add(shell(d, .0, h, ring, .0030), OLIVE)
    band = cut(np.abs(y - 1.562 - .012 * step(.9, 2.4, a)) - .0085, a - 1.05, .002)
    s.add(shell(d, .004, .0145, band, .0020), GUNMETAL)
    c = np.stack([ax - .0, y - 1.566, f - .121], -1)
    s.add(cbox(c, (.017, .013, .007), .0030), GUNMETAL)
    inner = cut(y - top + .010, 1.530 - y, .002)
    s.add(shell(d, -.010, .001, inner, .002), RUBBER)
    return s.out()


# ---------------------------------------------------------------- rig worn over the plates
@part("Straps", "Chest", (-.23, 1.22, -.26), (.23, 1.66, .23), 1500, local=False, gear="rig")
def straps(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = CUIRASS(x, y, f)
    h, _ = chest_top(x, y)
    front = np.where(f > 0, h, .012)
    mid = .096 + .018 * step(1.34, 1.24, y) + .006 * step(1.45, 1.58, y)
    out = np.abs(ax - mid) - .0205
    edge = groove(np.abs(ax - mid) - .0165, .0007, .0008) + (.0005 * np.cos((ax - mid) * 2 * np.pi / .0052) if fine() else 0)
    lay = cut(out, np.where(f > 0, 1.232, 1.330) - y, .001)
    s.add(cut(cut(d - front - .0040 + edge, front - .002 - d, .0008), np.maximum(lay, y - 1.566), .0012), WEBBING)
    # over the shoulder: padded yoke
    yoke, t = cable(np.stack([(ax - .118) / 2.6, y, -f], -1), [(-.004, 1.548, -.138), (-.003, 1.590, -.094), (0, 1.608, -.045), (.001, 1.612, .010), (0, 1.602, .065), (-.002, 1.565, .120)], .0)
    s.add(yoke - .0100 + groove((t - .02) % .045 - .0225, .0012, .0016) + groove(np.abs(ax - .118) - .019, .0007, .0009), CANVAS)
    # buckles
    for by in (1.452, 1.268):
        (bx, _, bf), n = _surface(.096 + (.018 if by < 1.3 else 0), by, float(chest_top(np.array([.096]), np.array([by]))[0][0]) + .003)
        c = to(np.stack([ax, y, f], -1), (bx, by, bf), frame((0, 1, 0), n))
        b = cbox(c, (.0255, .0135, .0050), .0022)
        s.add(np.maximum(b, -box(c - np.array([0, 0, .004], np.float32), (.0165, .0050, .006), .001)), GUNMETAL)
    return s.out()


def pouch(c, half, flap=.38, lid=CANVAS):
    """Canvas pouch, bulged by what is in it: flap, strap and snap. c: x across, y up, z out."""
    x, y, z = c.T
    hx, hy, hz = half
    bulge = .0035 * (1 - sat(np.abs(x) / hx) ** 2) * (1 - sat(np.abs(y) / hy) ** 2)
    body = box(c, (hx, hy, hz), .007) - bulge
    if fine():
        body = body - .0010 * (fbm(c, 38, 3, 5) - .5) - .0007 * np.cos(y * 190 + 5 * noise(c, 30, 3)) * step(.6, 1, np.abs(x) / hx)
    f0 = hy - 2 * hy * flap
    over = box(c - np.array([0, (hy + f0) / 2 + .001, .0016], np.float32), (hx + .0018, (hy - f0) / 2 + .002, hz + .0022), .006) - bulge
    over = over + groove(np.abs(y - f0 - .0045), .0006, .0009) * (z > 0)
    tab = box(c - np.array([0, f0 + .004, hz + .0052], np.float32), (.0095, .017, .0030), .0015)
    snap = rod(c, (0, f0 - .005, hz + .004), (0, f0 - .005, hz + .0095), .0052, .0015)
    return body, over, tab, snap


def put(s, c, half, flap=.38, finish=CANVAS):
    body, over, tab, snap = pouch(c, half, flap)
    s.add(body, finish).add(over, finish).add(tab, WEBBING).add(snap, BOLT)


@part("Pouches", "Spine", (-.24, 1.09, -.29), (.24, 1.27, -.02), 2700, local=False, gear="rig")
def pouches(p):
    x, y, f = trunk(p)
    s = Solids(len(p))
    d = BELLY(x, y, f)
    q = np.stack([x, y, f], -1)
    # the belt that carries them
    a = np.abs(arc(x, f))
    lay = cut(np.abs(y - 1.158) - .020, a * .15 - .270, .001)
    s.add(cut(cut(d - .0165, .010 - d, .001), lay, .0012), WEBBING)
    for px, w, h in ((-.080, .0345, .0560), (0, .0345, .0560), (.080, .0345, .0560)):
        (_, _, bf), n = _surface(px, 1.165, .014, BELLY)
        c = to(q, (px, 1.166, bf + .0215), frame((0, 1, 0), (n[0], 0, n[2])))
        put(s, c, (w, h, .0190))
        # the magazine's floor plate shows over the flap of the outer two
        if px:
            s.add(cbox(c - np.array([0, h + .006, -.002], np.float32), (.022, .010, .0095), .003), GUNMETAL)
    # radio on his left, field dressing on his right
    (bx, _, bf), n = _surface(-.142, 1.17, .014, BELLY)
    c = to(q, (bx, 1.172, bf), frame((0, 1, 0), (n[0], 0, n[2]))) - np.array([0, 0, .017], np.float32)
    s.add(cbox(c, (.0260, .0520, .0170), .0050), GUNMETAL)
    s.add(cbox(c - np.array([0, .004, .015], np.float32), (.0190, .0300, .0040), .0015) + slots(d, c[:, 0], c[:, 1], -.013, .013, -.020, 5, .0070, .0036, .003), OLIVE_DARK)
    s.add(rod(c, (-.012, .050, -.002), (-.012, .066, -.002), .0062, .0015), GUNMETAL)
    s.add(rod(c, (.010, .050, .001), (.010, .058, .001), .0078, .0015), RUBBER)
    (bx, _, bf), n = _surface(.144, 1.165, .014, BELLY)
    c = to(q, (bx, 1.160, bf), frame((0, 1, 0), (n[0], 0, n[2]))) - np.array([0, 0, .019], np.float32)
    put(s, c, (.0290, .0440, .0180), .45)
    return s.out()


PELVIS = Loft((0, 35, 65, 90, 120, 150, 180), [
    (0.840, .112, .140, .172, .186, .176, .150, .136),
    (0.960, .124, .150, .176, .188, .178, .160, .152),
    (1.040, .126, .144, .166, .177, .164, .148, .142),
    (1.110, .122, .136, .152, .160, .149, .134, .128),
], m=14)


@part("Belt", "Hips", (-.24, .98, -.24), (.24, 1.12, .24), 2400, local=False, gear="rig")
def belt(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = PELVIS(x, y, f)
    a = np.abs(arc(x, f))
    q = np.stack([x, y, f], -1)
    lay = np.abs(y - 1.056) - .0235
    s.add(cut(cut(d - .0085 + groove(np.abs(y - 1.056) - .0185, .0008, .0010), .001 - d, .001), lay, .0016), WEBBING)
    (_, _, bf), n = _surface(0, 1.056, .010, PELVIS)
    c = q - np.array([0, 1.056, bf], np.float32)
    s.add(cbox(c, (.034, .0290, .0085), .0050) + groove(np.abs(c[:, 0]) - .012, .0011, .0022), GUNMETAL)
    s.add(cbox(c - np.array([0, 0, .0075], np.float32), (.0085, .0190, .0040), .0018), OLIVE_DARK)
    for ang, w, h, t, flap in ((62, .030, .040, .0200, .42), (-60, .026, .036, .0180, .5), (128, .042, .052, .0270, .36), (-126, .036, .046, .0240, .4)):
        r = np.radians(ang)
        n = np.array([np.sin(r), 0, np.cos(r)])
        ts = np.linspace(.1, .3, 800)
        k = ts[int(np.argmin(np.abs(PELVIS(ts * n[0], np.full(800, 1.05), ts * n[2]) - .008)))]
        c = to(q, n * (k + t) + np.array([0, 1.046, 0]), frame((0, 1, 0), n))
        put(s, c, (w, h, t), flap)
    # canister on the left hip
    r = np.radians(-92)
    c = np.array([np.sin(r) * .205, 0, np.cos(r) * .205])
    s.add(rod(q, c + (0, 1.012, 0), c + (0, 1.092, 0), .0215, .004), OLIVE_DARK)
    s.add(rod(q, c + (0, 1.090, 0), c + (0, 1.106, 0), .0120, .002), GUNMETAL)
    s.add(rod(q, c + (0, 1.040, 0), c + (0, 1.052, 0), .0232, .0012), GUNMETAL)
    return s.out()


@part("GroinPlate", "Hips", (-.12, .83, -.20), (.12, 1.05, -.04), 800, local=False)
def groin(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = PELVIS(x, np.maximum(y, .93), f + .55 * np.maximum(.93 - y, 0))
    out = poly(ax, y, [(-.04, 1.034), (.074, 1.034), (.078, 1.004), (.050, .925), (.034, .868), (.016, .852), (-.04, .852)], .005)
    in_ = poly(ax, y, [(-.04, 1.016), (.052, 1.016), (.052, 1.000), (.030, .934), (.018, .884), (-.04, .884)], .003)
    s.add(shell(d, .001, .0105 + pad(in_, .0040) + rim(out, .006, .0020), out, .0028), OLIVE)
    s.add(shell(d, .010, .0170, poly(ax, y, [(-.02, .990), (.010, .990), (.007, .906), (-.02, .906)], .002), .0015), GUNMETAL)
    return s.out()


@part("SeatPlate", "Hips", (-.17, .87, .04), (.17, 1.05, .22), 800, local=False)
def seat(p):
    x, y, f = trunk(p)
    ax = np.abs(x)
    s = Solids(len(p))
    d = PELVIS(x, y, f)
    out = poly(ax, y, [(.008, 1.034), (.108, 1.034), (.128, .985), (.112, .915), (.060, .888), (.012, .902)], .008)
    out = np.maximum(out, f + .02)
    s.add(shell(d, .001, .0105 + rim(out, .008, .0024) - groove(y - .965 - .15 * ax, .0012, .002), out, .0028), OLIVE_DARK)
    return s.out()


@part("HipPlate.R", "Hips", (.13, .83, -.14), (.27, 1.05, .15), 1000, local=False)
def hip_r(p):
    return hip(p, 1)


@part("HipPlate.L", "Hips", (-.27, .83, -.14), (-.13, 1.05, .15), 1000, local=False)
def hip_l(p):
    return hip(p, -1)


def hip(p, sx):
    """Skirt plate hung from the belt over the hip joint, clear of the thigh."""
    x, y, f = trunk(p)
    x = x * sx
    s = Solids(len(p))
    d = PELVIS(x, y, f) - .010 - .10 * np.maximum(1.0 - y, 0)
    a = arc(x, f)
    u = (a - np.pi / 2) * .185
    out = poly(u, y, [(-.062, 1.030), (.066, 1.030), (.084, .985), (.066, .892), (.020, .862), (-.040, .872), (-.074, .930), (-.078, .990)], .006)
    out = np.maximum(out, .05 - x)
    in_ = poly(u, y, [(-.044, 1.004), (.048, 1.004), (.060, .975), (.046, .908), (.014, .884), (-.030, .892), (-.054, .938)], .004)
    s.add(shell(d, .001, .0110 + pad(in_, .0045) - groove(y - .948, .0012, .0022) * (in_ < -.002), out, .0030), OLIVE)
    for bu in (-.040, .044):
        an = bu / .185 + np.pi / 2
        n = np.array([np.sin(an), 0, np.cos(an)])
        ts = np.linspace(.12, .3, 900)
        k = ts[int(np.argmin(np.abs(PELVIS(ts * n[0], np.full(900, 1.016), ts * n[2]) - .010 - .011)))]
        bolt(s, np.stack([x, y, f], -1), n * k + np.array([0, 1.016, 0]), n, .0042)
    return s.out()


# ================================================================ backpack
@part("Pack", "Chest", (-.24, 1.12, .13), (.24, 1.80, .39), 4300, local=False, gear="pack")
def pack(p):
    x, y = p[:, 0], p[:, 1]
    b = p[:, 2] - .160                      # distance behind the back plate
    ax = np.abs(x)
    s = Solids(len(p))
    # frame
    s.add(cbox(np.stack([x, y - 1.425, b - .018], -1), (.128, .160, .020), .010), GUNMETAL)
    # main housing: wedge that is deepest at the shoulders
    out = poly(ax, y, [(-.05, 1.300), (.100, 1.300), (.132, 1.330), (.132, 1.540), (.104, 1.592), (-.05, 1.592)], .004)
    deep = .108 + .034 * step(1.32, 1.50, y) - .20 * np.maximum(y - 1.548, 0) - .25 * np.maximum(ax - .095, 0)
    lid = poly(ax, y, [(.022, 1.345), (.088, 1.345), (.104, 1.362), (.104, 1.470), (.088, 1.488), (.022, 1.488)], .004)
    top = poly(ax, y, [(-.03, 1.506), (.094, 1.506), (.100, 1.516), (.086, 1.572), (-.03, 1.572)], .004)
    h = deep + pad(lid, .0060) - .0035 * step(.0008, -.0008, top) - groove(np.abs(ax - .1165), .0012, .0022)
    louv = slots(p, x, y, -.0135, .0135, 1.352, 11, .0118, .0060, .006)
    s.add(cut(cut(b - h + louv, .03 - b, .003), out, .0050), OLIVE)
    s.paint((top < 0) & (b > .09), OLIVE_DARK)
    s.paint((ax < .0165) & (y > 1.345) & (y < 1.485) & (b > .09), GUNMETAL)
    # shield lights: two slots on the top panel
    for sx in (-1, 1):
        lamp = poly(x, y, [(sx * .040, 1.536), (sx * .070, 1.536), (sx * .068, 1.545), (sx * .040, 1.545)][::sx], .0015)
        well = shell(b, .10, .20, lamp - .002, .0005)
        s.d = np.where(lamp < .002, np.maximum(s.d, -np.maximum(well, h - .008 - b)), s.d)
        s.add(np.maximum(shell(b, .05, .30, lamp, .0005), b - h + .0040), CYAN)
    # power cells either side, in cradles
    c = np.array([.158, 0, .218], np.float32)
    m = np.stack([ax, y, p[:, 2]], -1)
    s.add(rod(m, c + (0, 1.330, 0), c + (0, 1.535, 0), .0330, .008), OLIVE_DARK)
    s.add(rod(m, c + (0, 1.528, 0), c + (0, 1.560, 0), .0200, .004), GUNMETAL)
    s.add(rod(m, c + (0, 1.312, 0), c + (0, 1.340, 0), .0230, .004), GUNMETAL)
    for yy in (1.372, 1.492):
        s.add(rod(m, c + (0, yy - .009, 0), c + (0, yy + .009, 0), .0362, .0018), GUNMETAL)
        s.add(cbox(m - c - np.array([-.028, yy, -.006], np.float32), (.022, .009, .014), .003), GUNMETAL)
    # hoses from the cells to the frame
    d, t = cable(m, [(.158, 1.556, .218), (.156, 1.590, .214), (.128, 1.604, .200), (.100, 1.585, .186)], .0085)
    s.add(d - (.0009 * np.cos(t * 2 * np.pi / .0055) if fine() else 0), RUBBER)
    # bedroll strapped underneath
    roll = np.stack([x, y - 1.226, p[:, 2] - .228], -1)
    r = np.hypot(roll[:, 1], roll[:, 2])
    ang = np.arctan2(roll[:, 1], roll[:, 2])
    wob = .0030 * (noise(np.stack([x * 1.0, np.cos(ang) * .06, np.sin(ang) * .06], -1), 26, 9) - .5)
    pinch = .0055 * (bump(ax, .092, .022))
    body = cut(r - .0600 - wob + pinch, ax - .168 + .0035 * np.cos(ang * 3), .012)
    if fine():
        spiral = r - (.012 + .0085 * ((ang / (2 * np.pi)) % 1))
        body = body + .0022 * step(.0016, .0006, np.abs((spiral + .0042) % .0085 - .0042)) * (ax > .155)
        body = body - .0009 * np.cos(x * 210 + 7 * noise(p, 22, 4)) * step(.045, .02, np.abs(ax - .092))
        body = body + groove(ang - 1.1, .02, .0018) * (ax < .16)
    s.add(body, CANVAS)
    for sx in (.092,):
        s.add(cut(cut(r - .0585, .050 - r, .0005), np.abs(ax - sx) - .0115, .0010), WEBBING)
        s.add(cbox(np.stack([ax - sx, y - 1.244, p[:, 2] - .2835], -1), (.0145, .0110, .0045), .002), GUNMETAL)
        s.add(box(np.stack([ax - sx, y - 1.290, p[:, 2] - .205], -1), (.0115, .022, .004), .001), WEBBING)
    # antenna: short whip in a rubber boot
    e = p - np.array([-.098, 1.590, .205], np.float32)
    s.add(cbox(e, (.0170, .0140, .0170), .0050), GUNMETAL)
    s.add(cone(e, (0, .012, 0), (-.004, .050, .002), .0100, .0062), RUBBER)
    s.add(rod(e, (-.004, .045, .002), (-.014, .176, .010), .0030, .0008), GUNMETAL)
    s.add(rod(e, (-.0135, .168, .0095), (-.0148, .190, .0110), .0052, .0018), RUBBER)
    for sx in (-1, 1):
        for bx, by in ((.096, 1.354), (.096, 1.478), (.030, 1.354), (.030, 1.478)):
            bolt(s, np.stack([x, y, b], -1), (sx * bx, by, .108 + .034 * float(step(1.32, 1.50, by)) + .0055), (0, 0, 1), .0040)
    return s.out()


# ================================================================ arms, in the bones' own frames
PAULDRON = Gem([((0, 0, 1), .108), ((0, -.55, .83), .109), ((0, -1, .24), .097), ((.70, -.10, .70), .107), ((-.70, -.10, .70), .107),
                ((.70, -.55, .42), .106), ((-.70, -.55, .42), .106), ((1, 0, 0), .104), ((-1, 0, 0), .104), ((0, .5, 1), .114), ((0, 1, 0), .30)], 13)


@part("Pauldron", "UpperArm.R", (-.14, -.140, -.05), (.14, .145, .145), 1700, pair=True, density=1.25)
def pauldron(q):
    x, y, z = q.T
    s = Solids(len(q))
    d = PAULDRON(q)
    u, v = globe(q, .108)
    out = poly(u, v, [(-.120, -.052), (-.086, -.108), (-.034, -.138), (.034, -.138), (.086, -.108), (.122, -.052), (.124, .040), (.086, .092), (.036, .106), (-.036, .106), (-.086, .092), (-.122, .040)], .010)
    crest = poly(u, v, [(-.040, -.104), (.040, -.104), (.058, -.050), (.056, .026), (.038, .066), (-.038, .066), (-.056, .026), (-.058, -.050)], .006)
    h = .004 + rim(out, .0110, .0036) + pad(crest, .0055, .0030) - groove(crest - .004, .0012, .002)
    h = h - groove(v - .036 + .2 * np.abs(u), .0012, .0022) * (crest < -.002)
    side = poly(np.abs(u), v, [(.070, -.050), (.096, -.040), (.100, .026), (.074, .056), (.068, .020)], .003)
    h = h - .0024 * step(.0008, -.0008, side)
    s.add(shell(d, -.007, h, out, .0032), OLIVE)
    s.paint((side < 0) & (d > -.002), OLIVE_DARK)
    # hinge to the lames
    for sx in (-1, 1):
        c = to(q, (sx * .066, .070, .076), rot((0, 1, 0), sx * 42))
        s.add(cbox(c, (.0095, .0220, .0070), .0028), GUNMETAL)
        bolt(s, c, (0, -.010, .0068), (0, 0, 1), .0036)
        bolt(s, q, (sx * .024, -.074, .0935), (0, -.62, .8), .0036)
    return s.out()


TRAP = Loft((0, 40, 90, 140, 180), [(-.02, .046, .050, .056, .052, .046), (.19, .058, .062, .066, .062, .058)], m=9)


@part("ShoulderRoot", "Clavicle.R", (-.10, .05, -.02), (.10, .185, .10), 520, pair=True)
def root(q):
    """Fills the notch between the gorget and the pauldron, and slides under both."""
    x, y, z = q.T
    s = Solids(len(q))
    d = TRAP(x, y, z)
    u = np.arctan2(x, z) * .058
    out = poly(u, y, [(-.080, .080), (-.060, .066), (.060, .066), (.080, .080), (.086, .150), (.050, .168), (-.050, .168), (-.086, .150)], .006)
    s.add(shell(d, .0, .0080 + rim(out, .007, .0020), out, .0028), OLIVE_DARK)
    return s.out()


def _arm_lame(i, y0, y1, r):
    @part(f"ArmLame{i}", "UpperArm.R", (-.12, y0 - .03, -.06), (.12, y1 + .03, .13), 460, pair=True)
    def lame(q):
        x, y, z = q.T
        s = Solids(len(q))
        hull = Loft((0, 45, 90, 135, 180), [(y0, r, r * 1.02, r * .98, r, r), (y1, r * .94, r * .95, r * .92, r, r)], m=11)
        d = hull(x, y, z)
        phi = np.arctan2(x, z)
        sag = .010 * np.cos(phi * 1.2)
        out = cut(cut(y - y1 - sag, y0 + sag - y, .003), np.abs(phi) * r - r * 1.62, .004)
        s.add(shell(d, .0, .0075 + rim(out, .0060, .0022), out, .0026), (OLIVE_DARK, OLIVE)[i - 1])
        return s.out()


_arm_lame(1, .092, .146, .0800)
_arm_lame(2, .136, .196, .0745)

COP = Gem([((1, 0, 0), .067), ((.70, 0, .70), .068), ((.70, 0, -.70), .064), ((0, 0, 1), .062), ((0, 0, -1), .058), ((.7, .7, 0), .078),
           ((.7, -.7, 0), .074), ((0, 1, 0), .13), ((0, -1, 0), .12), ((-1, 0, 0), .06)], 10)


@part("ElbowCop", "Forearm.R", (-.08, -.085, -.085), (.095, .095, .09), 900, pair=True)
def elbow(q):
    x, y, z = q.T
    s = Solids(len(q))
    d = COP(q)
    u, v = globe(np.stack([z - .012, y, x], -1), .066)
    out = poly(u, v, [(-.080, -.018), (-.056, -.058), (.046, -.062), (.084, -.030), (.096, .020), (.074, .056), (-.056, .056), (-.090, .022)], .007)
    boss = poly(u, v, [(-.026, -.026), (.030, -.026), (.036, .004), (.020, .034), (-.016, .034), (-.032, .004)], .004)
    s.add(shell(d, .0, .0085 + pad(boss, .0055, .003) + rim(out, .007, .0022), out, .0030), OLIVE)
    s.add(cut(np.hypot(x - .010, y) - .0165, np.abs(z - .066) - .0085, .002), GUNMETAL)
    bolt(s, q, (.010, 0, .0742), (0, 0, 1), .0055)
    return s.out()


BRACER = Loft((0, 35, 65, 90, 115, 145, 180), [
    (.050, .061, .064, .067, .067, .064, .060, .057),
    (.100, .067, .071, .074, .072, .067, .062, .059),
    (.180, .061, .065, .068, .066, .061, .056, .052),
    (.262, .044, .047, .050, .048, .044, .040, .038),
], m=15)


def bracer(q, side):
    x, y, z = q.T
    s = Solids(len(q))
    d = BRACER(x, y, z)
    phi = np.arctan2(x, z)
    ap = np.abs(phi)
    u = phi * .063
    v = np.abs(u)
    # outer half-shell
    out = poly(v, y, [(-.02, .046), (.050, .046), (.094, .066), (.104, .110), (.100, .180), (.082, .218), (.040, .231), (-.02, .231)], .005)
    top = poly(v, y, [(-.02, .078), (.024, .078), (.040, .100), (.038, .186), (.026, .206), (-.02, .206)], .003)
    flank = poly(v, y, [(.052, .096), (.084, .106), (.086, .168), (.070, .196), (.052, .190)], .003)
    h = .0095 + pad(top, .0055, .0022) - .0024 * step(.0008, -.0008, flank) + rim(out, .0065, .0020) * (top > 0)
    s.add(shell(d, .0010, h, out, .0030), OLIVE)
    s.paint((flank < 0) & (d > .004), OLIVE_DARK)
    s.add(shell(d, .008, .0185 - groove((y - .1) % .017 - .0085, .001, .0018), poly(u, y, [(-.0075, .092), (.0075, .092), (.0060, .150), (-.0060, .150)], .0015), .0015), GUNMETAL)
    # shield capacitor: a slot in a gunmetal bezel over the wrist
    bez = poly(u, y, [(-.0130, .158), (.0130, .158), (.0110, .200), (-.0110, .200)], .002)
    s.add(shell(d, .008, .0180, bez, .0018), GUNMETAL)
    slot = poly(u, y, [(-.0035, .164), (.0035, .164), (.0035, .194), (-.0035, .194)], .0012)
    s.d = np.where(slot < .0014, np.maximum(s.d, np.minimum(-(slot - .0014), d - .0145)), s.d)
    s.add(shell(d, .010, .0150, slot, .0004), CYAN)
    # inner cradle
    inner = cut(poly(np.abs(np.arctan2(x, -z)) * .054, y, [(-.02, .062), (.040, .062), (.054, .084), (.052, .190), (.036, .226), (-.02, .226)], .004), z + .006, .002)
    cr = .0075 - groove((y - .08) % .024 - .012, .0040, .0022) * (np.abs(x) < .030)
    s.add(shell(d, .0005, cr, inner, .0024), GUNMETAL)
    # wrist ring
    cuff = np.abs(y - .249 - .006 * np.cos(phi)) - .0145
    s.add(shell(d, -.004, .0085 - groove(y - .249, .0014, .002), cuff, .0024), GUNMETAL)
    s.add(shell(d, -.012, .0010, np.abs(y - .258 - .006 * np.cos(phi)) - .0145, .002), RUBBER)
    for sx in (-1, 1):
        for by in (.078, .206):
            r0 = {.078: .0715, .206: .0600}[by]
            a = sx * 1.02
            bolt(s, q, (np.sin(a) * (r0 + .0105), by, np.cos(a) * (r0 + .0105)), (np.sin(a), 0, np.cos(a)), .0036)
    return s.out()


@part("Bracer", "Forearm.R", (-.11, .03, -.09), (.11, .28, .11), 1900, pair=True, density=1.2)
def bracers(q):
    return bracer(q, 1)


# ================================================================ legs
CUISSE = Loft((-180, -140, -100, -60, -25, 0, 30, 65, 100, 140), [
    (.040, .088, .090, .092, .096, .100, .102, .104, .104, .102, .094),
    (.150, .088, .090, .090, .096, .104, .108, .108, .104, .100, .092),
    (.280, .078, .080, .080, .086, .093, .097, .096, .092, .088, .082),
    (.390, .066, .068, .070, .074, .080, .083, .082, .078, .074, .070),
], m=13, sym=False)


@part("Cuisse", "Thigh.R", (-.12, .03, -.12), (.14, .42, .14), 1700, pair=True)
def cuisse(q):
    x, y, z = q.T
    s = Solids(len(q))
    d = CUISSE(x, y, z)
    phi = np.arctan2(x, z)
    u = phi * .092
    out = poly(u, y, [(-.070, .108), (-.020, .082), (.060, .066), (.150, .096), (.196, .140), (.190, .260), (.160, .330), (.090, .352), (.050, .386), (-.030, .386), (-.066, .350), (-.082, .240)], .008)
    front = poly(u, y, [(-.044, .128), (-.012, .110), (.050, .104), (.062, .150), (.052, .300), (.030, .352), (-.020, .352), (-.046, .310), (-.056, .220)], .006)
    side = poly(u, y, [(.082, .118), (.146, .124), (.172, .156), (.168, .250), (.144, .304), (.092, .318), (.080, .240)], .006)
    h = .0095 + pad(front, .0060, .0025) - .0024 * step(.0008, -.0008, side) + rim(out, .008, .0024) * (front > .003)
    h = h - groove(y - .232 - .15 * np.abs(u), .0012, .002) * (front < -.002)
    s.add(shell(d, .0010, h, out, .0032), OLIVE)
    s.paint((side < 0) & (d > .004), OLIVE_DARK)
    if fine():
        s.d = s.d + slots(s.d, u, y, .108, .148, .190, 4, .0115, .0055, .0040)
    # retaining straps round the back
    for by, tilt in ((.170, .05), (.300, -.03)):
        lay = np.abs(y - by - tilt * x) - .0155
        band = np.maximum(cut(cut(d - .0050 + .0004 * (np.cos(y * 1200) if fine() else 0), -.004 - d, .0008), lay, .0012), -(out + .004))
        s.add(band, WEBBING)
        c = to(q, (np.sin(2.35) * .099, by, np.cos(2.35) * .099 + .006), frame((0, 1, 0), (np.sin(2.35), 0, np.cos(2.35))))
        s.add(cbox(c, (.0170, .0190, .0050), .0022), GUNMETAL)
    for bu, by in ((-.058, .150), (.180, .150), (.176, .272), (-.066, .262)):
        a = bu / .092
        ts = np.linspace(.05, .15, 800)
        k = ts[int(np.argmin(np.abs(CUISSE(ts * np.sin(a), np.full(800, by), ts * np.cos(a)) - .0095)))]
        bolt(s, q, (np.sin(a) * k, by, np.cos(a) * k), (np.sin(a), 0, np.cos(a)), .0040)
    return s.out()


@part("Holster", "Thigh.R", (.085, .03, -.075), (.185, .33, .085), 1700, local=True, gear="sidearm")
def holster(q):
    c = to(q, (.1165, .190, .004), rot((0, 0, 1), 7))
    x, y, z = c.T
    s = Solids(len(q))
    plate = poly(z, y, [(-.044, -.085), (.044, -.085), (.050, -.060), (.050, .050), (.036, .096), (-.030, .096), (-.050, .060), (-.050, -.060)], .008)
    s.add(cut(np.abs(x + .004) - .0050, plate, .0024), RUBBER)
    # open-top holster body, sidearm grip standing out of it
    body = poly(z, y, [(-.026, -.050), (.036, -.062), (.040, -.020), (.026, .000), (.020, .108), (-.020, .108), (-.028, .020)], .005)
    s.add(cut(np.abs(x - .017) - .0175 + groove(body + .006, .0009, .0012), body, .0045), OLIVE_DARK)
    grip = poly(z + .10 * (y + .08), y, [(-.020, -.128), (.016, -.134), (.018, -.040), (-.018, -.040)], .004)
    s.add(cut(np.abs(x - .017) - .0120, grip, .0040), RUBBER)
    slide = poly(z, y, [(-.014, -.078), (.040, -.090), (.040, -.045), (-.014, -.040)], .003)
    s.add(cut(np.abs(x - .017) - .0125, slide, .0025), GUNMETAL)
    s.add(cut(np.abs(x - .017) - .0195, np.abs(y + .020) - .0100, .001).clip(-1, 9) * 1.0 + 0 * x + np.maximum(np.abs(z - .006) - .038, 0), WEBBING)
    s.add(rod(c, (.034, -.020, .012), (.0405, -.020, .012), .0060, .0015), BOLT)
    return s.out()


KNEE = Gem([((0, 0, 1), .080), ((.62, 0, .78), .077), ((-.62, 0, .78), .077), ((1, 0, 0), .070), ((-1, 0, 0), .070), ((0, .75, .66), .096),
            ((0, -.75, .66), .092), ((0, 1, 0), .16), ((0, -1, 0), .14), ((0, 0, -1), .07)], 11)


@part("KneeCop", "Shin.R", (-.10, -.095, -.03), (.10, .115, .115), 1200, pair=True)
def knee(q):
    x, y, z = q.T
    s = Solids(len(q))
    d = KNEE(q)
    u, v = globe(q, .080)
    out = poly(u, v, [(-.044, -.070), (.044, -.070), (.080, -.050), (.106, -.006), (.082, .046), (.040, .072), (0, .084), (-.040, .072), (-.082, .046), (-.106, -.006), (-.080, -.050)], .008)
    boss = poly(u, v, [(-.028, -.046), (.028, -.046), (.042, -.012), (.030, .034), (0, .052), (-.030, .034), (-.042, -.012)], .005)
    h = .0070 + pad(boss, .0080, .0035) + rim(out, .0075, .0026) - groove(boss - .006, .0012, .002)
    s.add(shell(d, -.002, h, out, .0032), OLIVE)
    s.paint((boss < -.0005) & (d > .008), OLIVE_DARK)
    for sx in (-1, 1):
        s.add(cut(np.hypot(y - .002, z - .010) - .0190, np.abs(x - sx * .073) - .0075, .0022), GUNMETAL)
        bolt(s, q, (sx * .0803, .002, .010), (sx, 0, 0), .0058)
    return s.out()


GREAVE = Loft((0, 22, 50, 90, 130, 180), [
    (.050, .066, .068, .070, .064, .066, .066),
    (.120, .067, .066, .067, .066, .074, .078),
    (.200, .062, .060, .062, .061, .068, .070),
    (.300, .055, .054, .054, .052, .052, .053),
    (.390, .054, .055, .057, .054, .054, .055),
], m=14)


@part("Greave", "Shin.R", (-.11, .05, -.115), (.11, .40, .105), 1650, pair=True)
def greave(q):
    x, y, z = q.T
    s = Solids(len(q))
    d = GREAVE(x, y, z)
    phi = np.arctan2(x, z)
    v = np.abs(phi) * .064
    out = poly(v, y, [(-.02, .100), (.030, .088), (.064, .070), (.096, .078), (.106, .130), (.100, .240), (.088, .330), (.060, .372), (.030, .384), (-.02, .384)], .006)
    ridge = poly(v, y, [(-.02, .116), (.012, .116), (.019, .140), (.015, .330), (.009, .352), (-.02, .352)], .002)
    side = poly(v, y, [(.040, .116), (.080, .104), (.086, .150), (.080, .250), (.066, .312), (.040, .322), (.034, .220)], .004)
    h = .0090 + pad(ridge, .0075, .0025) - .0024 * step(.0008, -.0008, side) + rim(out, .0075, .0024)
    s.add(shell(d, .0010, h, out, .0032), OLIVE)
    s.paint((side < 0) & (d > .004), OLIVE_DARK)
    if fine():
        s.d = s.d + slots(s.d, v, y, .050, .072, .262, 3, .0110, .0052, .0040)
    # calf shell, split from the greave by a hinge gap
    w = np.abs(np.arctan2(x, -z)) * .066
    calf = poly(w, y, [(-.02, .076), (.040, .082), (.070, .104), (.074, .200), (.060, .290), (.036, .330), (-.02, .336)], .006)
    seam = groove(y - .216 + .1 * w, .0013, .0022) + groove(w - .022, .0012, .0018) * (y > .216)
    s.add(shell(d, .0005, .0085 + rim(calf, .006, .0020) - seam, calf, .0030), OLIVE_DARK)
    for sx in (-1, 1):
        for by in (.150, .262):
            a = sx * 1.86
            c = to(q, (np.sin(a) * (.0745 - .06 * (by - .15)), by, np.cos(a) * (.0745 - .06 * (by - .15))), frame((0, 1, 0), (np.sin(a), 0, np.cos(a))))
            s.add(cbox(c, (.0110, .0140, .0062), .0026), GUNMETAL)
        bolt(s, q, (sx * .0545, .345, .0365), (sx * .75, 0, .55), .0036)
    return s.out()


# ---------------------------------------------------------------- boots
SOLE = [(-.034, -.082), (.026, -.084), (.041, -.062), (.042, -.010), (.040, .040), (.050, .100), (.056, .150), (.052, .200), (.034, .238), (.004, .250), (-.026, .240), (-.044, .205), (-.050, .150), (-.045, .095), (-.038, .040), (-.042, -.010), (-.044, -.058)]


def sole(q, lo, hi):
    """Lugged rubber, split where the foot bends."""
    x, y, z = q.T
    out = poly(x, y, SOLE, .010)
    out = cut(out - .004 + .05 * np.maximum(z + .092, 0), cut(y - hi, lo - y, .001), .002)
    spring = .10 * np.maximum(y - .185, 0) ** 1.4
    bottom = -.1050 + spring
    lug = 0
    if fine():
        lug = .0060 * np.maximum(step(.35, .6, np.cos(y * 2 * np.pi / .026)) * (np.abs(x) > .010), bump(x, 0, .004)) * step(-.095, -.100, z - spring)
        lug = lug + .0022 * step(.5, .8, np.cos((y + .1 * z) * 2 * np.pi / .013)) * step(-.0790, -.0815, z) * step(-.0925, -.090, z)
    return cut(cut(out + lug, z + .0770 - spring * .6, .003), bottom - z, .003)


@part("BootShell", "Foot.R", (-.075, -.105, -.110), (.075, .150, .065), 1700, pair=True)
def boot_shell(q):
    from suit import boot
    x, y, z = q.T
    s = Solids(len(q))
    # the boot's own surface, back in world space
    d = boot(q @ rig.basis("Foot.R").T.astype(np.float32) + rig.at("Foot.R").astype(np.float32))[0]
    s.add(sole(q, -.2, .1435), RUBBER)
    # heel counter
    heel = cut(cut(z + .008 - .20 * np.maximum(-y - .02, 0), -.0735 - z, .003), y - .006 + .25 * (z + .05), .004)
    s.add(shell(d, .0005, .0085 + rim(heel, .006, .0020), heel, .0028), OLIVE)
    # instep lames climbing to the ankle
    for i, (y0, y1) in enumerate(((.084, .128), (.046, .094), (.004, .058))):
        t = y + .55 * (z + .03) + .10 * np.abs(x)
        lay = cut(cut(t - y1, y0 - t, .002), cut(cut(-.070 + .006 * i - z, z - .040, .003), -.022 - y, .003), .003)
        s.add(shell(d, .0005 + .0012 * i, .0068 + .0018 * i + rim(lay, .0045, .0018), lay, .0024), (OLIVE_DARK, OLIVE, OLIVE_DARK)[i])
    # ankle discs
    for sx in (-1, 1):
        s.add(cut(np.hypot(y + .004, z - .006) - .0215, np.abs(x - sx * .0555) - .0075, .0024), GUNMETAL)
        bolt(s, q, (sx * .063, -.004, .006), (sx, 0, 0), .0050)
    return s.out()


@part("ToeCap", "Toe.R", (-.075, -.010, -.045), (.075, .115, .060), 900, pair=True)
def toe(q):
    from suit import boot
    f = q + ((rig.at("Toe.R") - rig.at("Foot.R")) @ rig.basis("Foot.R")).astype(np.float32)
    x, y, z = f.T
    s = Solids(len(q))
    d = boot(f @ rig.basis("Foot.R").T.astype(np.float32) + rig.at("Foot.R").astype(np.float32))[0]
    s.add(sole(f, .1465, .3), RUBBER)
    cap = cut(.166 - y - .10 * np.abs(x), -.0735 + .06 * np.maximum(y - .185, 0) - z, .003)
    h = .0070 + rim(.166 - y - .10 * np.abs(x), .008, .0022) - groove(y - .206 + .9 * np.abs(x), .0012, .002) * (z > -.06)
    s.add(shell(d, .0005, h, cap, .0030), OLIVE)
    return s.out()
