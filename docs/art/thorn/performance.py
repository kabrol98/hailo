"""Authoring pass for the Thorn colony. X forward, Z up. All times in seconds.

The runtime plays these ordinary local transforms. The IK and floor solver
below run only when making the GLBs, so a crowd doesn't pay for the bake.
"""

from dataclasses import dataclass
from math import cos, pi, radians, sin, tau

import bpy
import numpy as np
from forms import mix, smooth
from mathutils import Matrix
from mathutils import Vector as V
from motion import Animator, angles, curve, pulse, solve, transform
from tissue import SIDES, UP, X, Y

FPS = 60
LOOP = ("Idle", "Walk", "Run", "StrafeLeft", "StrafeRight", "Backstep", "Glide", "Guard")


@dataclass
class Stride:
    frames: int
    speed: float
    stance: float
    height: float
    bob: float
    lean: float
    swing: float


# At 8 m/s the little courier leaves the ground entirely. The heavy has
# double support at the walk. Both plant over the same *distance* in-game
# by scaling time to measured horizontal velocity.
GAITS = {
    "trooper": (
        Stride(49, 1.72, 0.548, 0.134, 0.027, 4, 0.115),
        Stride(30, 4.3, 0.37, 0.263, 0.048, 10, 0.221),
        Stride(24, 3.6, 0.395, 0.151, 0.033, 4, 0.097),
        Stride(25, 4.3, 0.366, 0.172, 0.044, -3, 0.137),
    ),
    "bulwark": (
        Stride(73, 1.18, 0.637, 0.148, 0.04, 4, 0.182),
        Stride(48, 2.7, 0.478, 0.207, 0.061, 8, 0.303),
        Stride(40, 2.42, 0.457, 0.146, 0.048, 2, 0.157),
        Stride(47, 2.62, 0.443, 0.158, 0.059, -4, 0.186),
    ),
    "howler": (
        Stride(41, 2.07, 0.486, 0.169, 0.032, 5, 0.091),
        Stride(22, 8, 0.262, 0.349, 0.081, 17, 0.151),
        Stride(17, 5.2, 0.281, 0.194, 0.036, 6, 0.096),
        Stride(18, 6.4, 0.312, 0.246, 0.047, 1, 0.111),
    ),
}

ACTIONS = {
    "trooper": dict(Idle=185, Guard=105, Fire=19, Hit=23, Death=75),
    "bulwark": dict(Idle=213, Lob=45, Slam=68, Hit=29, Death=86),
    "howler": dict(Idle=147, Howl=69, Hit=19, Death=64),
    "lancer": dict(Idle=153, Glide=64, Charge=84, Fire=27, Hit=24, Death=79),
    "sentry": dict(Idle=232, Spit=20, Hit=28, Death=87),
}

DIRECTIONS = {
    "Walk": (0, X),
    "Run": (1, X),
    "StrafeLeft": (2, Y),
    "StrafeRight": (2, -Y),
    "Backstep": (3, -X),
}


def axis(d, angle):
    return Matrix.Rotation(radians(angle), 3, d)


def radial(angle, amount):
    d = Y * cos(angle) + UP * sin(angle)
    return axis(X.cross(d), amount)


def ramp(t, a, b):
    return smooth((t - a) / (b - a))


