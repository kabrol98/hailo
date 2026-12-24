"""Draws the relief of the blight's veins (scripts/environment/vessel.gdshader).

  blender -b --factory-startup --python-exit-code 1 -P docs/art/growths/vessel.py

A length of root seen from above, in radii of its trunk: 6.4 across and 25.6
along, where it meets itself. The trunk, strands that part from it and join it
again, side roots running out on the way the light takes, and hair roots. Each
is a tube with folds of its own, melted into the ones before it.
Writes assets/environment/vessel.png: slope across and along (RG, +-2.5),
height (B, 0..1.25) and how near the light inside it lies (A).
"""

import struct
import sys
import zlib
from math import pi, tau
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from field import F, lerp, step  # noqa: E402

REPO = Path(__file__).resolve().parents[3]
WIDE, LONG = 512, 2048
ACROSS, ALONG = 6.4, 25.6
FINE = 2                    # drawn at twice the size, then halved
PX = WIDE * FINE / ACROSS   # pixels to a radius
W, H = WIDE * FINE, LONG * FINE
rng = np.random.default_rng(1963)

height = np.zeros((H, W), F)
light = np.zeros((H, W), F)


def noise(x, y, turns, seed):
    """Smooth noise in 0..1. It repeats after `turns` steps of y."""
    lattice = np.random.default_rng(seed).random((turns, 64)).astype(F)
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    u, v = step(0.0, 1.0, x - xi), step(0.0, 1.0, y - yi)
    at = lambda i, k: lattice[(yi + k) % turns, (xi + i) % 64]
    return lerp(lerp(at(0, 0), at(1, 0), u), lerp(at(0, 1), at(1, 1), u), v)


def swept(x, y, r):
    """The tube round a line of points, wrapped along the picture: a window of
    rows, how far each pixel is from the middle in radii (signed), the way
    along it there and its radius."""
    lo, hi = int((y - r).min() * PX) - 2, int((y + r).max() * PX) + 3
    rows = np.arange(lo, hi)
    best = np.full((hi - lo, W), 9.0, F)
    side, run, wide = np.zeros_like(best), np.zeros_like(best), np.ones_like(best)
    steps = np.hypot(np.diff(x), np.diff(y))
    gone = np.concatenate([[0.0], np.cumsum(steps)])
    for i in range(len(x) - 1):
        reach = max(r[i], r[i + 1]) * 1.05 + 1.0 / PX
        a, b = int((min(y[i], y[i + 1]) - reach) * PX) - lo, int((max(y[i], y[i + 1]) + reach) * PX) + 2 - lo
        c, d = int((min(x[i], x[i + 1]) - reach + ACROSS / 2) * PX), int((max(x[i], x[i + 1]) + reach + ACROSS / 2) * PX) + 2
        a, b, c, d = max(a, 0), min(b, hi - lo), max(c, 0), min(d, W)
        if a >= b or c >= d:
            continue
        py = ((rows[a:b] + 0.5) / PX)[:, None] - y[i]
        px = ((np.arange(c, d) + 0.5) / PX - ACROSS / 2)[None, :] - x[i]
        dx, dy = x[i + 1] - x[i], y[i + 1] - y[i]
        t = np.clip((px * dx + py * dy) / max(dx * dx + dy * dy, 1e-9), 0.0, 1.0)
        rad = r[i] + (r[i + 1] - r[i]) * t
        off = np.hypot(px - dx * t, py - dy * t) / rad
        near = off < best[a:b, c:d]
        best[a:b, c:d][near] = off[near]
        side[a:b, c:d][near] = (np.sign(px * dy - py * dx) * off)[near]
        run[a:b, c:d][near] = (gone[i] + t * steps[i])[near]
        wide[a:b, c:d][near] = np.broadcast_to(rad, off.shape)[near]
    return rows % H, best, side, run, wide


