"""World-space posing in metres. Bake each local transform onto the skeleton.

All times below are zero-based. One frame in the pose charts equals 1/48 s.
Pounce and Ambush include travel. The other clips are relative to the controller.
"""

import itertools
from dataclasses import dataclass, field, fields
from math import cos, pi, radians, sin, sqrt, tau

import bpy
from anatomy import HIP, SIDES
from forms import mix, smooth
from mathutils import Matrix
from mathutils import Vector as V
from timing import FPS, LENGTHS, SAMPLE_RATE, SUBSTEPS

# Two running strides. Brake on the last planted right foot, keeping it at
# the exact takeoff mark. In 5.22 frames 6 m/s falls to zero over 32.625 cm.
BRAKE_TIME = LENGTHS["Run"] * 0.29
BRAKE_DISTANCE = 3 * BRAKE_TIME / FPS
START = -4 - 36 * 6 / FPS - BRAKE_DISTANCE


def curve(f, *keys):
    for (a, x), (b, y) in itertools.pairwise(keys):
        if f <= b:
            return mix(x, y, smooth((f - a) / (b - a)))
    return keys[-1][1]


def pulse(f, start, peak, finish):
    return curve(f, (start, 0), (peak, 1), (finish, 0))


def angles(pitch=0, yaw=0, roll=0):
    return (
        Matrix.Rotation(radians(yaw), 3, "Z")
        @ Matrix.Rotation(radians(pitch), 3, "Y")
        @ Matrix.Rotation(radians(roll), 3, "X")
    )


def transform(p, rot, target):
    return Matrix.Translation(target) @ rot.to_4x4() @ Matrix.Translation(-p)


def solve(a, b, c, start, end, pole):
    """Fixed-length two-link chain, clamped to its reach sphere."""
    l, r = (b - a).length, (c - b).length
    d = (end - start).normalized()
    dist = min(l + r - 0.00025, max(abs(l - r) + 0.00025, (end - start).length))
    along = (l * l - r * r + dist * dist) / (2 * dist)
    offset = (V(pole) - d * d.dot(V(pole))).normalized()
    return start + d * along + offset * sqrt(max(0, l * l - along * along)), start + d * dist


@dataclass
class Limb:
    foot: V = field(default_factory=V)
    heel: float = 0
    toe: float = 0
    wrist: V = field(default_factory=V)
    pitch: float = 0
    turn: float = 0
    twist: float = 0
    curl: float = 0
    fan: float = 0
    elbow: float = 0.54
    splay: float = 0
    dip: float = 0


@dataclass
class Pose:
    origin: V = field(default_factory=V)
    hip: V = field(default_factory=V)
    pelvis: float = 0
    lean: float = 0
    sway: float = 0
    roll: float = 0
    nod: float = 0
    look: float = 0
    cant: float = 0
    jaw: float = 4
    flare: float = 0
    recoil: float = 0
    stow: float = 0
    blink: tuple = (0, 0, 0)
    gaze: float = 0
    lids: float = 0.28
    ribs: float = 0
    flare_nose: float = 0
    throat: float = 0
    curl: float = 0
    tongue_side: float = 0
    shell_lag: float = 0
    limbs: dict = field(default_factory=lambda: {s: Limb() for s, _ in SIDES})


def stance(f):
    p = Pose()
    beat = tau * f / LENGTHS["Idle"]
    breath = sin(beat - 0.34) + 0.21 * sin(2 * beat + 0.2)
    focus = curve(f, (0, 0), (28, 0), (42, 1), (68, 0.96), (82, -0.38), (119, -0.46), (138, 0))
    p.hip = V((-0.034 + 0.011 * breath, 0.053 + 0.014 * sin(beat), 0.022 + 0.016 * breath))
    p.pelvis = -6.5 + 2 * sin(beat)
    p.lean = -1.8 - 1.65 * breath
    p.sway = -2.1 + 1.8 * focus + 0.68 * sin(beat)
    p.roll = -2.3 + 1.2 * sin(beat + 0.7)
    p.nod = 3.2 + 0.92 * breath - 4.2 * focus + 2 * pulse(f, 88, 109, 128)
    p.look = -6.4 + 17 * focus + 1.15 * sin(beat)
    p.cant = 0.7 + 5 * focus
    p.jaw = 5.1 + 1.1 * sin(beat - 0.8) + 5.3 * pulse(f, 65, 81, 104)
    p.gaze = 9 * pulse(f, 24, 29, 43) - 10 * pulse(f, 63, 68, 83) + 7 * pulse(f, 111, 119, 126)
    p.blink = tuple(
        max(pulse(f, 51 - i, 54 - i, 58 - i), pulse(f, 134 - i, 136 - i, 142 - i)) for i in range(3)
    )
    p.lids = 0.31 + 0.12 * focus + 0.05 * breath
    p.flare = 1.3 * breath + 4 * pulse(f, 22, 33, 55)
    for s, leg in p.limbs.items():
        leg.foot = V((0.157 * s - 0.013, 0.034 * s, 0))
        leg.heel = -7 * s
        if s < 0:
            leg.wrist = V((-0.022 + 0.023 * sin(beat - 0.4), -0.08, 0.085 + 0.023 * breath))
            leg.pitch = 12
            leg.turn = -6
            leg.twist = -36
            leg.fan = 10
            leg.curl = 28 + 13 * pulse(f, 20, 36, 62)
        else:
            leg.wrist = V((0.078 + 0.016 * sin(beat), 0.029, 0.012 + 0.008 * breath))
            leg.pitch = -5
            leg.turn = 7
            leg.twist = 8
            leg.fan = 6
            leg.curl = 19 + 6 * breath
    return p


