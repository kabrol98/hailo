"""Frost siege form. A four-bore dorsal battery and four removable ice keystones."""

from math import cos, sin, tau

import cragback
from forms import Finish as F
from mathutils import Vector as V
from tissue import X, Y, UP, SIDES, mirrored


def crystal(m, p, axis, r, joint, finish=F.RIDGE):
    # A splinter of hard chitin. Sharp prismatic faces between rough
    # fractures contrast with the soft, fluted carapace.
    a = V(p)
    v = V(axis)
    d = v.normalized()
    u = d.orthogonal().normalized()
    w = d.cross(u)
    verts, faces, uv = [], [], []
    for j, (h, width, twist) in enumerate(
        ((0, 0.87, 0), (0.42, 1, 0.15), (0.774, 0.71, 0.269), (1, 0.021, 0.61))
    ):
        for i in range(6):
            theta = tau * i / 6 + twist
            t = h + sin(5.371 * i) * (0.098 if j == 2 else 0.0)
            verts.append(a + v * t + r * width * (cos(theta) * u + sin(theta) * w))
            uv.append((t, cos(theta), 1 if j == 3 else 0.17))
            if j:
                k = 6 * (j - 1) + i
                b = 6 * (j - 1) + (i + 1) % 6
                faces.append((k, b, b + 6, k + 6))
    faces.extend([tuple(reversed(range(6))), tuple(range(18, 24))])
    gem = m.mesh("Cleavage", verts, faces, joint, finish, uv)
    gem.data.polygons.foreach_set("use_smooth", [False] * len(gem.data.polygons))


def shell(m, s, j):
    # The two exposed pairs are keyed to PLATE_SPOTS in the boss script.
    # Morphology and all release coordinates share the Bulwark's 1.6x scale.
    if j == 0:
        x, y, z, r = 1.05, 0.62, 2.95, 0.55
    else:
        x, y, z, r = 0.15, 1.6, 3.6, 0.62
    k = str(j * 2 + int(s < 0))
    a = V((x, y * s, z)) / 1.6
    r /= 1.6
    g = m.attachment("Plate" + k, a, "Thorax")
    center = a - X * 0.075
    core = m.attachment("Core" + k, center, "Thorax")
    offset = a - X * 0.38 * r
    # Soft interior visible after the mineral shell shatters.
    m.oval("Heart", center, (r * 0.64, r * 0.575, r * 0.592), core, F.AMBER, n=24)
    m.ring("Rupture", center + X * 0.116, X, 0.445 * r, 0.047, core, F.LIP, n=21, bore=0.91)
    for i in range(8):
        t = tau * (i + 0.5) / 8
        d = UP * cos(t) + Y * sin(t)
        side = d.cross(X)
        m.tine(
            "Sinew",
            [
                (*(center + d * rad * r + X * f * r + side * q * r), w * r)
                for rad, f, q, w in [
                    (0.592, -0.326, 0, 0.143),
                    (0.551, 0.112, 0.057, 0.119),
                    (0.416, 0.422, 0.161, 0.064),
                    (0.278, 0.543, 0.142, 0.025),
                ]
            ],
            core,
            F.GUM,
            n=9,
        )
        m.tine(
            "Serration",
            [
                (*(offset + X * f * r + d * a1 * r), w * r)
                for f, a1, w in [
                    (-0.437, 0.371, 0.211),
                    (-0.102, 0.791, 0.159),
                    (0.228, 0.921, 0.092),
                    (0.413, 0.688, 0.006),
                ]
            ],
            "Thorax",
            F.IVORY,
            n=9,
            steps=3,
        )
    # A shield with three dovetailed lamellae and exposed pale seams. Keep
    # the buckles proud of the neighbouring forearm and tusks.
    m.oval("Glacier", a, (0.61 * r, 0.951 * r, 0.89 * r), g, F.RIDGE, n=20)
    for i in range(3):
        q = a + UP * (0.32 - 0.33 * i) * r
        m.blade(
            "Ice armour",
            [
                (*(q + X * f * r + UP * h * r + Y * dy * s * r), w * r, e * r)
                for f, h, dy, w, e in [
                    (-0.19, 0.684, 0.0, 0.079, 0.045),
                    (0.267, 0.377, 0.053, 0.893, 0.217),
                    (0.512, -0.033, 0.064, 0.981, 0.317),
                    (0.544, -0.259, 0.147, 0.661, 0.234),
                    (0.651, -0.753, 0.271, 0.029, 0.021),
                ]
            ],
            (1, s * 0.103, 0.351),
            g,
            n=15,
            steps=4,
            thickness=0.073,
            ribs=5,
        )
        for l in (-1, 1):
            m.tine(
                "Suture",
                [
                    (*(q + X * f * r + UP * h * r + Y * l * dy * r), w * r)
                    for f, h, dy, w in [
                        (0.627, 0.158, 0.211, 0.039),
                        (0.705, -0.012, 0.404, 0.041),
                        (0.629, -0.164, 0.709, 0.017),
                    ]
                ],
                g,
                F.LUMEN,
                n=8,
            )
    for i in range(4):
        q = a + Y * s * r * (0.473 + 0.17 * i)
        crystal(m, q, (0.118 + 0.025 * i, 0.125 * s, 0.224 + 0.151 * j + 0.151 * cos(i)), 0.077, g)
    m.ring("Bolt", a + X * r * 0.797, X, 0.213 * r, 0.051, g, F.BRASS, n=8, bore=0.667)
    m.oval("Induction tell", a + X * r * 0.855, (0.038, 0.13 * r, 0.13 * r), g, F.LUMEN, n=12)


