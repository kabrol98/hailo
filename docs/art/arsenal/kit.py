"""Solids the human guns are put together from, on top of the VK-9's (docs/art/vk9/gun.py).

Gun space, metres: -Z along the bore, Y up. Every gun has the VK-9's pistol grip in the same place, and a fore
end of the same section where the left hand goes, so the grasps solved for the VK-9 hold all of them.
"""
import math
import sys
from pathlib import Path

import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "vk9"))
import anatomy as A  # noqa: E402
import gun  # noqa: E402
from gun import AMBER, BORE, BRASS, BRIGHT, COAT, ORANGE, PAINT, POLYMER, RUBBER, STEEL  # noqa: E402,F401
from gun import Kit, bevel, box, cut, octagon, pin, prism, strip, tube, words  # noqa: E402,F401

CERAMIC, RED, COPPER, OLIVE, WALNUT, GRAPHITE, SAND, BLUED, LENS, GREY = range(10, 20)
# albedo, metal, rough, edge albedo, edge metal, edge rough, edge strength (docs/art/vk9/bake.py)
FINISH = {
    CERAMIC: ((0.50, 0.50, 0.47), 0.0, 0.42, (0.17, 0.17, 0.17), 0.5, 0.45, 0.45),
    RED: ((0.36, 0.045, 0.022), 0.10, 0.44, (0.40, 0.38, 0.36), 0.90, 0.34, 0.80),
    COPPER: ((0.60, 0.27, 0.13), 1.0, 0.30, (0.78, 0.45, 0.28), 1.0, 0.20, 0.55),
    OLIVE: ((0.112, 0.128, 0.062), 0.10, 0.56, (0.34, 0.34, 0.32), 0.85, 0.36, 0.75),
    WALNUT: ((0.150, 0.062, 0.026), 0.0, 0.48, (0.30, 0.15, 0.07), 0.0, 0.42, 0.45),
    GRAPHITE: ((0.050, 0.056, 0.064), 0.35, 0.44, (0.30, 0.31, 0.33), 0.90, 0.30, 0.75),
    SAND: ((0.300, 0.225, 0.130), 0.05, 0.58, (0.36, 0.35, 0.32), 0.80, 0.38, 0.70),
    BLUED: ((0.105, 0.085, 0.120), 0.90, 0.30, (0.45, 0.36, 0.28), 1.0, 0.22, 0.60),
    LENS: ((0.012, 0.020, 0.030), 0.0, 0.06, (0.02, 0.03, 0.04), 0.0, 0.06, 0.0),
    GREY: ((0.200, 0.215, 0.215), 0.15, 0.50, (0.42, 0.42, 0.41), 0.90, 0.32, 0.75),
}


def section(hx, y0, y1, c, n=3):
    """A rectangle with rounded corners, n points each. c: one radius, or (lower, upper)."""
    lo, hi = c if isinstance(c, tuple) else (c, c)
    out = []
    for sx, y, r, a in ((1, y0, lo, -90), (1, y1, hi, 0), (-1, y1, hi, 90), (-1, y0, lo, 180)):
        r = min(r, hx * 0.98, (y1 - y0) * 0.49)
        cx, cy = sx * (hx - r), y + (r if y == y0 else -r)
        for i in range(n):
            w = math.radians(a + 90 * i / (n - 1))
            out.append((cx + r * math.cos(w), cy + r * math.sin(w)))
    return out