def locomotion(f, run):
    p = Pose()
    length, speed, contact = (18, 6.0, 0.29) if run else (28, 2.4, 0.51)
    span = speed * length / FPS
    phase = f / length
    beat = phase * tau
    switch = cos(beat - pi * contact)
    bob = cos(beat * 2 - tau * contact)
    p.hip = V(
        (
            0.001,
            -(0.027 if run else 0.052) * switch,
            (-0.054 if run else -0.025) - (0.059 if run else 0.025) * bob,
        )
    )
    p.pelvis = (8 if run else 5) * sin(beat - pi * contact)
    p.sway = -0.88 * p.pelvis
    p.lean = (4 if run else 2) + 2.1 * sin(beat * 2)
    p.roll = -4 * switch
    p.nod = -3.9 - p.lean + 0.78 * sin(beat * 2)
    p.look = -0.71 * p.sway
    p.cant = -0.54 * p.roll
    p.flare = -3 - 2.6 * bob
    p.jaw = 10 - 3 * sin(beat * 2 + 0.37)
    for s, leg in p.limbs.items():
        u = (phase + (0.5 if s > 0 else 0)) % 1
        swing = max(0, (u - contact) / (1 - contact))
        # The support foot goes backwards by speed * dt with no easing.
        # Hermite swing keeps the same velocity through lift and touchdown.
        x = span * (contact * 0.5 - u + smooth(swing))
        arc = sin(pi * swing) ** 2
        leg.foot = V(
            (x, 0.02 * s + s * 0.072 * arc, arc * (0.17 if run else 0.106) + (0.00093 if run else 0.0))
        )
        leg.heel = (28 - 67 * smooth((swing - 0.19) / 0.43)) * arc - 49 * x
        leg.toe = (38 if run else 22) * arc * sin(pi * (swing + 0.16))
        drive = -sin((u - 0.5 * contact) * tau)
        leg.wrist = V(
            (
                drive * (0.316 if run else 0.189) - 0.086,
                s * (0.072 + 0.044 * drive**2),
                0.092 + (0.18 if run else 0.106) * drive**2,
            )
        )
        leg.pitch = -drive * 23 + 10
        leg.turn = 9 * s
        leg.twist = 15 * s
        leg.curl = 24 - 20 * drive + 6 * sin(tau * u - 0.62)
        leg.elbow = 0.64
    return p


def gather(f):
    """Lower into the next bound without slipping out of the sprint cycle."""
    p = locomotion(f, True)
    p.hip += V((-0.042, 0, -0.114))
    p.lean += 3.5
    p.nod -= 5.5
    p.jaw = 0.95
    p.lids = 0.53
    p.flare = 11 + sin(tau * f / LENGTHS["Gather"]) * 1.65
    for s, limb in p.limbs.items():
        limb.wrist.x = limb.wrist.x * 0.51 - 0.062
        limb.wrist.y += s * 0.089
        limb.wrist.z = limb.wrist.z * 0.4 - 0.044
        limb.elbow += 0.39
        limb.pitch -= 26
        limb.curl += 13
        limb.splay = 0.119
        limb.foot.z = (limb.foot.z - 0.00093) * 0.71 + 0.00093
        limb.heel *= 0.83
        limb.toe *= 0.66
    return p


def blend_pose(a, b, t):
    """Interpolate targets before solving joints. Do not blend baked rotations."""
    for attr in fields(a):
        k = attr.name
        x, y = getattr(a, k), getattr(b, k)
        if k == "limbs":
            for s in x:
                blend_pose(x[s], y[s], t)
        elif k == "blink":
            a.blink = tuple(mix(i, j, t) for i, j in zip(x, y))
        else:
            setattr(a, k, mix(x, y, t))
    return a


