"""Five campaign suites. Render one zone and intensity per invocation."""

import sys
import numpy as np
import pyloudnorm as loud
from orchestra import sample
from render import R, clock, filt, noise, put, rng, room, vorbis

# Tonic, scale, beats per bar, tempo, solo, plucked voice, attack accents,
# three eight-bar harmonic phrases, and the lead in scale degrees.
SUITES = {
    # Greenway: a rising flute call over a marimba pattern.
    "jungle": (
        50,
        [0, 2, 3, 5, 7, 9, 10],
        4,
        92,
        73,
        12,
        [0, 1.5, 2.5, 3],
        ["06430563", "23560346", "53026430"],
        [[4, 7, 9], [8, 7], [4, 2, 4], [5, 4], [7, 9, 11], [10, 9, 7], [5, 6], [7]],
    ),
    # Sun Dogs: triple meter, nylon strings, oboe, distant horn.
    "desert": (
        45,
        [0, 1, 4, 5, 7, 8, 10],
        3,
        84,
        68,
        24,
        [0, 1, 1.5, 2.5],
        ["01056010", "34513410", "50613410"],
        [[7, 8, 9], [11, 10], [9, 7], [5, 4], [6, 10, 8], [7, 4], [5, 8], [7]],
    ),
    # Blue Hour: a slow, widely spaced celesta and piano waltz.
    "frost": (
        53,
        [0, 2, 4, 5, 7, 9, 11],
        3,
        66,
        8,
        46,
        [0, 1.5, 2],
        ["05234010", "52403514", "31502430"],
        [[9, 11], [12], [11, 8], [7], [6, 8, 11], [9, 7], [8, 6], [7]],
    ),
    # Last Train: syncopated piano and divided strings, 3+3+2.
    "meridian": (
        48,
        [0, 2, 3, 5, 7, 8, 10],
        4,
        106,
        0,
        45,
        [0, 1.5, 3],
        ["05261340", "35162046", "25036140"],
        [[7, 4, 7], [5, 9, 5], [6, 9], [8, 6], [5, 8, 10], [9, 7], [8, 4], [7]],
    ),
    # Undertow: a five-beat tread, low choir and a descending brass answer.
    "hulk": (
        47,
        [0, 2, 3, 5, 7, 8, 10],
        5,
        102,
        60,
        47,
        [0, 1, 2.5, 3, 4],
        ["05010640", "23160514", "60521340"],
        [[7, 6, 4], [5, 3], [4, 0, 2], [1], [7, 9, 8], [6, 5, 3], [4, 1], [0]],
    ),
}
zone, state = sys.argv[1:]
v = ["explore", "search", "combat", "apex"].index(state)
root, scale, meter, bpm, lead, pluck, accents, changes, melody = SUITES[zone]
beat = 60 / bpm
bars = 48
length = round(R * bars * meter * beat)
mix = np.zeros((length + 6 * R, 2))


def key(n):
    return root + 12 * (n // 7) + scale[n % 7]


def play(t, ins, n, dur, gain, pan=0, rise=0):
    sound = sample(ins, n, round(dur * beat, 3))
    if rise:
        sound = sound * (
            0.16 + 0.84 * np.minimum(np.arange(len(sound)) / (R * rise), 1)
        )
    put(
        mix,
        max(0, t * beat + rng.uniform(-0.012, 0.012)),
        sound,
        gain * rng.uniform(0.93, 1.07),
        pan,
    )


for i in range(bars):
    section, j = divmod(i, 8)
    t = i * meter
    chord = int(changes[[0, 0, 1, 1, 2, 0][section]][j])
    bass = chord - 7 if chord < 4 else chord - 14
    # Leave space in the middle for the countermelody and a quieter reprise.
    thin = section in (2, 5)
    drive = v >= 2 and (v == 3 or not thin or j >= 5)
    for k, degree in enumerate([0, 4, 2, 7]):
        n = chord + degree
        if n > 10:
            n -= 7
        play(
            t + 0.025 * k,
            49 if thin else 48,
            key(n),
            meter + 0.08,
            0.083,
            (k - 1.5) * 0.38,
            0.6,
        )
        if zone == "hulk" or (v and section in (1, 4)):
            play(t, 52, key(n), meter, 0.092, -(k - 1.5) * 0.33, 0.5)
    play(t, 42, key(bass), meter, 0.19, -0.09, 0.21)
    if v or zone == "hulk":
        play(t, 43, key(bass), meter, 0.13, 0.1, 0.28)
    if zone != "hulk" or v:
        for k, q in enumerate(accents):
            if not v and (j in (3, 7) or (thin and k % 2)):
                continue
            play(
                t + q,
                pluck,
                key(chord + [0, 4, 7, 2, 4][k] - (7 if zone == "hulk" else 0)),
                0.95,
                0.115,
                -0.34,
            )
    phrase = melody[j]
    if section in (2, 3):
        phrase = [
            chord + x
            for x in [[2, 4, 7], [9, 7], [4], [2, 4], [7, 4], [2], [4, 2], [0]][j]
        ]
    elif section == 4:
        phrase = (
            [chord + x for x in [4, 7, 9]] if j % 2 == 0 else [chord + 7, chord + 4]
        )
    for k, n in enumerate(phrase):
        positions = {1: [0], 2: [0, 0.5], 3: [0, 0.375, 0.5]}[len(phrase)] + [1]
        pos = positions[k] * meter
        dur = (positions[k + 1] - positions[k]) * meter * 0.92
        solo = 0 if section == 2 else 60 if v >= 2 or section == 4 else lead
        if v or section not in (1, 5) or j % 2 == 0:
            play(
                t + pos,
                solo,
                key(n) + (12 if solo in (0, 8, 73) else 0),
                dur,
                0.21,
                0.21,
                0.13 if solo == 60 else 0,
            )
        if v == 3 or (v and section == 4):
            play(t + pos, 48, key(n) + 12, dur, 0.11, -0.23, 0.14)
    if section in (1, 3) and (j % 2 or v):
        play(
            t + meter * 0.5,
            71 if zone != "frost" else 0,
            key(chord + 4),
            meter * 0.48,
            0.135,
            -0.48,
            0.13,
        )
    if drive:
        for k in range(meter * 2):
            n = key(chord + [0, 4, 2, 4][k % 4])
            play(t + k * 0.5, 45, n, 0.32, 0.17, -0.3)
            if v == 3:
                play(t + k * 0.5, 48, n + 12, 0.23, 0.114, 0.39)
    if drive or (v and j in (0, 4)):
        for k, q in enumerate(accents if drive else [0]):
            play(
                t + q,
                -1,
                [36, 45, 41, 43, 47][k],
                0.85,
                0.36 if not k else 0.23,
                (-1) ** k * 0.2,
            )
        play(t, 47, key(bass + 7), 1.25, 0.31)
    if v >= 2 and j == 0 and section in (1, 3, 4):
        f = clock(1.9)
        put(mix, t * beat - 1.9, noise(f, 500, 6100) * (f / 1.9) ** 4, 0.046)
        play(t, -1, 49, 2, 0.17)

room(mix, 4 if zone in ("frost", "hulk") else 3.2, 0.39)
mix = filt(mix, 32, "highpass")
mix[: 6 * R] += mix[length:]
mix = mix[:length]
mix *= 10 ** (([-21, -20, -19, -19][v] - loud.Meter(R).integrated_loudness(mix)) / 20)
vorbis("music", zone + "_" + state, 0.84 * np.tanh(mix / 0.84), 4)
