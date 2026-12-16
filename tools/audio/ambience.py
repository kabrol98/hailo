"""Wind, wildlife and machinery. Crossfade the last second over the first."""

import numpy as np
import pyloudnorm as loud
from render import R, clock, noise, pi, put, rng, vorbis

for k, n in enumerate(["jungle", "desert", "arctic", "city", "ship"]):
    t = clock(33)
    a = np.zeros((len(t), 2))
    for p in [-0.86, 0.86]:
        w = 1 + 0.36 * np.sin(t * 0.64 + p) + 0.28 * np.sin(t * 1.17 + p * 0.5)
        put(a, 0, noise(t, 60, [620, 410, 880, 330, 192][k]) * w, 1, p)
        put(a, 0, noise(t, 970, 3900) * w**2, [0.12, 0.18, 0.08, 0.05, 0.026][k], p)
        if k == 0:
            for at in rng.uniform(0, 32, 68):
                u = clock(0.23)
                put(
                    a,
                    at,
                    np.sin(2 * pi * (rng.uniform(2300, 3700) * u + 2100 * u * u))
                    * np.sin(pi * u / 0.23) ** 3,
                    1.32,
                    p,
                )
            for at in [3, 12, 26]:
                for j in range(3):
                    u = clock(0.32)
                    put(
                        a,
                        at + 0.31 * j,
                        np.sin(2 * pi * ((920 + 95 * j) * u + 700 * u * u))
                        * np.sin(pi * u / 0.32) ** 2,
                        0.77,
                        p,
                    )
        if k in (1, 2):
            ph = np.cumsum(2 * pi * (196 + 74 * k + 19 * np.sin(t * 0.92 + p)) / R)
            put(a, 0, np.sin(ph) * np.maximum(w - 1, 0) ** 2, 1.8, p)
        if k == 3:
            for at in [4, 17, 24]:
                u = clock(5)
                put(a, at, noise(u, 46, 106) * np.sin(pi * u / 5) ** 2, 1.55, p)
        if k == 4:
            put(
                a,
                0,
                np.sin(2 * pi * (73 + p * 0.17) * t) + 0.33 * np.sin(2 * pi * 146 * t),
                1.58,
                p,
            )
            for at in [2, 13, 22, 28]:
                u = clock(2)
                put(
                    a,
                    at,
                    noise(u, 520, 1660) * np.exp(-u * 2) * np.minimum(u * 10, 1),
                    1.45,
                    p,
                )
    w = np.linspace(0, 1, R)[:, None]
    a[:R] = w * a[:R] + (1 - w) * a[-R:]
    a = a[:-R]
    a *= 10 ** ((-33 - loud.Meter(R).integrated_loudness(a)) / 20)
    vorbis("ambience", n, a, 3)