def approach(f):
    """A continuous sprint, weight transfer, launch and recovery."""
    if f >= 42:
        return leap(f - 34)
    p = blend_pose(locomotion(f, True), gather(f), smooth((f - 24) / 11))
    p.limbs[-1].foot.y += 0.02 * smooth((f - 25) / 11)
    if f < 36:
        p.origin.x = START + f * 6 / FPS
        return p
    # Swing the left paw through. The right stays fixed while the centre
    # of mass moves ahead of the hocks and the forelimbs take the weight.
    p = blend_pose(p, leap(8, False), smooth((f - 36) / 6))
    residual = BRAKE_DISTANCE * (1 - min(1, (f - 36) / BRAKE_TIME)) ** 2
    p.origin.x = -4 - residual
    p.limbs[-1].foot.x = residual
    p.limbs[-1].foot.y = 0
    p.limbs[-1].heel = -49 * residual * 0.83
    return p


def fire(f):
    p = stance(0)
    tense = pulse(f, 0, 5, 9)
    kick = pulse(f, 5, 7, 14)
    return_spring = pulse(f, 11, 15, 21)
    p.recoil = kick - 0.14 * return_spring
    p.hip += V((-0.069 * kick, 0, -0.065 * tense - 0.048 * kick))
    p.lean += 4 * tense - 7 * kick + 1.4 * return_spring
    p.nod += 2 * tense + 5 * kick
    p.flare += 11 * tense + 5 * kick
    p.jaw += 5 * tense + 7 * kick
    p.blink = tuple(0.89 * pulse(f, 5 - i * 0.4, 7, 12) for i in range(3))
    p.lids += 0.18 * tense
    for s, leg in p.limbs.items():
        leg.wrist += V((-0.05 * kick, 0.012 * s * tense, 0.021 * kick))
        leg.curl += 12 * kick
    return p


def recoil(f):
    p = stance(0)
    jolt = pulse(f, 0, 3, 12)
    lag = pulse(f, 3, 7, 16)
    p.hip += V((-0.08 * jolt, 0.065 * jolt, -0.043 * lag))
    p.sway += 8 * jolt
    p.roll += 10 * jolt
    p.nod += -11 * jolt + 6 * lag
    p.look += 12 * lag
    p.flare -= 9 * lag
    p.cant += 8 * pulse(f, 2, 6, 15)
    p.jaw += 19 * lag
    p.blink = (jolt, jolt, jolt)
    for s, leg in p.limbs.items():
        leg.wrist += V((-0.11 * jolt, s * 0.082 * jolt, 0.092 * lag))
    return p


def swipe(f):
    p = stance(0)
    draw = pulse(f, 0, 6, 11)
    cut = pulse(f, 5, 11, 19)
    follow = pulse(f, 10, 15, 24)
    p.hip += V((0.175 * cut - 0.061 * draw, -0.034 * draw + 0.061 * follow, -0.135 * follow - 0.05 * draw))
    p.sway += -16 * draw + 23 * cut + 9 * follow
    p.roll += 11 * draw - 8 * cut - 6 * follow
    p.lean += -4 * draw + 10 * follow
    p.look += -p.sway * 0.48
    p.nod += -7 * follow - 4 * cut
    p.jaw += 32 * cut + 9 * follow
    p.flare += 9 * draw - 5 * follow
    for leg in p.limbs.values():
        leg.splay = 0.15 * follow
    leg = p.limbs[-1]
    leg.wrist += V(
        (
            -0.31 * draw + 0.79 * cut + 0.28 * follow,
            -0.13 * draw + 0.26 * cut + 0.21 * follow,
            0.485 * draw + 0.243 * cut - 0.025 * follow,
        )
    )
    leg.pitch += -65 * draw - 68 * cut - 28 * follow
    leg.twist += -49 * cut
    leg.turn += 31 * cut + 48 * follow
    leg.fan += 8 * cut
    leg.curl -= 47 * draw + 46 * cut - 7 * follow
    p.limbs[1].wrist += V((-0.234 * cut, 0.127 * cut, 0.159 * cut))
    return p


