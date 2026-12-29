"""The body under the armour: a man's build in a ribbed pressure suit, and the gloves."""
import numpy as np

import rig
from kit import GUNMETAL, OLIVE, OLIVE_DARK, RUBBER, SEAL, SUIT, CYAN, BOLT, Solids, bolt, pad, part, rim, shell
from rig import A
from sdf import (Loft, ball, blend, bump, cbox, cone, curve, cut, egg, fine, groove, join, poly, rod, sat, step, to)

UP, FO, TH, SH = rig.UPPER, rig.FORE, rig.THIGH, rig.SHIN

# half-widths of the trunk: front, 30, 60, side, 120, 150, back
TRUNK = Loft((0, 30, 60, 90, 120, 150, 180), [
    (0.850, .070, .085, .110, .125, .120, .110, .100),
    (0.930, .100, .122, .150, .166, .160, .145, .132),
    (1.000, .112, .132, .158, .172, .160, .146, .136),
    (1.080, .110, .124, .142, .152, .140, .124, .116),
    (1.150, .108, .120, .136, .144, .134, .118, .108),
    (1.270, .122, .138, .154, .162, .152, .134, .120),
    (1.380, .134, .150, .168, .176, .166, .146, .128),
    (1.460, .126, .144, .164, .176, .166, .146, .126),
    (1.530, .092, .108, .132, .150, .140, .122, .108),
    (1.600, .060, .070, .084, .092, .088, .080, .074),
], m=9)


def ribs(t, pitch, amp):
    """Rolled bellows: broad crowns, tight valleys."""
    if not fine():
        return np.float32(0)
    return amp * (1 - np.abs(np.cos(np.pi * t / pitch)) ** 0.7 * 1.6)


def arm(q):
    """Upper arm and forearm as one flesh, in world space at rest."""
    u = to(q, rig.at("UpperArm.R"), rig.basis("UpperArm.R"))
    f = to(q, rig.at("Forearm.R"), rig.basis("Forearm.R"))
    d = cone(u, (0, -.010, 0), (0, UP, 0), .060, .047)
    d = blend(d, egg(u, (-.010, .150, 0), (.052, .105, .050)), .03)      # biceps
    d = blend(d, egg(u, (.014, .130, .006), (.050, .120, .050)), .03)    # triceps
    d = blend(d, ball(u, (0, .008, .006), .068), .04)                    # deltoid
    e = cone(f, (0, 0, 0), (0, FO - .02, 0), .052, .040)
    e = blend(e, egg(f, (0, .085, .004), (.058, .110, .055)), .03)
    d = blend(d, e, .012)
    return d, u, f


def leg(q):
    t = to(q, rig.at("Thigh.R"), rig.basis("Thigh.R"))
    s = to(q, rig.at("Shin.R"), rig.basis("Shin.R"))
    d = cone(t, (0, .02, 0), (0, TH, 0), .086, .058)
    d = blend(d, egg(t, (.008, .190, .022), (.074, .200, .070)), .04)    # quadriceps
    d = blend(d, egg(t, (-.016, .120, -.018), (.078, .160, .078)), .04)  # inner thigh and hamstring
    c = cone(s, (0, 0, 0), (0, SH - .04, 0), .057, .040)
    c = blend(c, egg(s, (0, .130, -.030), (.056, .125, .052)), .03)      # calf
    c = blend(c, egg(s, (0, .000, .018), (.050, .056, .046)), .02)       # kneecap
    return blend(d, c, .012), t, s


def boot(q):
    """Upper of the boot in the foot's frame: y forward, z up, x to his right."""
    f = to(q, rig.at("Foot.R"), rig.basis("Foot.R"))
    x, y, z = f.T
    d = cone(f, (0, -.012, .11), (0, -.016, -.03), .0485, .046)
    d = blend(d, egg(f, (0, .070, -.052), (.050, .125, .052)), .04)
    d = blend(d, egg(f, (.002, .165, -.066), (.050, .072, .036)), .03)
    d = blend(d, egg(f, (0, -.030, -.058), (.043, .050, .050)), .03)
    d = cut(d, -.092 - z, .004)
    return d, f


