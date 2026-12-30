"""The Brood Mother's part in the waking cutscene: one 27 s performance.

    blender -b --disable-autoexec BroodMother.blend --python-exit-code 1 \\
        -P docs/art/thorn/brood_scene.py -- build/brood
    $GODOT --headless --script docs/art/thorn/brood_scene.gd

BroodMother.blend is in the art archive (creatures/BroodMother). Its mesh and
skeleton stay as they are, so the game keeps its brood_mother.scn. Only the
tracks go to assets/cutscene/brood_wakes.res.

World space, metres: she sleeps at the origin facing +X, the player comes to
MARK and lies at FLOOR after the slam. Travel is in the Root bone. BEATS is
what the scene script (scripts/cutscene/brood_wakes.gd) times itself by.
"""

import json
import struct
import sys
from math import cos, exp, pi, sin, tau
from pathlib import Path
from types import SimpleNamespace

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "shearjaw")]
from apex_motion import Apex
from mathutils import Matrix
from mathutils import Vector as V
from motion import angles, solve
from performance import FPS, axis
from tissue import SIDES, UP

LENGTH = 27.2
FRAMES = round(LENGTH * FPS)
MARK = 9.3
FLOOR = 15.4
BEATS = dict(
    eye=6.9, eyes=8.1, lift=8.7, hook=9.9, drag=10.45, dragged=11.75, rise=12.0, inhale=13.9, roar=14.55,
    hush=16.7, charge=17.15, rear=18.72, slam=19.3, loom=20.2, breath=21.5, shot=22.75, turn=23.2, swipe=24.05,
    hit=24.27, back=25.1, end=LENGTH,
)
# Where the crate is, sleeping and after she has raked it in beside her:
# (time, x, y, yaw deg). Her hand lies on its lid and they move as one.
CRATE = [(9.0, 3.95, -2.85, 62.0), (10.45, 3.95, -2.85, 62.0), (11.75, 1.9, -3.12, 12.0)]
LID = 0.74


def hermite(keys, ts):
    """Monotone cubic through (time, value) keys: no overshoot, and speed is
    kept through a key instead of stopping at each."""
    t = np.array([k[0] for k in keys], float)
    v = np.array([k[1] for k in keys], float)
    if len(t) == 1:
        return np.full_like(ts, v[0])
    h, d = np.diff(t), np.diff(v) / np.diff(t)
    m = np.zeros_like(v)
    for i in range(1, len(v) - 1):
        if d[i - 1] * d[i] > 0:
            a, b = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (a + b) / (a / d[i - 1] + b / d[i])
    i = np.clip(np.searchsorted(t, ts, side="right") - 1, 0, len(h) - 1)
    s = np.clip((ts - t[i]) / h[i], 0, 1)
    return (
        (2 * s**3 - 3 * s**2 + 1) * v[i]
        + (s**3 - 2 * s**2 + s) * h[i] * m[i]
        + (3 * s**2 - 2 * s**3) * v[i + 1]
        + (s**3 - s**2) * h[i] * m[i + 1]
    )


def spring(x, hz, damp, gain=1.0):
    """Follow x like a mass on a spring: it starts late, arrives late and
    settles. gain > 1 throws it past the mark."""
    out, p, v = np.empty_like(x), x[0], 0.0
    w, sub = tau * hz, 6
    dt = 1 / FPS / sub
    prev = x[0]
    for i, target in enumerate(x):
        for k in range(sub):
            goal = prev + (target - prev) * (k + 1) / sub
            v += (w * w * (goal - p) - 2 * damp * w * v) * dt
            p += v * dt
        prev = target
        out[i] = x[i] + (p - x[i]) * gain if gain != 1.0 else p
    return out


def drag(x, hz, amount):
    """What loose parts do when their parent turns: the difference between a
    slow follower and the parent."""
    return (spring(x, hz, 0.32) - x) * amount


