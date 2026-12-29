"""Score and sound for the Brood Mother's waking, cut to its beats.

    python tools/audio/brood_wakes.py build/brood/wakes.json

Writes two stems as long as the scene: music, and everything she and the
ground do, with Okafor's gunfire. The scene plays the voices itself.
"""

import json
import sys
from pathlib import Path

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf
from orchestra import sample
from recordings import R, band, cut, shaped, unit

data = json.loads(Path(sys.argv[1]).read_text())
B = data["beats"]
LENGTH = B["end"] + 2.5
N = round(LENGTH * R)
T = np.arange(N) / R
rng = np.random.default_rng(77)
OUT = Path("assets/audio/scene")


def env(*keys):
    return np.interp(T, [k[0] for k in keys], [k[1] for k in keys])


def noise(n=N):
    return rng.normal(size=n) * 0.3


def wander(hz, n=N):
    k = int(n / R * hz) + 4
    return np.interp(np.arange(n) / R, np.arange(k) / hz, rng.uniform(-1, 1, k))


def room(x, seconds, bright=4500, wet=0.3):
    """A big soft tail, different in each ear."""
    n = int(seconds * R)
    out = []
    for _ in range(2):
        tail = rng.normal(size=n) * np.exp(-6.2 * np.arange(n) / n)
        tail = band(tail, 90, bright, 1)
        tail[: int(0.012 * R)] = 0
        tail /= np.sqrt((tail**2).sum())
        out.append(tail)
    x = np.atleast_2d(x.T).T
    if x.shape[1] == 1:
        x = np.repeat(x, 2, 1)
    return x + wet * np.stack([sig.fftconvolve(x[:, c], out[c])[: len(x)] for c in range(2)], 1)


def put(mix, at, x, gain=1.0, pan=0.0):
    i = round(at * R)
    if i < 0:
        x, i = x[-i:], 0
    x = x[: len(mix) - i]
    if x.ndim == 1:
        a = (pan + 1) * np.pi / 4
        x = np.stack([x * np.cos(a), x * np.sin(a)], 1) * 1.2
    mix[i : i + len(x)] += gain * x


# ------------------------------------------------------------------ music
def brass(at, notes, dur, gain, swell=0.25, ins=(57, 58, 61, 43)):
    """Low brass and basses together, pushed until they rasp."""
    n = round((dur + 1.2) * R)
    out = np.zeros((n, 2))
    for i, key in enumerate(notes):
        for j, v in enumerate(ins):
            for cents in (-7, 6):
                x = sample(v, key, dur)
                x = sig.resample(x, round(len(x) * 2 ** (-cents / 1200)))[:n]
                e = np.minimum(1, np.arange(len(x)) / (swell * R)) ** 1.5
                put(out, 0, x * e, 0.2, np.clip(0.5 * (i - 1) + 0.12 * cents / 7, -0.8, 0.8))
    x = np.tanh(2.4 * out) * 0.6
    grow = 900 + 3400 * np.sin(np.pi * np.clip(np.arange(n) / R / dur, 0, 1)) ** 0.7
    low, high = band(x[:, 0], 0, 900), band(x[:, 0], 0, 4300)
    low2, high2 = band(x[:, 1], 0, 900), band(x[:, 1], 0, 4300)
    k = (grow - 900) / 3400
    put(music, at, np.stack([low + (high - low) * k, low2 + (high2 - low2) * k], 1), gain)


def strings(at, dur, notes, gain, swell=None, bend=0.0, ins=48):
    """A held cluster. bend: semitones it slides up as it goes."""
    n = round(dur * R)
    for i, key in enumerate(notes):
        x = sample(ins, key, 6.0)
        loop = x[round((0.0 if ins == 44 else 1.2) * R) : round(5.6 * R)]
        fade = round(0.25 * R)
        y = np.zeros(n + len(loop))
        w = np.ones(len(loop))
        w[:fade], w[-fade:] = np.linspace(0, 1, fade), np.linspace(1, 0, fade)
        k = 0
        while k < n:
            y[k : k + len(loop)] += loop * w
            k += len(loop) - fade
        speed = 2 ** (bend * (np.arange(n) / n) ** 1.6 / 12)
        y = np.interp(np.minimum(np.cumsum(speed), len(y) - 2), np.arange(len(y)), y)
        e = np.interp(np.arange(n) / n, [0, 0.12, 0.88, 1], [0, 1, 1, 0]) if swell is None else (np.arange(n) / n) ** swell
        e[-round(0.03 * R) :] *= np.linspace(1, 0, round(0.03 * R))
        put(music, at, y * e, gain, -0.8 + 1.6 * i / max(1, len(notes) - 1))