@part("Undersuit", "", (-.50, .0, -.32), (.50, 1.76, .24), 9800, res=.0028)
def undersuit(p):
    s = Solids(len(p))
    q = p * np.array([1, 1, 1], np.float32)
    q[:, 0] = np.abs(q[:, 0])
    x, y, z = q.T
    d = cut(TRUNK(q[:, 0], y, -z + .006), .885 + .25 * np.abs(x) - y, .03)
    d = blend(d, egg(q, (.070, 1.420, -.075), (.085, .062, .055)), .04)      # pectorals
    d = blend(d, egg(q, (.085, .950, .070), (.080, .085, .070)), .05)        # glutes
    d = blend(d, egg(q, (.100, 1.545, .024), (.095, .040, .048)), .05)       # trapezius to deltoid
    d = blend(d, egg(q, (.105, 1.400, .050), (.066, .115, .058)), .04)       # latissimus
    neck = cone(q, (0, 1.53, .026), (0, 1.72, .004), .066, .060)
    # ribbed gaiter where he turns his head
    neck = neck - ribs(y, .0125, .0030) * step(1.545, 1.565, y)
    d = blend(d, neck, .03)
    waist = step(1.075, 1.10, y) * step(1.265, 1.24, y)
    d = d - ribs(y + .012 * np.cos(x * 16), .0165, .0034) * waist
    a, u, f = arm(q)
    bend = np.where(u[:, 1] < UP, u[:, 1] - UP, np.maximum(f[:, 1], 0))
    a = a - ribs(bend, .0125, .0024) * step(.075, .055, np.abs(bend))
    a = a - ribs(u[:, 1], .015, .0024) * step(.055, .040, np.abs(u[:, 1] - .02)) * step(.05, .02, u[:, 2])
    a = cut(a, f[:, 1] - .262, .004)
    l, t, k = leg(q)
    bend = np.where(t[:, 1] < TH, t[:, 1] - TH, np.maximum(k[:, 1], 0))
    l = l - ribs(bend, .0140, .0026) * step(.105, .080, np.abs(bend))
    l = l - ribs(t[:, 1] - .3 * t[:, 0], .017, .0026) * step(.070, .045, np.abs(t[:, 1] - .015))
    a = a - ribs(u[:, 1], .0105, .0008) * step(.16, .19, u[:, 1]) * step(UP - .03, UP - .06, u[:, 1])
    l = l - ribs(t[:, 1] - .25 * np.abs(t[:, 0]), .0115, .0008) * step(.05, .09, t[:, 1]) * step(TH - .07, TH - .10, t[:, 1])
    l = l - ribs(k[:, 1], .0115, .0008) * step(.09, .12, k[:, 1])
    d = d - ribs(y + .3 * z, .0125, .0015) * step(1.27, 1.29, y) * step(1.545, 1.53, y)
    b, g = boot(q)
    ank = g[:, 2]
    b = b - ribs(ank, .0125, .0028) * step(-.030, -.015, ank) * step(.045, .030, ank)
    b = b - ribs(g[:, 1], .0120, .0024) * step(.030, .018, np.abs(g[:, 1] - .150))
    body = blend(d, a, .035)
    body = blend(body, l, .030)
    if fine():
        # flat-felled seams down the flanks and limbs
        seams = groove(np.abs(TRUNK(x, y, -z)) * 0 + (z - .004), .0010, .0016) * (np.abs(x) > .12) * (d < .02) * (y < 1.5)
        body = body + seams
        # padded panels, stitched round the edge, on the back of each thigh and calf
        for v, w, a0, a1, hw in ((t[:, 0], t[:, 1], .10, .33, .038), (k[:, 0], k[:, 1], .335, .40, .03), (u[:, 0], u[:, 1], .185, .262, .026)):
            pan = np.maximum(np.abs(v) - hw + .06 * np.maximum(w - a0, 0), np.maximum(a0 - w, w - a1))
            body = body - .0022 * step(.002, -.004, pan) * (d > .0) + groove(pan, .0010, .0012)
        body = body + groove(t[:, 0], .0010, .0016) * (t[:, 2] < -.02) * (t[:, 1] > .08) * (t[:, 1] < .36)
    s.add(body, SUIT)
    s.add(b, RUBBER)
    s.paint((y > 1.552) & (d < a) & (x < .11), SEAL)
    s.paint(waist > .5, SEAL)
    return s.out()


