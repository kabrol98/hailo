"""The Brood Mother's cues in the fight, cut from recordings like her waking.

    python tools/audio/brood_mother.py

effects.py and thorn.py leave these four files alone.
"""

import numpy as np
import soundfile as sf
from recordings import R, band, cut, shaped

CRY = ((0, 0), (0.05, 1), (0.75, 0.9), (1, 0))


def cue(name, dur, level, *layers):
    x = np.zeros(round(dur * R))
    for at, gain, y in layers:
        i = round(at * R)
        y = y[: len(x) - i]
        x[i : i + len(y)] += gain * y
    x = band(x, 34, 0)
    x *= level / np.abs(x).max()
    x[-700:] *= np.linspace(1, 0, 700)
    sf.write(f"assets/audio/{name}.wav", x, R, subtype="PCM_16")


def cry(a, dur):
    return [
        (0, 1.0, shaped(cut("tiger_roars", a, a + dur * 0.82, 0.82, 55), *CRY)),
        (0, 0.6, shaped(cut("tiger_roars", a, a + dur * 0.5, 0.5, 40, 300), *CRY)),
    ]


SWELL = ((0, 0), (0.35, 1), (0.7, 0.6), (1, 0))
cue("effects/brood_mother", 1.6, 0.8, *cry(13.2, 1.6))
cue("thorn/brood_mother_pain", 0.75, 0.46, *cry(3.6, 0.75))
cue("thorn/brood_mother_idle", 1.65, 0.34, (0, 1.0, shaped(cut("beast", 1.3, 2.6, 0.8, 45, 0, 0.15), *SWELL)))
cue(
    "thorn/brood_mother_move", 0.72, 0.56,
    (0, 1.0, cut("bfh1_hit_07", rate=0.6, high=1800)),
    (0.01, 0.6, cut("wood_hit_09", rate=0.45, high=700)),
    (0.14, 0.5, cut("bfh1_hit_06", rate=0.6, high=1500)),
)
