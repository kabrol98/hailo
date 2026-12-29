"""Every spoken line in the campaign, and what the radio does to it.

    python tools/audio/dialogue.py

puts the takes in cast/dry/ on the air again. direct.py acts new ones.
"""

import hashlib
from pathlib import Path
from typing import NamedTuple
import re

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf

# The takes as they were acted (direct.py), before any radio.
DRY = Path(__file__).with_name("cast") / "dry"
ROOT = Path("scripts/campaign")
SCENES = Path("scripts/cutscene")
# In a cutscene these people stand next to you, and so does everyone in a place
# listed here. Everyone else is on the radio.
BESIDE = {"OKAFOR", "LT. ABARA"}
HERE = {"hulk.survivors"}
OUT = Path("assets/audio/dialogue")


class Transmission(NamedTuple):
    channel: str
    opening: bool
    closing: bool
    place: str = ""
    line: str = ""


def script():
    for path in [
        ROOT / f"{name}.gd"
        for name in ("recordings", "tutorial", "hazards", "finale", "callouts")
    ] + sorted(SCENES.glob("*.gd")):
        # A push-to-talk burst spans consecutive lines from the same speaker
        # inside one scripted exchange.
        groups = re.findall(
            r'(?:"([a-z_.0-9]+)": )?\[((?:\s*"[^"]+"\s*,?)+)\s*\]', path.read_text()
        )
        for place, group in groups:
            lines = re.findall(r'"([A-Z. ]+): ([^"]+)"', group)
            for i, (actor, text) in enumerate(lines):
                channel = "log"
                if path.parent == SCENES and actor in BESIDE or place in HERE:
                    channel = "room"
                elif actor in ("KESTREL", "HERON", "MAGPIE"):
                    channel = "distress"
                elif path.stem != "recordings" or place.endswith(".landing"):
                    channel = "radio"
                tx = Transmission(
                    channel,
                    i == 0 or lines[i - 1][0] != actor,
                    i == len(lines) - 1 or lines[i + 1][0] != actor,
                    f"{place}#{i}",
                    f"{actor}: {text}",
                )
                key = hashlib.md5(f"{actor}: {text}".encode()).hexdigest()
                yield key, text, tx


def spoken(line):
    return (
        line.replace("N or D-pad", "En or Dee pad")
        .replace("M or View", "Em or View")
        .replace("E or X", "Ee or Ex")
        .replace(" IS ", " is ")
        .replace("Osei", "Oh-say")
        .replace("Magpie,", "Magpie.")
        .replace("glow when it steps", "glow, when it steps")
        .replace("in the hull.", "in the HULL.")
        .replace("...", "…")
    )


def master(key, audio, sr, source):
    # Keep the detail of the auditions. Only roll off rumble and the very top.
    live = source.channel != "log"
    x = sig.sosfilt(
        sig.butter(
            2,
            [75 if live else 100, 10500 if live else 9000],
            btype="bandpass",
            fs=sr,
            output="sos",
        ),
        audio,
    )
    active = np.flatnonzero(abs(x) > 0.008)
    if not active.size or len(x) < sr or len(x) >= 14 * sr:
        raise ValueError(f"Check the take for {key}")
    x = x[max(0, active[0] - int(sr * 0.095)) : active[-1] + int(sr * 0.16)]
    x[:240] *= np.linspace(0, 1, 240)
    x[-480:] *= np.linspace(1, 0, 480)
    path = DRY / (key + ".ogg")
    x *= 10 ** ((-17.5 - loud.Meter(sr).integrated_loudness(x)) / 20)
    x = np.sign(x) * (
        np.minimum(abs(x), 0.5) + 0.39 * np.tanh(np.maximum(0, abs(x) - 0.5) / 0.39)
    )
    sf.write(path, np.pad(x, (720, 1920)), sr, subtype="VORBIS")
    transmit(key, *sf.read(path), source)


# Low and high cutoffs, drive, receiver noise floor. A handheld log has
# more body than a headset. Any narrower than this and a voice quacks. Pilots use the narrowest, least stable link.
CHANNELS = {
    "room": (80, 10500, 1.0, 0.0004),
    "log": (165, 5900, 1.65, 0.0016),
    "radio": (150, 6200, 1.25, 0.0024),
    "distress": (230, 4600, 1.9, 0.0042),
}


def transmit(key, dry, sr, tx):
    low, high, drive, floor = CHANNELS[tx.channel]
    rng = np.random.default_rng(int(key[:8], 16))
    t = np.arange(len(dry)) / sr

    def band(x, lo, hi):
        return sig.sosfilt(sig.butter(3, [lo, hi], "bandpass", fs=sr, output="sos"), x)

    # Headset compression, and a little of the small receiver's resonance.
    x = band(dry, low, high)
    x += 0.12 * band(x, 1250, 2650)
    x = band(np.tanh(drive * x), low, high)
    x *= 10 ** ((-17.5 - loud.Meter(sr).integrated_loudness(x)) / 20)
    hiss = band(rng.normal(size=len(x)), 650, high + 650)
    hiss /= hiss.std()
    x += floor * hiss
    if tx.channel == "distress":
        # Short fades with a little static in the gaps. Never drop a syllable.
        for at in rng.uniform(0.3, t[-1] - 0.3, size=round(t[-1] * 0.6)):
            fade = np.exp(-(((t - at) / 0.019) ** 2))
            x += fade * (0.021 * hiss - 0.36 * x)

    # Key clicks and squelch live in the existing handles, outside speech.
    for opening, enabled in [(True, tx.opening), (False, tx.closing)]:
        if not enabled or tx.channel == "room":
            continue
        u = t if opening else t[-1] - t
        age = u - 0.006
        click = np.exp(-np.maximum(age, 0) * 390) * (age >= 0)
        x += click * (
            0.08 * np.sin(2 * np.pi * (1190 if opening else 830) * age) + 0.026 * hiss
        )
        if tx.channel != "log":
            width = 0.023 if opening else 0.065
            x += 0.037 * hiss * np.sin(np.pi * np.minimum(u / width, 1)) ** 2
    x *= np.clip(np.minimum(t, t[-1] - t) / 0.004, 0, 1)
    # Catch short transients without turning down the entire phrase.
    x = np.sign(x) * (
        np.minimum(abs(x), 0.55) + 0.31 * np.tanh(np.maximum(0, abs(x) - 0.55) / 0.31)
    )
    sf.write(OUT / (key + ".ogg"), x, sr, subtype="VORBIS")


def remix():
    OUT.mkdir(parents=True, exist_ok=True)
    for key, _, tx in script():
        transmit(key, *sf.read(DRY / (key + ".ogg")), tx)


if __name__ == "__main__":
    remix()
