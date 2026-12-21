"""Howler. A running alarm with a resonator suspended below the hyoid."""

from math import cos, pi, sin, tau

import numpy as np
from forms import Finish as F
from mathutils import Vector as V

import limbs
from tissue import SIDES, UP, chain, mirrored, palisade


def build(m):
    m.bone("Pelvis", (-0.085, 0, 0.823), (-0.005, 0, 0.948))
    m.bone("Thorax", (-0.005, 0, 0.948), (0.147, 0, 1.12), "Pelvis")
    m.bone("Neck", (0.147, 0, 1.12), (0.374, 0, 1.362), "Thorax")
    m.hinge("Skull", (0.374, 0, 1.362), "Neck")
    m.hinge("Jaw", (0.416, 0, 1.336), "Skull")

    def throat(x, y, z):
        return -0.0038 * np.sin((z + x * 0.77) * 189 + y * 39) * np.exp(-(((x - 0.306) / 0.148) ** 2))

    with m.flesh(
        "Air column",
        chain(m, ["Pelvis", "Thorax", "Neck", "Skull"], [0.114, 0.124, 0.093]),
        8400,
        0.0043,
        relief=throat,
    ):
        m.oval("Hips", (-0.093, 0, 0.802), (0.218, 0.16, 0.186), tilt=-0.61, n=20)
        m.tube(
            "Spine",
            [
                (-0.128, 0, 0.779, 0.135),
                (-0.036, 0, 0.894, 0.157, 0.146),
                (0.008, 0, 0.983, 0.128, 0.133),
                (0.094, 0, 1.061, 0.2, 0.174),
                (0.207, 0, 1.119, 0.154, 0.154),
                (0.245, 0, 1.165, 0.067, 0.086),
            ],
            n=22,
        )
        m.tube(
            "Nape",
            [
                (0.139, 0, 1.076, 0.153),
                (0.235, 0, 1.217, 0.097, 0.113),
                (0.288, 0, 1.299, 0.077, 0.086),
                (0.42, 0, 1.381, 0.105, 0.112),
                (0.53, 0, 1.402, 0.062),
            ],
            n=20,
            steps=4,
        )
        for s, _ in SIDES:
            m.tube(
                "Sinew",
                mirrored(
                    [
                        (0.083, 0.134, 1.049, 0.052),
                        (0.211, 0.094, 1.16, 0.031),
                        (0.291, 0.065, 1.277, 0.036),
                        (0.402, 0.057, 1.396, 0.047),
                    ],
                    s,
                ),
            )
            m.tube(
                "Scapula",
                mirrored(
                    [
                        (-0.043, 0.084, 0.979, 0.061),
                        (0.089, 0.179, 1.127, 0.071),
                        (0.188, 0.177, 1.113, 0.032),
                    ],
                    s,
                ),
            )
            for i in range(3):
                m.oval(
                    "Ribs",
                    (0.014 + i * 0.042, 0.102 * s, 0.902 + 0.048 * i),
                    (0.074, 0.061, 0.043),
                    tilt=-0.62,
                )
    for s, side in SIDES:
        b = m.hinge("Breath" + side, (0.096, 0.131 * s, 1.022), "Thorax")
        for j in range(3):
            z = 0.871 + 0.075 * j
            m.blade(
                "Rib",
                mirrored(
                    [
                        (0.109 + j * 0.036, 0.051, z - 0.032, 0.026, 0.007),
                        (0.032 + j * 0.037, 0.135 + j * 0.017, z, 0.068, 0.019),
                        (-0.062 + j * 0.045, 0.144 + j * 0.018, z + 0.098, 0.071, 0.022),
                        (-0.202 + j * 0.036, 0.172, z + 0.19, 0.002, 0.001),
                    ],
                    s,
                ),
                (0.22, s, 0.25),
                b,
                thickness=0.017,
                n=11,
            )
        q = m.bone("Arm" + side, (0.141, s * 0.193, 1.123), (-0.029, s * 0.245, 0.962), "Thorax")
        r = m.bone("Forearm" + side, (-0.029, s * 0.245, 0.962), (0.178, s * 0.213, 0.88), q)
        with m.flesh("Wing" + side, chain(m, [q, r], [0.067]), 1650, 0.0041):
            m.oval("Shoulder", (0.121, s * 0.187, 1.089), (0.093, 0.081, 0.091), n=16)
            m.tube(
                "Arm",
                mirrored(
                    [
                        (0.123, 0.196, 1.112, 0.067),
                        (0.018, 0.246, 1.005, 0.048),
                        (-0.038, 0.237, 0.955, 0.033),
                    ],
                    s,
                ),
            )
            m.tube(
                "Hand",
                mirrored(
                    [
                        (-0.031, 0.24, 0.959, 0.039),
                        (0.068, 0.237, 0.913, 0.048),
                        (0.186, 0.222, 0.878, 0.031),
                        (0.221, 0.207, 0.848, 0.026),
                    ],
                    s,
                ),
            )
        for j in range(3):
            m.tine(
                "Claw",
                mirrored(
                    [
                        (0.18, 0.199 + 0.019 * j, 0.882, 0.013),
                        (0.245, 0.19 + 0.02 * j, 0.835, 0.014),
                        (0.25, 0.193 + 0.021 * j, 0.784, 0.009),
                        (0.207, 0.199 + 0.019 * j, 0.751 + 0.011 * j, 0.001),
                    ],
                    s,
                ),
                r,
                F.NAIL,
            )
        for j in range(4):
            m.blade(
                "Primary",
                mirrored(
                    [
                        (0.192, 0.154, 1.152 - 0.027 * j, 0.022, 0.006),
                        (0.134, 0.239, 1.167 - 0.043 * j, 0.063, 0.019),
                        (-0.012, 0.27, 1.179 - 0.057 * j, 0.077, 0.026),
                        (-0.194, 0.318, 1.222 - 0.085 * j, 0.045, 0.014),
                        (-0.429 + 0.046 * j, 0.412, 1.269 - 0.11 * j, 0.001, 0.001),
                    ],
                    s,
                ),
                (0.12, s, 0.65),
                q,
                thickness=0.016,
                n=11,
                steps=3,
            )
        m.tube(
            "Vein",
            mirrored(
                [(0.112, 0.244, 1.151, 0.004), (0.032, 0.298, 1.17, 0.008), (-0.201, 0.353, 1.226, 0.002)], s
            ),
            q,
            F.LUMEN,
            n=9,
        )
    limbs.legs(m)
    tail(m)
    larynx(m)
    mask(m)


