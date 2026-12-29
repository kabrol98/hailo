"""Bake campaign speech from the actual scripts. Use Qwen3-TTS Base and the approved studio takes."""

import argparse
import hashlib
from pathlib import Path
from typing import NamedTuple
import re

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf

# Each role uses one original synthetic performance. The stem is the
# six-character prefix of the line that doubles as the reference take.
REFERENCES = Path(__file__).with_name("cast")
DRY = REFERENCES / "dry"
CAST = {
    "COMMAND": "f160fc",
    "CPT. HALE": "eaaeaa",
    "DR. OSEI": "e68a90",
    "ENG. VARGA": "439452",
    "RELAY": "b5dfc6",
    "SGT. OKAFOR": "7ebb24",
    "OKAFOR": "7ebb24",
    "KESTREL": "7cc3ef",
    "CPL. VANCE": "951444",
    "SCOUT REYES": "755194",
    "LT. HASSAN": "3147fd",
    "DR. OYELARAN": "354edb",
    "ENG. PARK": "35b691",
    "DR. HALVORSEN": "578c88",
    "FOREMAN OYELARAN": "9a9439",
    "TECH WIRTH": "2ae586",
    "DR. SANTOS": "8477db",
    "CAPT. MOREAU": "4b57b2",
    "LT. ABARA": "1eb2b7",
    "FOREMAN DIAS": "fe8e73",
    "PARAMEDIC LIN": "00adf2",
    "DR. OKONJO": "71b254",
}
PILOTS = {"jungle": "7cc3ef", "desert": "c02607", "hulk": "8b48af"}
ROOT = Path("scripts/campaign")
SCENES = Path("scripts/cutscene")
# In a cutscene these people stand next to you. Everyone else is on the radio.
BESIDE = {"OKAFOR", "LT. ABARA"}
OUT = Path("assets/audio/dialogue")


class Transmission(NamedTuple):
    channel: str
    opening: bool
    closing: bool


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
        ROOT / f"{name}.gd" for name in ("tutorial", "hazards", "finale", "callouts")
    ] + sorted(SCENES.glob("*.gd")):
        # A push-to-talk burst spans consecutive lines from the same speaker
        # inside one scripted exchange. Location variants share its boundaries.
        groups = re.findall(r'\[((?:\s*"[^"]+"\s*,?)+)\s*\]', path.read_text())
        for group in groups:
            lines = re.findall(r'"([A-Z. ]+): ([^"]+)"', group)
            for i, (actor, text) in enumerate(lines):
                if actor not in CAST and actor != "PILOT":
                    continue
                voice = PILOTS[path.stem] if actor == "PILOT" else CAST[actor]
                channel = "log"
                if path.parent == SCENES and actor in BESIDE:
                    channel = "room"
                elif actor in ("PILOT", "KESTREL") or path.stem == "hazards":
                    channel = "distress"
                elif actor == "COMMAND" or (
                    path.parent == SCENES or path.stem in ("finale", "callouts")
                ):
                    channel = "radio"
                tx = Transmission(
                    channel,
                    i == 0 or lines[i - 1][0] != actor,
                    i == len(lines) - 1 or lines[i + 1][0] != actor,
                )
                for place in sorted(places) if "{where}" in text else [""]:
                    line = text.replace("{where}", place)
                    key = hashlib.md5(f"{actor}: {line}".encode()).hexdigest()
                    yield key, voice, line, tx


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
    for key, _, _, tx in script():
        transmit(key, *sf.read(DRY / (key + ".ogg")), tx)


def render(model_dir, missing=False, only=(), seed=0):
    from mlx_audio.tts.utils import load_model
    import mlx.core as mx

    lines = list(script())
    OUT.mkdir(parents=True, exist_ok=True)
    DRY.mkdir(parents=True, exist_ok=True)
    mx.set_cache_limit(256 * 1024**2)
    model = load_model(str(model_dir))
    for ref in [*CAST.values(), *PILOTS.values()]:
        role = [item for item in lines if item[1] == ref]
        transcript = (REFERENCES / (ref + ".txt")).read_text().strip()
        path = REFERENCES / (ref + ".wav")
        todo = []
        for item in role:
            key, _, text, source = item
            if only and not key.startswith(tuple(only)):
                continue
            if missing and (OUT / (key + ".ogg")).exists():
                continue
            if text == transcript and not seed:
                master(key, *sf.read(path), source)
            else:
                todo.append(item)
        for start in range(0, len(todo), 4):
            batch = todo[start : start + 4]
            mx.random.seed(int(batch[0][0][:7], 16) + seed)
            results = model.batch_generate(
                texts=[spoken(line[2]) for line in batch],
                ref_audio=str(path),
                ref_text=transcript,
                lang_code="english",
                temperature=0.68,
                max_tokens=180,
            )
            seen = set()
            for result in results:
                index = result.sequence_idx
                key, _, text, source = batch[index]
                master(
                    key, np.array(result.audio).flatten(), result.sample_rate, source
                )
                print(
                    key,
                    ref,
                    round(len(result.audio) / result.sample_rate, 2),
                    text,
                    flush=True,
                )
                seen.add(index)
                mx.clear_cache()
            if len(seen) != len(batch):
                raise RuntimeError("Incomplete dialogue batch")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model_dir", type=Path, nargs="?")
    parser.add_argument(
        "--remix", action="store_true", help="Process the existing dry takes"
    )
    parser.add_argument("--missing", action="store_true")
    parser.add_argument("--only", nargs="+", default=[])
    parser.add_argument("--seed", type=int, default=0)
    args = parser.parse_args()
    if args.remix:
        if args.model_dir or args.missing or args.only or args.seed:
            parser.error("--remix processes all dry takes and takes no other arguments")
        remix()
    elif args.model_dir:
        render(args.model_dir, args.missing, args.only, args.seed)
    else:
        parser.error("Supply model_dir or --remix")
