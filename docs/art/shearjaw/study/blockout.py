"""Blender concept maquette. Run from repository root under the shared render lock."""

from math import cos, sin, pi, radians
from pathlib import Path
import bpy
from mathutils import Vector as V

out = Path("build/shearjaw-study").resolve()
out.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
body = []


def pigment(name, rgb, rough=0.56):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1)
    m.use_nodes = True
    shader = m.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = m.diffuse_color
    shader.inputs["Roughness"].default_value = rough
    return m


hide = pigment("Umber", (0.155, 0.079, 0.053))
shell = pigment("Oxide", (0.034, 0.093, 0.085), 0.39)
rim = pigment("Horn", (0.21, 0.265, 0.207))
ivory = pigment("Dentine", (0.73, 0.52, 0.295))
dark = pigment("Hoof", (0.048, 0.026, 0.022))
mouth = pigment("Mouth", (0.085, 0.014, 0.017))
eye = pigment("Amber", (1, 0.31, 0.022), 0.21)
steel = pigment("Spitter", (0.085, 0.069, 0.052), 0.35)


def finish(o, m):
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    if m == hide:
        body.append(o)
    return o


def oval(loc, size, m=hide, tilt=0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, location=loc)
    o = bpy.context.object
    o.scale = size
    o.rotation_euler.y = radians(tilt)
    return finish(o, m)


def sweep(rows, m=hide, s=1, axis=(0, 1, 0), power=1):
    """Cross sections along a centreline, width and depth in metres."""
    pts = [V((x, y * s, z)) for x, y, z, *_ in rows]
    verts, faces = [], []
    n = 20
    for i, (p, row) in enumerate(zip(pts, rows)):
        t = (pts[min(i + 1, len(rows) - 1)] - pts[max(i - 1, 0)]).normalized()
        b = t.cross(V(axis)).normalized()
        a = b.cross(t)
        for j in range(n):
            u = 2 * pi * j / n
            x, y = cos(u), sin(u)
            verts.append(
                p
                + a * row[3] * x * abs(x + 1e-12) ** (power - 1)
                + b * row[-1] * y * abs(y + 1e-12) ** (power - 1)
            )
            k, l = i * n + j, i * n + (j + 1) % n
            if i:
                faces.append((k - n, l - n, l, k))
    faces.extend([tuple(reversed(range(n))), tuple(range(len(verts) - n, len(verts)))])
    mesh = bpy.data.meshes.new(m.name)
    mesh.from_pydata(verts, [], faces)
    o = bpy.data.objects.new(m.name, mesh)
    scene.collection.objects.link(o)
    mod = o.modifiers.new("Fair", "SUBSURF")
    mod.levels = mod.render_levels = 2
    return finish(o, m)


