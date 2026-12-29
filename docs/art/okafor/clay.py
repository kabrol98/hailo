"""Quick look at the shapes, before any unwrapping or baking.

    blender -b --factory-startup -P clay.py -- quick.npz out.png [--shot=name:x,y,z,tx,ty,tz,lens]... [--only=regex]
"""
import re
import sys

import bpy
import numpy as np
from mathutils import Vector as V

args = sys.argv[sys.argv.index("--") + 1:]
data = np.load(args[0])
only = next((a[7:] for a in args if a.startswith("--only=")), "")
size = next((a[7:] for a in args if a.startswith("--size=")), "620x1000")
W, H = map(int, size.split("x"))
shots = [a[7:].split(":") for a in args if a.startswith("--shot=")] or [
    ("front", "0,1.05,-4.6,0,1.0,0,70"), ("quarter", "-2.6,1.35,-3.8,0,1.0,0,70"), ("side", "4.6,1.05,0,0,1.0,0,70"), ("back", "1.9,1.4,4.2,0,1.0,0,70")]
COLORS = [(.11, .135, .075), (.060, .073, .045), (.055, .06, .068), (.4, .4, .4), (.022, .024, .028), (.018, .018, .018), (.17, .135, .085),
          (.075, .068, .045), (.004, .005, .007), (.1, .8, 1), (.03, .032, .036)]
bpy.ops.wm.read_factory_settings(use_empty=True)
mats = []
for i, c in enumerate(COLORS):
    m = bpy.data.materials.new(str(i))
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = .08 if i == 8 else .5
    b.inputs["Metallic"].default_value = .6 if i in (2, 3) else 0
    if i == 9:
        b.inputs["Emission Color"].default_value = (.1, .8, 1, 1)
        b.inputs["Emission Strength"].default_value = 3
    mats.append(m)
swap = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)     # Godot to Blender
keys = [k[:-2] for k in data.files if k.endswith("|v") and re.search(only, k)]
names = set(keys)
for k in keys:
    v, f, fin = data[k + "|v"], data[k + "|f"], data[k + "|m"]
    copies = [1] + ([-1] if k.endswith(".R") and k[:-2] + ".L" not in names and "HipPlate" not in k else [])
    for s in copies:
        me = bpy.data.meshes.new(k)
        w = (v * [s, 1, 1]) @ swap.T
        me.vertices.add(len(w))
        me.vertices.foreach_set("co", w.astype(np.float32).ravel())
        g = f if s == 1 else f[:, ::-1]
        me.loops.add(len(g) * 3)
        me.loops.foreach_set("vertex_index", g.ravel())
        me.polygons.add(len(g))
        me.polygons.foreach_set("loop_start", np.arange(len(g)) * 3)
        me.polygons.foreach_set("material_index", fin.astype(np.int32))
        for m in mats:
            me.materials.append(m)
        me.update(calc_edges=True)
        if "--flat" not in args:
            me.polygons.foreach_set("use_smooth", [True] * len(g))
        bpy.context.collection.objects.link(bpy.data.objects.new(k, me))
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.cycles.use_denoising = True
sc.cycles.max_bounces = 3
if "--gpu" in args:
    p = bpy.context.preferences.addons["cycles"].preferences
    p.compute_device_type = "METAL"
    p.get_devices()
    for d in p.devices:
        d.use = True
    sc.cycles.device = "GPU"
w = bpy.data.worlds.new("w")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.36, .42, .5, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .75
sc.world = w
for rot, e, a, col in (((50, 0, -40), 4.2, .06, (1, .95, .88)), ((60, 0, 150), 2.4, .2, (.7, .82, 1))):
    l = bpy.data.lights.new("sun", "SUN")
    l.energy, l.angle, l.color = e, a, col
    o = bpy.data.objects.new("sun", l)
    o.rotation_euler = [np.radians(r) for r in rot]
    bpy.context.collection.objects.link(o)
sc.view_settings.view_transform = "AgX"
sc.view_settings.exposure = .9
sc.render.resolution_x, sc.render.resolution_y = W, H
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
bpy.context.collection.objects.link(cam)
sc.camera = cam
tiles = []
for name, spec in shots:
    n = [float(x) for x in spec.split(",")]
    e, t = V(swap @ n[:3]), V(swap @ n[3:6])
    cam.location = e
    cam.rotation_euler = (t - e).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = n[6]
    cam.data.sensor_fit = "VERTICAL"
    sc.render.filepath = args[1].replace(".png", f"-{name}.png")
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(sc.render.filepath)
    px = np.empty(W * H * 4, np.float32)
    im.pixels.foreach_get(px)
    tiles.append(px.reshape(H, W, 4))
sheet = np.concatenate(tiles, 1)
im = bpy.data.images.new("sheet", sheet.shape[1], H)
im.pixels.foreach_set(sheet.ravel())
im.filepath_raw, im.file_format = args[1], "PNG"
im.save()
