"""Okafor.blend from the last build: mesh, armature, weights, maps and every clip,
for looking at and for work by hand. The game is built from the scripts, not from this.

    build.sh blend
"""
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

OUT = Path(sys.argv[-1])
rig = json.loads((OUT / "rig.json").read_text())
m = np.load(OUT / "mesh.npz")
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = rig["fps"]
UP = Matrix.Rotation(np.pi / 2, 4, "X")          # the game's Y up to Blender's Z up


def quat(q):
    return Quaternion((q[3], q[0], q[1], q[2]))


# bones, each with exactly the axes it has in the game
world = []
for b in rig["bones"]:
    local = Matrix.Translation(b["at"]) @ quat(b["rest"]).to_matrix().to_4x4()
    world.append(local if b["parent"] < 0 else world[b["parent"]] @ local)
arm = bpy.data.objects.new("Skeleton", bpy.data.armatures.new("Skeleton"))
scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for b, w in zip(rig["bones"], world):
    e = arm.data.edit_bones.new(b["name"])
    e.head, e.tail = (0, 0, 0), (0, .06, 0)
    e.matrix = UP @ w
    if b["parent"] >= 0:
        e.parent = arm.data.edit_bones[rig["bones"][b["parent"]]["name"]]
bpy.ops.object.mode_set(mode="OBJECT")

# mesh, weights, uv
glass = list(m["names"]).index("Visor")
me = bpy.data.meshes.new("Okafor")
me.from_pydata([UP @ Vector(v) for v in m["v"].tolist()], [], m["f"].tolist())
uv = me.uv_layers.new(name="UVMap")
corner = m["uv"][m["f"].reshape(-1)].astype(np.float32).copy()
corner[:, 1] = 1 - corner[:, 1]
uv.data.foreach_set("uv", corner.reshape(-1))
me.polygons.foreach_set("material_index", (m["part"] == glass).astype(np.int32))
me.polygons.foreach_set("use_smooth", np.ones(len(m["f"]), bool))
ob = bpy.data.objects.new("Okafor", me)
scene.collection.objects.link(ob)
for i, b in enumerate(rig["bones"]):
    g = ob.vertex_groups.new(name=b["name"])
    v, k = np.nonzero((m["bones"] == i) & (m["weights"] > 0))
    w = m["weights"][v, k]
    for x in np.unique(w):
        g.add(v[w == x].tolist(), float(x), "ADD")
ob.parent = arm
ob.modifiers.new("Skeleton", "ARMATURE").object = arm
me.normals_split_custom_set_from_vertices([(UP @ Vector(n)) for n in m["n"].tolist()])

# one material per surface, wired to the baked maps
images = {p.stem: p for p in sorted((OUT / "maps").glob("*.png"))}
print("maps:", ", ".join(images))
for name in ("Suit", "Visor"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, link = mat.node_tree.nodes, mat.node_tree.links
    bsdf = next(x for x in n if x.type == "BSDF_PRINCIPLED")

    def tex(key, data=True):
        t = n.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(images[key]), check_existing=True)
        t.image.pack()
        if data:
            t.image.colorspace_settings.name = "Non-Color"
        return t.outputs[0]
    link.new(tex("color", False), bsdf.inputs["Base Color"])
    split = n.new("ShaderNodeSeparateColor")
    link.new(tex("orm"), split.inputs[0])
    link.new(split.outputs[1], bsdf.inputs["Roughness"])
    link.new(split.outputs[2], bsdf.inputs["Metallic"])
    bump = n.new("ShaderNodeNormalMap")
    link.new(tex("normal"), bump.inputs["Color"])
    link.new(bump.outputs[0], bsdf.inputs["Normal"])
    link.new(tex("glow", False), bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 2.0
    me.materials.append(mat)

# clips
blob = (OUT / "clips.bin").read_bytes()
part = lambda e, w: np.frombuffer(blob, np.float32, e[1] // 4, e[0]).reshape(-1, *w)
rest = [quat(b["rest"]) for b in rig["bones"]]
count = len(rest)
arm.animation_data_create()
for clip, e in rig["clips"].items():
    q = part(e["q"], (count, 4))
    act = bpy.data.actions.new(clip)
    act.use_fake_user = True
    arm.animation_data.action = act
    moved = {"Root": part(e["root"], (3,)), "Hips": part(e["hips"], (3,)), "Weapon": part(e["gun"], (3,))}
    for i, b in enumerate(rig["bones"]):
        pb = arm.pose.bones[b["name"]]
        pb.rotation_mode = "QUATERNION"
        last = None
        for f in range(len(q)):
            r = rest[i].inverted() @ quat(q[f, i])
            if last and r.dot(last) < 0:
                r.negate()
            last = r
            pb.rotation_quaternion = r
            pb.keyframe_insert("rotation_quaternion", frame=f + 1)
            if b["name"] in moved:
                pb.location = rest[i].inverted() @ (Vector(moved[b["name"]][f]) - Vector(b["at"]))
                pb.keyframe_insert("location", frame=f + 1)
arm.animation_data.action = bpy.data.actions["Idle"]
scene.frame_end = 241
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "Okafor.blend"), compress=True)
print("BLEND", len(me.polygons), "triangles,", len(bpy.data.actions), "clips")