# ---------------------------------------------------------------- gloves, in the right hand's frame
# x: -x is the thumb side of a right hand, y toward the knuckles, z out of the back
DIG = {}
for bone, digit in rig.FINGERS.items():
    ch, tip = A.chain(digit, rig.REST[digit])
    ends = [rig.M @ o for _, o in ch] + [rig.M @ tip]
    DIG[bone] = [((rig.M @ r @ rig.M).astype(np.float32), ends[j].astype(np.float32), ends[j + 1].astype(np.float32),
                  A.spec(digit)["r"][j], A.spec(digit)["r"][j + 1], A.spec(digit)["len"][j]) for j, (r, o) in enumerate(ch)]
PALM = [(rig.M @ np.array(a), rig.M @ np.array(b), ra, rb) for a, b, ra, rb in A.PALM]


def finger(h, bone):
    d = np.full(len(h), 9.0, np.float32)
    for r, a, b, ra, rb, n in DIG[bone]:
        c = cone(h, a, b, ra, rb)
        q = to(h, a, r)
        # soft pads under each phalanx, folds over each joint
        c = c - .0012 * bump(q[:, 1], n * .5, n * .4) * sat(-q[:, 2] / ra)
        if fine():
            c = c - .0009 * np.cos(q[:, 1] * 2 * np.pi / .0042) * step(.011, .006, np.abs(q[:, 1])) * step(-.4, .2, q[:, 2] / ra)
            c = c + groove(np.abs(q[:, 0]) - ra * .80, .0006, .0008) * (q[:, 2] < 0) * (np.abs(q[:, 1] - n * .5) < n * .36)
        d = blend(d, c, .004)
    return d


def palm(h):
    d = np.full(len(h), 9.0, np.float32)
    for a, b, ra, rb in PALM:
        d = blend(d, cone(h, a, b, ra + .0015, rb + .0008), .010)
    thumb = DIG["Thumb"][0]
    d = blend(d, cone(h, (-.012, .010, -.002), (thumb[1] + thumb[2]) / 2, .017, .016), .012)
    return blend(d, cone(h, (0, -.055, 0), (0, .004, 0), .037, .030), .02)


@part("Glove", "Hand.R", (-.075, -.048, -.095), (.062, .205, .045), 2700, pair=True, res=.0011, density=1.25)
def glove(h):
    s = Solids(len(h))
    x, y, z = h.T
    d = palm(h)
    for bone in DIG:
        d = blend(d, finger(h, bone), .007 if bone == "Thumb" else .0045)
    d = d - ribs(y, .0090, .0022) * step(.006, -.006, y)
    d = cut(d, -.044 - y, .003)
    if fine():
        # stitched palm patch
        patch = poly(x, y, [(-.034, .020), (.030, .016), (.034, .070), (-.034, .080)], .010)
        d = d + (groove(patch, .0008, .0010) - .0007 * step(.0005, -.0005, patch)) * (z < -.004)
    s.add(d, SUIT)
    grip = (z < -.006) & (y > .012)
    for bone in DIG:
        for r, a, b, ra, rb, n in DIG[bone]:
            q = to(h, a, r)
            grip |= (q[:, 2] < -ra * .35) & (np.abs(q[:, 1] - n / 2) < n * .40) & (np.abs(q[:, 0]) < ra * 1.4)
    s.paint(grip, RUBBER)
    return s.out()


def back(x, y):
    """Height of the back of the hand."""
    return .0205 - .0045 * sat((y - .010) / .075) - .0095 * ((x + .004) / .042) ** 2


