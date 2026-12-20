"""Sentry. The root crown stays fixed even at the limit of the feeding arc."""

from math import cos, sin, tau

import numpy as np
from forms import Finish as F
from mathutils import Vector as V

from tissue import SIDES, UP, X, Y, chain, mirrored


def build(m):
    m.bone("Rhizome", (0, 0, 0.049), (0, 0, 0.769))
    m.bone("Thorax", (0, 0, 0.769), (0, 0, 1.356), "Rhizome")
    m.bone("Neck", (0, 0, 1.356), (0, 0, 1.8), "Thorax")
    m.hinge("Skull", (0, 0, 1.8), "Neck", UP)

    def ripple(x, y, z):
        return 0.007 * np.cos(17 * np.arctan2(y, x) + z * 4.81) + 0.004 * np.sin(z * 61 + x * 8.7)

    with m.flesh(
        "Root knot", chain(m, ["Rhizome", "Thorax", "Neck"], [0.318, 0.262]), 15300, 0.006, relief=ripple
    ):
        m.tube(
            "Trunk",
            [
                (0, 0, -0.077, 0.433, 0.506),
                (-0.012, 0, 0.037, 0.691, 0.62),
                (-0.014, 0, 0.294, 0.611, 0.569),
                (-0.071, 0, 0.556, 0.404, 0.462),
                (-0.053, 0, 0.861, 0.232, 0.313),
                (0.004, 0, 1.227, 0.263, 0.296),
                (-0.094, 0, 1.371, 0.326, 0.34),
                (-0.01, 0, 1.492, 0.258, 0.278),
                (0, 0, 1.701, 0.228, 0.244),
                (0, 0, 1.823, 0.126, 0.137),
            ],
            n=30,
            steps=3,
        )
        m.oval("Parasitic knot", (-0.306, 0, 1.296), (0.245, 0.269, 0.279), n=22)
        for j in range(9):
            a = tau * j / 9 + 0.16
            d = X * cos(a) + Y * sin(a)
            b = UP.cross(d)
            length = 0.939 + 0.136 * cos(j * 6.96)
            m.tube(
                "Taproot",
                [
                    (*(d * 0.246 + UP * 0.609), 0.191),
                    (*(d * 0.454 + UP * 0.347 + b * 0.061), 0.24),
                    (*(d * 0.577 + UP * 0.238 + b * 0.128), 0.177),
                    (*(d * length * 0.87 + UP * 0.166 + b * 0.147), 0.097),
                    (*(d * length + b * 0.096 - UP * 0.078), 0.046),
                ],
                guide=b,
                n=15,
            )
        for j in range(6):
            a = tau * j / 6
            m.tube(
                "Cambium",
                [
                    (0.256 * cos(a + 0.79 * t), 0.251 * sin(a + 0.79 * t), 0.404 + t, 0.094 - 0.042 * t)
                    for t in (0, 0.2, 0.4, 0.6, 0.8, 1)
                ],
                n=12,
            )
    for j in range(9):
        a = tau * j / 9 + 0.16
        d = X * cos(a) + Y * sin(a)
        b = UP.cross(d)
        for i in range(2):
            u = 0.14 * i
            m.blade(
                "Root shield",
                [
                    (*(d * (0.204 + u) + UP * (0.589 - u)), 0.075, 0.016),
                    (*(d * (0.375 + u) + b * 0.044 + UP * (0.54 - u)), 0.185, 0.063),
                    (*(d * (0.549 + u) + b * 0.08 + UP * (0.473 - u)), 0.157, 0.065),
                    (*(d * (0.714 + u) + b * 0.137 + UP * (0.509 - u)), 0.063, 0.028),
                    (*(d * (0.819 + u) + b * 0.094 + UP * (0.608 - u + 0.05 * sin(j))), 0.004, 0.003),
                ],
                d * 0.31 + UP,
                "Rhizome",
                n=13,
                thickness=0.036,
            )
        length = 0.939 + 0.136 * cos(j * 6.96)
        for i in (-1, 1):
            # Buttress roots submerge at different angles around the base.
            a0 = d * 0.45 + b * 0.072 + UP * 0.292
            p0 = d * 0.689 + b * (0.117 + 0.095 * i) + UP * 0.174
            p1 = d * (length - 0.109) + b * (0.128 + 0.171 * i) + UP * 0.067
            p2 = d * (length + 0.149) + b * (0.107 + 0.212 * i) - UP * 0.061
            m.tube(
                "Buttress",
                [(*a0, 0.076), (*p0, 0.077), (*p1, 0.058), (*p2, 0.019)],
                "Rhizome",
                F.HIDE,
                n=11,
                steps=4,
                relief=lambda t, a: 1 + 0.14 * cos(a * 4 + 4 * t),
            )
            m.tine(
                "Tap",
                [
                    (*p0, 0.04),
                    (*(p1 - d * 0.083 + b * 0.054 * i), 0.029),
                    (*(p1 + b * 0.147 * i - UP * 0.099), 0.009),
                ],
                "Rhizome",
                F.RIDGE,
                n=10,
            )
        m.tine(
            "Root barb",
            [
                (*(d * 0.573 + b * 0.081 + UP * 0.19), 0.064),
                (*(d * 0.788 + b * 0.145 + UP * 0.253), 0.048),
                (*(d * 0.918 + b * 0.204 + UP * 0.404), 0.003),
            ],
            "Rhizome",
            n=12,
        )
    for i in range(4):
        for s, _ in SIDES:
            z = 0.586 + 0.158 * i
            d = 0.01 * sin(4 * i)
            m.blade(
                "Bract",
                mirrored(
                    [
                        (0.213, 0.034, z, 0.069, 0.016),
                        (0.29 + d, 0.137, z + 0.113, 0.144, 0.051),
                        (0.237, 0.246, z + 0.235, 0.127, 0.043),
                        (0.163, 0.373, z + 0.423, 0.009, 0.002),
                    ],
                    s,
                ),
                (0.82, s, 0.03),
                "Thorax",
                n=15,
                thickness=0.039,
            )
            m.tine(
                "Stipule",
                mirrored(
                    [
                        (0.206, 0.123, z + 0.053, 0.046),
                        (0.357, 0.138, z + 0.178, 0.04),
                        (0.391, 0.171, z + 0.309, 0.002),
                    ],
                    s,
                ),
                "Thorax",
                F.NAIL,
                n=11,
            )
    for s, side in SIDES:
        for i in range(3):
            z = 0.478 + 0.183 * i
            m.blade(
                "Bark",
                mirrored(
                    [
                        (-0.172, 0.142, z, 0.048, 0.017),
                        (-0.261, 0.256, z + 0.074, 0.18, 0.061),
                        (-0.205, 0.333, z + 0.242, 0.138, 0.044),
                        (-0.219, 0.534, z + 0.438, 0.002, 0.001),
                    ],
                    s,
                ),
                (-0.38, s, 0.14),
                "Thorax",
                n=11,
                thickness=0.038,
            )
    for j in range(9):
        a = tau * j / 9
        d = X * cos(a) + Y * sin(a)
        b = UP.cross(d)
        m.tube(
            "Branchial tube",
            [
                (*(d * 0.359 + UP * 0.277), 0.072),
                (*(d * 0.502 + UP * 0.421), 0.052),
                (*(d * 0.386 + b * 0.058 + UP * 0.593), 0.044),
                (*(d * 0.332 + b * 0.083 + UP * 0.699), 0.029),
                (*(d * 0.241 + b * 0.099 + UP * 0.92), 0.036),
            ],
            "Rhizome",
            F.RIDGE,
            n=12,
            steps=3,
        )
    heart(m)
    bloom(m)


