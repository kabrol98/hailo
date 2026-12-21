"""Create a native Blender correction rig over the sampled performance."""

import sys
from math import cos, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import motion
import timing
from forms import select

scene = bpy.context.scene
SIDES = (".L", ".R")
BASE = Path(bpy.data.filepath).parent
GOLD = (1, 0.69, 0.22)
MINT = (0.22, 0.94, 0.78)
CORAL = (1, 0.38, 0.22)


def motion_link(bone, motion, name, kind="COPY_TRANSFORMS", space=None):
    constraint = bone.constraints.new(kind)
    constraint.target = motion
    constraint.subtarget = name
    constraint.name = "Performance"
    constraint.owner_space = "POSE"
    constraint.target_space = "POSE"
    if space:
        ctrl, reference = space
        constraint.owner_space = "CUSTOM"
        constraint.space_object = ctrl
        constraint.space_subtarget = reference
    return constraint


def control_skeleton(rig):
    # The master and all step handles have their local axes aligned to the
    # ground. Put the hock pivot at the ball so flexion keeps the toes down.
    bpy.ops.object.mode_set(mode="EDIT")
    edit = rig.data.edit_bones

    def add(name, start=(0, 0, 0), parent=None, match=None):
        b = edit.new(name)
        b.use_deform = False
        b.head = start
        b.tail = b.head + Vector((0, 0.1, 0))
        if match:
            other = edit[match]
            b.tail = b.head + other.tail - other.head
            b.roll = other.roll
        if parent:
            b.parent = edit[parent]
        return b

    edit["Pelvis"].parent = add("Master")
    for s in SIDES:
        palm, heel, ball = [edit[x + s].head.copy() for x in ("Palm", "Heel", "Foot")]
        add("M.Wrist" + s, palm, "Master", "Palm" + s)
        add("Hand" + s, palm, "M.Wrist" + s, "Palm" + s)
        add("M.Step" + s, ball, "Master")
        add("Step" + s, ball, "M.Step" + s)
        add("M.Roll" + s, ball, "Step" + s, "Heel" + s)
        add("Roll" + s, ball, "M.Roll" + s, "Heel" + s)
        add("M.Hock" + s, heel, "Roll" + s)
        add("M.Toe" + s, ball, "Step" + s, "Foot" + s)
        side = 1 if s == ".L" else -1
        add("Blink" + s, (0.556, side * 0.21, 0.937), "Skull")
    bpy.ops.object.mode_set(mode="OBJECT")


def link_limbs(rig, source, s):
    # Follow the absolute wrist and ball from the recording. A correction
    # to the chest can then bend the elbows without pulling the hands away.
    p = rig.pose.bones
    for name, target in (("Forearm", "Hand"), ("Shin", "M.Hock")):
        c = p[name + s].constraints.new("IK")
        c.name = "Reach" if name == "Forearm" else "Plant"
        c.target = rig
        c.subtarget = target + s
        c.chain_count = 2
        c.use_stretch = False
        c.iterations = 160
    frame = (rig, "Master")
    foot = (rig, "Step" + s)
    motion_link(p["M.Wrist" + s], source, "Palm" + s, space=frame)
    motion_link(p["M.Step" + s], source, "Foot" + s, "COPY_LOCATION", frame)
    motion_link(p["M.Toe" + s], source, "Foot" + s, "COPY_ROTATION", foot)
    motion_link(p["M.Roll" + s], source, "Heel" + s, "COPY_ROTATION", foot)
    for joint, target in [("Palm", "Hand"), ("Heel", "Roll"), ("Foot", "M.Toe")]:
        c = motion_link(p[joint + s], rig, target + s, "COPY_ROTATION")
        c.name = "Orient"


