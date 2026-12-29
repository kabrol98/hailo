"""Music and sound for the cutscenes, written to the beats each one prints.

    python tools/audio/scenes.py <log of a scene playing> [scene ...] [--preview <folder>]

One tune runs through all of them, four notes that don't settle until the last
scene. README.md lists the recordings; nothing but the orchestra and a low drone
is synthesized.
"""

import sys
from pathlib import Path

import numpy as np
from scene_kit import SWELL, Scene, beats

TUNE = (62, 65, 64, 57)          # D F E A: asks
HOME = (62, 66, 69, 74)          # and at the very end, answers
PIANO, CELLO, HORN, STRINGS, TREMOLO, CHOIR = 0, 42, 60, 48, 44, 52


def tune(s, at, gap=1.1, gain=0.12, ins=PIANO, up=0, notes=TUNE, pan=0.0):
    for i, key in enumerate(notes):
        s.note(at + gap * i, key + up, gap * 2.2, gain * (0.85 if i % 2 else 1.0), ins, pan + 0.1 * i, 0.0 if ins == PIANO else 0.25, 3200)


def steps(s, ground, at, count, every=0.52, gain=0.2, pan=0.0, to=None):
    """Boots, on what the zone is made of."""
    to = pan if to is None else to
    for i in range(count):
        s.hit(at + every * i + s.rng.uniform(-0.03, 0.03), f"effects/step_{ground}_{i % 2}", gain * s.rng.uniform(0.8, 1.0),
              pan + (to - pan) * i / max(1, count - 1), rate=s.rng.uniform(0.92, 1.02))


def crack(s, at, gain, pan=0.0, rate=0.6, n=1):
    for i in range(n):
        s.hit(at + 0.07 * i + s.rng.uniform(0, 0.05), f"wood_cracking_0{1 + (i + int(at * 7)) % 4}", gain * s.rng.uniform(0.6, 1), pan + s.rng.uniform(-0.2, 0.2),
              rate=rate * s.rng.uniform(0.85, 1.15), high=3200)


def explosion(s, at, gain=1.0, pan=0.0):
    s.hit(at, "blast", 1.2 * gain, pan, rate=0.85)
    s.hit(at, "burst", 0.7 * gain, pan, rate=0.7, high=2600)
    s.hit(at + 0.02, "quake", 0.9 * gain, pan, 0, 3.4, 0.8, 28, 700, ((0, 1), (0.2, 0.6), (0.5, 0.2), (1, 0)))
    s.hit(at + 0.12, "cave_in", 0.5 * gain, pan, 0, 4, 0.8, 120, 4500, ((0, 0.8), (0.4, 0.8), (1, 0)))
    s.hit(at + 0.35, "blast_far", 0.8 * gain, -pan, rate=0.8)


def engine(s, keys, gain=1.0, rate=1.0, pan=0.0):
    """A Kestrel: the hiss of its jets over a motor."""
    s.bed("jet", keys, 0.8 * gain, 0, 10, 0.8 * rate, 160, 5200, pan)
    s.bed("turbine", keys, 0.5 * gain, 0, 7.5, 0.6 * rate, 40, 500, pan)
    s.bed("jet", keys, 1.1 * gain, 0, 10, 0.4 * rate, 40, 700, pan)


def growl(s, at, gain, pan=0.0, a=15.6, dur=1.5, rate=0.85):
    s.hit(at, "tiger_low", gain, pan, a, a + dur, rate, 50, 4000, SWELL, 0.15)


def snarl(s, at, gain, pan=0.0, a=6.0, dur=0.9, rate=1.0):
    s.hit(at, "tiger_roars", gain, pan, a, a + dur, rate, 60, 0, ((0, 0), (0.08, 1), (0.75, 0.9), (1, 0)))


# ---------------------------------------------------------------- the scenes
def kestrel_falls(b):
    s = Scene("kestrel_falls", b, 1.6, 11)
    hit, pull, down, renn, cargo, stir, leap, end = (b[k] for k in ("hit", "pull", "down", "renn", "cargo", "stir", "leap", "end"))
    # a quiet night: insects, a little wind, and the ship from far off
    s.bed("crickets", [(0, 0), (2, 0.55), (hit - 1.7, 0.55), (hit - 1.25, 0), (end - 1.6, 0), (end, 0.12), (s.length, 0)], 0.6, 0, 11.4, 1.0, 1800, 9000)
    s.bed("wind_soft", [(0, 0), (2, 0.5), (hit - 1.4, 0.5), (hit - 0.9, 0.06), (down + 3, 0.35), (stir, 0.2), (stir + 2.0, 0.9), (leap, 1.1), (leap + 0.4, 0), (end - 1.2, 0), (end, 0.3), (s.length, 0)], 0.9, 0, 38, 1.0, 150, 5000)
    engine(s, [(0, 0.03), (4, 0.09), (8, 0.24), (hit - 1.2, 0.62), (hit, 0.85), (hit + 0.05, 1.1), (pull, 1.1), (down - 0.15, 0.5), (down, 0), (s.length, 0)], 1.5, 1.0, 0.25)
    # it is caught: engines that fight, a hull that gives
    s.bed("jet", [(hit - 0.05, 0), (hit + 0.15, 1), (pull, 1.1), (down - 0.1, 0.8), (down, 0)], 1.6, 0, 10, 1.25, 500, 7000, 0.2)
    for i, (t, p) in enumerate([(-0.42, -0.2), (-0.26, 0.4), (-0.12, 0.2), (0.13, 0.0)]):
        s.hit(hit + t, "creak", 0.35, p, 0.6 + i, 2.0 + i, 0.6, 60, 2400, SWELL)
        crack(s, hit + t, 0.4, p, 0.5, 4)
        s.hit(hit + t + 0.4, ("bfh1_hit_07", "metal_slam_01")[i % 2], 0.7, p, rate=0.5, high=2200)
        s.hit(hit + t + 0.42, "metal_sheet_05", 0.35, p, rate=0.45, high=3000)
    for t, a in ((0.5, 0.0), (0.95, 0.1), (1.3, 0.0), (1.75, 0.1), (2.2, 0.0)):
        s.hit(hit + t, "wood_squeak_01", 0.32, 0.2, rate=0.3 + a, low=70, high=2300)
        s.hit(hit + t + 0.1, "metal_slam_01", 0.35, 0.3, rate=0.38 + a, high=1500)
    s.hit(pull, "thunder", 0.5, 0.2, 0.35, 5, 1.0, 40, 1800)
    explosion(s, down, 1.0, 0.2)
    explosion(s, down + 0.9, 0.55, 0.3)
    for t in (1.5, 2.1, 3.0, 4.2):
        s.hit(down + t, "cave_in", 0.14, s.rng.uniform(0, 0.5), 1, 3, 1.0, 200, 4000)
    s.bed("flames", [(down, 0), (down + 0.8, 0.9), (down + 4, 0.45), (stir, 0.3), (leap, 0.3), (leap + 0.4, 0)], 0.8, 0, 3.5, 0.8, 90, 5000, 0.3)
    # the trees come alive, left to right, and one of them is close
    for i in range(16):
        u = i / 15
        crack(s, stir + 0.6 + 3.0 * u, 0.06 + 0.1 * u, 0.7 - 1.3 * u, 0.7, 2)
    for t, g, p, a in ((0.9, 0.16, 0.7, 8.6), (1.7, 0.2, 0.2, 15.6), (2.6, 0.26, -0.5, 9.1), (3.2, 0.34, -0.2, 14.3)):
        growl(s, stir + t, g, p, a)
    for i, t in enumerate((-0.98, -0.8, -0.63, -0.47, -0.33)):
        s.hit(leap + t, "wood_hit_08", 0.3 + 0.07 * i, -0.15, rate=0.9 + 0.06 * (i % 2), high=3500)
        s.hit(leap + t + 0.02, "cave_in", 0.12, -0.15, 0.4, 0.9, 1.3, 400, 5000)
    growl(s, leap - 0.35, 0.8, -0.1, 14.3, 0.5, 1.1)
    snarl(s, leap - 0.04, 1.4, 0.0, 11.9, 0.62, 1.15)
    s.hit(leap + 0.37, "bfh1_hit_07", 1.3, 0, rate=0.6)
    s.hit(leap + 0.37, "wood_hit_09", 0.8, 0, rate=0.5, high=900)

    s.drone([(0, 0), (3, 0.35), (hit - 1.3, 0.5), (hit, 0.9), (down, 0.9), (down + 0.1, 0), (stir, 0), (stir + 2.5, 0.8), (leap + 0.38, 1.0), (leap + 0.42, 0), (s.length, 0)])
    s.held(0.5, hit - 1.6, (50, 57, 62), 0.05)
    tune(s, 2.6, 1.15, 0.13)
    tune(s, 8.0, 1.15, 0.11, PIANO, 12)
    s.held(hit - 1.35, 1.0, (81, 82), 0.04, TREMOLO, ((0, 0), (1, 1)))
    s.brass(hit - 0.02, (26, 33, 38, 39), 1.5, 0.95, 0.03)
    s.drum(hit, 1.0, "taiko", 30)
    for i, t in enumerate(np.arange(hit + 0.4, down - 0.15, 0.27)):
        s.drum(t, 0.4 + 0.06 * i, "taiko", 34 + 4 * (i % 2))
    s.held(hit + 0.2, down - hit - 0.2, (62, 63, 68, 74, 75), 0.08, TREMOLO, ((0, 0.3), (1, 1)), 2.0)
    s.brass(pull, (29, 36, 41), 1.0, 0.8, 0.1)
    s.drum(down, 1.2, "taiko", 28)
    s.drum(down, 0.9, "timpani", 33)
    # after it: one cold note, and the tune on a cello, unfinished
    s.held(down + 1.8, stir - down - 1.9, (81,), 0.022, STRINGS, ((0, 0), (0.3, 1), (0.9, 1), (1, 0)))
    s.held(renn - 1.6, cargo - renn + 1.4, (38, 45, 53), 0.05)
    tune(s, down + 2.6, 1.0, 0.13, CELLO, -12, TUNE[:3])
    # the question hangs. Then the clearing looks back.
    s.held(stir + 0.3, leap - stir + 0.08, (50, 51, 56, 57, 62, 63), 0.075, STRINGS, ((0, 0), (0.4, 0.25), (1, 1)), 2.0)
    s.held(stir + 1.5, leap - stir - 1.1, (80, 81, 86), 0.05, TREMOLO, ((0, 0), (1, 1)), 1.0)
    for i, t in enumerate(np.arange(stir + 0.7, leap - 0.2, 0.62)):
        s.drum(t, 0.22 + 0.07 * i, "taiko", 30)
        s.drum(t + 0.17, 0.14 + 0.05 * i, "taiko", 30)
    s.brass(leap - 0.02, (26, 33, 38, 39), 0.42, 1.2, 0.02)
    s.held(end - 1.8, 3.2, (50, 57, 62, 65), 0.05, STRINGS, ((0, 0), (0.5, 1), (1, 0)))
    # everything stops when it lands on you
    for mix in (s.music, s.sound):
        mix *= s.env((0, 1), (leap + 0.40, 1), (leap + 0.62, 0.02), (leap + 1.2, 0.02), (leap + 1.6, 1))[:, None]
    return s, dict(music=-23.5, sound=-19.0, place=(1.8, 0.2), dull=[(down + 0.2, 0), (down + 0.5, 0.75), (down + 2.6, 0.3), (renn - 0.8, 0)])