def round_the_picture(x, r):
    """swept() for a root that runs the whole length and meets itself: `x` and
    `r` are functions of the way along."""
    rows = np.arange(H)
    y = (rows + 0.5) / PX
    lean = (x(y + 0.01) - x(y - 0.01)) / 0.02
    rad = np.broadcast_to(r(y), y.shape)[:, None].astype(F)
    side = ((np.arange(W) + 0.5)[None, :] / PX - ACROSS / 2 - x(y)[:, None]) / (rad * np.sqrt(1.0 + lean * lean)[:, None])
    return rows, np.abs(side).astype(F), side.astype(F), np.broadcast_to(y[:, None], side.shape).astype(F), np.broadcast_to(rad, side.shape)


def tube(where, seed, over=0.0, lift=1.0, turns=0, folds=1.0):
    """Adds a root. `over`: how much of what it crosses it climbs."""
    rows, off, side, run, rad = where
    # folds along it, drawn out four times as long as they are wide, and rings
    pace, n = (run / ALONG * turns, turns) if turns else (run / rad * 0.62, 997)
    grain = noise(side * 2.6 + 9.0 + 0.8 * noise(side * 0.9 + 20.0, pace * 1.0, n, seed + 7), pace, n, seed) - 0.5
    grain = grain + 0.6 * (noise(side * 6.3 + 9.0, pace * 3, n * 3, seed + 2) - 0.5)
    rings = noise(side * 0.7 + 3.0, pace * 4, n * 4, seed + 1) - 0.5
    round_ = np.sqrt(np.clip(1.0 - off * off, 0.0, 1.0))
    own = rad * lift * round_ * (0.80 + folds * (0.22 * grain + 0.09 * rings))
    was = height[rows]
    new = own + over * was * step(0.0, 0.5, round_)
    # melted together over a hand of its own radius
    k = 0.16 * rad
    h = np.clip(0.5 + 0.5 * (new - was) / k, 0.0, 1.0)
    height[rows] = np.where(off < 1.0, was + (new - was) * h + k * h * (1.0 - h) * step(0.0, 0.25, was), was)


def glow(where, strong):
    """A thread of light inside a root."""
    rows, off, *_ = where
    run = np.broadcast_to(((rows + 0.5) / PX)[:, None], off.shape)
    patch = noise(run * 0 + 5.0, run / ALONG * 16, 16, int(strong * 1000))
    light[rows] = np.maximum(light[rows], np.clip(1.0 - off, 0.0, 1.0) * strong * (0.80 + 0.20 * patch))


def waves(y, *parts):
    """A wander that closes on itself: (size, turns along the picture, phase)."""
    return sum(a * np.sin(tau * k * y / ALONG + p) for a, k, p in parts)


# the trunk
mid = lambda y: waves(y, (0.30, 2, 0.4), (0.14, 5, 2.1), (0.05, 11, 4.0))
girth = lambda y: 0.94 + waves(y, (0.07, 3, 1.0), (0.05, 7, 3.0), (0.025, 13, 0.5))
tube(round_the_picture(mid, girth), 11, turns=17, folds=1.0)

# strands that leave it, run beside it and come back
# (from, length, how far out, radius, where it is furthest out)
STRANDS = [(0.4, 9.0, 1.35, 0.46, 0.34), (5.2, 7.4, -1.90, 0.30, 0.62), (9.6, 11.5, 1.55, 0.40, 0.40), (14.6, 5.2, -1.15, 0.42, 0.55),
           (17.6, 9.4, -2.05, 0.33, 0.30), (20.6, 6.0, 1.30, 0.36, 0.60)]
for s, (at, long, out, r, most) in enumerate(STRANDS):
    t = np.linspace(0.0, 1.0, 120)
    y = at + long * t
    bow = np.sin(pi * t ** (np.log(0.5) / np.log(most))) ** 1.15
    x = mid(y) + out * bow + 0.13 * np.sin(t * 9.0 + 2.0 * s) * bow
    width = r * (0.72 + 0.28 * np.sin(pi * t)) * (1.0 + 0.10 * np.sin(t * 17.0 + 2.0 * s))
    tube(swept(x, y, width), 40 + s)
    glow(swept(x, y, width * 0.9), 0.74)


