"""Photograph the saved mesh and action curves. Run via reel.sh from the root."""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector as V

sys.path.insert(0, str(Path(__file__).resolve().parent))
import habitat
import lens
import motion
import studio
import timing
from practicals import SetEffects

OUT = Path("build/shearjaw").resolve()
SCENE = bpy.context.scene
RIG = bpy.data.objects["Shearjaw rig"]
CAM = bpy.data.objects["Portrait"]


def setup():
    prefs = bpy.context.preferences.addons["cycles"].preferences
    choices = [v[0] for v in prefs.get_device_types(bpy.context)]
    for backend in ["METAL", "OPTIX", "CUDA", "HIP", "ONEAPI"]:
        if backend in choices:
            prefs.compute_device_type = backend
            prefs.refresh_devices()
            available = [d for d in prefs.devices if d.type == backend]
            if available:
                for d in prefs.devices:
                    d.use = d.type == backend
                SCENE.cycles.device = "GPU"
                print("Cycles", backend, available[0].name, flush=True)
                break
    SCENE.render.use_persistent_data = True
    SCENE.render.image_settings.file_format = "PNG"
    SCENE.render.image_settings.color_mode = "RGB"
    SCENE.cycles.use_animated_seed = False
    SCENE.cycles.adaptive_threshold = 0.024
    SCENE.cycles.use_denoising = True
    SCENE.cycles.seed = 166
    SCENE.camera = CAM


def pose(clip, f):
    RIG.animation_data.action = bpy.data.actions[clip]
    raw = 1 + motion.SUBSTEPS * f
    SCENE.frame_set(math.floor(raw), subframe=raw % 1)
    return raw


def point(view):
    CAM.location = view.camera
    studio.aim(CAM, view.aim)
    CAM.rotation_euler.rotate_axis("Z", view.roll)
    CAM.data.lens = view.lens
    CAM.data.dof.use_dof = view.stop > 0
    CAM.data.dof.aperture_blades = 9
    CAM.data.dof.aperture_fstop = max(view.stop, 1.0)
    CAM.data.dof.focus_distance = view.focus


def place(shot, t):
    chart = shot.chart(t)
    x = motion.START if shot.name in ("scent", "cry", "charge") else 0.0
    return max(0, min(chart, motion.LENGTHS[shot.clip])), V((x, 0, 0))


def expose(shot, t, cart, effects, blur):
    # Start at the far end of the trail. Key the dolly and camera on
    # the rig clock for relative motion blur.
    # The same time map drives the operator, particles, sound and animal.
    for obj in (cart, CAM):
        if obj.animation_data and obj.animation_data.action:
            bpy.data.actions.remove(obj.animation_data.action)
        obj.animation_data_clear()
    f, x = place(shot, t)
    dt = 0.5 / shot.frames
    speed = shot.chart(t + dt) - shot.chart(t - dt)
    SCENE.render.use_motion_blur = blur and 0.56 < f < motion.LENGTHS[shot.clip] - 0.56
    SCENE.render.motion_blur_shutter = 0.205 * speed * motion.SUBSTEPS
    keys = []
    if SCENE.render.use_motion_blur:
        for u in [t - dt, t, t + dt]:
            sample, pos = place(shot, u)
            if abs(sample - f) > 2:
                SCENE.render.use_motion_blur = False
                break
            cart.location = pos
            time = pose(shot.clip, sample)
            keys.append((time, pos, lens.compose(shot, u, RIG)))
    if SCENE.render.use_motion_blur:
        for time, pos, view in keys:
            cart.location = pos
            point(view)
            cart.keyframe_insert("location", frame=time)
            CAM.keyframe_insert("location", frame=time)
            CAM.keyframe_insert("rotation_euler", frame=time)
        for obj in (cart, CAM):
            bag = obj.animation_data.action.layers[0].strips[0].channelbags[0]
            for fc in bag.fcurves:
                for key in fc.keyframe_points:
                    key.interpolation = "LINEAR"
    cart.location = x
    pose(shot.clip, f)
    assert (RIG.matrix_world.translation - x).length < 0.0001, "Shot root drifted"
    nominal = lens.compose(shot, t, RIG)
    if SCENE.render.use_motion_blur:
        # Keep focus and focal length at the time of the exposure.
        CAM.data.dof.focus_distance = nominal.focus
        CAM.data.lens = nominal.lens
    else:
        point(nominal)
    effects.animate(shot, t, RIG)


