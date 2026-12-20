"""Native, non-destructive animator handles for the ten Thorn performances.

Run via forge.sh controls or forge.sh bake. There are no Python drivers or
external files in the resulting rig. Motion stores the original actions.
Controls deforms the painted skin and holds the artist's correction keys.
"""

import json
import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector as V

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shearjaw")]
from build import write_glb
from controls import CORAL, GOLD, MINT, ellipse, motion_link
from forms import select
from motion import Animator
from sculpt import reference
from tissue import Creature, ROLES

SCENE = bpy.context.scene
DECK = "Master"
FPS = 60
INDEX = "Thorn.json"


def targets(rig):
    """Two-link arms and legs. A hock pivots about the ball of the foot."""
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones

    def extra(name, parent, pivot=None, match=None):
        b = bones.new(name)
        b.use_deform = False
        if parent:
            b.parent = bones[parent]
        b.head = bones[pivot].head if pivot else (0, 0, 0)
        b.tail = b.head + V((0, 0.1, 0))
        if match:
            other = bones[match]
            b.tail = b.head + (other.tail - other.head)
            b.roll = other.roll
        return b

    roots = [b for b in bones if not b.parent]
    deck = extra(DECK, None)
    for root in roots:
        root.parent = deck

    chains = []
    for b in list(bones):
        key = b.name
        if key.startswith("Palm."):
            chains.append((key[4:], b.parent.name, key, None))
        elif key.startswith("Foot"):
            suffix = key[4:]
            if b.parent.name == "Root":
                # Colossus lower legs and boots are independent for the knee
                # damage in game. Only the control rig makes a linked chain.
                link = bones["Lower" + suffix]
                link.parent = bones["Upper" + suffix]
                b.parent = link
                chains.append((suffix, link.name, key, None))
            else:
                chains.append((suffix, b.parent.parent.name, key, b.parent.name))

    for suffix, link, end, hock in chains:
        grip = ("Hand" if end.startswith("Palm") else "Step") + suffix
        match = None if hock else end
        extra("M." + grip, DECK, end, match)
        extra(grip, "M." + grip, end, match)
        if hock:
            extra("M.Roll" + suffix, grip, end, hock)
            extra("Roll" + suffix, "M.Roll" + suffix, end, hock)
            extra("M.Ankle" + suffix, "Roll" + suffix, hock)
            extra("M.Toe" + suffix, grip, end, end)
    bpy.ops.object.mode_set(mode="OBJECT")
    return chains


def follow(rig, motion, chains):
    p = rig.pose.bones
    driven = set()
    frame = (rig, DECK)
    for suffix, link, end, hock in chains:
        grip = ("Hand" if end.startswith("Palm") else "Step") + suffix
        ik = p[link].constraints.new("IK")
        ik.name = "Place " + grip
        ik.target = rig
        ik.chain_count = 2
        ik.use_stretch = False
        ik.iterations = 160
        if hock:
            ik.subtarget = "M.Ankle" + suffix
            motion_link(p["M." + grip], motion, end, "COPY_LOCATION", frame)
            motion_link(p["M.Roll" + suffix], motion, hock, "COPY_ROTATION", (rig, grip))
            motion_link(p["M.Toe" + suffix], motion, end, "COPY_ROTATION", (rig, grip))
            motion_link(p[hock], rig, "Roll" + suffix, "COPY_ROTATION")
            motion_link(p[end], rig, "M.Toe" + suffix, "COPY_ROTATION")
            driven.add(hock)
        else:
            ik.subtarget = grip
            motion_link(p["M." + grip], motion, end, space=frame)
            motion_link(p[end], rig, grip, "COPY_ROTATION")
        driven.add(end)
        if link.startswith("Lower"):
            # The lower leg of the Colossus now inherits the knee position.
            # Seed its absolute direction before solving the corrected target.
            turn = motion_link(p[link], motion, link, "COPY_ROTATION", frame)
            p[link].constraints.move(p[link].constraints.find(turn.name), 0)
            driven.add(link)
    for bone in motion.pose.bones:
        if bone.name not in driven:
            c = motion_link(p[bone.name], motion, bone.name)
            c.owner_space = c.target_space = "LOCAL"
            c.mix_mode = "BEFORE_FULL"