class Take:
    """Every channel of the performance, sampled at 60 Hz."""

    def __init__(self):
        ts = self.ts = np.arange(FRAMES + 1) / FPS
        b = SimpleNamespace(**BEATS)
        rng = np.random.default_rng(5)

        def noise(hz, seed):
            r = np.random.default_rng(seed)
            n = int(LENGTH * hz) + 3
            return np.interp(ts, np.arange(n) / hz, r.uniform(-1, 1, n))

        def env(*keys):
            return hermite(keys, ts)

        def key(hz, damp, *keys):
            return spring(hermite(keys, ts), hz, damp)

        # ---- breathing: slow and deep asleep, held at the eye, fast after
        rate = env((0, 0.27), (b.eye - 0.4, 0.27), (b.lift, 0.42), (b.roar, 0.8), (b.loom, 0.62), (b.end, 0.75))
        depth = env((0, 1.0), (b.eye - 0.3, 1.0), (b.eye, 0.12), (b.eyes, 0.12), (b.lift, 0.6), (b.rise, 0.9),
                    (b.roar, 0.1), (b.hush, 0.7), (b.charge, 0.2), (b.loom, 0.55), (b.breath, 1.35), (b.shot, 0.3), (b.end, 0.9))
        phase = np.cumsum(rate) / FPS * tau
        self.breath = depth * (np.sin(phase) + 0.18 * np.sin(2 * phase + 0.4))
        quake = env((0, 0), (b.roar - 0.05, 0), (b.roar + 0.12, 1), (b.roar + 1.3, 0.8), (b.hush - 0.2, 0))
        strain = env((0, 0), (b.drag - 0.1, 0), (b.drag + 0.3, 1), (b.dragged, 0.7), (b.rise + 0.9, 0.9), (b.inhale, 0))
        tremor = noise(26, 3) * quake + 0.35 * noise(17, 4) * strain
        slam = np.where(ts >= b.slam, np.exp(-5.0 * (ts - b.slam)) * np.sin(tau * 2.6 * (ts - b.slam)), 0)
        shots = [b.shot + 0.1 * i for i in range(12)]
        sting = sum(np.where(ts >= s, np.exp(-13 * (ts - s)), 0) * g for s, g in zip(shots, [1, 0.6, 0.7, 0.5, 0.6, 0.4, 0.5, 0.4, 0.4, 0.3, 0.3, 0.2]))

        # ---- the trunk
        gallop = env((0, 0), (b.charge, 0), (b.charge + 0.25, 1), (b.rear - 0.1, 1), (b.rear + 0.12, 0))
        g = (ts - b.charge) * tau / 0.52
        self.x = key(1.9, 0.86, (0, -0.25), (b.hook, -0.25), (b.drag, 0.15), (b.dragged, -0.2), (b.rise + 0.7, -0.35),
                     (b.inhale, -0.25), (b.inhale + 0.5, -0.55), (b.roar + 0.25, 0.4), (b.hush, 0.15), (b.charge - 0.08, -0.5),
                     (b.charge + 0.35, 0.7), (b.rear - 0.2, 7.0), (b.rear + 0.2, 8.3), (b.slam, 9.1), (b.loom, 9.2),
                     (b.breath, 10.15), (b.shot, 10.25), (b.shot + 0.35, 9.95), (b.swipe, 9.8), (b.hit + 0.1, 9.65),
                     (b.back, 9.3), (b.end - 0.25, 5.6), (b.end, 5.6))
        self.z = (
            key(2.3, 0.72, (0, -1.13), (b.eyes, -1.13), (b.lift + 0.5, -1.0), (b.drag, -0.93), (b.drag + 0.5, -1.02),
                (b.dragged, -0.9), (b.rise, -1.0), (b.rise + 0.75, -0.25), (b.rise + 1.35, 0.1), (b.inhale, 0.0),
                (b.roar - 0.1, 0.2), (b.roar + 0.25, -0.12), (b.hush, -0.05), (b.charge - 0.06, -0.55), (b.charge + 0.3, -0.05),
                (b.rear - 0.12, -0.3), (b.rear + 0.3, 0.75), (b.slam, -0.35), (b.slam + 0.2, -0.62), (b.loom, -0.3),
                (b.breath, -0.62), (b.shot, -0.62), (b.turn, -0.2), (b.swipe, -0.32), (b.hit, -0.42), (b.back, -0.08), (b.end, 0.0))
            + 0.05 * self.breath + 0.17 * gallop * np.sin(g - 0.9) + 0.012 * tremor
        )
        self.pitch = (
            key(2.0, 0.7, (0, 3.5), (b.lift, 3.0), (b.drag, 5.0), (b.dragged, 2.0), (b.rise + 0.1, 2.0), (b.rise + 0.7, -9.5),
                (b.rise + 1.35, 1.0), (b.inhale, 0.0), (b.roar - 0.12, -6.5), (b.roar + 0.2, 3.0), (b.hush, 0.5),
                (b.charge - 0.06, 6.0), (b.charge + 0.3, -1.0), (b.rear - 0.1, 3.0), (b.rear + 0.34, -19.0), (b.slam, 7.5),
                (b.slam + 0.4, 3.0), (b.loom, 1.5), (b.breath, 4.5), (b.shot, 4.0), (b.turn, -2.0), (b.swipe, -3.5),
                (b.hit, 3.0), (b.back, 0.0), (b.end, 0.0))
            + 4.6 * gallop * np.cos(g) + 3 * slam
        )
        self.roll = key(1.7, 0.6, (0, 5.5), (b.lift, 5.0), (b.hook, 1.5), (b.drag, -4.5), (b.dragged, -2.0), (b.rise + 0.5, 4.2),
                        (b.rise + 1.0, -3.0), (b.inhale, 0.0), (b.hush, 0.0), (b.slam, -2.0), (b.loom + 0.4, 2.8), (b.breath, -1.5),
                        (b.shot, -1.0), (b.turn, 3.0), (b.swipe - 0.05, -7.0), (b.hit, 6.0), (b.back, 1.0), (b.end - 0.9, -2.2),
                        (b.end, 0.0)) + 0.5 * tremor + 2.0 * gallop * np.sin(g * 0.5)
        self.yaw = key(1.5, 0.75, (0, 0.0), (b.drag, -5.0), (b.dragged, -2.0), (b.rise + 0.6, 3.0), (b.inhale, 0.0), (b.shot, 0.0),
                       (b.turn, -5.0), (b.swipe, -13.0), (b.hit, 9.0), (b.hit + 0.35, 14.0), (b.back, 6.0), (b.end - 0.5, 0.0), (b.end, 0.0))
        self.abd = drag(self.pitch, 1.1, 0.55) - 1.1 * self.breath + key(1.4, 0.6, (0, 2.0), (b.rise + 0.9, -1.0), (b.end, 0.0))
        self.abdy = drag(self.yaw, 0.9, 0.7) + key(1.2, 0.6, (0, 7.0), (b.lift, 7.0), (b.rise + 0.8, -5.0), (b.inhale, 0), (b.end, 0))
        self.thx = key(2.4, 0.7, (0, 3.5), (b.lift, 2.0), (b.drag, 6.0), (b.dragged, 3.0), (b.rise + 0.6, -5.0), (b.rise + 1.3, 1.5),
                       (b.roar - 0.15, -8.5), (b.roar + 0.2, 3.0), (b.hush, 0.0), (b.charge - 0.05, 5.5), (b.rear, 1.0),
                       (b.rear + 0.35, -10.0), (b.slam, 8.0), (b.loom, 3.0), (b.breath, 6.0), (b.shot, 5.0), (b.turn, -3.0),
                       (b.hit, 4.0), (b.back, 0.0), (b.end, 0.0)) + 1.0 * self.breath + 2.2 * gallop * np.cos(g - 0.6)
        self.thxy = key(1.9, 0.7, (0, 4.0), (b.lift, 3.0), (b.hook, -5.0), (b.dragged, -2.0), (b.inhale, 0), (b.shot, 0), (b.turn, -5.0),
                        (b.swipe - 0.05, -10.0), (b.hit + 0.02, 13.0), (b.back, 5.0), (b.end - 0.6, 0), (b.end, 0))

        # ---- the head. The nose is up when it is negative.
        self.neck = key(2.5, 0.62, (0, 15.0), (b.eyes, 15.0), (b.lift + 0.45, 6.0), (b.hook, 8.0), (b.drag, 12.0), (b.dragged, 7.0),
                        (b.rise + 0.5, 12.0), (b.rise + 1.2, -2.0), (b.inhale, 2.0), (b.roar - 0.1, -23.0), (b.roar + 0.17, -5.0),
                        (b.roar + 1.3, -9.0), (b.hush, 4.0), (b.charge, 13.0), (b.rear, 4.0), (b.rear + 0.35, -13.0), (b.slam, 17.0),
                        (b.loom, 7.0), (b.breath, 15.0), (b.shot, 14.0), (b.shot + 0.2, 0.0), (b.turn, -5.0), (b.hit, 3.0),
                        (b.back, 0.0), (b.end - 0.9, 5.0), (b.end, 0.0)) + drag(self.pitch, 1.6, 0.4)
        self.necky = key(2.1, 0.62, (0, 13.0), (b.eyes + 0.3, 13.0), (b.lift + 0.6, 2.0), (b.hook - 0.2, 0.0), (b.drag, -5.0),
                         (b.dragged, -1.0), (b.rise + 0.7, 3.0), (b.inhale, 0), (b.slam, 0), (b.loom + 0.3, 4.0), (b.breath, -1.0),
                         (b.shot, 0.0), (b.shot + 0.17, 9.0), (b.turn, 17.0), (b.swipe, 2.0), (b.hit, -8.0), (b.back - 0.1, -5.0),
                         (b.back + 0.6, 4.0), (b.end - 0.3, 0.0), (b.end, 0.0))
        self.skull = key(3.1, 0.58, (0, 6.0), (b.eyes, 6.0), (b.lift + 0.5, -4.0), (b.drag, 7.0), (b.dragged, 0.0), (b.rise + 1.0, 4.0),
                         (b.inhale, 0.0), (b.roar - 0.12, -17.0), (b.roar + 0.15, -15.0), (b.roar + 1.2, -18.0), (b.hush, 2.0),
                         (b.charge, 8.0), (b.rear + 0.3, -9.0), (b.slam, 9.0), (b.loom, 6.0), (b.breath, -5.0), (b.shot, -6.0),
                         (b.shot + 0.15, -12.0), (b.turn, 0.0), (b.hit, 4.0), (b.end, 0.0)) + 1.5 * tremor + drag(self.neck, 2.2, 0.35)
        self.skully = key(3.0, 0.55, (0, 7.0), (b.eyes, 7.0), (b.lift + 0.4, -3.0), (b.hook, -7.0), (b.drag + 0.4, -3.0),
                          (b.dragged + 0.1, 0.0), (b.slam, 0.0), (b.loom + 0.5, -5.0), (b.breath, 3.0), (b.shot, 2.0), (b.shot + 0.15, 9.0),
                          (b.turn, 14.0), (b.swipe, 3.0), (b.hit, -7.0), (b.back, -3.0), (b.back + 0.55, 3.0), (b.end, 0.0)) + 0.8 * tremor
        self.cant = key(2.4, 0.55, (0, 9.0), (b.eyes, 9.0), (b.lift + 0.5, -7.0), (b.hook, -3.0), (b.dragged, 0.0), (b.loom, 0.0),
                        (b.loom + 0.8, 10.0), (b.breath + 0.4, -6.0), (b.shot, -5.0), (b.shot + 0.15, 9.0), (b.turn, -4.0),
                        (b.end, 0.0)) + 1.1 * tremor
        self.jaw = np.maximum(
            1.0,
            key(4.2, 0.6, (0, 3.0), (b.lift, 2.5), (b.lift + 0.5, 7.0), (b.dragged, 9.0), (b.inhale, 5.0), (b.roar - 0.14, 9.0),
                (b.roar + 0.1, 41.0), (b.roar + 0.9, 36.0), (b.roar + 1.5, 39.0), (b.hush - 0.1, 11.0), (b.hush + 0.1, 5.0),
                (b.charge, 14.0), (b.rear, 20.0), (b.slam - 0.1, 33.0), (b.slam + 0.1, 7.0), (b.loom, 6.0), (b.loom + 0.7, 13.0),
                (b.breath + 0.3, 31.0), (b.shot, 34.0), (b.shot + 0.12, 9.0), (b.turn, 24.0), (b.swipe, 30.0), (b.hit + 0.2, 12.0),
                (b.back + 0.4, 9.0), (b.end - 0.7, 27.0), (b.end, 6.0)) + 2.0 * self.breath + 1.8 * tremor,
        )
        self.flare = key(3.2, 0.5, (0, 0), (b.eyes, 0), (b.lift + 0.3, 5), (b.inhale, 3), (b.roar - 0.1, -4), (b.roar + 0.12, 27),
                         (b.roar + 1.6, 22), (b.hush, 4), (b.slam - 0.1, 20), (b.slam + 0.15, 3), (b.loom + 0.6, 9), (b.breath + 0.4, 23),
                         (b.shot + 0.1, 5), (b.turn, 18), (b.back, 6), (b.end - 0.7, 17), (b.end, 3)) + 2.5 * noise(7, 9) * env(
                             (0, 0.05), (b.eye, 0.3), (b.loom, 1.0), (b.end, 0.4))
        self.whisk = drag(self.skully + self.necky + self.yaw, 1.5, 1.3) + 7 * noise(1.7, 11) * env((0, 0.25), (b.eye - 0.5, 1), (b.end, 1))
        twitch = np.where(ts > b.eye - 0.75, np.exp(-5 * (ts - b.eye + 0.75)) * np.sin(tau * 5 * (ts - b.eye + 0.75)), 0)
        self.whisk += 17 * twitch
        self.plates = key(2.6, 0.42, (0, -2.0), (b.lift, 0.0), (b.rise + 0.2, 1.0), (b.rise + 0.9, 13.0), (b.inhale, 3.0),
                          (b.roar - 0.05, -2.0), (b.roar + 0.2, 17.0), (b.roar + 1.6, 12.0), (b.hush, 4.0), (b.slam, 3.0),
                          (b.slam + 0.1, 12.0), (b.loom + 0.4, 3.0), (b.shot, 2.0), (b.shot + 0.15, 14.0), (b.back, 5.0), (b.end, 2.0))
        self.plates += 1.7 * self.breath + 3 * tremor + 5 * sting

        # ---- eyes: hers open one at a time, and find you
        def lid(first, *extra):
            v = env((0, 1.0), (first, 1.0), (first + 0.16, 0.45), (first + 0.42, 0.62), (first + 0.75, 0.0), (b.end, 0.0))
            for at in extra:
                v = np.maximum(v, np.interp(ts, [at - 0.07, at, at + 0.05, at + 0.17], [0, 1, 1, 0]))
            return v

        self.lid = {".L": lid(b.eye, b.lift + 0.75, b.inhale - 0.2, b.breath + 0.1, b.back + 0.3),
                    ".R": lid(b.eyes, b.lift + 0.78, b.inhale - 0.18, b.breath + 0.13, b.shot + 0.02, b.back + 0.32)}
        self.lid[".R"] = np.maximum(self.lid[".R"], 0.55 * np.clip(sting, 0, 1))
        self.gaze = env((0, -14), (b.eye + 0.5, -14), (b.eye + 0.62, 9), (b.hook - 0.3, 6), (b.hook - 0.2, -12), (b.dragged, -9),
                        (b.dragged + 0.1, 3), (b.inhale, 0), (b.loom, 0), (b.shot, 0), (b.shot + 0.25, -9), (b.swipe, 0), (b.hit + 0.4, -3),
                        (b.back + 0.2, 2), (b.end, 0)) + 1.2 * noise(2.2, 21)
        self.dip = env((0, 8), (b.eye + 0.5, 8), (b.eye + 0.62, -5), (b.inhale, 0), (b.loom, 0), (b.loom + 0.4, 9), (b.shot, 9), (b.turn, 0))
        self.pulse = np.sin(phase * 1.0 - 0.8) * depth

        # ---- feet: (start, land, x, y, height). They stay put in between.
        F, H = {}, {}
        F[".R"] = [(None, 0, *CRATE[0][1:3], 0, LID), (b.hook - 0.4, b.hook, *CRATE[1][1:3], 0.42, LID),
                   ("pull", b.drag, b.dragged, *CRATE[2][1:3]), (b.dragged + 0.12, b.rise + 0.6, 2.75, -1.85, 0.5)]
        F[".L"] = [(None, 0, 3.0, 2.2, 0), (b.rise + 0.35, b.rise + 0.8, 2.85, 1.8, 0.3)]
        H[".R"] = [(None, 0, -1.55, -2.95, 0), (b.rise + 0.75, b.rise + 1.15, -1.95, -2.5, 0.28)]
        H[".L"] = [(None, 0, -1.2, 3.0, 0), (b.rise + 0.95, b.rise + 1.4, -1.95, 2.5, 0.3)]
        # wind-up scrape, then two and a half bounds
        F[".R"] += [(b.hush + 0.05, b.charge - 0.05, 2.45, -1.75, 0.16), (b.charge + 0.12, b.charge + 0.52, 5.3, -1.5, 0.75),
                    (b.charge + 0.72, b.charge + 1.12, 9.1, -1.5, 0.75), (b.rear - 0.02, b.slam, 12.5, -1.15, 2.7)]
        F[".L"] += [(b.charge + 0.05, b.charge + 0.44, 4.8, 1.5, 0.75), (b.charge + 0.64, b.charge + 1.04, 8.6, 1.5, 0.75),
                    (b.rear + 0.04, b.slam + 0.07, 12.1, 1.7, 2.3)]
        H[".R"] += [(b.charge + 0.3, b.charge + 0.62, 1.7, -2.0, 0.6), (b.charge + 0.86, b.charge + 1.2, 5.2, -2.1, 0.6),
                    (b.charge + 1.32, b.rear + 0.12, 6.7, -2.4, 0.4)]
        H[".L"] += [(b.charge + 0.24, b.charge + 0.56, 1.3, 2.0, 0.6), (b.charge + 0.8, b.charge + 1.14, 4.8, 2.1, 0.6),
                    (b.charge + 1.26, b.rear + 0.05, 6.4, 2.4, 0.4)]
        # over you: one slow hand each side
        F[".L"] += [(b.loom + 0.1, b.loom + 0.75, 13.5, 1.85, 0.4)]
        F[".R"] += [(b.loom + 0.65, b.loom + 1.25, 13.9, -1.75, 0.45)]
        H[".L"] += [(b.loom + 0.4, b.loom + 1.0, 7.9, 2.4, 0.3)]
        H[".R"] += [(b.loom + 0.9, b.loom + 1.45, 8.3, -2.45, 0.3)]
        # shot in the face, she swipes across in front of you, then backs off
        F[".R"] += [("swipe", b.turn + 0.2, b.hit + 0.42, 12.5, -0.5)]
        F[".L"] += [(b.back - 0.14, b.back + 0.3, 11.0, 1.5, 0.4), (b.back + 0.95, b.back + 1.35, 8.4, 1.75, 0.4)]
        H[".R"] += [(b.back + 0.1, b.back + 0.5, 5.9, -2.6, 0.35), (b.back + 1.0, b.back + 1.4, 3.65, -2.5, 0.35)]
        F[".R"] += [(b.back + 0.5, b.back + 0.92, 8.8, -1.8, 0.4), (b.back + 1.45, b.back + 1.8, 8.35, -1.75, 0.2)]
        H[".L"] += [(b.back + 0.55, b.back + 0.97, 4.6, 2.5, 0.35), (b.back + 1.4, b.back + 1.78, 3.65, 2.5, 0.25)]
        self.feet = {}
        for j, plan in enumerate((F, H)):
            for side, steps in plan.items():
                self.feet[str(j) + side] = self.walk(steps, b)

    def walk(self, steps, b):
        """Foot path and how far through a swing it is."""
        n = len(self.ts)
        pos, lift = np.zeros((n, 3)), np.zeros(n)
        at = np.array([steps[0][2], steps[0][3], steps[0][5] if len(steps[0]) > 5 else 0.0])
        i = 0
        for s in steps[1:]:
            if s[0] == "pull":
                _, a, c, x, y = s
            elif s[0] == "swipe":
                _, a, c, x, y = s
            else:
                a, c, x, y, h = s[:5]
            k0, k1 = round(a * FPS), round(c * FPS)
            pos[i:k0] = at
            z = at[2] if s[0] == "pull" else s[5] if s[0] != "swipe" and len(s) > 5 else 0.0
            to = np.array([x, y, z])
            for k in range(k0, k1 + 1):
                u = (k - k0) / max(1, k1 - k0)
                if s[0] == "pull":
                    # a heavy thing: it sticks, gives, and slides
                    e = float(hermite([(0, 0), (0.22, 0.05), (0.45, 0.42), (0.6, 0.5), (1, 1)], np.array([u]))[0])
                    pos[k] = at + (to - at) * e
                elif s[0] == "swipe":
                    p = [hermite([(0, at[c_]), (0.36, w), (0.62, m), (1, to[c_])], np.array([u]))[0] for c_, w, m in
                         ((0, 12.9, 14.5), (1, -4.1, -0.9), (2, 2.1, 0.85))]
                    pos[k] = p
                    lift[k] = sin(pi * u)
                else:
                    e = u * u * (3 - 2 * u)
                    e = e * 0.55 + (1 - (1 - u) ** 1.7) * 0.45   # quick off, eased on
                    arc = sin(pi * u ** 0.85) ** 1.25
                    if h > 1.5:   # the slam: hangs, then falls
                        arc = float(hermite([(0, 0), (0.38, 0.86), (0.6, 1.0), (0.74, 0.86), (1, 0)], np.array([u]))[0])
                        e = float(hermite([(0, 0), (0.55, 0.55), (1, 1)], np.array([u]))[0])
                    pos[k] = at + (to - at) * e + np.array([0, 0, h * arc])
                    lift[k] = sin(pi * u)
            at, i = to, k1 + 1
        pos[i:] = at
        return pos, lift


