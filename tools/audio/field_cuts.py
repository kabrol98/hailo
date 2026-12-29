"""Cut the public domain and CC0 recordings that brood_wakes.py is built from.

    python tools/audio/field_cuts.py <folder with the downloads>

README.md here lists where each comes from.
"""

import sys
from pathlib import Path

import scipy.signal as sig
import soundfile as sf

CUTS = {
    "tiger_roars": ("439280_schots_angry-tiger.wav", 0, 14.2),
    "tiger_low": ("439280_schots_angry-tiger.wav", 43.5, 65.5),
    "gator_long": ("Alligatorbellow1.ogg", 1.4, 11.6),
    "gator_short": ("Alligatorbellow1.ogg", 13.9, 19.9),
    "gator_deep": ("27alligator2bellow.ogg", 0.8, 6.8),
    "beast": ("troll-roars_0.ogg", 0, 10.9),
    "thunder": ("rain-thunder.ogg", 21, 44),
    "quake": ("shake.flac", 0, 5.3),
    "cave_in": ("cave_in_-_starninjas_0.ogg", 0, 4.2),
}
OUT = Path(__file__).parent / "field"
for name, (file, a, b) in CUTS.items():
    x, r = sf.read(next(Path(sys.argv[1]).rglob(file)))
    x = x if x.ndim == 1 else x.mean(1)
    x = sig.sosfiltfilt(sig.butter(2, 30, "high", fs=r, output="sos"), x[round(a * r) : round(b * r)])
    x *= 0.8 / abs(x).max()
    sf.write(OUT / f"{name}.ogg", x, r, format="OGG", subtype="VORBIS")