def what_she_guarded(b):
    s = Scene("what_she_guarded", b, 1.8, 12)
    kneels, wipe, renn, ask, word, end = (b[k] for k in ("kneels", "wipe", "renn", "ask", "word", "end"))
    s.bed("wind_soft", [(0, 0), (1.5, 0.6), (end, 0.6), (s.length, 0)], 0.8, 4, 38, 1.0, 150, 5000)
    # the last of her air goes out of her, and she settles
    s.hit(0.3, "tiger_low", 0.5, 0.35, 8.6, 10.4, 0.5, 40, 1500, ((0, 0), (0.2, 1), (1, 0)), 0.3)
    for t, g in ((2.6, 0.16), (9.6, 0.1), (15.7, 0.08)):
        s.hit(t, "creak", g, 0.4, 2.0, 4.2, 0.5, 50, 1400, SWELL)
    steps(s, "jungle", 0.4, 5, 0.54, 0.3, -0.35, -0.1)
    s.hit(kneels - 0.1, "effects/vk9_grip", 0.12, -0.1, high=3000)
    s.hit(kneels + 0.35, "wood_hit_09", 0.2, -0.1, rate=0.8, high=900)
    # his glove across the lid: three passes
    for i, t in enumerate((0.0, 0.62, 1.2)):
        s.hit(wipe + t, "cave_in", 0.2, -0.15 + 0.12 * i, 1.0 + i * 0.5, 1.55 + i * 0.5, 0.9, 500, 5200, SWELL, 0.1)
    s.hit(wipe + 2.65, "wood_hit_08", 0.16, 0, rate=0.8, high=1400)
    s.hit(ask - 0.5, "effects/vk9_grip", 0.06, 0, high=2600)
    s.drone([(0, 0), (3, 0.25), (renn, 0.35), (word, 0.5), (end, 0.7), (s.length, 0)], 36.7, 0.25)
    s.held(0.6, 9.5, (50, 57, 65), 0.05)
    tune(s, 1.6, 1.25, 0.15, CELLO, -12)
    tune(s, wipe + 1.8, 1.3, 0.11, PIANO, 12)
    s.held(renn - 0.4, ask - renn, (46, 53, 58, 62), 0.05)
    s.held(ask + 0.6, word - ask + 0.6, (45, 52, 61), 0.045)
    s.note(word + 0.3, 57, 3.0, 0.12, PIANO, 0, 0, 2600)
    # what is growing in it
    s.held(word + 1.4, end - word + 0.2, (50, 57, 63, 69), 0.055, STRINGS, ((0, 0), (0.6, 1), (1, 0)))
    s.held(word + 1.6, end - word, (81, 87), 0.03, TREMOLO, ((0, 0), (0.7, 1), (1, 0)))
    s.note(end - 1.9, 38, 3.0, 0.2, 43, 0, 0.2)
    return s, dict(music=-24.0, sound=-25.0)


def pulse(s, at, until, every, gain):
    """The keys: two soft knocks, all four together."""
    for t in np.arange(at, until, every):
        g = float(np.interp(t, *zip(*gain)))
        s.hit(t, "heart", g, 0, 0, 1.2, 0.85, 40, 900)
        s.hit(t + 0.02, "bfh1_hit_02", 0.12 * g, 0.1, rate=0.7, high=1200)


def cabin(s, keys, gain=1.0):
    """Riding in a Kestrel: its engines through the hull, and things that shake."""
    s.bed("jet", keys, 1.0 * gain, 0, 10, 0.45, 50, 900)
    s.bed("turbine", keys, 0.45 * gain, 0, 7.5, 0.55, 45, 420)
    s.bed("jet", keys, 0.18 * gain, 0, 10, 0.8, 900, 5000)
    for t in np.arange(0.8, s.length - 1, 1.37):
        t += s.rng.uniform(-0.4, 0.4)
        g = float(np.interp(t, [k[0] for k in keys], [k[1] for k in keys]))
        s.hit(t, "metal_sheet_05", 0.045 * g, s.rng.uniform(-0.8, 0.8), rate=s.rng.uniform(1.0, 1.3), low=500, high=5000)
        s.hit(t + 0.3, "effects/vk9_seat", 0.04 * g, s.rng.uniform(-0.8, 0.8), low=300, high=4000)