def bloom():
    # Preserve the linear dynamic range of the muzzle and wet highlights
    # through the glare pass, before AgX rolls the highlights into white.
    nodes = bpy.data.node_groups.new("Diffusion", "CompositorNodeTree")
    SCENE.compositor_effects.new("Lens diffusion").node_group = nodes
    nodes.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    source = nodes.nodes.new("CompositorNodeRLayers")
    effect = nodes.nodes.new("CompositorNodeGlare")
    effect.inputs["Type"].default_value = "Fog Glow"
    effect.inputs["Quality"].default_value = "High"
    effect.inputs["Size"].default_value = 0.42
    effect.inputs["Threshold"].default_value = 1.35
    effect.inputs["Smoothness"].default_value = 0.31
    effect.inputs["Strength"].default_value = 0.22
    output = nodes.nodes.new("NodeGroupOutput")
    nodes.links.new(source.outputs["Image"], effect.inputs["Image"])
    nodes.links.new(effect.outputs["Image"], output.inputs["Image"])


def film(args):
    cart = bpy.data.objects.new("Run travel", None)
    SCENE.collection.objects.link(cart)
    RIG.parent = cart
    habitat.dress(SCENE)
    bloom()
    effects = SetEffects()
    directory = OUT / ("proofs" if args.mode == "proof" else "master")
    directory.mkdir(exist_ok=True)
    for shot in timing.CUTS:
        if args.shot and shot.name not in args.shot:
            continue
        frames = range(shot.frames)
        if args.mode == "proof":
            frames = sorted(
                {
                    0,
                    shot.frames // 2,
                    shot.frames - 1,
                    *{
                        "scent": [26],
                        "cry": [17, 24, 35],
                        "charge": [11, 12, 13],
                        "chase": [4, 8, 13, 25],
                        "flight": [6, 12, 39, 46],
                        "brace": [6, 11],
                        "slash": [5, 8, 9, 10, 11],
                    }.get(shot.name, []),
                }
            )
        for n in frames:
            i = timing.start(shot) + n
            path = directory / f"{i:04}.png"
            if args.resume and path.exists():
                continue
            if i < args.first or i >= args.end:
                continue
            print("Frame", i, shot.name, n, flush=True)
            expose(shot, n / shot.frames, cart, effects, True)
            studio.render(path, CAM, args.width, args.samples, 16 / 9)


def gallery(args):
    habitat.dress(SCENE)
    bloom()
    effects = SetEffects()
    for name, clip, f, xyz, focus, lens_mm, stop, ratio in [
        ("portrait", "Alert", 30, (3.46, -2.947, 0.936), (0.104, 0, 0.626), 60.1, 3.13, 1.60),
        ("stalk", "Alert", 11, (3.2, -3.07, 1.041), (0.092, 0, 0.649), 60, 3.26, 1.60),
        ("flight", "Pounce", 43, (1.893, -4.436, 0.502), (-0.005, 0, 0.664), 54, 3.22, 16 / 9),
        ("face", "Alert", 32, (1.974, -1.316, 0.916), (0.531, 0, 0.934), 60, 3.64, 1.6),
        ("touchdown", "Pounce", 64, (2.281, -3.38, 0.467), (0.17, 0, 0.523), 53.7, 2.81, 16 / 9),
    ]:
        if args.shot and name not in args.shot:
            continue
        pose(clip, f)
        key = next(c for c in timing.CUTS if c.clip == clip and c.first <= f <= c.last)
        effects.animate(key, (key.at(f) * timing.RATE - timing.start(key)) / key.frames, RIG)
        offset = motion.sample(clip, f).origin
        eye = RIG.pose.bones["Eye0.R"].head
        cam = V(xyz) + offset
        point(lens.View(cam, V(focus) + offset, lens_mm, stop, (cam - eye).length))
        studio.render(OUT / (name + ".png"), CAM, args.width, args.samples, ratio)


