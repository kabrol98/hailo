"""Turns the sculpt and gun.py into game meshes with baked maps.

    blender -b --factory-startup --python-exit-code 1 -P docs/art/vk9/bake.py -- [--draft] [--no-bake] [--only=gun|glove]

Reads build/vk9/{glove_high,sleeve_low}.npz and rig.json. Writes
build/vk9/mesh.{json,bin} and maps/{gun,glove}_{color,orm,normal}.png.
Cycles runs on the processor, so it never competes for the graphics card.
"""
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import anatomy as A
import armour
import gun
from meshio import load, save

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
DRAFT = "--draft" in ARGS
SIZE = 1024 if DRAFT else 2048
ONLY = next((a.split("=")[1] for a in ARGS if a.startswith("--only=")), "")
UNDERSUIT_TRIS = 2600
MAPS = A.OUT / "maps"

# albedo, metal, rough, edge albedo, edge metal, edge rough, edge strength
FINISH = {
    gun.COAT: ((0.118, 0.128, 0.112), 0.18, 0.52, (0.36, 0.36, 0.34), 0.85, 0.34, 0.75),
    gun.STEEL: ((0.050, 0.052, 0.055), 0.62, 0.42, (0.33, 0.33, 0.33), 0.95, 0.30, 0.80),
    gun.POLYMER: ((0.212, 0.172, 0.118), 0.0, 0.66, (0.33, 0.28, 0.20), 0.0, 0.50, 0.35),
    gun.RUBBER: ((0.030, 0.031, 0.032), 0.0, 0.80, (0.070, 0.070, 0.068), 0.0, 0.70, 0.30),
    gun.BRIGHT: ((0.46, 0.45, 0.43), 1.0, 0.27, (0.62, 0.61, 0.59), 1.0, 0.18, 0.60),
    gun.PAINT: ((0.52, 0.52, 0.47), 0.0, 0.62, (0.52, 0.52, 0.47), 0.0, 0.62, 0.0),
    gun.AMBER: ((0.44, 0.165, 0.022), 0.0, 0.22, (0.50, 0.22, 0.05), 0.0, 0.22, 0.2),
    gun.ORANGE: ((0.62, 0.185, 0.022), 0.0, 0.50, (0.70, 0.30, 0.10), 0.0, 0.45, 0.4),
    gun.BRASS: ((0.62, 0.41, 0.16), 1.0, 0.24, (0.75, 0.55, 0.28), 1.0, 0.18, 0.5),
    gun.BORE: ((0.016, 0.016, 0.017), 0.30, 0.62, (0.10, 0.10, 0.10), 0.80, 0.42, 0.25),
}
# Powered armour finishes: albedo, metal, rough, edge albedo, edge metal, edge rough, edge strength, relief_kind (0=plate, 1=techsuit weave, 2=palm stipple), emit_rgb
# Palette fits Verdant Hold's military olive/gunmetal bunkers & VK-9; cyan matches HUD.C_SHIELD (0.35, 0.85, 1.0)
ARMOUR_FINISH = {
    armour.OLIVE_MAIN: ((0.062, 0.086, 0.054), 0.22, 0.50, (0.20, 0.21, 0.20), 0.85, 0.34, 0.62, 0.0, (0.0, 0.0, 0.0)),
    armour.OLIVE_DARK: ((0.038, 0.052, 0.034), 0.28, 0.48, (0.18, 0.19, 0.18), 0.85, 0.34, 0.58, 0.0, (0.0, 0.0, 0.0)),
    armour.GUNMETAL:   ((0.034, 0.039, 0.046), 0.74, 0.40, (0.22, 0.24, 0.26), 0.92, 0.28, 0.68, 0.0, (0.0, 0.0, 0.0)),
    armour.STEEL_BOLT: ((0.160, 0.170, 0.180), 0.90, 0.30, (0.34, 0.35, 0.36), 0.96, 0.22, 0.45, 0.0, (0.0, 0.0, 0.0)),
    armour.TECHSUIT:   ((0.022, 0.025, 0.029), 0.06, 0.82, (0.040, 0.044, 0.048), 0.08, 0.76, 0.10, 0.5, (0.0, 0.0, 0.0)),
    armour.GRIP_PAD:   ((0.016, 0.017, 0.019), 0.00, 0.88, (0.030, 0.031, 0.032), 0.00, 0.82, 0.06, 1.0, (0.0, 0.0, 0.0)),
    armour.CYAN_LIGHT: ((0.020, 0.055, 0.075), 0.10, 0.18, (0.040, 0.090, 0.120), 0.10, 0.18, 0.00, 0.0, (0.08, 0.72, 1.0)),
}


