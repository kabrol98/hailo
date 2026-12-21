"""Jungle apex. Four translucent nests in radial cradles along the flanks.
Dimensions follow SAC_SPOTS, the three body colliders and the charge reach.
"""

from math import cos, sin, tau
import numpy as np
from forms import Finish as F
from mathutils import Vector as V
from tissue import X, Y, UP, SIDES, chain, mirrored, palisade

SACS = ((0.9, 1.85, 2.35, 0.62), (-2.4, 2.15, 2.85, 0.72))


def carapace(m):
    m.bone("Root", (-0.55, 0, 2.49), (0.31, 0, 2.44))
    m.bone("Abdomen", (-0.55, 0, 2.49), (-2.98, 0, 2.69), "Root")
    m.bone("Thorax", (0.31, 0, 2.44), (1.99, 0, 2.58), "Root")
    m.bone("Neck", (1.99, 0, 2.58), (2.65, 0, 2.59), "Thorax")
    m.bone("Skull", (2.65, 0, 2.59), (3.66, 0, 2.39), "Neck")
    m.hinge("Jaw", (2.84, 0, 2.263), "Skull")

    def wrinkle(x, y, z):
        return np.sin(x * 43 + np.sin(y * 14) + z * 6) * 0.003 * np.exp(-(((z - 2) / 0.58) ** 2))

    # The wing cases are separate, so the membrane beneath is continuous as they part.
    with m.flesh(
        "Ovipositor and ventral muscle",
        chain(m, ["Abdomen", "Root", "Thorax", "Neck"], [0.61, 0.53, 0.38]),
        16700,
        0.0056,
        relief=wrinkle,
    ):
        m.tube(
            "Trunk",
            [
                (-4.63, 0, 2.73, 0.12, 0.14),
                (-4.21, 0, 2.71, 0.76, 0.82),
                (-3.52, 0, 2.7, 1.283, 1.219),
                (-2.57, 0, 2.77, 1.55, 1.39),
                (-1.39, 0, 2.68, 1.421, 1.23),
                (-0.61, 0, 2.47, 1.23, 1.043),
                (0.32, 0, 2.39, 1.34, 1.19),
                (1.23, 0, 2.45, 1.278, 1.117),
                (1.87, 0, 2.55, 0.932, 0.811),
                (2.497, 0, 2.6, 0.673, 0.643),
                (2.943, 0, 2.583, 0.472, 0.468),
            ],
            n=34,
            steps=5,
        )
        for s, _ in SIDES:
            for i in range(7):
                x = 1.34 - i * 0.739
                r = 1 + 0.391 * sin(i * 0.385)
                m.tube(
                    "Breathing band",
                    mirrored(
                        [
                            (x + 0.21, 0.726, 3.337, 0.129),
                            (x, 0.994 * r, 2.863, 0.254),
                            (x - 0.22, 0.962 * r, 2.273, 0.277),
                            (x - 0.54, 0.68 * r, 1.797, 0.209),
                            (x - 0.53, 0.331, 1.661, 0.113),
                        ],
                        s,
                    ),
                    n=14,
                    steps=4,
                )
            m.oval("Shoulder", (1.565, 0.973 * s, 2.446), (0.72, 0.495, 0.711), n=20)
            m.oval("Rump", (-1.355, 1.203 * s, 2.446), (0.7, 0.571, 0.712), n=20)
        for i in range(8):
            m.oval(
                "Belly ring", (-3.462 + i * 0.674, 0, 1.79 - 0.22 * sin(i * 0.38)), (0.41, 0.76, 0.367), n=16
            )
    for s, side in SIDES:
        for j in range(6):
            x = 1.944 - j * 1.01
            parent = "Thorax" if j < 2 else "Abdomen" if j > 2 else "Root"
            y = 1.302 + 0.267 * sin(0.68 * j)
            z = 3.415 + 0.75 * sin(j * 0.435)
            panel = m.hinge(f"Case{j}" + side, (x, s * 0.29, z - 0.129), parent)
            m.blade(
                "Elytron",
                mirrored(
                    [
                        (x + 0.31, 0.197, z - 0.29, 0.071, 0.039),
                        (x + 0.19, 0.393, z + 0.052, 0.583, 0.174),
                        (x - 0.318, y * 0.594, z + 0.049, 0.789, 0.237),
                        (x - 0.71, y * 0.842, z - 0.165, 0.662, 0.193),
                        (x - 1.26, y + 0.068, z - 0.417, 0.327, 0.155),
                        (x - 1.73, y + 0.121, z - 0.213, 0.012, 0.008),
                    ],
                    s,
                ),
                (0.35, s * 0.53, 0.89),
                panel,
                thickness=0.136,
                ribs=7,
                n=21,
                steps=5,
            )
            m.tine(
                "Fluted dorsal spur",
                mirrored(
                    [
                        (x - 0.287, 0.63, z + 0.127, 0.116),
                        (x - 0.649, 0.68, z + 0.413, 0.078),
                        (x - 1.12, 0.733, z + 0.59, 0.008),
                    ],
                    s,
                ),
                panel,
                F.RIDGE,
                n=14,
                steps=4,
            )
            m.tine(
                "Subcostal vessel",
                mirrored(
                    [
                        (x, 0.073, z - 0.153, 0.086),
                        (x - 0.27, 0.496, z - 0.072, 0.16),
                        (x - 0.53, 0.835, z - 0.167, 0.146),
                        (x - 0.78, 1.07, z - 0.355, 0.053),
                    ],
                    s,
                ),
                parent,
                F.LUMEN,
                n=12,
                steps=4,
            )
            for k in range(2):
                q = x - 0.14 - 0.355 * k
                m.blade(
                    "Abdominal shield",
                    mirrored(
                        [
                            (q + 0.326, 0.092, 1.45, 0.099, 0.036),
                            (q + 0.148, 0.67, 1.387, 0.29, 0.096),
                            (q - 0.062, 1.056, 1.658, 0.256, 0.117),
                            (q - 0.361, 1.331, 2.081, 0.008, 0.005),
                        ],
                        s,
                    ),
                    (0.11, 0.717 * s, -0.67),
                    parent,
                    thickness=0.081,
                    n=12,
                    steps=3,
                )
        for i in range(3):
            x = -3.47 - 0.18 * i
            tail = m.hinge(f"Style{i}" + side, (x, 0.86 * s, 2.53 - 0.159 * i), "Abdomen")
            m.tine(
                "Ovipositor",
                mirrored(
                    [
                        (x, 1.083, 2.616 - 0.13 * i, 0.242),
                        (x - 0.447, 1.31, 2.449 - 0.193 * i, 0.17),
                        (x - 0.986, 1.081, 2.481 - 0.264 * i, 0.101),
                        (x - 1.4, 0.521, 2.71 - 0.347 * i, 0.009),
                    ],
                    s,
                ),
                tail,
                F.IVORY,
                n=16,
                steps=5,
            )