def loft(rows, width=0.0012, n=3, segments=2):
    """A body through cross sections: (z, half width, bottom, top, corner) rows from front to back."""
    bm = bmesh.new()
    ring = [[bm.verts.new((x, y, r[0])) for x, y in section(*r[1:5], n=n)] for r in rows]
    k = len(ring[0])
    for a, b in zip(ring, ring[1:]):
        for i in range(k):
            bm.faces.new((a[i], b[i], b[(i + 1) % k], a[(i + 1) % k]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bevel(bm, width, segments, 38)


def lathe(rings, y=A.BORE_Y, x=0.0, seg=24, cap=True):
    """Turned about an axis along Z: (z, radius) rings. Repeated points make a hard edge."""
    bm = tube(0, 0, rings, y, seg, cap)
    if x:
        bmesh.ops.translate(bm, vec=(x, 0, 0), verts=bm.verts[:])
    return bm


def hollow(z0, z1, ro, ri, y=A.BORE_Y, x=0.0, seg=24, lip=0.0008):
    """A pipe: open at both ends."""
    bm = lathe([(z0 + lip, ri), (z0, ri + lip), (z0, ro - lip), (z0 + lip, ro), (z1 - lip, ro), (z1, ro - lip), (z1, ri + lip), (z1 - lip, ri), (z0 + lip, ri)], y, x, seg, False)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def upright(rings, x, z, seg=20):
    """Turned about an axis along Y: (y, radius) rings."""
    bm = lathe(rings, 0.0, 0.0, seg)
    bmesh.ops.transform(bm, matrix=Matrix(((1, 0, 0, x), (0, 0, 1, 0), (0, -1, 0, z), (0, 0, 0, 1))), verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def hose(path, r, seg=10, n=8):
    """A round hose through (x, y, z) knots."""
    p = [Vector(q) for q in path]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    line = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(n):
            t = i / n
            line.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    line.append(p[-2])
    bm = bmesh.new()
    side = Vector((0.3, 0.9, 0.2))
    ring = []
    for i, q in enumerate(line):
        t = (line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]).normalized()
        u = (side - t * side.dot(t)).normalized()
        side = u
        v = t.cross(u)
        ring.append([bm.verts.new(q + (u * math.cos(2 * math.pi * k / seg) + v * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for a, b in zip(ring, ring[1:]):
        for k in range(seg):
            bm.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def moved(bm, at=(0, 0, 0), roll=0.0, about=None):
    """Turned `roll` radians about the bore line through `about` (x, y), then moved."""
    c = Vector((*(about or (0, 0)), 0))
    m = Matrix.Translation(Vector(at) + c) @ Matrix.Rotation(roll, 4, "Z") @ Matrix.Translation(-c)
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    return bm


def leaned(bm, angle, at):
    """Turned about X (a magazine's lean), then moved."""
    m = Matrix.Translation(at) @ Matrix.Rotation(angle, 4, "X")
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
    return bm


def slots(at, long, tall, x0, x1, lean=0.0):
    """Cutters for the same slot on both flanks. at: (z, y) centres."""
    out = []
    for z, y in at:
        r = tall / 2
        pts = [(-long / 2, 0), (-long / 2 + r * 0.6, -r), (long / 2 - r * 0.6, -r), (long / 2, 0), (long / 2 - r * 0.6, r), (-long / 2 + r * 0.6, r)]
        pts = [(z + a * math.cos(lean) - b * math.sin(lean), y + a * math.sin(lean) + b * math.cos(lean)) for a, b in pts]
        for s in (-1, 1):
            out.append(prism(pts, *sorted((s * x0, s * x1)), "x", 0))
    return out


def screw(k, x, y, z, r=0.0032, finish=STEEL):
    """A socket head standing 1 mm off a flank at x."""
    s = 1 if x > 0 else -1
    k.add(cut(pin((x, y, z), r, 0.0024, 12), [pin((x + s * 0.0010, y, z), r * 0.5, 0.0016, 6, 0)], BORE), finish)


def rail(k, z0, z1, y, half=0.0106, finish=STEEL):
    """Cross-slotted sight rail, its top at y + 0.0097."""
    k.add(box((-half * 0.8, y, z0), (half * 0.8, y + 0.0055, z1), 0.0005), finish)
    z = z0 + 0.002
    while z < z1 - 0.006:
        k.add(prism([(-half * 0.83, y + 0.0045), (-half, y + 0.0063), (-half, y + 0.0075), (-half * 0.83, y + 0.0097), (half * 0.83, y + 0.0097), (half, y + 0.0075), (half, y + 0.0063), (half * 0.83, y + 0.0045)], z, z + 0.0054, "z", 0), finish)
        z += 0.0102


def handle(k, finish=POLYMER, guard=COAT, front=-0.066):
    """The VK-9's pistol grip, trigger and guard."""
    z = front
    k.add(strip([(z, -0.030), (z + 0.003, -0.052), (z + 0.012, -0.0605), (-0.022, -0.0620), (-0.004, -0.0540), (0.004, -0.0400), (0.006, -0.030)], 0.0055, 0.0030), guard)
    k.add(strip([(-0.0215, -0.030), (-0.0265, -0.038), (-0.0280, -0.046), (-0.0255, -0.0535)], 0.0038, 0.0042), BRIGHT)
    a, b = np.array(A.GRIP["top"]) + [0, 0.004, 0], np.array(A.GRIP["bottom"])
    rr = A.frame(a - b, (0, 0, 1))
    hx, hz = A.GRIP["half"]
    bm = bmesh.new()
    ring = []
    for t, sx, sz in [(0.0, 0.97, 0.96), (0.14, 0.92, 0.92), (0.34, 0.99, 0.98), (0.58, 1.02, 1.03), (0.80, 0.97, 0.97), (0.95, 1.02, 1.05), (1.0, 0.93, 0.97)]:
        c = a * (1 - t) + b * t
        row = []
        for i in range(18):
            w = 2 * math.pi * i / 18
            x, zz = math.cos(w), math.sin(w)
            e = 2 / 2.7
            row.append(bm.verts.new((c + rr @ np.array([math.copysign(abs(x) ** e, x) * hx * sx, 0, math.copysign(abs(zz) ** e, zz) * hz * sz])).tolist()))
        ring.append(row)
    for p, q in zip(ring, ring[1:]):
        for i in range(18):
            bm.faces.new((p[i], p[(i + 1) % 18], q[(i + 1) % 18], q[i]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    k.add(bm, finish)


def guard(k, z0, z1, finish=POLYMER, top=0.0235, y=0.0):
    """The lower shell of a fore end, the section the left hand was solved on."""
    k.add(prism(octagon(0.0235, -0.012 + y, top + y, 0.011, 0.0022), z0, z1, "z", 0.0018, 3), finish)


def clip(half, length, finish=POLYMER, foot=RUBBER, mark=ORANGE, ribs=True, corner=0.005):
    """A box magazine from its lips at the origin down to -length."""
    k = Kit("Action")
    hx, hz = half
    k.add(prism(octagon(hx, -hz, hz, corner, corner), 0, length, "z", 0.0010, 2), finish)
    bm = bmesh.new()
    bm.from_mesh(_mesh(k))
    k = Kit("Action")
    bmesh.ops.transform(bm, matrix=Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))), verts=bm.verts[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if ribs:
        n = int((length - 0.075) / 0.0145)
        cuts = []
        for i in range(n):
            y = -0.055 - i * 0.0145
            for s in (-1, 1):
                cuts.append(box((min(s * (hx - 0.0011), s * (hx + 0.01)), y - 0.0024, -hz + 0.006), (max(s * (hx - 0.0011), s * (hx + 0.01)), y + 0.0024, hz - 0.006), 0))
        bm = cut(bm, cuts, finish)
    k.add(bm, finish)
    k.add(box((-hx - 0.0016, -length - 0.001, -hz - 0.0024), (hx + 0.0016, -length + 0.0120, hz + 0.0024), 0.0022, 2), foot)
    k.add(box((-hx - 0.0019, -length + 0.0045, -hz + 0.010), (hx + 0.0019, -length + 0.0078, hz - 0.010), 0.0004), mark)
    for s in (-1, 1):
        x = sorted((s * hx * 0.4, s * hx * 0.87))
        k.add(prism([(-hz * 0.85, -0.002), (hz * 0.73, -0.002), (hz * 0.73, 0.0050), (-hz * 0.6, 0.0050)], x[0], x[1], "x", 0.0008, 1), STEEL)
    k.add(moved(lathe([(hz * 0.65, 0.0036), (-hz * 0.2, 0.0036), (-hz * 0.45, 0.0032), (-hz * 0.85, 0.0008)], 0.0024, 0, 10)), BRASS)
    return k


def _mesh(k):
    import bpy
    me = bpy.data.meshes.new("tmp")
    layer = k.bm.faces.layers.int["finish"]
    for f in k.bm.faces:
        f[layer] = 0
    k.bm.to_mesh(me)
    return me


def ring_sight(k, z, y0, finish=STEEL, sight=A.SIGHT_Y):
    """The VK-9's ghost ring on a stem that starts at y0."""
    k.add(prism([(-0.0050, y0), (0.0050, y0), (0.0017, y0 + 0.007), (0.0014, sight - 0.0100), (-0.0014, sight - 0.0100), (-0.0017, y0 + 0.007)], z, z + 0.0045, "z", 0.0004, 1), finish)
    k.add(hollow(z - 0.0004, z + 0.0048, 0.0110, 0.0094, sight, 0, 32, 0.0004), finish)


def post_sight(k, z, y0, finish=STEEL, sight=A.SIGHT_Y):
    k.add(box((-0.0085, y0 - 0.002, z - 0.012), (0.0085, y0 + 0.006, z + 0.012), 0.0012, 2), finish)
    k.add(prism([(-0.0022, y0 + 0.004), (0.0022, y0 + 0.004), (0.0015, sight), (-0.0015, sight)], z - 0.0025, z + 0.0025, "z", 0.0003, 1), finish)
    for s in (-1, 1):
        ear = [(0.0062, y0 + 0.004), (0.0084, y0 + 0.004), (0.0128, sight - 0.016), (0.0122, sight - 0.004), (0.0104, sight), (0.0108, sight - 0.014)]
        k.add(prism([(s * x, y) for x, y in ear], z - 0.0045, z + 0.0045, "z", 0.0005, 1), finish)


def window_sight(k, z, y0, finish=GRAPHITE, sight=A.SIGHT_Y, hx=0.0195, up=0.0165):
    """An open reflex sight: a thin frame round the aiming point, on a base at y0."""
    y1, lo = sight + up, sight - up
    k.add(loft([(z - 0.030, 0.0135, y0, y0 + 0.010, 0.002), (z - 0.022, 0.0165, y0, lo + 0.001, 0.003), (z + 0.016, 0.0165, y0, lo + 0.001, 0.003), (z + 0.026, 0.0140, y0, lo - 0.005, 0.003)], 0.0010), finish)
    outer = [(-hx, lo - 0.004), (hx, lo - 0.004), (hx + 0.0008, y1 - 0.007), (hx - 0.006, y1), (-hx + 0.006, y1), (-hx - 0.0008, y1 - 0.007)]
    inner = [(-hx + 0.0020, lo + 0.0006), (hx - 0.0020, lo + 0.0006), (hx - 0.0014, y1 - 0.0078), (hx - 0.0068, y1 - 0.0018), (-hx + 0.0068, y1 - 0.0018), (-hx + 0.0014, y1 - 0.0078)]
    k.add(cut(prism(outer, z - 0.020, z - 0.006, "z", 0.0007, 2), [prism(inner, z - 0.03, z + 0.01, "z", 0)], STEEL), finish)
    k.add(pin((0.0165, lo - 0.006, z + 0.004), 0.0050, 0.0060, 14), STEEL)
