"""The guns, cut from recordings of real ones and, for the Thorn's, of flesh, bone, beasts and fire.

    python tools/audio/arsenal.py [names]

Nothing here is synthesized and no pitch slides. arsenal_cuts.py made the cuts in field/. A reload's clicks sit
where the hand is in scripts/firstperson/human.gd (OUT, LIP, SEAT of its length), so the lengths below are those of
"reload" in scripts/weapons.gd.
"""

import sys

import numpy as np
import soundfile as sf
from recordings import R, band, cut, shaped

OUT, LIP, SEAT, CATCH = 0.235, 0.57, 0.64, 0.80
DONE = set(sys.argv[1:])


def cue(name, dur, level, *layers, drive=0.0, fade=0.08):
    """Layers are (seconds, gain, clip). `drive` thickens it the way a close microphone overloads."""
    if DONE and name not in DONE:
        return
    x = np.zeros(round(dur * R))
    for at, gain, y in layers:
        i = round(at * R)
        y = y[: max(len(x) - i, 0)]
        x[i : i + len(y)] += gain * y
    x = band(x, 32, 0)
    x /= np.abs(x).max()
    if drive:
        x = np.tanh(x * drive) / np.tanh(drive)
    k = round(fade * R)
    x[-k:] *= np.linspace(1, 0, k) ** 1.5
    sf.write(f"assets/audio/effects/{name}.wav", x * level, R, subtype="PCM_16")


def shot(name, a=0.0, b=None, rate=1.0, low=0, high=0):
    """A cut that keeps its attack."""
    return cut(name, a, b, rate, low, high, 0.002)


def tail(x, d):
    """Dies away over `d` seconds after the attack: for guns that fire faster than their echo."""
    t = np.arange(len(x)) / R
    return x * np.exp(-np.maximum(t - 0.03, 0) / d)


# ---------------------------------------------------------------- human
for i, n in enumerate(("rifle", "rifle1", "rifle2", "rifle3")):
    cue(n, 0.62, 0.84, (0, 1.0, tail(shot(f"gun_ak_{i}"), 0.17)), (0, 0.45, tail(shot(f"gun_ak_{i}", rate=0.8, high=220), 0.12)), drive=1.5)
cue("rattler", 0.34, 0.70, (0, 1.0, tail(shot("gun_m45_1", rate=1.12, low=120), 0.07)), (0.012, 0.22, shot("clip_catch", 0.05, rate=1.3, low=1500)), drive=1.3)
cue("triad", 0.55, 0.78, (0, 1.0, tail(shot("gun_ar_0", rate=1.08, low=190), 0.11)), (0, 0.5, tail(shot("gun_ar_1", low=1400), 0.05)), drive=1.3)
cue("sidearm", 0.60, 0.78, (0, 1.0, tail(shot("gun_1911"), 0.16)), (0.045, 0.16, shot("mag_pistol", 1.17, 1.4, low=900)), drive=1.2)
cue("breacher", 1.05, 0.92, (0, 1.0, tail(shot("gun_nova"), 0.26)), (0, 0.7, tail(shot("gun_model12", 0, 0.28, 0.8, high=300), 0.20)), (0.14, 0.17, shot("pump", low=200)), drive=1.9)
cue("marksman", 1.75, 0.92, (0, 1.0, shot("gun_mosin")), (0, 0.5, tail(shot("gun_enfield", rate=0.85, high=350), 0.35)), (0.20, 0.10, shot("mag_rifle", 1.0, 1.5, low=400)), drive=1.5, fade=0.5)
cue("mauler", 0.40, 0.82, (0, 1.0, tail(shot("gun_marlin", rate=1.15), 0.075)), (0, 0.7, tail(shot("gun_enfield", rate=0.9, high=240), 0.08)), (0.02, 0.15, shot("metal_slam_01", rate=2.0, low=700)), drive=1.9)
cue(
    "railgun", 1.5, 0.92,
    (0, 1.0, tail(shot("gun_enfield"), 0.5)), (0, 0.55, tail(shot("metal_slam_01", rate=1.3, low=250), 0.35)),
    (0, 0.5, tail(shot("spark", 0.13, low=1200), 0.12)), (0.10, 0.22, shot("spark", 0.13, rate=0.8, low=1500)), (0, 0.8, tail(shot("burst_1", rate=0.75, high=200), 0.4)),
    drive=1.6, fade=0.5,
)
cue("rail_charge", 1.0, 0.42, *[(0.13 * i, 0.12 + 0.11 * i, shot("sparks", rate=0.9 + 0.02 * (i % 3), low=900)) for i in range(8)], fade=0.03)
cue("arc", 0.36, 0.62, (0, 1.0, tail(shot("spark", 0.13, low=500), 0.10)), (0, 0.55, tail(shot("sparks", rate=0.8, low=300, high=5000), 0.07)), (0, 0.5, tail(shot("burst_0", 0.055, rate=1.5, high=900), 0.05)), drive=1.4)
WASH = ((0, 0), (0.25, 1), (0.6, 0.9), (1, 0))
cue("flame", 0.62, 0.55, (0, 1.0, shaped(cut("ignition", 0.18, 0.80, low=90, high=5500), *WASH)), (0, 0.9, shaped(cut("fire", 0.4, 1.02, low=60, high=1800), *WASH)), (0, 0.5, shaped(cut("firework_hiss", 0.1, 0.72, low=200, high=3200), *WASH)))
cue(
    "shrike", 1.5, 0.92,
    (0, 1.0, tail(shot("burst_2", 0.055), 0.12)), (0, 0.8, tail(shot("gun_model12", 0, 0.28, 0.7, high=260), 0.2)),
    (0.03, 0.75, shaped(cut("firework_hiss", 0.0, 0.9, 0.62, 160, 6000), (0, 0), (0.05, 1), (0.4, 0.5), (1, 0))),
    (0.02, 0.45, shaped(cut("ignition", 0.15, 0.87, 0.6, 120, 4000), (0, 0), (0.08, 1), (0.5, 0.4), (1, 0))),
    drive=1.4, fade=0.5,
)