def nest(m, s, side, j):
    x, y, z, r = SACS[j]
    c = V((x, y * s, z))
    outward = Y * s
    parent = "Thorax" if j == 0 else "Abdomen"
    sac = m.attachment("Sac" + str(2 * j + int(s < 0)), c, parent)
    # The dark crescent is the curled young behind the surface.
    m.oval("Ovum", c, (0.98 * r, 0.957 * r, 1.09 * r), sac, F.AMBER, n=26)
    for i in range(4):
        a = tau * i / 4 + 0.18
        v = UP * cos(a) + X * sin(a)
        t = outward.cross(v)
        p = c + outward * 0.79 * r + v * 0.37 * r
        m.oval("Embryo", p, (0.256 * r, 0.171 * r, 0.29 * r), sac, F.GUM, tilt=a, n=16)
        m.tine(
            "Incubating tail",
            [
                (*(p + outward * 0.108 * r), 0.11 * r),
                (*(p + t * 0.299 * r + outward * 0.14 * r), 0.06 * r),
                (*(p + t * 0.48 * r - outward * 0.224 * r), 0.031 * r),
            ],
            sac,
            F.LIP,
            n=10,
        )
    # Breakable venules. The large sepals remain pinned to the parent after rupture.
    m.oval("Empty nest", c - outward * 0.732 * r, (1.064 * r, 0.414 * r, 1.166 * r), parent, F.LIP, n=18)
    for i in range(9):
        a = tau * i / 9 + 0.31
        d = UP * cos(a) + X * sin(a)
        t = outward.cross(d)
        off = 0.17 * sin(i * 57)
        m.blade(
            "Calyx",
            [
                (*(c + (outward * b + d * h + t * x) * r), w * r, e * r)
                for b, h, x, w, e in [
                    (-1.28, 0.136, 0, 0.063, 0.063),
                    (-0.813, 0.754, 0.082, 0.47, 0.212),
                    (-0.34, 1.083, 0.067, 0.393, 0.118),
                    (0.11, 1.069, -0.071, 0.266, 0.124),
                    (0.537 + off, 0.846, -0.14, 0.011, 0.006),
                ]
            ],
            d,
            parent,
            n=12,
            steps=3,
            thickness=0.081,
        )
        m.tine(
            "Feeder",
            [
                (*(c + (d * rad + outward * h + t * o) * r), w * r)
                for rad, h, o, w in [
                    (0.937, 0.175, 0, 0.051),
                    (0.896, 0.442, -0.059, 0.036),
                    (0.743, 0.678, -0.128, 0.029),
                    (0.487, 0.864, 0.057, 0.021),
                    (0.191, 0.956, 0.092, 0.001),
                ]
            ],
            sac,
            F.GUM,
            n=9,
            steps=4,
        )
        m.tine(
            "Branch",
            [
                (*(c + (d * rad + outward * h + t * o) * r), w * r)
                for rad, h, o, w in [
                    (0.777, 0.608, -0.124, 0.024),
                    (0.617, 0.733, -0.245, 0.015),
                    (0.54, 0.752, -0.336, 0.002),
                ]
            ],
            sac,
            F.LIP,
            n=8,
        )
    m.ring(
        "Socket", c - outward * 0.391 * r, outward, r * 0.911, r * 0.223, parent, F.RIDGE, n=24, bore=0.724
    )


