"""Score and sound for the Brood Mother's waking, cut to its beats.

    python tools/audio/brood_wakes.py build/brood/wakes.json

Writes two stems as long as the scene: music, and everything she and the
ground do. Voices and gunfire are played by the scene itself.
"""

import json
import sys
from pathlib import Path

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf
from orchestra import sample

R = 44100
data = json.loads(Path(sys.argv[1]).read_text())
B = data["beats"]
LENGTH = B["end"] + 2.5
N = round(LENGTH * R)
T = np.arange(N) / R
rng = np.random.default_rng(77)
OUT = Path("assets/audio/scene")


def env(*keys):
    return np.interp(T, [k[0] for k in keys], [k[1] for k in keys])


def band(x, low, high, order=2):
    if low:
        x = sig.sosfilt(sig.butter(order, low, "high", fs=R, output="sos"), x)
    if high:
        x = sig.sosfilt(sig.butter(order, high, "low", fs=R, output="sos"), x)
    return x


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


def unit(x):
    return x / (np.abs(x).max() + 1e-9)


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


def drum(at, gain, pitch=48.0, decay=5.0, skin=1.0):
    n = round(1.6 * R)
    t = np.arange(n) / R
    body = np.sin(2 * np.pi * (pitch * t + 26 * (1 - np.exp(-t * 32)) / 32)) * np.exp(-decay * t)
    slap = band(rng.normal(size=n), 160, 1900) * np.exp(-34 * t) * 0.5 * skin
    put(music, at, np.tanh(1.7 * body + slap) * 0.8, gain, rng.uniform(-0.15, 0.15))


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
strings(B["rise"], B["roar"] - B["rise"] - 0.1, [50, 51, 56, 57, 62, 63, 68], 0.085, 2.0, 7.0)
# her heart, then yours
for i, t in enumerate(np.arange(1.2, B["eye"] - 0.4, 1.36)):
    drum(t, 0.12 + 0.03 * i, 41, 7, 0.1)
    drum(t + 0.25, 0.08 + 0.02 * i, 38, 8, 0.1)
for i, t in enumerate(np.arange(B["eye"] + 0.7, B["drag"] - 0.3, 0.72)):
    drum(t, 0.2, 52, 9, 0.15)
    drum(t + 0.17, 0.13, 47, 10, 0.1)
brass(B["drag"], [26, 33], 1.4, 0.35, 0.5)
brass(B["rise"] + 0.3, [26, 33, 38], 1.5, 0.5, 0.9)
brass(B["roar"] + 0.05, [26, 33, 38, 39], 1.9, 1.0, 0.03)
drum(B["roar"] + 0.04, 1.0, 40, 3.0)
# the charge
step = 0.13
for i, t in enumerate(np.arange(B["hush"] + 0.35, B["slam"] - 0.05, step)):
    f = (t - B["hush"]) / (B["slam"] - B["hush"])
    drum(t, (0.5 if i % 4 == 0 else 0.3 if i % 4 == 2 else 0.17) * (0.55 + 0.6 * f), 58 + 9 * (i % 3), 9, 1.4)
for i, t in enumerate([0, 0.52, 1.04]):
    brass(B["charge"] + t, [[26, 38], [27, 39], [29, 41]][i], 0.42, 0.75, 0.02)
strings(B["charge"], B["slam"] - B["charge"] - 0.12, [62, 63, 68, 69, 74, 75], 0.09, 1.2, 5.0, 44)
drum(B["slam"], 1.25, 36, 2.2)
# on your back: two high notes and nothing else
strings(B["loom"], B["shot"] - B["loom"], [86, 87], 0.035, 0.8)
strings(B["loom"] + 0.6, B["shot"] - B["loom"] - 0.6, [38, 39, 44], 0.085, 1.5, 1.0)
for i, t in enumerate(np.arange(B["loom"] + 0.2, B["shot"] - 0.1, 0.55)):
    drum(t, 0.26, 52, 9, 0.12)
    drum(t + 0.15, 0.17, 47, 10, 0.1)
# Okafor
brass(B["shot"], [33, 40], 0.5, 0.7, 0.02)
for i, t in enumerate(np.arange(B["shot"], B["hit"], 0.26)):
    drum(t, 0.5 if i % 2 == 0 else 0.3, 62, 8, 1.3)
