"""Small offline set for the encounter reel. No set geometry enters the GLB."""

from math import cos, exp, pi, sin, tau
from pathlib import Path
from random import Random

import bpy
from forms import mix, smooth
from mathutils import Vector as V
from studio import aim, material

TEXTURES = Path("assets/third_party/polyhaven").resolve()
UP = V((0, 0, 1))


class Batch:
    """One object per material, including leaf-local UVs and vertex tints."""

    def __init__(self):
        self.points = []
        self.uv = []
        self.faces = []
        self.tints = []

    def grid(self, m, n, point, *args):
        offset = len(self.points)
        for i in range(m):
            for j in range(n):
                xyz, uv, color = point(i / (m - 1), j / (n - 1), *args)
                self.points.append(xyz)
                self.uv.append(uv)
                self.tints.append((*color, 1))
                if i and j:
                    a = offset + i * n + j
                    self.faces.append((a - n - 1, a - 1, a, a - n))

    def finish(self, name, mat):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        mesh.materials.append(mat)
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        uv = mesh.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [v for loop in mesh.loops for v in self.uv[loop.vertex_index]])
        attr = mesh.color_attributes.new(name="Tint", type="FLOAT_COLOR", domain="POINT")
        attr.data.foreach_set("color", [ch for tint in self.tints for ch in tint])
        return obj


