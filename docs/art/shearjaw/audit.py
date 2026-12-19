"""Audit the saved blend on its own. No second copy of the posing code."""

import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
from forms import Finish as F
from skin import xyz
from timing import FPS, LENGTHS, LOOPS, SAMPLE_RATE, SUBSTEPS


def regions(body):
    """Groups of triangles selected in bind space, before any deformation."""
    mesh = body.data
    points = xyz(mesh)
    x, y, z = points.T
    bone = np.array(
        [body.vertex_groups[max(v.groups, key=lambda a: a.weight).group].name for v in mesh.vertices]
    )
    finish = np.array([v.value for v in mesh.attributes["Finish"].data], int)
    tri = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", tri)
    tri = tri.reshape(-1, 3)
    masks = {
        "head": (x > 0.31) & (z > 0.609) & (z < 1.072) & (abs(y) < 0.213),
        "skull": (bone == "Skull") & (finish != F.HIDE),
        "plates": np.isin(bone, ["Scute.R", "Scute.L"]),
        "gun": np.isin(bone, ["Cradle", "Barrel"]),
        "upper": (bone == "Skull") & (finish == F.IVORY),
        "lower": (bone == "Jaw") & (finish == F.IVORY),
        "tongue": np.isin(bone, ["Tongue", "Curl"]),
        "jaw": (bone == "Jaw") & (finish != F.IVORY),
        "muzzle": (bone == "Skull") & (finish != F.IVORY) & (x > 0.45) & (z < 0.82),
        "right": (x > 0.07) & (z < 0.515) & (y < -0.23),
        "left": (x > 0.07) & (z < 0.515) & (y > 0.23),
        "legs": (x < 0.01) & (z < 0.66),
        "knees": (x < 0.01) & (z < 0.49),
        "chest": (x > -0.21) & (x < 0.295) & (z > 0.56) & (abs(y) < 0.175) & (finish == F.HIDE),
    }
    out = {}
    for name, mask in masks.items():
        ids = np.flatnonzero(mask)
        remap = np.full(len(points), -1, np.int32)
        remap[ids] = np.arange(len(ids))
        local = remap[tri]
        faces = local[(local >= 0).all(axis=1)].tolist()
        assert faces, name
        out[name] = (ids, faces)
    palm = (bone == "Palm.R") & (finish == F.HIDE)
    return out, palm


PAIRS = [
    ("gun", "skull"),
    ("gun", "plates"),
    ("plates", "skull"),
    ("upper", "lower"),
    ("upper", "jaw"),
    ("lower", "muzzle"),
    ("upper", "tongue"),
    ("lower", "tongue"),
    ("right", "left"),
    ("knees", "chest"),
] + [(side, part) for side in ("right", "left") for part in ("head", "legs", "chest")]


def contacts(points, groups):
    trees = {
        k: BVHTree.FromPolygons(points[ids].tolist(), faces, all_triangles=True)
        for k, (ids, faces) in groups.items()
    }
    return [(a, b) for a, b in PAIRS if trees[a].overlap(trees[b])]


