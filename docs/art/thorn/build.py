"""Build one Thorn at a time with Blender. See forge.sh."""

import argparse
import importlib
import json
import struct
import sys
from pathlib import Path

import bpy
from mathutils import Vector as V

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shearjaw")]
import atlas
import skin
import studio
from forms import select
from tissue import Creature, ROLES

OUT = Path("build/thorn").resolve()
HEIGHTS = (1.88, 2.74, 2.13, 1.73, 2.49, 7.48, 3.1, 16.5, 21.1, 26.6)
CENTERS = (
    (0.06, 0, 0.917),
    (0.04, 0, 1.31),
    (0, 0, 1.295),
    (0.06, 0, 0.825),
    (0, 0, 1.176),
    (-0.245, 0, 2.42),
    (0.04, 0, 1.45),
    (0, 0, 7.82),
    (-0.45, 0, 7.25),
    (-0.81, -7.5, 12.64),
)
FACE = (
    (0.282, 0, 1.567),
    (0.43, 0, 2.255),
    (0.28, 0, 1.703),
    (0.433, 0, 1.36),
    (0.336, 0, 1.816),
    (3.15, 0, 2.52),
    (0.427, 0, 2.28),
    (0, 0, 13.1),
    (7.15, 0, 9.84),
    (-3, -4, 21.8),
)


def light(m):
    scene = bpy.context.scene
    cameras = studio.setup(scene)
    i = ROLES.index(m.kind)
    scale = HEIGHTS[i] / 1.27
    for lamp in scene.objects:
        if lamp.type == "LIGHT":
            lamp.location *= scale
            lamp.data.energy *= scale**2
            lamp.data.size *= scale
            lamp.data.size_y *= scale
    floor = bpy.data.objects["Studio floor"]
    if m.apex:
        floor.scale *= scale
        for cam in cameras.values():
            cam.data.clip_end = 200 * scale
    floor.data.materials[0] = studio.material("Ironstone", (0.018, 0.024, 0.034), 0.81)
    bpy.data.objects["Backdrop"].data.color = (0.41, 0.61, 0.88)
    bpy.data.objects["Backdrop"].data.energy *= 0.29
    bpy.data.objects["Fill"].data.energy *= 0.89
    bpy.data.objects["Strip"].data.energy *= 0.87
    center = V(CENTERS[i])
    for key, eye in [
        ("Portrait", (2.46, -1.77, 1.21)),
        ("Front", (3.09, 0.01, 1.14)),
        ("Profile", (0.23, -3.04, 1.09)),
        ("Back", (-2.65, 1.82, 1.65)),
        ("Head", (1.46, -1.07, 1.03)),
    ]:
        cam = cameras[key]
        subject = center if key != "Head" else V(FACE[i])
        if m.kind == "spine":
            eye = dict(
                Portrait=(1.629, 2.61, 1.19),
                Front=(0.01, 3.09, 1.19),
                Profile=(3.04, 0.24, 1.12),
                Back=(-1.63, -2.58, 1.49),
                Head=(0.694, 1.653, 0.936),
            )[key]
        cam.data.lens = 60
        cam.location = subject + (V(eye) - V((0, 0, 0.87))) * scale
        if key == "Head" and m.apex:
            cam.location = subject + (cam.location - subject) * (
                {"spine": 0.38, "lancer_spire": 0.383, "colossus": 0.322}.get(m.kind, 0.675)
            )
        if key == "Profile" and m.kind == "howler":
            subject.x = -0.233
            cam.location.x = -0.196
            cam.location.y *= 1.12
        studio.aim(cam, subject)
    return cameras


