"""Set effects for Cycles. Everything is placed in the animated world."""

from math import cos, exp, pi, sin, sqrt, tau
from random import Random

import bmesh
import bpy
import numpy as np
from forms import smooth
from habitat import light
from lens import bind_point
from mathutils import Vector as V
from motion import START
from studio import material
from timing import RATE, start


def wet(name, color):
    mat = material(name, color, 0.114)
    bs = mat.node_tree.nodes.get("Principled BSDF")
    bs.inputs["IOR"].default_value = 1.334
    bs.inputs["Transmission Weight"].default_value = 0.77
    bs.inputs["Coat Weight"].default_value = 0.94
    bs.inputs["Coat Roughness"].default_value = 0.092
    return mat


def emit(name, color, strength):
    mat = material(name, color)
    bs = mat.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Emission Color"].default_value = (*color, 1.0)
    bs.inputs["Emission Strength"].default_value = strength
    return mat


class Scatter:
    """A fixed mesh for small ballistic particles, rebased per exposure."""

    def __init__(self, name, count, mat):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
        bm.to_mesh(me)
        bm.free()
        self.seed = np.array([v.co[:] for v in me.vertices], np.float32)
        self.coords = np.zeros((count, *self.seed.shape), np.float32)
        faces = [tuple(p.vertices) for p in me.polygons]
        bpy.data.meshes.remove(me)
        self.mesh = bpy.data.meshes.new(name)
        triangles = np.array(faces) + np.arange(count)[:, None, None] * len(self.seed)
        self.mesh.from_pydata(self.coords.reshape(-1, 3).tolist(), [], triangles.reshape(-1, 3).tolist())
        self.obj = bpy.data.objects.new(name, self.mesh)
        bpy.context.scene.collection.objects.link(self.obj)
        self.mesh.materials.append(mat)
        self.mesh.polygons.foreach_set("use_smooth", [True] * len(self.mesh.polygons))

    def begin(self):
        self.coords.fill(0)
        self.coords[:, :, 2] = -4
        self.count = 0

    def speck(self, p, r, trail=None):
        points = self.seed * r
        if trail is not None:
            direction = V(trail).normalized()
            points += np.outer(self.seed @ direction, trail)
        self.coords[self.count] = points + p
        self.count += 1

    def update(self):
        self.obj.hide_render = self.count == 0
        self.mesh.vertices.foreach_set("co", self.coords.ravel())
        self.mesh.update()