@part("Gauntlet", "Hand.R", (-.060, -.030, -.030), (.060, .110, .050), 1100, pair=True, res=.0009, density=1.4)
def gauntlet(h):
    s = Solids(len(h))
    x, y, z = h.T
    v = z - back(x, y)
    under = poly(x, y, [(-.034, -.014), (.032, -.014), (.041, .020), (.045, .060), (.040, .078), (-.040, .086), (-.043, .050), (-.040, .015)], .004)
    s.add(shell(v, -.0075, .0045 + rim(under, .0035, .0010), under, .0014), GUNMETAL)
    main = poly(x, y, [(-.022, .000), (.022, .000), (.034, .018), (.036, .056), (.024, .070), (-.024, .074), (-.036, .058), (-.034, .018)], .003)
    top = .0100 - .0030 * sat((np.abs(x) - .016) / .016)
    top = top - groove(np.abs(x) - .016, .0007, .0012) - groove(y - .046 - .35 * np.abs(x), .0007, .0012) * (np.abs(x) < .016)
    s.add(shell(v, .0030, top, main, .0018), OLIVE)
    # recessed shield light, thumb side
    slot = poly(x, y, [(-.031, .022), (-.022, .022), (-.022, .050), (-.031, .050)], .002)
    s.d = np.where(slot < .001, np.maximum(s.d, np.minimum(-slot, v - .0066)), s.d)
    s.add(shell(v, .002, .0068, slot + .0022, .0005), CYAN)
    # knuckle bridge: four domed caps over one bar
    for bone in ("Index", "Middle", "Ring", "Little"):
        k = DIG[bone][0][1]
        c = to(h, k + np.array([0, -.001, .0105], np.float32))
        s.add(cbox(c, (.0088, .0085, .0068), .0034) - .0006, OLIVE_DARK)
    bar = poly(x, y, [(-.040, .074), (.022, .078), (.041, .064), (.043, .080), (.024, .094), (-.038, .098)], .003)
    s.add(shell(z - back(x, y) * .8 - .002, .000, .0090, bar, .0014), GUNMETAL)
    # guards down both edges of the hand
    for sx, y0, y1 in ((1, .006, .070), (-1, -.004, .036)):
        c = to(h, (sx * .043, (y0 + y1) / 2, .004 if sx > 0 else .003))
        s.add(cbox(c, (.0042, (y1 - y0) / 2, .0100), .0030), OLIVE_DARK)
    for sx in (-1, 1):
        bolt(s, h, (sx * .026, .012, back(sx * .026, .012) + .0066), (sx * .25, -.1, 1), .0024, .0010)
    return s.out()


def _phalanx(bone, j):
    r, a, b, ra, rb, n = DIG[bone][j]
    name = f"{bone}{j + 1}.R"

    @part(f"Plate{bone}{j + 1}", name, (-.020, -.004, -.014), (.020, n + .004, .024), (170, 130, 110)[j], pair=True, res=.0007, density=1.4)
    def plate(q):
        s = Solids(len(q))
        x, y, z = q.T
        t = sat(y / n)
        rr = ra + (rb - ra) * t
        d = np.sqrt((x / 1.05) ** 2 + z * z) - rr
        phi = np.arctan2(x, z)
        u = phi * rr
        lo, hi = ((.15, .86), (.17, .84), (.18, .92))[j]
        w = (ra + rb) / 2 * 1.26
        out = poly(u, y, [(-w * .72, n * lo), (w * .72, n * lo), (w, n * (lo + .16)), (w, n * (hi - .16)), (w * .66, n * hi), (-w * .66, n * hi), (-w, n * (hi - .16)), (-w, n * (lo + .16))], .0012)
        thick = (.0036, .0030, .0026)[j]
        crown = thick * (.62 + .38 * np.cos(phi)) + pad(poly(u, y, [(-w * .4, n * (lo + .15)), (w * .4, n * (lo + .15)), (w * .36, n * (hi - .15)), (-w * .36, n * (hi - .15))], .001), .0011, .0005)
        s.add(shell(d, .0002, crown, out, .0010), (OLIVE, GUNMETAL, OLIVE_DARK)[j])
        return s.out()


for _b in DIG:
    for _j in range(3):
        _phalanx(_b, _j)