def drum(at, gain, kind="taiko", key=36, dull=2600):
    """Sampled drums, well apart in time and never bent in pitch."""
    x = sample({"taiko": 116, "timpani": 47}[kind], key, 2.2)
    put(music, at, band(x, 28, dull), gain * rng.uniform(0.92, 1.0), rng.uniform(-0.25, 0.25))


music = np.zeros((N, 2))
drone = sum(a * np.sin(2 * np.pi * f * T + 1.5 * np.sin(2 * np.pi * r * T)) for f, a, r in
            [(36.7, 0.9, 0.07), (55.0, 0.32, 0.11), (73.4, 0.24, 0.05), (77.8, 0.12, 0.09)])
drone *= env((0, 0), (2.5, 0.5), (B["eye"] - 0.1, 0.85), (B["eye"] + 0.05, 0.16), (B["lift"], 0.3), (B["drag"], 0.7), (B["rise"], 0.9),
             (B["roar"] - 0.3, 1.0), (B["roar"], 0), (B["loom"], 0), (B["loom"] + 0.7, 0.75), (B["shot"], 1.0), (B["shot"] + 0.05, 0), (LENGTH, 0))
# wind in a pipe: unsteady, never quite a note
breath = band(noise() * (1 + wander(3)), 240, 900) * env((0, 0), (3, 0.35), (B["eye"], 0.5), (B["eye"] + 0.1, 0.05), (B["rise"], 0.5), (B["roar"], 0), (LENGTH, 0))
put(music, 0, drone * 0.32 + breath * 0.2)
strings(1.0, B["eye"] - 1.05, [50, 51, 57], 0.05, 1.4)
strings(B["eye"], 0.9, [74, 75, 80, 81], 0.045, 0.05, 0, 44)
strings(B["eye"] + 0.2, B["lift"] - B["eye"], [81, 82, 87], 0.03)
strings(B["lift"], B["rise"] - B["lift"] + 0.6, [38, 45, 46, 51], 0.075, 1.0, 1.0)
strings(B["rise"], B["roar"] - B["rise"] - 0.1, [50, 51, 56, 57, 62, 63, 68], 0.085, 2.0, 1.0)
brass(B["drag"], [26, 33], 1.4, 0.35, 0.5)
brass(B["rise"] + 0.3, [26, 33, 38], 1.5, 0.5, 0.9)
brass(B["roar"] + 0.05, [26, 33, 38, 39], 1.9, 1.0, 0.03)
drum(B["roar"] + 0.04, 0.9, "timpani", 38)
drum(B["roar"] + 0.04, 0.9, "taiko", 30)


def cry(at, a, dur, gain, pan=0.0, keys=((0, 0), (0.08, 1), (0.75, 0.9), (1, 0))):
    """A shorter one of the same make."""
    put(her, at, shaped(cut("tiger_roars", a, a + dur * 0.82, 0.82, 55), *keys), gain, pan)
    put(her, at, shaped(cut("tiger_roars", a, a + dur * 0.5, 0.5, 40, 300), *keys), 0.6 * gain, pan)


# the charge
for i, t in enumerate(np.arange(B["hush"] + 0.35, B["slam"] - 0.1, 0.26)):
    f = (t - B["hush"]) / (B["slam"] - B["hush"])
    drum(t, 0.35 + 0.45 * f, "taiko", 34 if i % 2 == 0 else 38)
for i, t in enumerate([0, 0.52, 1.04]):
    brass(B["charge"] + t, [[26, 38], [27, 39], [29, 41]][i], 0.42, 0.75, 0.02)
