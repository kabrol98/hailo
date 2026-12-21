"""A walking cathedral of shell and hot, vascular membrane.

The final encounter owns its gait. Each leg is built at the standing pose
used by Colossus._animate, including the offset of the knee weak point.
"""

from math import cos, sin, tau
from forms import Finish as F
from mathutils import Vector as V
from tissue import UP, SIDES, mirrored


def body(m):
    root = m.bone("Root", (0, 0, 10), (3, 0, 10))
    with m.flesh("Engine mass", root, 10500, voxel=0.0055):
        m.tube(
            "Mantle",
            [
                (-7.88, 0, 11.49, 0.37, 0.52),
                (-6.69, 0, 11.52, 2.13, 1.79),
                (-4.61, 0, 10.94, 3.201, 2.71),
                (-2.58, 0, 10.74, 3.32, 2.64),
                (-0.03, 0, 10.36, 2.727, 2.387),
                (1.76, 0, 10.294, 2.924, 2.34),
                (3.77, 0, 10.172, 2.521, 1.998),
                (5.42, 0, 9.98, 1.29, 1.316),
            ],
            n=36,
            steps=5,
        )
        for s, _ in SIDES:
            for i in range(10):
                x = 4.125 - 1.074 * i
                w = 2.275 + 0.591 * sin(2.4 - 0.47 * i) ** 2
                m.tube(
                    "Oblique",
                    mirrored(
                        [
                            (x - 0.25, w - 0.57, 11.56, 0.29),
                            (x, w, 10.286, 0.463),
                            (x - 0.27, w - 0.235, 9.523, 0.53),
                            (x - 0.81, 1.411, 8.573, 0.451),
                            (x - 1, 0.719, 8.367, 0.23),
                        ],
                        s,
                    ),
                    n=12,
                    steps=4,
                )
        m.oval("Hatchery", (-2.43, 0, 8.771), (3.619, 1.715, 1.253), n=18)
    m.tine(
        "Sting",
        [
            (-5.63, 0, 11.428, 1.497),
            (-7.25, 0, 11.7, 0.961),
            (-8.85, 0, 11.023, 0.465),
            (-10.34, 0, 9.226, 0.04),
        ],
        root,
        F.SHELL,
        n=19,
        steps=5,
    )
    # Amber striations fall below the edge of each panel. Seen from the deck
    # these open into broad windows on the reactor as the hull turns over.
    for s, side in SIDES:
        for i in range(7):
            x = 4.52 - 1.533 * i
            z = 11.786 + 1.049 * sin(0.46 * i) + 0.137 * i
            w = 2.62 + 0.843 * sin(0.38 * i) - 0.69 * cos(0.72 * i) ** 4
            b = m.hinge("Valve" + str(i) + side, (x, 0.498 * s, z - 0.213), root)
            m.blade(
                "Interlocking valve",
                mirrored(
                    [
                        (x + 0.46, 0.056, z - 0.253, 0.391, 0.276),
                        (x, 0.823, z + 0.288, 1.171, 0.584),
                        (x - 0.34, w * 0.761, z + 0.042, 1.598, 0.684),
                        (x - 0.873, w + 0.069, z - 0.82, 1.278, 0.579),
                        (x - 2.015, w + 0.37, z - 1.9, 0.647, 0.276),
                        (x - 3.38, w + 0.28, z - 2.143, 0.018, 0.013),
                    ],
                    s,
                ),
                (0.25, 0.76 * s, 0.85),
                b,
                n=17,
                steps=4,
                thickness=0.203,
                ribs=5,
            )
            m.tine(
                "Keel",
                mirrored(
                    [
                        (x - 0.38, 0.956, z + 0.163, 0.43),
                        (x - 1.365, 1.169, z + 0.925, 0.424),
                        (x - 2.41, 1.216, z + 1.69, 0.258),
                        (x - 3.178, 1.419, z + 2.9 + 0.51 * sin(i * 1.75), 0.012),
                    ],
                    s,
                ),
                b,
                F.SHELL,
                n=13,
                steps=3,
            )
            m.tine(
                "Serration",
                mirrored(
                    [
                        (x - 0.356, w - 0.42, z - 0.49, 0.256),
                        (x - 1.04, w + 0.86, z + 0.16, 0.261),
                        (x - 1.812, w + 1.52, z + 1.492, 0.021),
                    ],
                    s,
                ),
                b,
                F.IVORY,
                n=11,
            )
            m.tube(
                "Mantle light",
                mirrored(
                    [
                        (x - 0.17, 1.23, z - 0.027, 0.336),
                        (x - 0.46, w - 0.04, z - 0.637, 0.471),
                        (x - 0.742, w + 0.112, z - 1.646, 0.399),
                        (x - 1.73, w - 0.014, z - 2.456, 0.071),
                    ],
                    s,
                ),
                root,
                F.AMBER,
                n=13,
                steps=4,
            )
        for i in range(8):
            x = 3.357 - i * 1.176
            w = 2.73 + 0.667 * sin(0.469 * i)
            m.blade(
                "Gilled belly",
                mirrored(
                    [
                        (x + 0.583, w - 0.26, 10.223, 0.329, 0.2),
                        (x, w + 0.085, 9.368, 0.756, 0.27),
                        (x - 0.12, w * 0.743, 8.585, 0.775, 0.41),
                        (x - 0.732, 1.031, 8.068, 0.523, 0.263),
                        (x - 1.321, 0.726, 7.759, 0.079, 0.04),
                    ],
                    s,
                ),
                (0.17, 0.48 * s, -0.8),
                root,
                F.RIDGE,
                thickness=0.155,
                n=12,
                steps=3,
            )
    vent = m.bone("Heart", (-1.909, 0, 8.435), (-1.909, 0, 7.75), root)
    for i in range(9):
        x = 3.16 - i * 0.942
        m.oval(
            "Ventricle",
            (x, 0, 8.313 - 0.226 * sin(i * 0.372)),
            (0.784, 1.168, 0.572 + 0.133 * sin(i * 0.385)),
            vent,
            F.AMBER,
            n=16,
        )