# ---------------------------------------------------------------- reloads
def reload(gun, dur, out, seat, last, level=0.5):
    cue(f"reload_{gun}", dur, level, (max(OUT * dur - 0.02, 0), *out), (LIP * dur, 0.35, seat[1]), (SEAT * dur - 0.03, *seat), (CATCH * dur, *last), fade=0.05)


def knock(name, a, b, rate=1.0, low=80):
    return cut(name, a, b, rate, low, 0, 0.004)


reload("sidearm", 1.3, (0.6, knock("mag_pistol", 0.08, 0.30)), (0.8, knock("mag_pistol", 0.58, 0.85)), (1.0, knock("mag_pistol", 1.02, 1.5)))
reload("rattler", 1.6, (0.7, knock("clicks", 2.17, 2.45)), (0.9, knock("clicks", 2.79, 3.1)), (0.8, knock("clicks", 3.27, 3.55, 1.1)))
reload("triad", 2.1, (0.6, knock("mag_light", 0.10, 0.40)), (0.9, knock("clip_in", 0.05, 0.26, 0.9)), (1.0, knock("mag_rifle", 1.19, 1.56, 1.1)))
reload("marksman", 2.6, (0.6, knock("mag_rifle", 0.24, 0.60, 0.9)), (0.9, knock("clip_in", 0.05, 0.26, 0.8)), (1.0, knock("mag_rifle", 1.02, 1.56, 0.92)))
reload("railgun", 2.8, (0.8, knock("clicks", 3.72, 4.1, 0.8)), (1.0, knock("clicks", 4.29, 4.7, 0.75)), (0.5, knock("sparks", 0.03, 0.22, 0.9, 700)))
reload("mauler", 4.2, (0.9, knock("metal_slam_01", 0.0, 0.5, 1.5, 200)), (1.0, knock("metal_slam_01", 0.0, 0.6, 1.2, 100)), (0.8, knock("mag_rifle", 1.19, 1.56, 0.8)))
reload("shrike", 3.2, (0.8, knock("pump", 0.03, 0.47, 0.7)), (1.0, knock("metal_slam_01", 0.0, 0.5, 1.35, 120)), (0.8, knock("pump", 0.18, 0.47, 0.8)))
# the shells come one at a time from the hand (human.gd plays shell_in), so only the pump is here
cue("reload_breacher", 2.4, 0.5, (0.86 * 2.4, 1.0, knock("pump", 0.0, 0.47)), fade=0.05)
cue("shell_in", 0.34, 0.42, (0, 1.0, knock("shell_in", 0.04, 0.40)), fade=0.05)