class Waking(Apex):
    def __init__(self, m, rig):
        super().__init__(m, rig)
        self.take = Take()

    def pose_at(self, f):
        k = self.take
        self.pose = {}
        self.relative(
            "Root",
            self.origin["Root"] + V((k.x[f], 0, k.z[f])),
            angles(k.pitch[f], k.yaw[f], k.roll[f]),
        )
        self.pivot("Abdomen", angles(k.abd[f], k.abdy[f]))
        self.pivot("Thorax", angles(k.thx[f], k.thxy[f], -0.45 * k.roll[f]))
        self.pivot("Neck", angles(k.neck[f], k.necky[f], 0.3 * k.cant[f]))
        self.pivot("Skull", angles(k.skull[f], k.skully[f], 0.7 * k.cant[f]))
        self.pivot("Jaw", angles(k.jaw[f]))
        for s, side in SIDES:
            self.pivot("Mandible" + side, angles(-0.5 * k.flare[f], s * k.flare[f]))
            self.pivot("Whisker" + side, angles(6 * k.pulse[f] + 0.4 * k.flare[f], s * 0.5 * k.flare[f] + k.whisk[f]))
            for j in range(6):
                lag = max(0, f - 3 * j)
                self.pivot(f"Case{j}" + side, angles(-0.12 * k.plates[lag], 0, s * k.plates[lag]))
            for j in range(3):
                lag = max(0, f - 5 * j)
                self.pivot(f"Style{j}" + side, angles(5 * k.breath[lag], s * (5 * k.breath[lag] + 0.5 * k.plates[lag])))
            for j in range(2):
                self.plant(j, s, side, f)
            name = "0" + side
            d = self.m.eye[name]
            self.pivot("Eye" + name, angles(k.dip[f], k.gaze[f]))
            shut = k.lid[side][f]
            horizontal = UP.cross(d)
            self.pivot("Lid" + name, axis(horizontal, 39 * shut + 1))
            self.pivot("Lower" + name, axis(horizontal, -40 * shut + 1))
        for name in self.m.attachments:
            self.pivot(name, angles())
        assert not (self.pose.keys() ^ self.origin.keys()), self.pose.keys() ^ self.origin.keys()

    def plant(self, j, s, side, f):
        suffix = str(j) + side
        hip, thigh, heel, foot = [n + suffix for n in ("Coxa", "Tibia", "Tarsus", "Foot")]
        a, b, c, d = [self.origin[n] for n in (hip, thigh, heel, foot)]
        path, lift = self.take.feet[suffix]
        turn = Matrix.Rotation(self.take.yaw[f] * pi / 180, 3, "Z")
        start = self.pose[self.bones[hip].parent.name] @ a
        point = V(path[f]) + V((0, 0, d.z))
        high = lift[f]
        speed = V(path[min(f + 2, FRAMES)] - path[max(f - 2, 0)]) * FPS / 4
        # toes trail as the foot leaves and reach as it lands
        hock = point + turn @ (angles(26 * high - 3.0 * min(8, max(-8, speed.z)), -8 * s * high) @ (c - d))
        reach = (a - b).length + (c - b).length - 0.002
        if (start - hock).length > reach:
            toward = (start - point).normalized()
            far = (start - point).length
            axial = (far**2 + (d - c).length ** 2 - reach**2) / (2 * far)
            off = (hock - point) - toward * toward.dot(hock - point)
            side_len = (d - c).length ** 2 - axial**2
            if side_len < 0:
                self.short = max(self.short, far - reach - (d - c).length)
            hock = point + toward * axial + off.normalized() * max(0, side_len) ** 0.5
        pole = turn @ (V((1, 0.18 * s, 0.184)) if not j else V((0.493, s, 0.754)))
        knee, ankle = solve(a, b, c, start, hock, pole)
        if (ankle - hock).length > 0.002:
            self.misses.setdefault(suffix, []).append((round(f / FPS, 2), round((ankle - hock).length, 3)))
        toe = ankle + (point - ankle).normalized() * (d - c).length
        self.set_link(hip, start, knee)
        self.set_link(thigh, knee, ankle)
        self.set_link(heel, ankle, toe)
        self.relative(foot, toe, angles(30 * high - 4.0 * min(8, max(-8, speed.z)), self.take.yaw[f] + s * 6 * high))


