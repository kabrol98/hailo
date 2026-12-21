"""Game mesh assembly and surface bake shared by Blender and Godot."""

import math
import subprocess
import time
from pathlib import Path

import bpy
import numpy as np
from forms import Finish as F
from forms import apply, select
from mathutils import Vector as V
from mathutils.bvhtree import BVHTree
from skin import xyz
from studio import material


def attribute(mesh, name, values):
    values = np.array(values, dtype=np.float32)
    is_vector = values.ndim == 2
    attr = mesh.attributes.new(name, "FLOAT_VECTOR" if is_vector else "FLOAT", "POINT")
    attr.data.foreach_set("vector" if is_vector else "value", values.ravel())


def merge(m, body):
    # Three material slots use the same atlas. Only the eyes and charge cell
    # need emission. Their masks follow the same UVs as the visible surfaces.
    slots = [
        material("Shearjaw hide", (1, 1, 1)),
        material("Tapetum", (1, 1, 1)),
        material("Spitter core", (1, 1, 1)),
    ]
    for obj, (_, finish, param) in m.parts.items():
        data = obj.data
        mat = slots[1] if finish in (F.IRIS, F.LUMEN) else slots[2] if finish == F.AMBER else slots[0]
        data.materials.append(mat)
        attribute(data, "Finish", np.full(len(data.vertices), finish))
        attribute(data, "Grain", param if param else np.zeros((len(data.vertices), 3)))
        scale = {F.IRIS: 3.6, F.LUMEN: 1.28, F.LIP: 1.42, F.IVORY: 1.4, F.SHELL: 1.18, F.DARK: 0.73}.get(
            finish, 1
        )
        attribute(data, "Density", np.full(len(data.vertices), scale))
    select([body] + [o for o in m.parts if o != body])
    bpy.ops.object.join()
    # Triangulate once, before baking, so the TBN basis survives export.
    armature = body.modifiers["Skin"].object
    body.modifiers.clear()
    apply(body, "TRIANGULATE", quad_method="BEAUTY", ngon_method="BEAUTY")
    body.modifiers.new("Skin", "ARMATURE").object = armature
    return slots


def separate_folds(uv, area):
    """Detect real UV overlaps with the separating axis test in both directions."""

    # Grid to find possible intersections. Retain pairs with overlapping AABBs only.
    boxes = uv.min(axis=1), uv.max(axis=1)
    bins = {}
    for i, ((x0, y0), (x1, y1)) in enumerate(zip(*[(b * 256).astype(int).tolist() for b in boxes])):
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                bins.setdefault((x, y), []).append(i)
    pairs = np.array(
        [(a, b) for ids in bins.values() for j, a in enumerate(ids) for b in ids[j + 1 :]], np.int32
    )
    pairs = pairs[
        np.all(
            np.minimum(boxes[1][pairs[:, 0]], boxes[1][pairs[:, 1]])
            > np.maximum(boxes[0][pairs[:, 0]], boxes[0][pairs[:, 1]]),
            axis=1,
        )
    ]
    for _ in range(2):
        a, b = uv[pairs[:, 0]], uv[pairs[:, 1]]
        ab = np.roll(a, -1, axis=1) - a
        normal = np.stack([-ab[:, :, 1], ab[:, :, 0]], axis=2)
        normal /= np.linalg.norm(normal, axis=2, keepdims=True) + 1e-15
        d = np.einsum("fij,fkj->fik", normal, b) - np.sum(normal * a, axis=2)[:, :, None]
        cross = np.sum(normal * (np.roll(a, 1, axis=1) - a), axis=2)
        keep = np.all((d * np.sign(cross[:, :, None])).max(axis=2) > 1e-8, axis=1)
        pairs = pairs[keep][:, ::-1]
    pairs = np.unique(pairs, axis=0)
    if not len(pairs):
        return
    # Smart project can fold narrow canthi and shell edges over themselves.
    # Reserve a strip for the smaller face in each pair, keeping its orientation.
    indices = {i if area[i] < area[j] else j for i, j in pairs}
    gap = 0.00175
    x, y, height = gap, gap, 0
    for i in sorted(indices, key=lambda j: (-np.ptp(uv[j, :, 1]), j)):
        chart = uv[i] - uv[i].min(axis=0)
        w, h = chart.max(axis=0)
        if x + w + gap > 1:
            x, y, height = gap, y + height + 2 * gap, 0
        uv[i] = chart + [x, y]
        x += w + 2 * gap
        height = max(height, h)
    strip = y + height + gap
    keep = np.ones(len(uv), bool)
    keep[list(indices)] = False
    uv[keep, :, 1] = strip + (1 - strip) * uv[keep, :, 1]
    area[keep] *= 1 - strip
    print("Isolated", len(indices), "folded faces in", round(strip * 100, 1), "% of atlas height")