class Floor:
    """Soft floor contact for ragdoll-like settles without a physics rig.

    Retain the weights at the extremities. A nearest-bone approximation
    would pop at a folded joint or leave a curled claw hovering in the air.
    """

    def __init__(self, m):
        body = m.main
        n = len(body.data.vertices)
        co = np.empty(n * 3, dtype=np.float32)
        body.data.vertices.foreach_get("co", co)
        co = np.c_[co.reshape(n, 3), np.ones(n)]
        parts = {v.index: [] for v in body.vertex_groups}
        for vert in body.data.vertices:
            for group in vert.groups:
                if group.weight > 0:
                    parts[group.group].append((vert.index, group.weight))
        self.parts = []
        self.n = n
        for vg in body.vertex_groups:
            if not parts[vg.index] or vg.name in ("Barrel", "Cradle"):
                continue
            ids, w = zip(*parts[vg.index])
            self.parts.append((vg.name, np.array(ids), co[list(ids)] * np.array(w)[:, None]))
        self.live = np.unique(np.concatenate([ids for _, ids, _ in self.parts]))
        self.z = np.zeros(n)

    def low(self, pose):
        self.z.fill(0.0)
        for name, ids, co in self.parts:
            self.z[ids] += co @ np.array(pose[name][2])
        return self.z[self.live].min()

    def resting_rotation(self, pose, center):
        """Tip about the first point of contact until the torso is supported.

        Seeking the minimum potential energy over nearby directions finds a
        face on the hull. Do this only for the end pose so that a change of
        support during the fall doesn't cause a visible change of direction.
        """
        data = np.zeros((self.n, 3))
        for name, ids, co in self.parts:
            data[ids] += co @ np.array(pose[name])[:3].T
        offsets = data[self.live] - np.array(center)
        normal = UP.copy()
        for angle in (15, 8, 4, 2, 1, 0.5, 0.25, 0.125, 0.0625):
            for _ in range(5):
                u = normal.orthogonal().normalized()
                v = normal.cross(u)
                directions = [normal] + [
                    axis(u * cos(i * pi / 6) + v * sin(i * pi / 6), angle) @ normal for i in range(12)
                ]
                # Lose momentum in the shoulder. A sharp point on a pauldron
                # mustn't flip the animal all the way over onto its back.
                heights = np.min(offsets @ np.array(directions).T, axis=0)
                heights -= 0.13 * (1 - np.array(directions)[:, 2])
                heights -= 4 * np.maximum(0, 0.65 - np.array(directions)[:, 2])
                best = np.argmax(heights)
                if best == 0:
                    break
                normal = directions[best].normalized()
        return normal.rotation_difference(UP)