def tail(m):
    rows = [
        (-0.11, 0, 0.83, 0.116, 0.134),
        (-0.286, 0, 0.818, 0.103, 0.104),
        (-0.474, 0, 0.851, 0.068, 0.078),
        (-0.661, 0, 0.916, 0.051, 0.052),
        (-0.857, 0, 0.929, 0.027, 0.031),
        (-1.021, 0, 0.877, 0.013, 0.016),
        (-1.192, 0, 0.789, 0.002, 0.002),
    ]
    names = []
    for j in range(6):
        b = m.bone(f"Tail{j}", rows[j][:3], rows[j + 1][:3], names[-1] if j else "Pelvis")
        names.append(b)
        x, y, z, w, h = rows[j]
        m.blade(
            "Tail scute",
            [
                (x + 0.045, 0, z + h * 0.64, w * 0.77, h * 0.24),
                (x, 0, z + h * 0.91, w * 1.29, h * 0.36),
                (x - 0.089, 0, z + h * 1.57, w * 0.72, h * 0.19),
                (x - 0.17, 0, z + h * 1.91, 0.002, 0.001),
            ],
            UP,
            b,
            n=9,
            thickness=0.018,
        )
    o = m.tube("Tail", rows, names[0], n=18, steps=5, relief=lambda t, a: 1 + 0.041 * cos(83 * t))
    m.parts[o] = (
        chain(m, names, [0.081] * 5)(np.array([v.co[:] for v in o.data.vertices])),
        F.HIDE,
        m.parts[o][2],
    )
    for s in (-1, 1):
        for i in range(3):
            x = rows[i + 2][0]
            z = rows[i + 2][2]
            m.blade(
                "Steering fin",
                mirrored(
                    [
                        (x, 0.022, z, 0.023, 0.006),
                        (x - 0.067, 0.083, z + 0.051, 0.051, 0.02),
                        (x - 0.206, 0.143, z + 0.064, 0.034, 0.01),
                        (x - 0.411, 0.179, z + 0.048, 0.003, 0.001),
                    ],
                    s,
                ),
                UP,
                names[i + 2],
                F.IVORY if i == 2 else F.SHELL,
                n=9,
                thickness=0.013,
            )