def leap(f, travel=True):
    p = Pose()
    c = lambda *keys: curve(f, *keys)
    t = max(0, min(30, f - 28)) / FPS
    height = 5 * t - 8 * t * t
    if travel:
        p.origin = V(((t - 0.625) * 6.4, 0, height))
    coil = c((0, 0), (9, 0), (24, 1), (31, 0))
    push = pulse(f, 23, 30, 38)
    air = c((28, 0), (37, 1), (46, 1), (58, 0))
    reach = c((32, 0), (42, 1), (47, 1), (58, 0))
    hit = pulse(f, 55, 64, 81)
    recover = pulse(f, 67, 79, 92)
    p.hip = V(
        (
            -0.156 * coil + 0.083 * push + 0.22 * hit - 0.021 * recover,
            0.024 * coil - 0.078 * hit,
            -0.293 * coil + 0.046 * push + 0.042 * air - 0.239 * hit + 0.025 * recover,
        )
    )
    p.pelvis = -6 * coil + 6 * air - 7 * hit
    p.lean = 5 * coil - 6 * push + 6.2 * air + 13 * hit - 2 * recover
    p.sway = 4 * coil - 7 * air + 9 * hit
    p.roll = -4 * coil + 5 * air + 12 * hit
    p.nod = -5 * coil + 4 * push - 14 * air - 7 * hit
    p.look = -p.sway * 0.52
    p.cant = -p.roll * 0.57
    p.jaw = c((0, 4), (18, 1), (26, 3), (34, 42), (44, 36), (54, 29), (62, 13), (70, 2), (83, 7), (96, 4))
    p.flare = 9 * coil - 5 * air + 12 * hit
    p.blink = tuple(0.86 * pulse(f, 55 - i, 59 - i, 65 - i) for i in range(3))
    p.lids = 0.29 + 0.17 * coil - 0.24 * air
    for s, leg in p.limbs.items():
        delay = 5 if s > 0 else 0
        trail = c((28, 0), (38, 1), (43 + delay, 1), (58 + delay, 0))
        leg.foot = V((-(0.772 - 0.055 * s) * trail, s * 0.115 * trail, (0.445 + 0.123 * s) * trail))
        leg.heel = 66 * trail - 36 * coil + 8 * hit
        leg.toe = 116 * trail**1.7
        brace = c((49, 0), (58, 1), (66, 1), (81, 0)) if s < 0 else 0
        sweep = pulse(f, 44, 59, 77) if s > 0 else 0
        leg.wrist = V(
            (
                (0.421 - 0.018 * (s > 0)) * reach - 0.242 * coil - 0.42 * sweep,
                s * (0.048 * reach + 0.081 * coil + 0.269 * sweep),
                (0.442 + 0.234 * s) * reach
                + 0.393 * sweep
                - 0.049 * coil
                + 0.053 * pulse(f, 65, 74, 82)
                + 0.017,
            )
        )
        leg.elbow = 0.54 + 0.27 * coil
        leg.dip = 1.25 * reach if s < 0 else 0
        leg.wrist = leg.wrist.lerp(V((0.132, 0.017, -0.167)), brace)
        leg.pitch = -62 * reach - 32 * coil - 66 * brace + 43 * sweep
        leg.twist = s * (8 * coil + 17 * reach + 28 * sweep)
        leg.turn = s * (11 * coil + 7 * reach - 7 * brace)
        leg.curl = 17 * coil - 29 * reach - 23 * brace + 11 * sweep
        leg.fan = 9 * reach + 5 * brace
    return p


def alert(f):
    """Catch a scent, lean into the screech, snap the jaws and listen."""
    p = stance(0)
    listen = pulse(f, 0, 10, 22)
    draw = pulse(f, 9, 20, 28)
    cry = curve(f, (20, 0), (27, 1), (33, 0.94), (40, 1), (52, 0))
    shake = sin(0.94 * (f - 27)) * pulse(f, 25, 33, 47)
    snap = pulse(f, 43, 51, 60)
    listen_again = pulse(f, 51, 60, 72)
    p.hip += V(
        (
            0.025 * listen - 0.096 * draw + 0.088 * cry + 0.031 * snap,
            -0.047 * listen + 0.019 * cry,
            -0.152 * draw - 0.037 * cry - 0.116 * snap,
        )
    )
    p.sway += -2 * listen + 6 * draw - 1.7 * cry
    p.roll += -3.5 * listen + 3 * cry
    p.lean += -3 * listen + 8 * draw - 2 * cry + 4 * snap
    p.nod += -3 * listen - 3 * draw - 13 * cry + 0.94 * shake + 4 * snap
    p.cant += 4 * listen - 4 * draw + 1.7 * shake + 3 * listen_again
    p.look += -3 * listen + 6 * draw + 6 * cry + 9 * listen_again
    p.jaw += 2 * listen + 35 * cry + 2.4 * shake + 2 * listen_again
    p.gaze += -4 * listen + 5 * listen_again
    p.flare += -5 * listen + 5 * draw + 14 * cry + 1.2 * shake - 2 * snap
    p.lids += 0.17 * draw - 0.17 * cry + 0.16 * snap
    p.blink = tuple(
        max(0.84 * pulse(f, 16 - i, 19 - i, 23 - i), pulse(f, 48 - i, 51 - i, 55 - i)) for i in range(3)
    )
    for s, leg in p.limbs.items():
        leg.wrist += V(
            (
                0.027 * listen - 0.158 * draw + 0.091 * cry + 0.062 * snap,
                s * (0.027 * draw + 0.16 * cry),
                0.046 * draw + (0.132 - 0.032 * s) * cry + 0.076 * snap,
            )
        )
        leg.splay = 0.15 * draw + 0.08 * snap
        leg.elbow += 0.2 * snap
        leg.pitch -= 23 * cry
        leg.curl += 12 * draw - 17 * cry
        leg.fan += 6 * cry
    return p


