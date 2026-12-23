"""Models the VK-9 in Blender, in Godot's gun space (see anatomy.py).

Imported by bake.py. Every part carries a face attribute "finish" that picks
its paint in the bake.
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import anatomy as A

COAT, STEEL, POLYMER, RUBBER, BRIGHT, PAINT, AMBER, ORANGE, BRASS, BORE = range(10)


class Kit:
    """Collects bevelled solids into one mesh."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.tag = self.bm.faces.layers.int.new("finish")

    def add(self, bm, finish):
        layer = bm.faces.layers.int.get("finish") or bm.faces.layers.int.new("finish")
        for f in bm.faces:
            if f[layer] == 0:
                f[layer] = finish + 1
        me = bpy.data.meshes.new("tmp")
        bm.to_mesh(me)
        bm.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def done(self):
        for f in self.bm.faces:
            f[self.tag] -= 1
            f.smooth = True
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(ob)
        return ob


def bevel(bm, width, segments=2, angle=25):
    if width <= 0:
        return bm
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)]
    bmesh.ops.bevel(bm, geom=edges, offset=width, segments=segments, profile=0.5, affect="EDGES", clamp_overlap=True)
    return bm


def prism(points, lo, hi, axis="z", width=0.001, segments=2):
    """Extrudes a 2D outline. axis "z": points are (x, y). axis "x": points are (z, y)."""
    bm = bmesh.new()
    at = (lambda p, d: (p[0], p[1], d)) if axis == "z" else (lambda p, d: (d, p[1], p[0]))
    a = [bm.verts.new(at(p, lo)) for p in points]
    b = [bm.verts.new(at(p, hi)) for p in points]
    n = len(points)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bevel(bm, width, segments)


def box(lo, hi, width=0.0008, segments=1):
    return prism([(lo[0], lo[1]), (hi[0], lo[1]), (hi[0], hi[1]), (lo[0], hi[1])], lo[2], hi[2], "z", width, segments)