def head(m):
    with m.flesh("Queen's skull", "Skull", 7580, 0.004):
        m.oval("Brain", (2.87, 0, 2.616), (0.92, 0.831, 0.819), n=24)
        m.oval("Rostrum", (3.433, 0, 2.511), (0.64, 0.52, 0.445), n=21)
        for s, _ in SIDES:
            m.oval("Temporal", (3.22, s * 0.491, 2.51), (0.486, 0.44, 0.537), n=18)
            m.tube(
                "Brow",
                mirrored(
                    [
                        (3.75, 0.187, 2.674, 0.179),
                        (3.416, 0.571, 2.899, 0.246),
                        (3.091, 0.672, 3.123, 0.221),
                        (2.271, 0.433, 3.161, 0.162),
                    ],
                    s,
                ),
                n=19,
                steps=4,
            )
    m.blade(
        "Diadem",
        [
            (3.934, 0, 2.674, 0.181, 0.066),
            (3.675, 0, 3.008, 0.542, 0.243),
            (3.243, 0, 3.31, 0.67, 0.277),
            (2.739, 0, 3.544, 0.621, 0.237),
            (2.01, 0, 4.05, 0.074, 0.062),
            (1.778, 0, 4.329, 0.008, 0.004),
        ],
        (0.71, 0, 0.669),
        "Skull",
        thickness=0.117,
        n=23,
        ribs=7,
    )
    m.oval("Tongue socket", (3.511, 0, 2.196), (0.574, 0.578, 0.284), "Jaw", F.THROAT, n=23)
    m.tube(
        "Lower jaw",
        [
            (2.804, 0, 2.418, 0.349, 0.253),
            (3.119, 0, 2.055, 0.561, 0.277),
            (3.683, 0, 1.939, 0.462, 0.169),
            (4.069, 0, 2.164, 0.232, 0.102),
        ],
        "Jaw",
        F.HIDE,
        n=22,
        steps=5,
    )
    m.tube(
        "Acid duct",
        [(3.514, 0, 2.159, 0.193), (3.833, 0, 2.141, 0.129), (4.036, 0, 2.168, 0.082)],
        "Jaw",
        F.AMBER,
        n=18,
    )
    for s, side in SIDES:
        for i, (x, y, z, r) in enumerate(
            [
                (3.739, 0.565, 2.744, 0.139),
                (3.539, 0.763, 2.807, 0.104),
                (3.365, 0.886, 2.814, 0.075),
                (3.759, 0.486, 2.972, 0.071),
                (3.241, 0.911, 2.541, 0.056),
            ]
        ):
            m.eye_set(
                str(i) + side, (x, y * s, z), (0.913, s * (0.66 + 0.344 * i), 0.084), r, "Skull", i == 0
            )
        for i in range(4):
            x = 3.957 - 0.196 * i
            m.blade(
                "Auricle",
                mirrored(
                    [
                        (x, 0.214, 2.76 + 0.076 * i, 0.041, 0.016),
                        (x - 0.219, 0.571, 2.976 + 0.123 * i, 0.211, 0.081),
                        (x - 0.507, 0.883, 3.011 + 0.134 * i, 0.237, 0.086),
                        (x - 0.97, 1.092, 3.104 + 0.137 * i, 0.151, 0.078),
                        (x - 1.705, 1.157 + 0.1 * i, 3.333 + 0.219 * i, 0.007, 0.002),
                    ],
                    s,
                ),
                (0.383, 0.649 * s, 1),
                "Skull",
                thickness=0.083,
                n=16,
            )
        horn = m.hinge("Mandible" + side, (3.109, 0.646 * s, 2.46), "Jaw")
        m.tube(
            "Maxilla",
            mirrored(
                [
                    (3.111, 0.636, 2.403, 0.262),
                    (3.476, 0.846, 2.169, 0.242),
                    (3.878, 0.931, 2.039, 0.177),
                    (4.087, 0.863, 2.108, 0.136),
                ],
                s,
            ),
            horn,
            F.RIDGE,
            n=19,
            steps=5,
        )
        m.tine(
            "Ivory shear",
            mirrored(
                [
                    (3.946, 0.922, 2.059, 0.171),
                    (4.244, 0.823, 2.133, 0.131),
                    (4.476, 0.582, 2.385, 0.078),
                    (4.526, 0.258, 2.801, 0.007),
                ],
                s,
            ),
            horn,
            F.IVORY,
            n=19,
            steps=5,
        )
        for i in range(3):
            m.tine(
                "Barb",
                mirrored(
                    [
                        (4.16 + i * 0.097, 0.799 - 0.076 * i, 2.183 + i * 0.067, 0.062),
                        (4.219 + i * 0.08, 0.632 - 0.082 * i, 2.217 + i * 0.075, 0.038),
                        (4.208 + i * 0.092, 0.495 - 0.073 * i, 2.31 + i * 0.094, 0.002),
                    ],
                    s,
                ),
                horn,
                n=9,
            )
        palisade(
            m,
            "Rippers",
            "Skull",
            lambda t: (3.191 + 0.866 * t, s * (0.546 - 0.328 * t * t), 2.355),
            lambda t: (3.272 + 0.861 * t, s * (0.531 - 0.352 * t * t), 2.078 + 0.081 * sin(24 * t)),
            0.048,
            12,
        )
        palisade(
            m,
            "Ivories",
            "Jaw",
            lambda t: (3.204 + 0.781 * t, s * (0.49 - 0.247 * t * t), 2.08),
            lambda t: (3.232 + 0.732 * t, s * (0.495 - 0.251 * t * t), 2.254 + 0.058 * sin(14 * t)),
            0.033,
            10,
        )
        b = m.hinge("Whisker" + side, (3.494, 0.625 * s, 2.396), "Skull")
        m.tine(
            "Vibrissa",
            mirrored(
                [
                    (3.481, 0.649, 2.384, 0.079),
                    (3.872, 1.039, 2.143, 0.053),
                    (4.183, 1.362, 1.722, 0.035),
                    (4.212, 1.454, 1.248, 0.016),
                    (4.028, 1.381, 1.097, 0.002),
                ],
                s,
            ),
            b,
            F.LIP,
            n=12,
            steps=6,
        )
    m.bore = V((4.219, 0, 2.264))


