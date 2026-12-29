"""Cut the public domain and CC0 recordings that the cutscenes are built from.

    python tools/audio/field_cuts.py <folder with the downloads> [names]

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
    "crickets": ("crickets_1.mp3", 0, 11.4),
    "jet": ("sfx100v2_loop_ambient_01.ogg", 0, 10),
    "turbine": ("sfx100v2_loop_machine_01.ogg", 0, 7.5),
    "motor": ("sfx100v2_loop_machine_04.ogg", 0, 4.5),
    "rumble": ("sfx100v2_loop_ambient_03.ogg", 0, 3.5),
    "burst": ("rocket_engine.001.wav", 0, 6),
    "blast": ("Chunky Explosion.mp3", 0, 5.5),
    "blast_far": ("NenadSimic - Muffled Distant Explosion.wav", 0, 5.1),
    "musket": ("Unkown.wav", 0, 5.7),
    "creak": ("tree_creak_0.ogg", 0, 6.5),
    "flames": ("fire-1_0.ogg", 0, 3.5),
    "static": ("radio_noise_loop.wav", 0, 12),
    "wind_soft": ("wind background noise 2.wav", 5, 45),
    "crowd": ("crowd_shouting_0.ogg", 0, 27),
    "monitor": ("monitor.oga", 0, 16),
    "heart": ("heartbeat_slow_0.wav", 0, 1.8),
    "ice_1": ("LedasLuzta.ogg", 0, 0.59),
    "ice_2": ("LedasLuzta33.ogg", 0, 1.32),
    "ice_3": ("LedasLuzta4.ogg", 0, 1.03),
    "ice_4": ("LedasLuzta5.ogg", 0, 0.84),
    "bison": ("bison_yell-YELLMM8K2005914Bison.mp3", 0, 10.5),
    "bison_far": ("bison_yell-YELLMM8K2005918Bison.mp3", 6, 11.2),
    "elk_2": ("elk_yell-ElkBugle2.mp3", 2.3, 5.2),
    "elk_calf": ("elk_yell-YELLMJ23ElkCalf20051116.mp3", 0, 9),
    "eagle": ("goldeneagle_yell-YELLBAEA20160912T07ms.mp3", 47.8, 50.0),
    "raven": ("raven_yell-RavenBlackSandBasin.mp3", 4.8, 9.0),
    "fox": ("redfox_yell-YELLMJ23200837redfox.mp3", 0.4, 8.2),
}
only = sys.argv[2:]
OUT = Path(__file__).parent / "field"
for name, (file, a, b) in CUTS.items():
    if only and name not in only:
        continue
    x, r = sf.read(next(Path(sys.argv[1]).rglob(file)))
    x = x if x.ndim == 1 else x.mean(1)
    x = sig.sosfiltfilt(sig.butter(2, 30, "high", fs=r, output="sos"), x[round(a * r) : round(b * r)])
    x *= 0.8 / abs(x).max()
    sf.write(OUT / f"{name}.ogg", x, r, format="OGG", subtype="VORBIS")
