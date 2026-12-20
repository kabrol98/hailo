"""Living tissue and worn scutes. Z up, X forward. Dimensions in metres."""

from contextlib import contextmanager
from math import cos, pi, sin, tau

import bmesh
import bpy
import numpy as np
from forms import Finish as F
from forms import Model, apply, select, smooth, spline
from mathutils import Vector as V
from skin import xyz

SIDES = ((-1, ".R"), (1, ".L"))
APEX = ("brood_mother", "rime", "lancer_spire", "colossus", "spine")
ROLES = ("trooper", "bulwark", "lancer", "howler", "sentry") + APEX
NAMES = (
    "Cleftcrest",
    "Cragback",
    "Needlewing",
    "Reedcall",
    "Bellmaw",
    "BroodMother",
    "Rime",
    "LancerSpire",
    "Colossus",
    "Spine",
)
UP = V((0, 0, 1))
X = V((1, 0, 0))
Y = V((0, 1, 0))


def axial(p, axis, amount):
    return V(p) + V(axis).normalized() * amount


def chain(m, names, widths):
    """Feather skin weights through the bisector of each flexing joint."""

    def bind(co):
        weights = np.zeros((len(co), len(names)))
        weights[:, 0] = 1
        for j, (a, b, w) in enumerate(zip(names, names[1:], widths)):
            start, joint = m.bones[a][:2]
            end = m.bones[b][1]
            normal = ((joint - start).normalized() + (end - joint).normalized()).normalized()
            t = np.clip(0.5 + ((co - np.array(joint)) @ np.array(normal)) / (2 * w), 0, 1)
            t = t * t * (3 - 2 * t)
            weights[:, j + 1] = weights[:, j] * t
            weights[:, j] *= 1 - t
        return [{n: float(v) for n, v in zip(names, row) if v > 1.0e-5} for row in weights]

    return bind