def leg(m, s, side, j):
    front = j == 0
    # Tuck the front knees inside the sight line to the first pair of sacs.
    a = V((1.538 if front else -1.336, (0.713 if front else 1.004) * s, 2.398))
    b = V((2.615 if front else -1.119, (1.042 if front else 2.24) * s, 1.93 if front else 2.673))
    c = V((1.895 if front else -2.536, (1.346 if front else 2.553) * s, 0.861 if front else 1.026))
    d = V((2.768 if front else -1.955, (1.715 if front else 2.547) * s, 0.255))
    suffix = str(j) + side
    u = m.bone("Coxa" + suffix, a, b, "Thorax" if front else "Abdomen")
    v = m.bone("Tibia" + suffix, b, c, u)
    w = m.bone("Tarsus" + suffix, c, d, v)
    pad = m.hinge("Foot" + suffix, d, w)
    with m.flesh("Weight-bearing leg", chain(m, [u, v, w, pad], [0.31, 0.213, 0.126]), 5470, 0.006):
        m.tube(
            "Leg",
            [
                (*a, 0.347),
                (*a.lerp(b, 0.49), 0.574),
                (*b, 0.404),
                (*b.lerp(c, 0.49), 0.351),
                (*c, 0.255),
                (*c.lerp(d, 0.58), 0.221),
                (*d, 0.274),
            ],
            n=18,
            steps=4,
        )
        m.oval("Pad", d, (0.377, 0.31, 0.232), n=16)
        m.tube(
            "Flexor",
            [(*(b + X * 0.15), 0.177), (*(b.lerp(c, 0.55) + X * 0.303), 0.168), (*(c + X * 0.157), 0.104)],
            n=12,
        )
    for i in range(3):
        p = a.lerp(b, 0.334 + i * 0.271)
        if front:
            p += V((-0.12, -0.257 * s, 0.355))
        m.blade(
            "Fender",
            [
                (*(p + V((x, y * s, z))), q, h)
                for x, y, z, q, h in [
                    (0.371, -0.312, 0.211, 0.162, 0.067),
                    (0.066, -0.029, 0.543, 0.626, 0.207),
                    (-0.373, 0.382, 0.436, 0.527, 0.115),
                    (-0.753, 0.542, 0.312, 0.298, 0.099),
                    (-1.114, 0.787, 0.526, 0.014, 0.007),
                ]
            ],
            (0.13, 0.7 * s, 0.76),
            u,
            thickness=0.101,
            ribs=5,
            n=13,
        )
        p = b.lerp(c, 0.19 + 0.226 * i)
        m.blade(
            "Shin scale",
            [
                (*(p + V((x, y * s, z))), q, h)
                for x, y, z, q, h in [
                    (0.057, 0.183, 0.269, 0.102, 0.051),
                    (0.011, 0.377, 0.147, 0.322, 0.102),
                    (-0.139, 0.39, -0.197, 0.297, 0.073),
                    (-0.376, 0.368, -0.412, 0.012, 0.007),
                ]
            ],
            (0.14, s * 0.83, 0.18),
            v,
            thickness=0.077,
            n=12,
        )
    for i in (-1, 0, 1):
        p = d + Y * 0.181 * i
        m.tine(
            "Talons",
            [
                (*p, 0.138),
                (*(p + V((0.251, 0.061 * i, 0.011))), 0.116),
                (*(p + V((0.463, 0.113 * i, -0.095))), 0.081),
                (*(p + V((0.562, 0.153 * i, -0.231))), 0.012),
            ],
            pad,
            F.NAIL,
            n=13,
            steps=4,
        )
    m.ring("Tendon ring", c + UP * 0.031, (c - b), 0.296, 0.131, v, F.BRASS, n=18, bore=0.753)


def build(m):
    carapace(m)
    head(m)
    for s, side in SIDES:
        for i in range(2):
            nest(m, s, side, i)
            leg(m, s, side, i)