def face(m):
    skull = m.bone("Skull", (4.51, 0, 10.11), (7.52, 0, 9.96), "Root")
    jaw = m.bone("Jaw", (5.393, 0, 9.171), (7.77, 0, 8.563), skull)
    with m.flesh("Iron face", skull, 5148):
        m.oval("Skull", (5.763, 0, 10.031), (1.684, 1.65, 1.475), n=24, tilt=0.154)
        m.oval("Rostrum", (6.594, 0, 9.417), (1.16, 1.116, 0.733), n=18)
        for s, _ in SIDES:
            m.oval("Sling", (6.281, s * 1.176, 9.397), (0.839, 0.53, 0.741))
    m.oval("Mouth", (7.32, 0, 9.137), (0.416, 0.898, 0.564), skull, F.THROAT, n=23)
    m.tube(
        "Lower lip",
        [
            (5.21, 0, 9.343, 0.96, 0.61),
            (6.286, 0, 8.84, 1.165, 0.49),
            (7.216, 0, 8.64, 0.945, 0.32),
            (7.694, 0, 8.847, 0.373, 0.157),
        ],
        jaw,
        F.GUM,
        n=21,
        steps=5,
    )
    m.oval("Palate", (6.976, 0, 9.134), (0.526, 1.114, 0.712), skull, F.LIP, n=23)
    m.tube(
        "Tongue",
        [
            (5.896, 0, 9.061, 0.723, 0.222),
            (6.523, 0, 9.159, 0.849, 0.271),
            (7.134, 0, 9.018, 0.652, 0.201),
            (7.588, 0, 9.031, 0.367, 0.081),
        ],
        jaw,
        F.GUM,
        n=19,
        steps=5,
    )
    for i in range(4):
        x = 6.718 + i * 0.167
        m.tube(
            "Transverse ridge",
            [(x, -0.581, 9.136, 0.045), (x - 0.098, 0, 9.382 - 0.081 * i, 0.056), (x, 0.581, 9.136, 0.045)],
            jaw,
            F.LIP,
            n=11,
            steps=5,
        )
    for s, side in SIDES:
        for j in range(6):
            t = j / 5
            x = 7.707 - 0.555 * t * t
            y = 0.089 + 0.847 * t
            for direction, b, z in ((1, jaw, 8.665), (-1, skull, 9.539)):
                m.tine(
                    "Ripper",
                    mirrored(
                        [
                            (x - 0.14, y, z - direction * 0.117, 0.115),
                            (x + 0.125, y, z + direction * 0.192, 0.081),
                            (x + 0.071, y - 0.072, z + direction * (0.46 + 0.141 * cos(j * 2)), 0.006),
                        ],
                        s,
                    ),
                    b,
                    n=9,
                )
        m.tine(
            "Fang",
            mirrored(
                [
                    (7.32, 0.881, 9.731, 0.29),
                    (7.671, 0.965, 9.318, 0.216),
                    (7.903, 0.892, 8.93, 0.137),
                    (7.769, 0.701, 8.461, 0.008),
                ],
                s,
            ),
            skull,
            F.IVORY,
            n=14,
            steps=4,
        )
        hinge = m.hinge("Mandible" + side, (6.089, 1.278 * s, 9.39), skull)
        m.tine(
            "Shear",
            mirrored(
                [
                    (5.957, 1.134, 9.578, 0.632),
                    (7.017, 1.488, 9.128, 0.534),
                    (8.467, 1.637, 8.557, 0.316),
                    (9.402, 1.656, 8.517, 0.171),
                    (9.934, 1.241, 8.979, 0.014),
                ],
                s,
            ),
            hinge,
            n=19,
            steps=5,
        )
        m.blade(
            "Cheek",
            mirrored(
                [
                    (5.321, 1.1, 10.472, 0.377, 0.226),
                    (6.115, 1.49, 10.483, 0.609, 0.29),
                    (6.079, 1.839, 9.34, 0.685, 0.271),
                    (5.642, 1.677, 8.151, 0.026, 0.037),
                ],
                s,
            ),
            (0, s, 0.084),
            skull,
            thickness=0.128,
            n=15,
        )
        m.blade(
            "Visor",
            mirrored(
                [
                    (4.352, 0.188, 11.09, 0.67, 0.232),
                    (5.312, 0.524, 11.821, 1.14, 0.55),
                    (6.72, 0.735, 11.343, 0.976, 0.462),
                    (7.317, 0.482, 10.784, 0.559, 0.29),
                    (7.926, 0.056, 10.23, 0.061, 0.049),
                ],
                s,
            ),
            (0.65, 0.214 * s, 0.913),
            skull,
            thickness=0.151,
            n=19,
        )
        m.tine(
            "Antenna",
            mirrored(
                [
                    (5.527, 1.19, 11.414, 0.43),
                    (5.978, 1.874, 12.247, 0.391),
                    (5.536, 2.27, 13.445, 0.204),
                    (4.569, 2.39, 14.374, 0.017),
                ],
                s,
            ),
            skull,
            F.SHELL,
            n=14,
            steps=5,
        )
        for j, (x, y, z, r) in enumerate(
            (
                (7.285, 0.595, 10.179, 0.36),
                (7.038, 1.154, 10.587, 0.241),
                (7.054, 1.098, 9.859, 0.208),
                (6.741, 1.412, 10.277, 0.164),
            )
        ):
            m.eye_set(str(j) + side, (x, y * s, z), (0.9, y * s * 0.49, -0.245), r, skull, not j)


