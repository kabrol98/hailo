"""What each texel is made of: paint, chips, grime, mud and markings.

Everything is a function of the rest-space position, so nothing stretches
across a chart and nothing shows at a seam. LIVERY is all a later character
needs to change to wear the same body in other colours."""
import numpy as np

import rig
from kit import (BOLT, CANVAS, CYAN, GLASS, GUNMETAL, OLIVE, OLIVE_DARK, RUBBER, SEAL, SUIT, WEBBING)
from sdf import fbm, line, noise, poly, sat, step, to

LIVERY = dict(
    main=(.082, .098, .046),        # worn olive drab
    dark=(.040, .049, .027),
    marking=(.52, .50, .42),        # bone white, faded
    accent=(.44, .215, .035),       # amber: the sergeant's band
    canvas=(.150, .112, .066),
    webbing=(.070, .060, .038),
    light=(.10, .74, 1.0),          # the HUD's shield cyan
    name="OKAFOR", number="07", rank=3,
)

# paint, metal, roughness, how readily it chips
TABLE = {
    OLIVE: (None, .0, .56, 1.0), OLIVE_DARK: (None, .0, .54, .9), GUNMETAL: ((.040, .043, .047), .75, .44, .8), BOLT: ((.19, .19, .185), .95, .34, .4),
    SUIT: ((.026, .028, .031), 0, .80, 0), RUBBER: ((.020, .020, .020), 0, .74, 0), CANVAS: (None, 0, .93, 0), WEBBING: (None, 0, .90, 0),
    GLASS: ((.006, .008, .010), .0, .07, 0), CYAN: ((.03, .10, .13), 0, .25, 0), SEAL: ((.032, .034, .036), 0, .66, 0)}

# a stencil face drawn as strokes on a 3 x 5 grid
GLYPHS = {
    "O": [[(0, .5), (0, 4.5), (.5, 5), (1.2, 5)], [(1.8, 5), (2.5, 5), (3, 4.5), (3, .5), (2.5, 0), (1.8, 0)], [(1.2, 0), (.5, 0), (0, .5)]],
    "0": [[(0, .5), (0, 4.5), (.5, 5), (1.2, 5)], [(1.8, 5), (2.5, 5), (3, 4.5), (3, .5), (2.5, 0), (1.8, 0)], [(1.2, 0), (.5, 0), (0, .5)]],
    "K": [[(0, 0), (0, 5)], [(3, 5), (.9, 2.6), (3, 0)]],
    "A": [[(0, 0), (0, 3.6), (1.5, 5), (3, 3.6), (3, 0)], [(.8, 1.7), (2.2, 1.7)]],
    "F": [[(0, 0), (0, 5), (3, 5)], [(.8, 2.6), (2.4, 2.6)]],
    "R": [[(0, 0), (0, 5), (2.4, 5), (3, 4.4), (3, 3.1), (2.4, 2.5), (.8, 2.5)], [(1.5, 1.9), (3, 0)]],
    "7": [[(0, 5), (3, 5), (1.2, 0)]],
}


def text(u, v, word, height, weight=.62):
    """1 inside the lettering. u runs along the word from its middle."""
    s = 5 / height
    x, y = u * s + (len(word) * 4.2 - 1.2) / 2, v * s + 2.5
    d = np.full(u.shape, 9.0, np.float32)
    near = (np.abs(y - 2.5) < 4) & (x > -1) & (x < len(word) * 4.2)
    if near.any():
        for i, ch in enumerate(word):
            for path in GLYPHS.get(ch, []):
                d[near] = np.minimum(d[near], line(x[near] - 4.2 * i, y[near], path))
    return step(weight / 2 + .08, weight / 2 - .08, d)


