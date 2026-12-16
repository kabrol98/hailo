"""Render one 96-second arrangement. Times are in beats, pitches in MIDI notes."""

from pathlib import Path
import functools
import sys
import tinysoundfont as ts
import pyloudnorm as loud
import numpy as np
from render import R, clock, filt, noise, norm, pi, put, rng, room, vorbis

s = ts.Synth(samplerate=R)
bank = s.sfload(str(next(Path(ts.__file__).parent.parent.glob("pretty_midi/*.sf2"))))


@functools.lru_cache(None)
def sample(ins, key, d):
    s.sounds_off()
    s.program_select(0, bank, 0 if ins >= 0 else 128, max(ins, 0), ins < 0)
    s.noteon(0, key, 100)

    def render(n):
        return (
            np.frombuffer(s.generate_simple(round(n * R)), np.float32)
            .reshape(-1, 2)
            .mean(1)
        )

    x = render(d)
    s.noteoff(0, key)
    x = np.r_[x, render(0.45)]
    x[-2205:] *= np.linspace(1, 0, 2205)
    return norm(x)


D = (38, 50, 57, 62, 65)
B = (34, 53, 57, 62, 65)
F = (41, 53, 57, 60, 65)
C = (36, 52, 55, 60, 62)
G = (31, 50, 55, 58, 65)
A = (33, 52, 57, 60, 64)
E = (40, 52, 55, 59, 66)
v = ["summit", "vanguard", "snowfall", "first_light"].index(sys.argv[1])
name = sys.argv[1]
beat = 2 / 3
a = np.zeros((R * 102, 2))


def note(b, ins, n, d, amp, p=0, sw=0):
    at = max(0, b * beat + rng.uniform(-0.013, 0.013))
    x = sample(ins, n, round(d * beat, 3))
    if sw:
        t = np.arange(len(x)) / R
        x = (
            x
            * (0.27 + 0.73 * np.minimum(t / sw, 1))
            * (0.8 + 0.2 * np.sin(pi * np.minimum(t / (d * beat), 1)))
        )
    put(a, at, x, amp * rng.uniform(0.93, 1.07), p)


def line(b, ins, notes, gain, pan=0):
    for pos, n, d in notes:
        note(b + pos, ins, n, d, gain, pan, 0.18 if ins == 60 else 0)


M = (36, 50, 55, 60, 64)
S = (33, 52, 57, 61, 67)
# Each motif is a list of bars of (onset, note, length).
theme = [
    [(0, 57, 1.4), (1.5, 62, 0.48), (2, 65, 1.89)],
    [(0.5, 62, 1), (1.5, 57, 2.25)],
    [(0, 53, 0.84), (1, 60, 0.95), (2, 65, 1.46), (3.5, 64, 0.42)],
]
melodies = [
    theme
    + [
        [(0, 62, 2), (2.5, 57, 0.45), (3, 58, 0.95)],
        [(0, 65, 1.43), (1.5, 69, 2.35)],
        [(0, 67, 1.3), (1.5, 64, 0.45), (2, 62, 1.7)],
        [(0, 57, 0.9), (1, 62, 0.46), (1.5, 65, 2.4)],
        [(0, 69, 2.6), (3, 72, 0.82)],
        [(0, 70, 1.4), (1.5, 69, 0.45), (2, 65, 1.8)],
        [(0, 62, 3.7)],
        [(0, 60, 1.4), (1.5, 64, 0.46), (2, 67, 1.87)],
        [(0, 62, 3.6)],
    ],
    [
        theme[0],
        [(0, 62, 2.5), (3, 58, 0.9)],
        [(0, 57, 2), (2, 53, 1.7)],
        theme[0],
        [(0, 67, 2.7), (3, 64, 0.85)],
        [(0, 65, 1.4), (1.5, 62, 2.25)],
        [(0, 58, 0.92), (1, 62, 2.75)],
        [(0, 57, 3.4)],
        [(0, 58, 1.4), (1.5, 62, 0.42), (2, 65, 1.87)],
        [(0, 67, 1.4), (1.5, 64, 0.45), (2, 60, 1.85)],
        [(0, 61, 3.5)],
        [(0, 62, 3.85)],
    ],
    theme
    + [
        [(0, 60, 2.6)],
        [(0, 58, 1.4), (1.5, 62, 0.42), (2, 67, 1.75)],
        [(0, 65, 2.45), (3, 62, 0.9)],
        [(0, 57, 1.4), (1.5, 58, 0.45), (2, 62, 1.87)],
        [(0, 60, 2.9)],
        [(0, 55, 1.45), (1.5, 58, 0.44), (2, 62, 1.8)],
        [(0, 65, 3.25)],
        [(0, 64, 1.4), (1.5, 60, 1.8)],
        [(0, 62, 3.5)],
    ],
][v % 3]
# Four orchestrations share the harmony and bar lines for mid-phrase changes.
chords = [
    D,
    B,
    F,
    G,
    B,
    C,
    D,
    F,
    B,
    G,
    M,
    D,
    A,
    E,
    F,
    C,
    G,
    D,
    A,
    E,
    F,
    G,
    C,
    D,
    G,
    B,
    D,
    C,
    F,
    B,
    G,
    D,
    B,
    G,
    S,
    D,
]
if v == 3:
    melodies = (
        theme + [[(0, 62, 2.7)]] + theme + [[(0, 65, 2.7)]] + theme + [[(0, 62, 3.6)]]
    )