class SetEffects:
    def __init__(self):
        rand = Random(275)
        self.water = wet("Rainwater", (0.66, 0.81, 0.83))
        self.drops = Scatter("Spray", 260, self.water)
        self.dirt = Scatter("Loose earth", 170, material("Peat", (0.082, 0.038, 0.013), 0.38))
        self.motes = Scatter("Spore drift", 728, emit("Motes", (0.89, 0.58, 0.19), 0.34))
        self.dust = [
            (
                V((rand.uniform(-6, 1.75), rand.uniform(-1.1, 4.7), rand.uniform(0.03, 3.4))),
                rand.uniform(0.00036, 0.00245),
                rand.uniform(0, tau),
            )
            for _ in range(427)
        ]
        self.burst = []
        # Angled spray from the pushing hind feet, then a radial splash
        # under the bracing palm and a smaller pair at the hocks.
        for strike, origin, count, speed, bias in [
            (28, (-4.264, -0.255, 0.015), 74, 2.9, -2.32),
            (28, (-4.175, 0.292, 0.015), 45, 2.34, -1.85),
            (58, (0.563, -0.39, 0.018), 98, 3.18, 1.31),
            (58.8, (-0.268, 0.25, 0.016), 48, 1.9, 0.74),
            (58.7, (-0.276, -0.246, 0.018), 76, 2.37, 0.82),
            # In the pounce clock, the sprint ends on frame eight. Its
            # five paw strikes are nine chart frames apart.
            *(
                (i * 9 - 34, (START + i * 1.125 + 0.059, -0.295 * (-1) ** i, 0.011), 32, 1.63, -1.26)
                for i in range(5)
            ),
        ]:
            for i in range(count):
                a = rand.uniform(0, tau)
                v = rand.uniform(0.18, 2.45)
                velocity = V((bias + v * cos(a), v * sin(a), rand.uniform(0.24, speed)))
                position = V(origin) + V((rand.uniform(-0.07, 0.07), rand.uniform(-0.066, 0.066), 0))
                dirt = i % 3 == 0
                r = rand.uniform(0.0031, 0.0165) if dirt else rand.uniform(0.001, 0.0078)
                self.burst.append((strike + rand.uniform(-0.5, 2.6), position, velocity, r, dirt))
        self.dust.extend(
            (
                V((rand.uniform(-11, -6), rand.uniform(-1.3, 4.6), rand.uniform(0.04, 3.1))),
                rand.uniform(0.0004, 0.0021),
                rand.uniform(0, tau),
            )
            for _ in range(290)
        )
        self.threads = []
        for i in range(3):
            data = bpy.data.curves.new("Filament", "CURVE")
            data.dimensions = "3D"
            data.bevel_depth = 1
            data.bevel_resolution = 2
            data.use_fill_caps = True
            data.materials.append(self.water)
            strand = data.splines.new("POLY")
            strand.points.add(16)
            obj = bpy.data.objects.new("Filament", data)
            bpy.context.scene.collection.objects.link(obj)
            self.threads.append(obj)
        self.flash = light("Bolt light", "POINT", (0, 0, 2), (1, 0, 1), 0, (1, 0.294, 0.048), 0.117)
        self.pilot = light("Capacitor light", "POINT", (0, 0, 2), (1, 0, 1), 0, (1, 0.316, 0.048), 0.092)
        self.hot = Scatter("Plasma jet", 60, emit("Plasma", (1, 0.298, 0.013), 29))

    def animate(self, shot, t, rig):
        self.drops.begin()
        self.dirt.begin()
        self.hot.begin()
        self.motes.begin()
        f = shot.chart(t)
        seconds = (start(shot) + t * shot.frames) / RATE
        for origin, r, seed in self.dust:
            phase = seconds * 0.64 + seed
            p = origin + V((0.156 * sin(phase), 0.112 * cos(phase * 0.84), 0.076 * sin(phase * 1.67)))
            self.motes.speck(p, r * (0.68 + 0.32 * sin(phase * 2.28)))
        if shot.clip in ("Pounce", "Ambush"):
            for when, pos, vel, r, is_earth in self.burst:
                dt = (f - when - (34 if shot.clip == "Ambush" else 0)) / 48
                if dt < 0 or dt > 1.2:
                    continue
                p = pos + vel * dt
                p.z -= 4.905 * dt * dt
                if p.z < r * 0.33:
                    continue
                if is_earth:
                    self.dirt.speck(p, (r, r * 0.82, r * 0.73))
                else:
                    self.drops.speck(p, r, (vel - V((0, 0, 9.81 * dt))) * 0.002)
        self.mouth(rig, f)
        self.cannon(rig, f if shot.clip == "Shoot" else -30)
        for group in [self.motes, self.dirt, self.drops, self.hot]:
            group.update()

    def mouth(self, rig, f):
        for i, (upper, lower, size) in enumerate(
            [
                ((0.589, -0.105, 0.769), (0.589, -0.09, 0.732), 0.00112),
                ((0.553, -0.114, 0.768), (0.559, -0.099, 0.731), 0.00077),
                ((0.622, 0.09, 0.77), (0.603, 0.083, 0.734), 0.00094),
            ]
        ):
            a = bind_point(rig, "Skull", upper)
            b = bind_point(rig, "Jaw", lower)
            distance = (a - b).length
            line = self.threads[i]
            line.hide_render = distance < 0.05
            sag = V((-0.006, 0.002, -0.012)) * smooth((0.22 - distance) / 0.167)
            offset = V((0.00091 * cos(0.19 * f + i), 0.0021 * sin(0.36 * f + 0.54 * i), 0))
            for k, pt in enumerate(line.data.splines[0].points):
                u = k / 16
                pos = a.lerp(b, u) + (sag + offset) * sin(pi * u)
                pt.co = (*pos, 1.0)
                pt.radius = (
                    size
                    * (0.67 + 3.1 * (2 * u - 1) ** 8 + 0.64 * exp(-(((u - 0.718) * 22) ** 2)))
                    * sqrt(0.141 / distance)
                )

    def cannon(self, rig, f):
        self.flash.data.energy = 0
        self.pilot.data.energy = 0
        if f < -7 or f > 19:
            return
        p = bind_point(rig, "Barrel", (0.478, 0, 1.151))
        direction = (p - bind_point(rig, "Barrel", (0.37, 0, 1.151))).normalized()
        self.pilot.location = bind_point(rig, "Cradle", (-0.084, -0.066, 1.15))
        pressure = smooth((f + 5.5) / 10) * (1 - smooth((f - 5) / 2.21))
        self.pilot.data.energy = 3.84 * pressure
        self.flash.location = p + 0.073 * direction
        self.flash.data.energy = 1.25 * pressure
        if 4.5 < f < 11.5:
            dt = (f - 4.5) / 48
            self.flash.data.energy += 159 * exp(-dt * 48)
            radius = 0.064 * exp(-dt * 18)
            # At 48 m/s the leading edge has left the frame by the next beat.
            self.hot.speck(p + direction * dt * 48, radius * 1.21, direction * 0.15)
            for i in range(12):
                u = i / 11
                span = 0.23 * exp(-dt * 13)
                width = radius * (0.36 + 0.49 * sin(pi * u) + 0.11 * sin(43 * u)) * (1 - 0.58 * u)
                self.hot.speck(p + direction * (span * u), width, direction * 0.016)
            rand = Random(422)
            for _ in range(19):
                axis = direction + V((0, rand.uniform(-0.74, 0.74), rand.uniform(-0.74, 0.74)))
                v = axis * rand.uniform(2.2, 9.2)
                self.hot.speck(p + dt * v, 0.061 * radius, v * 0.0025)