def new_object(name, v, f, uv=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata(np.asarray(v, float).tolist(), [], np.asarray(f).tolist())
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    me.shade_smooth()
    if uv is not None:
        layer = me.uv_layers.new(name="UVMap")
        idx = np.empty(len(me.loops), int)
        me.loops.foreach_get("vertex_index", idx)
        layer.data.foreach_set("uv", np.asarray(uv, float)[idx].ravel())
    return ob


def select(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]


# ---------------------------------------------------------------- weights
def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def weights(v, rigid_bone):
    """Up to four influences per vertex. Hard-surface armour vertices
    (rigid_bone >= 0) follow their exact bone 100% rigidly; flexible techsuit
    undersuit vertices (rigid_bone < 0) blend smoothly across joints."""
    names = armour.LOCAL_BONES
    w = np.zeros((len(v), len(names)))
    near = []
    for d in A.DIGITS:
        joints, tip = A.chain(d, A.REST[d])
        gap = np.min([np.min(np.linalg.norm(v[:, None] - c[None], axis=2) - r[None], axis=1) for c, r in A.links(d, A.REST[d], n=15)], axis=0)
        r0, o0 = joints[0]
        root = smooth((v - o0) @ r0[:, 1], *((-0.004, 0.030) if d == "thumb" else (-0.007, 0.010)))
        ramps = []
        for (ra, _), (rb, o) in zip(joints, joints[1:]):
            axis = A.unit(ra[:, 1] + rb[:, 1])
            ramps.append(smooth((v - o) @ axis, -0.0055, 0.0055))
        near.append((gap, root, ramps))
    gaps = np.stack([n[0] for n in near], 1)
    share = np.exp(-np.maximum(gaps - gaps.min(1, keepdims=True), 0) / 0.0011)
    share[share < 0.04] = 0
    share /= share.sum(1, keepdims=True)
    hold = np.ones(len(v))
    for i, d in enumerate(A.DIGITS):
        _, root, (a, b) = near[i]
        m = share[:, i] * root
        hold -= m
        k = 2 + i * 3
        w[:, k], w[:, k + 1], w[:, k + 2] = m * (1 - a), m * a * (1 - b), m * a * b
    w[:, 0] = hold
    # Flexible wrist bellows transition smoothly from hand (y > 0.004) to fore (y < -0.026)
    arm = 1.0 - smooth(v[:, 1], -0.026, 0.004)
    w *= (1.0 - arm)[:, None]
    w[:, 1] += arm
    # Hard-surface armour plates: 100% rigid binding to their exact bone
    rigid = rigid_bone >= 0
    if np.any(rigid):
        w[rigid] = 0.0
        w[rigid, rigid_bone[rigid]] = 1.0
    order = np.argsort(-w, axis=1)[:, :4]
    top = np.take_along_axis(w, order, 1)
    return order, top / np.maximum(top.sum(1, keepdims=True), 1e-9), names


# ---------------------------------------------------------------- materials
def armour_material():
    """Cycles bake shader for the powered armour: military olive/gunmetal plates
    with bevel normals, chipped-metal edge wear, crevice grime, ballistic
    techsuit weave, palm stipple, and crisp cyan shield-light emission."""
    m = bpy.data.materials.new("vk9 armour")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    out = n.new("ShaderNodeOutputMaterial")
    emit = n.new("ShaderNodeEmission")
    bsdf = n.new("ShaderNodeBsdfPrincipled")

    def attr(name):
        a = n.new("ShaderNodeAttribute")
        a.attribute_name = name
        return a

    def math_(op, a, b=None, clamp=False):
        k = n.new("ShaderNodeMath")
        k.operation = op
        k.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                k.inputs[i].default_value = v
            else:
                l.new(v, k.inputs[i])
        return k.outputs[0]

    def noise(scale, detail=4.0, stretch=(1, 1, 1)):
        k = n.new("ShaderNodeTexNoise")
        k.inputs["Scale"].default_value = scale
        k.inputs["Detail"].default_value = detail
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        tc = n.new("ShaderNodeTexCoord")
        l.new(tc.outputs["Object"], mp.inputs[0])
        l.new(mp.outputs[0], k.inputs["Vector"])
        return k.outputs[0]

    def mix(f, a, b, kind="RGBA", blend="MIX"):
        k = n.new("ShaderNodeMix")
        k.data_type = kind
        if kind == "RGBA":
            k.blend_type = blend
        pick = [i for i in k.inputs if i.enabled]
        for sock, v in zip(pick, (f, a, b)):
            if isinstance(v, (int, float)):
                sock.default_value = v
            elif isinstance(v, tuple):
                sock.default_value = (*v, 1)
            else:
                l.new(v, sock)
        return [o for o in k.outputs if o.enabled][0]

    paint, edge = attr("paint"), attr("edge")      # rgb + rough
    mets = attr("metal")                           # r metal, g edge metal, b wear strength, a relief kind
    em_attr = attr("emissive")                     # rgb cyan light emission
    sep = n.new("ShaderNodeSeparateColor")
    l.new(mets.outputs["Color"], sep.inputs[0])

    bev = n.new("ShaderNodeBevel")
    bev.samples = 6 if DRAFT else 16
    bev.inputs["Radius"].default_value = 0.0013
    ao = n.new("ShaderNodeAmbientOcclusion")
    ao.samples = 6 if DRAFT else 16
    ao.inputs["Distance"].default_value = 0.032
    cav = n.new("ShaderNodeAmbientOcclusion")
    cav.samples = 6 if DRAFT else 16
    cav.inside = True
    cav.inputs["Distance"].default_value = 0.0045

    # Convex edge chipping & combat scuffs on hard armour plates
    sharp = math_("MULTIPLY", math_("SUBTRACT", 1.0, cav.outputs["AO"]), 1.24)
    chips = math_("ADD", math_("MULTIPLY", noise(320, 6), 0.48),
                  math_("ADD", math_("MULTIPLY", noise(55, 4), 0.56), math_("MULTIPLY", noise(12, 2), 0.82)))
    wear = math_("SUBTRACT", math_("ADD", sharp, chips), 1.46)
    wear = math_("MULTIPLY", math_("MULTIPLY", wear, 3.2, True), sep.outputs[2], True)
    scuff = math_("MULTIPLY", math_("SUBTRACT", noise(70, 7, (0.25, 1.0, 1.0)), 0.62), 1.4, True)
    wear = math_("MAXIMUM", wear, math_("MULTIPLY", scuff, math_("MULTIPLY", sep.outputs[2], 0.25)))

    # Subtle weathered tonal variation on painted armour
    tone = math_("ADD", math_("MULTIPLY", noise(22, 5), 0.34), 0.83)
    base = mix(1.0, paint.outputs["Color"], tone, blend="MULTIPLY")
    color = mix(wear, base, edge.outputs["Color"])
    grime = math_("SUBTRACT", 1.0, ao.outputs["AO"])
    grime = math_("MULTIPLY", grime, math_("ADD", noise(48, 5), 0.40), True)
    color = mix(math_("MULTIPLY", grime, 0.72), color, (0.018, 0.016, 0.013))

    rough = mix(wear, paint.outputs["Alpha"], edge.outputs["Alpha"], "FLOAT")
    rough = math_("ADD", rough, math_("MULTIPLY", math_("SUBTRACT", noise(110, 6), 0.5), 0.18))
    rough = math_("ADD", rough, math_("MULTIPLY", grime, 0.22), True)
    metal = mix(wear, sep.outputs[0], sep.outputs[1], "FLOAT")
    metal = math_("MULTIPLY", metal, math_("SUBTRACT", 1.0, math_("MULTIPLY", grime, 0.75)), True)

    comb = n.new("ShaderNodeCombineColor")
    for i, s in enumerate((ao.outputs["AO"], rough, metal)):
        l.new(s, comb.inputs[i])

    # Surface micro-relief: fine ballistic diamond weave on techsuit/palm (relief > 0),
    # subtle painted-armour micro-grain + chipped recesses on hard plates
    tc = n.new("ShaderNodeTexCoord")
    xyz = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Object"], xyz.inputs[0])
    across = math_("ADD", xyz.outputs[1], xyz.outputs[0])
    d1 = math_("SINE", math_("MULTIPLY", math_("ADD", across, xyz.outputs[2]), 1350.0))
    d2 = math_("SINE", math_("MULTIPLY", math_("SUBTRACT", across, xyz.outputs[2]), 1350.0))
    weave = math_("MULTIPLY", math_("MULTIPLY", d1, d2), mets.outputs["Alpha"])
    height = math_("ADD", math_("MULTIPLY", weave, 0.00024), math_("MULTIPLY", noise(900, 2), 0.00004))
    height = math_("SUBTRACT", height, math_("MULTIPLY", wear, 0.00010))
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 1.0
    bump.inputs["Distance"].default_value = 1.0
    l.new(height, bump.inputs["Height"])
    l.new(bev.outputs[0], bump.inputs["Normal"])
    l.new(bump.outputs[0], bsdf.inputs["Normal"])

    def use(what):
        for k in list(out.inputs[0].links):
            l.remove(k)
        for k in list(emit.inputs[0].links):
            l.remove(k)
        if what == "normal":
            l.new(bsdf.outputs[0], out.inputs[0])
        else:
            src = color if what == "color" else (comb.outputs[0] if what == "orm" else em_attr.outputs["Color"])
            l.new(src, emit.inputs[0])
            l.new(emit.outputs[0], out.inputs[0])

    return m, use


def paint_armour(ob):
    me = ob.data
    tag = np.empty(len(me.polygons), int)
    me.attributes["finish"].data.foreach_get("value", tag)
    loops = np.repeat(tag, [p.loop_total for p in me.polygons])
    table = lambda f: np.array([f(ARMOUR_FINISH[i]) for i in range(len(ARMOUR_FINISH))])[loops]
    for name, rows in (
        ("paint", table(lambda f: (*f[0], f[2]))),
        ("edge", table(lambda f: (*f[3], f[5]))),
        ("metal", table(lambda f: (f[1], f[4], f[6], f[7]))),
        ("emissive", table(lambda f: (*f[8], 1.0))),
    ):
        a = me.attributes.new(name, "FLOAT_COLOR", "CORNER")
        a.data.foreach_set("color", rows.astype(np.float32).ravel())


def gun_material():
    """One graph for every finish: paint by face attribute, wear from the
    bevel shader, grime from occlusion, machining and stipple as bump."""
    m = bpy.data.materials.new("vk9 gun")
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    n.clear()
    out = n.new("ShaderNodeOutputMaterial")
    emit = n.new("ShaderNodeEmission")
    bsdf = n.new("ShaderNodeBsdfPrincipled")
    def attr(name):
        a = n.new("ShaderNodeAttribute")
        a.attribute_name = name
        return a
    def math_(op, a, b=None, clamp=False):
        k = n.new("ShaderNodeMath")
        k.operation = op
        k.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                k.inputs[i].default_value = v
            else:
                l.new(v, k.inputs[i])
        return k.outputs[0]
    def noise(scale, detail=4.0, stretch=(1, 1, 1)):
        k = n.new("ShaderNodeTexNoise")
        k.inputs["Scale"].default_value = scale
        k.inputs["Detail"].default_value = detail
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = stretch
        tc = n.new("ShaderNodeTexCoord")
        l.new(tc.outputs["Object"], mp.inputs[0])
        l.new(mp.outputs[0], k.inputs["Vector"])
        return k.outputs[0]
    def mix(f, a, b, kind="RGBA", blend="MIX"):
        k = n.new("ShaderNodeMix")
        k.data_type = kind
        if kind == "RGBA":
            k.blend_type = blend
        pick = [i for i in k.inputs if i.enabled]
        for sock, v in zip(pick, (f, a, b)):
            if isinstance(v, (int, float)):
                sock.default_value = v
            elif isinstance(v, tuple):
                sock.default_value = (*v, 1)
            else:
                l.new(v, sock)
        return [o for o in k.outputs if o.enabled][0]
    paint, edge = attr("paint"), attr("edge")          # rgb + roughness each
    mets = attr("metal")                               # r metal, g edge metal, b edge strength, a grip relief
    sep = n.new("ShaderNodeSeparateColor")
    l.new(mets.outputs["Color"], sep.inputs[0])
    geo = n.new("ShaderNodeNewGeometry")
    bev = n.new("ShaderNodeBevel")
    bev.samples = 6 if DRAFT else 16
    bev.inputs["Radius"].default_value = 0.0011
    dot = n.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    l.new(bev.outputs[0], dot.inputs[0])
    l.new(geo.outputs["Normal"], dot.inputs[1])
    ao = n.new("ShaderNodeAmbientOcclusion")
    ao.samples = 6 if DRAFT else 16
    ao.inputs["Distance"].default_value = 0.018
    cav = n.new("ShaderNodeAmbientOcclusion")
    cav.samples = 6 if DRAFT else 16
    cav.inside = True
    cav.inputs["Distance"].default_value = 0.0035
    # convex edges: the inward occlusion is what separates them from corners
    sharp = math_("MULTIPLY", math_("SUBTRACT", 1.0, cav.outputs["AO"]), 1.55)
    # mostly slow noise: even flecks along an edge read as stitching
    chips = math_("ADD", math_("MULTIPLY", noise(420, 6), 0.5), math_("ADD", math_("MULTIPLY", noise(60, 4), 0.6), math_("MULTIPLY", noise(13, 2), 0.9)))
    wear = math_("SUBTRACT", math_("ADD", sharp, chips), 1.42)
    wear = math_("MULTIPLY", math_("MULTIPLY", wear, 5.0, True), sep.outputs[2], True)
    scuff = math_("MULTIPLY", math_("SUBTRACT", noise(90, 8, (1.0, 1.0, 0.16)), 0.60), 1.6, True)
    wear = math_("MAXIMUM", wear, math_("MULTIPLY", scuff, math_("MULTIPLY", sep.outputs[2], 0.35)))
    tone = math_("ADD", math_("MULTIPLY", noise(26, 5), 0.42), 0.79)
    base = mix(1.0, paint.outputs["Color"], tone, blend="MULTIPLY")
    color = mix(wear, base, edge.outputs["Color"])
    grime = math_("SUBTRACT", 1.0, ao.outputs["AO"])
    grime = math_("MULTIPLY", grime, math_("ADD", noise(60, 5), 0.35), True)
    color = mix(math_("MULTIPLY", grime, 0.75), color, (0.030, 0.026, 0.019))
    rough = mix(wear, paint.outputs["Alpha"], edge.outputs["Alpha"], "FLOAT")
    rough = math_("ADD", rough, math_("MULTIPLY", math_("SUBTRACT", noise(140, 6), 0.5), 0.22))
    rough = math_("ADD", rough, math_("MULTIPLY", grime, 0.25), True)
    metal = mix(wear, sep.outputs[0], sep.outputs[1], "FLOAT")
    metal = math_("MULTIPLY", metal, math_("SUBTRACT", 1.0, math_("MULTIPLY", grime, 0.8)), True)
    comb = n.new("ShaderNodeCombineColor")
    for i, s in enumerate((ao.outputs["AO"], rough, metal)):
        l.new(s, comb.inputs[i])
    # relief: diamond stipple where the hands go, fine bead blast elsewhere
    tc = n.new("ShaderNodeTexCoord")
    xyz = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Object"], xyz.inputs[0])
    f = 1450.0
    across = math_("ADD", xyz.outputs[1], xyz.outputs[0])
    d1 = math_("SINE", math_("MULTIPLY", math_("ADD", across, xyz.outputs[2]), f))
    d2 = math_("SINE", math_("MULTIPLY", math_("SUBTRACT", across, xyz.outputs[2]), f))
    stip = math_("MULTIPLY", math_("MULTIPLY", d1, d2), mets.outputs["Alpha"])
    height = math_("ADD", math_("MULTIPLY", stip, 0.00022), math_("MULTIPLY", noise(1500, 2), 0.00005))
    height = math_("SUBTRACT", height, math_("MULTIPLY", wear, 0.00010))
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 1.0
    bump.inputs["Distance"].default_value = 1.0
    l.new(height, bump.inputs["Height"])
    l.new(bev.outputs[0], bump.inputs["Normal"])
    l.new(bump.outputs[0], bsdf.inputs["Normal"])
    def use(what):
        for k in list(out.inputs[0].links):
            l.remove(k)
        for k in list(emit.inputs[0].links):
            l.remove(k)
        if what == "normal":
            l.new(bsdf.outputs[0], out.inputs[0])
        else:
            l.new(color if what == "color" else comb.outputs[0], emit.inputs[0])
            l.new(emit.outputs[0], out.inputs[0])
    return m, use


def paint_gun(ob):
    me = ob.data
    tag = np.empty(len(me.polygons), int)
    me.attributes["finish"].data.foreach_get("value", tag)
    loops = np.repeat(tag, [p.loop_total for p in me.polygons])
    idx = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", idx)
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)[idx]
    table = lambda f: np.array([f(FINISH[i]) for i in range(len(FINISH))])[loops]
    relief = np.zeros(len(loops))
    if ob.name == "Body":
        poly = loops == gun.POLYMER
        relief[poly & (co[:, 1] < -0.036) & (co[:, 2] < 0.10)] = 1.0      # pistol grip
        relief[poly & (co[:, 1] < 0.012) & (co[:, 2] < -0.17)] = 1.0      # handguard shell
    if ob.name == "Handle":
        relief[loops == gun.RUBBER] = 0.8
    for name, rows in (("paint", table(lambda f: (*f[0], f[2]))), ("edge", table(lambda f: (*f[3], f[5]))),
                       ("metal", np.column_stack([table(lambda f: (f[1], f[4], f[6])), relief]))):
        a = me.attributes.new(name, "FLOAT_COLOR", "CORNER")
        a.data.foreach_set("color", rows.astype(np.float32).ravel())