def battery(m):
    # Elevate the whole raft first. The pressure sleeves run on their own slide.
    o = V((-0.279, 0, 2.352))
    m.bone("Cradle", o, o + X * 0.164, "Thorax")
    m.bone("Barrel", o + X * 0.164, o + X * 0.563, "Cradle")
    for s, side in SIDES:
        m.tube(
            "Hydraulic support",
            mirrored(
                [
                    (-0.562, 0.306, 1.957, 0.123),
                    (-0.521, 0.409, 2.207, 0.184),
                    (-0.352, 0.414, 2.433, 0.166),
                    (-0.191, 0.389, 2.413, 0.095),
                ],
                s,
            ),
            "Thorax",
            F.STEEL,
            n=17,
        )
        for j in range(2):
            p = V((-0.366 - 0.103 * j, s * (0.526 - 0.314 * j), 2.468 + 0.216 * j))
            d = V((0.685, 0.084 * s, 0.747)).normalized()
            m.tube(
                "Ice mortar",
                [
                    (*(p + d * t), r)
                    for t, r in [(-0.287, 0.158), (-0.084, 0.203), (0.082, 0.18), (0.269, 0.139)]
                ],
                "Cradle",
                F.STEEL,
                n=20,
                steps=3,
            )
            m.lathe(
                "Wells",
                [
                    (0.157, 0.147),
                    (0.173, 0.169),
                    (0.43, 0.15),
                    (0.451, 0.139),
                    (0.453, 0.093),
                    (0.398, 0.077),
                    (0.164, 0.073),
                ],
                "Barrel",
                F.STEEL,
                p,
                axis=d,
                n=20,
                depth=0.006,
                flutes=8,
            )
            m.ring("Collar", p + d * 0.39, d, 0.161, 0.038, "Barrel", F.BRASS, bore=0.887)
            m.ring("Choke", p + d * 0.356, d, 0.106, 0.067, "Barrel", F.AMBER, bore=0.134)
            m.ring("Coolant", p + d * 0.146, d, 0.183, 0.044, "Cradle", F.LUMEN, bore=0.872)
            for i in range(4):
                v = Y * cos(i * tau / 4) + Y.cross(d) * sin(i * tau / 4)
                crystal(m, p + v * 0.164 - d * 0.18, d * 0.306 + v * 0.08, 0.051, "Cradle")
            m.cable(
                "Circulation",
                [
                    (*(p - d * 0.191), 0.036),
                    (-0.723, s * (0.519 - j * 0.28), 2.386, 0.041),
                    (-0.737, 0.452 * s, 2.117, 0.027),
                    (-0.515, 0.502 * s, 1.812, 0.033),
                ],
                "Thorax",
            )