def unwrap(body):
    select([body])
    mesh = body.data
    # Bias texel density toward lenses, tusks and face details. Scaling
    # disconnected islands in rest space does not change their angles.
    co = xyz(mesh)
    scale = np.array([item.value for item in mesh.attributes["Density"].data], np.float32)
    mesh.vertices.foreach_set("co", (co * scale[:, None]).ravel())
    mesh.update()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(
        angle_limit=math.radians(66),
        margin_method="ADD",
        island_margin=0.0026,
        area_weight=0.24,
        correct_aspect=False,
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.vertices.foreach_set("co", co.ravel())
    mesh.attributes.remove(mesh.attributes["Density"])
    mesh.update()
    uv = np.array([d.uv[:] for d in mesh.uv_layers.active.data], dtype=np.float64).reshape(-1, 3, 2)
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    area = abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2
    separate_folds(uv, area)
    mesh.uv_layers.active.data.foreach_set("uv", uv.astype(np.float32).ravel())
    mesh.update()
    print(
        "UV triangles",
        len(area),
        "coverage",
        round(area.sum(), 4),
        "empty",
        int((area < 1e-13).sum()),
        flush=True,
    )
    assert np.isfinite(uv).all() and 0.12 < area.sum() < 1.01


def cavity(mesh, samples=12):
    """Short-range, cosine-weighted occlusion plus signed mean edge curvature."""
    points = xyz(mesh)
    normals = xyz(mesh, "normal")
    faces = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", faces)
    tree = BVHTree.FromPolygons(points.tolist(), faces.reshape(-1, 3).tolist(), all_triangles=True)
    # Rotate a Fibonacci disk into the tangent plane at each vertex.
    dirs = []
    for j in range(samples):
        r = math.sqrt((j + 0.5) / samples)
        a = j * 2.39996323
        dirs.append((r * math.cos(a), r * math.sin(a), math.sqrt(1 - r * r)))
    ao = np.ones(len(points), np.float32)
    for i, (p, n) in enumerate(zip(points.tolist(), normals.tolist())):
        n = V(n)
        u = n.orthogonal().normalized()
        v = n.cross(u)
        start = V(p) + n * 0.00068
        occ = 0.0
        for x, y, z in dirs:
            dist = tree.ray_cast(start, u * x + v * y + n * z, 0.087)[3]
            if dist is not None:
                occ += (1.0 - dist / 0.087) ** 2
        ao[i] -= occ / samples
    edges = np.empty(len(mesh.edges) * 2, np.int32)
    mesh.edges.foreach_get("vertices", edges)
    a, b = edges.reshape(-1, 2).T
    distance = np.linalg.norm(points[a] - points[b], axis=1)
    curv = np.sum((points[a] - points[b]) * (normals[a] - normals[b]), axis=1) / (distance + 0.0001)
    count = np.bincount(edges)
    bend = np.bincount(edges, weights=np.repeat(curv, 2)) / count
    for _ in range(3):
        for field in (ao, bend):
            field[:] = (
                0.55 * field
                + 0.45 * np.bincount(edges, weights=field[edges.reshape(-1, 2)[:, ::-1].ravel()]) / count
            )
    return ao, bend


def write_triangles(mesh, path, quick):
    mesh.calc_tangents()
    loops = mesh.loops
    idx = np.empty(len(loops), np.int32)
    loops.foreach_get("vertex_index", idx)
    ao, bend = cavity(mesh, 6 if quick else 20)
    data = np.empty((len(loops), 18), np.float32)
    data[:, :3] = xyz(mesh)[idx]
    data[:, 3:5] = [d.uv[:] for d in mesh.uv_layers.active.data]
    data[:, 5:8] = [loop.normal[:] for loop in loops]
    data[:, 8:11] = [loop.tangent[:] for loop in loops]
    data[:, 11] = [loop.bitangent_sign for loop in loops]
    data[:, 12:15] = np.array([v.vector[:] for v in mesh.attributes["Grain"].data])[idx]
    data[:, 15] = ao[idx]
    data[:, 16] = bend[idx]
    data[:, 17] = np.array([v.value for v in mesh.attributes["Finish"].data])[idx]
    assert np.isfinite(data).all()
    data.tofile(path)
    mesh.free_tangents()


def project(body, folder, size, *, palette=0):
    t = time.monotonic()
    unwrap(body)
    print("Packed in %.2fs" % (time.monotonic() - t), flush=True)
    triangles = folder / "surface.bin"
    write_triangles(body.data, triangles, size < 4096)
    print("Projection data in %.2fs" % (time.monotonic() - t), flush=True)
    src = Path(__file__).with_name("bake.cpp")
    program = folder / "bake"
    subprocess.run(
        ["c++", "-std=c++17", "-O3", "-ffp-contract=off", str(src), "-lz", "-o", str(program)], check=True
    )
    subprocess.run([str(program), str(size), str(palette)], cwd=folder, check=True)
    print("Atlas ready in %.2fs" % (time.monotonic() - t), flush=True)


def shade(slots, folder):
    images = {}
    for key in ("albedo", "orm", "normal"):
        img = bpy.data.images.load(str(folder / (key + ".png")), check_existing=True)
        img.colorspace_settings.name = "sRGB" if key == "albedo" else "Non-Color"
        images[key] = img
    # The Blender glTF exporter looks for this named socket to include the
    # red channel as occlusion, alongside green roughness and blue metalness.
    output = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    output.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    for mat in slots:
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        bs = nodes.get("Principled BSDF")
        textures = {}
        for i, key in enumerate(images):
            tex = nodes.new("ShaderNodeTexImage")
            tex.image = images[key]
            tex.location = (-790, 340 - 320 * i)
            textures[key] = tex.outputs["Color"]
        links.new(textures["albedo"], bs.inputs["Base Color"])
        split = nodes.new("ShaderNodeSeparateColor")
        split.location = (-418, 40)
        links.new(textures["orm"], split.inputs["Color"])
        links.new(split.outputs["Green"], bs.inputs["Roughness"])
        links.new(split.outputs["Blue"], bs.inputs["Metallic"])
        ao = nodes.new("ShaderNodeGroup")
        ao.node_tree = output
        ao.location = (-202, 350)
        links.new(split.outputs["Red"], ao.inputs["Occlusion"])
        normal = nodes.new("ShaderNodeNormalMap")
        normal.location = (-415, -252)
        links.new(textures["normal"], normal.inputs["Color"])
        links.new(normal.outputs["Normal"], bs.inputs["Normal"])
        if mat != slots[0]:
            links.new(textures["albedo"], bs.inputs["Emission Color"])
            bs.inputs["Emission Strength"].default_value = 0.54 if mat == slots[1] else 3.25
            bs.inputs["Coat Weight"].default_value = 0.38
            bs.inputs["Coat Roughness"].default_value = 0.14
    return images