brass(B["hit"], [25, 32, 37], 1.0, 0.95, 0.02)
drum(B["hit"], 0.9, 44, 3.5)
for i, t in enumerate(np.arange(B["back"] + 0.35, B["end"] - 0.1, 0.26)):
    f = i / 7
    drum(t, (0.45 if i % 4 == 0 else 0.25) * (0.6 + 0.6 * f), 55 + 6 * (i % 2), 8, 1.3)
strings(B["back"], B["end"] - B["back"], [38, 45, 50, 51], 0.09, 1.5, 2.0)
brass(B["end"] - 0.05, [26, 33, 38], 1.3, 0.9, 0.02)


# ------------------------------------------------------------------ her
def throat(dur, pitch, open_, air=0.5, rough=0.35, body=1.0):
    """A big animal's voice: folds that slap unevenly, a second pair an octave
    down, and a throat whose shape changes as the mouth opens."""
    n = round(dur * R)
    u = np.linspace(0, 1, n)
    f = np.interp(u, *zip(*pitch)) * (1 + 0.05 * wander(9, n) + rough * 0.22 * wander(43, n))
    phase = np.cumsum(f) / R
    folds = 2 * (phase % 1) ** 3 - 0.5
    folds *= 1 - 0.45 * rough * ((np.floor(phase) % 2) > 0)
    sub = np.sin(np.pi * phase) + 0.5 * np.sin(np.pi * phase * 0.5)
    hiss = rng.normal(size=n) * (0.35 + 0.65 * (phase % 1 < 0.4))
    src = body * folds + air * hiss * 0.5
    o = np.interp(u, *zip(*open_))
    out = 0
    for low, high, q, g in [(170, 430, 4, 1.0), (420, 1050, 5, 0.8), (1150, 1900, 6, 0.42), (2300, 3300, 6, 0.24)]:
        a = sig.sosfilt(sig.butter(1, [low * (1 - 0.5 / q), low * (1 + 0.9 / q)], "band", fs=R, output="sos"), src)
        b = sig.sosfilt(sig.butter(1, [high * (1 - 0.5 / q), high * (1 + 0.9 / q)], "band", fs=R, output="sos"), src)
        out = out + g * (a * (1 - o) + b * o) * 3
    return np.tanh(1.8 * unit(out + 0.35 * sub * body)) * 0.9


def shaped(x, *keys):
    u = np.linspace(0, 1, len(x))
    return x * np.interp(u, [k[0] for k in keys], [k[1] for k in keys])


her = np.zeros((N, 2))
for t, d, g in [(0.5, 1.7, 0.6), (2.4, 1.6, 0.36), (4.2, 1.7, 0.8), (6.0, 0.75, 0.42)]:   # asleep: in, out
    put(her, t, shaped(throat(d, [(0, 24), (1, 19)], [(0, 0.1), (1, 0)], 1.4, 0.5, 0.5), (0, 0), (0.3, 1), (1, 0)), g)
# the eye: a wet click in the silence
for t in (B["eye"], B["eye"] + 0.42, B["eyes"], B["eyes"] + 0.42):
    n = round(0.09 * R)
    k = band(rng.normal(size=n), 900, 5200) * np.exp(-60 * np.arange(n) / R)
    put(her, t, unit(k), 0.34, -0.2)