def heart(m):
    # Centre matches the gameplay weak point, outside the turning assembly.
    center = V((-0.5, 0, 1.45))
    sac = m.hinge("Vesicle", center, "Thorax")
    m.oval("Root heart", center, (0.194, 0.236, 0.25), sac, F.AMBER, n=34)
    for j in range(9):
        a = tau * j / 9
        d = Y * cos(a) + UP * sin(a)
        b = X.cross(d)
        m.tine(
            "Valve",
            [
                (*(center + X * 0.136 + d * 0.119), 0.043),
                (*(center - X * 0.032 + d * 0.238), 0.038),
                (*(center - X * 0.131 + d * 0.204 + b * 0.044), 0.021),
                (*(center - X * 0.197 + d * 0.109 + b * 0.076), 0.003),
            ],
            sac,
            F.RIDGE,
            n=12,
            steps=4,
        )
        if j % 2:
            m.tube(
                "Capillary",
                [
                    (*(center - X * 0.148 + d * 0.174), 0.016),
                    (*(center - X * 0.193 + d * 0.086 - b * 0.013), 0.007),
                    (*(center - X * 0.195 + b * 0.032), 0.002),
                ],
                sac,
                F.GUM,
                n=8,
                steps=3,
            )
    for s, _ in SIDES:
        m.tube(
            "Vein",
            mirrored(
                [
                    (-0.483, 0.156, 0.338, 0.036),
                    (-0.376, 0.188, 0.689, 0.042),
                    (-0.267, 0.107, 0.977, 0.027),
                    (-0.412, 0.139, 1.198, 0.054),
                    (-0.489, 0.138, 1.301, 0.033),
                ],
                s,
            ),
            "Thorax",
            F.LUMEN,
            n=10,
            steps=4,
        )


