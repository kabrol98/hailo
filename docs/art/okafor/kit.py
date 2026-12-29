"""Shared shapes for armour.py and suit.py: finishes, the part list, shells."""
from dataclasses import dataclass, field

import numpy as np

import rig
from sdf import cut, fine, sat, step

FINISHES = ("OLIVE", "OLIVE_DARK", "GUNMETAL", "BOLT", "SUIT", "RUBBER", "CANVAS", "WEBBING", "GLASS", "CYAN", "SEAL")
OLIVE, OLIVE_DARK, GUNMETAL, BOLT, SUIT, RUBBER, CANVAS, WEBBING, GLASS, CYAN, SEAL = range(len(FINISHES))


@dataclass
class Part:
    name: str
    bone: str               # rigid plates: the one bone; "" for the undersuit
    fn: object              # world points -> (distance, finish)
    lo: np.ndarray          # world bounds
    hi: np.ndarray
    tris: int
    res: float = 0.0015
    gear: str = ""          # optional kit that a later character can leave off
    density: float = 1.0    # texels per metre against the rest of the body
    left: bool = False


PARTS = []


class Solids:
    """A union that remembers which material each point belongs to."""

    def __init__(self, n):
        self.d = np.full(n, 9.0, np.float32)
        self.f = np.zeros(n, np.int8)

    def add(self, d, finish):
        m = d < self.d
        self.d = np.where(m, d, self.d)
        self.f = np.where(m, np.int8(finish), self.f)
        return self

    def paint(self, mask, finish):
        """Changes the material of what is already there."""
        self.f = np.where(mask, np.int8(finish), self.f)

    def sub(self, d, r=0.0):
        self.d = cut(self.d, -d, r)

    def out(self):
        return self.d.astype(np.float32), self.f


def part(name, bone, lo, hi, tris, pair=False, **kw):
    """Registers fn(q) in the space of `bone`'s rest frame (or world for "")."""
    def wrap(fn):
        r, o = (rig.basis(bone), rig.at(bone)) if bone and kw.pop("local", True) else (np.eye(3), np.zeros(3))
        r32, o32 = r.astype(np.float32), o.astype(np.float32)
        c = np.array([[(lo, hi)[i >> k & 1][k] for k in range(3)] for i in range(8)], float) @ r.T + o
        a, b = c.min(0), c.max(0)

        def right(p):
            return fn((p - o32) @ r32)
        PARTS.append(Part(name + (".R" if pair else ""), bone, right, a, b, tris, **kw))
        if pair:
            flip = np.array([-1, 1, 1], np.float32)
            PARTS.append(Part(name + ".L", bone.replace(".R", ".L"), lambda p: right(p * flip),
                              np.array([-b[0], a[1], a[2]]), np.array([-a[0], b[1], b[2]]), tris, left=True, **kw))
        return fn
    return wrap


def shell(d, lo, hi, outline, r=0.002):
    """The slab of a volume between two offsets, trimmed to an outline."""
    return cut(cut(d - hi, lo - d, r * 0.5), outline, r)


def rim(outline, width, height, soft=0.0012):
    """Raised border just inside an outline."""
    return height * step(-width - soft, -width + soft, outline)


def pad(outline, height, soft=0.0016):
    """Raised (or sunk) panel."""
    return height * step(soft, -soft, outline)


def bolt(s, q, at, normal, r=0.0042, h=0.0016):
    """Countersunk hex fastener. Only the bake sees it."""
    if not fine():
        return
    n = np.asarray(normal, np.float32)
    n = n / np.linalg.norm(n)
    e = q - np.asarray(at, np.float32)
    near = (np.abs(e) < 0.02).all(-1)
    if not near.any():
        return
    e = e[near]
    t = e @ n
    u = np.cross(n, (0.13, 0.98, 0.21) if abs(n[1]) < 0.8 else (1, 0, 0))
    u = (u / np.linalg.norm(u)).astype(np.float32)
    v = np.cross(n, u)
    x, y = e @ u, e @ v
    rad = np.hypot(x, y)
    a = np.arctan2(y, x)
    hexa = rad * np.cos((a + np.pi / 6) % (np.pi / 3) - np.pi / 6) - r
    d = s.d[near]
    # well, then the head inside it, against the surface already there
    well = np.where(rad < r * 1.75, 0.0011 * step(r * 1.75, r * 1.55, rad), 0)
    head = np.where(hexa < 0, (0.0011 + h) * step(0, -0.0009, hexa), 0)
    socket = 0.0014 * step(r * 0.50, r * 0.42, rad)
    ok = np.abs(t) < 0.012
    s.d[near] = np.where(ok, d + well - head + socket, d)
    f = s.f[near]
    f[ok & (hexa < 0)] = BOLT
    s.f[near] = f


def arc(x, f):
    """Compass angle: 0 toward f, positive toward +x."""
    return np.arctan2(x, f)