put(her, B["lift"], shaped(throat(1.5, [(0, 21), (0.5, 27), (1, 22)], [(0, 0.05), (1, 0.2)], 0.4, 0.9), (0, 0), (0.25, 1), (1, 0)), 0.75)
put(her, B["dragged"] - 0.1, shaped(throat(1.6, [(0, 24), (0.6, 33), (1, 26)], [(0, 0.1), (0.6, 0.4), (1, 0.1)], 0.6, 0.8), (0, 0), (0.4, 1), (1, 0)), 0.85)
# the crate over the membrane: sticks, gives, slides
grate = noise() * (1 + 0.8 * np.sign(np.sin(2 * np.pi * np.cumsum(17 + 9 * wander(5)) / R)))
a = B["drag"]
grate = band(grate, 130, 1500) + 0.5 * band(noise(), 1900, 4200) * (wander(31) > 0.35)
put(her, 0, grate * env((a, 0), (a + 0.12, 0.3), (a + 0.3, 0.15), (a + 0.42, 1), (a + 0.68, 0.6), (a + 0.76, 0.15), (a + 0.86, 0.9), (B["dragged"], 0.2), (B["dragged"] + 0.1, 0)), 2.4, -0.25)
groan = np.sin(2 * np.pi * np.cumsum(118 + 30 * wander(6)) / R) + 0.5 * np.sin(2 * np.pi * np.cumsum(287 + 70 * wander(7)) / R)
put(her, 0, np.tanh(3 * groan) * env((a + 0.3, 0), (a + 0.5, 0.6), (a + 0.72, 0), (a + 0.85, 0.7), (B["dragged"], 0)), 0.13, -0.25)
# up: plates shifting over one another
for i in range(26):
    t = B["rise"] + 0.35 + abs(rng.normal(0.35, 0.33))
    n = round(rng.uniform(0.02, 0.07) * R)
    x = band(rng.normal(size=n), rng.uniform(300, 900), rng.uniform(1800, 4000)) * np.exp(-rng.uniform(40, 110) * np.arange(n) / R)
    put(her, t, unit(x), rng.uniform(0.06, 0.2), rng.uniform(-0.6, 0.6))
# a breath in that empties the clearing, then the roar
n = round((B["roar"] - B["inhale"]) * R)
draw = band(rng.normal(size=n), 300, 2600) * (np.arange(n) / n) ** 1.7
draw[-round(0.05 * R) :] *= np.linspace(1, 0, round(0.05 * R))
put(her, B["inhale"], unit(draw), 0.7)
d = B["hush"] - B["roar"] + 0.25
roar = throat(d, [(0, 52), (0.07, 98), (0.35, 84), (0.6, 92), (0.85, 58), (1, 33)], [(0, 0.1), (0.07, 0.9), (0.55, 0.7), (0.7, 0.95), (1, 0.1)], 0.75, 0.75)
over = throat(d, [(0, 120), (0.09, 246), (0.4, 205), (0.6, 232), (1, 90)], [(0, 0.3), (0.1, 1), (1, 0.3)], 0.5, 0.9)
roar = np.tanh(1.5 * (roar + 0.42 * over))
put(her, B["roar"] - 0.03, shaped(roar, (0, 0), (0.035, 1), (0.55, 0.88), (0.8, 0.6), (1, 0)), 1.0, 0.05)


def thud(at, gain, pitch=44.0, grit=0.5, pan=0.0):
    n = round(1.2 * R)
    t = np.arange(n) / R
    x = np.sin(2 * np.pi * (pitch * t + 2.0 * (1 - np.exp(-t * 30)))) * np.exp(-7 * t)
    x += grit * band(rng.normal(size=n), 60, 700) * np.exp(-13 * t)
    put(her, at, np.tanh(2 * x), gain, pan)


for t, g, p in [(B["rise"] + 0.5, 0.3, -0.3), (B["rise"] + 0.8, 0.3, 0.3), (B["rise"] + 1.15, 0.28, -0.4), (B["rise"] + 1.4, 0.3, 0.4)]:
    thud(t, g, 46, 0.5, p)
for off, g, p in [(0.44, 0.5, 0.2), (0.52, 0.5, -0.2), (0.56, 0.35, 0.3), (0.62, 0.35, -0.3), (1.04, 0.75, 0.2), (1.12, 0.75, -0.2),
                  (1.14, 0.5, 0.3), (1.2, 0.5, -0.3)]:
    thud(B["charge"] + off, g, 50, 0.8, p)
put(her, B["charge"], shaped(throat(1.6, [(0, 38), (0.8, 64), (1, 82)], [(0, 0.3), (1, 0.8)], 0.7, 0.9), (0, 0), (0.2, 0.6), (1, 1)), 0.5)
# the slam, earth falling, and your ears afterwards
n = round(2.6 * R)
t = np.arange(n) / R
boom = np.sin(2 * np.pi * (31 * t + 3.4 * (1 - np.exp(-t * 18)))) * np.exp(-2.6 * t)
crack = band(rng.normal(size=n), 90, 5200) * np.exp(-21 * t) + 0.5 * band(rng.normal(size=n), 40, 420) * np.exp(-4.5 * t)
put(her, B["slam"], np.tanh(2.6 * (boom + 0.8 * crack)), 1.25)
for i in range(60):
    at = B["slam"] + 0.35 + rng.exponential(0.42)
    n = round(0.05 * R)
    x = band(rng.normal(size=n), 200, 1500) * np.exp(-90 * np.arange(n) / R)
    put(her, at, unit(x), rng.uniform(0.03, 0.13), rng.uniform(-0.9, 0.9))