def blink(rig, side):
    """One short vertical pull closes all three eyes on a side."""
    control = rig.pose.bones["Blink" + side]
    stop = control.constraints.new("LIMIT_LOCATION")
    stop.owner_space = "LOCAL"
    stop.use_min_z = stop.use_max_z = stop.use_transform_limit = True
    stop.min_z, stop.max_z = -0.05, 0
    for i in range(3):
        for lid, angle in (("Upper", 0.45), ("Lower", -0.52)):
            name = lid + str(i) + side
            bone = rig.pose.bones[name]
            turn = angle * (1.02 if side == ".L" else -1.02)
            c = bone.constraints.new("TRANSFORM")
            c.target, c.subtarget = rig, control.name
            c.target_space = c.owner_space = "LOCAL"
            c.map_to = "ROTATION"
            c.map_to_y_from = "Z"
            c.from_min_z, c.from_max_z = -0.05, 0
            c.to_min_y_rot, c.to_max_y_rot = turn, 0
            c.mix_mode_rot = "AFTER"
            # The base clip can already be blinking under the override.
            clamp = bone.constraints.new("LIMIT_ROTATION")
            clamp.owner_space = "LOCAL"
            clamp.use_limit_y = True
            clamp.min_y, clamp.max_y = sorted((0, turn))


def overlay():
    rig = bpy.data.objects["Shearjaw rig"]
    source = rig.copy()
    source.data = rig.data.copy()
    source.name = "Motion"
    source.data.name = "Recorded poses"
    scene.collection.objects.link(source)
    rig.name = "Controls"
    rig.data.name = "Pose controls"
    rig.animation_data_clear()
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.objects.active = rig
    control_skeleton(rig)
    # Evaluate each local correction after the sampled local transform,
    # keeping animator keys separate from the 96 Hz source library.
    for bone in source.pose.bones:
        name = bone.name
        if name.split(".")[0] in ("Palm", "Foot", "Heel"):
            continue
        c = motion_link(rig.pose.bones[name], source, name)
        c.owner_space = c.target_space = "LOCAL"
        c.mix_mode = "BEFORE_FULL"
    for s in SIDES:
        link_limbs(rig, source, s)
        blink(rig, s)
    for group in source.data.collections:
        group.is_visible = False
    scene.frame_set(scene.frame_current)
    return rig, source


def ellipse(center, a, b, count=48):
    center, a, b = map(Vector, (center, a, b))
    return [center + a * cos(tau * i / count) + b * sin(tau * i / count) for i in range(count)]