# ---------------------------------------------------------------- baking
def bake(kind, use, sources, target, name, image_size):
    img = bpy.data.images.new(f"{name}_{kind}", image_size, image_size, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0.5, 0.5, 1, 1) if kind == "normal" else (0, 0, 0, 1)
    for ob in ([target] if not isinstance(target, list) else target):
        for slot in ob.material_slots:
            nodes = slot.material.node_tree.nodes
            t = nodes.get("bake") or nodes.new("ShaderNodeTexImage")
            t.name = "bake"
            t.image = img
            nodes.active = t
    use(kind)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 1 if kind == "normal" and sources else (4 if DRAFT else 12)
    sc.render.bake.margin = 12
    kw = dict(type="NORMAL" if kind == "normal" else "EMIT", margin=12)
    targets = target if isinstance(target, list) else [target]
    if sources:
        select(*sources, targets[0])
        kw.update(use_selected_to_active=True, cage_extrusion=0.0022, max_ray_distance=0.0060)
    else:
        select(*targets)
    bpy.ops.object.bake(**kw)
    px = np.empty(image_size * image_size * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(image_size, image_size, 4)[::-1, :, :3]


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


def write(path, a):
    h, w = a.shape[:2]
    img = bpy.data.images.new(path.stem, w, h)
    img.colorspace_settings.name = "Non-Color"
    out = np.ones((h, w, 4), np.float32)
    out[..., :3] = a[::-1]
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()


def arrays(ob, finish_table=FINISH):
    """Welded triangle soup with split normals, top-left UVs and optional per-face bone tag."""
    me = ob.data
    me.calc_loop_triangles()
    tri = np.empty(len(me.loop_triangles) * 3, int)
    me.loop_triangles.foreach_get("loops", tri)
    vi = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", vi)
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    nrm = np.empty(len(me.loops) * 3)
    me.corner_normals.foreach_get("vector", nrm)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    # flat paint for look.py and view.py; the game mesh doesn't carry it
    flat = np.full((len(vi), 3), 0.2)
    if "finish" in me.attributes:
        tag = np.empty(len(me.polygons), int)
        me.attributes["finish"].data.foreach_get("value", tag)
        flat = np.array([finish_table[i][0] for i in range(len(finish_table))])[np.repeat(tag, [p.loop_total for p in me.polygons])]
    bone_col = np.full((len(vi), 1), -1.0)
    if "bone" in me.attributes:
        btag = np.empty(len(me.polygons), int)
        me.attributes["bone"].data.foreach_get("value", btag)
        bone_col = np.repeat(btag, [p.loop_total for p in me.polygons])[:, None].astype(float)
    rows = np.column_stack([co.reshape(-1, 3)[vi], nrm.reshape(-1, 3), uv.reshape(-1, 2), flat, bone_col])[tri]
    key = np.round(rows, 6)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    rows = rows[first]
    uv = rows[:, 6:8].copy()
    uv[:, 1] = 1 - uv[:, 1]
    out = dict(vertex=rows[:, :3], normal=rows[:, 3:6], uv=uv, index=inv.reshape(-1, 3),
               color=np.column_stack([rows[:, 8:11], np.ones(len(rows))]))
    if "bone" in me.attributes:
        out["rigid_bone"] = np.round(rows[:, 11]).astype(int)
    return out


def make_gun(meshes):
    parts = gun.build()
    for ob in parts.values():
        select(ob)
        if ob.name != "Dots":
            bpy.ops.object.shade_auto_smooth(angle=math.radians(32))
            for m in list(ob.modifiers):
                bpy.ops.object.modifier_apply(modifier=m.name)
    draw = [parts[k] for k in ("Body", "Magazine", "Handle", "Round")]
    select(*draw)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0, area_weight=0.0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.0025, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    parts["Dots"].data.uv_layers.new(name="UVMap")
    print("GUN TRIS", {k: len(o.data.polygons) for k, o in parts.items()})
    # the magazine is modelled at its own origin: bake it out of the gun's way
    parts["Magazine"].location = parts["Round"].location = (0.3, 0, 0)
    parts["Handle"].location = (-0.3, 0, 0)
    bpy.context.view_layer.update()
    if "--no-bake" not in ARGS:
        mat, use = gun_material()
        for ob in draw:
            paint_gun(ob)
            ob.data.materials.clear()
            ob.data.materials.append(mat)
        for kind in ("color", "orm", "normal"):
            a = bake(kind, use, None, draw, "gun", SIZE)
            write(MAPS / f"gun_{kind}.png", srgb(a) if kind == "color" else np.clip(a, 0, 1))
            print("baked gun", kind, flush=True)
    for name, ob in parts.items():
        meshes[name] = arrays(ob)
        ob.hide_render = True
        ob.location = (5, 5, 5)


def make_glove(meshes, names):
    from mathutils import kdtree
    d = np.load(A.OUT / "glove_high.npz")
    # 1. Flexible dark techsuit inner hand + wrist bellows
    under = new_object("Undersuit", d["v"], d["f"])
    select(under)
    dec = under.modifiers.new("d", "DECIMATE")
    dec.ratio = UNDERSUIT_TRIS / len(d["f"])
    bpy.ops.object.modifier_apply(modifier="d")
    # Remove the flat wrist end cap inside the forearm cuff
    bm = bmesh.new()
    bm.from_mesh(under.data)
    gone = [f for f in bm.faces if f.calc_center_median().y < -0.055 and abs(f.normal.y) > 0.7]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(under.data)
    bm.free()
    under.data.shade_smooth()
    # Tag undersuit faces with finish (TECHSUIT vs GRIP_PAD) and bone = -1 (smooth skinning)
    tree = kdtree.KDTree(len(d["v"]))
    for i, p in enumerate(d["v"]):
        tree.insert(p, i)
    tree.balance()
    f_attr = under.data.attributes.new("finish", "INT", "FACE")
    b_attr = under.data.attributes.new("bone", "INT", "FACE")
    f_vals = []
    for poly in under.data.polygons:
        sid = int(d["ids"][tree.find(poly.center)[1]])
        f_vals.append(armour.GRIP_PAD if sid == 1 else armour.TECHSUIT)
    f_attr.data.foreach_set("value", f_vals)
    b_attr.data.foreach_set("value", [-1] * len(under.data.polygons))

    # 2. Hard-surface bevelled powered-armour gauntlet, wrist collar & broad vambrace
    plate_ob = armour.build()
    select(plate_ob)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(34))
    for mod in list(plate_ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # Join undersuit + armour into one unified left arm for clean UV packing & contact AO
    select(under, plate_ob)
    bpy.ops.object.join()
    low = plate_ob
    low.name = "Gloves"
    select(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0, area_weight=0.0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("ARMOUR LEFT TRIS", len(low.data.polygons), "verts", len(low.data.vertices))

    if "--save-blend" in ARGS:
        bpy.ops.wm.save_as_mainfile(filepath=str(A.OUT / "armour_left.blend"))

    if "--no-bake" not in ARGS:
        mat, use = armour_material()
        paint_armour(low)
        low.data.materials.clear()
        low.data.materials.append(mat)
        for kind in ("color", "orm", "normal", "emit"):
            a = bake(kind, use, None, low, "glove", SIZE)
            out_img = srgb(a) if kind in ("color", "emit") else np.clip(a, 0, 1)
            write(MAPS / f"glove_{kind}.png", out_img)
            print("baked glove", kind, flush=True)

    m = arrays(low, ARMOUR_FINISH)
    v = m["vertex"]
    rigid_bone = m["rigid_bone"]
    order, w, local = weights(v, rigid_bone)
    out = {}
    for side in "lr":
        s = 1 if side == "l" else -1
        bones = np.array([names.index(f"{n}_{side}") for n in local])[order]
        f = m["index"] if s > 0 else m["index"][:, ::-1]
        out[side] = dict(vertex=v * [s, 1, 1], normal=m["normal"] * [s, 1, 1], uv=m["uv"], index=f,
                         bones=bones, weights=w, color=m["color"])
    a, b = out["l"], out["r"]
    meshes["Gloves"] = {k: np.concatenate([a[k], b[k] + (len(v) if k == "index" else 0)]) for k in a}


if __name__ == "__main__":
    MAPS.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    names = [b["name"] for b in json.loads((A.OUT / "rig.json").read_text())["bones"]]
    meshes = load(A.OUT / "mesh") if ONLY else {}
    if ONLY != "glove":
        make_gun(meshes)
    if ONLY != "gun":
        make_glove(meshes, names)
    save(A.OUT / "mesh", meshes)
    print("BAKE OK", {k: len(m["index"]) for k, m in meshes.items()})