def generate(kind):
    """Preserve the clean recording even when correction keys are animated."""
    unit = Creature(kind, False)
    folder = Path(bpy.data.filepath).parent
    meta = json.loads((folder / "art.json").read_text())
    assert meta["kind"] == kind and meta["name"] == unit.name
    rig = bpy.data.objects[unit.name + " rig"]
    motion = rig.copy()
    motion.data = rig.data.copy()
    motion.name = "Motion"
    motion.data.name = "Recorded poses"
    SCENE.collection.objects.link(motion)
    rig.name = "Controls"
    rig.data.name = "Animation controls"
    rig.animation_data_clear()
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    select([rig])
    chains = targets(rig)
    follow(rig, motion, chains)
    for section in motion.data.collections:
        section.is_visible = False
    motion.hide_set(True)
    # Bone constraints keep the hidden recording live, even in Pose Mode.
    bpy.context.view_layer.update()
    verify(rig, motion, meta, unit.mass)
    draw_controls(rig, unit, chains, meta)
    prepare(rig, motion, meta)
    target = folder / (unit.name + "-controls.blend")
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(target), compress=True)
    print("THORN CONTROLS OK", kind, target.name, flush=True)


def verify(rig, motion, meta, size):
    """Check every frame, including axial twist, stretch and end contacts."""
    total = 0
    peak = 0
    for name, seconds in meta["clips"].items():
        action = bpy.data.actions[name]
        motion.animation_data.action = action
        length = round(seconds * FPS)
        assert tuple(action.frame_range) == (1, length + 1)
        pairs = [(a, rig.pose.bones[a.name]) for a in motion.pose.bones]
        for f in range(1, length + 2):
            SCENE.frame_set(f)
            total += 1
            for a, b in pairs:
                d = max((a.head - b.head).length, (a.tail - b.tail).length)
                peak = max(peak, d)
                twist = max((a.x_axis - b.x_axis).length, (a.z_axis - b.z_axis).length)
                assert d < 0.00004 * size and twist < 0.0006, (name, f, a.name, d, twist)
        assert all(c.is_valid for b in rig.pose.bones for c in b.constraints)
    motion.animation_data.action = bpy.data.actions["Idle"]
    SCENE.frame_set(1)
    p = rig.pose.bones
    # A small, reachable correction must move the skin, not just the handle.
    for b in [b for b in p if b.name.startswith(("Hand", "Step"))]:
        target = b.name.replace("Hand", "Palm").replace("Step", "Foot")
        original = p[target].head.copy()
        shift = V((0, 0, 0.009)) * size
        b.location = b.matrix.inverted().to_3x3() @ shift
        bpy.context.view_layer.update()
        assert (p[target].head - original - shift).length < 0.00018 * size, (b.name, original, p[target].head)
        b.matrix_basis = Matrix.Identity(4)
        SCENE.frame_set(1)
    print(f"Verified {total} poses, max offset {peak * 1000:.5f} mm", flush=True)