def collapse(f):
    """Forearm catches the torso first. The hips follow and the head settles last."""
    p = stance(0)
    stagger = pulse(f, 0, 5, 16)
    twist = pulse(f, 2, 11, 25)
    drop = curve(f, (4, 0), (13, 0.18), (19, 0.63), (23, 1), (27, 0.91), (34, 1))
    fall = curve(f, (7, 0), (13, 0.23), (20, 1))
    settle = curve(f, (6, 0), (18, 0.86), (28, 1.0))
    p.hip = p.hip.lerp(V((-0.192, 0.065, -0.545)), drop)
    p.hip.x -= 0.083 * stagger + 0.042 * twist
    p.hip.y += 0.06 * twist
    p.hip.z += 0.026 * stagger
    p.pelvis += 9 * twist + 4 * fall
    p.sway += 12 * stagger - 7 * twist - 5 * fall
    p.lean += -7 * stagger + 6 * twist + 4.0 * drop
    p.roll += -9 * stagger + 14 * twist + 5 * drop
    p.nod += -16 * stagger + 4 * twist - 1 * pulse(f, 16, 22, 28) + 0.77 * settle - 10.4 * drop
    p.cant += 6 * twist + 16 * settle
    p.look += 14 * stagger + 14 * settle
    p.flare += 8 * stagger + 12 * settle + 7 * pulse(f, 20, 24, 32)
    p.jaw += 23 * pulse(f, 1, 9, 21) + 12 * pulse(f, 21, 26, 36) + 5 * settle
    p.blink = tuple(curve(f, (0, 0), (3, 1), (9, 0.12), (21 + i, 1)) for i in range(3))
    for s, leg in p.limbs.items():
        slip = curve(f, (6 if s > 0 else 12, 0), (23 + s * 2, 1))
        reach = curve(f, (4 + s * 2, 0), (17 + s * 2, 1))
        swing = pulse(f, 5, 13, 24) if s > 0 else 0
        kick = pulse(f, 21, 27, 38) if s > 0 else 0
        leg.foot = leg.foot.lerp(V((-0.38 + 0.118 * s, s * 0.103, -0.0045)), slip)
        leg.foot.z += 0.12 * swing + 0.102 * kick + 0.01 * slip * (1 - slip)
        leg.foot.x -= 0.077 * kick
        leg.heel = mix(leg.heel, -65, slip) + 26 * swing + 14 * kick
        leg.toe = -7 * slip + 16 * kick
        leg.splay = slip
        leg.wrist = leg.wrist.lerp(V((-0.115 + 0.186 * s, 0.194 * s, -0.167)), reach)
        leg.wrist.z += 0.123 * stagger + 0.004 * pulse(f, 18, 22, 30)
        leg.wrist.x += 0.082 * pulse(f, 11, 17, 26)
        leg.wrist.y += 0.069 * s * twist
        leg.pitch = mix(leg.pitch, -69, reach) + 5 * settle
        leg.turn = mix(leg.turn, 27 * s, reach) + 16 * s * settle
        leg.twist = mix(leg.twist, 3 * s, reach) - 13 * s * settle
        leg.curl = mix(leg.curl, -20, reach) + 12 * stagger + 6 * pulse(f, 23, 27, 39) + 8 * settle
        leg.fan = 5 * reach
        leg.elbow += 1.05 * fall
    return p


def guard(f):
    """Rock back onto the hocks at arm's length to keep the player in sight."""
    p = Pose()
    phase = tau * f / LENGTHS["Guard"]
    breath = sin(phase) + 0.21 * sin(phase * 2)
    test = pulse(f, 8, 21, 38)
    p.hip = V((-0.208 + 0.018 * breath + 0.032 * test, 0.026 + 0.025 * cos(phase), 0.009 + 0.021 * breath))
    p.pelvis = -5 + 3 * sin(phase - 0.8)
    p.sway = 4 * cos(phase) + 2 * test
    p.roll = 2.0 + 3 * sin(phase - 0.26)
    p.lean = -20 + 2.8 * breath
    p.nod = -18 - 1.4 * breath - 3 * test
    p.cant = -0.7 * p.roll + 4 * pulse(f, 40, 53, 85)
    p.look = -p.sway + 1.4 * sin(phase * 2)
    p.jaw = 11 + 3 * sin(phase - 0.29) + 9 * test + 3 * pulse(f, 42, 53, 69)
    p.flare = 7 + 2 * breath + 5 * test
    p.stow = 1.0
    p.blink = tuple(pulse(f, 65 - i, 68 - i, 72 - i) for i in range(3))
    for s, leg in p.limbs.items():
        leg.foot = V((0.115 * s - 0.077, 0.042 * s, 0))
        leg.heel = -9 - 8 * s
        leg.splay = 0.093
        leg.wrist = V(
            (
                -0.133 + 0.124 * s + 0.025 * sin(phase),
                0.177 * s + 0.027 * sin(phase),
                0.311 + 0.125 * s + 0.033 * breath + 0.094 * test * (s < 0),
            )
        )
        leg.pitch = -19 - 17 * s + 5 * breath
        leg.twist = 28 * s
        leg.turn = 8 * s
        leg.curl = 11 + 10 * s - 14 * test
        leg.fan = 7
        leg.elbow = 1.17
    return p


