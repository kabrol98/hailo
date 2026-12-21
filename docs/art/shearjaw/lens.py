"""Cameras for the short and neutral motion study. Distances are in metres."""

from math import exp, pi, sin
from typing import NamedTuple

import motion
from forms import smooth
from mathutils import Vector as V


class View(NamedTuple):
    camera: V
    aim: V
    lens: float
    stop: float
    focus: float
    roll: float = 0.0


def bind_point(rig, bone_name, point):
    bone = rig.pose.bones[bone_name]
    return rig.matrix_world @ bone.matrix @ bone.bone.matrix_local.inverted() @ V(point)


def compose(shot, t, rig):
    """Track the eye for focus, and allow the animal to move within the frame."""
    f = shot.chart(t)
    name = shot.name
    head = rig.matrix_world @ rig.pose.bones["Eye0.R"].head
    muzzle = bind_point(rig, "Barrel", (0.478, 0, 1.151))
    base = rig.matrix_world.translation.copy()
    if shot.clip == "Pounce":
        base += motion.leap(f).origin
    elif shot.clip == "Ambush":
        base += motion.approach(f).origin

    def view(position, aim, lens, stop=2.7, target=None, roll=0):
        camera = V(position) + base
        subject = head if target is None else target
        return View(camera, V(aim) + base, lens, stop, (subject - camera).length, roll)

    if name == "scent":
        # Approach the primary eye obliquely, then drift off its sight line.
        q = smooth(t)
        origin = V((1.09, -0.94, 1.013)).lerp(V((1.79, -1.25, 0.915)), q)
        aim = head - base + V((0.022 + 0.006 * q, 0.041 + 0.062 * q, -0.005 - 0.046 * q))
        return view(origin, aim, 87 - 16 * q, 4.4, roll=-0.028 + 0.036 * t)
    if name == "cry":
        q = smooth(0.18 + 0.78 * t)
        pos = V((2.16, -3.92, 0.59)).lerp(V((3.43, -2.98, 0.792)), q)
        recoil = motion.pulse(f, 20, 28, 47)
        pos.z += 0.055 * recoil
        pos.y -= 0.286 * recoil
        return view(pos, (0.094, 0, 0.593 + 0.036 * recoil), 53.5 + 2.6 * t, 2.58)
    if name == "charge":
        # Pull focus to the bore before the shot. Plate springs take the kick.
        q = smooth(f / 6 + 1)
        kick = motion.pulse(f, 4.9, 6.8, 15)
        focus = head.lerp(muzzle, q)
        pos = V((1.16, -1.65, 1.42)).lerp(V((1.98, -1.11, 1.219)), t)
        pos.y -= kick * 0.04
        return view(
            pos,
            (0.252 + 0.072 * t, 0, 1.017 + 0.095 * q + 0.015 * kick),
            66,
            2.9,
            focus,
            -0.056 + 0.044 * t - 0.023 * kick,
        )
    if name == "chase":
        pos = V((2.4, -3.98, 0.642)).lerp(V((0.31, -4.39, 0.435)), t)
        pos.z += 0.031 * sin(f * pi / 9)
        return view(pos, (0.163 + 0.105 * t, 0, 0.609), 49, 2.82, roll=0.032 * sin(t * pi) - 0.025)
    if name == "coil":
        return view(
            (2.818 - 0.446 * t, -3.74 + 0.464 * t, 0.727 - 0.25 * t),
            (0.074, 0, 0.648 - 0.186 * smooth(t) + 0.081 * smooth((f - 24) / 4)),
            54 + 1.8 * t,
            2.49,
        )
    if name == "flight":
        pos = V((0.872, -4.73, 0.95)).lerp(V((2.49, -3.96, 0.618)), t)
        pos.y -= 0.186 * sin(t * pi)
        return view(
            pos,
            (-0.027 + 0.121 * t, 0, 0.636 - 0.15 * smooth((f - 47) / 11)),
            53,
            2.72,
            roll=0.045 * sin(t * pi),
        )
    if name == "brace":
        # Hand-held response follows palm contact. Damping is in chart time.
        u = f - 58
        hit = sin(u * 1.36) * exp(-u * 0.206)
        pos = V((2.221, -3.311, 0.394)).lerp(V((2.987, -3.13, 0.772)), smooth(t))
        pos.z += 0.051 * hit
        return view(
            pos,
            (0.171 - 0.08 * t, 0, 0.54 + 0.051 * t + 0.043 * hit),
            52.5 + 1.22 * t,
            2.54,
            roll=0.021 * hit,
        )
    if name in ("turn", "slash"):
        # One continuous move across the cut between the two matching poses.
        q = smooth((28 + t * 13 if name == "slash" else 28 * t) / 41)
        attack = 0 if name == "turn" else smooth((f - 5) / 6)
        pos = V((1.58, -0.51, 1.884)).lerp(V((1.147, -0.097, 1.63)), q)
        return view(
            pos,
            (0.18 + 0.045 * q, 0, 1.071 - 0.03 * attack),
            38 - 8 * q,
            3.85,
            roll=-0.025 + 0.056 * q - 0.105 * attack,
        )
    raise KeyError(name)


def reference(name, f):
    """Side dolly and a stationary 1.62 m player with a tracking tilt."""
    root = motion.leap(f).origin
    if name == "Track":
        return View(V((root.x, -4.63, 1.13)), V((root.x - 0.03, 0, 0.85 + 0.36 * root.z)), 52, 0, 4.63)
    if name == "Player":
        return View(V((2.24, 0, 1.62)), root + V((0.182, 0, 0.68)), 29, 0, 2.24)
    raise KeyError(name)
