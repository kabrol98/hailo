"""Fuse the muscle volumes, carve folds and transfer motion to the skin."""

import itertools

import bmesh
import bpy
import numpy as np
from forms import apply, select
from head import alar_falloff


def fuse(m, preview):
    select(m.clay)
    bpy.ops.object.join()
    obj = m.clay[0]
    obj.name = "Shearjaw"
    obj.data.remesh_voxel_size = 0.005 if preview else 0.0034
    bpy.ops.object.voxel_remesh()
    # A narrow tendon shouldn't break off or bridge to a neighbouring limb.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    parts = []
    unseen = set(bm.verts)
    while unseen:
        part = [unseen.pop()]
        for v in part:
            for e in v.link_edges:
                u = e.other_vert(v)
                if u in unseen:
                    part.append(u)
                    unseen.remove(u)
        parts.append(part)
    for island in sorted(parts, key=len)[:-1]:
        print("Interior fragment", len(island), island[0].co)
        assert len(island) < 150, "Isolated sculpt feature"
        bmesh.ops.delete(bm, geom=island, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    apply(obj, "SMOOTH", factor=0.73, iterations=6 if preview else 10)
    carve(obj.data, m)
    # Retain higher density at the head and fingertips during simplification.
    imp = obj.vertex_groups.new(name="Detail")
    important = [v.index for v in obj.data.vertices if v.co.x > 0.355 or v.co.z < 0.19]
    imp.add(list(range(len(obj.data.vertices))), 0.91, "REPLACE")
    imp.add(important, 0.43, "REPLACE")
    budget = 31500 if preview else 51000
    apply(
        obj,
        "DECIMATE",
        ratio=min(1.0, budget / len(obj.data.vertices)),
        vertex_group="Detail",
        vertex_group_factor=1.35,
        use_collapse_triangulate=True,
    )
    obj.vertex_groups.remove(obj.vertex_groups["Detail"])
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    m.bind(obj, "auto")
    return obj


def xyz(mesh, field="co"):
    a = np.empty(len(mesh.vertices) * 3, np.float32)
    mesh.vertices.foreach_get(field, a)
    return a.reshape(-1, 3)


def anatomical_relief(co):
    """Broad tendon insertions in mm, sculpted along the outer muscle bellies."""
    points = co * 1000
    points[:, 1] = abs(points[:, 1])
    result = np.zeros(len(points), np.float32)

    def stroke(depth, width, *path):
        path = np.array(path, np.float32)
        bounds = np.all(
            (points > path.min(axis=0) - width * 3) & (points < path.max(axis=0) + width * 3), axis=1
        )
        near = points[bounds]
        field = np.full(len(near), 1.0e9)
        for a, b in itertools.pairwise(path):
            axis = b - a
            v = near - a
            t = np.clip((v @ axis) / axis.dot(axis), 0, 1)
            d2 = np.sum((v - t[:, None] * axis) ** 2, axis=1)
            field = np.minimum(field, d2)
        # Roll a soft raised edge on both sides of an incision.
        q = field / (width * width)
        result[bounds] += depth * (np.exp(-q) - 0.37 * np.exp(-q * 0.26))

    # Deltoid, biceps and the posterior triceps separate above the elbow.
    stroke(-11, 18, (216, 339, 845), (202, 378, 790), (182, 402, 730), (168, 414, 670), (155, 418, 616))
    stroke(-9, 16, (80, 356, 840), (96, 386, 787), (95, 411, 733), (77, 411, 681), (85, 422, 620))
    stroke(7, 19, (152, 383, 833), (164, 398, 793), (145, 425, 730), (122, 427, 662))
    stroke(-6, 12, (121, 426, 658), (136, 431, 588), (155, 443, 541))
    stroke(-8, 12, (128, 465, 506), (141, 473, 459), (180, 470, 421), (226, 458, 372), (322, 432, 317))
    stroke(-9, 13, (189, 469, 487), (226, 476, 449), (271, 470, 409), (310, 456, 370), (376, 443, 311))
    stroke(5, 11, (151, 485, 461), (193, 496, 435), (247, 483, 408), (284, 473, 373), (358, 449, 318))
    stroke(4, 8, (235, 449, 359), (304, 438, 324), (384, 434, 270), (437, 443, 240))
    stroke(-5, 9, (344, 442, 340), (394, 450, 312), (426, 444, 271))
    # Outer thigh separates the folded haunch from the knee and shin.
    stroke(
        -12,
        23,
        (-390, 298, 740),
        (-363, 346, 673),
        (-322, 341, 594),
        (-261, 339, 543),
        (-196, 333, 487),
        (-126, 345, 459),
    )
    stroke(-12, 18, (-295, 315, 773), (-246, 342, 729), (-172, 346, 659), (-128, 335, 580), (-105, 342, 508))
    stroke(8, 24, (-335, 349, 718), (-286, 370, 664), (-232, 378, 608), (-156, 359, 523))
    stroke(-6, 13, (-318, 355, 686), (-273, 375, 640), (-222, 375, 588), (-181, 370, 541))
    stroke(-8, 12, (-104, 328, 418), (-142, 330, 375), (-197, 352, 344), (-260, 325, 315), (-337, 314, 279))
    stroke(5, 14, (-135, 332, 406), (-202, 355, 375), (-260, 349, 351), (-355, 313, 295))
    stroke(4, 8, (-474, 307, 268), (-436, 306, 220), (-407, 305, 167), (-366, 307, 113))
    # The nasal bridge, cheek and the skin gathered at each sabre's root.
    stroke(-5, 8, (407, 184, 873), (471, 183, 847), (498, 193, 829), (524, 201, 815))
    stroke(-4, 7, (525, 197, 822), (559, 165, 803), (607, 124, 790), (648, 100, 794))
    stroke(3, 6, (548, 174, 832), (587, 153, 819), (646, 108, 815), (693, 68, 811))
    return result * 0.00126


def carve(mesh, m):
    """Eye sockets and skin creases in rest space. Displacement is in metres."""
    co, n = xyz(mesh), xyz(mesh, "normal")
    x, y, z = co.T
    y = abs(y)

    def patch(cx, cy, cz, rx, ry, rz):
        return np.exp(-(((x - cx) / rx) ** 2) - ((y - cy) / ry) ** 2 - ((z - cz) / rz) ** 2)

    def fold(u, period, amp):
        k = 2 * np.pi * u / period
        return amp * (np.cos(k) - 0.36 * np.cos(2 * k))

    warp = 0.002 * np.sin(73 * y + 41 * x) + 0.001 * np.cos(120 * z - 31 * x)
    d = anatomical_relief(co)
    d += 0.00083 * (np.cos(x * 84 + y * 67) * np.sin(z * 106 + 25 * y) + np.cos(134 * y + 77 * z - 0.27))
    d += patch(0.312, 0.10, 0.749, 0.113, 0.095, 0.104) * fold(x - 0.56 * z + 0.16 * y + warp, 0.026, 0.0045)
    d += patch(0.46, 0.16, 0.846, 0.075, 0.06, 0.095) * fold(x + 0.57 * z + 0.4 * y + warp, 0.019, 0.002)
    d += patch(0.075, 0.26, 0.85, 0.071, 0.127, 0.112) * fold(x + 0.6 * z + 2 * warp, 0.033, 0.003)
    d += patch(-0.127, 0.145, 0.734, 0.109, 0.132, 0.118) * fold(x + 0.36 * z + 0.2 * y + warp, 0.036, 0.0035)
    d += patch(0.128, 0.415, 0.5, 0.046, 0.07, 0.065) * fold(z - 0.24 * x + warp, 0.022, 0.0026)
    d += patch(0.442, 0.41, 0.243, 0.044, 0.079, 0.047) * fold(z - 0.79 * x + warp, 0.023, 0.0022)
    d += patch(-0.119, 0.267, 0.42, 0.063, 0.092, 0.063) * fold(z - 0.15 * x + warp, 0.019, 0.0023)
    d += patch(-0.405, 0.268, 0.233, 0.05, 0.065, 0.052) * fold(z + 0.43 * x + warp, 0.019, 0.002)
    d += patch(0.508, 0.409, 0.128, 0.092, 0.083, 0.052) * fold(z - 0.21 * x + warp, 0.013, 0.0014)
    # Loose skin bunches behind the deeper chest. The varying radius
    # spreads the folds toward the sternum as the shoulder rolls forward.
    pit = patch(0.083, 0.198, 0.672, 0.108, 0.088, 0.086)
    radius = np.hypot(x - 0.19, 0.83 * (z - 0.764))
    d += pit * fold(radius + 0.19 * y + warp, 0.032, 0.0041)
    # Groove between the extensor tendons above the two long fingers.
    d -= 0.005 * patch(0.502, 0.426, 0.185, 0.026, 0.009, 0.041)
    co += n * (d * np.clip((z - 0.022) * 30, 0, 1))[:, None]
    for center, normal, r, vertical in m.sockets:
        offset = co - np.array(center)
        depth = offset @ np.array(normal)
        radius = np.sqrt(np.maximum(0, (offset**2).sum(axis=1) - depth**2))
        # Smooth the orbital margin into a slanted almond. Preserve the upper
        # brow and lower cheek around the moving parts of the eyelid.
        above = offset @ np.array(vertical)
        iris = np.sqrt(radius**2 + (1.22 * above) ** 2)
        amount = np.clip((1.42 - iris / r) * 1.64, 0, 1) * np.clip((depth + 0.048) * 50, 0, 1)
        co -= np.maximum(0, depth + r * 0.09)[:, None] * amount[:, None] * np.array(normal)
    for center, normal, major, minor in m.nares:
        offset = co - np.array(center)
        a, b = offset @ np.array(major), offset @ np.array(minor)
        depth = offset @ np.array(normal)
        r = np.sqrt((a / 0.017) ** 2 + (b / 0.008) ** 2)
        weight = np.clip((1.27 - r) * 2.6, 0, 1) * np.clip((depth + 0.025) * 70, 0, 1)
        co -= np.maximum(0, depth + 0.02)[:, None] * weight[:, None] * np.array(normal)
    mesh.vertices.foreach_set("co", co.ravel())
    mesh.update()


def weights(body, m):
    """Restrict candidates by anatomy before blending the four nearest links."""
    coords = xyz(body.data)
    x, y, z = coords.T
    lateral = abs(y)

    def ramp(v):
        a = np.clip(0.5 + v / 0.088, 0, 1)
        return a * a * (3 - 2 * a)

    face = ramp(x - 0.322) * ramp(z - 0.571)
    arm = ramp(x + 0.005) * ramp(lateral - 0.175) * ramp(0.33 - x + 0.85 * (0.794 - z))
    leg = ramp(-x - 0.014) * ramp(lateral - 0.121 + 0.85 * np.maximum(0, 0.525 - z))
    hand = ramp(x - 0.404 + 0.53 * (0.271 - z)) * ramp(0.337 - z)
    foot = ramp(0.135 - z)
    groups = {
        "Pelvis": (1 - face) * (1 - arm) * (1 - leg * 0.92) * ramp(-x - 0.088),
        "Thorax": ramp(x + 0.216) * (1 - face) * (1 - arm * 0.93) * (1 - leg),
        "Neck": ramp(x - 0.121) * (1 - face) * (1 - arm),
        "Skull": face,
    }
    for s, key in [(1, ".L"), (-1, ".R")]:
        side = ramp(y * s - 0.05)
        for k in ("Arm", "Forearm", "Palm", "Thigh", "Shin", "Heel", "Foot"):
            if k in ("Arm", "Forearm"):
                region = arm * (1 - hand * 0.96)
            elif k == "Palm":
                region = hand
            elif k == "Foot":
                region = leg * foot
            else:
                region = leg * (1 - foot)
            groups[k + key] = region * side
        for i in range(-1, 2):
            a, b, _ = m.bones[f"Digit{i}" + key]
            axis = np.array(b - a)
            along = (coords - np.array(a)) @ axis / np.linalg.norm(axis)
            region = side * hand * ramp(along)
            groups[f"Digit{i}" + key] = region
            groups[f"Tip{i}" + key] = region
    weights = []
    for name, mask in groups.items():
        a, b, _ = m.bones[name]
        axis = np.array(b - a)
        offset = coords - np.array(a)
        f = np.clip((offset @ axis) / axis.dot(axis), 0, 1)
        delta = offset - f[:, None] * axis
        radius = (
            0.010
            if name.startswith(("Digit", "Tip"))
            else 0.031
            if name.startswith(("Heel", "Palm", "Foot"))
            else 0.061
        )
        w = mask / ((delta * delta).sum(axis=1) + radius**2) ** 2.1
        if name.startswith("Palm"):
            w *= 2.5
        weights.append(w)
    weights = np.stack(weights, axis=1)
    # A few geodesic diffusion passes stop nearby parts influencing each other.
    edges = np.empty(len(body.data.edges) * 2, np.int32)
    body.data.edges.foreach_get("vertices", edges)
    ia, ib = edges.reshape(-1, 2).T
    count = np.bincount(edges)[:, None]
    assert np.all(weights.sum(axis=1) > 0)
    weights /= weights.sum(axis=1)[:, None]
    for _ in range(5):
        acc = np.zeros_like(weights)
        np.add.at(acc, ia, weights[ib])
        np.add.at(acc, ib, weights[ia])
        weights = 0.34 * weights + 0.66 * acc / count
    # Split the parent's contribution. A point on a rib can expand with
    # the breath without being attracted to an arm passing next to it.
    names = list(groups)
    extra = []

    def tissue(name, amount):
        parent = names.index(m.bones[name][2])
        portion = weights[:, parent] * amount
        weights[:, parent] -= portion
        extra.append(portion)
        names.append(name)

    def patch(cx, cy, cz, rx, ry, rz):
        return np.exp(-(((x - cx) / rx) ** 2) - ((y - cy) / ry) ** 2 - ((z - cz) / rz) ** 2)

    tissue("Gular", patch(0.291, 0, 0.68, 0.094, 0.19, 0.082))
    for s, key in [(1, ".L"), (-1, ".R")]:
        tissue("Ala" + key, alar_falloff(x, y, z, np.exp) * (y * s > 0))
        tissue("Flank" + key, patch(0.002, s * 0.139, 0.713, 0.168, 0.105, 0.134))
        tissue("Biceps" + key, patch(0.197, s * 0.371, 0.719, 0.078, 0.138, 0.099))
        tissue("Vastus" + key, patch(-0.204, s * 0.339, 0.622, 0.152, 0.102, 0.162))
    weights = np.column_stack([weights, *extra])
    ids = np.argpartition(-weights, 3, axis=1)[:, :4]
    groups = [body.vertex_groups.new(name=name) for name in names]
    for i, row in enumerate(ids):
        fractions = weights[i, row]
        fractions[fractions < fractions.max() * 0.014] = 0
        for j, w in zip(row, fractions / fractions.sum()):
            if w:
                groups[j].add([i], float(w), "REPLACE")


def rig(m):
    armature = bpy.data.objects.new("Shearjaw rig", bpy.data.armatures.new("Skeleton"))
    bpy.context.scene.collection.objects.link(armature)
    select([armature])
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (a, b, parent) in m.bones.items():
        bone = armature.data.edit_bones.new(name)
        bone.head, bone.tail = a, b
        if parent:
            bone.parent = armature.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    armature.data.display_type = "STICK"
    for obj, (key, _, _) in m.parts.items():
        if key == "auto":
            weights(obj, m)
        elif isinstance(key, str):
            obj.vertex_groups.new(name=key).add(list(range(len(obj.data.vertices))), 1, "REPLACE")
        else:
            for index, row in enumerate(key):
                for name, w in row.items():
                    if w:
                        group = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
                        group.add([index], w, "REPLACE")
        obj.modifiers.new("Skin", "ARMATURE").object = armature
        obj.parent = armature
    return armature