def against_orders(b):
    s = Scene("against_orders", b, 1.6, 13)
    renn, said, off, hale, done, jolt, end = (b[k] for k in ("renn", "said", "off", "hale", "done", "jolt", "end"))
    cabin(s, [(0, 0), (1.5, 0.8), (hale, 0.8), (jolt, 0.95), (end - 0.6, 1.1), (end + 0.3, 0), (s.length, 0)])
    pulse(s, 1.25, end, 1.25, [(0, 0.3), (4, 0.3), (said + 1, 0.4), (hale + 2, 0.45), (jolt, 0.9), (end, 1.0)])
    # his set, open and hissing until he shuts it
    s.bed("static", [(0, 0), (renn - 0.35, 0.05), (renn - 0.3, 0.32), (said + 0.3, 0.32), (said + 0.4, 0.14), (off, 0.14), (off + 0.01, 0), (hale - 0.32, 0), (hale - 0.3, 0.22), (done + 0.2, 0.22), (done + 0.22, 0), (s.length, 0)],
          0.6, 0, 11, 1.0, 500, 4200, 0.25)
    s.hit(off - 1.1, "effects/vk9_grip", 0.12, 0.2, high=3500)
    s.hit(off - 0.01, "effects/vk9_seat", 0.45, 0.25, low=200)
    s.hit(off + 1.0, "effects/vk9_grip", 0.12, 0.1, high=3000)
    for i in range(6):
        s.hit(hale + 1.5 + i * 0.58, f"effects/step_ship_{i % 2}", 0.22, 0, rate=0.95)
    # it has seen them
    s.hit(jolt - 0.05, "bfh1_hit_07", 0.9, 0, rate=0.45)
    s.hit(jolt, "metal_slam_01", 0.6, -0.3, rate=0.5, high=2500)
    s.hit(jolt + 0.05, "quake", 0.8, 0, 0, 3, 0.8, 28, 600, ((0, 1), (0.3, 0.5), (1, 0)))
    s.hit(jolt + 0.4, "creak", 0.4, 0.3, 1, 3.4, 0.6, 60, 2200, SWELL)
    s.hit(jolt + 0.9, "tiger_low", 0.5, 0, 14.3, 17.5, 0.42, 30, 700, SWELL, 0.3)
    s.drone([(0, 0), (4, 0.4), (off - 0.05, 0.6), (off + 0.05, 0.12), (hale + 2, 0.4), (jolt, 1.0), (end, 1.0), (s.length, 0)], 36.7, 0.34)
    s.held(1.0, off - 1.4, (50, 57, 58), 0.045)
    tune(s, 2.0, 1.2, 0.12, PIANO, 12)
    s.held(said + 1.6, off - said - 1.6, (62, 63), 0.03, TREMOLO, ((0, 0), (1, 1)))
    # the switch: silence, then the tune, sure of itself for once
    tune(s, off + 1.0, 0.95, 0.17, CELLO, -12)
    s.held(off + 1.0, hale - off + 3.0, (38, 50, 57), 0.05)
    s.brass(hale + 3.0, (38, 45, 50), 2.6, 0.32, 1.2)
    s.held(hale + 3.2, jolt - hale - 3.1, (57, 62, 65, 69), 0.075, STRINGS, ((0, 0), (1, 1)))
    s.brass(jolt, (26, 33, 38, 39), 1.8, 0.9, 0.04)
    s.drum(jolt, 1.0, "taiko", 28)
    for i, t in enumerate(np.arange(jolt + 0.625, end - 0.1, 0.3125)):
        s.drum(t, 0.3 + 0.07 * i, "taiko", 34 + 4 * (i % 2))
    return s, dict(music=-23.0, sound=-22.0, place=(0.7, 0.16))


def scream(s, at, dur, gain, pan=0.0):
    """Something the size of a tower: a tiger and a bellow, slowed until they are neither."""
    s.hit(at, "tiger_roars", gain, pan, 6.0, 6.0 + dur * 0.55, 0.55, 60, 3200, ((0, 0), (0.15, 0.8), (0.8, 1), (1, 0)), 0.1)
    s.hit(at + 0.2, "tiger_low", 0.8 * gain, -pan, 14.0, 14.0 + dur * 0.4, 0.4, 30, 900, SWELL, 0.2)


def footfall(s, at, gain, pan=0.0):
    s.hit(at, "bfh1_hit_07", 0.9 * gain, pan, rate=0.42)
    s.hit(at, "quake", 0.8 * gain, pan, 0, 1.8, 0.8, 28, 500, ((0, 1), (0.3, 0.5), (1, 0)))
    s.hit(at + 0.05, "cave_in", 0.35 * gain, pan, 0, 1.6, 0.8, 150, 3800, ((0, 1), (1, 0)))
    s.drum(at, 0.7 * gain, "taiko", 28)


def tracer(s, at, n, gain, pan):
    """A heavy gun some streets away."""
    for i in range(n):
        s.hit(at + 0.11 * i, "musket", gain * s.rng.uniform(0.8, 1), pan, 0, 0.7, 0.75, 60, 1300)


def shot_down(b):
    s = Scene("shot_down", b, 1.8, 14)
    line, said, call, hit, torn, down, wake, up, seen, end = (b[k] for k in ("line", "said", "call", "hit", "torn", "down", "wake", "up", "seen", "end"))
    cabin(s, [(0, 0), (1.5, 0.8), (hit - 0.1, 0.85), (hit, 1.1), (torn, 1.0), (torn + 0.1, 0.4), (down, 0), (s.length, 0)])
    # the shot: a tearing light, then half the ship is not there and the air is
    s.hit(hit - 0.02, "blast", 1.0, 0.1, rate=1.0)
    s.hit(hit, "burst", 0.8, 0, 0, 1.2, 1.3, 400, 7000, ((0, 1), (1, 0)))
    s.hit(torn - 0.1, "metal_slam_01", 1.0, -0.2, rate=0.45, high=2600)
    s.hit(torn, "metal_sheet_05", 0.6, 0.3, rate=0.5, high=3600)
    s.hit(torn + 0.1, "bfh1_hit_07", 1.0, 0, rate=0.5)
    s.bed("jet", [(torn - 0.05, 0), (torn + 0.1, 1.5), (down - 0.2, 1.7), (down, 0)], 1.5, 0, 10, 0.9, 200, 5200)
    s.bed("wind_soft", [(torn, 0), (torn + 0.2, 1.6), (down, 1.8), (down + 0.02, 0), (wake, 0), (wake + 1.5, 0.7), (end, 0.8), (s.length, 0)], 1.3, 0, 38, 1.0, 150, 5000)
    for t in np.arange(torn + 0.3, down - 0.2, 0.37):
        s.hit(t, "creak", 0.35, s.rng.uniform(-0.6, 0.6), 1, 2.4, 0.6, 60, 2400, SWELL)
        s.hit(t + 0.1, "metal_slam_01", 0.25, s.rng.uniform(-0.6, 0.6), rate=0.4, high=1600)
    explosion(s, down, 1.0)
    # sand, a small fire, a hull that ticks as it cools
    s.bed("flames", [(wake, 0), (wake + 1.5, 0.5), (end, 0.4), (s.length, 0)], 0.5, 0, 3.5, 0.8, 90, 4000, 0.5)
    for t in (1.0, 2.3, 4.1, 6.4, 8.8):
        s.hit(wake + t, "metal_sheet_05", 0.05, 0.4, rate=1.2, low=500, high=4000)
    steps(s, "desert", up + 0.4, 5, 0.6, 0.22)
    # it turns: stone and gristle a long way off
    s.hit(seen + 0.6, "cave_in", 0.35, 0.1, 0, 4, 0.5, 50, 1100, SWELL)
    s.hit(seen + 1.0, "tiger_low", 0.5, 0.1, 14.3, 17.0, 0.4, 28, 600, SWELL, 0.3)
    s.bed("turbine", [(0, 0), (seen, 0), (seen + 0.8, 0.25), (seen + 3.0, 0.5), (seen + 3.9, 1.2), (end, 1.4), (end + 0.6, 0), (s.length, 0)], 0.7, 0, 7.5, 0.4, 30, 520, 0.1)
    s.drone([(0, 0), (3, 0.3), (hit, 0.9), (down, 1), (down + 0.05, 0), (wake + 2, 0), (seen, 0.4), (end, 1.0), (s.length, 0)])
    s.held(0.8, line + 3, (50, 57, 65), 0.05)
    tune(s, 1.4, 1.15, 0.12, CELLO, -12)
    s.held(said, hit - said, (62, 63), 0.035, TREMOLO, ((0, 0), (1, 1)))
    s.brass(hit, (26, 33, 38, 39), 1.4, 0.9, 0.03)
    for i, t in enumerate(np.arange(torn + 0.3, down - 0.1, 0.29)):
        s.drum(t, 0.45 + 0.05 * i, "taiko", 34 + 4 * (i % 2))
    s.held(torn, down - torn, (62, 63, 68, 74, 75), 0.08, TREMOLO, ((0, 0.4), (1, 1)), 1.5)
    s.drum(down, 1.2, "taiko", 28)
    s.held(wake + 1.0, seen - wake, (81,), 0.02, STRINGS, ((0, 0), (0.4, 1), (1, 0.6)))
    tune(s, up + 0.2, 1.0, 0.11, PIANO, 12, TUNE[:3])
    s.held(seen, end - seen + 1.0, (38, 45, 50, 51), 0.09, STRINGS, ((0, 0), (0.6, 1), (1, 0)))
    s.brass(seen + 2.4, (26, 33, 38), 2.8, 0.6, 0.6)
    return s, dict(music=-23.0, sound=-20.0, place=(1.0, 0.15), dull=[(down + 0.1, 0), (down + 0.3, 0.8), (wake + 2.5, 0.4), (up + 1.5, 0)])