sweep(
    [
        (-0.57, 0, 0.67, 0.05),
        (-0.44, 0, 0.69, 0.19, 0.18),
        (-0.30, 0, 0.69, 0.19, 0.20),
        (-0.13, 0, 0.77, 0.125, 0.155),
        (0.04, 0, 0.795, 0.195, 0.264),
        (0.19, 0, 0.81, 0.247, 0.301),
        (0.31, 0, 0.85, 0.18, 0.209),
        (0.49, 0, 0.86, 0.139, 0.13),
    ]
)
sweep(
    [
        (0.31, 0, 0.87, 0.095),
        (0.44, 0, 0.886, 0.196, 0.146),
        (0.56, 0, 0.883, 0.192, 0.118),
        (0.675, 0, 0.849, 0.121, 0.078),
        (0.786, 0, 0.828, 0.094, 0.052),
        (0.804, 0, 0.819, 0.059, 0.028),
    ],
    power=0.74,
)
sweep(
    [
        (0.395, 0, 0.804, 0.12, 0.083),
        (0.49, 0, 0.73, 0.139, 0.075),
        (0.62, 0, 0.674, 0.105, 0.043),
        (0.717, 0, 0.676, 0.073, 0.041),
        (0.736, 0, 0.70, 0.04, 0.022),
    ]
)
sweep(
    [
        (0.44, 0, 0.79, 0.126, 0.056),
        (0.53, 0, 0.755, 0.127, 0.06),
        (0.617, 0, 0.72, 0.089, 0.015),
        (0.715, 0, 0.711, 0.059, 0.01),
    ],
    mouth,
)
sweep(
    [(0.71, 0, 0.655, 0.038), (0.754, 0, 0.68, 0.03), (0.772, 0, 0.735, 0.013), (0.761, 0, 0.758, 0.001)],
    ivory,
)
for s in (-1, 1):

    def limb(rows, m=hide, **kw):
        return sweep(rows, m, s, **kw)

    # Shoulder, elbow behind the rib cage, heavy extensor mass and carpus.
    d = 0.068 * s
    oval((0.155, 0.223 * s, 0.832), (0.174, 0.143, 0.235), hide, 24)
    limb(
        [
            (0.195, 0.22, 0.91, 0.109),
            (0.151, 0.26, 0.781, 0.139),
            (0.061, 0.305, 0.604, 0.09),
            (0.031, 0.329, 0.516, 0.079),
            (0.037, 0.338, 0.483, 0.055),
        ]
    )
    limb(
        [
            (0.015, 0.328, 0.54, 0.048),
            (0.101, 0.35, 0.494, 0.103),
            (0.196 + d * 0.4, 0.383, 0.403, 0.098),
            (0.32 + d, 0.4, 0.233, 0.052),
            (0.362 + d, 0.396, 0.156, 0.055),
        ]
    )
    x = 0.383 + d
    oval((x, 0.396 * s, 0.142), (0.098, 0.093, 0.074), hide, 34)
    for j in (-1, 0, 1):
        a = x + 0.058 - 0.021 * j * j
        y = 0.394 + j * 0.064
        limb(
            [
                (x, 0.394 + j * 0.042, 0.159, 0.045),
                (a, y, 0.13, 0.039),
                (a + 0.042, y + j * 0.009, 0.082, 0.039),
                (a + 0.03, y + j * 0.012, 0.014, 0.037),
                (a + 0.005, y + j * 0.012, 0.015, 0.022),
            ]
        )
        limb(
            [
                (a + 0.03, y + j * 0.012, 0.041, 0.020),
                (a + 0.007, y + j * 0.012, 0.026, 0.014),
                (a - 0.036, y + j * 0.012, 0.032, 0.001),
            ],
            dark,
        )
    limb([(x, 0.35, 0.16, 0.037), (x - 0.011, 0.291, 0.11, 0.035), (x + 0.033, 0.274, 0.085, 0.021)])
    limb(
        [
            (x + 0.014, 0.279, 0.099, 0.021),
            (x + 0.049, 0.263, 0.077, 0.016),
            (x + 0.072, 0.268, 0.052, 0.001),
        ],
        dark,
    )
    # Folded hind limb.
    oval((-0.365, 0.153 * s, 0.642), (0.186, 0.145, 0.211), hide, -28)
    limb(
        [
            (-0.436, 0.151, 0.709, 0.112),
            (-0.32, 0.2, 0.598, 0.169),
            (-0.186, 0.234, 0.456, 0.107),
            (-0.148, 0.235, 0.406, 0.068),
        ]
    )
    limb(
        [
            (-0.148, 0.237, 0.444, 0.067),
            (-0.212, 0.249, 0.39, 0.094),
            (-0.327, 0.252, 0.36, 0.086),
            (-0.493 + d, 0.263, 0.264, 0.046),
            (-0.512 + d, 0.263, 0.245, 0.042),
        ]
    )
    limb(
        [
            (-0.501 + d, 0.263, 0.28, 0.041),
            (-0.472 + d, 0.27, 0.207, 0.044),
            (-0.391 + d, 0.275, 0.09, 0.039),
            (-0.332 + d, 0.274, 0.062, 0.074, 0.054),
        ]
    )
    for j in (-1, 0, 1):
        y = 0.276 + j * 0.057
        a = -0.281 + d - 0.017 * j * j
        oval((a, y * s, 0.049), (0.09, 0.038, 0.045), hide, 9)
        limb([(a + 0.042, y, 0.055, 0.027), (a + 0.087, y, 0.043, 0.024), (a + 0.121, y, 0.005, 0.002)], dark)
    # Cantilevered scapular shields with a raised leading edge.
    for i in range(2):
        z = -0.103 * i
        limb(
            [
                (0.322, 0.218, 0.901 + z, 0.022, 0.012),
                (0.253, 0.273, 0.988 + z, 0.109, 0.035),
                (0.126, 0.303, 1.05 + z, 0.143, 0.044),
                (-0.021, 0.347, 1.117 + z, 0.099, 0.029),
                (-0.19 + 0.06 * i, 0.42, 1.209 + z, 0.004, 0.003),
            ],
            shell,
            power=0.34,
        )
        limb(
            [
                (0.31, 0.235, 0.926 + z, 0.006),
                (0.25, 0.316, 1.011 + z, 0.017),
                (0.092, 0.37, 1.078 + z, 0.014),
                (-0.18 + 0.06 * i, 0.419, 1.205 + z, 0.002),
            ],
            rim,
        )
    limb([(0.386, 0.112, 0.943, 0.072), (0.468, 0.155, 0.858, 0.075), (0.529, 0.148, 0.792, 0.049)])
    limb([(0.489, 0.142, 0.832, 0.057), (0.539, 0.145, 0.759, 0.043), (0.608, 0.139, 0.707, 0.028)])
    limb(
        [
            (0.638, 0.112, 0.837, 0.049),
            (0.657, 0.135, 0.777, 0.041),
            (0.642, 0.147, 0.687, 0.024),
            (0.603, 0.148, 0.63, 0.011),
            (0.576, 0.145, 0.611, 0.001),
        ],
        ivory,
    )
    for j in range(5):
        x = 0.518 + 0.023 * j
        limb(
            [
                (x, 0.111, 0.814, 0.013),
                (x, 0.116, 0.782, 0.012),
                (x - 0.008, 0.117, 0.753 + 0.004 * (j % 2), 0.001),
            ],
            ivory,
        )
    limb(
        [
            (0.404, 0.14, 0.927, 0.038),
            (0.497, 0.179, 0.934, 0.042),
            (0.588, 0.155, 0.915, 0.037),
            (0.676, 0.099, 0.879, 0.013),
        ],
        dark,
    )
    for x, y, z, r in [
        (0.604, 0.154, 0.904, 0.023),
        (0.549, 0.183, 0.924, 0.018),
        (0.504, 0.195, 0.916, 0.014),
    ]:
        oval((x, s * y, z), (r, r, r), eye)
        oval((x + r * 0.68, s * (y + r * 0.68), z), (0.005, 0.005, r * 0.7), dark)
    limb(
        [
            (0.302, 0.212, 1.036, 0.002),
            (0.448, 0.145, 1.006, 0.105, 0.033),
            (0.55, 0.111, 0.984, 0.099, 0.031),
            (0.641, 0.075, 0.946, 0.078, 0.026),
            (0.741, 0.023, 0.886, 0.025, 0.008),
        ],
        shell,
        power=0.42,
    )
    oval((0.777, 0.067 * s, 0.841), (0.025, 0.012, 0.012), dark, -23)

