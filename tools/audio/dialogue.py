"""Bake campaign speech from the actual scripts. Pass the Kokoro model directory."""

import hashlib
from pathlib import Path
import re
import sys

from kokoro_onnx import Kokoro
import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf

CAST = {
    "COMMAND": "af_kore",
    "CPT. HALE": "am_michael",
    "DR. OSEI": "bf_emma",
    "ENG. VARGA": "bm_george",
    "RELAY": "am_echo",
    "SGT. OKAFOR": "bm_daniel",
    "CPL. VANCE": "am_fenrir",
    "SCOUT REYES": "af_heart",
    "LT. HASSAN": "bm_lewis",
    "DR. OYELARAN": "bf_alice",
    "ENG. PARK": "af_nova",
    "DR. HALVORSEN": "af_sarah",
    "FOREMAN OYELARAN": "am_onyx",
    "TECH WIRTH": "am_puck",
    "DR. SANTOS": "bf_isabella",
    "CAPT. MOREAU": "bm_fable",
    "LT. ABARA": "af_aoede",
    "FOREMAN DIAS": "am_eric",
    "PARAMEDIC LIN": "af_bella",
    "DR. OKONJO": "bf_lily",
}
PILOTS = {"jungle": "af_alloy", "desert": "am_liam", "hulk": "af_jessica"}
ROOT = Path("scripts/campaign")
OUT = Path("assets/audio/dialogue")


def script():
    zones = sorted((ROOT / "zones").glob("*.gd"))
    places = {z.stem.capitalize() + " landing zone" for z in zones}
    for z in zones:
        places.update(
            re.findall(
                r'(?:outpost": \{|"id": "(?:home|landing)", )"name": "([^"]+)"',
                z.read_text(),
            )
        )
    for path in zones + [
        ROOT / f"{name}.gd" for name in ("tutorial", "hazards", "finale")
    ]:
        for actor, text in re.findall(r'"([A-Z. ]+): ([^"]+)"', path.read_text()):
            if actor not in CAST and actor != "PILOT":
                continue
            voice = PILOTS[path.stem] if actor == "PILOT" else CAST[actor]
            for place in sorted(places) if "{where}" in text else [""]:
                line = text.replace("{where}", place)
                key = hashlib.md5(f"{actor}: {line}".encode()).hexdigest()
                yield key, voice, line, path.stem


def render(model, key, voice, line, source):
    # Spell out keycaps so they don't sound like articles or roman numerals.
    spoken = (
        line.replace("N or D-pad", "En or Dee pad")
        .replace("M or View", "Em or View")
        .replace("E or X", "Ee or Ex")
        .replace(" IS ", " is ")
    )
    urgent = voice in PILOTS.values() or source == "hazards"
    x, sr = model.create(
        spoken,
        voice=voice,
        lang="en-gb" if voice[0] == "b" else "en-us",
        speed=1.09 if urgent else 1.01 if source == "tutorial" else 0.98,
    )
    # Open comms have a clearer top end than recovered field recorders.
    live = source in ("tutorial", "finale", "hazards")
    x = sig.sosfilt(
        sig.butter(
            3,
            [125 if live else 210, 8400 if live else 5400],
            btype="bandpass",
            fs=sr,
            output="sos",
        ),
        x,
    )
    x *= 10 ** ((-17 - loud.Meter(sr).integrated_loudness(x)) / 20)
    x = 0.89 * np.tanh(x / 0.89)
    rng = np.random.default_rng(int(key[:8], 16))
    x = np.pad(x, (1440, 3600))
    hiss = sig.sosfilt(
        sig.butter(2, [700, 5000], btype="bandpass", fs=sr, output="sos"),
        rng.normal(size=len(x)),
    )
    x += hiss * (0.0008 if live else 0.0022)
    x[:960] *= np.linspace(0, 1, 960)
    x[-2400:] *= np.linspace(1, 0, 2400)
    sf.write(OUT / (key + ".ogg"), x, sr, subtype="VORBIS")
    print(key, source, voice, round(len(x) / sr, 2), line, flush=True)


if __name__ == "__main__":
    models = Path(sys.argv[1])
    model = Kokoro(str(models / "kokoro-v1.0.onnx"), str(models / "voices-v1.0.bin"))
    OUT.mkdir(parents=True, exist_ok=True)
    for item in script():
        if "--missing" not in sys.argv or not (OUT / (item[0] + ".ogg")).exists():
            render(model, *item)
