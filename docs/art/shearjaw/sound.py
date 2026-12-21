# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = [
#   "numpy==2.5.5", "scipy==1.18.1", "soundfile==0.14.0",
#   "pyloudnorm==0.2.0", "imageio-ffmpeg==0.8.2",
# ]
# ///
"""Original Shearjaw calls, footfalls, shell and pressure gun. No TTS or sample packs."""

import sys
from pathlib import Path

import numpy as np
import pyloudnorm as loud
import soundfile as sf
from scipy import signal

sys.path.insert(0, str(Path("tools/audio").resolve()))
from render import R, clock, filt, noise, norm, pi, put, rng, room
from timing import CUTS, FPS, LENGTHS, LOOPS, RATE, TAIL, TOTAL

DEST = Path("build/shearjaw")
LENGTH = (TOTAL + TAIL) / RATE
CUES = {c.name: c for c in CUTS}
SFX = {}


def ramp(t, *values):
    return np.interp(t, np.linspace(0, t[-1], len(values)), values)


def phase(hz):
    return np.cumsum(hz) * (2 * pi / R)


def color(signal_, lo, hi):
    x = filt(signal_, [lo, hi], "bandpass")
    return x / max(1.0e-8, np.std(x))


def pulse(t, attack, decay):
    return -np.expm1(-t / attack) * np.exp(-t / decay)