def larynx(m):
    # Paired rings and veins all inflate about the same cavity.
    center = V((0.378, 0, 1.132))
    joint = m.hinge("Gular", center, "Neck", UP)
    m.tube(
        "Windpipe",
        [(0.296, 0, 1.18, 0.082), (0.405, 0, 1.242, 0.063), (0.467, 0, 1.336, 0.083)],
        "Neck",
        F.LIP,
        n=18,
    )
    m.tube(
        "Resonator",
        [
            (0.371, 0, 0.984, 0.042, 0.041),
            (0.391, 0, 1.059, 0.119, 0.112),
            (0.38, 0, 1.139, 0.124, 0.122),
            (0.356, 0, 1.212, 0.092, 0.104),
            (0.354, 0, 1.273, 0.042, 0.037),
        ],
        joint,
        F.AMBER,
        n=32,
        steps=6,
        relief=lambda t, a: 1 + 0.057 * cos(10 * a + 3.6 * t) * (1 - t * 0.43),
    )
    for i in range(10):
        a = tau * i / 10
        pts = []
        for j in range(11):
            t = j / 10
            angle = a + 0.36 * t + 0.32 * sin(t * pi)
            radial = sin(pi * t) * 0.132
            v = V((cos(angle) * radial, sin(angle) * radial, -0.157 * cos(pi * t)))
            pts.append((*(center + v), 0.007 + 0.004 * cos(t * tau)))
        m.tube("Reed", pts, joint, F.RIDGE, n=8, steps=2, guide=(cos(a), sin(a), 0))
        for j in range(3):
            u = 3 + j * 2
            b = V((-sin(angle), cos(angle), 0.23))
            p = V(pts[u][:3])
            m.tube(
                "Branch",
                [
                    (*p, 0.006),
                    (*(p + b * 0.018 + UP * 0.012), 0.004),
                    (*(V(pts[u + 1][:3]) + b * 0.032), 0.001),
                ],
                joint,
                F.HIDE,
                n=6,
            )
        if i % 2:
            m.tine(
                "Tether",
                [pts[2], pts[5], (0.362 + 0.048 * cos(a), 0.089 * sin(a), 1.276, 0.014)],
                joint,
                F.IVORY,
                n=9,
            )
    for i in range(2):
        m.ring("Valve", center - UP * (0.128 + i * 0.012), UP, 0.078 - i * 0.018, 0.017, joint, F.BRASS, n=18)
    for s, _ in SIDES:
        m.tube(
            "Laryngeal cord",
            mirrored(
                [(0.251, 0.04, 1.114, 0.021), (0.33, 0.092, 1.211, 0.029), (0.437, 0.061, 1.315, 0.017)], s
            ),
            "Neck",
            F.GUM,
            n=10,
        )


