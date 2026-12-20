"""Build, skin, bake and export Shearjaw. Run via reel.sh from the project root."""

import json
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import anatomy
import atlas
import head
import motion
import skin
import spitter
import studio
from forms import Model, select

OUT = Path("build/shearjaw").resolve()


def reference(rig, folder, override=None, solved=None, lengths=motion.LENGTHS, substeps=motion.SUBSTEPS):
    """Record the skinning result before export for an independent engine check.

    Track each joint's endpoints and an off-axis point so twists are observable.
    For an edited clip, use the artist's poses before flattening the IK.
    """
    scene = bpy.context.scene
    original, frame = rig.animation_data.action, scene.frame_current
    markers = {}
    for bone in rig.data.bones:
        side = bone.matrix_local @ Vector((0.1, 0, 0))
        markers[bone.name] = (bone.head_local.copy(), bone.tail_local.copy(), side)
    bind = {b.name: b.matrix_local.inverted() for b in rig.data.bones}

    def label(text):
        raw = text.encode("utf8")
        stream.write(struct.pack("<I", len(raw)) + raw)

    def point(p):
        stream.write(struct.pack("<fff", p.x, p.z, -p.y))

    with (folder / "poses.bin").open("wb") as stream:
        label("Shearjaw 1")
        label("\n".join(markers))
        for group in markers.values():
            for p in group:
                point(p)
        for clip, length in lengths.items():
            label(clip)
            rig.animation_data.action = bpy.data.actions[clip]
            for f in range(1 + length * substeps):
                if clip != override:
                    scene.frame_set(f + 1)
                for name, group in markers.items():
                    pose = solved[f][name] if clip == override else rig.pose.bones[name].matrix @ bind[name]
                    for p in group:
                        point(pose @ p)
    rig.animation_data.action = original
    scene.frame_set(frame)


def check_glb(path, rig):
    """Check the actual GLB. A sampling offset would pop on every footfall."""
    with path.open("rb") as stream:
        magic, version, size, length, kind = struct.unpack("<4sIII4s", stream.read(20))
        assert (magic, version, size, kind) == (b"glTF", 2, path.stat().st_size, b"JSON")
        data = json.loads(stream.read(length))
    assert len(data["meshes"]) == len(data["skins"]) == 1
    assert len(data["skins"][0]["joints"]) == len(rig.data.bones)
    roots = data["scenes"][data.get("scene", 0)]["nodes"]
    assert any(data["nodes"][n].get("skin") == 0 for n in roots), "Skinned mesh must be a scene root"
    assert len(data["materials"]) == len(data["images"]) == 3
    assert all("bufferView" in img for img in data["images"])
    for prim in data["meshes"][0]["primitives"]:
        assert {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"} <= set(
            prim["attributes"]
        )
        mat = data["materials"][prim["material"]]
        assert {"normalTexture", "occlusionTexture"} <= set(mat)
        orm = mat["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]
        assert data["textures"][orm]["source"] == data["textures"][mat["occlusionTexture"]["index"]]["source"]
    assert {a["name"] for a in data["animations"]} == set(motion.LENGTHS)
    for clip in data["animations"]:
        name = clip["name"]
        samplers = [data["accessors"][s["input"]] for s in clip["samplers"]]
        start = min(s["min"][0] for s in samplers)
        end = max(s["max"][0] for s in samplers)
        print(f"{name}: {start:.6f}–{end:.6f} s", flush=True)
        assert abs(start) < 1e-6 and abs(end * motion.FPS - motion.LENGTHS[name]) < 0.001
    print("GLB checked", len(data["animations"]), "clips", len(rig.data.bones), "bones")


def export(body, rig, folder):
    select([rig, body])
    path = folder / "Shearjaw.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        use_selection=True,
        export_tangents=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_frame_range=False,
        export_anim_slide_to_zero=True,
        # Avoid an extra transform above the skinned mesh. Its joints
        # already carry all root travel, including the full Ambush run.
        export_armature_object_remove=True,
        export_cameras=False,
        export_lights=False,
    )
    check_glb(path, rig)