def tube(z0, z1, rings, y=A.BORE_Y, seg=20, cap=True):
    """Lathe about the bore: rings are (z, radius)."""
    bm = bmesh.new()
    rows = []
    for z, r in rings:
        rows.append([bm.verts.new((math.cos(2 * math.pi * k / seg) * r, y + math.sin(2 * math.pi * k / seg) * r, z)) for k in range(seg)])
    for a, b in zip(rows, rows[1:]):
        for k in range(seg):
            bm.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
    if cap:
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def pin(at, r, length, seg=12, width=0.0004):
    """A cylinder along X centred on `at`."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=length,
                          matrix=Matrix.Translation(at) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
    return bevel(bm, width, 1, 60)


def strip(points, half, thick, width=0.0006):
    """A flat band of `half` width in X along a (z, y) path."""
    p = [Vector(q) for q in points]
    out, inn = [], []
    for i in range(len(p)):
        t = (p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]).normalized()
        n = Vector((-t.y, t.x)) * thick / 2
        out.append(p[i] + n)
        inn.append(p[i] - n)
    return prism([tuple(q) for q in out + inn[::-1]], -half, half, "x", width, 1)


def cut(ob_bm, tools, finish=STEEL):
    """Exact boolean subtraction. Cut faces take `finish`."""
    def link(bm, name, tag):
        layer = bm.faces.layers.int.get("finish") or bm.faces.layers.int.new("finish")
        for f in bm.faces:
            f[layer] = tag if tag else f[layer]
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        return ob
    a = link(ob_bm, "cut_a", 0)
    for t in tools:
        b = link(t, "cut_b", finish + 1)
        m = a.modifiers.new("cut", "BOOLEAN")
        m.operation, m.solver, m.object = "DIFFERENCE", "EXACT", b
        bpy.context.view_layer.objects.active = a
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(b)
    bm = bmesh.new()
    bm.from_mesh(a.data)
    bpy.data.objects.remove(a)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
    return bm


def octagon(hx, y0, y1, low, high):
    """Outline with separate chamfers at the bottom and top."""
    return [(-hx + low, y0), (hx - low, y0), (hx, y0 + low), (hx, y1 - high), (hx - high, y1), (-hx + high, y1), (-hx, y1 - high), (-hx, y0 + low)]


def mirrored(f, *args, **kw):
    return [f(1, *args, **kw), f(-1, *args, **kw)]


def words(kit, text, size, z, y, x, finish=PAINT, left=True):
    """Flat lettering on a side of the receiver, reading toward the stock on the left."""
    cu = bpy.data.curves.new("text", "FONT")
    cu.body, cu.size, cu.resolution_u = text, size, 2
    cu.space_character = 1.12
    ob = bpy.data.objects.new("text", cu)
    bpy.context.collection.objects.link(ob)
    me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    bm = bmesh.new()
    bm.from_mesh(me)
    bpy.data.objects.remove(ob)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.05, verts=bm.verts[:], edges=bm.edges[:])
    s = 1 if left else -1
    for v in bm.verts:
        v.co = Vector((x, y + v.co.y, z + s * v.co.x))
    bm.normal_update()
    want = Vector((-s, 0, 0))
    for f in bm.faces:
        if f.normal.dot(want) < 0:
            f.normal_flip()
    kit.add(bm, finish)


def body():
    k = Kit("Body")
    g = A.GUARD
    y0, y1 = g["center_y"] - g["half"][1], g["center_y"] + g["half"][1]
    z0, z1 = g["z"]
    h = A.HANDLE
    kz, ky, tr = h["knob"][2], h["knob"][1], h["travel"]
    # upper receiver, with the handle's slot on the left and the port on the right
    upper = prism([(-0.0180, 0.000), (-0.0215, 0.005), (-0.0215, 0.0425), (-0.0140, 0.0560), (0.0140, 0.0560), (0.0215, 0.0425), (0.0215, 0.005), (0.0180, 0.000)],
                  -0.165, 0.095, "z", 0.0013, 2)
    cuts = [box((-0.030, ky - 0.0058, kz - 0.0095), (-0.0125, ky + 0.0058, kz + tr + 0.0095), 0.0012, 1),
            box((0.0125, 0.0225, -0.096), (0.030, 0.0420, -0.040), 0.0015, 1)]
    for i in range(4):  # shallow panel cuts behind the slot
        z = 0.004 + i * 0.012
        for s in (-1, 1):
            cuts.append(prism([(z, 0.0125), (z + 0.0052, 0.0125), (z + 0.0125, 0.0380), (z + 0.0073, 0.0380)], min(s * 0.0203, s * 0.03), max(s * 0.0203, s * 0.03), "x", 0))
    upper = cut(upper, cuts[:1], BORE)
    upper = cut(upper, cuts[1:2], BORE)
    k.add(cut(upper, cuts[2:], STEEL), COAT)
    # charging-handle track lip and port lip
    k.add(box((-0.0226, ky - 0.0088, kz - 0.012), (-0.0205, ky - 0.0062, kz + tr + 0.012), 0.0004), STEEL)
    k.add(box((-0.0226, ky + 0.0062, kz - 0.012), (-0.0205, ky + 0.0086, kz + tr + 0.012), 0.0004), STEEL)
    k.add(prism([(-0.098, 0.0200), (-0.038, 0.0200), (-0.036, 0.0222), (-0.100, 0.0222)], 0.0210, 0.0236, "x", 0.0005, 1), STEEL)
    # case deflector
    k.add(prism([(-0.036, 0.022), (-0.018, 0.026), (-0.020, 0.036), (-0.036, 0.042)], 0.0205, 0.0262, "x", 0.0012, 1), COAT)
    # rail
    k.add(box((-0.0084, 0.0545, -0.398), (0.0084, 0.0600, 0.086), 0.0005), STEEL)
    z = -0.394
    while z < 0.080:
        if not (-0.391 < z + 0.003 < -0.358 or 0.036 < z + 0.003 < 0.074):
            k.add(prism([(-0.0088, 0.0590), (-0.0106, 0.0608), (-0.0106, 0.0620), (-0.0088, 0.0642), (0.0088, 0.0642), (0.0106, 0.0620), (0.0106, 0.0608), (0.0088, 0.0590)], z, z + 0.0054, "z", 0), STEEL)
        z += 0.0102
    # lower receiver
    k.add(prism([(-0.070, 0.003), (-0.070, -0.031), (0.050, -0.031), (0.084, -0.014), (0.093, 0.000), (0.093, 0.003)], -0.0168, 0.0168, "x", 0.0014, 2), COAT)
    k.add(prism([(-0.063, -0.004), (-0.063, -0.026), (0.036, -0.026), (0.050, -0.016), (0.050, -0.004)], -0.0178, 0.0178, "x", 0.0010, 1), COAT)
    # magazine well: walls round an open throat, leaning with the magazine
    r, o = A.mag_frame()
    m = Matrix(np.vstack([np.column_stack([r, o]), [0, 0, 0, 1]]).tolist())
    hx, hz = A.WELL["half"][0] - 0.0006, A.WELL["half"][1] - 0.0010
    well = prism(octagon(hx, -hz, hz, 0.005, 0.005), -0.052, 0.012, "z", 0.0012, 2)
    turn = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # (x, z, y) -> (x, y, z)
    bmesh.ops.transform(well, matrix=turn, verts=well.verts[:])
    lip = prism(octagon(hx + 0.0016, -hz - 0.0016, hz + 0.0016, 0.006, 0.006), -0.0535, -0.0450, "z", 0.0012, 2)
    bmesh.ops.transform(lip, matrix=turn, verts=lip.verts[:])
    throat = lambda: prism(octagon(A.MAG["half"][0] + 0.0011, -A.MAG["half"][1] - 0.0011, A.MAG["half"][1] + 0.0011, 0.004, 0.004), -0.06, -0.003, "z", 0)
    for bm, finish in ((well, COAT), (lip, COAT)):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        t = throat()
        bmesh.ops.transform(t, matrix=turn, verts=t.verts[:])
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        bm = cut(bm, [t], BORE)
        bmesh.ops.transform(bm, matrix=m, verts=bm.verts[:])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        k.add(bm, finish)
    # trigger group
    k.add(strip([(-0.066, -0.030), (-0.063, -0.052), (-0.054, -0.0605), (-0.022, -0.0620), (-0.004, -0.0540), (0.004, -0.0400), (0.006, -0.030)], 0.0055, 0.0030), COAT)
    k.add(strip([(-0.0215, -0.030), (-0.0265, -0.038), (-0.0280, -0.046), (-0.0255, -0.0535)], 0.0038, 0.0042), BRIGHT)
    # pistol grip
    a, b = np.array(A.GRIP["top"]) + [0, 0.004, 0], np.array(A.GRIP["bottom"])
    rr = A.frame(a - b, (0, 0, 1))
    rows = [(0.0, 0.97, 0.96), (0.14, 0.92, 0.92), (0.34, 0.99, 0.98), (0.58, 1.02, 1.03), (0.80, 0.97, 0.97), (0.95, 1.02, 1.05), (1.0, 0.93, 0.97)]
    bm = bmesh.new()
    ring = []
    hx, hz = A.GRIP["half"]
    for t, sx, sz in rows:
        c = a * (1 - t) + b * t
        row = []
        for i in range(18):
            w = 2 * math.pi * i / 18
            x, z = math.cos(w), math.sin(w)
            e = 2 / 2.7
            q = np.array([math.copysign(abs(x) ** e, x) * hx * sx, 0, math.copysign(abs(z) ** e, z) * hz * sz])
            row.append(bm.verts.new((c + rr @ q).tolist()))
        ring.append(row)
    for p, q in zip(ring, ring[1:]):
        for i in range(18):
            bm.faces.new((p[i], p[(i + 1) % 18], q[(i + 1) % 18], q[i]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    k.add(bm, POLYMER)
    k.add(strip([(0.006, -0.032), (0.030, -0.031), (0.050, -0.029), (0.0585, -0.021)], 0.0125, 0.0070, 0.0012), POLYMER)
    # stock
    k.add(tube(0, 0, [(0.090, 0.0128), (0.092, 0.0142), (0.096, 0.0142), (0.098, 0.0128), (0.160, 0.0128)], 0.024, 16), STEEL)
    stock = prism([(0.140, 0.043), (0.255, 0.045), (0.270, 0.041), (0.270, -0.080), (0.257, -0.085), (0.240, -0.052), (0.196, -0.010), (0.140, 0.002)], -0.0140, 0.0140, "x", 0.0024, 3)
    stock = cut(stock, [prism([(0.206, 0.006), (0.254, 0.006), (0.254, -0.046), (0.247, -0.046)], -0.03, 0.03, "x", 0),
                        box((-0.03, 0.028, 0.150), (-0.0128, 0.034, 0.235), 0.0004), box((0.0128, 0.028, 0.150), (0.03, 0.034, 0.235), 0.0004)], POLYMER)
    k.add(stock, POLYMER)
    k.add(prism([(0.2695, 0.042), (0.279, 0.038), (0.281, -0.076), (0.2695, -0.082)], -0.0150, 0.0150, "x", 0.0018, 2), RUBBER)
    # handguard: coated upper, polymer lower shell with a hand stop
    top = prism(octagon(g["half"][0] - 0.0008, 0.020, y1 + 0.0075, 0.0005, 0.0105), z0 + 0.003, z1 - 0.001, "z", 0.0011, 2)
    slots = []
    for zc in (-0.212, -0.274, -0.336):
        for s in (-1, 1):
            x = sorted((s * 0.0190, s * 0.03))
            slots.append(prism([(zc - 0.024, 0.0325), (zc - 0.021, 0.0290), (zc + 0.021, 0.0290), (zc + 0.024, 0.0325), (zc + 0.021, 0.0360), (zc - 0.021, 0.0360)], x[0], x[1], "x", 0))
    k.add(cut(top, slots, BORE), COAT)
    k.add(prism(octagon(g["half"][0], y0, 0.0235, g["corner"], 0.0022), z0, z1 - 0.0025, "z", 0.0018, 3), POLYMER)
    k.add(prism([(z0 + 0.004, y0 + 0.001), (z0 + 0.030, y0 + 0.001), (z0 + 0.021, y0 - 0.013), (z0 + 0.009, y0 - 0.015)], -0.0095, 0.0095, "x", 0.0020, 2), POLYMER)
    for s in (-1, 1):  # shell screws
        for z in (z0 + 0.012, z1 - 0.016):
            k.add(pin((s * g["half"][0], 0.0145, z), 0.0030, 0.0016, 10), STEEL)
    # barrel, gas block, brake
    k.add(tube(0, 0, [(-0.400, 0.0090), (-0.456, 0.0090)], seg=16, cap=False), STEEL)
    k.add(box((-0.0105, 0.006, -0.424), (0.0105, 0.045, -0.4045), 0.0016, 2), STEEL)
    brake = tube(0, 0, [(-0.4460, 0.0106), (-0.4485, 0.0126), (-0.4990, 0.0126), (-0.5020, 0.0108)], seg=20)
    ports = [box((-0.02, A.BORE_Y - 0.0045, z - 0.0028), (0.02, A.BORE_Y + 0.0060, z + 0.0028), 0.0006) for z in (-0.4600, -0.4725, -0.4850)]
    k.add(cut(brake, ports + [tube(0, 0, [(-0.51, 0.0052), (-0.452, 0.0052)], seg=12)], BORE), STEEL)
    # rear sight: ghost ring on a stem between low wings, all of it as thin as
    # still reads, because it hangs in front of whatever is being aimed at
    k.add(box((-0.0112, 0.0590, 0.0385), (0.0112, 0.0705, 0.0715), 0.0012, 2), STEEL)
    k.add(prism([(-0.0050, 0.069), (0.0050, 0.069), (0.0017, 0.0765), (0.0014, 0.0950), (-0.0014, 0.0950), (-0.0017, 0.0765)], 0.0530, 0.0575, "z", 0.0004, 1), STEEL)
    for s in (-1, 1):
        x = sorted((s * 0.0106, s * 0.0126))
        k.add(prism([(0.0410, 0.066), (0.0690, 0.066), (0.0620, 0.0790), (0.0500, 0.0790)], x[0], x[1], "x", 0.0006, 1), STEEL)
    ringm = tube(0, 0, [(0.0531, 0.0094), (0.0526, 0.0098), (0.0526, 0.0106), (0.0531, 0.0110), (0.0573, 0.0110), (0.0578, 0.0106), (0.0578, 0.0098), (0.0573, 0.0094), (0.0531, 0.0094)], A.SIGHT_Y, 32, False)
    bmesh.ops.remove_doubles(ringm, verts=ringm.verts[:], dist=1e-6)
    bmesh.ops.recalc_face_normals(ringm, faces=ringm.faces[:])
    k.add(ringm, STEEL)
    # front sight: post in a pair of swept ears
    k.add(box((-0.0100, 0.0590, -0.3900), (0.0100, 0.0690, -0.3600), 0.0012, 2), STEEL)
    k.add(prism([(-0.0022, 0.068), (0.0022, 0.068), (0.0017, 0.1068), (-0.0017, 0.1068)], -0.3775, -0.3725, "z", 0.0003, 1), STEEL)
    for s in (-1, 1):
        ear = [(0.0070, 0.0670), (0.0092, 0.0670), (0.0144, 0.0870), (0.0140, 0.0990), (0.0116, 0.1055), (0.0106, 0.1049), (0.0125, 0.0985), (0.0128, 0.0880)]
        k.add(prism([(s * x, y) for x, y in ear], -0.3800, -0.3700, "z", 0.0005, 1), STEEL)
    # controls and hardware
    for z, y in ((-0.056, -0.0150), (0.074, -0.0050)):
        k.add(pin((0, y, z), 0.0040, 0.0372), STEEL)
    k.add(pin((0, -0.0140, 0.0200), 0.0056, 0.0378), STEEL)
    k.add(prism([(0.0200, -0.0172), (0.0200, -0.0108), (0.0010, -0.0085), (-0.0010, -0.0120)], -0.0212, -0.0180, "x", 0.0008, 1), STEEL)
    k.add(prism([(-0.0560, 0.0000), (-0.0470, 0.0000), (-0.0470, 0.0140), (-0.0510, 0.0190), (-0.0560, 0.0190)], -0.0238, -0.0210, "x", 0.0008, 1), STEEL)
    k.add(pin((0.0180, -0.0200, -0.0560), 0.0048, 0.0060), STEEL)
    words(k, "VK-9", 0.0150, -0.0480, -0.0215, -0.01792)
    words(k, "VERDANT HOLD", 0.0064, 0.0345, 0.0072, -0.02162)
    k.add(box((-0.02165, 0.0040, -0.1580), (-0.0214, 0.0066, -0.1000), 0), ORANGE)
    return k.done()


def magazine():
    k = Kit("Magazine")
    hx, hz = A.MAG["half"]
    n = A.MAG["length"]
    c = A.MAG["corner"]
    bm = bmesh.new()
    rows = [(0.0, 1.0), (0.052, 1.0)]
    for i in range(6):  # grip ribs
        y = 0.066 + i * 0.0155
        rows += [(y, 1.0), (y + 0.0022, 0.0), (y + 0.0060, 0.0), (y + 0.0082, 1.0)]
    rows.append((n - 0.012, 1.0))
    outline = []
    for sx, sz, w0 in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)):
        for j in range(4):
            w = (w0 + j / 3) * math.pi / 2
            outline.append((sx * (hx - c) + c * math.cos(w), sz * (hz - c) + c * math.sin(w)))
    ring = []
    for y, full in rows:
        d = 0.0 if full else 0.0010
        ring.append([bm.verts.new((x - math.copysign(d, x), -y, z - math.copysign(d, z))) for x, z in outline])
    for p, q in zip(ring, ring[1:]):
        for i in range(len(outline)):
            bm.faces.new((p[i], p[(i + 1) % len(outline)], q[(i + 1) % len(outline)], q[i]))
    bm.faces.new(ring[0])
    bm.faces.new(ring[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    k.add(bm, POLYMER)
    k.add(box((-hx - 0.0016, -n, -hz - 0.0026), (hx + 0.0016, -n + 0.0135, hz + 0.0026), 0.0022, 2), RUBBER)
    k.add(box((-hx - 0.0019, -n + 0.0050, -hz + 0.010), (hx + 0.0019, -n + 0.0085, hz - 0.010), 0.0004), ORANGE)
    # feed lips
    for s in (-1, 1):
        x = sorted((s * 0.0046, s * 0.0100))
        k.add(prism([(-0.026, -0.002), (0.022, -0.002), (0.022, 0.0050), (-0.018, 0.0050)], x[0], x[1], "x", 0.0010, 1), STEEL)
    # witness window with the stack behind it
    for s in (-1, 1):
        x = sorted((s * (hx - 0.002), s * (hx + 0.00035)))
        k.add(box((x[0], -0.150, 0.0085), (x[1], -0.068, 0.0160), 0.0003), AMBER)
    return k.done()


def handle():
    k = Kit("Handle")
    x, y, z = A.HANDLE["knob"]
    hx, hy, hz = A.HANDLE["half"]
    k.add(box((-0.0162, y - 0.0050, z - 0.0085), (0.0162, y + 0.0050, z + 0.086), 0.0008, 1), BRIGHT)
    k.add(box((x - 0.002, y - 0.0034, z - 0.0056), (-0.0140, y + 0.0034, z + 0.0056), 0.0010, 1), STEEL)
    knob = prism([(z - hz, y - hy), (z + hz, y - hy), (z + hz, y + hy), (z - hz, y + hy)], x - hx, x + hx, "x", 0.0026, 3)
    k.add(knob, RUBBER)
    k.add(prism([(z - hz - 0.0005, y - hy - 0.0005), (z + hz + 0.0005, y - hy - 0.0005), (z + hz + 0.0005, y + hy + 0.0005), (z - hz - 0.0005, y + hy + 0.0005)], x + 0.0028, x + 0.0052, "x", 0.0024, 2), ORANGE)
    return k.done()


def cartridge():
    """The top round in the lips, in magazine space: a caseless block and its bullet."""
    k = Kit("Round")
    for bm, finish in ((tube(0, 0, [(0.021, 0.0040), (0.0205, 0.0046), (-0.010, 0.0046), (-0.012, 0.0042)], 0.0016, 12), POLYMER),
                       (tube(0, 0, [(-0.011, 0.0040), (-0.019, 0.0032), (-0.0255, 0.0010)], 0.0016, 12), BRIGHT)):
        k.add(bm, finish)
    return k.done()


def dots():
    """Tritium: the aiming point on the post and a pair beside the ring."""
    k = Kit("Dots")
    def disc(x, y, z, r, seg):
        bm = bmesh.new()
        c = [bm.verts.new((x + r * math.cos(2 * math.pi * i / seg), y + r * math.sin(2 * math.pi * i / seg), z)) for i in range(seg)]
        f = bm.faces.new(c)
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        return bm
    k.add(disc(0, A.SIGHT_Y, -0.37225, 0.0015, 12), PAINT)
    for s in (-1, 1):
        k.add(disc(s * 0.0102, A.SIGHT_Y, 0.05790, 0.0006, 8), PAINT)
    return k.done()


def build():
    return dict(Body=body(), Magazine=magazine(), Handle=handle(), Round=cartridge(), Dots=dots())