def mask(m):
    with m.flesh("Chorus", "Skull", 4420, 0.003):
        m.oval("Crown", (0.425, 0, 1.402), (0.132, 0.128, 0.125), n=22)
        m.tube(
            "Snout",
            [
                (0.418, 0, 1.392, 0.102, 0.08),
                (0.522, 0, 1.379, 0.091, 0.059),
                (0.632, 0, 1.362, 0.06, 0.047),
                (0.678, 0, 1.353, 0.033, 0.037),
            ],
            n=16,
        )
    m.tube(
        "Jaw",
        [
            (0.4, 0, 1.34, 0.082, 0.047),
            (0.492, 0, 1.306, 0.086, 0.041),
            (0.605, 0, 1.286, 0.051, 0.023),
            (0.701, 0, 1.305, 0.018, 0.009),
        ],
        "Jaw",
        F.HIDE,
        n=18,
        steps=4,
    )
    m.oval("Palate", (0.493, 0, 1.333), (0.084, 0.071, 0.038), "Skull", F.THROAT)
    m.blade(
        "Bill",
        [
            (0.686, 0, 1.306, 0.001, 0.002),
            (0.68, 0, 1.376, 0.052, 0.019),
            (0.55, 0, 1.416, 0.079, 0.027),
            (0.445, 0, 1.478, 0.12, 0.053),
            (0.284, 0, 1.508, 0.02, 0.006),
        ],
        (0.54, 0, 0.74),
        "Skull",
        F.IVORY,
        n=15,
    )
    for s, side in SIDES:
        for j, (x, y, z, r) in enumerate(
            [(0.524, 0.083, 1.415, 0.031), (0.467, 0.12, 1.429, 0.018), (0.421, 0.131, 1.437, 0.012)]
        ):
            m.eye_set(str(j) + side, (x, s * y, z), (0.96, s * (0.84 + j * 0.51), 0.09), r, "Skull", j == 0)
        m.blade(
            "Brow",
            mirrored(
                [
                    (0.588, 0.05, 1.407, 0.009, 0.008),
                    (0.515, 0.101, 1.452, 0.038, 0.018),
                    (0.381, 0.142, 1.471, 0.052, 0.033),
                    (0.19, 0.148, 1.569, 0.002, 0.003),
                ],
                s,
            ),
            (0.53, s, 0.57),
            "Skull",
            thickness=0.017,
        )
        m.tine(
            "Chin barb",
            mirrored(
                [(0.469, 0.067, 1.329, 0.027), (0.505, 0.08, 1.293, 0.024), (0.586, 0.093, 1.225, 0.004)], s
            ),
            "Jaw",
        )
        m.tube(
            "Lip",
            mirrored(
                [
                    (0.466, 0.076, 1.377, 0.019),
                    (0.511, 0.091, 1.357, 0.013),
                    (0.612, 0.061, 1.329, 0.011),
                    (0.665, 0.033, 1.328, 0.006),
                ],
                s,
            ),
            "Skull",
            F.LIP,
            n=10,
            steps=4,
        )
        palisade(
            m,
            "Canine",
            "Skull",
            lambda t: (0.483 + 0.188 * t, s * 0.085 * (1 - 0.61 * t), 1.344 - 0.021 * t),
            lambda t: (0.502 + 0.173 * t, s * 0.081 * (1 - 0.6 * t), 1.309 - 0.031 * t + 0.009 * sin(22 * t)),
            0.007,
            10,
        )
        for i in range(5):
            owner = "Skull" if i < 3 else "Neck"
            x = 0.434 - 0.056 * i
            z = 1.443 - 0.013 * i * i
            q = m.hinge(f"Comb{i}" + side, (x, s * 0.071, z), owner)
            m.blade(
                "Alarm crest",
                mirrored(
                    [
                        (x, 0.053, z, 0.026, 0.009),
                        (x - 0.084, 0.087, z + 0.073, 0.067, 0.023),
                        (x - 0.213, 0.126, z + 0.149 - 0.01 * i, 0.056, 0.015),
                        (x - 0.369 - 0.027 * i, 0.173 + 0.018 * i, z + 0.249 - 0.021 * i, 0.001, 0.001),
                    ],
                    s,
                ),
                (0.36, s, 0.56),
                q,
                n=11,
                thickness=0.016,
                ribs=5,
            )
            m.tine(
                "Stripe",
                mirrored(
                    [
                        (x - 0.003, 0.059, z + 0.014, 0.004),
                        (x - 0.096, 0.111, z + 0.086, 0.007),
                        (x - 0.235, 0.144, z + 0.163 - 0.012 * i, 0.002),
                    ],
                    s,
                ),
                q,
                F.LUMEN,
                n=8,
            )
