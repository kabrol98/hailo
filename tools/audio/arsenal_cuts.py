"""Cut the CC0 recordings that arsenal.py is built from.

    python tools/audio/arsenal_cuts.py <folder with the downloads> [names]

README.md here lists where each comes from.
"""

import sys
from pathlib import Path

import numpy as np
import scipy.signal as sig
import soundfile as sf

R = 44100
# name: (file, seconds from, seconds to); a gunshot is given by where to look for it and how long to keep
CUTS = {
    **{f"gun_ak_{i}": ("C_28P.wav", a, a + 1.3) for i, a in enumerate((0.61, 3.25, 6.02, 9.15))},
    "gun_ar_0": ("D_32P.wav", 0.70, 2.1),
    **{f"gun_m45_{i}": ("G_31P.wav", a, a + 1.0) for i, a in enumerate((0.31, 3.50, 6.72))},
    "gun_1911": ("A_42P.wav", 0.94, 2.3),
    "gun_mosin": ("M_21P.wav", 1.03, 3.4),
    "gun_enfield": ("B_24P.wav", 1.30, 3.4),
    "gun_nova": ("O_21P.wav", 0.43, 2.2),
    "gun_model12": ("K_22P.wav", 0.84, 2.6),
    # the same guns from microphones further off, where the report has its body and its echo
    "far_1911": ("A_34P.wav", 1.54, 3.7),
    "far_enfield": ("B_16P.wav", 6.0, 8.6),
    "far_arisaka": ("E_18P.wav", 0.38, 2.9),
    "far_ar": ("D_24P.wav", 3.94, 6.2),
    "far_ak": ("C_34P.wav", 5.18, 7.6),
    "far_model12": ("K_17P.wav", 0.91, 3.4),
    "far_m45": ("G_33P.wav", 8.0, 10.0),
    "far_tikka": ("W_24P.wav", 0.78, 3.4),
    "mag_rifle": ("assaultriflereload1_0.wav", 0.0, 1.56),
    "mag_pistol": ("reload.wav", 0.0, 1.59),
    "pump": ("shotguncock_0.wav", 0.0, 0.47),
    "shell_in": ("sg_Subsequent_Shells.wav", 0.62, 1.12),
    "clicks": ("equipment_clicks3.wav", 0.0, 6.0),
    "spark": ("spark.wav", 0.0, 0.34),
    "sparks": ("continuousspark.wav", 0.0, 0.22),
    "fire": ("fire-1.wav", 0.0, 2.87),
    "ignition": ("ignition.flac", 0.30, 1.17),
    "burst_0": ("bang_05.ogg", 0.0, 1.1),
    "burst_1": ("cannon_02.ogg", 0.0, 1.8),
    "burst_2": ("cannon_04.ogg", 0.1, 0.9),
    "bang_spit": ("bang_09.ogg", 0.0, 1.1),
    "firework_hiss": ("fw_02.ogg", 0.2, 1.1),
    "gore": ("crack11.mp3.flac", 0.0, 4.6),
    "gore_dry": ("crack12.mp3.flac", 0.5, 3.5),
    "slap_0": ("wet_towel_on_body-08.flac", 0.05, 0.5),
    "slap_1": ("wet_towel_on_body-01.flac", 0.0, 0.5),
    "slap_2": ("wet_towel_on_body-04.flac", 0.0, 0.4),
}
OUT = Path(__file__).parent / "field"
only = sys.argv[2:]
for name, (file, a, b) in CUTS.items():
    if only and name not in only:
        continue
    x, r = sf.read(next(Path(sys.argv[1]).rglob(file)))
    x = x if x.ndim == 1 else x.mean(1)
    if name.startswith(("gun_", "far_")):   # from 3 ms before the shot itself
        near = x[round((a - 0.03) * r) : round((a + 0.03) * r)]
        first = np.argmax(np.abs(near) > 0.3 * np.abs(near).max())
        a = a - 0.03 + first / r - 0.003
    x = x[round(a * r) : round(b * r)]
    x = sig.resample_poly(x, R, r) if r != R else x
    x = sig.sosfiltfilt(sig.butter(2, 30, "high", fs=R, output="sos"), x)
    k = min(2000, len(x) // 8)
    x[-k:] *= np.linspace(1, 0, k)
    x *= 0.8 / abs(x).max()
    sf.write(OUT / f"{name}.ogg", x, R, format="OGG", subtype="VORBIS")