def last_flights(b):
    s = Scene("last_flights", b, 1.6, 15)
    ask, asked, reply, replied, up, end = (b[k] for k in ("ask", "asked", "reply", "replied", "up", "end"))
    s.bed("wind_soft", [(0, 0), (2, 0.6), (end, 0.5), (s.length, 0)], 0.8, 2, 38, 1.0, 150, 4000)
    engine(s, [(0, 0), (2, 0.18), (4.5, 0.34), (ask, 0.26), (up - 0.3, 0.3), (up + 0.6, 0.9), (up + 2.5, 0.8), (end - 1, 0.2), (end, 0.08), (s.length, 0)], 1.0, 1.0, 0.3)
    s.bed("crowd", [(0, 0), (2, 0.10), (5, 0.24), (ask, 0.16), (up, 0.14), (up + 2, 0.03), (s.length, 0)], 0.8, 0, 26, 0.9, 200, 2600, 0.2)
    s.bed("flames", [(0, 0), (2, 0.3), (end, 0.3), (s.length, 0)], 0.35, 0, 3.5, 0.6, 60, 900)
    for t, n, g, p in ((0.8, 13, 0.24, -0.5), (3.9, 10, 0.18, 0.5), (6.6, 14, 0.22, -0.4), (9.6, 9, 0.14, 0.4), (replied + 0.6, 12, 0.2, -0.5), (up + 4.2, 14, 0.24, 0.1)):
        tracer(s, t, n, g, p)
    for t, g, p in ((1.7, 0.5, 0.3), (4.4, 0.35, 0.2), (asked - 1.1, 0.6, 0.6), (reply + 1.4, 0.4, -0.6), (up + 6.0, 0.6, 0.2)):
        s.hit(t, "blast_far", g, p, rate=0.8, high=1800)
        s.hit(t + 0.1, "quake", 0.3 * g, p, 0, 3, 0.7, 28, 300, SWELL)
    steps(s, "city", 1.2, 13, 0.56, 0.2)
    steps(s, "city", ask - 2.0, 4, 0.5, 0.14, 0.4, 0.1)
    s.hit(up + 0.1, "motor", 0.3, 0.2, 0, 1.6, 0.7, 60, 1500, SWELL)
    s.hit(up + 1.7, "metal_slam_01", 0.4, 0.2, rate=0.7, high=2200)
    s.drone([(0, 0), (3, 0.35), (ask, 0.3), (up, 0.5), (end, 0.6), (s.length, 0)], 36.7, 0.3)
    s.held(1.0, ask - 2.0, (50, 57, 62, 65), 0.055)
    tune(s, 2.4, 1.2, 0.13)
    tune(s, 5.2, 1.2, 0.12, CELLO, -12)      # the girl looks round
    s.held(ask - 0.6, reply - ask, (46, 53, 58), 0.045)
    s.note(replied + 0.3, 62, 3.0, 0.12)
    s.note(replied + 0.9, 65, 3.0, 0.10)
    s.held(up, end - up, (50, 57, 62, 69), 0.085, STRINGS, ((0, 0), (0.45, 1), (0.8, 0.8), (1, 0)))
    s.brass(up + 0.6, (38, 45, 50), 3.6, 0.35, 1.2)
    tune(s, up + 0.8, 1.2, 0.13, HORN, 0)
    return s, dict(music=-23.0, sound=-21.0, place=(1.0, 0.12))


def hulk_falls(b):
    s = Scene("hulk_falls", b, 1.8, 16)
    limp, ask, asked, hale, haled, go, inside, shout, shouted, hit, renn, renned, end = (
        b[k] for k in ("limp", "ask", "asked", "hale", "haled", "go", "in", "shout", "shouted", "hit", "renn", "renned", "end"))
    # it dies screaming, and then the whole city is quiet
    for t in np.arange(-0.6, limp - 0.2, 2.6):
        tracer(s, max(0, t), 12, 0.24, -0.4)
        tracer(s, max(0, t) + 1.2, 9, 0.2, 0.3)
    scream(s, 0.6, limp - 0.4, 0.9, 0.1)
    for t in (0.9, 1.8, 2.9, 3.8):
        crack(s, t, 0.2, 0.1, 0.4, 3)
    for i, t in enumerate((0.9, 1.4, 1.8, 2.3)):
        s.hit(limp + t, "bfh1_hit_07", 0.5 - 0.05 * i, 0.2 - 0.1 * i, rate=0.4, high=900)
        s.hit(limp + t + 0.1, "cave_in", 0.3, 0.1, i, 2 + i, 0.6, 80, 2000, SWELL)
    s.bed("wind_soft", [(0, 0), (2, 0.4), (limp + 2, 0.7), (go, 0.7), (inside, 1.0), (hit, 1.0), (end, 0.8), (s.length, 0)], 0.9, 1, 38, 1.0, 150, 4200)
    s.bed("flames", [(0, 0), (2, 0.3), (inside, 0.2), (s.length, 0)], 0.35, 0, 3.5, 0.6, 60, 900)
    engine(s, [(0, 0), (2, 0.16), (go, 0.2), (go + 2, 0.5), (inside, 0.75), (inside + 2.0, 1.0), (hit, 0.75), (end - 1, 0.45), (end + 0.4, 0)], 1.0, 1.0, 0.2)
    # the ship in the cloud: a hull the length of a street, giving
    s.bed("rumble", [(ask - 2.6, 0), (hale, 0.5), (inside, 0.8), (hit - 0.1, 1.6), (hit + 0.6, 1.8), (hit + 5, 0.3), (s.length, 0)], 1.1, 0, 3.4, 0.45, 24, 380)
    for t in np.arange(ask - 1.8, hit, 2.3):
        g = 0.2 + 0.5 * (t - ask) / (hit - ask)
        s.hit(t, "creak", max(0.12, g), s.rng.uniform(-0.6, 0.6), 0.5, 5.5, 0.4, 35, 900, SWELL)
        s.hit(t + 0.9, "tiger_low", 0.6 * max(0.1, g), s.rng.uniform(-0.4, 0.4), 8.4, 10.2, 0.32, 28, 500, SWELL, 0.3)
    steps(s, "city", go + 0.4, 9, 0.29, 0.34)
    steps(s, "city", go - 0.5, 8, 0.28, 0.2, 0.2, 0.4)
    s.hit(inside - 0.02, "bfh1_hit_02", 0.7, 0, rate=0.7)
    s.hit(inside, "metal_slam_01", 0.6, 0, rate=0.7, high=2600)
    s.hit(inside + 0.1, "effects/vk9_seat", 0.4, 0.2)
    s.bed("crowd", [(inside - 0.4, 0), (inside + 0.2, 0.3), (shout - 0.2, 0.22), (shouted, 0.14), (shouted + 3, 0.05), (hit + 1.2, 0.22), (hit + 3, 0.02), (s.length, 0)], 0.6, 3, 24, 0.9, 200, 2200)
    # light first, and then the sound of it
    s.hit(hit + 0.9, "blast", 1.4, -0.1, rate=0.55)
    s.hit(hit + 0.95, "quake", 1.4, 0, 0, 5.3, 0.55, 24, 500, ((0, 1), (0.3, 0.8), (1, 0)))
    s.hit(hit + 1.0, "thunder", 1.1, 0.1, 0.3, 9, 0.7, 30, 2600)
    for i in range(9):
        s.hit(hit + 1.3 + 0.55 * i, "cave_in", 0.7 - 0.06 * i, s.rng.uniform(-0.7, 0.7), 0, 4, 0.5, 50, 2200, SWELL)
        s.hit(hit + 1.5 + 0.55 * i, "blast_far", 0.6 - 0.05 * i, s.rng.uniform(-0.7, 0.7), rate=0.6)
    # the streets go out, one after another, up to hers
    for i, t in enumerate(np.arange(hit + 0.5, hit + 4.2, 0.62)):
        s.hit(t, "bfh1_hit_02", 0.16 + 0.03 * i, -0.6 + 0.1 * i, rate=0.5, high=1000)
    s.drone([(0, 0.4), (limp, 1.0), (limp + 0.3, 0), (ask - 1, 0.2), (go, 0.7), (hit, 1.1), (hit + 5, 0.5), (end, 0.3), (s.length, 0)], 36.7, 0.42)
    s.held(0.1, limp - 0.1, (62, 63, 68, 74, 75), 0.07, TREMOLO, ((0, 0.4), (1, 1)), 1.0)
    s.brass(limp - 0.9, (29, 36, 41, 42), 1.0, 0.7, 0.3)
    s.held(limp + 2.2, ask - limp, (57, 62, 66), 0.045, STRINGS, ((0, 0), (0.4, 1), (1, 0.4)))   # nearly the end of it
    tune(s, limp + 2.6, 1.1, 0.11, PIANO, 12, TUNE[:3])
    s.held(asked + 0.2, go - asked, (38, 45, 50, 51, 57), 0.09, STRINGS, ((0, 0), (1, 1)), -1.0)
    s.brass(asked + 0.7, (26, 33, 38, 39), 3.2, 0.7, 0.9)
    for i, t in enumerate(np.arange(go, inside - 0.05, 0.27)):
        s.drum(t, 0.45 + 0.035 * i, "taiko", 34 + 4 * (i % 2))
    s.drum(inside, 0.9, "taiko", 30)
    s.held(shout, hit - shout, (50, 57, 62, 65, 69), 0.10, STRINGS, ((0, 0), (0.5, 0.8), (1, 1)))
    tune(s, shouted + 0.4, 1.5, 0.17, HORN, 0)
    s.held(shouted + 2, hit - shouted - 1.6, (69, 74, 77), 0.05, CHOIR, ((0, 0), (1, 1)))
    s.brass(hit + 0.9, (26, 33, 38, 41), 3.0, 1.0, 0.05)
    s.drum(hit + 0.9, 1.2, "taiko", 28)
    s.drum(hit + 0.9, 0.9, "timpani", 33)
    tune(s, hit + 4.6, 1.25, 0.13, CELLO, -12)
    s.held(hit + 4.4, renn - hit, (38, 45, 53), 0.05)
    s.held(renned + 0.3, end - renned, (50, 51), 0.035, STRINGS, ((0, 0), (0.4, 1), (1, 0)))
    return s, dict(music=-22.0, sound=-19.0, place=(1.6, 0.16))