def turntable(args):
    # Four unbroken breaths per revolution. Stationary lights make the
    # scratches and different lusters legible as the silhouette rotates.
    draft = args.mode == "angles"
    folder = OUT / ("angles" if draft else "turntable")
    folder.mkdir(exist_ok=True)
    spindle = studio.turntable()
    RIG.parent = spindle
    point(lens.View(V((3.71, -3.4, 1.235)), V((0, 0, 0.582)), 67.5, 0, 1))
    for i in range(args.first, min(timing.REVOLUTION, args.end)):
        if draft and i % (timing.REVOLUTION // 8):
            continue
        path = folder / f"{i:04}.png"
        if args.resume and path.exists():
            continue
        spindle.rotation_euler.z = math.tau * i / timing.REVOLUTION
        pose("Idle", (8 + i * timing.FPS / timing.RATE) % timing.LENGTHS["Idle"])
        studio.render(path, CAM, args.width, args.samples, 1.6)


def study(args):
    folder = OUT / ("poses" if args.mode == "poses" else "study")
    folder.mkdir(exist_ok=True)
    studio.tracking_floor(grid=args.mode != "studio")
    lamps = {o: o.location.copy() for o in SCENE.objects if o.type == "LIGHT" and o.name != "Backdrop"}
    if args.mode == "studio":
        for name, clip, f, xyz, target, lens_mm in [
            ("neutral", "Idle", 9, (2.68, -3.47, 1.08), (0.073, 0, 0.642), 61),
            ("front", "Idle", 39, (4.189, -0.138, 1.27), (0.126, 0, 0.631), 60),
            ("back", "Idle", 7, (-2.17, -2.612, 1.643), (-0.02, 0, 0.62), 48.5),
            ("profile", "Idle", 7, (0.12, -4.17, 0.82), (0.072, 0, 0.632), 60.5),
            ("mouth", "Alert", 28, (1.87, -1.645, 1.014), (0.521, -0.06, 0.92), 67),
        ]:
            pose(clip, f)
            point(lens.View(V(xyz), V(target), lens_mm, 0, 1))
            studio.render(OUT / (name + ".png"), CAM, args.width, args.samples, 1.5)
        return
    # The two-second move has one exposure per imported sample. The replay
    # can then run at quarter speed with 24 distinct images per second.
    for i in range(max(0, args.first), min(192, args.end)):
        if args.mode == "poses" and i not in [0, 46, 55, 85, 112, 119, 128, 150, 191]:
            continue
        f = i / motion.SUBSTEPS
        pose("Pounce", f)
        for lamp, origin in lamps.items():
            lamp.location = origin + V((motion.leap(f).origin.x, 0, 0))
        for angle in ["Track", "Player"]:
            target = folder / f"{angle}-{i:04}.png"
            if args.resume and target.exists():
                continue
            point(lens.reference(angle, f))
            studio.render(target, CAM, args.width, args.samples, 4 / 3)


def main():
    parser = argparse.ArgumentParser()
    defaults = {
        "film": (2560, 48),
        "proof": (832, 9),
        "stills": (3456, 92),
        "poses": (608, 7),
        "study": (1200, 16),
        "studio": (2160, 42),
        "angles": (704, 9),
        "turntable": (2304, 36),
    }
    parser.add_argument("mode", choices=defaults)
    parser.add_argument("--first", type=int, default=0)
    parser.add_argument("--end", type=int, default=max(timing.TOTAL, timing.REVOLUTION))
    parser.add_argument("--shot", action="append")
    parser.add_argument("--width", type=int)
    parser.add_argument("--samples", type=int)
    parser.add_argument("--resume", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    args.width = args.width or defaults[args.mode][0]
    args.samples = args.samples or defaults[args.mode][1]
    setup()
    if args.mode in ("study", "studio", "poses"):
        study(args)
    elif args.mode in ("angles", "turntable"):
        turntable(args)
    elif args.mode == "stills":
        gallery(args)
    else:
        film(args)


if __name__ == "__main__":
    main()