def taper(samples, ms=4):
    x = np.copy(samples)
    n = min(len(x) // 2, round(R * ms / 1000))
    env = np.sin(np.linspace(0, pi / 2, n)) ** 2
    x[:n] *= env
    x[-n:] *= env[::-1]
    return x


def resonant_call(d, f0, lungs, height):
    # Two asynchronous folds, a rough subharmonic and aspiration. The
    # gap between the jaws changes during the call, opening the formants.
    t = clock(d)
    pressure = np.maximum(0, ramp(t, *lungs))
    pitch = ramp(t, *f0)
    jitter = 0.045 * noise(t, 2.9, 21) + 0.026 * noise(t, 26, 113)
    flutter = phase(22 + 5 * pressure + 1.9 * noise(t, 3, 15))
    first = phase(pitch * (1 + jitter + 0.059 * np.sin(flutter)))
    second = phase(0.493 * pitch * (1 - 0.76 * jitter + 0.038 * noise(t, 1.1, 11)))
    grit = noise(t, 128, 6300)
    gate = 0.64 + 0.36 * np.sin(flutter + 0.87 * np.sin(second))
    cord = np.sin(first + 0.69 * np.sin(second) + 0.37 * np.sin(2 * first))
    body = np.tanh(2.37 * cord + 0.98 * np.sin(second * 1.01) + 0.28 * grit)
    shiver = np.tanh((0.9 + gate) * body + 0.58 * grit) * (0.51 + 0.49 * gate)
    larynx = color(shiver, 93 * height, 271 * height)
    dark = color(shiver, 251 * height, 517 * height)
    open_mouth = color(shiver, 578 * height, 1036 * height)
    rasp = color(shiver, 1710 * height, 3680 * height)
    y = 0.47 * larynx + 0.48 * dark * (1 - 0.51 * pressure) + 0.39 * open_mouth * pressure
    y += 0.144 * rasp * pressure + 0.26 * np.sin(second) + 0.076 * noise(t, 430, 4130)
    # A second, narrow nasal component lifts out of the rasp on the peak.
    nasal = np.sin(phase(pitch * 3.191 * (1 + 0.027 * noise(t, 3, 35))) + 0.53 * body)
    y += 0.225 * nasal * gate * pressure**1.5
    y = filt(np.tanh(y * 1.82), 5200)
    return norm(taper(y * pressure * (0.89 + 0.09 * noise(t, 2, 31)), 11))


def syrinx(d, scale):
    """Two rasping voices whistle at different pressures over the deeper call."""
    t = clock(d)
    opening = ramp(t, 0, 0.025, 0.71, 0.95, 0.84, 0.6, 0.77, 1, 0.42, 0.28, 0.15, 0.08, 0)
    note = ramp(t, 137, 163, 260, 375, 394, 283, 216, 343, 309, 294, 232, 148, 103) * scale
    amp = opening * (0.86 + 0.17 * noise(t, 2, 25))
    chatter = np.sin(phase(32 + 12 * np.sin(18 * t)))
    a = phase(note * (1 + 0.078 * chatter + 0.038 * noise(t, 6, 24) + 0.012 * noise(t, 27, 191)))
    b = phase(note * (1.061 + 0.127 * np.sin(38 * t) + 0.022 * noise(t, 56, 137)))
    source = np.tanh(1.68 * np.sin(a + 0.5 * np.sin(3 * b)) + 0.53 * np.sin(b) + 0.19 * noise(t, 211, 4451))
    buzz = 0.56 * color(source, 294, 768) + 0.22 * color(source, 630, 1640) + 0.19 * color(source, 2171, 4223)
    return norm(taper(np.tanh(0.74 * buzz) * amp))


def roar(d, low, high, scale):
    """Irregular closure pulses. Airflow splits at the exposed teeth."""
    t = clock(d)
    v = t / d
    tension = np.interp(
        v,
        [0, 0.026, 0.078, 0.141, 0.212, 0.298, 0.41, 0.474, 0.546, 0.698, 0.79, 0.905, 0.98, 1],
        [0, 0.51, 0.67, 0.99, 0.92, 0.7, 0.72, 0.51, 0.89, 1, 0.71, 0.36, 0.09, 0],
    )
    rough = noise(t, 3.6, 39)
    pitch = low + (high - low) * np.clip(0.82 * tension + 0.26 * noise(t, 1.6, 7.5), 0, 1.15)
    f = phase(pitch * scale * (1 + 0.155 * rough + 0.16 * noise(t, 39, 213)))
    g = phase((pitch * scale * 0.53 + 37) * (1 + 0.18 * noise(t, 10, 105)))
    glottis = np.sin(f) + 0.28 * np.sin(2 * f) + 0.6 * np.sin(g) + 0.15 * np.sin(g * 3 + 0.13 * rough)
    grit = noise(t, 67, 8971)
    dry = glottis + 0.6 * np.tanh(grit * 0.5)
    # rough pulse trains get irregular breaths and aspiration
    pulse = np.maximum(0, np.sin(phase((19 + 21 * tension) * (1 + 0.19 * noise(t, 7, 48))))) ** 0.56
    gates = 0.31 + 0.83 * pulse
    throats = np.tanh(1.4 * dry) * gates
    body = 0.65 * color(throats, 87 * scale, 376 * scale) + 0.29 * color(throats, 471 * scale, 713 * scale)
    cry = 0.45 * color(throats, 637 * scale, 1736 * scale) + 0.21 * color(throats, 1510 * scale, 3721 * scale)
    saw = np.tanh(1.24 * glottis) * noise(t, 416, 3744)
    wind = gates * (0.48 * noise(t, 119, 380) + 0.6 * noise(t, 605, 1163) + 0.21 * noise(t, 1429, 3412))
    call = 0.76 * body + 0.66 * cry + 0.56 * wind + 0.171 * saw
    return norm(taper(np.tanh(call * 0.89) * tension * (0.81 + 0.13 * rough), 6))


def breath(d, rise):
    t = clock(d)
    env = np.sin(pi * t / d) ** 1.19
    q = t / d if rise else 1 - t / d
    narrow = noise(t, 379, 1017)
    hiss = noise(t, 1840, 4315)
    throb = phase(34 + 14 * q + noise(t, 1.5, 12) * 4)
    wind = 0.43 * noise(t, 91, 415) + narrow * (0.25 + 0.39 * q) + 0.21 * hiss * q
    y = wind * (0.92 + 0.143 * np.sin(throb) + 0.082 * noise(t, 4, 21))
    return norm(taper(env * np.tanh(y)))


def tick(base, metal=False):
    t = clock(0.23 if metal else 0.105)
    signal_ = np.zeros_like(t)
    for i, q in enumerate([1, 1.68, 2.37, 4.15, 5.38]):
        f = base * q * rng.uniform(0.98, 1.02)
        decay = (0.069 if metal else 0.019) / (1 + i * 0.19)
        signal_ += (
            np.sin(2 * pi * f * t + rng.uniform(-0.31, 0.31)) * pulse(t, 0.00046, decay) / (i + 1) ** 0.73
        )
    y = signal_ + 0.55 * noise(t, 1220, 7770) * pulse(t, 0.00043, 0.0079)
    return norm(taper(y, 0.87))


def strike(scale):
    # Sole compression, broad body resonance and a short wet slap.
    t = clock(0.652)
    pitch = 99 * scale * np.exp(-t * 28) + 45 * scale
    heel = np.sin(phase(pitch)) * pulse(t, 0.004, 0.081)
    clay = noise(t, 60 * scale, 233 * scale) * pulse(t, 0.0017, 0.084)
    wet = noise(t, 738, 3462) * pulse(t, 0.003, 0.037)
    y = 1.21 * heel + 0.66 * clay + 0.34 * wet + 0.19 * noise(t, 250, 669) * pulse(t, 0.007, 0.095)
    return norm(taper(np.tanh(1.48 * y), 1.2))


def scatter(d, count):
    t = clock(d)
    y = np.zeros_like(t)
    for _ in range(count):
        at = int(len(t) * rng.uniform(0, 0.918) ** 2)
        u = clock(min(rng.uniform(0.02, 0.061), (len(t) - at) / R))
        f = rng.uniform(632, 2681)
        grit = 0.56 * noise(u, f, f * 3.3) + np.sin(phase(f * (0.72 + 0.59 * np.exp(-71 * u))))
        y[at : at + len(u)] += taper(grit * pulse(u, 0.00079, 0.008), 0.75) * rng.uniform(0.15, 1)
    return norm(y * (1 - t / d) ** 0.56)


def wing(d):
    t = clock(d)
    x = ramp(t, 0, 0.1, 0.24, 0.47, 1, 0.82, 0.31, 0.16, 0)
    y = noise(t, 48, 305) + 0.7 * x * noise(t, 288, 755) + 0.236 * noise(t, 937, 3116) * x * x
    return norm(y * x)


def vent():
    t = clock(0.519)
    raw = noise(t, 644, 4480)
    pressure = ramp(t, 0.01, 0.16, 0.27, 0.41, 0.58, 0.99, 0.25, 0)
    whistle = phase(ramp(t, 227, 322, 379, 479, 673, 956, 1244) * (0.98 + 0.03 * noise(t, 5, 18)))
    flow = (
        0.47 * raw + 0.31 * np.sin(whistle) + 0.11 * np.sin(whistle * 2.46) + 0.038 * np.sin(whistle * 4.13)
    )
    latch = np.maximum(0, np.sin(phase(17 + pressure * 28))) ** 8
    flow += 0.66 * latch * noise(t, 231, 1362)
    return norm(pressure * np.tanh(flow))


def bolt():
    t = clock(0.956)
    body = np.sin(phase(48 + 260 * np.exp(-t * 46) + 34 * np.exp(-t * 8)))
    whine = np.sin(phase(194 + 2245 * np.exp(-t * 29) + 200 * np.exp(-t * 7)))
    blast = 1.27 * noise(t, 74, 403) * pulse(t, 0.001, 0.109) + 0.49 * noise(t, 740, 7930) * pulse(
        t, 0.0005, 0.033
    )
    blast += body * pulse(t, 0.0015, 0.139) + 0.84 * whine * pulse(t, 0.002, 0.064)
    blast += 0.52 * noise(t, 500, 1944) * pulse(t, 0.016, 0.117)
    return norm(taper(filt(np.tanh(blast * 1.66), 8200), 0.8))


def bank():
    SFX["alert"] = resonant_call(
        1.12,
        [71, 97, 156, 139, 124, 153, 109, 94, 65],
        [0, 0.63, 0.98, 0.79, 0.95, 0.83, 0.64, 0.18, 0],
        1.04,
    )
    SFX["launch"] = resonant_call(
        0.635, [113, 161, 214, 179, 143, 98, 81], [0, 0.88, 0.99, 0.7, 0.48, 0.13, 0], 1.43
    )
    SFX["alert"] = norm(0.31 * SFX["alert"] + 0.91 * roar(1.12, 54, 152, 0.874) + 0.40 * syrinx(1.12, 1.31))
    SFX["launch"] = norm(0.25 * SFX["launch"] + roar(0.635, 81, 183, 1.19) + 0.58 * syrinx(0.635, 1.55))
    SFX["snarl"] = resonant_call(0.867, [51, 76, 85, 73, 62, 48], [0, 0.61, 0.82, 0.49, 0.26, 0], 0.81)
    SFX["bite"] = resonant_call(0.543, [67, 99, 138, 85, 67, 49], [0, 0.99, 0.89, 0.41, 0.18, 0], 0.91)
    SFX["snarl"] = norm(0.43 * SFX["snarl"] + 0.67 * roar(0.867, 42, 98, 0.73))
    SFX["bite"] = norm(0.27 * SFX["bite"] + 0.92 * roar(0.543, 74, 123, 0.88))
    SFX["breathe"] = breath(1.36, False)
    SFX["landing"] = strike(0.87)
    SFX["step"] = strike(1.57)
    SFX["step"][: round(0.31 * R)] += 0.73 * scatter(0.31, 24)
    SFX["step"] = norm(SFX["step"])
    SFX["clack"] = tick(518, True)
    SFX["shale"] = scatter(0.55, 36)
    SFX["slash"] = wing(0.35)
    SFX["charge"] = vent()
    SFX["ready"] = signal.resample(SFX["charge"], round(R * 0.325))
    SFX["fire"] = bolt()
    folder = DEST / "sfx"
    folder.mkdir(parents=True, exist_ok=True)
    for name, samples in SFX.items():
        sf.write(folder / (name + ".wav"), 0.82 * samples, R, subtype="PCM_16")


def soundstage():
    t = clock(LENGTH)
    track = np.zeros((len(t), 2))

    def cue(cut, frame, source, level, pan=0, offset=0):
        samples = SFX[source] if isinstance(source, str) else source
        put(track, CUES[cut].at(frame) + offset, samples, 10 ** (level / 20), pan)

    def armor(cut, frame, power=1):
        for k in range(5):
            p = int(rng.uniform(295, 881))
            cue(
                cut,
                frame,
                tick(p),
                -16 + k * -1.45 + power,
                rng.uniform(-0.31, 0.32),
                k * 0.026 + rng.uniform(0, 0.011),
            )

    # The eye moves before the skull. A few small plate noises follow it.
    cue("scent", 15, "breathe", -15, -0.23)
    cue("scent", 27, breath(0.567, True), -18, 0.086)
    armor("scent", 29, -4)
    for i in range(3):
        cue("scent", 52 + i, tick(366 + i * 91), -24, -0.24)
    cue("scent", 57, "snarl", -13, -0.18)
    cue("scent", 77, scatter(0.485, 15), -24, 0.51)
    cue("cry", 2, breath(0.618, True), -13)
    armor("cry", 15, 0)
    cue("cry", 21, "alert", -2, 0.1)
    cue("cry", 22, wing(0.44), -9, 0, -0.11)
    cue("cry", 23, strike(0.63), -8)
    armor("cry", 48, 3)
    cue("cry", 51, tick(203), -8)
    # The hot core rises in pitch, then the locking lugs arrive on the return.
    cue("charge", -6, "clack", -11, -0.52)
    cue("charge", -6, "charge", -12, -0.23)
    cue("charge", 5, "fire", -1, 0.22)
    cue("charge", 7, tick(310, True), -6, -0.22)
    cue("charge", 11, wing(0.46), -9, 0.78, -0.14)
    cue("charge", 15, tick(458, True), -8, -0.15)
    # A separate contact family for every hind foot, exactly half a gait apart.
    for j in range(5):
        pan = (-1) ** j * 0.23
        cue("chase", j * 9, strike(rng.uniform(1.24, 1.87)), -9.2, pan)
        cue("chase", j * 9, scatter(0.219, 24), -10, pan, 0.014)
        cue("chase", j * 9, tick(rng.uniform(237, 439)), -16, pan, 0.073)
    cue("chase", 0, wing(1.47), -8, -0.15)
    cue("chase", 7, wing(0.308), -13, 0.4)
    cue("chase", 24, wing(0.57), -14, -0.31)
    cue("chase", 8, "snarl", -15, 0.113)
    cue("coil", 8, breath(0.862, True), -11, 0.12)
    armor("coil", 14, 2)
    cue("coil", 21, scatter(0.445, 43), -17, -0.31)
    cue("coil", 24, tick(126), -6, -0.24)
    cue("flight", 28, strike(0.87), -3, -0.21)
    cue("flight", 28, "shale", -13, -0.63)
    cue("flight", 29, wing(0.773), -6, 0.25, -0.091)
    # Stretch the resonator and shorten the background for the airborne shot.
    call = signal.resample(SFX["launch"], round(1.59 * R))
    cue("flight", 30, call, -5, 0.135)
    cue("flight", 36, wing(1.33), -9, -0.33)
    cue("flight", 47, wing(0.764), -8, 0.35)
    cue("brace", 58, "landing", -0.1)
    cue("brace", 58, strike(0.6), -3, 0, 0.013)
    cue("brace", 58, "shale", -8, -0.26)
    cue("brace", 58, scatter(0.43, 55), -12, 0.41, 0.04)
    armor("brace", 60, 3)
    cue("brace", 67, breath(0.68, False), -12, -0.24)
    cue("turn", 62, "snarl", -9, 0.09)
    cue("turn", 68, tick(434), -21, -0.3)
    cue("turn", 78, breath(0.693, True), -14, 0.17)
    armor("slash", 1, 2)
    cue("slash", 4, "bite", -1, 0.07)
    cue("slash", 6, "slash", -1, -0.38)
    cue("slash", 10, wing(0.241), -5, 0.55, -0.069)
    cue("slash", 11, strike(0.72), -1)
    cue("slash", 11, tick(193), -6)
    room(track, 1.24, 0.215)

    # Late diffuse canopy reflections and a submerged tone under the slow
    # motion. Keep the first-person attack in front of both.
    bed, sr = sf.read("assets/audio/ambience/jungle.ogg", frames=len(track))
    assert sr == R and bed.shape == track.shape
    motion = np.interp(
        t, [0, 5.6, 7.3, 8.2, 9.0, 10.135, 10.4, 13.28, 13.5], [1, 0.73, 0.92, 0.72, 0.31, 0.4, 0.85, 0.78, 0]
    )
    track += bed * motion[:, None] * 0.61
    pressure = np.interp(
        t,
        [0, 1.9, 2.8, 3.4, 5.1, 7, 8.3, 9.8, 10.41, 12.6, 13.52],
        [0.23, 0.37, 0.78, 0.43, 0.82, 0.28, 0.89, 0.73, 0.21, 0.61, 0],
    )
    for sign in (-1, 1):
        drone = np.sin(phase(45.69 + 0.32 * sign + 0.1 * np.sin(t))) + 0.46 * np.sin(
            phase(68.8 + 0.25 * np.cos(0.83 * t))
        )
        drone += 0.5 * noise(t, 33, 69) + 0.149 * noise(t, 71, 166)
        put(track, 0, pressure * drone, 0.061, sign * 0.84)
    track *= np.interp(t, [0, 0.134, LENGTH - 0.303, LENGTH], [0, 1, 1, 0])[:, None]
    return track


def master(track):
    # Control sharp transients before matching program loudness.
    norm_meter = loud.Meter(R)
    mix = filt(track, 29, "highpass")
    mix = 0.898 * np.tanh(mix * 1.26)
    for _ in range(3):
        gain = 10 ** ((-16.5 - norm_meter.integrated_loudness(mix)) / 20)
        mix = np.clip(mix * gain, -0.843, 0.843)
    assert np.isfinite(mix).all()
    print(
        f"{len(mix) / R:g} seconds, {norm_meter.integrated_loudness(mix):.1f} LUFS, peak {20 * np.log10(np.max(abs(mix))):.2f} dBFS"
    )
    sf.write(DEST / "ambush.wav", mix, R, subtype="PCM_24")


def audition():
    """Close, dry Foley for the turntable. Scrubbing can start at any sample."""
    folder = DEST / "audition"
    folder.mkdir(exist_ok=True)

    def gait(stride, contacts):
        events = []
        for i in range(contacts):
            side = 0.13 * (-1) ** i
            events += [
                (i * stride, strike(1.44 + rng.uniform(-0.21, 0.21)), -12, side),
                (i * stride, scatter(0.19, 13), -18, side),
                (i * stride + 2, tick(rng.uniform(255, 364)), -23, side),
            ]
        return events

    def landing(f):
        return [
            (f, "landing", -3),
            (f + 1, "shale", -12, 0.38),
            (f + 2, tick(290), -15, -0.22),
            (f + 6, breath(0.49, False), -16),
        ]

    def spring(f):
        return [
            (f - 18, breath(0.36, True), -11),
            (f - 8, tick(406), -18, 0.2),
            (f - 2, wing(0.51), -10),
            (f, "step", -11),
            (f + 1, "launch", -5),
        ] + landing(f + 30)

    # Positions use the same 48 Hz chart as the rig. Fire starts at the
    # first backwards motion of the barrel, ahead of the bolt's loud tail.
    events = {
        "Idle": [(5, "breathe", -15), (61, "snarl", -16), (108, breath(0.86, True), -20)],
        "Walk": gait(14, 2),
        "Run": gait(9, 2),
        "Gather": gait(9, 2) + [(2, wing(0.33), -20)],
        "Alert": [
            (0, breath(0.39, True), -9),
            (14, tick(205), -15),
            (20, "alert", -4),
            (21, wing(0.36), -11),
            (50, tick(249), -10),
        ],
        "Ambush": gait(9, 5) + [(6, "snarl", -13)] + spring(62),
        "Pounce": spring(28),
        "Leap": [(0, "shale", -14), (0, wing(0.47), -11), (1, "launch", -4)],
        "Land": landing(0),
        "Guard": [(1, "snarl", -12), (27, tick(347), -22), (43, "breathe", -18)],
        "Rake": [(0, tick(462), -17), (2, "bite", -6), (6, "slash", -5, -0.39), (11, strike(1.4), -13)],
        "Swipe": [(1, tick(221), -16), (5, "bite", -7), (7, "slash", -5, 0.29)],
        "Shoot": [(0, "ready", -16), (5, "fire", -5), (7, tick(305, True), -9), (15, "clack", -12)],
        "Hit": [(0, strike(1.63), -7), (2, "bite", -9), (7, tick(153), -11, 0.3)],
        "Death": [
            (1, "snarl", -8),
            (11, wing(0.31), -13),
            (19, strike(1.23), -8),
            (22, "landing", -4),
            (24, "shale", -10),
            (27, tick(131), -10),
            (29, breath(0.64, False), -10),
        ],
    }
    assert events.keys() == LENGTHS.keys()
    for name, cues in events.items():
        n = round(R * LENGTHS[name] / FPS)
        track = np.zeros((n + 2 * R, 2))
        for frame, source, level, *pan in cues:
            wave = SFX[source] if isinstance(source, str) else source
            put(track, frame / FPS, wave, 10 ** (level / 20), *pan)
        room(track, 0.34, 0.074)
        mix = filt(track, 32, "highpass")
        if name in LOOPS:
            # Wrap the room tail over the first step for gapless gait cycles.
            mix = np.pad(mix, ((0, -len(mix) % n), (0, 0))).reshape(-1, n, 2).sum(axis=0)
            assert np.max(abs(mix[0] - mix[-1])) < 0.05
        else:
            mix = mix[: n + round(0.4 * R)]
            mix[-2205:] *= np.linspace(1, 0, 2205)[:, None]
        mix = np.tanh(1.37 * mix)
        assert np.isfinite(mix).all() and 0.07 < abs(mix).max() < 1
        sf.write(folder / (name + ".wav"), mix, R, subtype="PCM_16")
    print(f"Prepared {len(events)} synchronized auditions")


if __name__ == "__main__":
    bank()
    master(soundstage())
    audition()