def side_root(at, way, out, long, r, seed, bend=0.0):
    """Leaves the trunk at a slant, turns to run along with it and thins out."""
    t = np.linspace(0.0, 1.0, 90)
    y = at + long * t + 0.10 * np.sin(t * 9.0 + seed) * t
    x = mid(np.full(1, at)) + way * (0.35 + (out - 0.35) * (1.0 - (1.0 - t) ** (1.7 + bend))) + 0.11 * np.sin(t * 7.0 + 1.7 * seed) * t
    width = r * (1.0 - 0.90 * t ** 0.8) + 0.10 * r * np.exp(-9.0 * t)
    tube(swept(x, y, width), 100 + seed, lift=0.95, folds=0.7)
    glow(swept(x, y, width), 0.64)
    return x, y, width


def hair(x, y, way, long, r, seed):
    g = np.random.default_rng(seed)
    t = np.linspace(0.0, 1.0, 50)
    slant = g.uniform(0.5, 1.1)
    px = x + way * long * np.sin(slant) * t + 0.07 * np.sin(t * g.uniform(6, 11) + seed) * t * long
    py = y + long * np.cos(slant) * t + 0.05 * np.sin(t * g.uniform(8, 14)) * t * long
    keep = np.abs(px) < ACROSS / 2 - 0.12
    if keep.sum() > 4:
        tube(swept(px[keep], py[keep], (r * (1.0 - 0.85 * t))[keep]), 300 + seed, lift=0.9, folds=0.0)


n = 11
for s in range(n):
    at = (s + rng.uniform(-0.25, 0.25)) * ALONG / n
    way = 1.0 if s % 2 else -1.0
    if rng.random() < 0.25:
        way = -way
    out, long = rng.uniform(1.7, 2.75), rng.uniform(3.6, 7.2)
    x, y, width = side_root(at, way, out, long * (1.0 if s != 4 else -0.7), rng.uniform(0.26, 0.40), s, rng.uniform(-0.4, 0.8))
    for k in range(3):
        i = int(rng.uniform(0.2, 0.8) * len(x))
        hair(x[i], y[i], way if k else -way, rng.uniform(0.7, 1.7), width[i] * 0.55 + 0.02, 10 * s + k)
for s in range(16):
    at = rng.uniform(0.0, ALONG)
    way = 1.0 if s % 2 else -1.0
    hair(mid(np.full(1, at))[0] + 0.8 * way, at, way, rng.uniform(0.9, 2.0), rng.uniform(0.07, 0.11), 200 + s)

# two thin ones wound over the trunk
for s, (turns, r) in enumerate([(2, 0.17), (3, 0.12)]):
    x = lambda y: mid(y) + waves(y, (0.95, turns, 1.0 + 2.6 * s), (0.18, turns * 3 + 1, 2.0 + s))
    tube(round_the_picture(x, lambda y: r * (1.0 + waves(y, (0.2, 9, 0.0)))), 70 + s, over=0.94, turns=60, folds=0.6)

# the light inside the trunk: a thread that wanders, and a weaker one across it
glow(round_the_picture(lambda y: mid(y) + waves(y, (0.20, 3, 0.3), (0.10, 8, 1.0)), lambda y: 0.86 * girth(y)), 1.0)
glow(round_the_picture(lambda y: mid(y) + waves(y, (0.36, 4, 2.4), (0.10, 9, 5.0)), lambda y: 0.60 * girth(y)), 0.84)

# halve it: slopes first, so that they average
dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * PX / 2
dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * PX / 2
dx[:, 0] = dx[:, -1] = 0.0
half = lambda a: a.reshape(LONG, FINE, WIDE, FINE).mean((1, 3))
out = np.stack([half(np.clip(dx, -2.5, 2.5)) / 5.0 + 0.5, half(np.clip(dy, -2.5, 2.5)) / 5.0 + 0.5, half(height) / 1.25, half(light)], -1)
print("height up to %.2f, slopes over 2.5 on %.1f %%" % (height.max(), 100.0 * np.mean(np.abs(dx) > 2.5)))
data = np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8)


def png(path, a):
    rows = np.concatenate([np.zeros((a.shape[0], 1), np.uint8), a.reshape(a.shape[0], -1)], 1).tobytes()
    chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", a.shape[1], a.shape[0], 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b""))


png(REPO / "assets/environment/vessel.png", data)
print("VESSEL OK")