def tinted(name, rough=0.54, texture=None, normal_strength=1.0, translucent=0):
    mat = material(name, (1, 1, 1), rough)
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    bs = nodes.get("Principled BSDF")
    vc = nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Tint"
    color = vc.outputs["Color"]
    if texture:

        def image(suffix):
            node = nodes.new("ShaderNodeTexImage")
            path = TEXTURES / texture / (texture + "_" + suffix + ".jpg")
            node.image = bpy.data.images.load(str(path), check_existing=True)
            if suffix != "diff":
                node.image.colorspace_settings.name = "Non-Color"
            return node.outputs["Color"]

        tint = nodes.new("ShaderNodeMixRGB")
        tint.blend_type = "MULTIPLY"
        tint.inputs[0].default_value = 1.0
        link(image("diff"), tint.inputs[1])
        link(color, tint.inputs[2])
        color = tint.outputs[0]
        normal = nodes.new("ShaderNodeNormalMap")
        normal.inputs["Strength"].default_value = normal_strength
        link(image("nor_gl"), normal.inputs["Color"])
        link(normal.outputs["Normal"], bs.inputs["Normal"])
        split = nodes.new("ShaderNodeSeparateColor")
        link(image("arm"), split.inputs["Color"])
        scale = nodes.new("ShaderNodeMath")
        scale.operation = "MULTIPLY_ADD"
        scale.inputs[1].default_value = rough
        scale.inputs[2].default_value = 0.09
        link(split.outputs[1], scale.inputs[0])
        link(scale.outputs[0], bs.inputs["Roughness"])
    if translucent:
        # Thin leaves transmit the backlight. Shallow veins catch the rim.
        coord = nodes.new("ShaderNodeTexCoord")
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 26.0
        noise.inputs["Detail"].default_value = 4.0
        noise.inputs["Roughness"].default_value = 0.63
        link(coord.outputs["UV"], noise.inputs[0])
        clouds = nodes.new("ShaderNodeTexNoise")
        clouds.inputs["Scale"].default_value = 2.8
        clouds.inputs["Detail"].default_value = 3.0
        link(coord.outputs["Object"], clouds.inputs[0])
        weather = nodes.new("ShaderNodeMath")
        weather.operation = "ADD"
        link(noise.outputs["Fac"], weather.inputs[0])
        link(clouds.outputs["Fac"], weather.inputs[1])
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].position = 0.52
        ramp.color_ramp.elements[0].color = (0.19, 0.22, 0.124, 1)
        ramp.color_ramp.elements[1].position = 1.32
        ramp.color_ramp.elements[1].color = (1.0, 0.93, 0.71, 1)
        ramp.color_ramp.elements.new(0.97).color = (0.52, 0.61, 0.54, 1)
        link(weather.outputs[0], ramp.inputs[0])
        mottled = nodes.new("ShaderNodeMixRGB")
        mottled.blend_type = "MULTIPLY"
        mottled.inputs[0].default_value = 1.0
        link(color, mottled.inputs[1])
        link(ramp.outputs["Color"], mottled.inputs[2])
        color = mottled.outputs[0]
        leaf = nodes.new("ShaderNodeBsdfTranslucent")
        link(color, leaf.inputs["Color"])
        mix_node = nodes.new("ShaderNodeMixShader")
        mix_node.inputs[0].default_value = translucent
        link(bs.outputs[0], mix_node.inputs[1])
        link(leaf.outputs[0], mix_node.inputs[2])
        link(mix_node.outputs[0], nodes.get("Material Output").inputs["Surface"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.42
        bump.inputs["Distance"].default_value = 0.0017
        link(noise.outputs["Fac"], bump.inputs["Height"])
        link(bump.outputs["Normal"], bs.inputs["Normal"])
        bs.inputs["Coat Weight"].default_value = 0.18
    link(color, bs.inputs["Base Color"])
    return mat


def elevation(x, y):
    # Shallow hoof-worn track kept planar under the measured contact patches.
    rise = smooth((abs(y) - 0.65) / 2.4) + smooth((x - 1.52) / 2.4) + smooth((-x - 10.62) / 2.4)
    return -0.002 + rise * (0.12 if y < 0 else 1.0) * (
        0.18
        + 0.16 * sin(2 * x + 0.7 * y)
        + 0.138 * cos(3 * y - x)
        + 0.04 * sin(13 * y) * cos(8 * x)
        + 0.05 * sin(14 * x + 7 * y)
    )


def hue(col, value):
    return tuple(c * value for c in col)


def trail(rand):
    ground = Batch()

    def surface(t, u):
        x, y = -16 + t * 31, -9 + u * 25
        f = 0.65 + 0.23 * sin(5 * x + y) + 0.1 * cos(10 * y + 7 * x)
        return (x, y, elevation(x, y)), (x / 2.42, y / 2.42), hue((0.96, 1.0, 0.957), f)

    ground.grid(381, 321, surface)
    ground.finish("Wet litter", tinted("Trail", 0.49, "mud_forest", 1.16))
    rock = Batch()

    def shape(t, u, base, phase, r, k, stretch, c):
        a = 0.5 * pi - t * pi
        b = u * tau
        w = (1 + 0.14 * sin(3 * b + phase) + 0.086 * sin(5 * b + 4 * a)) * cos(a)
        pt = V((cos(b) * w, sin(b) * w * stretch, sin(a) * k + 0.1 * sin(b * 4) * w))
        return base + pt * r, (u * r * 2.66 + phase, t * r * 1.33), hue((0.82, 0.84, 0.78), c)

    for i in range(2160):
        if i == 1550:
            rand = Random(3558)
        x = rand.uniform(-7.4, 3.8) if i < 1550 else rand.uniform(-11.3, -7.4)
        y = rand.choice([-1, 1]) * rand.uniform(0.0, 4.2)
        r = rand.uniform(0.011, 0.064)
        if abs(y) > 0.87 and i % 7 == 1:
            r *= rand.uniform(2, 9)
        if y < -0.72:
            r = min(r, 0.095)
        if abs(y) < 0.72:
            r *= 0.44
            if abs(x) < 0.85 or abs(x + 4) < 0.78 or abs(x + 8.83) < 0.78:
                continue
        base = V((x, y, elevation(x, y) - 0.23 * r))
        phase = rand.uniform(0, 6)
        k = rand.uniform(0.42, 0.96)
        stretch = rand.uniform(0.46, 1.39)
        c = rand.uniform(0.18, 0.89)
        rock.grid(6, 9, shape, base, phase, r, k, stretch, c)
    rock.finish("Scree", tinted("Basalt", 0.62, "dark_rock_02", 0.86))


def stem(batch, a, b, r, r2, col, segments=7, seed=0, bend=0):
    d = (b - a).normalized()
    x = d.orthogonal().normalized()
    y = x.cross(d)

    def surface(t, u):
        theta = u * tau
        rough = 1 + 0.07 * sin(7 * theta + 2 * t) + 0.07 * cos(5 * theta - t + seed)
        v = x * cos(theta) + y * sin(theta)
        center = a.lerp(b, t) + x * (bend * sin(pi * t))
        radius = mix(r, r2, t) * rough * (1 + 0.48 * exp(-9 * t))
        return (
            center + v * radius,
            (u * r * 5 + seed, t * (b - a).length * 0.27),
            hue(col, 0.47 + 0.37 * t + 0.12 * cos(16 * theta)),
        )

    batch.grid(15 if bend else 4, segments + 1, surface)


def forest(rand):
    trunks = Batch()
    for i in range(146):
        x = rand.uniform(-13.5, 12)
        y = rand.uniform(2.75, 15.7)
        if i < 32:
            x, y = rand.uniform(-13, -7.2), rand.uniform(-7, 15)
        if x > -11.1 and y < 2.75:
            x -= 4.25
        radius = rand.uniform(0.083, 0.54)
        center = V((x, y, elevation(x, y) - 0.23))
        end = center + V((rand.uniform(-2, 2), rand.uniform(-1.0, 1.0), 12))
        tint = (0.37, 0.32, 0.24)
        stem(trunks, center, end, radius, radius * 0.45, tint, 23, i, 0.42 * rand.uniform(-1, 1))
        for j in range(5):
            theta = rand.random() * tau
            pt = center + V((sin(theta), cos(theta), 0)) * radius * rand.uniform(2, 4)
            stem(trunks, pt, center + UP * 2.05 * radius, radius * 0.25, radius * 0.52, tint, 9)
        if i % 2 == 0:
            start = center + UP * rand.uniform(2.6, 7)
            end = start + V((rand.uniform(-3.2, 3.2), rand.uniform(-1.6, 1.6), rand.uniform(0.66, 2.44)))
            stem(trunks, start, end, 0.58 * radius, 0.16 * radius, tint, 11, i, 0.28)
    # Slack hanging vines help show the scale of the distant canopy.
    for i in range(94):
        a = V((rand.uniform(-12, 8), rand.uniform(3.8, 13), rand.uniform(0.16, 4.6)))
        stem(
            trunks,
            a,
            a + V((rand.uniform(-1, 1), 0.36, 8)),
            rand.uniform(0.009, 0.032),
            0.026,
            (0.26, 0.35, 0.124),
            6,
            i,
            rand.uniform(-0.5, 0.54),
        )
    # The camera looks back along the trail in the first three shots.
    # Carry the trunks through the haze beyond that end of the clearing.
    rand = Random(4583)
    for i in range(104):
        x, y = rand.uniform(-26, -13.7), rand.uniform(-3, 15)
        a = V((x, y, -0.53))
        r = rand.uniform(0.082, 0.45)
        stem(
            trunks,
            a,
            a + V((rand.uniform(-2, 1), rand.uniform(-0.8, 1.9), 14)),
            r,
            r * 0.52,
            (0.28, 0.39, 0.32),
            11,
            i,
            rand.uniform(-0.39, 0.52),
        )
        start = a + UP * rand.uniform(1.1, 5.1)
        stem(
            trunks,
            start,
            start + V((rand.uniform(-1, 2), rand.uniform(-2.1, 1.7), 2)),
            0.41 * r,
            0.012,
            (0.24, 0.34, 0.18),
            6,
            i,
            0.29,
        )
    trunks.finish("Buttressed trunks", tinted("Bark", 0.86, "mossy_rock", 1.03))


def vegetation(rand):
    leaves = Batch()
    grass = Batch()
    fronds = Batch()

    def fan(p, r, count, small):
        # Lower undergrowth at the opening mark. The broad fronds frame
        # the muzzle from below, leaving the jaw against the distant trees.
        if p.x < -6.45:
            if p.y < 4:
                r *= 0.53
            elif p.y < 6:
                r *= 0.76
        for j in range(count):
            leaf(p, r, small)

    def leaf(p, r, small):
        theta = rand.random() * tau
        d = V((sin(theta), cos(theta), 0))
        b = UP.cross(d)
        length = r * rand.uniform(0.55, 1.08)
        h = rand.uniform(0.42, 1.23)
        width = rand.uniform(0.018, 0.052) if small else rand.uniform(0.09, 0.211)
        tint = rand.choice(
            [
                (0.052, 0.102, 0.045),
                (0.015, 0.066, 0.037),
                (0.068, 0.113, 0.034),
                (0.15, 0.17, 0.045),
                (0.024, 0.081, 0.056),
                (0.013, 0.056, 0.034),
            ]
        )
        if rand.random() < 0.058:
            tint = (0.117, 0.066, 0.024)
        twist = rand.uniform(-0.57, 0.57)
        arch = rand.uniform(0.14, 0.62)

        def blade(t, u):
            k = 2 * u - 1
            span = sin(pi * t**1.33) ** 0.72
            # Fold, twist and split the lamina along transverse veins.
            cut = max(0, cos(42 * t + theta + 2 * k)) ** 24 if not small else 0
            across = width * k * span * (1 - 0.42 * cut * abs(k) ** 3)
            ridge = 0.09 * (1 - abs(k)) + 0.044 * cos(37 * t - 3 * abs(k)) + 0.022 * cos(69 * t - 4 * abs(k))
            pt = d * (t * (1 - 0.27 * h) + 0.22 * t * t) + b * across
            pt.z = t * h - arch * t * t + width * span * (ridge + 0.29 * k * k + twist * t * k)
            value = 0.32 + 0.86 * t + 0.11 * sin(39 * t - 3 * abs(k)) + 0.52 * (1 - abs(k)) ** 8
            return p + pt * length, (t, u), hue(tint, value)

        if small:
            grass.grid(6, 3, blade)
        else:
            leaves.grid(29, 9, blade)

    def fern(p, r):
        for i in range(7):
            frond(p, r, i)

    def frond(p, r, i):
        angle = i * 2.4 + rand.uniform(-0.32, 0.32)
        d = V((cos(angle), sin(angle), 0))
        b = UP.cross(d)
        length = rand.uniform(0.57, 1) * r
        h = rand.uniform(0.32, 0.96)
        tint = rand.choice([(0.146, 0.201, 0.041), (0.042, 0.113, 0.079), (0.054, 0.121, 0.046)])

        def axis(t):
            return p + length * (d * t + UP * (h * t + 0.31 * sin(t * pi)))

        for j in range(14):
            for side in [-1, 1]:
                t = 0.133 + 0.059 * j + 0.012 * side
                w = 0.187 * sin(pi * t**0.86) ** 0.77
                c = axis(t)

                def pinna(v, u, c=c, side=side, t=t, w=w):
                    k = u - 0.5
                    pt = b * (v * side * w) + d * (v * w * 0.66 + 0.043 * k * sin(v * pi))
                    pt.z = v * 0.017 + 0.029 * sin(v * pi) + 0.02 * k * k
                    return c + length * pt, (v, u), hue(tint, 0.45 + 0.45 * t + 0.32 * v - 0.29 * abs(k))

                fronds.grid(5, 3, pinna)

        def rib(t, u):
            return axis(t) + length * b * ((u - 0.5) * 0.009 * (1.0 - 0.6 * t)), (t, u), tint

        fronds.grid(20, 2, rib)

    for i in range(230):
        x = rand.uniform(-14, 7)
        y = rand.uniform(2.6, 13) if x > -7 else rand.uniform(-3, 9)
        if x > -11.2 and y < 2.6:
            x -= 4.5
        r = rand.uniform(0.53, 2.57)
        fan(V((x, y, elevation(x, y))), r, rand.randint(5, 9), False)
    for i in range(218):
        x = rand.uniform(-7.0, 3.5)
        y = rand.uniform(1.17, 3.5)
        if i % 3 == 0:
            y = -rand.uniform(1.25, 2.05)
        r = rand.uniform(0.22, 0.96) if y > 0 else rand.uniform(0.09, 0.345)
        p = V((x, y, elevation(x, y) - 0.016))
        if i % 9 == 0:
            fern(p, r)
        elif i % 5 == 0:
            fan(p, r, 7, False)
        else:
            fan(p, r * 0.72, rand.randint(7, 19), True)
    for i in range(120):
        x = rand.uniform(-6.8, 2.3)
        y = rand.choice([-1, 1]) * rand.uniform(0.74, 1.33)
        fan(V((x, y, elevation(x, y) - 0.006)), rand.uniform(0.03, 0.18), rand.randint(4, 14), True)
    rand = Random(2441)
    for i in range(128):
        x = rand.uniform(-11.6, -6.95)
        y = rand.uniform(1.24, 4.3) if i % 4 else -rand.uniform(1.16, 2.4)
        r = rand.uniform(0.23, 1.04) if y > 0 else rand.uniform(0.081, 0.38)
        p = V((x, y, elevation(x, y) - 0.012))
        if i % 6 == 0:
            fern(p, r)
        else:
            fan(p, r, rand.randint(7, 15), i % 5 != 0)
    for i in range(64):
        x, y = rand.uniform(-18, -12.3), rand.uniform(1.7, 11.5)
        fan(V((x, y, elevation(x, y))), rand.uniform(0.8, 2.4), rand.randint(5, 10), False)
    leaves.finish("Wax leaves", tinted("Canopy", 0.38, translucent=0.41))
    grass.finish("Sword grass", tinted("Sedges", 0.48, translucent=0.35))
    fronds.finish("Fern beds", tinted("Maidenhair", 0.39, translucent=0.39))


def haze(density):
    # A bounded volume keeps the world outside the set clear.
    bpy.ops.mesh.primitive_cube_add(location=(-4.0, 9.3, 4.6), scale=(19, 7.85, 6.1))
    box = bpy.context.object
    box.name = "Canopy haze"
    mat = bpy.data.materials.new(box.name)
    nodes = mat.node_tree.nodes
    volume = nodes.new("ShaderNodeVolumeScatter")
    volume.inputs["Color"].default_value = (0.62, 0.79, 0.81, 1)
    volume.inputs["Density"].default_value = density
    volume.inputs["Anisotropy"].default_value = 0.43
    output = nodes.get("Material Output")
    nodes.remove(nodes.get("Principled BSDF"))
    mat.node_tree.links.new(volume.outputs[0], output.inputs["Volume"])
    box.data.materials.append(mat)
    box.display_type = "BOUNDS"


def light(name, type_, xyz, focus, power, tint, radius):
    data = bpy.data.lights.new(name, type_)
    lamp = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(lamp)
    lamp.location = xyz
    aim(lamp, focus)
    data.energy = power
    data.color = tint
    if type_ == "AREA":
        data.shape = "DISK"
        data.size = radius
    elif type_ == "SUN":
        data.angle = radius
    else:
        data.shadow_soft_size = radius
    return lamp


def floor_detail(rand):
    litter = Batch()
    main_rand = rand

    def fallen(t, u, center, d, b, width, phase, size, col):
        curve = sin(pi * t)
        wave = cos(14 * t + phase)
        k = 2 * u - 1
        pt = d * t + b * (width * k * curve**0.7 + 0.046 * wave)
        pt.z = 0.026 * (1 + wave) + 0.08 * curve * k * k + 0.032 * (1 - t)
        return center + size * pt, (t, u), hue(col, 1 + 0.26 * wave - 0.43 * k * k)

    for i in range(581):
        if i == 390:
            rand = Random(8559)
        x = rand.uniform(-6.8, 2.9) if i < 390 else rand.uniform(-11.42, -6.8)
        y = rand.uniform(-2.7, 2.6)
        if abs(y) < 0.6 and (abs(x) < 0.77 or abs(x + 4) < 0.67 or abs(x + 8.83) < 0.67):
            continue
        center = V((x, y, elevation(x, y) + 0.002))
        angle = rand.random() * tau
        d = V((sin(angle), cos(angle), 0))
        b = UP.cross(d)
        size = rand.uniform(0.036, 0.18)
        col = rand.choice(
            [
                (0.079, 0.052, 0.032),
                (0.144, 0.052, 0.015),
                (0.072, 0.082, 0.025),
                (0.16, 0.088, 0.023),
                (0.031, 0.06, 0.022),
            ]
        )
        phase = rand.uniform(0, 6)
        width = rand.uniform(0.08, 0.24)
        litter.grid(10, 5, fallen, center, d, b, width, phase, size, col)
    litter.finish("Leaf fall", tinted("Fallen leaves", 0.37, translucent=0.08))
    # Frame the open track with out of focus overlapping leaves.
    rand = main_rand
    fore = Batch()

    def blade(t, u, center, d, b, a, h):
        pt = t * d + b * ((u - 0.5) * 0.45 * sin(pi * t) ** 0.66)
        pt.z = h * t + 0.24 * sin(pi * t) + 0.086 * abs(u - 0.5)
        return center + a * pt, (t, u), hue((0.017, 0.058, 0.023), 0.36 + 0.6 * t)

    for x, y, scale in [
        (-1.42, -1.27, 0.77),
        (2, -1.09, 0.61),
        (-4.99, -1.32, 0.56),
        (-2.91, -1.21, 0.63),
        (-0.3, -2.86, 0.88),
        (2, -2.91, 0.8),
        (-9.92, -1.28, 0.88),
        (-7.13, -1.37, 0.67),
        (-6.84, -3.64, 0.82),
    ]:
        center = V((x, y, elevation(x, y)))
        for k in range(10):
            angle = rand.uniform(0, tau)
            d = V((sin(angle), cos(angle), 0))
            b = UP.cross(d)
            a = rand.uniform(0.37, 1.1) * scale * 0.34
            h = rand.uniform(0.26, 0.7)
            fore.grid(9, 5, blade, center, d, b, a, h)
    fore.finish("Foreground", tinted("Foreground", 0.62, translucent=0.15))


def lighting(scene):
    scene.world.color = (0.027, 0.048, 0.065)
    light("Break in the clouds", "SUN", (-5, 6, 5.28), (0, 0, 0), 3.1, (1, 0.675, 0.328), 0.062)
    light("Skylight", "AREA", (-1.2, -1.9, 4.2), (-1.0, 0, 0.51), 204, (0.44, 0.66, 1), 3.68)
    light("Rain light", "AREA", (-2.66, 1.35, 2.61), (-0.61, 0, 0.76), 262, (0.35, 0.79, 1), 1.31)
    light("Sun fleck", "AREA", (0.16, -0.68, 3.28), (0.31, 0, 0.79), 69, (1, 0.72, 0.53), 0.94)
    light("Trail bounce", "AREA", (2.5, -1.91, 2.45), (0.28, 0, 0.76), 108, (1, 0.83, 0.67), 1.49)
    light("Eye glint", "AREA", (2.2, -0.23, 1.2), (0.47, 0, 0.76), 12, (1, 0.748, 0.44), 0.204)
    light("Distant sky", "AREA", (-4.5, 7.6, 7.3), (-3, 3, 1), 797, (0.49, 0.786, 0.9), 4.16)
    light("Trail edge", "AREA", (-5.45, -1.16, 2.45), (-3.6, 0, 1), 137, (0.9, 0.85, 0.66), 1.42)
    light("Dawn", "AREA", (-10.4, 1.43, 2.73), (-8.5, 0, 0.81), 222, (0.33, 0.77, 1), 1.69)
    light("Break in the canopy", "AREA", (-10.24, 5.64, 8.14), (-9, 1, 1.4), 967, (0.4, 0.79, 1), 3.12)
    light("Far clearing", "AREA", (-15.5, 6.5, 5.4), (-12, 2, 1), 740, (0.35, 0.72, 1), 3.7)
    light("Through the leaves", "AREA", (-8.16, -2.11, 3.68), (-8.76, 0, 0.61), 166, (0.67, 0.84, 1), 2.13)
    light("Warm return", "AREA", (-6.57, -0.74, 2.25), (-8.24, 0, 0.92), 62, (1, 0.76, 0.54), 1.19)
    light("Iris reflection", "AREA", (-7.39, -0.55, 1.21), (-8.20, 0, 0.94), 4, (0.94, 0.78, 0.57), 0.174)
    haze(0.031)


def dress(scene):
    rand = Random(1227)
    for obj in list(scene.objects):
        if obj.type == "LIGHT" or obj.name == "Studio floor":
            bpy.data.objects.remove(obj, do_unlink=True)
    trail(rand)
    forest(rand)
    vegetation(rand)
    floor_detail(rand)
    lighting(scene)
    scene.cycles.max_bounces = 4
    scene.cycles.volume_bounces = 1
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.sample_clamp_indirect = 6
    scene.render.use_persistent_data = True