def build(m):
    cragback.build(m)
    battery(m)
    for s, side in SIDES:
        for j in range(2):
            shell(m, s, j)
        for i in range(4):
            p = V((0.37 - 0.113 * i, 0.137 * s, 2.293 + 0.021 * i))
            crystal(m, p, (-0.137 - 0.052 * i, (0.104 + i * 0.039) * s, 0.376 + 0.077 * i), 0.103, "Skull")
            p = V((0.512 - 0.077 * i, (0.784 + 0.073 * i) * s, 0.916 + 0.127 * i))
            crystal(m, p, (-0.341 - 0.043 * i, 0.279 * s, 0.127 + 0.047 * i), 0.102, "Forearm" + side)
        for i in range(6):
            p = V((-0.318 - 0.073 * i, (0.727 + 0.035 * i) * s, 2.352 - 0.076 * i))
            crystal(
                m, p, (-0.242 - 0.085 * i, s * (0.249 + 0.012 * i), 0.563 - 0.043 * i), 0.135, "Mantle" + side
            )
        for i in range(7):
            p = V((0.651 - 0.059 * i, (0.133 + 0.026 * i) * s, 1.989 + 0.051 * sin(i)))
            crystal(m, p, (0.011, 0.041 * s, -0.206 - 0.061 * sin(i * 1.37)), 0.043, "Jaw", F.IVORY)
        for i in range(4):
            p = V((0.33 - 0.035 * i, s * (0.437 + 0.048 * i), 0.619 - 0.066 * i))
            crystal(m, p, (-0.04, 0.17 * s, 0.144), 0.081, "Shin" + side)

    # Lift the brow above the two forward targets. A longer collar supports
    # the heavier skull and gives the head room to turn between the plates.
    anchor = V((0.304, 0, 2.171))

    def skull_point(p):
        return anchor + (p - anchor) * 1.185 + V((0.165, 0, 0.119))

    crown = {"Skull"}
    for bone, (a, b, parent) in m.bones.items():
        if parent in crown:
            m.bones[bone] = skull_point(a), skull_point(b), parent
            crown.add(bone)
    for obj, (weight, _, _) in m.parts.items():
        if isinstance(weight, str) and weight in crown:
            for v in obj.data.vertices:
                v.co = skull_point(v.co)
            obj.data.update()
    for eye, (p, d, r, b) in m.eye.items():
        m.eye[eye] = skull_point(p), d, 1.185 * r, b
    m.tube(
        "Collar",
        [
            (0.028, 0, 2.098, 0.354, 0.293),
            (0.202, 0, 2.207, 0.36, 0.261),
            (0.442, 0, 2.289, 0.294, 0.244),
            (0.58, 0, 2.25, 0.197, 0.166),
        ],
        "Neck",
        n=20,
        steps=5,
    )
    for s, side in SIDES:
        for i in range(3):
            m.tine(
                "Mane",
                mirrored(
                    [
                        (0.277, 0.179, 2.317 - i * 0.092, 0.114),
                        (0.131, 0.364, 2.414 - i * 0.103, 0.087),
                        (-0.14, 0.419, 2.423 - 0.123 * i, 0.012),
                    ],
                    s,
                ),
                "Neck",
                F.SHELL,
                n=12,
            )
        for i in range(4):
            z = 1.633 + i * 0.135
            m.blade(
                "Sliding collar",
                mirrored(
                    [
                        (0.174, 0.292, z + 0.074, 0.09, 0.08),
                        (0.127, 0.518, z + 0.177, 0.239, 0.114),
                        (0.006, 0.735, z + 0.048, 0.27, 0.172),
                        (-0.139, 0.901, z - 0.224, 0.083, 0.078),
                        (-0.19, 0.934, z - 0.315, 0.009, 0.013),
                    ],
                    s,
                ),
                (0.49, 0.86 * s, 0.17),
                "Mantle" + side,
                thickness=0.077,
                n=13,
                steps=3,
            )
        m.oval("Scapula", (0.031, 0.589 * s, 1.785), (0.331, 0.362, 0.427), "Mantle" + side, F.HIDE, n=20)
        m.ring(
            "Swivel",
            (0.146, 0.842 * s, 1.802),
            (0.644, 0.951 * s, 0.033),
            0.213,
            0.129,
            "Mantle" + side,
            F.STEEL,
            n=19,
        )
