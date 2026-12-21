"""The Lancer Spire. An open-air resonator grown around a two-storey heart."""

from math import cos, sin, tau

from forms import Finish as F
from mathutils import Vector as V
from tissue import UP


def radial(a):
    return V((cos(a), sin(a), 0))


def polar(axis, *points):
    return [(*(axis * r + UP * z), *shape) for r, z, *shape in points]


def plinth(m):
    root = m.bone("Root", (0, 0, 1.2), (0, 0, 5))
    # The crown is supported by tendons hidden in the heart, deliberately
    # narrower than its collider. A clear shot when the armour folds away.
    with m.flesh("Water stores", root, 4920, voxel=0.0054):
        m.tube(
            "Tap root",
            [
                (0, 0, 0.32, 1.49),
                (0, 0, 1.4, 2.24),
                (0, 0, 2.77, 1.93),
                (0, 0, 4.52, 1.61),
                (0, 0, 5, 1.34),
                (0, 0, 5.18, 0.64),
                (0, 0, 6.27, 0.29),
                (0, 0, 7.48, 0.55),
                (0, 0, 7.67, 1.45),
                (0, 0, 8.7, 1.27),
                (0, 0, 10.8, 0.92),
                (0, 0, 12.93, 0.68),
                (0, 0, 13.86, 0.49),
            ],
            n=30,
        )
        for j in range(9):
            d = radial(tau * j / 9)
            m.tube(
                "Brace",
                polar(
                    d,
                    (1.3, 3.7, 0.45),
                    (1.1, 2.6, 0.93),
                    (2.3, 1.4, 0.66),
                    (3.6 + 0.63 * cos(j * 7), 1, 0.39),
                    (4.26 + 0.77 * cos(j * 7), -0.07, 0.28),
                ),
                n=11,
            )
    for j in range(9):
        d = radial(tau * j / 9)
        l = cos(j * 7)
        m.blade(
            "Cistern",
            polar(
                d,
                (1.15, 4.8, 0.19, 0.11),
                (1.65, 3.65, 0.65, 0.29),
                (2, 2.02, 0.88, 0.48),
                (2.76, 1.78, 0.6, 0.35),
                (3.6 + 0.63 * l, 1.32, 0.265, 0.145),
                (4.74 + 0.77 * l, 0.07, 0.008, 0.02),
            ),
            d + 0.65 * UP,
            root,
            thickness=0.124,
            n=12,
            steps=3,
        )
        m.tine(
            "Skirt spur",
            polar(
                d, (1.83, 2.33, 0.35), (2.4, 2.68, 0.31), (2.73, 3.1, 0.155), (2.89, 3.91 + 0.4 * l, 0.012)
            ),
            root,
            F.SHELL,
            n=11,
        )
        d = radial(tau * (j + 0.5) / 9)
        m.tube(
            "Tight tendon",
            polar(d, (1.45, 4.85, 0.095), (1.86, 3.42, 0.155), (2.18, 2.05, 0.116), (2.9, 1.42, 0.045)),
            root,
            F.LIP,
            n=8,
        )
    for z, r in ((4.94, 1.63), (7.62, 1.425)):
        m.ring("Coronary", UP * z, UP, r, 0.264, root, F.LIP, 36)
        m.ring(
            "Studded shelf", UP * (z - 0.194 if z < 6 else z + 0.188), UP, r * 1.04, 0.24, root, F.SHELL, 36
        )
    for j in range(8):
        d = radial(j * tau / 8)
        m.blade(
            "Flank rib",
            polar(
                d,
                (1.03, 7.76, 0.27, 0.07),
                (1.34, 8.21, 0.576, 0.34),
                (1.15, 9.55, 0.506, 0.19),
                (0.93, 11.1, 0.334, 0.132),
                (0.592, 12.57, 0.26, 0.21),
                (1, 13.52, 0.058, 0.073),
            ),
            d,
            root,
            thickness=0.114,
            n=12,
            steps=3,
        )
        for r, z, h in [(1.33, 8.55, 1.62), (0.953, 10.25, 1.35)]:
            m.tine(
                "Spine",
                polar(
                    d,
                    (r - 0.33, z, 0.23),
                    (r + 0.126, z, 0.251),
                    (r + 0.56, z + 0.29, 0.145),
                    (r + 1, z + h + 0.24 * sin(j * 3), 0.013),
                ),
                root,
                F.SHELL,
                n=11,
            )
        for k in range(5):
            m.oval(
                "Subdermal node",
                d * (1.546 - 0.073 * k) + UP * (8.995 + 0.313 * k),
                (0.107 - 0.009 * k,) * 3,
                root,
                F.BRASS,
                n=9,
            )
        d = radial((j + 0.5) * tau / 8)
        m.tube(
            "High nerve",
            polar(d, (1.28, 7.89, 0.052), (1.22, 8.8, 0.084), (0.89, 10.69, 0.079), (0.71, 12.6, 0.014)),
            root,
            F.LUMEN,
            n=8,
        )