def audit():
    scene = bpy.context.scene
    rig = bpy.data.objects["Shearjaw rig"]
    body = bpy.data.objects["Shearjaw"]
    assert [o for o in scene.objects if o.type == "MESH" and o.name != "Studio floor"] == [body]
    assert body.find_armature() == rig
    used = {
        body.vertex_groups[g.group].name for v in body.data.vertices for g in v.groups if g.weight > 0.001
    }
    assert set(rig.pose.bones.keys()) == used, set(rig.pose.bones.keys()) - used
    assert all(
        0 < len(v.groups) <= 4 and abs(sum(g.weight for g in v.groups) - 1) < 0.00001
        for v in body.data.vertices
    )
    assert scene.render.fps == SAMPLE_RATE
    assert all(bpy.data.images[k + ".png"].packed_file for k in ("albedo", "orm", "normal"))
    assert all(
        mat.node_tree.nodes.active.image == bpy.data.images["albedo.png"] for mat in body.data.materials
    )
    assert all(len(bone.collections) == 1 for bone in rig.data.bones)
    groups, palm = regions(body)
    graph = bpy.context.evaluated_depsgraph_get()
    total = 0
    failures = []
    flights = {}
    matching = {}
    for name, length in LENGTHS.items():
        rig.animation_data.action = bpy.data.actions[name]
        action = rig.animation_data.action
        assert tuple(action.frame_range) == (1, 1 + length * SUBSTEPS)
        assert action.pose_markers and all(1 <= m.frame <= action.frame_end for m in action.pose_markers)
        first = None
        lowest = 1.0e9
        previous = {}
        worst = {}
        drift = 0
        palms = []
        plants = {}
        for half in range(2 * length * SUBSTEPS + 1):
            f = half / (2 * SUBSTEPS)
            scene.frame_set(half // 2 + 1, subframe=(half % 2) * 0.5)
            points = xyz(body.evaluated_get(graph).data)
            total += 1
            height = float(points[:, 2].min())
            lowest = min(lowest, height)
            if height < -0.001 or not np.isfinite(points).all():
                failures.append((name, f, "floor", height))
            if half % 2:
                continue
            if first is None:
                first = points
            for bone in rig.pose.bones:
                q = bone.matrix.to_quaternion()
                if bone.name in previous:
                    angle = np.degrees(2 * np.arccos(min(1, abs(q.dot(previous[bone.name])))))
                    worst[bone.name] = max(angle, worst.get(bone.name, 0))
                previous[bone.name] = q
            # Controller travel must cancel support-foot motion in both gait loops.
            if name == "Ambush" and f <= 42:
                for side, delay in [(".R", 0), (".L", 0.5)]:
                    u = f / 18 + delay
                    key = (side, int(u))
                    braking = side == ".R" and f >= 36
                    if u - int(u) <= 0.29 or braking:
                        foot = rig.pose.bones["Foot" + side].head.xy
                        drift = max(drift, (foot - plants.setdefault(key, foot)).length)
            if name in ("Run", "Gather", "Walk"):
                speed, fraction = (6.0, 0.29) if name != "Walk" else (2.4, 0.51)
                for side, delay in [(".R", 0), (".L", 0.5)]:
                    u = f / length + delay
                    key = (side, int(u))
                    if u - int(u) <= fraction:
                        foot = rig.pose.bones["Foot" + side].head.copy()
                        foot.x += speed * f / FPS
                        drift = max(drift, (foot - plants.setdefault(key, foot)).length)
            if name == "Pounce" and 58 <= f <= 66:
                palms.append(float(points[palm, 2].min()))
            if name == "Pounce" and f >= 8:
                matching[f] = np.array([bone.matrix for bone in rig.pose.bones])
            if name == "Ambush" and f >= 42:
                assert np.allclose(matching[f - 34], [bone.matrix for bone in rig.pose.bones], atol=0.00001)
            if name == "Leap":
                flights[f] = rig.pose.bones["Pelvis"].head.copy()
            if name == "Pounce" and 28 <= f <= 58:
                t = (f - 28) / FPS
                flight = rig.pose.bones["Pelvis"].head - flights[f - 28]
                assert np.allclose(flight[:], [(t - 0.625) * 6.4, 0, 5 * t - 8 * t * t], atol=1.0e-5)
            # Leap and Land are subranges of Pounce with world travel removed.
            if name not in ("Leap", "Land") and not (name == "Ambush" and f >= 42):
                for pair in contacts(points, groups):
                    failures.append((name, f, pair))
        if name in LOOPS:
            assert np.max(abs(points - first)) < 0.00001, (name, "loop discontinuity")
        if palms:
            print(f"Brace clearance {min(palms) * 1000:.2f}–{max(palms) * 1000:.2f} mm")
            assert max(palms) < 0.005
        assert drift < 0.0001, (name, "plant drift", drift)
        assert max(worst.values()) < 31, (name, "joint discontinuity", max(worst, key=worst.get))
        print(
            f"{name}  min {lowest * 1000:.2f} mm  max joint step {max(worst.values()):.1f} deg  plant drift {drift * 1000:.3f} mm",
            flush=True,
        )
    assert not failures, (len(failures), failures[:20])
    print(
        "SHEARJAW AUDIT OK",
        total,
        "samples",
        len(body.data.polygons),
        "triangles",
        len(PAIRS),
        "contact pairs",
    )


if __name__ == "__main__":
    audit()