def bloom(m):
    joint = "Skull"
    m.bore = V((0.531, 0, 1.799))
    with m.flesh("Polyp", joint, 5120, 0.0049):
        m.tube(
            "Hood",
            [
                (-0.357, 0, 1.841, 0.151, 0.101),
                (-0.195, 0, 1.887, 0.361, 0.281),
                (0.106, 0, 1.844, 0.366, 0.295),
                (0.315, 0, 1.806, 0.251, 0.246),
                (0.36, 0, 1.802, 0.15),
            ],
            n=28,
        )
        for i in range(8):
            a = i * tau / 8
            d = Y * cos(a) + UP * sin(a)
            m.tube(
                "Cheek",
                [
                    (*(d * 0.188 + X * 0.09 + UP * 1.8), 0.148),
                    (*(d * 0.243 + X * 0.25 + UP * 1.8), 0.095),
                    (*(d * 0.168 + X * 0.379 + UP * 1.8), 0.052),
                ],
                n=15,
            )
    c = V((0.364, 0, 1.8))
    m.oval("Pharynx", c, (0.084, 0.151, 0.161), joint, F.THROAT, n=24)
    m.oval("Venom", c + X * 0.072, (0.026, 0.096, 0.098), joint, F.LUMEN, n=18)
    m.ring("Mouth", c + X * 0.026, X, 0.179, 0.066, joint, F.GUM, n=32, bore=0.706)
    for j in range(8):
        a = (j + 0.5) * tau / 8
        d = Y * cos(a) + UP * sin(a)
        t = X.cross(d)
        limb = m.hinge(f"Jaw{j}", c + d * 0.172, joint, X)
        for k in (-1, 1):
            p = c + d * 0.144 + t * 0.026 * k
            m.tine(
                "Radial tooth",
                [
                    (*p, 0.022),
                    (*(p + X * 0.085 - d * 0.016), 0.016),
                    (*(p + X * (0.143 + 0.013 * k) - d * 0.081), 0.002),
                ],
                limb,
                F.IVORY,
                n=11,
                steps=4,
            )
        m.blade(
            "Lip",
            [
                (*(c + X * x + d * z), w, h)
                for x, z, w, h in [
                    (-0.172, 0.209, 0.083, 0.031),
                    (-0.083, 0.297, 0.118, 0.037),
                    (0.042, 0.214, 0.081, 0.04),
                    (0.129, 0.174, 0.042, 0.023),
                    (0.189, 0.111, 0.003, 0.001),
                ]
            ],
            d,
            limb,
            thickness=0.029,
            n=12,
        )
        m.tine(
            "Proboscis",
            [
                (*(c + d * 0.114), 0.016),
                (*(c + X * 0.087 + d * 0.086 + t * 0.031), 0.01),
                (*(c + X * 0.118 + d * 0.042 + t * 0.039), 0.001),
            ],
            limb,
            F.LUMEN,
            n=9,
        )
    for s, side in SIDES:
        for i, (x, y, z, r) in enumerate(
            [(0.316, 0.212, 1.987, 0.049), (0.268, 0.285, 1.966, 0.037), (0.171, 0.353, 1.942, 0.023)]
        ):
            m.eye_set(str(i) + side, (x, y * s, z), (1, s * (0.63 + 0.41 * i), 0.39), r, joint, i == 0)
        m.blade(
            "Brow",
            mirrored(
                [
                    (0.353, 0.103, 2.013, 0.034, 0.012),
                    (0.26, 0.244, 2.079, 0.129, 0.045),
                    (0.13, 0.327, 2.067, 0.131, 0.052),
                    (-0.228, 0.552, 2.259, 0.004, 0.002),
                ],
                s,
            ),
            (0.53, s * 0.56, 0.84),
            joint,
            thickness=0.036,
            n=17,
        )
    for j in range(11):
        a = (j + 0.5) * tau / 11
        d = Y * cos(a) + UP * sin(a)
        t = X.cross(d)
        p = V((-0.089, 0, 1.822))
        bone = m.hinge(f"Petal{j}", p + d * 0.275, joint, X)
        length = 0.634 + 0.109 * sin(5 * a) + 0.056 * cos(7 * a)
        m.blade(
            "Pollen fan",
            [
                (*(p + X * x + d * z + t * b), w, h)
                for x, z, b, w, h in [
                    (0.061, 0.178, 0, 0.088, 0.011),
                    (0.126, 0.337, 0.006, 0.164, 0.059),
                    (0.071, 0.461, 0.021, 0.159, 0.047),
                    (-0.061, length * 0.88, 0.066, 0.121, 0.038),
                    (-0.146, length, 0.112, 0.005, 0.003),
                ]
            ],
            X + d * 0.44,
            bone,
            thickness=0.033,
            n=15,
            steps=5,
            cut=0.134,
        )
        m.tine(
            "Filament",
            [
                (*(p + X * 0.148 + d * 0.237), 0.027),
                (*(p + X * 0.16 + d * 0.404 + t * 0.077), 0.021),
                (*(p + X * 0.039 + d * length * 0.94 + t * 0.098), 0.008),
                (*(p - X * 0.073 + d * (length + 0.052) + t * 0.148), 0.001),
            ],
            bone,
            F.IVORY,
            n=10,
            steps=3,
        )
        m.oval("Anther", p + X * 0.12 + d * 0.447 + t * 0.059, (0.022, 0.033, 0.039), bone, F.LUMEN, n=12)
    for i in range(3):
        m.blade(
            "Calyx",
            [
                (-0.164, 0, 2.023 - 0.132 * i, 0.123, 0.031),
                (-0.321, 0, 2.043 - 0.141 * i, 0.206, 0.056),
                (-0.462, 0, 2.084 - 0.151 * i, 0.157, 0.06),
                (-0.632, 0, 2.216 - 0.196 * i, 0.003, 0.002),
            ],
            (-0.41, 0, 0.81),
            joint,
            thickness=0.038,
        )