def shapes(rig):
    """Draw in bind coordinates. Store the outlines in each joint's local space."""
    groups = {}
    for c in list(rig.data.collections):
        rig.data.collections.remove(c)
    for name in ("Body", "Limbs", "Equipment", "Face", "Fingers", "Mechanism"):
        group = rig.data.collections.new(name)
        group.is_visible = name not in {"Mechanism", "Fingers", "Face"}
        groups[name] = group

    def widget(key, group, points, color=GOLD, *, translate=False, rotate=True, width=2.0):
        bone = rig.pose.bones[key]
        data = bone.bone
        groups[group].assign(data)
        data.color.palette = "CUSTOM"
        data.color.custom.normal = color
        data.color.custom.select = (1, 0.88, 0.43)
        data.color.custom.active = (1, 1, 0.94)
        bone.lock_location = (not translate,) * 3
        bone.lock_rotation = (not rotate,) * 3
        bone.lock_scale = (True,) * 3
        bone.rotation_mode = "XYZ"
        # Unlinked shape data is reachable through the bone. It stays out
        # of the scene, exports and the Outliner without a hidden collection.
        mesh = bpy.data.meshes.new("Outline · " + key)
        local = data.matrix_local.inverted()
        vertices = [local @ Vector(v) for v in points]
        if key in ("Skull", "Jaw") or key.startswith("Step"):
            for _ in range(2):
                vertices = [
                    a.lerp(b, t) for a, b in zip(vertices, vertices[1:] + vertices[:1]) for t in (0.23, 0.77)
                ]
        mesh.from_pydata(vertices, [(i - 1 if i else len(vertices) - 1, i) for i in range(len(vertices))], [])
        bone.custom_shape = bpy.data.objects.new(mesh.name, mesh)
        bone.use_custom_shape_bone_size = False
        bone.custom_shape_wire_width = width
        return bone

    deck = ellipse((0, 0, 0.012), (0.704, 0, 0), (0, 0.637, 0), 64)
    deck[0].x += 0.092
    widget("Master", "Body", deck, translate=True)
    widget("Pelvis", "Body", ellipse((-0.315, 0, 0.696), (0.202, 0, -0.068), (0, 0.37, 0)), translate=True)
    widget("Thorax", "Body", ellipse((0.054, 0, 0.819), (-0.058, 0, 0.256), (0, 0.37, 0)))
    brow = [
        (0.741, 0.0, 0.889),
        (0.696, 0.124, 0.913),
        (0.502, 0.202, 0.978),
        (0.31, 0.16, 0.956),
        (0.28, 0, 0.934),
        (0.31, -0.16, 0.956),
        (0.502, -0.202, 0.978),
        (0.696, -0.124, 0.913),
    ]
    widget("Skull", "Body", brow)
    widget(
        "Jaw",
        "Body",
        [
            (0.424, -0.073, 0.716),
            (0.595, -0.09, 0.602),
            (0.719, -0.049, 0.582),
            (0.72, 0.049, 0.582),
            (0.595, 0.09, 0.602),
            (0.424, 0.073, 0.716),
            (0.595, 0, 0.633),
        ],
    )
    widget("Neck", "Face", ellipse((0.28, 0, 0.882), (-0.026, 0, 0.165), (0, 0.171, 0)))
    group = "Equipment"
    widget("Cradle", group, ellipse((0.1, 0, 1.15), (0, 0.116, 0), (0, 0, 0.12)))
    slide = widget(
        "Barrel",
        group,
        [(0.42, -0.063, 1.226), (0.54, 0, 1.226), (0.42, 0.063, 1.226), (0.451, 0, 1.226)],
        translate=True,
        rotate=False,
    )
    slide.lock_location = (True, False, True)
    for s, side, color in [(".L", 1, MINT), (".R", -1, CORAL)]:
        # Asymmetric outline indicates the forward edge even from above.
        step = [
            (-0.496, 0.233, 0.009),
            (-0.397, 0.161, 0.009),
            (-0.159, 0.145, 0.009),
            (-0.04, 0.229, 0.009),
            (-0.057, 0.358, 0.009),
            (-0.145, 0.414, 0.009),
            (-0.385, 0.399, 0.009),
            (-0.496, 0.327, 0.009),
        ]
        limbs = "Limbs"
        widget("Step" + s, limbs, [(x, side * y, z) for x, y, z in step], color, translate=True)
        widget(
            "Roll" + s,
            limbs,
            [
                (x, side * 0.285, z)
                for x, z in [
                    (-0.53, 0.133),
                    (-0.593, 0.232),
                    (-0.572, 0.346),
                    (-0.528, 0.274),
                    (-0.551, 0.266),
                    (-0.563, 0.232),
                ]
            ],
            color,
        )
        widget(
            "Hand" + s,
            limbs,
            ellipse((0.457, side * 0.407, 0.235), (0.096, 0, 0.041), (0, 0.128, 0)),
            color,
            translate=True,
        )
        widget(
            "Scute" + s,
            group,
            [
                (x, side * y, z)
                for x, y, z in [
                    (0.078, 0.322, 1.13),
                    (-0.154, 0.478, 1.247),
                    (-0.234, 0.491, 1.208),
                    (-0.148, 0.455, 1.191),
                ]
            ],
            color,
        )
        switch = widget(
            "Blink" + s,
            "Face",
            [
                (x, side * 0.228, z)
                for x, z in [(0.51, 0.942), (0.556, 0.953), (0.602, 0.942), (0.556, 0.931)]
            ],
            color,
            translate=True,
            rotate=False,
        )
        switch.lock_location = (True, True, False)
        for i in (-1, 0, 1):
            for part, radius in (("Digit", 0.034), ("Tip", 0.023)):
                name = f"{part}{i}" + s
                mat = rig.data.bones[name].matrix_local
                widget(
                    name,
                    "Fingers",
                    [mat @ v for v in ellipse((0, 0.03, 0), (radius, 0, 0), (0, 0, radius), 20)],
                    color,
                    width=1.6,
                )
        for i in range(3):
            name = f"Eye{i}" + s
            mat = rig.data.bones[name].matrix_local
            widget(
                name,
                "Face",
                [mat @ v for v in ellipse((0, 0.034, 0), (0.017, 0, 0), (0, 0, 0.017), 24)],
                color,
                width=1.5,
            )
    for name in ("Tongue", "Curl"):
        origin = rig.data.bones[name].tail_local
        widget(name, "Face", ellipse(origin, (0.031, 0, 0), (0, 0, 0.045)), width=1.6)

    for bone in rig.data.bones:
        if not bone.collections:
            groups["Mechanism"].assign(bone)
            bone.hide_select = True
        rig.pose.bones[bone.name].select = False
    rig.data.collections.active = groups["Body"]
    rig.data.bones.active = rig.data.bones["Hand.R"]
    rig.pose.bones["Hand.R"].select = True