thud(B["slam"] + 0.5, 0.7, 60, 1.0)
ring = np.sin(2 * np.pi * 4150 * T) + 0.6 * np.sin(2 * np.pi * 4163 * T)
ringing = env((B["slam"], 0), (B["slam"] + 0.1, 1), (B["loom"], 0.75), (B["shot"], 0.1), (B["back"], 0))
# over you: she breathes you in, and her mouth opens
put(her, B["loom"] + 0.05, shaped(throat(1.1, [(0, 20), (1, 25)], [(0, 0), (1, 0.15)], 1.5, 0.8, 0.6), (0, 0), (0.7, 1), (1, 0)), 0.8)
put(her, B["breath"] - 0.15, shaped(throat(1.4, [(0, 24), (0.7, 34), (1, 46)], [(0, 0.1), (1, 0.75)], 0.9, 1.0), (0, 0), (0.5, 0.7), (0.97, 1), (1, 0)), 0.95)
for i in range(9):
    at = B["breath"] + rng.uniform(0, 1.0)
    n = round(0.03 * R)
    f0 = rng.uniform(500, 1400)
    x = np.sin(2 * np.pi * f0 * (1 + 6 * np.arange(n) / R) * np.arange(n) / R) * np.exp(-110 * np.arange(n) / R)
    put(her, at, x, 0.05, rng.uniform(-0.5, 0.5))
put(her, B["shot"] + 0.08, shaped(throat(0.8, [(0, 150), (0.3, 210), (1, 70)], [(0, 0.9), (1, 0.4)], 0.5, 1.0), (0, 0), (0.05, 1), (1, 0)), 0.75, -0.1)
n = round(0.5 * R)
whoosh = band(rng.normal(size=n), 120, 1300) * np.sin(np.pi * np.arange(n) / n) ** 2
put(her, B["hit"] - 0.32, unit(whoosh), 0.6, -0.4)
thud(B["hit"], 0.9, 70, 1.2, -0.5)
for off, p in [(0.4, 0.2), (0.5, -0.3), (0.92, -0.2), (0.97, 0.3), (1.35, 0.2), (1.4, -0.3), (1.78, 0.3)]:
    thud(B["back"] + off, 0.3, 48, 0.6, p)
put(her, B["end"] - 1.25, shaped(throat(1.3, [(0, 40), (0.4, 70), (1, 38)], [(0, 0.2), (0.4, 0.8), (1, 0.2)], 0.6, 0.8), (0, 0), (0.3, 1), (1, 0)), 0.7)

# thunder, a little behind its lightning
for at, g in [(0.9, 0.12), (B["roar"] + 0.7, 0.5), (B["rear"] + 0.5, 0.5), (B["back"] + 0.9, 0.25)]:
    n = round(3.2 * R)
    t = np.arange(n) / R
    x = band(rng.normal(size=n), 28, 210) * np.exp(-1.5 * t) * (1 + 0.8 * wander(7, n)) * np.minimum(1, t / 0.05)
    put(her, at, unit(x), g, rng.uniform(-0.4, 0.4))

# After the slam the world is under water until your hearing comes back.
muffle = env((B["slam"] + 0.25, 0), (B["slam"] + 0.5, 1), (B["loom"], 0.9), (B["breath"], 0.25), (B["shot"], 0))[:, None]
finished = []
for name, mix, level, tail, wet in [("music", music, -19.5, 3.4, 0.55), ("sound", her, -18.0, 1.9, 0.3)]:
    x = room(mix, tail, 5200, wet)
    dull = np.stack([band(x[:, c], 0, 420) for c in range(2)], 1)
    x = x * (1 - muffle) + dull * muffle * 1.2
    if name == "sound":
        x += (ring * ringing)[:, None] * 0.018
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