def it_walks(b):
    s = Scene("it_walks", b, 1.5, 17)
    stir, rise, roar, varga, end = (b[k] for k in ("stir", "rise", "roar", "varga", "end"))
    pulse(s, 0.4, end, 1.6, [(0, 0.7), (stir, 0.6), (roar, 0.4), (end, 0.5)])
    s.bed("rumble", [(0, 0), (1, 0.35), (stir, 0.4), (rise, 0.7), (roar, 1.0), (end, 0.4), (s.length, 0)], 0.8, 0, 3.4, 0.45, 24, 420)
    steps(s, "ship", 0.5, 7, 0.6, 0.18)
    for t, g in ((stir - 0.1, 0.35), (stir + 1.0, 0.3), (rise, 0.6), (rise + 1.3, 0.6), (rise + 2.4, 0.5)):
        s.hit(t, "creak", g, -0.3, 0.6, 4.0, 0.45, 40, 1500, SWELL)
        s.hit(t + 0.2, "cave_in", 0.5 * g, -0.3, 0, 3, 0.7, 120, 3000, SWELL)
        crack(s, t + 0.3, 0.35 * g, -0.3, 0.4, 4)
    for i in range(1, 5):
        footfall(s, b[f"step{i}"], 0.8 + 0.1 * i, (-0.1, -0.5, 0.0, -0.4)[i - 1])
        s.hit(b[f"step{i}"] - 0.9, "tiger_low", 0.2, -0.3, 9.0, 9.6, 0.45, 40, 800, SWELL, 0.1)
    growl(s, stir + 0.8, 0.45, -0.3, 8.6, 1.6, 0.42)
    scream(s, roar - 0.15, 2.4, 1.3, -0.1)
    s.drone([(0, 0), (2, 0.4), (rise, 0.7), (roar, 1.1), (roar + 2.4, 0.3), (end, 0.6), (s.length, 0)], 36.7, 0.36)
    s.held(0.6, stir - 0.4, (50, 51), 0.035, STRINGS, ((0, 0), (1, 1)))
    s.held(rise, roar - rise, (38, 45, 50, 51, 56), 0.10, STRINGS, ((0, 0), (1, 1)), 1.0)
    for i, t in enumerate(np.arange(rise + 0.3, roar - 0.1, 0.42)):
        s.drum(t, 0.25 + 0.06 * i, "taiko", 34)
    s.brass(roar, (26, 33, 38, 39), 2.2, 1.0, 0.05)
    s.brass(varga + 1.3, (26, 33, 38), 1.6, 0.6, 0.1)
    return s, dict(music=-22.5, sound=-19.5, place=(1.6, 0.2))


def the_choice(b):
    s = Scene("the_choice", b, 1.8, 18)
    show, renn, renned, hale, haled, last, throw, burn, end = (b[k] for k in ("show", "renn", "renned", "hale", "haled", "end2", "throw", "burn", "end"))
    s.bed("rumble", [(0, 0), (1.5, 0.35), (burn, 0.5), (burn + 0.3, 1.0), (end, 0.7), (s.length, 0)], 0.7, 0, 3.4, 0.45, 24, 420)
    pulse(s, 0.6, show, 1.35, [(0, 0.5), (show, 0.6)])
    t, every = show + 0.2, 1.35      # quicker, the longer you hold them
    while t < throw:
        s.hit(t, "heart", 0.5 + 0.5 * (t - show) / (throw - show), 0, 0, 1.2, 0.85, 40, 900)
        t += every
        every = max(0.55, every * 0.955)
    s.bed("static", [(renn - 0.3, 0), (renn - 0.28, 0.2), (last + 0.2, 0.2), (last + 0.22, 0), (s.length, 0)], 0.5, 0, 11, 1.0, 500, 4200, 0.2)
    steps(s, "ship", 0.5, 8, 0.58, 0.2)
    s.hit(show + 0.2, "effects/vk9_grip", 0.2, 0, high=3000)
    for t in np.arange(show + 2.0, throw - 0.4, 1.7):
        s.hit(t, "creak", 0.10 + 0.012 * t, 0, 2, 3.4, 0.8, 90, 1800, SWELL)
    s.hit(throw - 0.05, "effects/vk9_grip", 0.4, 0, high=3500)
    s.hit(throw, "cave_in", 0.2, 0, 0.5, 1.2, 1.2, 300, 3500, SWELL)
    s.hit(burn, "burst", 1.1, 0, rate=0.7, high=3600)
    s.hit(burn, "blast", 0.8, 0, rate=0.7)
    scream(s, burn + 0.1, 2.6, 0.8)
    s.bed("flames", [(burn, 0), (burn + 0.2, 1.4), (end, 1.0), (s.length, 0)], 1.0, 0, 3.5, 0.75, 70, 5000)
    for i in range(6):
        crack(s, burn + 0.6 + 0.7 * i, 0.25, s.rng.uniform(-0.5, 0.5), 0.5, 3)
    s.drone([(0, 0), (3, 0.4), (throw, 0.8), (throw + 0.1, 0), (burn, 1.0), (end, 0.7), (s.length, 0)], 36.7, 0.34)
    s.held(0.8, show + 1, (50, 57, 63), 0.05)
    s.held(renn, renned - renn + 0.4, (57, 62, 66, 69), 0.055, CHOIR, ((0, 0), (0.5, 1), (1, 0.3)))     # how sweet it sounds
    s.held(hale - 0.3, haled - hale + 1.4, (45, 52, 53), 0.05)
    s.held(haled + 0.8, last - haled, (57, 61, 62, 68), 0.055, CHOIR, ((0, 0), (0.6, 1), (1, 0)))
    s.held(last + 0.2, throw - last - 0.3, (50, 51, 57, 58, 62, 63), 0.09, STRINGS, ((0, 0), (1, 1)), 1.0)
    s.held(last + 1.0, throw - last - 1.1, (80, 81, 86), 0.05, TREMOLO, ((0, 0), (1, 1)))
    s.brass(burn, (26, 38, 45, 50, 54), 3.4, 0.9, 0.04)     # for the first time, major
    s.drum(burn, 1.1, "taiko", 28)
    tune(s, burn + 0.9, 1.1, 0.2, HORN, 0, HOME)
    s.held(burn + 0.4, end - burn, (50, 57, 62, 66), 0.09)
    return s, dict(music=-22.5, sound=-21.0, place=(1.5, 0.16))