strings(B["charge"], B["slam"] - B["charge"] - 0.12, [62, 63, 68, 69, 74, 75], 0.09, 1.2, 1.0, 44)
drum(B["slam"], 1.1, "taiko", 28)
drum(B["slam"], 0.8, "timpani", 36)
# on your back: two high notes and nothing else
strings(B["loom"], B["shot"] - B["loom"], [86, 87], 0.035, 0.8)
strings(B["loom"] + 0.6, B["shot"] - B["loom"] - 0.6, [38, 39, 44], 0.085, 1.5, 1.0)
# Okafor
brass(B["shot"], [33, 40], 0.5, 0.7, 0.02)
for i, t in enumerate(np.arange(B["shot"], B["hit"], 0.26)):
    drum(t, 0.6 if i % 2 == 0 else 0.35, "taiko", 38)
brass(B["hit"], [25, 32, 37], 1.0, 0.95, 0.02)
drum(B["hit"], 0.9, "taiko", 30)
for i, t in enumerate(np.arange(B["back"] + 0.35, B["end"] - 0.1, 0.26)):
    f = i / 7
    drum(t, (0.6 if i % 4 == 0 else 0.35) * (0.6 + 0.6 * f), "taiko", 34 + 4 * (i % 2))
strings(B["back"], B["end"] - B["back"], [38, 45, 50, 51], 0.09, 1.5, 2.0)
brass(B["end"] - 0.05, [26, 33, 38], 1.3, 0.9, 0.02)


# ------------------------------------------------------------------ her
# Recordings only (tools/audio/README.md lists them). An animal played slower is
# a bigger animal, so nothing is made up here: pieces are cut, slowed, laid over
# one another and shaped by the performance.


def fit(x, dur):
    return x[: round(dur * R)]


her = np.zeros((N, 2))
swell = ((0, 0), (0.35, 1), (0.7, 0.6), (1, 0))
# asleep: long breaths out of a chest the size of a van
for t, a, g in [(0.4, 15.6, 0.45), (2.6, 9.1, 0.4), (4.7, 15.6, 0.5)]:
    put(her, t, shaped(cut("tiger_low", a, a + 1.5, 0.8 if a < 10 else 0.62, 45, 4000, 0.2), *swell), g)
    put(her, t + 0.1, shaped(cut("beast", 1.3, 2.8, 0.6, 45, 2600, 0.2), *swell), 0.7 * g)
# she has seen you
put(her, B["lift"], shaped(cut("gator_short", 0.0, 1.6, 0.8, 45, 0, 0.2), (0, 0), (0.3, 1), (0.8, 0.8), (1, 0)), 0.8)
put(her, B["lift"] + 0.2, shaped(cut("beast", 5.4, 6.4, 0.7, 50, 0, 0.2), *swell), 0.45)
# the grip, and the crate over root and stone: it sticks, gives and slides
put(her, B["hook"], cut("wood_slam_03", rate=0.6), 0.6, -0.4)
put(her, B["hook"], cut("metal_slam_01", rate=0.75), 0.4, -0.4)
a = B["drag"]
pull = env((a, 0), (a + 0.15, 0.35), (a + 0.3, 0.12), (a + 0.42, 1), (a + 0.7, 0.55), (a + 0.76, 0.15), (a + 0.86, 0.9), (B["dragged"], 0.25), (B["dragged"] + 0.12, 0))
bed = np.zeros((N, 2))
put(bed, a, cut("quake", 0.6, 2.6, 1.2, 70, 1100), 0.9, -0.4)
put(bed, a, cut("cave_in", 0.2, 2.2, 0.9, 200, 3500), 0.5, -0.4)
her += bed * pull[:, None]
put(her, a + 0.36, cut("wood_squeak_01", rate=0.42, low=90, high=2600), 0.3, -0.4)
put(her, a + 0.84, cut("wood_squeak_01", rate=0.36, low=90, high=2400), 0.28, -0.35)
put(her, B["dragged"] - 0.05, shaped(cut("beast", 1.8, 2.9, 0.7, 50, 0, 0.2), *swell), 0.8)