def draw_controls(rig, unit, chains, meta):
    """Fit handles around the weighted surfaces of this animal in the bind pose."""
    import numpy as np

    body = bpy.data.objects[unit.name]
    groups = {g.index: g.name for g in body.vertex_groups}
    clouds = {name: [] for name in groups.values()}
    for vertex in body.data.vertices:
        for weight in vertex.groups:
            if weight.weight >= 0.35:
                clouds[groups[weight.group]].append(tuple(vertex.co))
    sections = {}
    for old in list(rig.data.collections):
        rig.data.collections.remove(old)
    for name in ("Body", "Contact", "Attack", "Eyes", "Shell", "Detail", "Mechanism"):
        section = rig.data.collections.new(name)
        section.is_visible = name in ("Body", "Contact", "Attack")
        sections[name] = section
    scale = unit.mass
    bones = rig.pose.bones

    def handle(key, section, outline, *, move=False, grow=False, color=None, width=2.0):
        bone = bones[key]
        data = bone.bone
        sections[section].assign(data)
        if color is None:
            color = MINT if key.endswith(".L") else CORAL if key.endswith(".R") else GOLD
        data.color.palette = "CUSTOM"
        data.color.custom.normal = color
        data.color.custom.select = (1.0, 0.86, 0.48)
        data.color.custom.active = (1.0, 1.0, 0.98)
        bone.lock_location = (not move,) * 3
        bone.lock_scale = (not grow,) * 3
        bone.rotation_mode = "XYZ"
        inverse = data.matrix_local.inverted()
        wire = bpy.data.meshes.new("Outline " + key)
        wire.from_pydata(
            [inverse @ V(v) for v in outline], [((i - 1) % len(outline), i) for i in range(len(outline))], []
        )
        bone.custom_shape = bpy.data.objects.new(wire.name, wire)
        bone.use_custom_shape_bone_size = False
        bone.custom_shape_wire_width = width

    def hull(key, plane=None, *, cloud=(), margin=1.19, floor=False):
        """A small rounded frame, aligned with the two widest axes by default."""
        bone = bones[key].bone
        pts = list(cloud) or clouds.get(key)
        if not pts:
            pts = [bone.head_local[:], bone.tail_local[:]]
        low, high = np.percentile(pts, [0.4, 99.6], axis=0)
        center = V((low + high) * 0.5)
        extent = (high - low) * 0.5
        a, b = plane or sorted(range(3), key=lambda j: -extent[j])[:2]
        if floor:
            center.z = 0.035 * scale
        points = []
        for j in range(40):
            v = center.copy()
            t = tau * j / 40
            for axis, fraction in ((a, cos(t)), (b, sin(t))):
                v[axis] += (
                    (max(extent[axis], 0.02 * scale) * margin + 0.008 * scale)
                    * np.cbrt(fraction)
                    * abs(fraction) ** 0.34
                )
            points.append(v)
        return points

    span = V(body.dimensions)
    deck = ellipse(
        (0, 0, 0.008 * scale),
        (max(span.x * 0.57, 0.42 * scale), 0, 0),
        (0, max(span.y * 0.63, 0.52 * scale), 0),
        64,
    )
    deck[0].x += 0.14 * scale
    handle(DECK, "Body", deck, move=True, width=2.7)
    hidden = set(meta.get("attachments", {}))
    for suffix, link, end, hock in chains:
        palm = end.startswith("Palm")
        grip = ("Hand" if palm else "Step") + suffix
        cloud = list(clouds.get(end, []))
        extras = ("Digit", "Thumb", "Hook") if palm else ("Toe",)
        for name, points in clouds.items():
            if name.startswith(extras) and name.endswith(suffix):
                cloud.extend(points)
        tint = MINT if bones[end].bone.head_local.y > 0 else CORAL
        handle(
            grip,
            "Contact",
            hull(end, (0, 2) if palm else (0, 1), cloud=cloud, margin=1.27, floor=not palm),
            move=True,
            color=tint,
            width=2.6,
        )
        if hock:
            handle("Roll" + suffix, "Contact", hull(hock, (0, 2)), color=tint, width=1.45)
            hidden.add(hock)
        hidden.update((end, link, bones[link].parent.name))
    for b in bones:
        k = b.name
        if b.custom_shape:
            continue
        if k in hidden or k.startswith("M."):
            sections["Mechanism"].assign(b.bone)
            continue
        if k in ("Root", "Pelvis", "Thorax", "Skull", "Rhizome", "Mantle", "Nape", "Abdomen"):
            handle(k, "Body", hull(k, (0, 1) if k not in ("Nape", "Abdomen") else (0, 2)), move=True)
        elif k in (
            "Jaw",
            "Barrel",
            "Cradle",
            "Heart",
            "Lens",
            "Vesicle",
            "Gular",
            "Tail0",
            "Tail3",
        ) or k.startswith(("Wing.", "Mandible.", "Arm0", "Arm1", "Arm2", "Jaw0", "Jaw4", "Petal0", "Petal4")):
            handle(
                k,
                "Attack",
                hull(k),
                move=k in ("Heart", "Lens", "Cradle", "Barrel"),
                grow=k in ("Vesicle", "Gular"),
            )
        elif k.startswith(("Lid", "Lower", "Eye")):
            handle(k, "Eyes", hull(k, (0, 2)), width=1.4)
        elif k.startswith(
            ("Case", "Mantle.", "Comb", "Breath", "Valve", "Sail", "Guard", "Cowl", "Turbine", "Prong")
        ):
            handle(k, "Shell", hull(k), width=1.5)
        else:
            handle(k, "Detail", hull(k), width=1.5)
    for group in list(sections.values()):
        if not group.bones:
            rig.data.collections.remove(group)
    print("Editable handles:", sum(b.custom_shape is not None for b in bones), flush=True)


