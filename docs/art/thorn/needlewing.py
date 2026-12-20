"""Lancer. A cuttlefish sniper with a six-part iris and braking vanes.

Each wing carries three free blades. Its trailing membranes and the siphons
bow out while swimming and feather backwards as the optical train locks.
"""

from math import cos, sin, tau

from forms import Finish as F
from mathutils import Vector as V

import ordnance
from tissue import SIDES, UP, X, Y, chain, mirrored


def trunk(m):
    m.bone("Mantle", (-0.141, 0, 1.612), (0.045, 0, 1.642))
    m.bone("Skull", (0.045, 0, 1.642), (0.396, 0, 1.694), "Mantle")
    with m.flesh("Cuttle", chain(m, ["Mantle", "Skull"], [0.151]), 8930, 0.0039):
        m.tube(
            "Fusiform body",
            [
                (-0.819, 0, 1.823, 0.043, 0.046),
                (-0.643, 0, 1.756, 0.125, 0.122),
                (-0.337, 0, 1.668, 0.266, 0.192),
                (-0.074, 0, 1.603, 0.32, 0.224),
                (0.156, 0, 1.623, 0.254, 0.209),
                (0.334, 0, 1.68, 0.191, 0.173),
                (0.403, 0, 1.698, 0.127),
            ],
            n=30,
            steps=5,
        )
        for s, side in SIDES:
            m.tube(
                "Buoyancy organ",
                mirrored(
                    [
                        (-0.488, 0.13, 1.644, 0.051),
                        (-0.21, 0.255, 1.567, 0.113),
                        (-0.037, 0.271, 1.542, 0.122),
                        (0.163, 0.174, 1.553, 0.061),
                    ],
                    s,
                ),
            )
            m.tube(
                "Wing root",
                mirrored(
                    [
                        (-0.175, 0.13, 1.706, 0.118),
                        (-0.101, 0.263, 1.705, 0.112),
                        (-0.037, 0.359, 1.732, 0.073),
                    ],
                    s,
                ),
            )
    for j in range(5):
        u = j / 4
        x = -0.015 - 0.148 * j
        z = 1.79 + 0.095 * u
        m.blade(
            "Dorsal leaf",
            [
                (x + 0.131, 0, z - 0.043, 0.079, 0.021),
                (x, 0, z - 0.019, 0.271 - 0.125 * u, 0.089),
                (x - 0.142, 0, z + 0.071, 0.209 - 0.137 * u, 0.057),
                (x - 0.381, 0, z + 0.154, 0.003, 0.004),
            ],
            (0.26, 0, 1),
            "Mantle",
            thickness=0.028,
            n=17,
        )
    for s, side in SIDES:
        m.blade(
            "Hood",
            mirrored(
                [
                    (0.436, 0.052, 1.799, 0.021, 0.011),
                    (0.314, 0.122, 1.824, 0.142, 0.031),
                    (0.152, 0.172, 1.813, 0.175, 0.051),
                    (-0.031, 0.133, 1.894, 0.116, 0.034),
                    (-0.339, 0.133, 2.108, 0.003, 0.004),
                ],
                s,
            ),
            (0.32, s * 0.63, 0.99),
            "Skull",
            n=19,
            thickness=0.033,
        )
        for j in range(4):
            u = j * 0.111
            m.blade(
                "Gill cover",
                mirrored(
                    [
                        (0.073 - u, 0.218, 1.676 - u * 0.105, 0.038, 0.009),
                        (-0.035 - u, 0.309 - u * 0.28, 1.627 + u * 0.052, 0.125, 0.038),
                        (-0.162 - u, 0.302 - u * 0.271, 1.571 + u * 0.122, 0.104, 0.031),
                        (-0.361 - u, 0.363 - u * 0.381, 1.464 + u * 0.17, 0.002, 0.004),
                    ],
                    s,
                ),
                (0.3, s, -0.31),
                "Mantle",
                n=11,
            )
        m.ring("Ventral swivel", (0.001, s * 0.123, 1.408), Y * s, 0.076, 0.051, "Skull", n=16, bore=0.46)
        m.cable(
            "Feed vein",
            mirrored(
                [
                    (-0.391, 0.171, 1.554, 0.02),
                    (-0.225, 0.213, 1.431, 0.016),
                    (-0.131, 0.151, 1.411, 0.011),
                    (-0.06, 0.068, 1.379, 0.017),
                ],
                s,
            ),
            "Skull",
            F.BRASS,
        )
        m.tube(
            "Rail bracket",
            mirrored(
                [(0.149, 0.09, 1.586, 0.048), (0.149, 0.097, 1.439, 0.064), (0.142, 0.044, 1.392, 0.047)], s
            ),
            "Skull",
            F.STEEL,
            n=15,
        )
    ordnance.lance(m, (0.022, 0, 1.367))


