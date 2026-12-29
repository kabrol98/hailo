"""What the Thorn sound like, cut from real animals and slowed to their size.

    python tools/audio/creatures.py

One animal each, so that you know what is out there before you see it: a fox for
the Stalker, a tiger for the Trooper, a bison for the Bulwark, an eagle for
the Lancer, an elk for the Howler, a raven for the Sentry. Score a
change with a sound tagger, not only by ear: these replaced oscillators that one
heard as "Boing".
"""

from bosses import CRY, STONE, SWELL, cue
from recordings import cut, shaped

BARK = ((0, 0), (0.04, 1), (0.6, 0.8), (1, 0))


def voice(name, a, b, rate, keys=CRY, gain=1.0, at=0.0, low=60, high=0):
    return (at, gain, shaped(cut(name, a, b, rate, low, high, 0.02), *keys))


def step(at, weight, rate=0.8, high=2600):
    """A clawed foot: weight, and the ground giving under it."""
    return [
        (at, weight, cut("bfh1_hit_02", 0, 0.3, rate, 45, 1100)),
        (at, 0.45 * weight, shaped(cut("cave_in", 0.3 + at, 0.55 + at, rate, 200, high), (0, 0.4), (0.15, 1), (1, 0))),
    ]


# ------------------------------------------------------------------ Stalker
FOX = dict(low=180)
cue("thorn/stalker_alert", 0.65, 0.48, voice("fox", 0.2, 0.75, 0.8, BARK, **FOX), voice("tiger_roars", 11.9, 12.5, 1.1, CRY, 0.5))
cue("thorn/stalker_ready", 0.38, 0.55, voice("tiger_roars", 3.6, 4.0, 1.15, CRY, 1.0, low=120), voice("fox", 3.8, 4.1, 0.85, BARK, 0.5, **FOX))
cue("thorn/stalker_pain", 0.36, 0.46, voice("tiger_roars", 3.6, 4.0, 1.3, BARK, low=140), voice("fox", 7.2, 7.5, 0.8, BARK, 0.35, **FOX))
cue("thorn/stalker_idle", 1.1, 0.30, voice("tiger_low", 8.6, 9.7, 1.0, SWELL, low=90, high=3500))
cue("thorn/stalker_move", 0.36, 0.5, *step(0, 1.0, 1.1, 4200), *step(0.11, 0.6, 1.2, 4200))
cue("effects/die_stalker", 0.7, 0.36, voice("fox", 0.2, 0.75, 0.62, CRY, **FOX), voice("tiger_roars", 11.9, 12.4, 0.8, CRY, 0.6))
# ------------------------------------------------------------------ Trooper
cue("thorn/trooper_alert", 0.85, 0.48, voice("tiger_roars", 6.0, 6.9, 1.05, CRY, low=60), voice("bison_far", 3.7, 4.6, 1.1, CRY, 0.5))
cue("thorn/trooper_ready", 0.38, 0.55, voice("tiger_roars", 11.9, 12.3, 1.0, BARK, low=80))
cue("thorn/trooper_pain", 0.45, 0.46, voice("tiger_roars", 3.6, 4.05, 0.95, BARK, low=80))
cue("thorn/trooper_idle", 1.4, 0.30, voice("tiger_low", 15.6, 17.0, 1.0, SWELL, low=60, high=2600))
cue("thorn/trooper_move", 0.4, 0.54, *step(0, 1.0), *step(0.14, 0.5, 0.9))
cue("thorn/trooper_action", 0.42, 0.44, (0, 1.0, cut("wood_hit_08", 0, 0.4, 1.1, 120, 5000)), (0.07, 0.6, cut("wood_cracking_01", 0, 0.3, 1.2, 200, 5000)))
cue("effects/enemy_die", 0.8, 0.36, voice("tiger_roars", 3.6, 4.25, 0.8, CRY, low=60), voice("bison_far", 3.7, 4.5, 1.0, CRY, 0.6))
# ------------------------------------------------------------------ Bulwark
cue("thorn/bulwark_alert", 1.4, 0.52, voice("bison", 1.6, 2.75, 0.8, CRY, low=40), voice("tiger_low", 14.3, 15.2, 0.7, CRY, 0.6, low=36, high=900))
cue("thorn/bulwark_ready", 0.6, 0.55, voice("bison", 5.55, 6.15, 0.95, BARK, low=40), voice("tiger_roars", 3.6, 4.0, 0.7, BARK, 0.5, low=50, high=1800))
cue("thorn/bulwark_pain", 0.7, 0.48, voice("bison_far", 3.7, 4.55, 1.1, CRY, low=45), voice("wood_cracking_02", 0, 0.4, 0.8, STONE, 0.4))
cue("thorn/bulwark_idle", 1.9, 0.34, voice("bison_far", 0.25, 1.35, 0.62, SWELL, low=36, high=1800))
cue("thorn/bulwark_move", 0.72, 0.58, *step(0, 1.0, 0.5, 1500), (0, 0.8, cut("bfh1_hit_07", 0, 0.5, 0.6, 34, 900)))
cue("thorn/bulwark_action", 0.75, 0.5, (0, 1.0, cut("wood_slam_03", 0, 0.6, 0.7, 45, 2600)), (0.26, 0.7, cut("bfh1_hit_06", 0, 0.4, 0.7, 45, 1800)))
cue("effects/die_bulwark", 1.3, 0.42, voice("bison", 1.6, 2.75, 0.6, CRY, low=34), (0.75, 0.9, cut("bfh1_hit_07", 0, 0.6, 0.5, 30, 1200)))
# ------------------------------------------------------------------ Lancer
cue("thorn/lancer_alert", 0.75, 0.48, voice("eagle", 0.7, 1.4, 1.0, CRY, low=200), voice("tiger_roars", 11.9, 12.6, 1.2, CRY, 0.5, low=200))
cue("thorn/lancer_ready", 0.45, 0.55, voice("eagle", 1.5, 1.95, 1.0, BARK, low=200), voice("gator_short", 0.5, 0.95, 1.2, BARK, 0.4))
cue("thorn/lancer_pain", 0.42, 0.46, voice("eagle", 1.5, 1.9, 1.05, BARK, low=200), voice("tiger_roars", 3.6, 3.95, 1.2, BARK, 0.6, low=150))
cue("thorn/lancer_idle", 1.1, 0.30, voice("tiger_low", 9.6, 10.7, 1.2, SWELL, low=110, high=3600), voice("creak", 2.0, 3.0, 0.9, SWELL, 0.4, low=120, high=2600))
cue("thorn/lancer_move", 0.4, 0.44, *step(0, 1.0, 1.0, 3600), (0.02, 0.5, cut("creak", 1.0, 1.35, 1.0, 150, 3600)))
cue("thorn/lancer_action", 0.75, 0.40, (0, 1.0, shaped(cut("creak", 2.4, 3.2, 1.0, 140, 3600), *SWELL)), (0.05, 0.4, cut("wood_cracking_03", 0, 0.3, 0.7, 150, 2600)))
cue("effects/die_lancer", 0.9, 0.36, voice("eagle", 1.5, 2.1, 0.8, CRY, 0.8, low=150), voice("tiger_roars", 11.9, 12.5, 0.75, CRY, 0.9))
# ------------------------------------------------------------------ Howler
cue("thorn/howler_alert", 1.2, 0.48, voice("elk_2", 0.2, 1.1, 0.75, CRY, low=110, high=3600), voice("tiger_roars", 13.0, 14.1, 0.95, CRY, 0.9, low=60))
cue("thorn/howler_ready", 0.45, 0.55, voice("tiger_roars", 6.0, 6.5, 1.15, BARK, low=90), voice("bison", 5.55, 6.0, 1.2, BARK, 0.6))
cue("thorn/howler_pain", 0.45, 0.46, voice("elk_calf", 0.2, 0.75, 0.9, BARK, low=140), voice("tiger_roars", 3.6, 4.0, 1.0, BARK, 0.5))
cue("thorn/howler_idle", 1.4, 0.32, voice("gator_deep", 2.6, 4.0, 1.0, SWELL, low=50, high=2000))
cue("thorn/howler_move", 0.4, 0.52, *step(0, 1.0, 0.9), *step(0.16, 0.5, 0.9))
cue("thorn/howler_action", 0.75, 0.46, voice("tiger_roars", 13.2, 14.0, 1.0, SWELL, low=70), voice("gator_short", 0.5, 1.3, 1.1, CRY, 0.7, low=60))
cue("effects/howl", 2.2, 0.42, voice("elk_2", 0.1, 1.9, 0.82, ((0, 0), (0.15, 0.8), (0.6, 1), (1, 0)), low=100, high=5000), voice("tiger_roars", 12.4, 14.1, 0.8, SWELL, 0.8, low=50))
cue("effects/die_howler", 0.95, 0.36, voice("elk_2", 0.3, 0.9, 0.7, CRY, 0.7, low=100), voice("tiger_roars", 3.6, 4.3, 0.75, CRY, low=50))
# ------------------------------------------------------------------ Sentry
cue("thorn/sentry_alert", 0.9, 0.48, voice("raven", 0.15, 0.45, 0.45, CRY, low=90), voice("gator_short", 0.5, 1.3, 1.0, SWELL, 0.6, low=50))
cue("thorn/sentry_ready", 0.42, 0.55, voice("raven", 2.55, 2.85, 0.75, BARK, low=120))
cue("thorn/sentry_pain", 0.5, 0.46, voice("raven", 3.65, 3.95, 0.6, BARK, low=100))
cue("thorn/sentry_idle", 1.6, 0.32, voice("gator_deep", 1.0, 2.4, 0.9, SWELL, low=45, high=1600))
cue("thorn/sentry_move", 0.72, 0.5, (0, 1.0, shaped(cut("creak", 0.6, 1.2, 0.9, 80, 2600), *SWELL)), *step(0.2, 0.7, 0.7, 1800))
cue("thorn/sentry_action", 0.75, 0.42, (0, 1.0, cut("wood_cracking_04", 0, 0.5, 0.9, 120, 4200)), (0.12, 0.7, cut("bfh1_hit_06", 0, 0.4, 0.9, 60, 2400)))
cue("effects/die_sentry", 0.9, 0.36, voice("tiger_roars", 11.9, 12.5, 0.66, CRY, low=50), voice("raven", 3.65, 3.95, 0.6, BARK, 0.6), (0.2, 0.6, cut("wood_cracking_02", 0, 0.6, 0.7, 80, 3200)))
# ------------------------------------------------------------------ all of them
cue("effects/roar", 1.5, 0.40, voice("tiger_roars", 6.0, 7.3, 0.85, CRY, low=50), voice("bison", 1.6, 2.7, 0.8, CRY, 0.6, low=40))
cue("thorn/ground", 0.5, 0.4, (0, 1.0, cut("bfh1_hit_07", 0, 0.4, 0.8, 40, 1800)), (0, 0.4, shaped(cut("cave_in", 0, 0.45, 1.0, 200, 3600), *STONE)))
cue("thorn/latch", 0.45, 0.4, (0, 1.0, cut("wood_cracking_01", 0, 0.35, 1.0, 120, 4200)), (0.1, 0.5, cut("wood_hit_09", 0, 0.3, 0.8, 60, 1600)))
cue("thorn/shell_fall", 0.75, 0.44, (0, 1.0, cut("wood_slam_03", 0, 0.6, 0.8, 50, 2800)), (0.14, 0.6, cut("bfh1_hit_02", 0, 0.4, 0.7, 50, 2200)))