def after(b):
    # when nobody found Lin: no answer to the tune, and a dark place to end in
    dark = b.get("dark")
    s = Scene("lost" if dark else "after", b, 2.2, 19)
    drop, ask, asked, hale, haled, new, lin, lined, end = (b[k] for k in ("drop", "ask", "asked", "hale", "haled", "cut", "lin", "lined", "end"))
    s.bed("wind_soft", [(0, 0), (3, 0.5), (drop, 0.5), (drop + 7, 0.95), (haled, 0.8), (new - 1, 0), (new + 1, 0), (new + 3, 0.22), (end, 0.2), (s.length, 0)], 0.9, 0, 38, 1.0, 150, 4600)
    # all of it breathing together, and coming
    s.bed("crickets", [(0, 0), (3, 0.16), (drop, 0.2), (drop + 5, 0.0), (s.length, 0)], 0.35, 0, 11.4, 0.45, 500, 3500)
    for t in np.arange(1.0, drop + 2.2, 0.9):
        growl(s, t, 0.13, s.rng.uniform(-0.7, 0.7), (8.6, 9.1, 14.3, 15.6)[int(t * 3) % 4], 1.1, 0.7)
        s.hit(t + 0.4, "cave_in", 0.07, s.rng.uniform(-0.6, 0.6), 1, 2, 1.0, 300, 3500, SWELL)
    # they fall over, the far ones first
    for i, u in enumerate(np.linspace(0, 1, 12)):
        t = drop + 1.4 + 3.6 * u
        s.hit(t + 0.55, "bfh1_hit_02", 0.12 + 0.35 * u * u, s.rng.uniform(-0.6, 0.6), rate=0.6, high=1500)
        s.hit(t + 0.5, "cave_in", 0.06 + 0.12 * u, s.rng.uniform(-0.6, 0.6), 0.5, 1.6, 1.1, 300, 3800, SWELL)
    s.hit(drop, "quake", 0.4, 0, 0, 5, 0.5, 26, 260, SWELL)
    s.bed("static", [(hale - 0.3, 0), (hale - 0.28, 0.16), (haled + 0.2, 0.16), (haled + 0.22, 0), (s.length, 0)], 0.4, 0, 11, 1.0, 500, 4200, 0.2)
    # a morning
    s.bed("crowd", [(new, 0), (new + 3, 0.05), ((dark or end) - 1, 0.05), (dark or end, 0)], 0.35, 8, 22, 0.8, 200, 1200, 0.5)
    for t in (1.8, 3.9, 6.2):
        s.hit(new + t, "cave_in", 0.08, 0.3, 1.0, 1.5, 1.2, 400, 4500, SWELL)
    s.drone([(0, 0), (3, 0.5), (drop, 0.8), (drop + 4.5, 0.0), (s.length, 0)], 36.7, 0.3)
    s.held(1.0, drop - 0.8, (50, 51, 57), 0.05, STRINGS, ((0, 0), (1, 1)))
    s.held(drop, 5.5, (62, 66, 69, 74), 0.05, CHOIR, ((0, 0), (0.5, 1), (1, 0)))
    tune(s, drop + 5.8, 1.35, 0.15, CELLO, -12)
    s.held(drop + 5.6, ask - drop - 4.4, (50, 57, 62), 0.05)
    s.held(asked + 0.4, hale - asked + 1.0, (46, 53, 58, 62), 0.045)
    s.held(haled + 0.2, new - haled - 0.4, (45, 52, 57, 61), 0.05, STRINGS, ((0, 0), (0.4, 1), (1, 0)))
    # the same four notes, and this time they arrive
    tune(s, new + 1.2, 1.15, 0.16, PIANO, 12, HOME)
    if dark:
        s.held(new + 1.0, dark - new - 1.5, (50, 57, 62, 66), 0.05, STRINGS, ((0, 0), (0.3, 1), (1, 0)))
        s.bed("wind_soft", [(0, 0), (dark, 0), (dark + 2, 0.35), (end - 1.5, 0.35), (s.length, 0)], 0.7, 5, 20, 0.7, 60, 700)
        for t in (1.2, 4.7, 8.9):
            s.hit(dark + t, "cave_in", 0.10, -0.4, 1.0, 1.8, 0.8, 150, 2200, SWELL)
        s.held(dark + 0.6, end - dark - 1.0, (38, 45, 52), 0.05, STRINGS, ((0, 0), (0.4, 1), (1, 0)))
        s.note(lined + 1.2, 81, 3.5, 0.07)
        s.note(lined + 2.6, 74, 3.5, 0.06)
        return s, dict(music=-22.5, sound=-25.0, place=(1.8, 0.2))
    s.held(new + 1.0, lin - new + 3, (50, 57, 62, 66), 0.05, STRINGS, ((0, 0), (0.3, 1), (1, 0.4)))
    s.held(lin + 3.6, lined - lin - 1.0, (43, 50, 59, 62), 0.045)
    tune(s, lined + 0.5, 1.2, 0.17, PIANO, 0, HOME)
    s.held(lined + 0.3, end - lined + 1.0, (38, 50, 57, 62, 66, 69), 0.075, STRINGS, ((0, 0), (0.45, 1), (0.75, 0.9), (1, 0)))
    s.note(lined + 5.6, 86, 3.5, 0.08)
    return s, dict(music=-22.5, sound=-25.0, place=(1.8, 0.2))


def whiteout(b):
    s = Scene("whiteout", b, 1.8, 21)
    lost, found, drop, back, end = (b[k] for k in ("lost", "found", "drop", "back", "end"))
    # you can't hear your own boots, until all at once you can
    s.bed("wind_soft", [(0, 0), (1.6, 1.0), (lost, 1.25), (found, 1.35), (drop, 1.2), (drop + 2.2, 0.28), (back, 0.22), (end, 0.7), (s.length, 0)], 1.5, 0, 38, 1.25, 110, 5200)
    s.bed("wind_soft", [(0, 0), (1.6, 0.8), (found, 1.2), (drop, 1.0), (drop + 1.6, 0.05), (end, 0.4), (s.length, 0)], 0.9, 6, 34, 0.6, 40, 900)
    steps(s, "arctic", 0.7, int((found + 0.5 - 0.7) / 0.66), 0.66, 0.42)
    steps(s, "arctic", drop + 1.0, 4, 0.72, 0.2)
    s.bed("static", [(0, 0), (2.2, 0), (2.22, 0.14), (b["lined"] + 0.2, 0.2), (b["lined"] + 0.25, 0), (s.length, 0)], 0.45, 0, 11, 1.0, 500, 4200, 0.2)
    for t, g in ((found - 0.2, 0.25), (drop + 1.4, 0.5), (drop + 2.4, 0.3)):
        s.hit(t, "creak", g, 0.2, 0.6, 4.0, 0.5, 40, 1600, SWELL)
    s.hit(drop + 0.6, "quake", 0.35, 0, 0, 5, 0.5, 26, 260, SWELL)
    s.drone([(0, 0), (2, 0.4), (lost, 0.5), (drop, 0.2), (drop + 1.4, 0.8), (end, 0.5), (s.length, 0)], 36.7, 0.3)
    s.held(1.0, lost - 0.4, (74, 75), 0.03, TREMOLO, ((0, 0), (1, 1)))
    s.held(lost, found - lost + 0.6, (62, 63, 74), 0.045, STRINGS, ((0, 0), (1, 1)))
    s.held(drop + 0.9, 6.4, (38, 45, 52, 57), 0.09, STRINGS, ((0, 0), (0.3, 1), (1, 0.2)))
    s.held(drop + 1.2, 5.8, (64, 69, 76), 0.045, CHOIR, ((0, 0), (0.4, 1), (1, 0)))
    s.drum(drop + 1.2, 0.8, "taiko", 28)
    tune(s, drop + 2.0, 1.3, 0.13, HORN, 0)
    return s, dict(music=-23.0, sound=-20.0, place=(1.2, 0.1))