# ---------------------------------------------------------------- Thorn
cue("quill", 0.26, 0.60, (0, 1.0, tail(shot("slap_0", 0.075, rate=1.7, low=500), 0.05)), (0, 0.55, tail(shot("gore", 0.225, 0.45, 1.5, 900), 0.05)), (0, 0.5, tail(shot("wood_cracking_02", 0.0, 0.2, 1.8, 600), 0.04)), drive=1.3)
cue("quill_stick", 0.24, 0.55, (0, 1.0, tail(shot("slap_2", rate=1.5, low=150), 0.05)), (0, 0.6, tail(shot("clicks", 2.86, 3.05, 1.3, 1800), 0.05)))
cue(
    "quill_burst", 0.95, 0.88,
    (0, 1.0, tail(shot("burst_0", 0.055, rate=1.1), 0.16)), (0, 0.7, tail(shot("gore", 0.22, 1.1, 1.1, 300), 0.2)),
    *[(0.03 + 0.055 * i, 0.5 - 0.06 * i, tail(shot("gore_dry", 0.7 + 0.31 * i, 0.9 + 0.31 * i, 1.4, 700), 0.05)) for i in range(6)],
    drive=1.5, fade=0.3,
)
RISE = ((0, 0), (0.75, 1), (0.95, 0.8), (1, 0))
cue("quillcaster_ready", 0.48, 0.55, (0, 1.0, shaped(cut("wood_cracking_03", 0.0, 0.6, 1.4, 500), *RISE)), (0, 0.6, shaped(cut("gore_dry", 0.6, 1.1, 1.05, 600), *RISE)), fade=0.04)
cue(
    "maw", 0.75, 0.88,
    (0, 1.0, tail(shot("beast", 1.42, 2.2, 1.15, 90), 0.14)), (0, 0.9, tail(shot("slap_1", rate=0.85), 0.12)),
    (0, 0.8, tail(shot("wood_cracking_01", 0.0, 0.5, 1.2, 250), 0.10)), (0, 0.6, tail(shot("gun_model12", 0, 0.22, 0.8, high=320), 0.10)),
    drive=1.8, fade=0.25,
)
cue("maw_ready", 0.45, 0.55, (0, 1.0, shaped(cut("tiger_low", 1.0, 1.5, 1.1, 90), *RISE)), (0.05, 0.5, shaped(cut("gore", 1.05, 1.45, 1.0, 300), *RISE)), fade=0.04)
cue(
    "gall", 1.5, 0.92,
    (0, 1.0, tail(shot("burst_1", 0.005, rate=0.7), 0.35)), (0, 0.6, shaped(cut("ignition", 0.14, 0.87, 0.55, 80, 3000), (0, 0), (0.06, 1), (0.5, 0.5), (1, 0))),
    (0, 0.55, tail(shot("slap_2", rate=0.6), 0.15)), (0, 0.6, tail(shot("beast", 1.4, 2.6, 0.7, 40, 500), 0.4)),
    drive=1.5, fade=0.5,
)
SWELL = ((0, 0), (0.3, 0.25), (0.9, 1), (0.97, 0.9), (1, 0))
cue("gall_cannon_ready", 1.35, 0.60, (0, 1.0, shaped(cut("gator_deep", 0.6, 2.2, 1.18, 45, 900), *SWELL)), (0, 0.6, shaped(cut("fire", 0.4, 1.75, low=300), *SWELL)), (0, 0.4, shaped(cut("gore", 3.3, 4.6, 0.95, 150), *SWELL)), fade=0.05)
cue("repeater_ready", 0.6, 0.55, (0, 1.0, shaped(cut("gator_short", 0.6, 1.4, 1.33, 70, 2500), *RISE)), (0.1, 0.4, shaped(cut("gore_dry", 2.0, 2.5, 1.0, 500), *RISE)), fade=0.04)
