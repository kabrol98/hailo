"""Second half of the decimation, in Blender: its collapse keeps going on thin
plates where fast-simplification gives up.

    blender -b --factory-startup --python-exit-code 1 -P decimate.py -- low.npz
"""
import sys

import bpy
import numpy as np

path = sys.argv[-1]
data = dict(np.load(path))
bpy.ops.wm.read_factory_settings(use_empty=True)
for key in [k[:-2] for k in data if k.endswith("|v")]:
    v, f, want = data[key + "|v"], data[key + "|f"], int(data[key + "|t"] * .98)      # leaves room under 70,000
    me = bpy.data.meshes.new(key)
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new(key, me)
    bpy.context.collection.objects.link(ob)
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1, want / len(f))
    mod.use_collapse_triangulate = True
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    out = ev.to_mesh()
    co = np.empty(len(out.vertices) * 3, np.float32)
    out.vertices.foreach_get("co", co)
    out.calc_loop_triangles()
    tri = np.empty(len(out.loop_triangles) * 3, np.int32)
    out.loop_triangles.foreach_get("vertices", tri)
    data[key + "|v"], data[key + "|f"] = co.reshape(-1, 3), tri.reshape(-1, 3)
    if len(tri) / 3 > want * 1.1:
        print("OVER", key, want, len(tri) // 3)
np.savez(path, **data)
print("DECIMATED", sum(len(data[k]) for k in data if k.endswith("|f")))
