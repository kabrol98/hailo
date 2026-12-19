"""Render an actual rig under a warm key, broad skylight and narrow rim."""

from math import cos, sin, tau

import bpy
from mathutils import Vector as V


def material(name, rgb, rough=0.5, metal=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.roughness, mat.metallic = rough, metal
    bs = mat.node_tree.nodes.get("Principled BSDF")
    for field, value in [("Base Color", (*rgb, 1)), ("Roughness", rough), ("Metallic", metal)]:
        bs.inputs[field].default_value = value
    return mat


def aim(obj, target):
    obj.rotation_euler = (V(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def turntable():
    """Dark anodized base with a narrow exposed bevel and two inset rings."""
    cove = bpy.data.objects["Studio floor"]
    cove.location.z = -0.062
    cove.data.materials[0] = material("Charcoal", (0.012, 0.021, 0.03), 0.83)
    lamps = bpy.data.objects
    lamps["Backdrop"].data.color = (0.38, 0.68, 0.96)
    lamps["Backdrop"].data.energy = 365
    lamps["Strip"].data.energy = 164
    lamps["Fill"].data.energy = 65
    lamps["Rim"].data.energy = 244
    lamps["Eyes"].data.energy = 43
    # Each adjacent pair is one concentric band. The top sits 1 mm
    # below the pad plane used by the animation contact tests.
    profile = [
        (0.0, -0.001, 0),
        (1.054, -0.001, 1),
        (1.057, -0.001, 0),
        (1.081, -0.001, 2),
        (1.083, -0.003, 0),
        (1.091, -0.003, 2),
        (1.093, -0.001, 0),
        (1.15, -0.001, 1),
        (1.155, -0.004, 2),
        (1.157, -0.011, 2),
        (1.157, -0.034, 0),
        (1.144, -0.039, 2),
        (1.144, -0.065, 0),
    ]
    count = 384
    angles = [tau * j / count for j in range(count)]
    verts = [(r * cos(a), r * sin(a), z) for r, z, _ in profile[1:] for a in angles]
    faces, slots = [tuple(range(count))], [0]
    for i, (_, _, slot) in enumerate(profile[1:-1]):
        for j in range(count):
            x, y = i * count + j, i * count + (j + 1) % count
            faces.append((y, x, x + count, y + count))
            slots.append(slot)
    data = bpy.data.meshes.new("Index rings")
    data.from_pydata(verts, [], faces)
    base = bpy.data.objects.new("Turntable", data)
    bpy.context.scene.collection.objects.link(base)
    data.materials.append(material("Anodized deck", (0.031, 0.044, 0.061), 0.44, 0.43))
    data.materials.append(material("Brushed edge", (0.25, 0.163, 0.081), 0.28, 0.72))
    data.materials.append(material("Recess", (0.018, 0.021, 0.029), 0.48, 0.29))
    data.polygons.foreach_set("material_index", slots)
    return base


def tracking_floor(grid=True):
    """Half-metre marks stay fixed in world space as the dolly travels."""
    bpy.data.objects["Backdrop"].data.energy = 128
    mat = bpy.data.materials["Slate"]
    graph = mat.node_tree
    floor = graph.nodes.get("Principled BSDF").inputs["Base Color"]
    floor.default_value = (0.071, 0.088, 0.114, 1)
    if not grid:
        return
    coords = graph.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    xy = graph.nodes.new("ShaderNodeSeparateXYZ")
    graph.links.new(coords, xy.inputs[0])

    def math_node(operation, a, b):
        n = graph.nodes.new("ShaderNodeMath")
        n.operation = operation
        graph.links.new(a, n.inputs[0])
        if isinstance(b, float):
            n.inputs[1].default_value = b
        else:
            graph.links.new(b, n.inputs[1])
        return n.outputs[0]

    # Ping-pong gives the distance to the nearest line on each axis.
    dist = math_node("MINIMUM", *(math_node("PINGPONG", xy.outputs[i], 0.25) for i in range(2)))
    mask = math_node("MULTIPLY", dist, -360.0)
    mask = math_node("ADD", mask, 1.0)
    mask.node.use_clamp = True
    length = graph.nodes.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    graph.links.new(coords, length.inputs[0])
    falloff = math_node("ADD", math_node("MULTIPLY", length.outputs["Value"], -0.5), 3.5)
    falloff.node.use_clamp = True
    line = graph.nodes.new("ShaderNodeMixRGB")
    line.inputs[1].default_value = floor.default_value
    line.inputs[2].default_value = (0.148, 0.184, 0.202, 1)
    graph.links.new(math_node("MULTIPLY", mask, falloff), line.inputs[0])
    graph.links.new(line.outputs[0], floor)


def camera(name, p, target, lens):
    bpy.ops.object.camera_add(location=p)
    cam = bpy.context.object
    cam.name = name
    cam.data.lens = lens
    aim(cam, target)
    return cam


def setup(scene):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.max_bounces = 5
    scene.cycles.use_denoising = True
    scene.cycles.use_adaptive_sampling = True
    scene.render.resolution_percentage = 100
    scene.render.resolution_x, scene.render.resolution_y = 1440, 960
    scene.world = bpy.data.worlds.new("Night studio")
    scene.world.color = (0.077, 0.095, 0.12)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    # Wide seamless cove so tracking and close cameras have no horizon strip.
    profile = [(7.2, -0.001), (7.9, 0.06), (8.46, 0.32), (8.95, 0.84), (9.29, 1.65), (9.4, 2.75), (9.4, 12)]
    n = 128
    verts = [(r * cos(tau * j / n), r * sin(tau * j / n), z) for r, z in profile for j in range(n)]
    faces = [tuple(range(n))]
    for i in range(len(profile) - 1):
        for j in range(n):
            x, y = i * n + j, i * n + (j + 1) % n
            faces.append((y, x, x + n, y + n))
    data = bpy.data.meshes.new("Cove")
    data.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new("Studio floor", data)
    scene.collection.objects.link(obj)
    data.polygons.foreach_set("use_smooth", [True] * len(data.polygons))
    data.materials.append(material("Slate", (0.115, 0.094, 0.08), 0.69))
    for name, p, power, w, h, color, focus in [
        ("Backdrop", (-2.4, 2.6, 3.5), 680, 5.2, 4.6, (1, 0.86, 0.73), (-5.6, 6.4, 1.8)),
        ("Strip", (0.96, -1.84, 3.5), 202, 1.95, 0.76, (1, 0.82, 0.66), (0.22, 0, 0.8)),
        ("Rim", (-1.42, 0.92, 2.63), 245, 1.43, 0.49, (0.57, 0.83, 1), (0.125, 0, 0.7)),
        ("Eyes", (2.8, 0.42, 1.83), 54, 0.7, 0.47, (1, 0.87, 0.66), (0.54, 0, 0.86)),
        ("Kick", (-1.2, -2.8, 1.33), 48, 0.45, 1.6, (0.56, 0.74, 1), (-0.3, 0, 0.67)),
        ("Fill", (3, -0.6, 2.3), 50, 2.5, 2.5, (0.87, 0.9, 1), (0.1, 0, 0.9)),
    ]:
        bpy.ops.object.light_add(type="AREA", location=p)
        lamp = bpy.context.object
        lamp.name = name
        lamp.data.energy, lamp.data.shape, lamp.data.size, lamp.data.size_y, lamp.data.color = (
            power,
            "RECTANGLE",
            w,
            h,
            color,
        )
        aim(lamp, focus)
    cameras = [
        camera("Portrait", (2.73, -3.39, 1.09), (0.11, 0, 0.593), 62),
        camera("Profile", (0.07, -4.6, 0.86), (0.07, 0, 0.61), 67),
        camera("Front", (3.92, 0, 1.18), (0.2, 0, 0.611), 58),
        camera("Head", (1.72, -1.084, 1.12), (0.47, 0, 0.838), 72),
        camera("Bite", (0.59, -1.61, 0.794), (0.511, 0, 0.819), 80),
        camera("Back", (-2.70, 2.7, 1.95), (0.036, 0, 0.64), 54),
        camera("Track", (0, -5, 1.12), (0, 0, 0.97), 44),
        camera("Player", (2.24, 0, 1.62), (0, 0, 0.98), 24),
    ]
    scene.camera = cameras[0]
    return {cam.name: cam for cam in cameras}


def render(path, camera, width=1440, samples=12, ratio=1.5):
    scene = bpy.context.scene
    scene.camera = camera
    scene.cycles.samples = samples
    scene.render.resolution_x, scene.render.resolution_y = width, round(width / ratio)
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