def markings(name, p):
    """(white, amber) paint masks for one part, p in world space at rest."""
    x, y, z = p.T
    f = -z
    white = np.zeros(len(p), np.float32)
    amber = np.zeros(len(p), np.float32)
    if name.startswith("Pauldron"):
        side = name[-1]
        q = to(p, rig.at("UpperArm." + side), rig.basis("UpperArm." + side))
        u = .108 * np.arctan2(q[:, 0], q[:, 2])
        v = .108 * np.arctan2(q[:, 1], np.hypot(q[:, 0], q[:, 2]))
        if side == "R":
            # rank: chevrons, point up
            for i in range(LIVERY["rank"]):
                c = v + .030 - i * .0175 - .62 * np.abs(u)
                white = np.maximum(white, step(.0048, .0042, np.abs(c)) * step(.0305, .0298, np.abs(u)))
        else:
            white = np.maximum(white, text(-u, -(v + .012), LIVERY["number"], .046, .8))
        band = np.abs(v - .052 + .2 * np.abs(u) * 0) - .0050
        amber = np.maximum(amber, step(.0004, -.0004, band) * (np.abs(u) < .2) * (side == "R"))
    if name == "HelmetShell":
        h = np.array([0, 1.790, -.006])
        # amber band over the crown, off centre to his left
        amber = np.maximum(amber, step(.0074, .0068, np.abs(x + .0385)) * (y > h[1] + .064))
        # name across the brow
        a = np.arctan2(x, f + .009) * .135
        white = np.maximum(white, text(.046 - a, y - h[1] - .0560, LIVERY["name"], .0118, .85) * (f > .05))
        # rank on the right side
        for i in range(LIVERY["rank"]):
            c = y - h[1] - .066 + i * .0085 + .55 * np.abs(f + .020)
            white = np.maximum(white, step(.0026, .0022, np.abs(c)) * step(.0165, .0160, np.abs(f + .020)) * (x > .04))
    if name == "Pack":
        b = z > .24
        white = np.maximum(white, text(x + .063, y - 1.417, LIVERY["number"], .040, .8) * b)
        white = np.maximum(white, text(x, y - 1.5215, LIVERY["name"], .0130, .8) * b)
        amber = np.maximum(amber, step(.0052, .0046, np.abs(y - 1.316)) * b * (np.abs(x) < .1))
    if name == "Cuisse.L":
        q = to(p, rig.at("Thigh.L"), rig.basis("Thigh.L"))
        white = np.maximum(white, text(-(q[:, 0] - .004), -(q[:, 1] - .148), LIVERY["number"], .024, .8) * (q[:, 2] > .03))
    if name.startswith("Bracer"):
        q = to(p, rig.at("Forearm." + name[-1]), rig.basis("Forearm." + name[-1]))
        amber = np.maximum(amber, step(.0046, .0040, np.abs(q[:, 1] - .2225)) * (q[:, 2] > 0))
    return white, amber


def relief(p, fin):
    """Height of what is too fine to model: weave, cast grain, orange peel."""
    h = np.zeros(len(p), np.float32)
    m = (fin == SUIT) | (fin == SEAL)
    if m.any():
        q = p[m] * np.float32(2 * np.pi / .0056)
        a, b, c = q.T
        g = np.sin(a) * np.cos(b) + np.sin(b) * np.cos(c) + np.sin(c) * np.cos(a)
        h[m] = .00022 * np.clip(g, -.7, .7) + .0010 * (fbm(p[m], 34, 3, 3) - .5)
    m = (fin == CANVAS) | (fin == WEBBING)
    if m.any():
        q = p[m] * np.float32(2 * np.pi / .0036)
        h[m] = .00012 * (np.sin(q[:, 0] + q[:, 2]) * np.cos(q[:, 1])) + .0021 * (fbm(p[m], 26, 4, 8) - .5)
    m = (fin == OLIVE) | (fin == OLIVE_DARK) | (fin == GUNMETAL)
    if m.any():
        # sheet metal is never quite flat, and paint has a grain
        h[m] = .00011 * (noise(p[m], 640, 5) - .5) + .0009 * (fbm(p[m], 13, 2, 21) - .5)
        dent = noise(p[m], 31, 77)
        h[m] -= .0009 * step(.80, .97, dent)
    m = fin == RUBBER
    if m.any():
        h[m] = .00025 * (noise(p[m], 420, 6) - .5)
    return h