def prepare(rig, source):
    shapes(rig)
    studio = bpy.data.collections.new("Studio")
    scene.collection.children.link(studio)
    for obj in list(scene.collection.objects):
        if obj.type in ("CAMERA", "LIGHT") or obj.name == "Studio floor":
            studio.objects.link(obj)
            scene.collection.objects.unlink(obj)
    for screen in bpy.data.screens:
        for area in screen.areas:
            space = area.spaces.active
            if area.type == "PROPERTIES" and screen.name in ("Layout", "Animation"):
                space.context = "DATA"
            if area.type != "VIEW_3D" or screen.name not in ("Layout", "Animation"):
                continue
            space.overlay.show_overlays = True
            space.overlay.show_extras = False
            space.overlay.show_cursor = False
            space.overlay.show_floor = False
            space.overlay.show_axis_x = space.overlay.show_axis_y = False
            space.overlay.show_relationship_lines = False
            space.overlay.show_object_origins = False
            space.shading.type = "SOLID"
            space.shading.light = "STUDIO"
            space.shading.studio_light = "paint.sl"
            space.shading.show_cavity = True
            space.shading.cavity_type = "BOTH"
            space.shading.cavity_ridge_factor = 0.33
            space.shading.cavity_valley_factor = 0.62
            space.region_3d.view_rotation = Vector((-0.617, 0.787, -0.32)).to_track_quat("-Z", "Y")
            space.region_3d.view_distance = 2.37
            space.region_3d.view_location = (0, 0, 0.61)
    source.animation_data.action = bpy.data.actions["Idle"]
    scene.frame_set(17)
    select([rig])
    bpy.ops.object.mode_set(mode="POSE")
    bpy.context.view_layer.update()


def verify(rig, source):
    """Prove that adding controls leaves the original clips intact."""
    peak = 0.0
    count = 0
    for clip in motion.LENGTHS:
        action = bpy.data.actions[clip]
        source.animation_data.action = action
        pairs = [(b, rig.pose.bones[b.name]) for b in source.pose.bones]
        for f in range(1, int(action.frame_range.y) + 1):
            scene.frame_set(f)
            count += 1
            for a, b in pairs:
                peak = max(peak, (a.head - b.head).length, (a.tail - b.tail).length)
                # A twist can leave both ends of the bone in place.
                assert (a.x_axis - b.x_axis).length < 0.001, (clip, f, a.name)
        assert all(c.is_valid for b in rig.pose.bones for c in b.constraints)
    print(f"Control rig compared against {count} poses. Peak difference {peak * 1000:.4f} mm.")
    assert peak < 0.00004
    source.animation_data.action = bpy.data.actions["Idle"]
    scene.frame_set(17)
    p = rig.pose.bones
    # Lower the torso, lift the near wrist, flex one hock and close one
    # set of eyes. The other three contact points should stay in place.
    p["Pelvis"].location.z = -0.042
    p["Hand.R"].location.y = -0.082
    p["Roll.L"].rotation_euler.x = 0.14
    p["Blink.R"].location.z = -0.05
    bpy.context.view_layer.update()
    for name in ("Palm.L", "Foot.L", "Foot.R"):
        assert (p[name].head - source.pose.bones[name].head).length < 0.0001, name
    assert (p["Hand.R"].head - p["Palm.R"].head).length < 0.0001
    assert (p["Palm.R"].head - source.pose.bones["Palm.R"].head).length > 0.081
    for i in range(3):
        for name, turn in (("Upper", -0.459), ("Lower", 0.5304)):
            b = p[f"{name}{i}.R"]
            local = (
                b.bone.matrix_local.inverted()
                @ b.parent.bone.matrix_local
                @ b.parent.matrix.inverted()
                @ b.matrix
            )
            assert abs(local.to_euler().y - turn) < 0.0001
    for bone in p:
        bone.matrix_basis = Matrix.Identity(4)
    scene.frame_set(17)
    print("SHEARJAW CONTROLS OK")