def rake(f):
    """At contact range lead with an upward claw across the player's guard."""
    p = guard(0)
    wind = pulse(f, 0, 5, 11)
    hit = pulse(f, 4, 10, 17)
    drag = pulse(f, 8, 15, 24)
    p.hip += V(
        (
            -0.043 * wind + 0.082 * hit + 0.078 * drag,
            -0.041 * wind + 0.046 * drag,
            -0.092 * wind + 0.027 * hit - 0.049 * drag,
        )
    )
    p.lean += 5 * wind - 6 * hit + 6 * drag
    p.sway += -21 * wind + 18 * hit + 14 * drag
    p.roll += 6 * wind - 12 * hit + 1 * drag
    p.look -= 0.75 * p.sway
    p.nod += 6 * wind + 3 * hit - 6 * drag
    p.jaw += 22 * hit + 5 * drag
    p.flare += 8 * wind + 7 * hit
    arm = p.limbs[-1]
    arm.wrist += V(
        (
            -0.181 * wind + 0.37 * hit + 0.301 * drag,
            -0.083 * wind + 0.177 * hit + 0.315 * drag,
            0.22 * wind + 0.821 * hit + 0.212 * drag,
        )
    )
    # Sweep across the sight line after the initial forward extension.
    arm.wrist += V((0.125, 0.345, -0.012)) * pulse(f, 5, 11.6, 17.6)
    arm.pitch -= 24 * wind + 85 * hit + 44 * drag
    arm.turn += 16 * hit + 24 * drag
    arm.twist -= 38 * hit
    arm.fan += 12 * hit
    arm.curl -= 16 * wind + 44 * hit - 24 * pulse(f, 11, 16, 23)
    arm.elbow += 0.4 * hit
    p.limbs[1].wrist += V((-0.24 * hit, 0.14 * hit, -0.169 * hit))
    return p


def sample(name, f):
    if name == "Ambush":
        return approach(f)
    if name == "Guard":
        return guard(f)
    if name == "Rake":
        return rake(f)
    if name == "Alert":
        return alert(f)
    if name == "Death":
        return collapse(f)
    if name == "Idle":
        return stance(f)
    if name == "Walk":
        return locomotion(f, False)
    if name == "Run":
        return locomotion(f, True)
    if name == "Gather":
        return gather(f)
    if name == "Swipe":
        return swipe(f)
    if name == "Shoot":
        return fire(f)
    if name == "Hit":
        return recoil(f)
    if name == "Leap":
        return leap(f + 28, False)
    if name == "Land":
        return leap(f + 58, False)
    if name == "Pounce":
        return leap(f)
    raise ValueError(name)