def heart(m):
    p = UP * 6.3
    heart = m.bone("Heart", p, UP * 7.35, "Root")
    m.oval("Furnace", p, (1.25,) * 3, heart, F.AMBER, n=44)
    for j in range(8):
        d = radial(j * tau / 8)
        b = UP.cross(d)
        for s in (-1, 1):
            m.tube(
                "Vein",
                [
                    (*(d * 0.392 + UP * 5.12), 0.094),
                    (*(d * 0.984 + UP * 5.52), 0.069),
                    (*(d * 1.215 + UP * 5.97 + b * 0.13 * s), 0.045),
                    (*(d * 1.18 + UP * 6.4 + b * 0.38 * s), 0.006),
                ],
                heart,
                F.LIP,
                n=8,
            )
        plate = m.bone("Petal" + str(j), d * 1.444 + UP * 5.06, d * 1.592 + UP * 7.7, "Root")
        m.oval("Hinge", d * 1.38 + UP * 5.107, (0.37, 0.37, 0.25), plate, F.LIP)
        m.blade(
            "Cuirass",
            polar(
                d,
                (1.165, 4.96, 0.38, 0.12),
                (1.481, 5.39, 0.66, 0.23),
                (1.49, 6.33, 0.831, 0.45),
                (1.432, 7.29, 0.675, 0.253),
                (1.59, 7.9, 0.457, 0.21),
                (1.84, 8.53 + 0.24 * sin(j * 5), 0.01, 0.015),
            ),
            d,
            plate,
            thickness=0.15,
            n=19,
            ribs=5,
        )
        m.tine(
            "Hook",
            polar(d, (1.61, 5.49, 0.192), (1.931, 6.347, 0.157), (1.96, 6.995, 0.117), (2.17, 7.568, 0.018)),
            plate,
            F.IVORY,
            n=11,
        )
        for s in (-1, 1):
            m.oval("Knot", d * 1.749 + b * s * 0.368 + UP * 5.851, (0.106,) * 3, plate, F.BRASS, n=10)
            m.tube(
                "Enamel piping",
                [
                    (*(d * 1.79 + b * s * 0.367 + UP * 5.91), 0.056),
                    (*(d * 1.861 + b * s * 0.351 + UP * 6.246), 0.05),
                    (*(d * 1.79 + b * s * 0.373 + UP * 6.68), 0.041),
                    (*(d * 1.665 + b * s * 0.311 + UP * 7.36), 0.008),
                ],
                plate,
                F.BRASS,
                n=8,
            )


def lantern(m):
    # The focused light comes from the sphere between the prongs, rather
    # than the tip. Leave space for both rays in the last phase.
    bulb = m.bone("Lens", UP * 14.6, UP * 15.12, "Root")
    m.oval("Arc", UP * 14.6, (0.67, 0.67, 0.735), bulb, F.LUMEN, n=30)
    m.ring("Gimbal", UP * 14.37, UP, 0.747, 0.094, bulb, F.BRASS, n=32, bore=0.87)
    m.lathe(
        "Collector",
        [
            (-1.3, 0.47),
            (-0.52, 0.734),
            (-0.3, 0.75),
            (-0.24, 0.93),
            (-0.17, 0.91),
            (-0.03, 0.522),
            (0.09, 0.604),
            (0.21, 0.55),
            (0.244, 0.39),
            (-0.644, 0.315),
        ],
        "Root",
        F.BRASS,
        UP * 13.696,
        axis=UP,
        n=36,
        flutes=9,
        depth=0.09,
    )
    for j in range(9):
        a = j * tau / 9
        d = radial(a)
        h = 16.62 if j % 3 == 0 else 15.07 + 0.28 * cos(j * 7)
        q = m.bone("Prong" + str(j), d * 0.46 + UP * 12.13, d * 1.16 + UP * 14, "Root")
        m.blade(
            "Halo",
            polar(
                d,
                (0.532, 11.921, 0.128, 0.073),
                (0.635, 12.86, 0.345, 0.18),
                (1.08, 13.67, 0.431, 0.296),
                (1.42, 14.68, 0.239, 0.211),
                (1.935 if j % 3 else 1.17, h, 0.009, 0.012),
            ),
            d,
            q,
            thickness=0.113,
            n=13,
        )
        m.tine(
            "Gold tip",
            polar(
                d, (1.257, 14.43, 0.114), (1.351, 14.74, 0.142), (1.935 if j % 3 else 1.17, h + 0.31, 0.003)
            ),
            q,
            F.IVORY,
            n=9,
        )
        m.tube(
            "Ion rail",
            polar(
                d, (0.67, 12.51, 0.03), (0.987, 13.148, 0.055), (1.31, 13.731, 0.069), (1.465, 14.29, 0.019)
            ),
            q,
            F.LUMEN,
            n=8,
        )


def pylon(m):
    p = V((-2.93, 3.44, 0))
    joint = m.attachment("Pylon", p, "Root")
    m.tine(
        "Obelisk",
        [(*p, 0.657), (*(p + UP * 0.76), 0.58), (*(p + UP * 2.34), 0.37), (*(p + UP * 3.46), 0.34)],
        joint,
        F.SHELL,
        n=17,
    )
    for i in range(5):
        d = radial(tau * i / 5)
        m.blade(
            "Yoke",
            [
                (*(p + d * r + UP * z), w, h)
                for r, z, w, h in (
                    (0.91, 0.03, 0.18, 0.123),
                    (0.565, 0.84, 0.304, 0.134),
                    (0.245, 2.49, 0.202, 0.115),
                    (0.392, 3.35, 0.273, 0.151),
                    (0.697, 3.941, 0.121, 0.107),
                    (0.691, 4.61, 0.007, 0.008),
                )
            ],
            d,
            joint,
            thickness=0.064,
            n=10,
            steps=3,
        )
    m.ring("Mount", p + UP * 3.375, UP, 0.44, 0.227, joint, F.BRASS, n=15, bore=0.31)
    p += UP * 4.2
    q = m.attachment("Crystal", p, "Root")
    m.lathe(
        "Shard",
        [(-0.755, 0.007), (-0.051, 0.458), (0.124, 0.427), (0.76, 0.009)],
        q,
        F.AMBER,
        p,
        axis=UP,
        n=8,
    )
    m.ring("Collar", p, UP, 0.498, 0.112, q, F.BRASS, n=8, bore=0.81)


def build(m):
    plinth(m)
    heart(m)
    lantern(m)
    pylon(m)