def bake(folder):
    """Flatten the active take in an unsaved process, preserving the source on disk."""
    from sculpt import export, reference

    # Never clean up actions in an artist's interactive session.
    if not bpy.app.background:
        raise RuntimeError("Run bake with reel.sh from the checkout.")
    rig = bpy.data.objects["Controls"]
    source = bpy.data.objects["Motion"]
    body = bpy.data.objects["Shearjaw"]
    action = source.animation_data.action
    if not action or action.name not in motion.LENGTHS:
        raise ValueError("Select one of the original actions on Motion.")
    if (folder / "Shearjaw.glb").exists():
        raise FileExistsError("Use a fresh folder for the new take.")
    if bpy.context.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    name = action.name
    # When a take loops, verify the final position and rotation of every
    # joint. This also catches an artist key extending past the clip.
    solved = []
    for frame in range(1, 2 + motion.SUBSTEPS * motion.LENGTHS[name]):
        scene.frame_set(frame)
        solved.append(
            {b.name: rig.pose.bones[b.name].matrix @ b.matrix_local.inverted() for b in source.data.bones}
        )
    if name in timing.LOOPS:
        for key, mat in solved[0].items():
            last = solved[-1][key]
            if max((a - b).length for a, b in zip(mat, last)) > 0.00015:
                raise ValueError(f"Match the first and last poses of {name} before baking. Check {key}.")
    # The game gets the standard armature and all its other clips. Do not
    # let the exporter's action search pick up correction keys or IK goals.
    source.animation_data_clear()
    for candidate in list(bpy.data.actions):
        if candidate.name == name or candidate.name not in motion.LENGTHS:
            bpy.data.actions.remove(candidate)
    # Reuse the armature's original slot name in the edited action.
    source.name = "Shearjaw rig"
    corrected = bpy.data.actions.new(name)
    corrected.use_fake_user = True
    source.animation_data_create().action = corrected
    animator = motion.Animator(source)
    for frame, pose in enumerate(solved, 1):
        animator.pose = pose
        animator.key(frame)
    body.parent = source
    for modifier in body.modifiers:
        if modifier.type == "ARMATURE":
            modifier.object = source
    # Blender only gathers unused actions from a single-armature scene.
    # The solved controls are no longer needed in this disposable process.
    bpy.data.objects.remove(rig, do_unlink=True)
    for group in source.data.collections:
        group.is_visible = True
    scene.frame_set(1)
    reference(source, folder, name, solved)
    export(body, source, folder)
    print("SHEARJAW TAKE OK", name, len(solved), "poses")


if __name__ == "__main__":
    if "--bake" in sys.argv:
        bake(Path(sys.argv[sys.argv.index("--bake") + 1]).resolve())
    else:
        controls, performance = overlay()
        prepare(controls, performance)
        verify(controls, performance)
        bpy.data.texts.new("Using the controls").write("""SHEARJAW    /    ANIMATION

Controls opens in Pose Mode. Move the wrist and foot rings with G.
The hips move independently. Roll bends the hock about the planted foot.
Rotate the head, jaw, breastbone or plates with R. The large floor ring
moves the whole performance. Use Alt G or Alt R to clear changes.
Show Face and Fingers under Bone Collections for fine adjustments.
Pull Blink down 5 cm to shut three eyes. Slide Barrel for recoil.

Use I to key only your changes. Save the new take as a separate file.
To change the underlying clip, enter Object Mode, select Motion in
the Outliner, and choose a clip in the Animation workspace's Action Editor.
Set the playback end to the action's last frame. Return to Controls
in Pose Mode. The correction layer stays in place when you switch clips.

See the Shearjaw README for baking a take to GLB and the game viewer.
""")
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(BASE / "Shearjaw-controls.blend"), compress=True)
