"""Render the Timber mono bank. Preserve the random state of the audition take."""

import numpy as np
import soundfile as sf
from render import R, OUT, clock, filt, noise, norm, pi, rng

rng.bit_generator.state = {
    "bit_generator": "PCG64",
    "state": {
        "state": 208897169312737921974383202375254565553,
        "inc": 123901615429419077324989873264014690465,
    },
    "has_uint32": 0,
    "uinteger": 0,
}
(OUT / "effects").mkdir(parents=True, exist_ok=True)


def sound(key):
    t = clock(
        dict(
            explosion=2, roar=1.26, reload=1.2, wave=1.7, pickup=1, shield_break=1
        ).get(key, 0.48)
    )

    def tone(f, d, bend=0, dt=0, grit=1):
        u = np.maximum(t - dt, 0)
        return np.tanh(
            grit * np.sin(2 * pi * (u * f + bend * 0.035 * (1 - np.exp(-u / 0.035))))
        ) * np.exp(-u / d)

    def air(l, h, d, dt=0):
        u = np.maximum(t - dt, 0)
        return noise(t, l, h) * np.exp(-u / d) * np.minimum(u * 1400, 1)

    r = 146.83 * rng.uniform(0.96, 1.04)
    if key in ("wave", "pickup", "kill"):
        x = t * 0
        for j, f in enumerate(
            [293.66, 440, 587.33] if key != "kill" else [440, 659.25]
        ):
            dt = j * dict(wave=0.175, pickup=0.084, kill=0.04)[key]
            d = dict(wave=0.42, pickup=0.19, kill=0.056)[key]
            x += tone(f, d, 4, dt) + 0.24 * tone(f * 2.01, d * 0.7, 0, dt)
        if key == "kill":
            x += air(500, 3100, 0.021)
    elif key == "rifle":
        x = (
            tone(0.52 * r, 0.069, 185, grit=2)
            + 0.65 * air(120, 1600, 0.049)
            + 0.38 * air(1900, 10500, 0.013)
            + 0.23 * air(65, 450, 0.14, 0.035)
        )
        x += 0.44 * air(900, 4800, 0.016, 0.065)
        # Keep the Canopy attack and its delayed mechanical sound.
        # Add a short, saturated bass note and a second harmonic for smaller speakers.
        x += 0.92 * tone(0.36 * r, 0.075, 75, 0.004, grit=2.8) + 0.45 * tone(
            0.79 * r, 0.055, 45, 0.008, grit=1.6
        )
    elif key in ("shield_break", "shield_hit"):
        big = key == "shield_break"
        x = tone(66 if big else r, 0.24 if big else 0.059, 245) + 0.26 * air(
            1400, 7300, 0.16 if big else 0.037
        )
        for j in range(16 if big else 3):
            x += 0.13 * tone(
                rng.uniform(750, 4200),
                0.11 if big else 0.046,
                140,
                rng.exponential(0.096 if big else 0.009),
            )
    elif key == "explosion":
        x = (
            tone(44, 0.37, 102, grit=2)
            + 0.83 * air(44, 170, 0.48)
            + 0.41 * air(170, 900, 0.28)
            + 0.24 * air(1600, 5400, 0.074)
        )
        for j in range(13):
            x += 0.14 * air(500, 4600, 0.042, rng.uniform(0.15, 1))
    elif key == "reload":
        x = t * 0
        for dt in [0, 0.08, 0.44, 0.49, 0.9]:
            x += (
                0.32 * air(600, 7600, 0.027, dt)
                + tone(r * 1.6, 0.032, 240, dt)
                + 0.18 * tone(r * 7.1, 0.043, 0, dt)
            )
    elif key == "hit":
        x = air(700, 5000, 0.022) + tone(r * 4, 0.022, 80)
    elif key == "melee":
        x = air(90, 740, 0.074) + tone(69, 0.115, 191, 0.027)
    elif key == "mortar":
        x = air(60, 280, 0.165) + tone(62, 0.17, 140)
    elif key == "enemy_bolt":
        x = (
            tone(r * 1.75, 0.11, 660)
            + 0.31 * air(320, 2800, 0.092)
            + 0.5 * tone(r, 0.13, 225)
        )
    else:
        raise ValueError(key)
    x[:60] *= np.linspace(0, 1, 60)
    x[-600:] *= np.linspace(1, 0, 600)
    return norm(x)


def save(n, x, g):
    if n.startswith("rifle") or n in ("explosion", "mortar", "enemy_bolt", "lancer_fire", "lancer_charge", "reload", "switch", "empty", "overheat"):
        return  # recorded: arsenal.py
    x = norm(filt(x, 35, "highpass")) * g
    x[:44] *= np.linspace(0, 1, 44)
    x[-440:] *= np.linspace(1, 0, 440)
    sf.write(OUT / "effects" / (n + ".wav"), x, R)


