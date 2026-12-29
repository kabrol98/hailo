"""Render the Thorn's mono voices, locomotion and anticipation cues."""

import numpy as np
import soundfile as sf
from render import OUT, R, clock, filt, noise, norm, pi

# Fundamental, two throat resonances, mechanical overtone, flutter rate.
VOICES = {
    "stalker": (234, 780, 2630, 3.17, 37),
    "trooper": (119, 490, 1390, 2.08, 24),
    "bulwark": (61, 265, 880, 1.52, 14),
    "lancer": (311, 980, 2240, 1.415, 8),
    "howler": (179, 620, 1740, 1.49, 6),
    "sentry": (99, 390, 1200, 3.91, 46),
    "brood_mother": (84, 320, 1610, 2.37, 28),
    "lancer_spire": (196, 740, 1880, 1.41, 11),
    "rime": (107, 470, 2460, 2.71, 19),
    "spine": (78, 363, 1460, 3.46, 34),
    "colossus": (48, 210, 730, 1.08, 9),
}
# A gait is a small cluster of contacts, not a fixed interval loop. Sentry
# uses angular displacement. The two stationary bosses use a pressure cycle.
GAITS = {
    "stalker": (0, 0.043, 0.097),
    "trooper": (0, 0.064),
    "bulwark": (0, 0.058, 0.193),
    "lancer": (),
    "howler": (0, 0.078, 0.116),
    "sentry": (0, 0.104),
    "brood_mother": (0, 0.059, 0.14, 0.20),
    "lancer_spire": (),
    "rime": (0, 0.042, 0.118),
    "spine": (0, 0.25),
    "colossus": (0, 0.135, 0.231),
}


def envelope(t, start, attack, decay):
    u = np.maximum(t - start, 0)
    return (1 - np.exp(-u / attack)) * np.exp(-u / decay)


def voice(kind, cue):
    base, low, high, ratio, flutter = VOICES[kind]
    scale = np.clip((135 / base) ** 0.45, 0.74, 1.52)
    length = dict(idle=1.32, alert=0.77, pain=0.42, ready=0.33)[cue] * scale
    if cue == "ready":
        length = 0.38 if kind == "lancer" else 0.29
    t = clock(length)
    u = t / length
    if cue == "idle":
        contour = [1, 0.96, 1.16, 0.82, 0.74]
        env = np.sin(pi * u) ** 1.6 * (0.58 + 0.42 * np.cos(2 * pi * u + 1.9) ** 2)
    elif cue == "pain":
        contour = [2.4, 1.6, 0.95, 0.68, 0.42]
        env = envelope(u, 0, 0.013, 0.29)
    elif cue == "alert":
        contour = [0.74, 1.46, 1.12, 1.64, 1.21]
        env = envelope(u, 0, 0.035, 0.235) + envelope(u, 0.34, 0.021, 0.26)
    else:
        contour = [0.52, 0.71, 1, 1.55, 2.14]
        env = np.sin(pi * u) ** 0.65
    hz = base * np.interp(u, [0, 0.15, 0.45, 0.7, 1], contour)
    phase = np.cumsum(hz * (1 + 0.047 * np.sin(2 * pi * flutter * t))) * 2 * pi / R
    breath = noise(t, 95, 3900)
    fold = np.tanh(2.7 * np.sin(phase) + 0.74 * np.sin(phase * ratio) + 0.32 * breath)
    body = filt(fold, [low * 0.71, low * 1.23], "bandpass")
    rasp = filt(fold, [high * 0.82, high * 1.16], "bandpass")
    motor = np.sin(phase * ratio) * (0.55 + 0.45 * np.sin(2 * pi * flutter * t))
    if kind in ("lancer", "lancer_spire", "sentry"):
        x = 0.36 * body + 0.27 * rasp + 0.45 * motor + 0.18 * np.sin(phase)
    elif kind == "howler":
        x = (
            0.47 * np.sin(phase)
            + 0.31 * np.sin(phase * 1.5)
            + 0.56 * body
            + 0.24 * rasp
        )
    else:
        x = 0.87 * body + 0.63 * rasp + 0.36 * fold + 0.12 * motor
    if cue == "idle":
        x = 0.48 * x + 0.25 * noise(t, low, high) * (0.55 + 0.45 * np.sin(pi * u))
    if cue == "ready":
        # A short valve opening, followed by the species' rising overtone.
        x = (
            x * 0.6
            + motor * 0.34
            + noise(t, 730, 5300) * (0.48 * np.exp(-u * 12) + 0.11)
        )
    return x * env


def motion(kind):
    base, low, high, ratio, flutter = VOICES[kind]
    contacts = GAITS[kind]
    t = clock(0.72 if base < 100 else 0.39)
    if not contacts:
        phase = 2 * pi * (base * t * 0.57 + 4 * t * t)
        return (
            np.sin(phase) + 0.3 * np.sin(phase * ratio) + 0.38 * noise(t, 270, 920)
        ) * np.sin(pi * t / t[-1]) ** 2
    heavy = base < 90
    x = 0.15 * noise(t, low, high) * envelope(t, 0, 0.015, 0.096)
    for i, at in enumerate(contacts):
        u = np.maximum(t - at, 0)
        mass = base * (0.64 + 0.09 * i)
        pulse = np.sin(2 * pi * (mass * u + 2.1 * (1 - np.exp(-u / 0.019))))
        thud = (pulse + 0.56 * noise(t, 56, 370)) * envelope(
            t, at, 0.002, 0.104 if heavy else 0.035
        )
        shell = noise(t, high * 0.63, high * 2.3) * envelope(t, at, 0.0006, 0.014)
        ring = np.sin(2 * pi * low * ratio * u) * envelope(t, at, 0.002, 0.047)
        x += (thud + 0.46 * shell + 0.2 * ring) / (1 + i * 0.6)
    if kind == "sentry":
        x = (
            0.43 * x
            + 0.34
            * np.sin(2 * pi * (352 * t + 170 * t * t))
            * np.sin(pi * t / t[-1]) ** 2
        )
    return x


def save(name, x, peak):
    if name.startswith("brood_mother"):
        return  # recorded: brood_mother.py
    x = norm(filt(x, 34, "highpass")) * peak
    x[:55] *= np.linspace(0, 1, 55)
    x[-700:] *= np.linspace(1, 0, 700)
    sf.write(OUT / "thorn" / (name + ".wav"), x, R)


(OUT / "thorn").mkdir(parents=True, exist_ok=True)
for name in VOICES:
    save(name + "_move", motion(name), 0.56)
    for action, level in dict(idle=0.34, pain=0.46, alert=0.48, ready=0.55).items():
        if action in ("alert", "ready") and name not in (
            "stalker",
            "trooper",
            "bulwark",
            "lancer",
            "howler",
            "sentry",
        ):
            continue
        save(name + "_" + action, voice(name, action), level)
