"""Models the human guns (guns.py), unwraps and bakes them for package.gd.

    blender -b --factory-startup --python-exit-code 1 -P docs/art/arsenal/build.py -- [names] [--draft] [--no-bake]

Writes build/arsenal/<name>.{json,bin}, <name>_rig.json and <name>_{color,orm,normal}.png. Cycles runs on the
processor. The materials are the VK-9's (docs/art/vk9/bake.py), with the finishes kit.py adds.
"""
import json
import math
import sys
import time
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "vk9")]
import bake as B  # noqa: E402
import guns  # noqa: E402
import kit  # noqa: E402
from meshio import save  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = HERE.parents[2] / "build" / "arsenal"
B.FINISH.update(kit.FINISH)
B.SIZE = 1024 if "--draft" in ARGS else 2048
LIT = ("Glow", "Dot")
STIPPLED = (kit.POLYMER, kit.RUBBER)


def relief(ob, loops, co):
    """Diamond stipple where hands go: the pistol grip and the rubber."""
    r = np.zeros(len(loops))
    grip = (co[:, 1] < -0.036) & (co[:, 2] < 0.075) & (co[:, 2] > -0.012)
    if ob.name == "Body":
        r[grip] = 1.0
        r[(loops == kit.RUBBER) & (co[:, 1] < 0.0) & (co[:, 2] < -0.17)] = 1.0
    r[loops == kit.WALNUT] = 0.0
    return r


def paint(ob):
    me = ob.data
    tag = np.empty(len(me.polygons), int)
    me.attributes["finish"].data.foreach_get("value", tag)
    loops = np.repeat(tag, [p.loop_total for p in me.polygons])
    idx = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", idx)
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)[idx]
    table = lambda f: np.array([f(B.FINISH[i]) for i in range(len(B.FINISH))])[loops]
    for name, rows in (("paint", table(lambda f: (*f[0], f[2]))), ("edge", table(lambda f: (*f[3], f[5]))),
                       ("metal", np.column_stack([table(lambda f: (f[1], f[4], f[6])), relief(ob, loops, co)]))):
        a = me.attributes.new(name, "FLOAT_COLOR", "CORNER")
        a.data.foreach_set("color", rows.astype(np.float32).ravel())


def place(at):
    (x, y, z), lean = at
    return [x, y, z, math.sin(math.radians(lean) / 2), 0.0, 0.0, math.cos(math.radians(lean) / 2)]


def build(name):
    began = time.time()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.world = bpy.data.worlds.new("w")
    s = guns.SPEC[name]
    parts = {}
    for key, k in s["make"]().items():
        parts[key] = k.done()
        parts[key].name = key
    draw = [o for k, o in parts.items() if k not in LIT]
    for ob in draw:
        B.select(ob)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(32))
        for m in list(ob.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    B.select(*draw)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0, area_weight=0.0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for k in LIT:
        if k in parts:
            parts[k].data.uv_layers.new(name="UVMap")
    for i, ob in enumerate(draw):   # each part is baked clear of the others
        ob.location = (0.5 * i, 0, 0)
    bpy.context.view_layer.update()
    if "--no-bake" not in ARGS:
        mat, use = B.gun_material()
        for ob in draw:
            paint(ob)
            ob.data.materials.clear()
            ob.data.materials.append(mat)
        for ob in parts.values():
            ob.hide_render = ob not in draw
        for kind in ("color", "orm", "normal"):
            a = B.bake(kind, use, None, draw, name, B.SIZE)
            B.write(OUT / f"{name}_{kind}.png", B.srgb(a) if kind == "color" else np.clip(a, 0, 1))
    save(OUT / name, {k: B.arrays(o) for k, o in parts.items()})
    rig = dict(muzzle=s["muzzle"], sight=s["sight"], glow=s.get("glow"), rest={k.capitalize(): place(s[k]) for k in ("action", "bolt", "spin", "shell") if k in s})
    (OUT / f"{name}_rig.json").write_text(json.dumps(rig))
    print(f"BUILT {name}:", {k: len(o.data.polygons) for k, o in parts.items()}, f"{time.time() - began:.0f} s", flush=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name in [a for a in ARGS if not a.startswith("--")] or [*guns.SPEC]:
        build(name)
