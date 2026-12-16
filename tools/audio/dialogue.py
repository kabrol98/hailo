"""Bake campaign speech from the actual scripts. Use Qwen3-TTS Base and the approved studio takes."""

import argparse
import hashlib
from pathlib import Path
import re

import numpy as np
import pyloudnorm as loud
import scipy.signal as sig
import soundfile as sf

# Each role uses one original synthetic performance. The stem is the
# six-character prefix of the line that doubles as the reference take.
REFERENCES = Path(__file__).with_name("cast")
CAST = {
    "COMMAND": "f160fc",
    "CPT. HALE": "eaaeaa",
    "DR. OSEI": "e68a90",
    "ENG. VARGA": "439452",
    "RELAY": "b5dfc6",
    "SGT. OKAFOR": "7ebb24",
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
    live = source in ("tutorial", "finale", "hazards")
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
    x *= 10 ** ((-17.5 - loud.Meter(sr).integrated_loudness(x)) / 20)
    # Soft knee above -6 dB, leaving quieter consonants alone.
    x = np.sign(x) * (
        np.minimum(abs(x), 0.5) + 0.39 * np.tanh(np.maximum(0, abs(x) - 0.5) / 0.39)
    )
    x[:240] *= np.linspace(0, 1, 240)
    x[-480:] *= np.linspace(1, 0, 480)
    sf.write(OUT / (key + ".ogg"), np.pad(x, (720, 1920)), sr, subtype="VORBIS")


def render(model_dir, missing=False, only=(), seed=0):
    from mlx_audio.tts.utils import load_model
    import mlx.core as mx

    lines = list(script())
    OUT.mkdir(parents=True, exist_ok=True)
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
    parser.add_argument("model_dir", type=Path)
    parser.add_argument("--missing", action="store_true")
    parser.add_argument("--only", nargs="+", default=[])
    parser.add_argument("--seed", type=int, default=0)
    render(**vars(parser.parse_args()))