for n, g in dict(
    rifle=0.84,
    enemy_bolt=0.25,
    mortar=0.34,
    hit=0.43,
    kill=0.48,
    melee=0.48,
    shield_hit=0.47,
    shield_break=0.54,
    explosion=0.64,
    wave=0.24,
    pickup=0.32,
    reload=0.62,
).items():
    for i in range(4 if n == "rifle" else 1):
        save(n + str(i) if i else n, sound(n), g)


def extra(n, d, g):
    t = clock(d)

    def air(l, h, dec, at=0):
        u = np.maximum(t - at, 0)
        return noise(t, l, h) * np.exp(-u / dec) * np.minimum(u * 1100, 1)

    def hit(f, dec, bend=0, at=0):
        u = np.maximum(t - at, 0)
        return np.sin(
            2 * pi * (u * f + bend * 0.045 * (1 - np.exp(-u / 0.045)))
        ) * np.exp(-u / dec)

    if n == "plasma":
        x = (
            hit(109, 0.14, 530)
            + 0.65 * hit(173, 0.11, 863)
            + 0.65 * air(210, 2400, 0.06)
        )
    if n == "lancer_fire":
        x = hit(78, 0.15, 1100) + air(145, 2800, 0.082) + 0.4 * hit(319, 0.18, 1650)
    if n in ("lancer_charge", "shield_charge"):
        f = 162 if n == "lancer_charge" else 294
        u = t / d
        ph = 2 * pi * (f * t + f * t * u**2)
        x = (
            (np.sin(ph) + 0.35 * np.sin(1.5 * ph) + 0.24 * noise(t, 880, 2600))
            * u**0.6
            * (0.78 + 0.22 * np.sin(32 * t + 50 * t * t))
        )
        if n == "shield_charge":
            x = x * 0.4 + hit(440, 0.25, 7, 0.39) + hit(587, 0.24, 9, 0.62)
    if n == "hurt":
        x = air(65, 530, 0.11) + hit(56, 0.11, 123) + 0.4 * air(850, 2400, 0.033)
    if n == "beep":
        x = hit(659, 0.044) + 0.47 * hit(988, 0.052, 0, 0.061)
    if n == "empty":
        x = air(750, 4900, 0.013) + hit(387, 0.027, 52)
    if n == "switch":
        x = (
            air(190, 1900, 0.08)
            + air(450, 5500, 0.021, 0.145)
            + hit(177, 0.053, 125, 0.14)
        )
    if n == "throw":
        x = air(220, 1450, 0.15) * np.minimum(t * 9, 1) + 0.2 * air(2200, 6500, 0.025)
    if n == "bounce":
        x = hit(317, 0.042, 69) + 0.45 * hit(855, 0.051) + air(470, 4200, 0.023)
    if n == "overheat":
        x = air(500, 4900, 0.21) * np.minimum(t * 22, 1) + hit(82, 0.18, 550)
    if n.startswith("step"):
        i = ["jungle", "desert", "arctic", "city", "ship"].index(n.split("_")[1])
        x = (
            hit(59, 0.05, 72)
            + air(65, 320, 0.055)
            + 0.38 * air(700, 3700, 0.041, 0.019)
        )
        if i <= 2:
            for j in range(13):
                x += 0.24 * air(
                    780 + i * 630, 4700 + i * 900, 0.009, rng.uniform(0.008, 0.115)
                )
            if i == 2:
                x += 0.23 * hit(630, 0.047, 220, 0.055)
        else:
            x += hit(136 if i == 3 else 210, 0.074, 66, 0.016) + 0.3 * hit(
                612, 0.13, 0, 0.01
            )
    save(n, x, g)


for n, d, g in [
    ("plasma", 0.61, 0.72),
    ("lancer_fire", 0.83, 0.57),
    ("lancer_charge", 1.35, 0.42),
    ("shield_charge", 1.03, 0.35),
    ("hurt", 0.43, 0.54),
    ("beep", 0.21, 0.33),
    ("empty", 0.13, 0.49),
    ("switch", 0.33, 0.39),
    ("throw", 0.5, 0.46),
    ("bounce", 0.27, 0.51),
    ("overheat", 0.83, 0.53),
]:
    extra(n, d, g)
for n in ["jungle", "desert", "arctic", "city", "ship"]:
    for j in range(2):
        extra("step_" + n + "_" + str(j), 0.36, 0.44)