def respiration(p, name, f):
    """A scent, an intake and a call have different pressure curves.

    The throat leads the jaw. The tongue lags it and recoils on closing.
    Keep the ballistic in-place and travelling clips identical.
    """
    if name == "Ambush":
        if f < 42:
            respiration(p, "Run", f)
            fade = 1 - smooth((f - 36) / 6)
            next_pose = leap(f - 34, False)
            respiration(next_pose, "Pounce", f - 34)
            for k in ("ribs", "throat", "flare_nose", "shell_lag", "curl", "tongue_side"):
                setattr(p, k, mix(getattr(next_pose, k), getattr(p, k), fade))
            return
        f -= 34
        name = "Pounce"
    if name == "Leap":
        f += 28
        name = "Pounce"
    if name == "Land":
        f += 58
        name = "Pounce"
    t = tau * f / LENGTHS[name]
    opening = smooth((p.jaw - 8) / 26)
    flutter = 0.0
    if name == "Idle":
        scent = pulse(f, 16, 26, 33) + 0.79 * pulse(f, 33, 37, 49) + 0.37 * pulse(f, 72, 78, 91)
        p.ribs = 0.89 * sin(t - 0.46) + 0.125 * sin(2 * t + 0.36)
        p.flare_nose = 0.71 * scent + 0.27 * p.ribs
        p.throat = 0.36 * p.ribs + 0.52 * scent - 0.42 * pulse(f, 86, 93, 106)
    elif name == "Alert":
        intake = pulse(f, 9, 19, 28)
        call = pulse(f, 16, 24, 42)
        flutter = pulse(f, 22, 29, 47) * sin(f * 1.34)
        p.ribs = 0.91 * intake - 0.64 * pulse(f, 21, 39, 59)
        p.flare_nose = 0.88 * intake + 0.69 * pulse(f, 0, 6, 12) + 0.52 * opening
        p.throat = call + 0.11 * flutter + 0.39 * pulse(f, 39, 46, 54) - 0.33 * pulse(f, 46, 50, 62)
        p.shell_lag = 2.1 * pulse(f, 17, 26, 43) * sin(0.52 * f)
    elif name == "Guard":
        p.ribs = 0.59 * sin(t - 0.51) + 0.23 * sin(2 * t)
        p.throat = 0.39 * p.ribs + 0.3 * pulse(f, 8, 19, 33)
        p.flare_nose = 0.33 * p.ribs + 0.71 * pulse(f, 5, 12, 26)
        p.shell_lag = 1.38 * sin(t - 0.9)
    elif name in ("Walk", "Run", "Gather"):
        p.ribs = 0.38 * sin(t - 0.58)
        p.throat = 0.18 + 0.24 * sin(t * 2)
        p.flare_nose = 0.34 + 0.3 * sin(t - 0.2)
        p.shell_lag = (2.4 if name == "Walk" else 5.8) * sin(t - 0.79)
    elif name == "Pounce":
        load = pulse(f, 3, 19, 29)
        p.ribs = 0.69 * load - 0.49 * pulse(f, 23, 33, 54)
        p.throat = 0.66 * pulse(f, 17, 29, 48) + 0.36 * pulse(f, 55, 65, 72)
        p.flare_nose = 0.74 * load + 0.64 * opening
        p.shell_lag = 3.7 * pulse(f, 54, 61, 78) * sin(0.59 * f)
    elif name == "Death":
        p.ribs = -0.47 * smooth((f - 9) / 19)
        p.throat = 0.49 * pulse(f, 1, 7, 17)
    else:
        p.ribs = 0.41 * sin(t)
        p.throat = 0.52 * opening
        p.flare_nose = 0.43 * opening
    p.curl = opening * (0.68 + 0.28 * sin(2 * t + 0.38) + 0.17 * flutter)
    p.tongue_side = opening * sin(t - 0.31)