def fall(at, gain, rate=0.6, pan=0.0, kind=0):
    """One of her feet."""
    put(her, at, cut(["bfh1_hit_07", "bfh1_hit_06", "bfh1_hit_02"][kind % 3], rate=rate, high=1800), gain, pan)
    put(her, at + 0.01, cut("wood_hit_09", rate=rate * 0.75, high=700), 0.6 * gain, pan)


# up: her plates take the weight
for i in range(9):
    put(her, B["rise"] + 0.2 + 0.15 * i + rng.uniform(0, 0.08), cut(f"wood_cracking_0{1 + i % 4}", rate=rng.uniform(0.35, 0.5), high=2600), rng.uniform(0.1, 0.22), rng.uniform(-0.5, 0.5))
for i, (t, p) in enumerate([(0.6, -0.4), (0.8, 0.3), (1.15, -0.4), (1.4, 0.4)]):
    fall(B["rise"] + t, 0.38, 0.6, p, i)
# a breath that empties the clearing
draw = cut("tiger_low", 14.3, 15.4, 0.8, 120, 3000, 0.05)[::-1]
put(her, B["roar"] - len(draw) / R - 0.05, shaped(draw, (0, 0), (0.6, 0.35), (1, 1)), 0.5)
# the roar: two passes of the tiger, one an octave under, the beast's throat, an alligator's chest
r = B["roar"] - 0.04
long = B["hush"] - B["roar"] + 0.5
body = ((0, 0), (0.03, 1), (0.6, 0.95), (0.82, 0.55), (1, 0))
put(her, r, shaped(fit(cut("tiger_roars", 4.0, 6.2, 0.86, 60), long), *body), 1.0, -0.35)
put(her, r + 0.03, shaped(fit(cut("tiger_roars", 11.9, 14.2, 0.8, 60), long), *body), 0.8, 0.35)
put(her, r, shaped(fit(cut("tiger_roars", 5.9, 7.8, 0.5, 40, 300), long), *body), 0.6)
put(her, r, shaped(fit(cut("gator_long", 2.6, 5.0, 0.7, 40, 350), long), *body), 0.6)
# the charge
for i, (off, g, p) in enumerate([(0.44, 0.7, 0.3), (0.52, 0.7, -0.3), (0.58, 0.45, 0.2), (1.04, 0.95, 0.3), (1.12, 0.95, -0.3), (1.2, 0.6, 0.2)]):
    fall(B["charge"] + off, g, 0.55, p, i)
cry(B["charge"], 2.4, 1.5, 0.8, 0.0, ((0, 0.2), (0.6, 0.8), (0.9, 1), (1, 0)))
cry(B["rear"] - 0.1, 3.6, 0.8, 0.95)
# the slam
put(her, B["slam"], cut("bfh1_hit_07", rate=0.4), 1.2)
put(her, B["slam"], cut("metal_slam_01", rate=0.4, high=900), 0.9)
put(her, B["slam"], shaped(cut("quake", 0, 3.2, 0.9, 28, 700, 0.005), (0, 1), (0.12, 0.7), (0.28, 0.12), (0.5, 0)), 1.1)
put(her, B["slam"] + 0.08, shaped(cut("cave_in", 0, 3.4, 0.8, 80, 4000), (0, 0.8), (0.3, 1), (1, 0)), 0.55)
put(her, B["slam"] + 0.5, cut("bfh1_hit_06", rate=0.6), 0.8)
# over you: her breath on your visor, a growl you feel before you hear it
put(her, B["loom"] + 0.05, shaped(cut("beast", 1.3, 2.6, 0.8, 45, 0, 0.15), *swell), 0.9)
put(her, B["loom"] + 0.3, shaped(cut("tiger_low", 15.6, 17.1, 0.8, 45, 0, 0.2), (0, 0), (0.4, 1), (1, 0.3)), 0.7)
put(her, B["breath"] - 0.05, shaped(cut("beast", 1.8, 2.9, 0.8, 50, 0, 0.15), (0, 0), (0.4, 0.6), (0.92, 1), (1, 0)), 0.75)
# shot at, she turns on him
cry(B["shot"] + 0.12, 6.0, 1.05, 0.95, -0.1)
cry(B["swipe"] - 0.12, 3.6, 0.8, 0.8, -0.3)
# Okafor's carbine, the one the player carries, off to the left; it stops at the claw
gun, gun_rate = sf.read("assets/audio/effects/rifle.wav")
gun = unit(sig.resample_poly(gun if gun.ndim == 1 else gun.mean(1), R, gun_rate))
for i in range(int((B["hit"] - 0.1 - B["shot"]) / 0.095)):
    put(her, B["shot"] + 0.095 * i, gun, 1.2 + 0.1 * rng.uniform(-1, 1), -0.45)