def optic(m):
    c = V((0.368, 0, 1.703))
    # A central living eye almost fills the brass aperture. Small satellites
    # remain exposed even when the six blades close over it.
    m.eye_set(".Center", c + X * 0.024, (1, 0, 0), 0.119, "Skull", False)
    m.ring("Retina", c + X * 0.025, X, 0.162, 0.068, "Skull", F.STEEL, n=36, bore=0.711)
    m.ring("Waveguide", c + X * 0.064, X, 0.143, 0.018, "Skull", F.AMBER, n=32, bore=0.857)
    m.ring("Optical mount", c + X * 0.068, X, 0.171, 0.034, "Skull", F.BRASS, n=30, bore=0.85)
    for j in range(6):
        a = tau * j / 6 + 0.01
        d = Y * cos(a) + UP * sin(a)
        t = X.cross(d)
        pivot = c + d * 0.156
        name = m.hinge(f"Iris{j}", pivot, "Skull", X)
        # The small forward offset avoids the cornea at full closure.
        m.blade(
            "Aperture",
            [
                (*(c + X * x + d * r + t * q), w, h)
                for x, r, q, w, h in [
                    (0.019, 0.199, -0.092, 0.029, 0.007),
                    (0.089, 0.16, -0.028, 0.091, 0.026),
                    (0.126, 0.117, 0.016, 0.062, 0.016),
                    (0.159, 0.092, 0.083, 0.003, 0.001),
                ]
            ],
            X,
            name,
            thickness=0.012,
            n=13,
        )
        m.ring("Ratchet", c + X * 0.09 + d * 0.155 - t * 0.022, X, 0.018, 0.011, name, F.BRASS, n=10)
    for s, side in SIDES:
        for i, (x, y, z, r) in enumerate(
            [(0.335, 0.191, 1.739, 0.032), (0.273, 0.224, 1.731, 0.024), (0.219, 0.251, 1.706, 0.018)]
        ):
            m.eye_set(str(i) + side, (x, s * y, z), (0.65, s, 0.23), r, "Skull", i == 0)
        tine = m.hinge("Palp" + side, (0.223, 0.123 * s, 1.582), "Skull")
        m.tine(
            "Diviner",
            mirrored(
                [
                    (0.142, 0.106, 1.542, 0.063),
                    (0.251, 0.184, 1.51, 0.052),
                    (0.451, 0.206, 1.461, 0.032),
                    (0.657, 0.164, 1.44, 0.015),
                    (0.745, 0.131, 1.466, 0.002),
                ],
                s,
            ),
            tine,
            F.IVORY,
            n=16,
            steps=4,
        )
        m.blade(
            "Cheek",
            mirrored(
                [
                    (0.411, 0.116, 1.647, 0.011, 0.003),
                    (0.287, 0.203, 1.63, 0.069, 0.031),
                    (0.159, 0.26, 1.612, 0.111, 0.04),
                    (-0.047, 0.364, 1.526, 0.003, 0.004),
                ],
                s,
            ),
            (0.54, s * 0.8, 0),
            tine,
            n=15,
        )