def prepare(rig, motion, meta):
    """Open on the textured animal with the recording available in the Outliner."""
    SCENE.frame_set(1)
    depsgraph = bpy.context.evaluated_depsgraph_get()
    body = bpy.data.objects[meta["name"]].evaluated_get(depsgraph)
    camera = SCENE.camera.rotation_euler.to_quaternion()
    view_space = camera.inverted().to_matrix()
    points = [view_space @ body.data.vertices[i].co for i in range(0, len(body.data.vertices), 21)]
    for b in rig.pose.bones:
        if b.custom_shape and any(g.is_visible for g in b.bone.collections):
            points.extend(view_space @ (b.matrix @ v.co) for v in b.custom_shape.data.vertices)
    center = V([(max(axis) + min(axis)) * 0.5 for axis in zip(*points)])
    distance = max(max(abs(x) / 0.53, abs(y) / 0.311) + z for x, y, z in (p - center for p in points))
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "PROPERTIES" and screen.name in ("Layout", "Animation"):
                area.spaces.active.context = "DATA"
            if area.type != "VIEW_3D":
                continue
            view = area.spaces.active
            viewport = view.overlay
            viewport.show_overlays = True
            viewport.show_extras = False
            viewport.show_cursor = False
            viewport.show_floor = False
            viewport.show_axis_x = viewport.show_axis_y = False
            viewport.show_relationship_lines = False
            viewport.show_object_origins = False
            view.shading.type = "SOLID"
            view.shading.color_type = "TEXTURE"
            view.shading.light = "STUDIO"
            view.shading.studio_light = "paint.sl"
            view.shading.show_cavity = True
            view.shading.cavity_type = "BOTH"
            view.shading.cavity_ridge_factor = 0.32
            view.shading.cavity_valley_factor = 0.55
            view.lens = 50
            view.region_3d.view_rotation = camera
            view.region_3d.view_location = camera @ center
            view.region_3d.view_distance = distance
    # Display no helper bones when an artist unhides Motion to switch takes.
    section = motion.data.collections.new("Recorded poses")
    section.is_visible = False
    for b in motion.data.bones:
        section.assign(b)
    motion.hide_set(False)
    motion.show_in_front = False
    motion.animation_data.action = bpy.data.actions["Idle"]
    SCENE.frame_set(1)
    select([rig])
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="DESELECT")
    key = next(
        k
        for k in ("Hand.R", "Step0.R", "Step0", "Wing.R", "Jaw0", "Lens", "Skull", DECK)
        if k in rig.pose.bones
    )
    rig.data.bones.active = rig.data.bones[key]
    rig.pose.bones[key].select = True
    bpy.data.texts.new(INDEX).write(json.dumps(meta, indent=2))
    bpy.data.texts.new("Using the controls").write(
        "THE THORN   /   " + meta["name"] + "\n\n"
        "Work in a copy. The Controls armature holds additive edits.\n"
        "Motion keeps the original action library. Select it in Object Mode\n"
        "and change the action in the Action Editor to start a different take.\n"
        "Set the end frame shown below, then return to Controls in Pose Mode.\n\n"
        "G moves a contact or the whole performance. R turns a joint.\n"
        "The floor oval is Master. Mint is left and coral is right.\n"
        "More controls are in Armature Data > Bone Collections.\n"
        "Leave Mechanism hidden. Match both end poses for a loop.\n"
        "I inserts keys. Save As, then use forge.sh bake on the copy.\n\n"
        + "\n".join(
            f"{name:<18}1-{1 + round(seconds * FPS)}" + ("   loop" if name in meta["signals"]["loop"] else "")
            for name, seconds in meta["clips"].items()
        )
    )
    bpy.context.view_layer.update()