def write_glb(body, rig, path, clips):
    select([rig, body])
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        use_selection=True,
        export_tangents=True,
        export_animation_mode="ACTIONS",
        export_force_sampling=True,
        export_frame_range=False,
        export_anim_slide_to_zero=True,
        export_armature_object_remove=True,
        export_cameras=False,
        export_lights=False,
    )
    with path.open("rb") as file:
        magic, version, size, length, kind = struct.unpack("<4sIII4s", file.read(20))
        assert (magic, version, size, kind) == (b"glTF", 2, path.stat().st_size, b"JSON")
        data = json.loads(file.read(length))
    assert len(data["skins"]) == len(data["meshes"]) == 1
    assert len(data["skins"][0]["joints"]) == len(rig.data.bones)
    assert len(data["materials"]) == len(data["images"]) == 3
    for surface in data["meshes"][0]["primitives"]:
        assert {"POSITION", "NORMAL", "TANGENT", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0"} <= set(
            surface["attributes"]
        )
    assert {a["name"] for a in data["animations"]} == set(clips)


def export(m, rig, folder, clips):
    assert len(m.bones) == len(rig.data.bones)
    write_glb(m.main, rig, folder / (m.name + ".glb"), clips)

    def engine(v):
        return [v.x, v.z, -v.y] if v is not None else None

    manifest = {
        "kind": m.kind,
        "name": m.name,
        "joints": len(m.bones),
        "clips": clips,
        "muzzle": engine(m.bore),
        "attachments": {k: engine(v) for k, v in m.attachments.items()},
        "center": engine(m.grip),
        "signals": m.signals,
    }
    (folder / "art.json").write_text(json.dumps(manifest, indent=2) + "\n")
    print(m.name, "GLB checked", len(clips), "clips", len(m.bones), "joints", flush=True)


def save(m, folder, rig, images):
    scene = bpy.context.scene
    for image in images.values():
        image.pack()
    for mat in m.main.data.materials:
        nodes = mat.node_tree.nodes
        nodes.active = nodes["Principled BSDF"].inputs["Base Color"].links[0].from_node
    rig.show_in_front = True
    select([rig])
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                v = area.spaces.active
                v.shading.color_type = "TEXTURE"
                v.overlay.show_overlays = screen.name == "Animation"
                v.region_3d.view_rotation = scene.camera.rotation_euler.to_quaternion()
                v.region_3d.view_distance = 3.92 * m.mass
                v.region_3d.view_location = V(CENTERS[ROLES.index(m.kind)])
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(folder / (m.name + ".blend")), compress=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("kind", choices=ROLES)
    parser.add_argument("--draft", action="store_true")
    parser.add_argument("--shape", action="store_true")
    parser.add_argument("--reuse", action="store_true")
    parser.add_argument("--angles", default="Portrait,Front,Profile,Back,Head")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = Creature(args.kind, args.draft)
    folder = OUT / (("draft-" if m.draft else "") + m.kind)
    maps = folder / "maps"
    maps.mkdir(exist_ok=True, parents=True)
    importlib.import_module(m.name.lower()).build(m)
    assert m.main and not m.clay
    rig = skin.rig(m)
    rig.name = m.name + " rig"
    slots = atlas.merge(m, m.main)
    for mat, name in zip(slots, (" cuticle", " eyes", " signal")):
        mat.name = m.name + name
    m.main.name = m.name
    print(m.name, len(m.main.data.vertices), "verts", len(m.main.data.polygons), "faces", flush=True)
    if not args.reuse:
        atlas.project(m.main, maps, 2048 if m.draft else 4096, palette=ROLES.index(m.kind) + 1)
    else:
        atlas.unwrap(m.main)
    images = atlas.shade(slots, maps)
    cams = light(m)
    if not args.shape:
        if m.apex:
            import apex_motion as performance
        else:
            import performance
        import sculpt

        clips = performance.bake(m, rig)
        counts = {k: round(v * performance.FPS) for k, v in clips.items()}
        sculpt.reference(rig, folder, lengths=counts, substeps=1)
        export(m, rig, folder, clips)
    save(m, folder, rig, images)
    for angle in filter(None, args.angles.split(",")):
        studio.render(
            folder / (angle + ".png"),
            cams[angle],
            840 if m.draft else 1440,
            5 if m.draft else 16,
            ratio=1.4 if angle == "Head" else 1,
        )


if __name__ == "__main__":
    main()