def rime_breathes(b):
    s = Scene("rime_breathes", b, 1.6, 22)
    ask, breath, breath2, crk, burst, up, slam, end = (b[k] for k in ("ask", "breath", "breath2", "crack", "burst", "up", "slam", "end"))
    s.bed("wind_soft", [(0, 0), (1.5, 0.45), (burst, 0.4), (end, 0.5), (s.length, 0)], 0.8, 3, 36, 0.9, 120, 3600)
    steps(s, "arctic", 0.4, 5, 0.7, 0.3)
    for t, g in ((breath, 1.6), (breath2, 2.3)):      # in, and out
        s.hit(t - 0.9, "tiger_low", 0.28 * g, 0, 9.0, 10.0, 0.42, 30, 500, SWELL, 0.15)
        s.hit(t, "burst", 0.12 * g, 0, 0.3, 2.2, 0.5, 200, 2600, SWELL, 0.2)
        growl(s, t + 0.1, 0.65 * g, 0, 8.6, 1.7, 0.4)
        s.hit(t - 0.4, "creak", 0.3 * g, 0.1, 0.6, 3.6, 0.42, 40, 1300, SWELL)
        s.hit(t + 0.5, "cave_in", 0.10 * g, 0, 1, 2.5, 1.1, 400, 4200, SWELL)
    for i in range(6):
        crack(s, crk + 0.18 * i, 0.22 + 0.06 * i, 0.12 * (i - 3), 0.5, 3)
    explosion(s, burst, 0.75)
    s.hit(burst + 0.1, "cave_in", 1.0, 0, 0, 4, 0.8, 90, 5000, ((0, 1), (0.4, 0.8), (1, 0)))
    scream(s, up, 1.9, 1.25)
    footfall(s, up + 0.7, 0.7, -0.2)
    footfall(s, slam, 1.25, 0)
    s.hit(slam, "quake", 0.9, 0, 0, 4, 0.7, 26, 500, ((0, 1), (0.3, 0.6), (1, 0)))
    crack(s, slam + 0.1, 0.4, 0, 0.5, 5)
    s.drone([(0, 0), (2, 0.5), (breath2, 0.8), (burst, 1.0), (burst + 0.1, 0.5), (end, 0.9), (s.length, 0)], 36.7, 0.34)
    s.held(0.8, ask - 0.4, (50, 51), 0.035, STRINGS, ((0, 0), (1, 1)))
    s.held(breath2 - 0.3, burst - breath2 + 0.3, (38, 45, 50, 51, 56), 0.10, STRINGS, ((0, 0), (1, 1)), 1.0)
    s.brass(burst, (26, 33, 38, 39), 2.0, 0.8, 0.05)
    s.brass(slam, (26, 33, 38, 44), 1.8, 1.0, 0.05)
    s.drum(slam, 1.1, "taiko", 28)
    s.drum(slam, 0.8, "timpani", 33)
    return s, dict(music=-22.5, sound=-19.5, place=(1.3, 0.14))


def what_they_did(b):
    s = Scene("what_they_did", b, 2.0, 23)
    one, twod, beat, every, answer, ask, renn, rennd, up, end = (b[k] for k in ("one", "twod", "pulse", "every", "answer", "ask", "renn", "rennd", "up", "end"))
    s.bed("wind_soft", [(0, 0), (2, 0.3), (up, 0.3), (up + 4.5, 0.6), (end, 0.5), (s.length, 0)], 0.7, 5, 36, 0.8, 100, 2600)
    steps(s, "ship", 0.5, 9, 0.68, 0.16)
    steps(s, "ship", up + 0.4, 7, 0.68, 0.16)
    # his recording: wind over an open field, on a small speaker
    s.bed("wind_soft", [(0, 0), (one - 1.6, 0), (one - 0.6, 0.5), (beat - 0.5, 0.5), (beat - 0.1, 0), (s.length, 0)], 0.7, 11, 30, 1.5, 700, 3400, 0.15)
    s.bed("static", [(0, 0), (one - 1.6, 0.0), (one - 1.5, 0.10), (beat - 0.6, 0.10), (beat - 0.3, 0.5), (beat, 0), (s.length, 0)], 0.5, 0, 11, 1.0, 700, 4200, 0.15)
    # what the Array sends, and what comes back
    t = beat + 0.76
    while t < up + 0.5:
        s.hit(t, "heart", 0.5 if t < ask - 1 else 0.3, 0.1, 0, 0.9, 1.25, 60, 1800)
        t += every
    t = answer + 0.3
    while t < end - 1.0:
        far = t > up
        s.hit(t, "heart", 0.9 if not far else 1.1, -0.1, 0, 1.4, 0.55, 24, 500)
        s.hit(t - 0.1, "tiger_low", 0.10, -0.1, 9.0, 9.6, 0.4, 40, 600, SWELL, 0.1)
        t += every
    s.bed("static", [(0, 0), (renn - 0.3, 0), (renn - 0.28, 0.16), (rennd + 0.2, 0.16), (rennd + 0.22, 0), (s.length, 0)], 0.4, 0, 11, 1.0, 500, 4200, 0.2)
    s.drone([(0, 0), (3, 0.3), (beat, 0.3), (answer, 0.8), (ask, 0.4), (rennd, 0.4), (end - 2, 1.0), (s.length, 0)], 36.7, 0.3)
    # a good memory, and it is one
    tune(s, one - 0.4, 1.5, 0.13, PIANO, 0)
    s.held(one, 6.5, (50, 57, 62, 65), 0.045, STRINGS, ((0, 0), (0.4, 1), (1, 0.4)))
    s.held(b["two"], twod - b["two"], (46, 53, 58, 62), 0.045, STRINGS, ((0, 0), (0.4, 1), (1, 0)))
    s.held(answer + 0.2, ask - answer - 1.0, (50, 51, 57, 63), 0.06, STRINGS, ((0, 0), (0.3, 1), (1, 0)), 0.5)
    s.held(answer + 0.2, 4.0, (74, 75), 0.04, CHOIR, ((0, 0), (0.4, 1), (1, 0)))
    s.held(renn, rennd - renn + 1.4, (45, 52, 57), 0.05, STRINGS, ((0, 0), (0.6, 1), (1, 0)))
    tune(s, rennd + 0.6, 1.3, 0.12, CELLO, -12)
    s.held(up + 1.2, end - up - 1.2, (50, 57, 62, 64, 69), 0.09, STRINGS, ((0, 0), (0.85, 1), (1, 0.4)))
    s.held(up + 4.6, end - up - 4.8, (69, 70, 76), 0.055, CHOIR, ((0, 0), (0.8, 1), (1, 0)))
    tune(s, up + 5.0, 1.3, 0.12, PIANO, 12)
    return s, dict(music=-22.5, sound=-23.0, place=(1.5, 0.16))