def main(out):
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    names = [b.name for b in rig.data.bones]
    eye = {}
    for _, side in SIDES:
        bone = rig.data.bones["Eye0" + side]
        s = 1 if side == ".L" else -1
        eye["0" + side] = V(EYE_AXIS(s)).normalized()
    m = SimpleNamespace(kind="brood_mother", eye=eye, attachments=[n for n in names if n.startswith("Sac")])
    actor = Waking(m, rig)
    actor.misses, actor.short = {}, 0
    rest = {b.name: b.matrix_local for b in rig.data.bones}
    parent = {b.name: b.parent.name if b.parent else "" for b in rig.data.bones}
    yup = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
    out.mkdir(parents=True, exist_ok=True)
    data = bytearray()
    for f in range(FRAMES + 1):
        actor.pose_at(f)
        world = {n: actor.pose[n] @ rest[n] for n in names}
        for n in names:
            local = world[parent[n]].inverted() @ world[n] if parent[n] else yup @ world[n]
            p, q, _ = local.decompose()
            data += struct.pack("<7f", *p, q.x, q.y, q.z, q.w)
    (out / "wakes.bin").write_bytes(data)
    rests = {}
    for n in names:
        local = rest[parent[n]].inverted() @ rest[n] if parent[n] else yup @ rest[n]
        rests[n] = [*local.to_translation()]
    json.dump(dict(fps=FPS, frames=FRAMES + 1, bones=names, rest=rests, beats=BEATS, mark=MARK, floor=FLOOR, crate=CRATE),
              open(out / "wakes.json", "w"), indent=1)
    for k, v in actor.misses.items():
        print("MISS", k, len(v), "worst", max(v, key=lambda e: e[1]), "from", v[0], "to", v[-1])
    print("WAKES OK", FRAMES + 1, "frames")


def EYE_AXIS(s):
    return (0.913, s * 0.66, 0.084)


if __name__ == "__main__":
    main(Path(sys.argv[sys.argv.index("--") + 1]).resolve())