class Creature(Model):
    def __init__(self, kind, draft):
        super().__init__()
        self.kind = kind
        self.name = NAMES[ROLES.index(kind)]
        self.draft = draft
        self.mass = dict(
            bulwark=1.49,
            sentry=1.14,
            howler=0.83,
            brood_mother=3.4,
            rime=1.58,
            lancer_spire=8.65,
            colossus=9,
            spine=14,
        ).get(kind, 1.0)
        self.apex = kind in APEX
        self.attachments = {}
        self.bore = None
        self.grip = None
        self.eye = {}
        self.treads = []
        self.wrist = {}
        self.fins = []
        self.main = None
        self.signals = {}

    def hinge(self, name, pos, parent, axis=(1, 0, 0), length=0.073):
        return self.bone(name, pos, axial(pos, axis, length), parent)

    def attachment(self, name, pos, parent):
        """A rigid breakable piece. In Godot its original collider owns it."""
        self.attachments[name] = V(pos)
        return self.hinge(name, pos, parent)

    @contextmanager
    def flesh(self, name, joint, budget, voxel=0.0046, *, finish=F.HIDE, relief=None):
        """Fuse hand-laid muscle volumes, sculpt in rest space and retopologize."""
        assert not self.clay
        yield
        select(self.clay)
        if len(self.clay) > 1:
            bpy.ops.object.join()
        obj = self.clay[0]
        self.clay.clear()
        obj.name = name
        mesh = obj.data
        mesh.remesh_voxel_size = voxel * self.mass * (1.49 if self.draft else 1)
        bpy.ops.object.voxel_remesh()
        mesh = obj.data
        # Remove internal islands left by concave folds. Large islands are
        # modelling errors (a tendon that missed its insertion, for example).
        bm = bmesh.new()
        bm.from_mesh(mesh)
        isolated = set(bm.verts)
        islands = []
        while isolated:
            component = [isolated.pop()]
            for v in component:
                for e in v.link_edges:
                    u = e.other_vert(v)
                    if u in isolated:
                        isolated.remove(u)
                        component.append(u)
            islands.append(component)
        for part in sorted(islands, key=len)[:-1]:
            assert len(part) < max(100, len(bm.verts) * 0.004), (name, len(part), part[0].co[:])
            bmesh.ops.delete(bm, geom=part, context="VERTS")
        bm.to_mesh(mesh)
        bm.free()
        apply(obj, "SMOOTH", factor=0.69, iterations=6 if self.draft else 10)
        co = xyz(obj.data)
        x, y, z = co.T / self.mass
        # Shallow fascia running through the muscles, accentuated at folds.
        a = x * 31 + abs(y) * 15 + z * 27 + np.sin(z * 36 - x * 14) * 0.58
        h = 0.00184 * np.sin(a) + 0.00096 * np.cos(x * 47 - z * 73 + np.sin(y * 32) * 3)
        if relief:
            h += relief(*co.T)
        ext = co + xyz(obj.data, "normal") * (h * self.mass)[:, None]
        obj.data.vertices.foreach_set("co", ext.astype(np.float32).ravel())
        obj.data.update()
        apply(
            obj,
            "DECIMATE",
            ratio=min(1, budget * (0.54 if self.draft else 1) / len(co)),
            use_collapse_triangulate=True,
        )
        obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
        self.bind(obj, joint(xyz(obj.data)) if callable(joint) else joint, finish)
        if not self.main:
            self.main = obj

    def blade(
        self, name, path, normal, joint, finish=F.SHELL, *, thickness=0.021, ribs=3, cut=0.06, n=13, steps=4
    ):
        """Sculpt a curled leaf about a changing midrib, with an actual bevel.

        Sections carry position, half-width and camber. The grain runs down
        the midrib, so damage, worn edges and stripes follow a flaring plate.
        """
        if self.draft:
            steps = max(2, steps - 1)
        knots = list(spline(path, steps))
        count = len(knots)
        frame = []
        for i, row in enumerate(knots):
            center = V(row[:3])
            d = (V(knots[min(i + 1, count - 1)][:3]) - V(knots[max(i - 1, 0)][:3])).normalized()
            up = V(normal(i / (count - 1)) if callable(normal) else normal)
            side = up.cross(d).normalized()
            face = d.cross(side)
            assert side.length > 0.9, name
            frame.append((center, side, face, max(0.0007, row[3]), row[4]))

        def section(t, u, sign):
            p, b, c, width, height = frame[round(t * (count - 1))]
            w = abs(u)
            notch = (max(0, sin(13 * t * pi + 3 * u + 0.76 * sin(22 * t))) ** 6) * cut * smooth(t * 2)
            ridge = (1 - w**1.35) * (
                0.93 + 0.077 * cos(ribs * pi * u + 0.22 * sin(t * 13)) + 0.025 * cos(t * 27)
            )
            v = p + b * (u * width * (1 - notch * w**3))
            edge = max(w**6, smooth((t - 0.88) / 0.12), 0.7 * smooth((0.1 - t) / 0.1))
            v += c * (height * ridge + thickness * (0.5 * sign) * (1 - 0.77 * edge))
            return v, (t, u, max(edge, notch * 5) if sign > 0 else 0.16)

        return self.shell(name, count, n, section, joint, finish, flip=True)

    def tine(self, name, path, joint, finish=F.IVORY, **kw):
        return self.tube(
            name,
            path,
            joint,
            finish,
            relief=lambda t, a: 1 + 0.052 * cos(6 * a + 0.73 * t) + 0.046 * cos(31 * t + sin(a)),
            **kw,
        )

    def cable(self, name, path, joint, finish=F.STEEL, **kw):
        return self.tube(
            name, path, joint, finish, n=9, steps=4, relief=lambda t, a: 1 + 0.082 * cos(18 * pi * t), **kw
        )

    def ring(self, name, p, d, r, depth, joint, finish=F.BRASS, n=20, *, bore=0.72):
        b = depth * 0.5
        return self.lathe(
            name,
            [(-b, r * 0.84), (-b * 0.58, r), (b * 0.56, r), (b, r * 0.89), (b, r * bore), (-b, r * bore)],
            joint,
            finish,
            p,
            axis=d,
            n=n,
        )

    def eye_set(self, name, p, d, r, parent, animated=True):
        """A wet cornea, baked radial iris, double rim, upper and lower lids."""
        p, d = V(p), V(d).normalized()
        b = UP.cross(d).normalized()
        c = d.cross(b)
        orbit = self.hinge("Eye" + name, p, parent, d, r) if animated else parent
        self.eye[name] = (p, d, r, parent)
        self.oval("Canthus", p - d * r * 0.32, (1.09 * r, 1.22 * r, 1.16 * r), parent, F.LIP, n=16)

        def layer(t, u, sign):
            # Eyelids are modelled separately below. Corneal UVs use the
            # actual eye frame, even for the small lateral eyes.
            a = t * tau
            q = pi * (0.499 - 0.493 * (u + 1))
            v = b * (cos(a) * cos(q)) + c * (sin(a) * cos(q)) + d * sin(q)
            return p + v * r, (v.dot(b), v.dot(c), v.dot(d))

        n = 24 if animated else 14
        coords, uvs = [], []
        for i in range(n // 2 + 1):
            for j in range(n):
                v, g = layer(j / n, 2 * i / (n // 2) - 1, 1)
                coords.append(v)
                uvs.append(g)
        from forms import cross_sections

        self.mesh("Tapetum", coords, cross_sections(n // 2 + 1, n, True), orbit, F.IRIS, uvs, flip=True)
        for k in (1, -1):
            bone = parent
            if animated:
                bone = self.hinge(("Lid" if k == 1 else "Lower") + name, p, parent, d, r)
            path = []
            for j in range(9):
                t = j / 8
                a = pi * t
                h = 0.66 if k > 0 else 0.73
                v = b * (0.93 * cos(a)) + c * (k * h * sin(a)) + d * (0.37 + 0.37 * sin(a))
                path.append((*(p + v * r), (0.12 + 0.08 * sin(a)) * r))
            self.tube("Nictitating rim", path, bone, F.LIP, n=9, steps=1, guide=d)
            if k > 0:
                self.tube(
                    "Orbital ridge",
                    [(*(V(row[:3]) + c * r * 0.229 - d * r * 0.11), row[3] * 1.53) for row in path],
                    parent,
                    F.RIDGE,
                    n=9,
                    steps=1,
                    guide=d,
                )


def mirrored(rows, s):
    return [(x, s * y, z, *rest) for x, y, z, *rest in rows]


def palisade(m, name, joint, root, tip, radius, n, finish=F.IVORY):
    """Uneven, curved teeth. Root and tip describe one side of a dental arch."""
    for i in range(n):
        t = i / (n - 1)
        a, b = V(root(t)), V(tip(t))
        q = a.lerp(b, 0.58) + X * radius * 0.41
        m.tine(
            name,
            [(*a, radius * (1 + 0.13 * sin(32 * t))), (*q, 0.76 * radius), (*b, 0.0007)],
            joint,
            finish,
            n=8,
        )