# Fuse the primary masses only. Leave hard parts and mouth inserts separate.
bpy.ops.object.select_all(action="DESELECT")
for o in body:
    o.select_set(True)
bpy.context.view_layer.objects.active = body[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.join()
o = bpy.context.object
o.name = "Load study"
o.data.remesh_voxel_size = 0.006
bpy.ops.object.voxel_remesh()
mod = o.modifiers.new("Blend", "SMOOTH")
mod.factor, mod.iterations = 0.81, 9
bpy.ops.object.modifier_apply(modifier=mod.name)
# Flatten the weight-bearing pads at the floor.
for vertex in o.data.vertices:
    vertex.co.z = max(0, vertex.co.z - 0.009 * max(0, 1 - vertex.co.z / 0.08))
bpy.ops.object.shade_smooth()
for x, length, radius, m in [
    (0.112, 0.387, 0.066, steel),
    (0.352, 0.195, 0.043, steel),
    (0.441, 0.058, 0.054, rim),
    (0.471, 0.004, 0.038, dark),
]:
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=12, radius=radius, depth=length, location=(x, 0, 1.11), rotation=(0, pi / 2, 0)
    )
    obj = bpy.context.object
    obj.data.materials.append(m)
    bevel = obj.modifiers.new("Edge", "BEVEL")
    bevel.width, bevel.segments = 0.004, 2
oval((0.132, 0, 1.035), (0.181, 0.092, 0.096), steel)

bpy.ops.mesh.primitive_plane_add(size=200)
bpy.context.object.data.materials.append(pigment("Slate", (0.113, 0.124, 0.14)))
scene.world = bpy.data.worlds.new("Studio")
scene.world.color = (0.16, 0.18, 0.21)
scene.render.engine = "CYCLES"
scene.cycles.samples = 5
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = True
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.resolution_percentage = 100
for loc, energy, size, color in [
    ((2, -3, 4), 330, 2.2, (1, 0.82, 0.67)),
    ((-2, 1.5, 3), 360, 2, (0.66, 0.86, 1)),
    ((3, 2, 1.6), 65, 2, (1, 0.84, 0.66)),
]:
    bpy.ops.object.light_add(type="AREA", location=loc)
    light = bpy.context.object
    light.data.energy, light.data.size, light.data.color = energy, size, color
    light.rotation_euler = (V((0, 0, 0.6)) - light.location).to_track_quat("-Z", "Y").to_euler()
bpy.ops.object.camera_add()
cam = scene.camera = bpy.context.object
cam.data.type = "ORTHO"
for name, az, el, width, w, h in [
    ("stance", -42, 16, 2.12, 1440, 1080),
    ("profile", -90, 0, 1.94, 960, 800),
    ("front", 0, 0, 1.94, 960, 800),
    ("back", 180, 0, 1.94, 960, 800),
    ("plan", -90, 90, 1.94, 960, 800),
    *((f"turn{i}", -45 * i, 11, 1.99, 768, 640) for i in range(8)),
]:
    a, e = radians(az), radians(el)
    offset = V((cos(a) * cos(e), sin(a) * cos(e), sin(e))) * 5
    cam.location = offset + V((0.075, 0, 0.603))
    cam.rotation_euler = (-offset).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = width
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.filepath = str(out / (name + ".png"))
    if name == "stance":
        bpy.ops.wm.save_as_mainfile(filepath=str(out / "Study.blend"), compress=True)
    bpy.ops.render.render(write_still=True)
