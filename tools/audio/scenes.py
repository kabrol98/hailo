"""Music and sound for the cutscenes, written to the beats each one prints.

    python tools/audio/scenes.py <log of a scene playing> [scene ...] [--preview <folder>]

One tune runs through all of them, four notes that don't settle until the last
scene. README.md lists the recordings; nothing but the orchestra and a low drone
is synthesized.
"""

import sys
from pathlib import Path

import numpy as np
from recordings import cut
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


if __name__ == "__main__":
    args = sys.argv[1:]
    preview = Path(args.pop(args.index("--preview") + 1)) if "--preview" in args else None
    args = [a for a in args if a != "--preview"]
    found = beats(args[0])
    for name in args[1:] or [n for n in found if n in globals()]:
        scene, how = globals()[name](found[name])
        scene.finish(preview=preview / f"{name}.wav" if preview else None, **how)
