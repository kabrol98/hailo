"""What the bosses sound like in the fight, cut from recordings like their scenes.

    python tools/audio/bosses.py

The game plays the big cry at
0.35 to 0.8 of its speed, so it is cut near the speed it was recorded at.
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
STONE = ((0, 1), (0.5, 0.7), (1, 0))


def low(a, dur, rate=0.5, gain=1.0, high=900, at=0.0):
    return (at, gain, shaped(cut("tiger_low", a, a + dur * rate, rate, 34, high, 0.1), *SWELL))


if __name__ == "__main__":
    # The Brood Mother: as in her waking.
    cue("effects/brood_mother", 1.6, 0.8, *cry(13.2, 1.6))
    cue("thorn/brood_mother_pain", 0.75, 0.46, *cry(3.6, 0.75))
    cue("thorn/brood_mother_idle", 1.65, 0.34, (0, 1.0, shaped(cut("beast", 1.3, 2.6, 0.8, 45, 0, 0.15), *SWELL)))
    cue(
        "thorn/brood_mother_move", 0.72, 0.56,
        (0, 1.0, cut("bfh1_hit_07", rate=0.6, high=1800)),
        (0.01, 0.6, cut("wood_hit_09", rate=0.45, high=700)),
        (0.14, 0.5, cut("bfh1_hit_06", rate=0.6, high=1500)),
    )
    # The Lancer Spire: a tower. Stone grinding on stone, and something under it.
    cue(
        "effects/lancer_spire", 1.5, 0.8,
        (0, 1.0, shaped(cut("cave_in", 0.2, 1.7, 1.0, 60, 4200), *CRY)),
        (0, 0.9, shaped(cut("tiger_low", 14.3, 15.6, 0.85, 40, 1600), *CRY)),
        (0.05, 0.5, shaped(cut("creak", 0.6, 1.9, 0.9, 80, 3000), *SWELL)),
    )
    cue("thorn/lancer_spire_pain", 0.7, 0.5, (0, 1.0, cut("ice_2", rate=0.5, high=1900)), (0.03, 1.1, shaped(cut("cave_in", 0, 0.65, 1.0, 120, 3800), *STONE)))
    cue("thorn/lancer_spire_idle", 1.9, 0.34, (0, 1.0, shaped(cut("creak", 2.0, 3.0, 0.5, 50, 1600), *SWELL)), low(8.6, 1.9, 0.5, 0.6))
    cue("thorn/lancer_spire_move", 0.7, 0.5, (0, 1.0, shaped(cut("cave_in", 1.0, 1.7, 0.9, 100, 2600), *STONE)), (0, 0.5, cut("wood_hit_09", rate=0.5, high=900)))
    # Rime: the same animal as the Bulwark grown huge, in a coat of ice.
    cue(
        "effects/rime", 1.7, 0.8,
        *[(t, g, shaped(y, (0, 0), (0.08, 1), (0.7, 0.8), (1, 0))) for t, g, y in (
            (0, 1.0, cut("tiger_roars", 6.0, 7.2, 0.72, 50, 3600)),
            (0, 0.7, cut("tiger_low", 15.6, 16.8, 0.72, 34, 700)))],
        (0.0, 0.35, cut("ice_1", rate=0.7, high=5000)), (0.5, 0.25, cut("ice_3", rate=0.7, high=5000)),
    )
    cue("thorn/rime_pain", 0.8, 0.5, (0, 1.0, cut("ice_4", rate=0.7, high=5200)), (0.04, 0.8, shaped(cut("tiger_roars", 11.9, 12.4, 0.68, 60, 2600), *CRY)))
    cue("thorn/rime_idle", 2.0, 0.34, low(9.1, 2.0, 0.55, 1.0, 1200), (0.9, 0.2, cut("ice_2", rate=0.5, high=2600)))
    cue("thorn/rime_move", 0.75, 0.56, (0, 1.0, cut("bfh1_hit_07", rate=0.5, high=1500)), (0.03, 0.5, cut("ice_3", rate=0.8, high=4200)), (0.1, 0.4, shaped(cut("cave_in", 0, 0.6, 1.0, 200, 3000), *STONE)))
    # The Spine: a root the height of a tower, and it is under strain.
    cue(
        "effects/spine", 1.7, 0.8,
        (0, 1.0, shaped(cut("creak", 1.0, 2.5, 0.9, 60, 3400), *CRY)),
        (0, 0.8, shaped(cut("tiger_low", 14.0, 15.4, 0.8, 36, 1100), *CRY)),
        *[(0.1 + 0.23 * i, 0.4, cut(f"wood_cracking_0{1 + i % 4}", rate=0.6, high=3200)) for i in range(5)],
    )
    cue("thorn/spine_pain", 0.8, 0.5, (0, 1.0, cut("wood_cracking_02", rate=0.55, high=3400)), (0.02, 0.8, cut("wood_hit_08", rate=0.5, high=1600)), (0.1, 0.6, shaped(cut("creak", 0.6, 1.2, 0.9, 80, 2600), *CRY)))
    cue("thorn/spine_idle", 2.0, 0.34, (0, 1.0, shaped(cut("creak", 3.0, 4.1, 0.55, 50, 1500), *SWELL)), low(8.6, 2.0, 0.5, 0.5))
    cue("thorn/spine_move", 0.9, 0.5, (0, 0.8, shaped(cut("creak", 0.6, 1.2, 0.7, 60, 2200), *SWELL)), (0.1, 0.7, cut("wood_cracking_03", rate=0.42, high=1500)), (0.1, 0.5, cut("wood_hit_09", rate=0.5, high=800)))
    # The Colossus: the voice of its scene, a tiger and a bellow slowed until they are neither.
    cue(
        "effects/colossus", 2.0, 0.8,
        (0, 1.0, shaped(cut("tiger_roars", 6.0, 7.4, 0.7, 45, 3200), (0, 0), (0.12, 0.8), (0.75, 1), (1, 0))),
        (0, 0.8, shaped(cut("tiger_low", 14.0, 15.2, 0.6, 30, 900), *CRY)),
        (0, 0.4, shaped(cut("quake", 0, 2.0, 1.0, 26, 420), *STONE)),
    )
    cue("thorn/colossus_pain", 1.0, 0.52, (0, 1.0, shaped(cut("tiger_roars", 3.6, 4.2, 0.6, 45, 2600), *CRY)), (0, 0.5, shaped(cut("metal_slam_01", rate=0.5, high=1800), (0, 1), (1, 0))))
    cue("thorn/colossus_idle", 2.4, 0.36, low(8.6, 2.4, 0.6, 1.0, 1500), (0.2, 0.5, shaped(cut("creak", 1.0, 2.0, 0.5, 40, 1200), *SWELL)))
    cue(
        "thorn/colossus_move", 1.1, 0.62,
        (0, 1.0, cut("bfh1_hit_07", rate=0.42, high=1300)), (0, 0.8, shaped(cut("quake", 0, 1.0, 0.9, 28, 500), *STONE)),
        (0.05, 0.4, shaped(cut("cave_in", 0, 1.0, 0.9, 150, 3200), *STONE)),
    )
    # What the small ones shriek, and the big ones at half the speed.
    cue("effects/screech", 0.55, 0.62, (0, 1.0, shaped(cut("tiger_roars", 11.9, 12.75, 1.55, 260, 7000), (0, 0), (0.06, 1), (0.6, 0.8), (1, 0))), (0, 0.35, shaped(cut("tiger_roars", 6.0, 6.9, 1.7, 700, 9000), *CRY)))