def fins(m):
    for s, side in SIDES:
        root = m.bone("Wing" + side, (-0.073, s * 0.252, 1.721), (-0.122, s * 0.528, 1.839), "Mantle")
        m.blade(
            "Wing root",
            mirrored(
                [
                    (0.058, 0.161, 1.731, 0.082, 0.028),
                    (0.01, 0.312, 1.751, 0.184, 0.091),
                    (-0.072, 0.455, 1.823, 0.18, 0.068),
                    (-0.179, 0.546, 1.843, 0.094, 0.041),
                    (-0.477, 0.654, 1.873, 0.003, 0.002),
                ],
                s,
            ),
            (0.312, 0, 1),
            root,
            n=17,
            thickness=0.041,
        )
        for i in range(3):
            p = V((0.021 - 0.065 * i, s * (0.304 + 0.043 * i), 1.774 + 0.019 * i))
            m.ring("Shoulder seal", p, (0.64, 0.437 * s, 0.645), 0.044, 0.035, root, F.BRASS, n=12, bore=0.66)
            m.oval("Pressure diode", p, (0.031, 0.033, 0.03), root, F.LUMEN, n=10)
        # The longest blade folds up and back. The other two turn edge-on.
        for j in range(3):
            base = (-0.035 - 0.119 * j, 0.389 * s, 1.789 - 0.037 * j)
            tip = (-0.251 - 0.332 * j, s * (0.761 + 0.091 * j), 2.266 - 0.268 * j)
            feather = m.bone(f"Sail{j}" + side, base, tip, root)
            path = mirrored(
                [
                    (base[0], abs(base[1]), base[2], 0.037, 0.011),
                    (-0.064 - 0.139 * j, 0.493, 1.858 - 0.064 * j, 0.109, 0.055),
                    (-0.122 - 0.185 * j, 0.612, 1.98 - 0.127 * j, 0.128, 0.036),
                    (-0.166 - 0.256 * j, 0.701 + 0.035 * j, 2.083 - 0.189 * j, 0.086, 0.016),
                    (tip[0], abs(tip[1]), tip[2], 0.002, 0.001),
                ],
                s,
            )
            m.blade(
                "Veined pinion",
                path,
                (0.079 + 0.24 * j, -0.76 * s + 0.22 * s * j, 0.68),
                feather,
                thickness=0.014,
                n=15,
                ribs=4,
                steps=6,
                cut=0.097,
            )
            m.tine(
                "Leading spar",
                [(x + 0.86 * w, y, z, w * 0.132 + 0.002) for x, y, z, w, _ in path],
                feather,
                F.IVORY,
                n=10,
                steps=4,
            )
            m.tube(
                "Sensory line",
                [
                    (x + 0.41 * w, y - s * h * 0.907, z + h * 0.71, w * 0.067 + 0.001)
                    for x, y, z, w, h in path
                ],
                feather,
                F.LUMEN,
                n=9,
                steps=4,
            )
        m.tube(
            "Trace",
            mirrored(
                [
                    (0.309, 0.138, 1.604, 0.003),
                    (0.272, 0.226, 1.603, 0.009),
                    (0.219, 0.267, 1.591, 0.012),
                    (0.083, 0.306, 1.568, 0.004),
                ],
                s,
            ),
            "Skull",
            F.LUMEN,
        )
        # Gimballed propulsion rings are open from both sides.
        root = m.hinge("Turbine" + side, (-0.206, s * 0.283, 1.486), "Mantle")
        c = V((-0.21, s * 0.348, 1.493))
        axis = V((0.48, -0.21 * s, 1)).normalized()
        m.ring("Shroud", c, axis, 0.144, 0.134, root, F.SHELL, n=28, bore=0.688)
        for i in (-1, 1):
            m.ring("Shroud cuff", c + axis * i * 0.063, axis, 0.13, 0.021, root, F.BRASS, n=24, bore=0.761)
        m.ring("Siphon", c - axis * 0.023, axis, 0.101, 0.054, root, F.LUMEN, n=24, bore=0.766)
        m.oval("Diaphragm", c, (0.088, 0.093, 0.036), root, F.THROAT, tilt=0.44)
        for j in range(3):
            m.blade(
                "Veil",
                mirrored(
                    [
                        (-0.037 - 0.08 * j, 0.237, 1.512, 0.037, 0.006),
                        (0.032 - 0.134 * j, 0.362, 1.409, 0.086, 0.029),
                        (0.089 - 0.211 * j, 0.431, 1.276, 0.067, 0.021),
                        (0.054 - 0.29 * j, 0.416, 1.075 + 0.044 * j, 0.002, 0.001),
                    ],
                    s,
                ),
                (0.137, s, -0.32),
                root,
                thickness=0.014,
                n=11,
            )


def tendrils(m):
    # The free length varies so the silhouette never ends in one line.
    for s, side in SIDES:
        for j in range(3):
            center = 0.159 - 0.134 * j
            y = 0.156 + 0.067 * j
            rows = mirrored(
                [
                    (center - 0.302, y * 0.46, 1.546, 0.052 - j * 0.008),
                    (center - 0.274, y * 0.91, 1.353, 0.043 - j * 0.006),
                    (center - 0.153, y, 1.161, 0.033 - j * 0.005),
                    (center - 0.155, y + 0.028, 0.921 + 0.048 * j, 0.023),
                    (center - 0.292, y + 0.018, 0.603 + 0.071 * j, 0.015),
                    (center - 0.483, y - 0.067, 0.449 + 0.11 * j, 0.008),
                    (center - 0.561, y - 0.099, 0.421 + 0.147 * j, 0.001),
                ],
                s,
            )
            bones = []
            for i in range(len(rows) - 1):
                bones.append(
                    m.bone(
                        f"Feel{j}_{i}" + side, rows[i][:3], rows[i + 1][:3], bones[-1] if bones else "Mantle"
                    )
                )
            obj = m.tube(
                "Tendril",
                rows,
                bones[0],
                F.HIDE,
                n=10,
                steps=5,
                relief=lambda t, a: 1 + 0.061 * cos(49 * t * 3.14),
            )
            _, finish, param = m.parts[obj]
            import numpy as np

            m.parts[obj] = (
                chain(m, bones, [0.097] * 5)(np.array([v.co[:] for v in obj.data.vertices])),
                finish,
                param,
            )
            for i in range(2, 6):
                q = V(rows[i][:3])
                axis = (V(rows[i + 1][:3]) - V(rows[i - 1][:3])).normalized()
                m.ring(
                    "Signal band",
                    q,
                    axis,
                    rows[i][3] * 1.32,
                    0.014,
                    bones[i],
                    F.LUMEN if i % 2 else F.BRASS,
                    n=10,
                )
            m.tine(
                "Sting",
                [
                    (*(V(rows[5][:3]) + UP * 0.024), 0.012),
                    rows[6],
                    (*(V(rows[6][:3]) - X * 0.088 - UP * 0.032), 0.001),
                ],
                bones[5],
                F.NAIL,
                n=8,
            )


def build(m):
    trunk(m)
    optic(m)
    fins(m)
    tendrils(m)