def organize_rig(rig):
    """Make the baked actions and the underlying deform bones easy to edit."""
    groups = [
        ("Spine", "Pelvis Thorax Neck Skull", "THEME04"),
        ("Legs", "Thigh Shin Heel Foot", "THEME03"),
        ("Arms", "Arm Forearm Palm", "THEME04"),
        ("Fingers", "Digit Tip", "THEME05"),
        ("Eyes and lids", "Eye Upper Lower", "THEME09"),
        ("Mouth and throat", "Jaw Tongue Curl Gular Ala", "THEME02"),
        ("Muscle and breathing", "Biceps Vastus Flank", "THEME06"),
        ("Shoulder plates", "Scute", "THEME03"),
        ("Spitter", "Cradle Barrel", "THEME09"),
    ]
    rig.show_in_front = True
    for title, parts, palette in groups:
        collection = rig.data.collections.get(title) or rig.data.collections.new(title)
        for bone in rig.data.bones:
            if bone.name.split(".")[0].rstrip("-012") in parts.split():
                collection.assign(bone)
                bone.color.palette = palette
    assert all(len(bone.collections) == 1 for bone in rig.data.bones)

    # Pose markers belong to the action, so a cut to another clip always
    # replaces the timing notes as well. Numbers here are chart frames.
    stride = [(0, "Right plant"), (9, "Left plant")]
    pounce = [(24, "Coil"), (28, "Launch"), (43, "Apex"), (58, "Plant"), (66, "Lift palm")]
    events = {
        "Idle": [(29, "Glance"), (54, "Blink"), (81, "Growl"), (136, "Blink again")],
        "Alert": [(10, "Listen"), (20, "Inhale"), (27, "Call"), (51, "Jaw snap")],
        "Walk": [(0, "Right plant"), (14, "Left plant")],
        "Run": stride,
        "Gather": stride,
        "Ambush": stride
        + [(18, "Right push"), (27, "Left push"), (36, "Brake")]
        + [(f + 34, label) for f, label in pounce],
        "Pounce": pounce,
        "Leap": [(0, "Launch"), (15, "Apex"), (30, "Contact")],
        "Land": [(0, "Contact"), (6, "Compression"), (8, "Lift palm")],
        "Guard": [(21, "Feint"), (53, "Tilt"), (68, "Blink")],
        "Rake": [(5, "Wind up"), (10, "Strike"), (15, "Follow through")],
        "Swipe": [(6, "Draw"), (11, "Strike"), (15, "Follow through")],
        "Shoot": [(5, "Fire"), (7, "Full recoil"), (15, "Spring return")],
        "Hit": [(3, "Flinch"), (7, "Head recoil")],
        "Death": [(5, "Stagger"), (20, "Brace"), (23, "Impact"), (34, "Settle")],
    }
    for clip, length in motion.LENGTHS.items():
        action = bpy.data.actions[clip]
        action.use_frame_range = True
        action.frame_start = 1
        action.frame_end = 1 + length * motion.SUBSTEPS
        for f, label in events[clip]:
            marker = action.pose_markers.get(label) or action.pose_markers.new(label)
            marker.frame = 1 + f * motion.SUBSTEPS


def prepare_view(scene, rig):
    """Open on the textured, posed animal. Keep studio fixtures out of the way."""
    rig.animation_data.action = bpy.data.actions["Idle"]
    scene.frame_start = 1
    scene.frame_end = motion.LENGTHS["Idle"] * motion.SUBSTEPS + 1
    scene.frame_set(1 + 8 * motion.SUBSTEPS)
    scene.camera = bpy.data.objects["Portrait"]
    scene.cycles.samples = 64
    organize_rig(rig)
    # Solid texture view reads the active image, independently of the
    # shader graph. Show the painted surface on opening the packed file.
    skin_mesh = bpy.data.objects["Shearjaw"].data
    skin_mesh.name = "Shearjaw skin"
    for mat in skin_mesh.materials:
        nodes = mat.node_tree.nodes
        albedo = nodes["Principled BSDF"].inputs["Base Color"].links[0].from_node
        for node in nodes:
            node.select = node == albedo
        nodes.active = albedo
    for obj in scene.objects:
        if obj.type in ("CAMERA", "LIGHT") or obj.name == "Studio floor":
            obj.hide_select = True
    for screen in bpy.data.screens:
        for area in screen.areas:
            editing = screen.name == "Animation"
            if editing and area.type == "DOPESHEET_EDITOR":
                area.spaces.active.mode = "ACTION"
                area.spaces.active.show_pose_markers = True
            if area.type == "VIEW_3D":
                space = area.spaces.active
                space.shading.color_type = "TEXTURE"
                space.overlay.show_overlays = editing
                if editing:
                    space.overlay.show_extras = False
                    space.overlay.show_relationship_lines = False
                space.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
                space.region_3d.view_distance = 2.52
                space.region_3d.view_location = (0.092, 0, 0.65)
    select([rig])


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    OUT.mkdir(exist_ok=True, parents=True)
    folder = OUT / "maps"
    folder.mkdir(exist_ok=True)
    draft = "--draft" in sys.argv
    m = Model()
    anatomy.build(m)
    head.build(m)
    spitter.build(m)
    body = skin.fuse(m, draft)
    rig = skin.rig(m)
    slots = atlas.merge(m, body)
    atlas.project(body, folder, 2048 if draft else 4096)
    images = atlas.shade(slots, folder)
    studio.setup(scene)
    motion.bake(rig)
    reference(rig, OUT)
    export(body, rig, OUT)
    for image in images.values():
        image.pack()
    prepare_view(scene, rig)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "Shearjaw.blend"), compress=True)


if __name__ == "__main__":
    build()