def shade(name, p, n, fin, curv, ao):
    """Linear albedo, roughness, metal, emission. curv is 1/m, positive on edges."""
    k = len(p)
    col = np.zeros((k, 3), np.float32)
    metal, rough, chip = np.zeros(k, np.float32), np.zeros(k, np.float32), np.zeros(k, np.float32)
    tint = {OLIVE: LIVERY["main"], OLIVE_DARK: LIVERY["dark"], CANVAS: LIVERY["canvas"], WEBBING: LIVERY["webbing"]}
    for i, (c, m, r, e) in TABLE.items():
        s = fin == i
        col[s], metal[s], rough[s], chip[s] = c or tint[i], m, r, e
    big = fbm(p, 6.5, 3, 11)
    mid = fbm(p, 34, 4, 12)
    small = fbm(p, 210, 3, 13)
    hard = chip > 0
    painted = (fin == OLIVE) | (fin == OLIVE_DARK)
    cloth = (fin == CANVAS) | (fin == WEBBING)

    def mix(mask, c):
        nonlocal col
        col = col + (np.asarray(c, np.float32) - col) * mask[:, None]
    # sun-bleached where it faces the sky, uneven everywhere
    tone = .80 + .24 * big + .20 * (mid - .5) + .10 * (small - .5)
    tone = np.where(fin == GLASS, 1, tone)
    col *= tone[:, None]
    sky = sat(n[:, 1]) * painted
    mix(sky * .16 * (.5 + mid), (.17, .175, .11))
    white, amber = markings(name, p)
    wear_paint = step(.20, .44, mid * .7 + small * .5)      # stencils rub off
    mix(amber * painted * wear_paint * .92, LIVERY["accent"])
    mix(white * painted * wear_paint * .90, LIVERY["marking"])
    rough = np.where((white + amber > .5) & painted, .64, rough)
    if cloth.any():
        col *= np.where(cloth, .78 + .5 * mid, 1)[:, None]
        mix(cloth * sat(curv / 260) * .30, (.26, .215, .15))   # frayed, faded edges

    # paint chipped to primer, primer worn to steel
    edge = sat(curv / 420)
    worn = edge * .69 + (mid - .5) * 1.60 + (small - .5) * .95 + (big - .5) * 1.5
    primer = step(.50, .58, worn) * chip * (edge > .06)
    steel = step(.70, .80, worn) * chip * (edge > .06)
    streak = noise(p, 95, 41, (1, .10, 1)) * .5 + noise(p, 310, 42, (.16, 1, .16)) * .5
    scratch = step(.775, .81, streak) * hard * step(.42, .60, big)
    mix(primer * painted * .8, (.110, .108, .085))
    mix(np.maximum(steel, scratch * .55), (.235, .23, .215))
    steel = np.maximum(steel, scratch * .45)
    metal = metal + (.92 - metal) * steel
    rough = rough + (.36 - rough) * steel
    # rubbed smooth on the broad edges, dull in the flats
    rough = rough - .10 * edge * hard + .16 * (mid - .5) + .08 * (small - .5)

    # grime: in the corners, and run down from them
    cavity = sat(-curv / 300)
    corner = sat((1 - ao) * 1.25 - .18)
    grime = sat(corner * (.45 + .9 * mid) + cavity * .55 * (.5 + mid))
    runs = step(.58, .80, noise(p, 70, 51, (1, .07, 1)) * .75 + .35 * big) * (np.abs(n[:, 1]) < .6)
    solid = fin != CYAN
    glass = fin == GLASS
    mix(grime * .74 * solid * ~glass, (.021, .018, .012))
    mix(runs * .20 * hard, (.040, .033, .021))
    metal *= 1 - .8 * grime
    rough = rough + (.88 - rough) * grime * .55 * ~glass

    # soil: heavy on the boots, thinning out at the knees; dust above that
    y = p[:, 1]
    soak = step(.60, -.04, y + .20 * (big - .5) + .12 * (mid - .5))
    boots = step(.30, .16, y)
    clods = step(.60, .42, small * .50 + (1 - soak) * .95 + (.16 + .16 * boots) * edge - .30 * corner + (.55 + .75 * boots) * (mid - .5) - .04 * boots + boots * .55 * (big - .5))
    film = sat(soak * 1.05 - .10) * (.55 + .5 * mid)
    dust = sat(n[:, 1]) * (.05 + .13 * big) * ~glass
    knees = np.exp(-((y - .53) / .10) ** 2) * sat(-n[:, 2]) * step(.42, .62, mid) * .55
    soil = np.array([.108, .076, .045], np.float32) * (.72 + .5 * mid)[:, None]
    wet = step(.085, .015, y + .10 * (mid - .5))            # still wet round the sole
    soil = soil * (1 - .48 * wet)[:, None]
    m = sat(np.maximum.reduce([film * .34, clods * .84, dust, knees])) * solid
    col = col + (soil - col) * m[:, None]
    metal *= 1 - m
    rough = rough + (.94 - .30 * wet - rough) * m
    # a visor is wiped with a sleeve: faint arcs, no dirt
    if glass.any():
        rough[glass] = .055 + .10 * step(.45, .85, fbm(p[glass], 24, 4, 61, (1, .3, 1))) + .10 * step(.80, .84, noise(p[glass], 260, 62, (.12, 1, .12)))
        col[glass] += .006 * step(.5, .9, mid[glass])[:, None]
    glow = (fin == CYAN).astype(np.float32)
    height = -.00022 * primer - .00016 * steel + .0011 * clods * (.4 + small) - .0002 * scratch
    return np.clip(col, .004, .9), np.clip(rough, .05, .97), sat(metal), glow, height.astype(np.float32)