def other_voice(b):
    s = Scene("other_voice", b, 1.8, 24)
    hiss, one, oned, two, twod, three, threed, see, past, still, hot, end = (b[k] for k in ("hiss", "one", "oned", "two", "twod", "three", "threed", "see", "past", "still", "hot", "end"))
    # a hull that has stood in the sun, and wind across the hole in it
    s.bed("wind_soft", [(0, 0), (1.5, 0.5), (see, 0.45), (still, 0.2), (end, 0.1), (end + 0.02, 0), (s.length, 0)], 0.8, 6, 36, 0.8, 120, 2600, -0.4)
    for t, g in ((1.3, 0.12), (8.6, 0.10), (15.9, 0.10), (20.4, 0.12)):
        s.hit(t, "creak", g, s.rng.uniform(-0.5, 0.5), s.rng.uniform(0.5, 3), 5.0, 0.5, 50, 1800, SWELL)
    steps(s, "ship", 0.7, 3, 0.8, 0.12)
    steps(s, "ship", oned - 0.4, 8, 0.6, 0.18, 0.2, -0.2)
    steps(s, "ship", three - 0.1, 5, 0.6, 0.16, -0.2, 0.2)
    # a set that nobody has the frequency of
    s.bed("static", [(0, 0), (hiss, 0), (hiss + 0.02, 0.5), (one - 0.2, 0.26), (oned + 0.3, 0.26), (oned + 0.4, 0.08), (two - 0.3, 0.08), (two - 0.2, 0.26), (twod + 0.2, 0.26), (twod + 0.3, 0.08), (three - 0.3, 0.08), (three - 0.2, 0.26), (threed + 0.15, 0.3), (threed + 0.17, 0), (s.length, 0)], 0.55, 0, 11, 1.0, 500, 4200, 0.2)
    s.hit(two + 1.0, "effects/vk9_grip", 0.10, -0.2, high=3000)
    # what comes in through the side of the ship
    s.hit(see - 0.05, "quake", 0.5, -0.4, 0, 4, 0.7, 26, 420, ((0, 0), (0.1, 1), (1, 0)))
    s.bed("turbine", [(0, 0), (see, 0), (see + 0.4, 0.5), (still, 0.6), (hot, 0.8), (end, 1.4), (end + 0.02, 0), (s.length, 0)], 0.7, 0, 7.5, 0.4, 30, 520, -0.3)
    s.bed("jet", [(0, 0), (still, 0), (hot, 0.35), (end, 1.3), (end + 0.02, 0), (s.length, 0)], 0.9, 0, 10, 1.1, 700, 6500, -0.1)
    for i in range(7):
        s.hit(past + 0.5 + 0.55 * i, "metal_sheet_05", 0.05 + 0.02 * i, s.rng.uniform(-0.6, 0.6), rate=0.8, low=200, high=3000)
    s.drone([(0, 0), (3, 0.3), (one, 0.4), (threed, 0.4), (see, 0.8), (end, 1.2), (end + 0.02, 0), (s.length, 0)], 36.7, 0.32)
    s.held(one - 0.2, oned - one + 1.0, (45, 52, 57), 0.045, STRINGS, ((0, 0), (0.5, 1), (1, 0)))
    tune(s, oned + 0.2, 1.1, 0.12, PIANO, 0, TUNE[:3])
    s.held(two, twod - two + 1.0, (50, 56, 57), 0.05, STRINGS, ((0, 0), (0.5, 1), (1, 0.2)))
    s.held(two + 1.0, twod - two + 0.6, (74, 75), 0.022, TREMOLO, ((0, 0), (0.6, 1), (1, 0)))
    s.held(three, see - three, (46, 53, 58, 59), 0.055, STRINGS, ((0, 0), (0.8, 1), (1, 0.4)))
    s.brass(see, (26, 33, 38), 1.6, 0.5, 0.3)
    s.held(see, end - see, (50, 51, 56, 57), 0.085, STRINGS, ((0, 0.1), (0.4, 0.4), (1, 1)), 2.0)
    s.held(past, end - past, (80, 81, 86, 87), 0.05, TREMOLO, ((0, 0), (1, 1)), 1.5)
    t, gap = still, 0.62
    while t < end - 0.1:
        s.drum(t, 0.3 + 0.5 * (t - still) / (end - still), "taiko", 30)
        t, gap = t + gap, max(0.16, gap * 0.86)
    # the picture goes out, and so does everything else
    for mix in (s.music, s.sound):
        mix *= s.env((0, 1), (end - 0.05, 1), (end + 0.02, 0.0), (s.length, 0.0))[:, None]
    return s, dict(music=-23.0, sound=-21.0, place=(0.9, 0.2))


def sky_opens(b):
    s = Scene("sky_opens", b, 1.8, 25)
    crk, fall, down, quiet, over, ask, asked, renn, rennd, hale, haled, end = (b[k] for k in ("crack", "fall", "down", "quiet", "over", "ask", "asked", "renn", "rennd", "hale", "haled", "end"))
    # it splits from the top, and then it all comes down
    for i in range(7):
        crack(s, crk + 0.2 * i, 0.25 + 0.05 * i, 0.12 * (i - 3), 0.45, 3)
    s.hit(crk, "blast_far", 0.7, 0, rate=0.8)
    s.hit(crk + 0.4, "creak", 0.5, 0.1, 0.6, 4.0, 0.42, 40, 1500, SWELL)
    scream(s, crk + 0.3, 2.0, 0.9)
    s.hit(fall, "quake", 1.1, 0, 0, 6, 0.75, 26, 650, ((0, 0.3), (0.4, 1), (1, 0)))
    for i, t in enumerate(np.arange(fall + 0.3, down + 0.6, 0.42)):
        s.hit(t, "cave_in", 0.5 + 0.08 * i, 0.3 * (-1) ** i, 0.2 * i, 4, 0.75, 80, 4200, ((0, 1), (0.5, 0.7), (1, 0)))
        s.hit(t + 0.1, "bfh1_hit_07", 0.55, 0.2 * (-1) ** i, rate=0.42 + 0.05 * (i % 3))
    explosion(s, down - 0.2, 0.9)
    s.bed("wind_soft", [(0, 0), (1, 0.3), (fall + 1, 0.8), (down + 1.5, 1.3), (quiet, 0.35), (over - 1, 0.35), (over + 1, 0.6), (end, 0.4), (s.length, 0)], 1.0, 3, 38, 1.1, 150, 5000)
    for t in (1.4, 2.1, 3.0):
        s.hit(down + t, "cave_in", 0.12, s.rng.uniform(-0.4, 0.4), 1, 2.6, 1.0, 200, 4000)
    # and nothing. Then a dozen ships, from behind
    keys = [(0, 0), (quiet, 0), (quiet + 1.5, 0.08), (over - 1.6, 0.4), (over, 1.3), (over + 1.6, 0.9), (over + 5, 0.6), (hale, 0.25), (end, 0.08), (s.length, 0)]
    engine(s, keys, 1.2, 0.8, 0.0)
    for i, (t, p) in enumerate(((0.0, -0.1), (0.75, 0.5), (1.0, -0.5), (1.8, 0.1), (2.3, 0.6), (2.6, -0.6), (3.3, -0.2), (3.9, 0.3), (4.4, -0.7), (4.9, 0.7), (5.4, 0.0), (6.1, -0.3))):
        g = 0.55 * 0.92 ** i
        s.hit(over + t - 1.1, "jet", g, p, 0.4 * i, 0.4 * i + 2.6, 0.9, 90, 4600, ((0, 0), (0.42, 1), (1, 0)), 0.2)
    s.bed("static", [(0, 0), (renn - 0.3, 0), (renn - 0.28, 0.14), (rennd + 0.2, 0.14), (rennd + 0.22, 0), (hale - 0.5, 0), (hale - 0.48, 0.3), (haled + 0.2, 0.3), (haled + 0.22, 0), (s.length, 0)], 0.45, 0, 11, 1.0, 500, 4200, 0.2)
    s.drone([(0, 0), (crk, 0.6), (down, 1.0), (down + 1.5, 0), (quiet, 0), (over, 0.7), (rennd, 0.4), (end - 2, 0.9), (s.length, 0)])
    s.brass(crk + 0.2, (26, 33, 38), 1.4, 0.6, 0.3)
    s.held(fall, down - fall, (62, 63, 68, 74), 0.07, TREMOLO, ((0, 0.3), (1, 1)), 1.5)
    for i, t in enumerate(np.arange(fall, down, 0.31)):
        s.drum(t, 0.4 + 0.05 * i, "taiko", 34 + 4 * (i % 2))
    s.brass(down - 0.2, (26, 33, 38, 45), 2.2, 0.9, 0.05)
    s.drum(down - 0.2, 1.2, "taiko", 28)
    s.drum(down - 0.2, 0.9, "timpani", 33)
    # they have won, for as long as it takes to look up
    tune(s, down + 2.0, 1.1, 0.14, HORN, -12)
    s.held(quiet - 1.0, over - quiet + 1.0, (50, 57, 62, 66), 0.05, STRINGS, ((0, 0), (0.7, 1), (1, 0.2)))
    s.brass(over - 0.3, (26, 33, 38, 41), 3.4, 0.75, 0.5)
    s.held(over - 0.4, asked - over + 1.6, (50, 53, 57, 62), 0.09, STRINGS, ((0, 0), (0.3, 1), (1, 0.3)))
    for i, t in enumerate(np.arange(over, ask - 0.4, 0.625)):
        s.drum(t, 0.45 - 0.04 * i, "taiko", 30)
    s.held(renn, rennd - renn + 1.0, (45, 52, 61), 0.045, STRINGS, ((0, 0), (0.6, 1), (1, 0)))
    s.held(hale - 0.2, end - hale - 0.4, (46, 53, 57, 58), 0.07, STRINGS, ((0, 0), (0.7, 1), (1, 0.2)))
    tune(s, hale + 0.6, 1.3, 0.12, CELLO, -12)
    s.brass(haled + 0.4, (26, 33, 38), 1.6, 0.45, 0.6)
    return s, dict(music=-22.5, sound=-19.5, place=(1.8, 0.16))


if __name__ == "__main__":
    args = sys.argv[1:]
    preview = Path(args.pop(args.index("--preview") + 1)) if "--preview" in args else None
    args = [a for a in args if a != "--preview"]
    found = beats(args[0])
    for name in args[1:] or [n for n in found if n in globals()]:
        # one scene can end two ways (after): its beats say which
        for b in found[name]:
            scene, how = globals()[name](b)
            scene.finish(preview=preview / f"{scene.name}.wav" if preview else None, **how)