put(her, B["hit"] - 0.02, cut("metal_sheet_05", rate=0.7), 0.6, -0.5)
fall(B["hit"], 1.0, 0.62, -0.4, 1)
put(her, B["hit"] + 0.74, cut("metal_slam_01", rate=0.9), 0.5, -0.7)
put(her, B["hit"] + 0.72, cut("bfh1_misc_03", rate=0.7), 0.5, -0.7)
for i, (off, p) in enumerate([(0.3, 0.2), (0.5, -0.3), (0.92, -0.2), (1.35, 0.2), (1.78, 0.3)]):
    fall(B["back"] + off, 0.4, 0.6, p, i)
cry(B["end"] - 1.25, 13.2, 1.5, 0.9)
# thunder: far off as you come in, then behind each strike
put(her, 1.0, cut("thunder", 9.0, 14.0, 0.9, 35, 400, 1.5), 0.12)
for t, g in [(B["roar"] + 1.5, 0.35), (B["slam"] + 0.4, 0.4)]:
    put(her, t, cut("thunder", 0.35, 9.0, 0.95, 25, 1500, 0.02), g, rng.uniform(-0.3, 0.3))
ring = np.sin(2 * np.pi * 4150 * T) + 0.6 * np.sin(2 * np.pi * 4163 * T)
ringing = env((B["slam"], 0), (B["slam"] + 0.1, 1), (B["loom"], 0.6), (B["shot"], 0.05), (B["back"], 0))

# After the slam the world is under water until your hearing comes back.
muffle = env((B["slam"] + 0.25, 0), (B["slam"] + 0.5, 1), (B["loom"], 0.75), (B["breath"] - 0.3, 0.1), (B["shot"], 0))[:, None]
finished = []
for name, mix, level, tail, wet in [("music", music, -21.0, 3.4, 0.55), ("sound", her, -17.0, 1.6, 0.22)]:
    x = room(mix, tail, 5200, wet)
    dull = np.stack([band(x[:, c], 0, 420) for c in range(2)], 1)
    x = x * (1 - muffle) + dull * muffle * 1.2
    if name == "sound":
        x += (ring * ringing)[:, None] * 0.008
    if name == "music":   # it gives way to her
        x *= env((B["lift"], 1), (B["lift"] + 0.3, 0.6), (B["hook"], 1), (B["roar"] - 0.05, 1), (B["roar"] + 0.1, 0.38), (B["hush"] - 0.3, 0.45),
                 (B["charge"], 1), (B["slam"], 0.8), (B["shot"] - 0.05, 0.8), (B["shot"] + 0.1, 0.45), (B["hit"] + 0.4, 0.5), (B["back"], 1))[:, None]
    x[-R:] *= np.linspace(1, 0, R)[:, None]
    x = x - x.mean(0)
    x *= 10 ** ((level - loud.Meter(R).integrated_loudness(x)) / 20)
    peak = np.abs(x).max()
    x = np.tanh(x * 1.0) if peak > 0.95 else x
    x *= min(1, 0.93 / np.abs(x).max())
    OUT.mkdir(parents=True, exist_ok=True)
    sf.write(OUT / f"brood_wakes_{name}.ogg", x.astype(np.float32), R, format="OGG", subtype="VORBIS")
    print(name, "%.1f s" % (len(x) / R), "peak %.2f" % np.abs(x).max(), "%.1f LUFS" % loud.Meter(R).integrated_loudness(x))
    finished.append(x)
if len(sys.argv) > 2:
    sf.write(sys.argv[2], np.clip(sum(finished), -1, 1), R)