# middle eight: a piano reply to the horn call, followed by a rising countertheme
reply = [
    [(0, 64, 1.35), (1.5, 60, 0.45), (2, 57, 1.9)],
    [(1, 59, 2.5)],
    [(0, 60, 0.8), (1, 65, 0.8), (2, 69, 1.5)],
    [(0.5, 67, 2.4)],
    [(0, 62, 1.25), (1.5, 58, 0.45), (2, 55, 1.9)],
    [(1, 57, 2.5)],
    [(0, 60, 0.9), (1, 64, 0.8), (2, 69, 1.5)],
    [(0.5, 66, 2.4)],
    [(0, 65, 1), (1, 60, 0.75), (2, 57, 1.66)],
    [(0, 58, 1.5), (2, 62, 1.8)],
    [(0, 64, 1.4), (1.5, 60, 2.3)],
    [(0, 62, 3)],
]
returning = [
    [(0, 55, 1.4), (1.5, 58, 0.45), (2, 62, 1.8)],
    [(0, 65, 2.8)],
    [(0, 69, 1.4), (1.5, 65, 0.45), (2, 62, 1.86)],
    [(0, 60, 2.7), (3, 64, 0.8)],
    [(0, 65, 1.4), (1.5, 69, 0.45), (2, 72, 1.8)],
    [(0, 70, 1.4), (1.5, 69, 0.44), (2, 65, 1.8)],
    [(0, 67, 2.7)],
    [(0, 65, 1.4), (1.5, 62, 2)],
    [(0, 58, 0.9), (1, 62, 0.9), (2, 65, 1.8)],
    [(0, 62, 1.45), (1.5, 58, 2.3)],
    [(0, 57, 1.4), (1.5, 61, 2.2)],
    [(0, 62, 3.8)],
]
melodies += reply + returning
for i, (r, *c) in enumerate(chords):
    b = i * 4
    active = 3 <= i <= 9 or 16 <= i <= 21 or 24 <= i <= 33
    quiet = 12 <= i <= 19
    for j, n in enumerate(c):
        p = (j - 1.5) * 0.36
        note(
            b + 0.027 * j,
            52,
            n,
            4.18,
            [0.148, 0.095, 0.064, 0.15][v] * (0.52 if quiet else 1),
            p,
            0.54,
        )
        note(
            b + 0.06 * j,
            48,
            n + (12 if j == 2 else 0),
            4.11,
            [0.069, 0.095, 0.106, 0.045][v],
            -p,
            0.85,
        )
    note(b, 42, r, 4.02, 0.178, -0.11, 0.22)
    note(b, 43, r, 3.94, 0.14, 0.08, 0.32)
    if v == 2 or quiet or (v == 0 and i in [0, 1, 9, 10, 11, 34, 35]):
        for j, q in enumerate([0, 1.5, 2.5, 3.5] if i % 12 < 11 else [0, 1.5]):
            note(b + q, 46, c[[0, 1, 3, 2][j]], 1.45, 0.11, -0.42)
    if v == 2 or (v == 1 and i < 3) or quiet and v == 0:
        line(b, 0, [(q, n + 12, d) for q, n, d in melodies[i]], 0.213, 0.14)
    if (v != 2 and (not quiet or v == 1)) or (v == 2 and i in [5, 6, 7, 29, 30, 31]):
        line(b, 60, melodies[i], 0.244 if v != 2 else 0.12, 0.19)
    if (v == 0 and i in [4, 5, 7, 8, 10, 11, 25, 26, 28, 29, 30, 31, 33]) or (
        v == 3 and quiet
    ):
        line(b, 49, [(q, n + 12, d) for q, n, d in melodies[i]], 0.108, -0.27)
    if active and v in (0, 1):
        for j, q in enumerate(
            [0, 0.75, 1.5, 2, 2.5, 3.5]
            if v == 0
            else [0, 0.5, 1, 1.5, 1.75, 2, 2.75, 3, 3.5]
        ):
            n = [r + 12, c[0], c[1], r + 12, c[0], c[1], c[2], c[1], c[0]][j]
            note(b + q, 45, n, 0.36, 0.15, -0.35)
            if v == 1:
                note(b + q, 48, n + 12, 0.28, 0.104, 0.41)
    hits = (
        ([0, 1.5, 2, 3.5] if v == 0 else [0, 0.75, 1.5, 2, 2.75, 3.25, 3.5])
        if active and v in (0, 1)
        else [0]
        if i in (3, 6, 8, 11, 20, 24, 28, 32, 35) and v != 2
        else []
    )
    for j, q in enumerate(hits):
        note(
            b + q,
            -1,
            [41, 45, 36, 43, 47, 45, 43][j],
            1,
            0.34 if j == 0 else 0.21,
            (-1) ** j * 0.21,
        )
        if j == 0:
            note(b, 47, r + 12, 1.75, 0.31)
    if i in (3, 8, 24, 28) and v != 2:
        t = clock(1.77)
        put(a, b * beat - 1.77, noise(t, 600, 5100) * (t / 1.77) ** 4, 0.045)
        note(b, -1, 49, 3, 0.16)
room(a, 3.75, 0.41)
a = filt(a, 30, "highpass")
# Fold the hall tail into the opening for a continuous loop.
a[: 6 * R] += a[96 * R :]
a = a[: 96 * R]
a *= 10 ** (([-19, -19, -21, -20][v] - loud.Meter(R).integrated_loudness(a)) / 20)
a = 0.84 * np.tanh(a / 0.84)
vorbis("music", name, a, 4)