class Player(Animator):
    def __init__(self, m, rig):
        super().__init__(rig)
        self.m = m
        self.heavy = m.kind in ("bulwark", "rime")
        self.runner = m.kind == "howler"
        self.trooper = m.kind == "trooper"
        self.floor = Floor(m)

    def relative(self, name, target, rotation):
        self.pose[name] = transform(self.origin[name], rotation, target)

    def inflate(self, name, factor, offset=V()):
        self.pivot(name, Matrix.Diagonal((factor,) * 3), offset)

    def face(self):
        scan = self.scan
        if self.clip == "Idle":
            blink = max(pulse(self.u, 0.277, 0.29, 0.312), pulse(self.u, 0.873, 0.881, 0.905))
        else:
            blink = max(self.hurt, self.shock * 0.85, self.fall)
        for name, (_, d, _, _) in self.m.eye.items():
            if "Eye" + name not in self.bones:
                continue
            self.pivot("Eye" + name, angles(self.hurt * -11 + 2 * sin(self.beat), scan * 7))
            horizontal = UP.cross(d)
            self.pivot("Lid" + name, axis(horizontal, 37 * blink + 4 + 2 * scan))
            self.pivot("Lower" + name, axis(horizontal, -38 * blink + 1))

    def step(self, s):
        """Constant-velocity support. Ease out backwards before the swing,
        drive the knee forward, then draw the pad back towards the strike."""
        if not self.gait:
            return 0, 0, 0, 0, V()
        g = self.gait
        phase = (self.u + (0.5 if s > 0 else 0)) % 1
        lift = max(0, (phase - g.stance) / (1 - g.stance))
        length = g.speed * g.frames / FPS
        along = length * (g.stance * 0.5 - phase + smooth(lift))
        high = sin(pi * lift) ** 2
        air = high * (1.0 + 0.36 * cos(pi * lift))
        travel = self.dir * along + UP * g.height * air
        # On a side-step the passing leg goes behind the planted one.
        if self.dir.y:
            travel.x += s * self.dir.y * (0.072 + 0.12 * high)
            travel.y += s * (0.075 + 0.048 * air)
        else:
            travel.y += s * (0.041 + 0.039 * self.heavy) * high
        return phase, lift, high, along, travel

    def leg(self, s, side):
        a, b, c, d = [self.origin[q + side] for q in ("Thigh", "Shin", "Heel", "Foot")]
        hip = self.pose["Pelvis"] @ a
        phase, lift, high, along, travel = self.step(s)
        foot = d + travel
        g = self.gait
        heel, tilt, twist = 0, 0, 0
        if g:
            front = self.dir.x
            transfer = sin(pi * lift)
            heel = -travel.x * 33 + transfer * (28 + 15 * front * cos(pi * lift))
            tilt = high * (8 + front * 24 * cos(pi * lift))
            twist = high * (s * 7 + 11 * self.dir.y)
            # Raising the metatarsal increases the reach of the rear leg.
            heel += 12 * transfer
            if self.dir.y:
                heel += 7
        elif self.clip == "Slam":
            heel = -8 * self.strike + 11 * self.lift
        elif self.clip == "Death":
            slip = ramp(self.u, 0.22 + 0.076 * s, 0.60 + 0.046 * s)
            kick = pulse(self.u, 0.14, 0.34 - 0.056 * s, 0.5)
            foot += (
                V(((-0.704 if s < 0 else 0.412) * slip, 0.162 * s * slip, 0.244 * kick + 0.09 * slip))
                * self.m.mass
            )
            heel, tilt, twist = 34 * slip, (56 if s < 0 else -28) * slip, s * 21 * slip
        elif self.clip == "Guard":
            heel = -3 * s
        hock = foot + angles(heel, twist) @ (c - d)
        # If the toe of the swinging leg has run out of reach, rock the
        # metatarsal before asking either link to stretch.
        span = (a - b).length + (b - c).length - 0.0004
        if self.clip != "Death":
            while (hip - hock).length > span and heel < 46:
                heel += 1.25
                hock = foot + angles(heel, twist) @ (c - d)
        knee, hock2 = solve(a, b, c, hip, hock, (1, 0.102 * s, 0.025))
        pad = foot + hock2 - hock
        if lift == 0 and self.clip != "Death":
            self.plant_errors.append((pad - foot).length)
        self.set_link("Thigh" + side, hip, knee)
        self.set_link("Shin" + side, knee, hock2)
        self.set_link("Heel" + side, hock2, pad)
        self.relative("Foot" + side, pad, angles(tilt, twist, high * 5 * s))
        for i in range(-1, 2):
            self.pivot(f"Toe{i}" + side, angles(-0.48 * tilt + 12 * high * cos(lift * pi), i * high * 4))

    def arm(self, s, side):
        a, b, c = [self.origin[q + side] for q in ("Arm", "Forearm", "Palm")]
        p = self.pose["Thorax"] @ a
        guard = self.guard
        draw = self.lift
        hit = self.strike
        v = self.hurt
        phase = self.beat + (pi if s > 0 else 0)
        swing = 0
        if self.gait:
            swing = -cos(phase + 0.182) * self.gait.swing
            if self.dir.x < 0:
                swing *= -1
        # Track the shoulder with a lag, keep the muzzle on bearing. The
        # free arm and the shield hand sit at different elbow heights.
        firing = self.trooper and s < 0
        goal = c + (p - a) * (0.65 if not firing else 0.22)
        goal += V((0.016 * self.breath, s * (0.013 * self.breath + 0.045 * v), 0.017 * sin(self.beat - 0.57)))
        bend = 0
        pitch, yaw, roll = 0, 0, 0
        if firing:
            goal += V(
                (
                    0.027 + 0.32 * swing - 0.088 * self.recoil - 0.072 * v,
                    0.063 + 0.032 * guard,
                    0.073 + 0.061 * self.recoil - 0.033 * guard - 0.092 * v + 0.026 * swing,
                )
            )
            pitch = -7 * self.recoil + 8 * v + 3 * guard + 1.31 * self.breath
            yaw = 5 + 2 * self.breath - 2 * self.recoil
            roll = -8 - 13 * guard
        elif self.trooper:
            goal += V(
                (
                    0.023 + swing + 0.247 * guard,
                    0.051 - 0.231 * guard,
                    0.019 + 0.348 * guard + 0.21 * abs(swing),
                )
            )
            pitch = -178 * swing - 48 * guard - 6
            yaw = -51 * guard
            roll = -16 * guard
            bend = guard * 0.41
            for j in range(4):
                self.pivot_later.append(
                    (
                        f"Guard{j}",
                        angles((j - 1.5) * (4.6 * guard + sin(self.beat - 0.32 * j)), -11 * guard, 0),
                    )
                )
        else:
            # A short compression, hands lifted wide, then a double hammer.
            # The finish stays on the ground through the shock front.
            r = self.recoil
            goal += V(
                (
                    0.009 + swing + 0.263 * draw + 0.541 * hit - 0.102 * r,
                    s * (0.057 + 0.117 * draw - 0.146 * hit + 0.082 * r),
                    0.018 + abs(swing) * 0.31 + 1.295 * draw + 0.115 * r,
                )
            )
            goal.z = mix(goal.z, 0.464, hit)
            pitch = -85 * swing - 107 * draw + 37 * hit - 12 * r
            yaw = s * (2 - 11 * hit)
            roll = s * (7 + 16 * draw - 13 * hit)
            bend = draw * 0.4
        if self.fall > 0:
            target = V((0.538 - 0.358 * s, s * 0.566, 0.203 + 0.18 * (s > 0))) * self.m.mass
            goal = goal.lerp(target, self.fall)
            pitch += (-58 + 31 * s) * self.fall
            yaw += (-16 + 20 * s) * self.fall
            roll -= s * 42 * self.fall
        elbow, wrist = solve(a, b, c, p, goal, (-1, 0.522 * s + bend * s, -0.61))
        self.set_link("Arm" + side, p, elbow)
        self.set_link("Forearm" + side, elbow, wrist)
        self.relative("Palm" + side, wrist, angles(pitch, yaw, roll))
        # Pauldrons slide on top of the shoulder as the humerus swings.
        rotation = self.pose["Thorax"].to_3x3() @ angles(
            -26 * swing - 18 * draw + 8 * hit, 0, s * (draw * 15 + self.hurt * 7)
        )
        self.relative("Mantle" + side, p, rotation)
        curl = 1 + self.breath * 1.67 + guard * 12 + v * 17 + hit * 61 + draw * 13 - 13 * self.fall
        if firing:
            curl = 0.13 * curl + 4 * self.recoil
        for i in range(-1, 2):
            self.pivot(f"Digit{i}" + side, angles(0.54 * curl, 1.4 * i, 3 * i * draw))
            self.pivot(f"Hook{i}" + side, angles(0.74 * curl))
        self.pivot("Thumb" + side, angles(-0.28 * curl, -s * 0.31 * curl))

    def ground(self):
        t, u, b = self.sec, self.u, self.beat
        g = self.gait
        breath = self.breath
        self.guard = float(self.clip == "Guard" or self.trooper and self.clip == "Backstep")
        # Time the final 5 frames of the strike to the physics shock.
        self.lift = self.strike = 0
        preload = 0
        if self.clip == "Slam":
            preload = pulse(t, 0, 0.086, 0.21)
            self.lift = curve(t, (0, 0), (0.092, 0), (0.323, 1), (0.373, 0.968), (0.5, 0))
            self.strike = curve(t, (0, 0), (0.372, 0), (0.5, 1), (0.672, 1), (0.823, 0.691), (1.097, 0))
        draw, hit = self.lift, self.strike
        v = self.hurt
        r = self.recoil
        call = self.call
        bob = 0.013 * breath
        lean = 1.27 - 1.26 * breath
        yaw = 1.7 * sin(b - 0.07)
        roll = 1.4 * sin(b - 0.89)
        shift = 0.015 * sin(b)
        hipturn = -yaw * 0.49
        advance = 0.006 * breath
        size = self.m.mass
        if g:
            impact = 2 * (b - g.stance * pi)
            bob = g.bob * (-cos(impact) + 0.14 * sin(2 * impact))
            shift = -sin(b + pi * 0.5 - g.stance * pi) * (0.034 + 0.05 * self.heavy)
            lean = g.lean + 1.58 * sin(impact - 0.37)
            roll = sin(b - 0.71) * 3.1
            yaw = sin(b - 1.17) * (6.2 if self.heavy else 9.1)
            hipturn = -0.52 * yaw + g.lean * 0.37 * self.dir.y
            advance = -0.025 - 0.018 * cos(impact)
        hip = V((advance, shift, -0.021 + bob)) * size
        hip += (
            V(
                (
                    0.143 * hit - 0.108 * draw - 0.083 * v - 0.033 * r,
                    0.059 * self.guard - 0.065 * v,
                    -0.238 * hit
                    + 0.037 * draw
                    - 0.12 * preload
                    - 0.084 * v
                    - 0.056 * self.guard
                    - 0.047 * call
                    - 0.046 * r,
                )
            )
            * size
        )
        lean += -11 * draw + 27 * hit + 5 * preload - 6 * v - 4 * r - 6 * call + 3 * self.guard
        yaw += 4 * draw + 7 * v - 17 * self.guard
        roll += 8 * v
        nod = 1.2 * sin(b - 0.6) - 0.83 * lean + 9 * v - 8 * draw - 24 * call + 1.6 * hit
        look = 10 * self.scan - 0.91 * yaw + 7 * v
        cant = -0.57 * roll + 4.4 * self.scan
        jaw = 2.6 + 2 * sin(b - 0.99) + 14 * v + 18 * draw + 6 * hit + 23 * call + 8 * r
        if self.runner and g:
            jaw += 4
        if self.clip == "Death":
            # Stagger on the near knee and bring the far shoulder down
            # after it, with a small delayed head bounce.
            f = self.fall
            buckle = pulse(u, 0.03, 0.251, 0.44)
            hip += V((0.265 * f - 0.136 * buckle, -0.191 * f, -0.825 * f - 0.194 * buckle)) * size
            hipturn -= 21 * f
            lean += 67 * f - 13 * buckle
            yaw -= 26 * f
            roll -= 44 * f + 6 * pulse(u, 0.52, 0.62, 0.73)
            nod += 24 * f + 16 * pulse(u, 0.45, 0.52, 0.66)
            look += 36 * f
            jaw += 11 * f - 10 * pulse(u, 0.42, 0.517, 0.66)
        self.relative("Pelvis", self.origin["Pelvis"] + hip, angles(0.29 * lean, hipturn, 0.41 * roll))
        self.pivot("Thorax", angles(0.71 * lean, yaw - hipturn, 0.59 * roll))
        self.pivot("Neck", angles(0.46 * nod, 0.32 * look))
        self.pivot("Skull", angles(0.54 * nod, 0.68 * look, cant))
        self.pivot("Jaw", angles(jaw))
        for s, side in SIDES:
            self.leg(s, side)
            self.pivot("Breath" + side, angles(0, 0, -s * (breath + 2 * call)), V((0, s * 0.009 * breath, 0)))
            if not self.runner:
                self.arm(s, side)
        if self.runner:
            self.reeds()
        else:
            self.pivot(
                "Cradle",
                angles(
                    (-lean - 12 - 8 * r - 14 * draw) if self.heavy else -0.75 * r,
                    -yaw if self.heavy else 0,
                    -roll if self.heavy else 0,
                ),
            )
            self.pivot("Barrel", angles(), X * ((-0.142 if self.heavy else -0.061) * r))

    def reeds(self):
        b = self.beat
        call = self.call
        run = float(self.gait is not None)
        for s, side in SIDES:
            for i in range(5):
                open_angle = 22 * call - 9 * run + 3.9 * sin(2 * b + 0.21 * s - 0.381 * i) + 3 * self.scan
                self.pivot(f"Comb{i}" + side, angles(open_angle, -s * (7 * call + 2 * run), -s * 13 * call))
            self.pivot(
                "Arm" + side, angles(s * 27 * sin(b - 0.21) * run - 18 * call, 5 * s * call, 17 * call * s)
            )
            self.pivot("Forearm" + side, angles(10 * sin(b + 0.31 * s) + 8 * run - 33 * call))
        for j in range(6):
            wave = b - 0.69 * j
            self.pivot(
                f"Tail{j}",
                angles(
                    3.3 * sin(wave + 0.74)
                    + 3.9 * run * sin(2 * b - 0.61 * j)
                    - self.fall * (16 if j == 0 else 3)
                    + call * (4 - j),
                    (6.17 + 2.4 * run) * sin(wave) + 3 * self.fall,
                    2.51 * sin(wave + 0.12),
                ),
            )
        inflate = 0.057 * self.breath + (0.29 + 0.024 * sin(self.sec * 49)) * call - 0.117 * self.fall
        self.inflate("Gular", 1 + inflate, V((0.047 * call, 0, -0.048 * call)))

    def fly(self):
        u, t, b = self.u, self.sec, self.beat
        glide = float(self.clip == "Glide")
        firing = self.clip == "Fire"
        if self.clip == "Charge":
            aim = curve(t, (0, 0), (0.19, 0.42), (0.48, 0.37), (0.95, 0.85), (1.4, 1))
            squint = pulse(t, 0, 0.13, 0.42)
        else:
            aim = 1 - ramp(u, 0.11, 0.99) if firing else 0.0
            squint = pulse(u, 0, 0.084, 0.36) if firing else 0
        r, v, f = self.recoil, self.hurt, self.fall
        recover = pulse(u, 0.294, 0.554, 0.983) if firing else 0.0
        pitch = 2.1 * sin(b + 0.38) + glide * 8 - 19 * r + 5 * recover - 9 * v
        yaw = 3 * self.scan + 4 * r
        roll = 3 * sin(b - 0.38) + 18 * v + 6 * glide * cos(b) + 6 * recover
        motion = V(
            (
                0.017 * sin(b - 0.429) - 0.168 * r - 0.059 * v,
                0.022 * cos(b) + 0.053 * v,
                0.047 * sin(b) + 0.012 * sin(2 * b - 0.53) - 0.012 * glide - 0.072 * aim + 0.063 * r,
            )
        )
        if self.clip == "Death":
            # Freefall, off-axis impact and damped wing fold.
            spin = ramp(u, 0.061, 0.612)
            motion += V((-0.387 * f, 0.201 * f, -1.77 * f))
            pitch += 11 * spin + 17 * pulse(u, 0.32, 0.47, 0.695)
            roll += 159 * spin
            yaw -= 59 * spin
        self.relative("Mantle", self.origin["Mantle"] + motion, angles(pitch, yaw, roll))
        self.pivot("Skull", angles(-0.83 * pitch - 2 * aim - 11 * f, -yaw * 0.83, roll * -0.66))
        for s, side in SIDES:
            wingbeat = 8 * sin(b - 0.037 * s) + 3 * sin(2 * b - 0.51) + glide * 9 * sin(b)
            self.pivot(
                "Wing" + side,
                angles(
                    -3 * glide,
                    -s * (12 * glide + 17 * aim + 11 * r),
                    s * (wingbeat + 16 * aim - 31 * r - 33 * f + 16 * v),
                ),
            )
            self.pivot("Palp" + side, angles(8 * sin(b + 0.44) - 13 * aim + 18 * r, s * (4 * aim + 6 * v)))
            self.pivot("Turbine" + side, angles(4 * sin(b) + 18 * glide - 8 * aim, 0, s * (6 * aim - 17 * r)))
            for j in range(3):
                self.pivot(
                    f"Sail{j}" + side,
                    angles(
                        3 * cos(b - 0.13 * j),
                        s * (j - 1) * (8 * aim + 3 * glide),
                        s * (6.7 * sin(b - 0.317 * j - 1.36) + (j - 1) * 11 * aim - 22 * f - 9 * r),
                    ),
                )
                for i in range(6):
                    wave = b - 0.643 * i + 0.736 * j + 0.346 * s
                    drag = glide * (20 if i == 0 else 3)
                    curl = 3.8 * sin(wave) + 3.3 * sin(2 * wave + 0.113)
                    self.pivot(
                        f"Feel{j}_{i}" + side,
                        angles(
                            curl + drag + 5 * aim - 11 * r + (15 if i == 0 else 4) * f,
                            3 * sin(wave),
                            s * (3.6 * sin(wave - 1.23) + 1.1 * j + 1.8 * aim - 5 * f),
                        ),
                    )
        for i in range(6):
            self.pivot(
                f"Iris{i}",
                radial(tau * i / 6 + 0.01, 26 * aim + 3 * sin(b - 0.21 * i) - 16 * squint - 13 * f - 8 * v),
            )
        self.pivot("Cradle", angles(-0.17 * pitch + 2 * aim, -0.17 * yaw, -0.34 * roll))
        self.pivot("Barrel", angles(), -X * 0.128 * r)

    def flower(self):
        b, u = self.beat, self.u
        v, f, r = self.hurt, self.fall, self.recoil
        spitting = self.clip == "Spit"
        open_mouth = (
            curve(u, (0, 0.6), (0.171, 1), (0.33, 0.83), (0.615, 0.46), (0.96, 0)) if spitting else 0.0
        )
        swell = 0.069 * sin(b * 3) + 0.033 * cos(2 * b + 0.69) - 0.151 * r - 0.23 * f
        fold = ramp(u, 0.2, 0.686) if self.clip == "Death" else 0.0
        self.pose["Rhizome"] = Matrix.Identity(4)
        self.pivot(
            "Thorax",
            angles(0.781 * self.breath - 4 * r - 7 * v + 19 * f, -3 * v, 3 * v + 11 * f),
            V((-0.035 * v, 0, -0.464 * f)),
        )
        self.pivot(
            "Neck",
            angles(1.42 * sin(b - 0.43) - 6 * r + 25 * f, 3 * fold, 19 * fold),
            V((0, 0, 0.023 * self.breath - 0.087 * r - 0.285 * fold)),
        )
        self.pivot(
            "Skull",
            angles(
                3 * r + 0.83 * self.breath + 13 * f,
                4.1 * self.scan + 6 * v,
                1.8 * sin(b + 0.07) - 4 * v + 31 * f,
            ),
        )
        self.inflate("Vesicle", 1 + swell)
        for j in range(8):
            angle = (j + 0.5) * tau / 8
            self.pivot(
                f"Jaw{j}", radial(angle, 2 + 3 * sin(2 * b - angle * 0.09) + 32 * open_mouth + 14 * v - 7 * f)
            )
        for j in range(11):
            angle = (j + 0.5) * tau / 11
            self.pivot(
                f"Petal{j}",
                radial(
                    angle,
                    5 * sin(2 * b - angle)
                    + 2 * cos(3 * b + angle)
                    + 18 * open_mouth
                    - 14 * r
                    + 11 * v
                    + 36 * fold,
                ),
            )

    def evaluate(self, clip, f, count):
        self.pose = {}
        self.clip = clip
        self.gait = None
        if clip in DIRECTIONS:
            gait, self.dir = DIRECTIONS[clip]
            self.gait = GAITS["bulwark" if self.heavy else self.m.kind][gait]
        self.sec = t = f / FPS
        self.u = u = f / count
        self.beat = b = tau * u
        self.breath = sin(b - 0.127) + 0.19 * sin(2 * b + 0.338)
        self.scan = (
            curve(u, (0, 0), (0.147, 0), (0.203, 1), (0.357, 0.84), (0.513, -0.65), (0.785, -0.45), (0.88, 0))
            if clip == "Idle"
            else 0.0
        )
        self.fall = (
            curve(u, (0, 0), (0.178, 0.079), (0.34, 0.311), (0.533, 1), (0.628, 0.948), (0.82, 1))
            if clip == "Death"
            else 0.0
        )
        self.hurt = (
            pulse(u, 0.0, 0.213, 0.825)
            if clip == "Hit"
            else pulse(u, 0, 0.124, 0.39)
            if clip == "Death"
            else 0.0
        )
        self.recoil = (
            curve(t, (0, 0), (0.043, 1), (0.109, 0.54), (0.238, 0.026), (0.31, 0))
            if clip in ("Fire", "Lob", "Spit")
            else 0.0
        )
        if clip == "Lob":
            self.recoil = curve(t, (0, 0), (0.078, 1), (0.241, 0.56), (0.418, -0.091), (0.599, 0))
        self.call = (
            curve(
                u, (0, 0), (0.114, 0.91), (0.21, 0.868), (0.432, 1), (0.65, 0.742), (0.834, 0.097), (0.964, 0)
            )
            if clip == "Howl"
            else 0.0
        )
        self.shock = max(self.recoil, self.call * 0.77)
        self.pivot_later = []
        if self.m.kind == "sentry":
            self.flower()
        elif self.m.kind == "lancer":
            self.fly()
        else:
            self.ground()
        for name, rotation in self.pivot_later:
            self.pivot(name, rotation)
        self.face()
        for name in self.m.attachments:
            self.pivot(name, angles())
        assert set(self.origin) == set(self.pose), set(self.origin) ^ set(self.pose)
        if clip == "Death" and "Pelvis" in self.pose and u > 0.19:
            self.fold(u)
        if clip == "Death" and self.m.kind != "sentry" and self.settle is not None:
            mass = self.mass_center()
            q = self.settle
            rot = axis(q.axis, q.angle * 180 / pi * ramp(u, 0.382, 0.714))
            motion = transform(mass, rot, mass)
            self.pose = {k: motion @ v for k, v in self.pose.items()}
            floor = self.floor.low(self.pose)
            if self.m.kind == "lancer":
                bounce = 0.128 * pulse(u, 0.48, 0.588, 0.715) + 0.041 * pulse(u, 0.715, 0.774, 0.841)
                factor = ramp(u, 0.341, 0.521)
            else:
                bounce = 0.022 * pulse(u, 0.521, 0.609, 0.704)
                factor = ramp(u, 0.22, 0.425)
            rise = max(-floor, mix(0.0, -floor + bounce, factor))
            for mat in self.pose.values():
                mat[2][3] += rise
        return self.pose

    def fold(self, u):
        """The knee gives first. Roll over one shoulder and let the free
        limbs fall a few frames behind. Blend in the joints' own frames to
        keep the lengths of the links throughout the transfer of weight.
        """
        old = self.pose
        self.pose = {}
        root = self.origin["Pelvis"]
        pivot = root + V((0.23, -0.221, -root.z + 0.243 * self.m.mass))
        slump = pulse(u, 0.48, 0.609, 0.746)
        self.relative("Pelvis", pivot, angles(4 + slump * 7, 39 if self.heavy else 58, 84 + slump * 7))
        self.pivot("Thorax", angles(11, -16, 9))
        self.pivot("Neck", angles(9 + 7 * slump, -9, 8))
        self.pivot("Skull", angles(-10 - 16 * slump, 5, -18))
        self.pivot("Jaw", angles(9 + 5 * slump))
        for s, side in SIDES:
            front = s > 0
            self.pivot("Thigh" + side, angles(-39 if front else 5, -17 if front else 4, -11 if front else 3))
            self.pivot("Shin" + side, angles(26 if front else -13, 5 * s, 5))
            self.pivot("Heel" + side, angles(-17 - 8 * slump, 5 * s, -2))
            self.pivot("Foot" + side, angles(55 + 18 * s, 4 * s, -12 * s))
            elbow = 34 if not self.runner else -41
            upper = -68 if not self.runner else 0
            self.pivot(
                "Arm" + side, angles(-52 if front else upper, -23 if front else 13, -23 if front else -6)
            )
            self.pivot("Forearm" + side, angles(-5 if front else elbow, -22 if front else -4, 2))
            if not self.runner:
                self.pivot("Palm" + side, angles(-5, -5 * s, s * 12))
                self.pivot("Mantle" + side, angles(13 + 12 * s, 0, 4 * s))
        if self.runner:
            for j in range(6):
                self.pivot(f"Tail{j}", angles(9 * sin(0.68 * j + slump) - 3, -3 - 3 * slump, 0))
        final = self.pose
        self.pose = {}
        for bone in self.bones:
            key = bone.name
            par = bone.parent
            local = old[par.name].inverted() @ old[key] if par else old[key]
            a = self.origin[key]
            if key in final:
                target = final[par.name].inverted() @ final[key] if par else final[key]
                delay = 0.086 if key.startswith(("Foot", "Heel", "Arm", "Palm", "Tail", "Forearm")) else 0.0
                amount = ramp(u, 0.19 + delay, 0.54 + delay)
                q = local.to_quaternion().slerp(target.to_quaternion(), amount)
                local = transform(a, q.to_matrix(), (local @ a).lerp(target @ a, amount))
            self.pose[key] = self.pose[par.name] @ local if par else local

    def mass_center(self):
        def p(name):
            return self.pose[name] @ self.origin[name]

        if "Mantle" in self.pose:
            return p("Mantle").lerp(p("Skull"), 0.63)
        return (
            p("Pelvis") * 0.32 + p("Thorax") * 0.21 + p("Neck") * 0.14 + (p("Shin.R") + p("Shin.L")) * 0.165
        )

    def action(self, clip, count):
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        self.rig.animation_data_create().action = action
        self.previous = {}
        self.plant_errors = []
        self.settle = None
        if clip == "Death" and self.floor is not None and self.m.kind != "sentry":
            self.evaluate(clip, count, count)
            self.settle = self.floor.resting_rotation(self.pose, self.mass_center())
            self.plant_errors = []
        for f in range(count + 1):
            self.evaluate(clip, f, count)
            if f == 0:
                first = self.pose.copy()
            if f == count and clip in LOOP:
                for name, matrix in self.pose.items():
                    assert max((a - b).length for a, b in zip(first[name], matrix)) < 0.00025, (clip, name)
            self.key(f + 1)
            for name in ("Gular", "Vesicle"):
                if name in self.pose:
                    bone = self.rig.pose.bones[name]
                    bone.scale = self.pose[name].to_scale()
                    bone.keyframe_insert(data_path="scale", frame=f + 1)
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for channel in bag.fcurves:
                        for k in channel.keyframe_points:
                            k.interpolation = "LINEAR"
        error = max(self.plant_errors, default=0)
        print(clip, count, "frames. Max plant error (mm)", round(1000 * error, 3), flush=True)
        assert error < 0.00015, (clip, error)
        return action


def bake(m, rig):
    player = Player(m, rig)
    kind = "bulwark" if m.kind == "rime" else m.kind
    counts = ACTIONS[kind].copy()
    if kind in GAITS:
        for clip, (index, _) in DIRECTIONS.items():
            if m.kind == "rime" and clip != "Walk":
                continue
            g = GAITS[kind][index]
            counts[clip] = g.frames
            m.signals[clip] = dict(speed=g.speed, stance=g.stance)
    return record(player, counts, LOOP)


def record(player, counts, loops):
    m, rig = player.m, player.rig
    scene = bpy.context.scene
    scene.render.fps = FPS
    m.signals["loop"] = [name for name in loops if name in counts]
    actions = {name: player.action(name, count) for name, count in counts.items()}
    rig.animation_data.action = actions["Idle"]
    scene.frame_start = 1
    scene.frame_end = counts["Idle"] + 1
    scene.frame_set(1)
    return {name: count / FPS for name, count in counts.items()}