def bake(out):
    """Flatten one corrected action in memory and sample the solved controls for Godot."""
    if not bpy.app.background or INDEX not in bpy.data.texts:
        raise ValueError("Bake a copy of a Thorn control rig through forge.sh.")
    if any(out.iterdir()):
        raise FileExistsError("A take needs its own empty directory.")
    meta = json.loads(bpy.data.texts[INDEX].as_string())
    kind = meta["kind"]
    if kind not in ROLES or Creature(kind, False).name != meta["name"]:
        raise ValueError("Unknown specimen")
    rig = bpy.data.objects["Controls"]
    motion = bpy.data.objects["Motion"]
    body = bpy.data.objects[meta["name"]]
    action = motion.animation_data.action
    if not action or action.name not in meta["clips"]:
        raise ValueError("Select a recorded action on Motion.")
    clip = action.name
    frames = {k: round(seconds * FPS) for k, seconds in meta["clips"].items()}
    if SCENE.render.fps != FPS or SCENE.render.fps_base != 1:
        raise ValueError("Keep the original 60 fps time base.")
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bind = {b.name: b.matrix_local.inverted() for b in motion.data.bones}
    solved = []
    for f in range(1, frames[clip] + 2):
        SCENE.frame_set(f)
        solved.append({name: rig.pose.bones[name].matrix @ inverse for name, inverse in bind.items()})
    if clip in meta["signals"]["loop"]:
        for k, first in solved[0].items():
            if max((a - b).length for a, b in zip(first, solved[-1][k])) > 0.00025:
                raise ValueError(f"Match the first and last poses of {clip} before baking. Check {k}.")

    # Keep one clean armature. Exporting Controls would bake editor helpers
    # into the game skin and duplicate every recorded action.
    motion.animation_data_clear()
    for a in list(bpy.data.actions):
        if a.name == clip or a.name not in frames:
            bpy.data.actions.remove(a)
    motion.name = meta["name"] + " rig"
    motion.data.name = motion.name
    result = bpy.data.actions.new(clip)
    result.use_fake_user = True
    motion.animation_data_create().action = result
    animator = Animator(motion)
    for f, pose in enumerate(solved, 1):
        animator.pose = pose
        animator.key(f)
        for key in ("Gular", "Vesicle"):
            if key in pose:
                bone = motion.pose.bones[key]
                # Artists can inflate the sac along just one axis. Strip
                # parent and bind rotations before measuring that stretch.
                local = pose[bone.parent.name].inverted() @ pose[key]
                bone.scale = (bind[key] @ local @ bone.bone.matrix_local).to_scale()
                bone.keyframe_insert(data_path="scale", frame=f)
    for layer in result.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for curve in bag.fcurves:
                    for key in curve.keyframe_points:
                        key.interpolation = "LINEAR"
    body.parent = motion
    for modifier in body.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = motion
    bpy.data.objects.remove(rig, do_unlink=True)
    for collection in motion.data.collections:
        collection.is_visible = True
    SCENE.frame_set(1)
    # Compare the edited clip to the handles before flattening, not the
    # exported channels, so a lost rotation or scale is observable.
    reference(motion, out, clip, solved, lengths=frames, substeps=1)
    write_glb(body, motion, out / (meta["name"] + ".glb"), frames)
    meta["take"] = clip
    (out / "art.json").write_text(json.dumps(meta, indent=2) + "\n")
    print("THORN TAKE OK", kind, clip, len(solved), "poses", flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :]
    if args[0] == "--bake":
        bake(Path(args[1]).resolve())
    else:
        generate(args[0])
