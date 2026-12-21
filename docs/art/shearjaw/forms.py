"""Modelling primitives. One metre per unit, X forward, Z up.

Unbound forms are clay and go into the voxel union. Bound forms keep their
section detail, pigment coordinates and joint(s) through the atlas build.
"""

from enum import IntEnum
from math import cos, sin, tau

import bpy
from mathutils import Matrix
from mathutils import Vector as V


class Finish(IntEnum):
    HIDE = 0
    SHELL = 1
    IVORY = 2
    NAIL = 3
    LIP = 4
    GUM = 5
    THROAT = 6
    IRIS = 7
    BRASS = 8
    STEEL = 9
    DARK = 10
    AMBER = 11
    RIDGE = 12
    SOLE = 13
    LUMEN = 14


def mix(a, b, t):
    return a + (b - a) * t


def smooth(x):
    t = min(1.0, max(0.0, x))
    return t * t * (3.0 - 2.0 * t)


def spline(rows, steps=3):
    """Uniform Catmull-Rom through authored sections, including both endpoints."""
    prev = rows[0]
    for i, p in enumerate(rows[:-1]):
        q, end = rows[i + 1], rows[min(i + 2, len(rows) - 1)]
        for j in range(steps):
            t = j / steps
            yield tuple(
                mix(b, c, t * t * (3 - 2 * t)) + 0.5 * t * (1 - t) * ((1 - t) * (c - a) - t * (d - b))
                for a, b, c, d in zip(prev, p, q, end)
            )
        prev = p
    yield rows[-1]


def cross_sections(rows, segments, closed=False, caps=True):
    faces = []
    for i in range(rows - 1):
        for j in range(segments if closed else segments - 1):
            a, b = i * segments + j, i * segments + (j + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    if caps and closed:
        faces.extend((tuple(reversed(range(segments))), tuple(range((rows - 1) * segments, rows * segments))))
    return faces


class Model:
    def __init__(self):
        self.bones = {}
        self.clay = []
        self.parts = {}
        self.sockets = []
        self.nares = []
        self.lids = {}
        self.gaze = {}

    def bone(self, name, a, b, parent=None):
        assert name not in self.bones
        if parent:
            assert parent in self.bones, parent
        self.bones[name] = (V(a), V(b), parent)
        return name

    def mesh(self, name, verts, faces, joint=None, finish=Finish.HIDE, params=None, flip=False):
        data = bpy.data.meshes.new(name)
        data.from_pydata(verts, [], [f[::-1] for f in faces] if flip else faces)
        data.update()
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
        if joint is None:
            self.clay.append(obj)
        else:
            self.bind(obj, joint, finish, params)
        return obj

    def bind(self, obj, joint, finish=Finish.HIDE, params=None):
        # A joint can also be a per-vertex list of {bone:weight} dictionaries.
        if isinstance(joint, str) and joint != "auto":
            assert joint in self.bones, joint
        self.parts[obj] = (joint, finish, params)

    def tube(
        self,
        name,
        rows,
        joint=None,
        finish=Finish.HIDE,
        *,
        guide=(0, 1, 0),
        n=12,
        steps=2,
        relief=None,
        caps=True,
    ):
        """Loft with a parallel-transport frame so hooked nails don't turn inside out."""
        rows = list(spline([(*p[:3], p[3], p[-1]) for p in rows], steps))
        verts, params = [], []
        u = V(guide)
        for i, row in enumerate(rows):
            p = V(row[:3])
            d = (V(rows[min(i + 1, len(rows) - 1)][:3]) - V(rows[max(i - 1, 0)][:3])).normalized()
            if abs(u.dot(d)) > 0.999:
                u = d.orthogonal()
            v = d.cross(u).normalized()
            u = v.cross(d)
            t = i / (len(rows) - 1)
            for k in range(n):
                a = tau * k / n
                radial = u * (max(0.0002, row[3]) * cos(a)) + v * (max(0.0002, row[4]) * sin(a))
                scale = relief(t, a) if relief else 1.0
                verts.append(p + radial * scale)
                params.append((t, cos(a), 0 if finish == Finish.SHELL else sin(a)))
        return self.mesh(name, verts, cross_sections(len(rows), n, True, caps), joint, finish, params)

    def oval(self, name, p, r, joint=None, finish=Finish.HIDE, *, tilt=0, n=14):
        rot = Matrix.Rotation(tilt, 3, "Y")
        rows = []
        for i in range(n // 2 + 1):
            a = -1.54 + 3.08 * i / (n // 2)
            rows.append((*(V(p) + rot @ V((r[0] * sin(a), 0, 0))), r[1] * cos(a), r[2] * cos(a)))
        return self.tube(name, rows, joint, finish, steps=1, n=n)

    def shell(self, name, rows, cols, section, joint, finish=Finish.SHELL, *, flip=False):
        """A folded surface with a separate underside and a closed cutting edge."""
        verts, params, faces = [], [], []
        for side in (1, -1):
            for i in range(rows):
                for j in range(cols):
                    xyz, attr = section(i / (rows - 1), 2 * j / (cols - 1) - 1, side)
                    verts.append(xyz)
                    params.append(attr)
                    if i and j:
                        h = len(verts) - 1
                        f = (h - cols - 1, h - cols, h, h - 1)
                        faces.append(f if side > 0 else f[::-1])
        count = rows * cols
        edge = [
            *range(cols),
            *range(2 * cols - 1, count, cols),
            *range(count - 2, count - cols - 1, -1),
            *range(count - 2 * cols, 0, -cols),
        ]
        for a, b in zip(edge, edge[1:] + edge[:1]):
            faces.append((b, a, a + count, b + count))
        return self.mesh(name, verts, faces, joint, finish, params, flip)

    def lathe(self, name, profile, joint, finish, center, *, axis=(1, 0, 0), n=32, flutes=0, depth=0):
        """Turn a closed radial profile, preserving bores, chamfers and relief."""
        d = V(axis).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        verts, params = [], []
        for i, (t, r) in enumerate(profile):
            for j in range(n):
                a = tau * j / n
                p = V(center) + d * t + (u * cos(a) + v * sin(a)) * (r + depth * cos(flutes * a))
                verts.append(p)
                params.append((t, r, cos(a)))
        faces = cross_sections(len(profile) + 1, n, True, False)
        faces = [tuple(i % len(verts) for i in f) for f in faces]
        obj = self.mesh(name, verts, faces, joint, finish, params)
        for e in obj.data.edges:
            a, b = e.vertices
            if a // n == b // n:
                e.use_edge_sharp = True
        return obj


def select(objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def apply(obj, kind, **settings):
    select([obj])
    mod = obj.modifiers.new(kind, kind)
    for key, val in settings.items():
        setattr(mod, key, val)
    bpy.ops.object.modifier_apply(modifier=mod.name)