class Animator:
    def __init__(self, rig):
        self.rig = rig
        self.bones = rig.data.bones
        self.origin = {b.name: b.head_local.copy() for b in self.bones}
        self.pose = {}
        self.previous = {}
        self.plant_errors = []

    def set_link(self, name, p, q):
        rest = self.bones[name]
        rot = (rest.tail_local - rest.head_local).rotation_difference(q - p).to_matrix()
        self.pose[name] = transform(rest.head_local, rot, p)

    def pivot(self, name, rot, offset=None):
        parent = self.bones[name].parent.name
        a = self.origin[name]
        self.pose[name] = self.pose[parent] @ transform(a, rot, a if offset is None else a + offset)

    def skull(self, p):
        self.pivot("Neck", angles(p.nod * 0.43, p.look * 0.46))
        self.pivot("Skull", angles(p.nod * 0.57, p.look * 0.54, p.cant))
        self.pivot("Jaw", angles(max(0.18, p.jaw)))
        self.pivot("Gular", angles(), V((0.006, 0, -0.023)) * p.throat)
        self.pivot(
            "Tongue", angles(-7.8 * p.curl, 2.35 * p.tongue_side), V((0.007 * p.curl, 0, 0.0016 * p.curl))
        )
        self.pivot("Curl", angles(-12 * p.curl, 3.4 * p.tongue_side, 5.3 * p.tongue_side))
        # The trunnion counters torso pitch. Recoil runs on its own slide.
        self.pivot(
            "Cradle", angles(mix(-0.85 * p.lean, -9, p.stow) - 4 * p.recoil, -0.76 * p.sway, -0.82 * p.roll)
        )
        self.pivot("Barrel", angles(), V((-0.065 * p.recoil, 0, 0)))
        for s, key in SIDES:
            self.pivot("Ala" + key, angles(), V((0, s * 0.0016, 0.004)) * p.flare_nose)
            self.pivot("Flank" + key, angles(), V((0.002, s * 0.018, -0.012)) * p.ribs)
            self.pivot(
                "Scute" + key, angles(0.44 * p.flare + s * p.shell_lag, 0, -s * p.flare - 0.52 * p.shell_lag)
            )
            for i in range(3):
                suffix = str(i) + key
                look = 1.0 if i == 0 else 0.56
                self.pivot("Eye" + suffix, angles(-1.4, p.gaze * look - s * (6 if i == 0 else 3)))
                for lid, pitch in [("Upper", 0.45), ("Lower", -0.52)]:
                    name = lid + suffix
                    axis = self.bones[name].tail_local - self.origin[name]
                    squint = p.lids * (1 if lid == "Upper" else 0.37)
                    blink = mix(squint, 1.02, p.blink[i])
                    self.pivot(name, Matrix.Rotation(pitch * s * blink, 3, axis))

    def leg(self, p, s, key, limb):
        thigh, shin, heel, foot = [name + key for name in ("Thigh", "Shin", "Heel", "Foot")]
        a, b, c, d = (self.origin[k] for k in (thigh, shin, heel, foot))
        start = self.pose["Pelvis"] @ a
        ankle = d + p.origin + limb.foot - V((0, 0, 0.0027))
        rot = angles(limb.heel)
        end = ankle - rot @ (d - c)
        axis = end - start
        knee = V((-axis.z, s * 0.124, axis.x)).lerp(V((0.13, s, 0.13)), limb.splay)
        k, h = solve(a, b, c, start, end, knee)
        self.set_link(thigh, start, k)
        flex = smooth(0.31 - 0.71 * (k - start).normalized().dot((h - k).normalized()))
        self.pivot("Vastus" + key, angles(), V((0.008, s * 0.014, 0.012)) * flex)
        self.set_link(shin, k, h)
        self.pose[heel] = transform(c, rot, h)
        self.pose[foot] = transform(d, angles(limb.toe), self.pose[heel] @ d)
        if abs(limb.foot.z) < 0.001:
            self.plant_errors.append(((self.pose[foot] @ d) - ankle).length)

    def arm(self, p, s, key, limb):
        arm, fore, palm = [name + key for name in ("Arm", "Forearm", "Palm")]
        a, b, c = (self.origin[k] for k in (arm, fore, palm))
        start = self.pose["Thorax"] @ a
        end = c + p.origin + limb.wrist
        e, w = solve(a, b, c, start, end, (-0.96, s * limb.elbow, -0.29 - limb.dip))
        self.set_link(arm, start, e)
        flex = smooth(0.41 - 0.76 * (e - start).normalized().dot((w - e).normalized()))
        self.pivot("Biceps" + key, angles(), V((0.016, s * 0.009, 0.01)) * flex)
        self.set_link(fore, e, w)
        self.pose[palm] = transform(c, angles(limb.pitch, limb.turn, limb.twist), w)
        for i in (-1, 0, 1):
            curl = limb.curl * (1 + 0.17 * i)
            self.pivot(f"Digit{i}" + key, angles(curl, s * i * limb.fan * 0.44, s * i * limb.fan))
            self.pivot(f"Tip{i}" + key, angles(0.73 * curl))

    def evaluate(self, p):
        self.pose = {"Pelvis": transform(V(HIP), angles(0, p.pelvis), V(HIP) + p.hip + p.origin)}
        self.pivot("Thorax", angles(p.lean, p.sway - p.pelvis, p.roll))
        self.skull(p)
        for s, key in SIDES:
            self.leg(p, s, key, p.limbs[s])
            self.arm(p, s, key, p.limbs[s])
        assert len(self.pose) == len(self.bones)
        return self.pose

    def key(self, frame):
        for bone in self.rig.pose.bones:
            rest = bone.bone.matrix_local
            parent = bone.parent
            mat = self.pose[bone.name]
            if parent:
                mat = self.pose[parent.name].inverted() @ mat
            local = rest.inverted() @ mat @ rest
            q = local.to_quaternion()
            # Adjacent keys must stay in the same quaternion hemisphere.
            if bone.name in self.previous and q.dot(self.previous[bone.name]) < 0:
                q.negate()
            self.previous[bone.name] = q
            bone.location = local.translation
            bone.rotation_quaternion = q
            for channel in ("location", "rotation_quaternion"):
                bone.keyframe_insert(data_path=channel, frame=frame)

    def bake(self, clip):
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        self.rig.animation_data_create().action = action
        self.previous = {}
        self.plant_errors = []
        for f in range(LENGTHS[clip] * SUBSTEPS + 1):
            pose = sample(clip, f / SUBSTEPS)
            respiration(pose, clip, f / SUBSTEPS)
            self.evaluate(pose)
            self.key(f + 1)
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for fc in bag.fcurves:
                        for key in fc.keyframe_points:
                            key.interpolation = "LINEAR"
        assert max(self.plant_errors, default=0) < 0.0001, clip + " exceeds leg reach"
        print(
            "Action",
            clip,
            "frames",
            list(action.frame_range),
            "max plant error (mm)",
            round(max(self.plant_errors, default=0) * 1000, 2),
            flush=True,
        )
        return action


def bake(rig):
    scene = bpy.context.scene
    scene.render.fps = SAMPLE_RATE
    animator = Animator(rig)
    actions = {name: animator.bake(name) for name in LENGTHS}
    rig.animation_data.action = actions["Pounce"]
    scene.frame_start = 1
    scene.frame_end = LENGTHS["Pounce"] * SUBSTEPS + 1
    scene.frame_set(1)
    return actions