def leg(m, i):
    s = 1 if i % 2 == 0 else -1
    p = V((3.2, 2.6 * s, 9.4) if i < 2 else (-3.4, 2.8 * s, 9.4))
    f = V((8, 9.5 * s, 0) if i < 2 else (-8, 10 * s, 0))
    d = V((f.x - p.x, f.y - p.y, 0)).normalized()
    tangent = UP.cross(d)
    k = p.lerp(f, 0.38) + 1.2 * d + 4.5 * UP
    a = f + 1.2 * UP
    femur = m.bone(f"Upper{i}", p, k, "Root")
    # Keep the links siblings. Runtime length changes must not shear the
    # child when a damaged knee folds across a differently scaled axis.
    shin = m.bone(f"Lower{i}", k, a, "Root")
    claw = m.bone(f"Foot{i}", a, f, "Root")
    m.oval("Hip socket", p, (1.246, 1.39, 1.257), femur, F.LIP, n=17)
    m.tube(
        "Elevator",
        [
            (*p, 1.281),
            (*(p.lerp(k, 0.348) + 0.241 * UP), 1.122),
            (*(p.lerp(k, 0.72) + 0.207 * UP), 0.787),
            (*k, 0.684),
        ],
        femur,
        n=19,
        steps=5,
    )
    for t in (0, 0.42):
        q = p.lerp(k, t)
        m.blade(
            "Cowl",
            [
                (*(q + 0.76 * UP - 0.73 * d), 0.785, 0.47),
                (*(q + 1.042 * UP + 0.37 * d), 1.553, 0.693),
                (*(q + 1.36 * UP + 1.221 * d), 1.171, 0.431),
                (*(q + 1.735 * UP + 2.42 * d), 0.06, 0.026),
            ],
            UP,
            femur,
            thickness=0.168,
            n=15,
        )
    m.tube(
        "Extensor",
        [
            (*k, 0.866),
            (*(k.lerp(a, 0.238) + d * 0.689), 1.036),
            (*(k.lerp(a, 0.462) + d * 0.84), 0.741),
            (*(k.lerp(a, 0.792) + d * 0.309), 0.445),
            (*a, 0.497),
        ],
        shin,
        n=19,
        steps=5,
    )
    for b in (-1, 1):
        m.tube(
            "Flexor",
            [
                (*(k + 0.418 * tangent * b), 0.257),
                (*(k.lerp(a, 0.24) + tangent * 0.807 * b), 0.41),
                (*(k.lerp(a, 0.51) + tangent * 0.609 * b), 0.245),
                (*(a + 0.23 * b * tangent), 0.182),
            ],
            shin,
            F.LIP,
            n=12,
            steps=4,
        )
        m.blade(
            "Shin guard",
            [
                (*(k.lerp(a, t) + r * d + y * tangent * b), w, h)
                for t, r, y, w, h in (
                    (0.054, 1.029, 0.073, 0.227, 0.192),
                    (0.231, 1.487, 0.413, 1.045, 0.449),
                    (0.468, 1.26, 0.42, 0.761, 0.431),
                    (0.69, 0.79, 0.307, 0.402, 0.236),
                    (0.86, 0.614, 0.261, 0.011, 0.03),
                )
            ],
            d + 0.92 * tangent * b,
            shin,
            thickness=0.154,
            n=15,
        )
        for j in range(3):
            u = k.lerp(a, 0.236 + 0.149 * j) + b * 0.69 * tangent + d * 1.079
            m.tine(
                "Scythe",
                [
                    (*u, 0.31),
                    (*(u + b * tangent * 0.525 + 0.51 * UP + d * 0.119), 0.235),
                    (*(u + b * tangent * 1.164 + UP * (1.83 - 0.257 * j) - d * 0.32), 0.016),
                ],
                shin,
                F.SHELL,
                n=11,
            )
    m.tine(
        "Fetlock",
        [(*(a + (k - a) * 0.193), 0.443), (*(a + UP * 0.778), 0.682), (*a, 0.67)],
        shin,
        F.SHELL,
        n=15,
        steps=3,
    )
    m.oval("Heel", a, (0.809, 0.87, 0.952), claw, F.SHELL, n=15)
    for j in range(3):
        v = d * cos(j * tau / 3) + tangent * sin(j * tau / 3)
        m.tine(
            "Talon",
            [
                (*(a + 0.207 * v), 0.527),
                (*(f + v * 0.745 + 0.75 * UP), 0.466),
                (*(f + v * 1.15 + 0.34 * UP), 0.288),
                (*(f + v * 1.284 - 0.117 * UP), 0.024),
            ],
            claw,
            F.IVORY,
            n=13,
            steps=4,
        )
    joint = m.attachment(f"Knee{i}", k, femur)
    m.oval("Nerve cluster", k, (1.174,) * 3, joint, F.AMBER, n=29)
    for j in range(7):
        v = V((cos(j * tau / 7), sin(j * tau / 7), 0))
        m.tine(
            "Clasp",
            [
                (*(k + 0.52 * v - 0.94 * UP), 0.204),
                (*(k + v * 1.048 - 0.487 * UP), 0.17),
                (*(k + v * 1.188 + 0.09 * UP), 0.127),
                (*(k + v * 1.009 + UP * 0.692), 0.024),
            ],
            joint,
            F.RIDGE,
            n=10,
            steps=3,
        )


def build(m):
    body(m)
    face(m)
    for j in range(4):
        leg(m, j)
