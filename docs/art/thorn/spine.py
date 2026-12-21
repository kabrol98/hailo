"""The Spine. A climbing parasite with a feeding organ on every landing."""

from math import cos, sin, tau
from forms import Finish as F
from mathutils import Vector as V
from tissue import X, Y, UP, SIDES, chain

CORE = V((-3, -4, 21.4))


def center(z):
    return V((-1.6 * cos(z * 0.45), -10 - 0.5 * sin(z * 0.7), z))


def direction(a):
    return V((cos(a), sin(a), 0))


def trunk(m):
    m.bone("Root", center(0), center(2))
    # Fixed anchors at the three floors, independently flexing limbs.
    with m.flesh("Tap root", "Root", 6950, voxel=0.0042):
        m.tube("Spinal cord", [(*center(j - 0.5), 1.29 - 0.03 * j) for j in range(25)], n=22)
        for i in range(7):
            a = i * tau / 7
            d = direction(a)
            m.tube(
                "Toe",
                [
                    (*center(2.41), 0.641),
                    (*(center(1.2) + d * 1.02), 0.484),
                    (*(center(0.34) + d * 2.07), 0.33),
                    (*(center(-0.4) + d * 3.227), 0.144),
                ],
                n=11,
            )
    for j in range(17):
        z = j * 1.302 + 1.024
        r = 1.28 - 0.03 * z
        p = center(z)
        for i in range(4):
            a = -0.592 + i * 1.398 + 0.147 * sin(z * 0.78)
            d = direction(a)
            m.blade(
                "Vertebra",
                [
                    (*(center(z + dz) + r * w * d), width * r, h * r)
                    for dz, w, width, h in (
                        (-0.94, 0.65, 0.264, 0.143),
                        (-0.31, 0.84, 0.957, 0.327),
                        (0.318, 0.98, 0.824, 0.329),
                        (0.85, 1.34, 0.385, 0.217),
                        (1.759, 1.731, 0.014, 0.014),
                    )
                ],
                d,
                "Root",
                thickness=0.121,
                n=11,
                steps=2,
            )
            if i != 1 and (i + j) % 2:
                m.tine(
                    "Spinal process",
                    [
                        (*(p + d * r), 0.281),
                        (*(p + 1.64 * d * r + 0.21 * UP), 0.252),
                        (*(p + 2.23 * d * r + 0.74 * UP), 0.159),
                        (*(p + 2.37 * d * r + 1.705 * UP), 0.013),
                    ],
                    "Root",
                    F.IVORY,
                    n=10,
                )
    for i in range(5):
        m.tube(
            "Feeder",
            [
                (*(center(j * 0.659) + direction(i * tau / 5 + 0.27 * j) * (1.27 - 0.02 * j)), 0.117)
                for j in range(36)
            ],
            "Root",
            F.LUMEN if i % 2 else F.LIP,
            n=8,
        )


def bulb(m, i):
    z = 5 + i * 5
    socket = V((0, -6, z + 0.9))
    b = center(z + 3.8)
    elbow = V((0, -6.6, z + 3.4))
    arm = m.bone(f"Arm{i}", b, elbow, "Root")
    claw = m.bone(f"Claw{i}", elbow, socket, arm)
    m.tube(
        "Arch",
        [(*b, 0.628), (*(b.lerp(elbow, 0.566) + 0.197 * UP), 0.468), (*elbow, 0.489)],
        arm,
        n=17,
        steps=4,
    )
    m.tube(
        "Hook",
        [
            (*elbow, 0.477),
            (*(elbow.lerp(socket, 0.291) + 0.15 * Y), 0.449),
            (*(socket - 0.298 * Y + 0.389 * UP), 0.353),
            (*socket, 0.173),
        ],
        claw,
        n=16,
        steps=4,
    )
    for s, _ in SIDES:
        m.blade(
            "Suspensor",
            [
                (*(b + X * 0.32 * s - UP * 0.1), 0.307, 0.161),
                (*(b.lerp(elbow, 0.427) + X * 0.379 * s), 0.623, 0.224),
                (*(elbow + X * 0.353 * s), 0.407, 0.168),
                (*(elbow + 0.298 * Y + X * 0.396 * s - 0.616 * UP), 0.023, 0.013),
            ],
            (0.86 * s, 0.12, 0.381),
            arm,
            thickness=0.108,
            n=13,
        )
        m.tine(
            "Clavicle",
            [
                (*(elbow + 0.241 * s * X), 0.188),
                (*(elbow + X * 0.53 * s - 0.671 * UP), 0.226),
                (*(socket + X * 0.866 * s + UP * 1.061), 0.15),
                (*(socket + 0.9 * s * X + UP * 0.369 + 0.369 * Y), 0.012),
            ],
            claw,
            F.SHELL,
            n=13,
            steps=4,
        )
        m.tube(
            "Nerve",
            [
                (*(b + X * 0.419 * s), 0.117),
                (*(b.lerp(elbow, 0.55) + 0.493 * s * X - 0.199 * UP), 0.072),
                (*(elbow + X * 0.32 * s - UP * 0.351), 0.052),
            ],
            arm,
            F.LUMEN,
            n=9,
            steps=4,
        )
    p = m.attachment(f"Node{i}", socket, claw)
    m.oval("Root node", socket, (0.894, 0.883, 1.053), p, F.AMBER, n=27)
    for j in range(7):
        d = direction(j * tau / 7 + 0.24 * i)
        v = UP.cross(d)
        m.blade(
            "Sepal",
            [
                (*(socket + r * d + UP * dz + w * v), a, h)
                for r, dz, w, a, h in (
                    (0.03, -0.885, 0, 0.25, 0.116),
                    (0.587, -0.657, 0.224, 0.354, 0.112),
                    (0.816, -0.372, 0.29, 0.253, 0.145),
                    (0.933, 0.177, 0.091, 0.132, 0.116),
                    (0.709, 0.79, -0.16, 0.009, 0.013),
                )
            ],
            d,
            p,
            thickness=0.092,
            n=12,
            steps=3,
        )
        m.tine(
            "Lash",
            [
                (*(socket + d * 0.145 + UP * 0.918), 0.151),
                (*(socket + d * 0.694 + UP * 0.732), 0.131),
                (*(socket + d * 0.92 + UP * 0.157 - 0.317 * v), 0.009),
            ],
            p,
            n=10,
        )


def crown(m):
    p = CORE
    a = center(21.61)
    b = V((-0.722, -7.16, 23.269))
    c = p - 0.546 * Y + 0.643 * UP
    m.bone("Nape", a, b, "Root")
    m.bone("Skull", b, c, "Nape")
    with m.flesh("Cephalon", chain(m, ["Nape", "Skull"], [0.91]), 6832, voxel=0.0038):
        m.tube(
            "Gullet",
            [
                (*a, 0.721),
                (*center(22.94), 0.864),
                (*b, 0.861),
                (*(c + 0.89 * UP), 1.366),
                (*c, 1.286),
                (*(c - 0.841 * UP), 0.32),
            ],
            n=24,
            steps=4,
        )
        for s, _ in SIDES:
            m.oval("Brow", p - 0.653 * Y + X * 1.173 * s + 1.096 * UP, (0.749, 0.81, 0.823))
            m.tube(
                "Masseter",
                [
                    (*c, 0.608),
                    (*(p + X * 1.274 * s - 0.591 * Y + UP * 0.51), 0.571),
                    (*(p + X * 1.151 * s - 0.309 * Y - 0.69 * UP), 0.298),
                ],
            )
    for j in range(6):
        near = center(22.49).lerp(p - 0.436 * Y + 1.79 * UP, (j + 0.39) / 6)
        near.x += 0.44 * cos(j * 0.254)
        parent = "Nape" if j < 3 else "Skull"
        for s, _ in SIDES:
            m.blade(
                "Epaulet",
                [
                    (*(near + X * s * x + Y * y + UP * z), w, h)
                    for x, y, z, w, h in (
                        (0.14, 0.41, 0.32, 0.35, 0.117),
                        (0.412, 0.19, 1.292, 0.71, 0.228),
                        (1.071, -0.14, 1.012, 0.693, 0.316),
                        (1.347, -0.537, 0.29, 0.512, 0.209),
                        (1.449, -0.846, -0.348, 0.016, 0.014),
                    )
                ],
                (0.641 * s, -0.31, 0.716),
                parent,
                thickness=0.145,
                n=13,
                steps=3,
            )
            m.tine(
                "Spur",
                [
                    (*(near + X * 0.347 * s + UP * 0.822), 0.227),
                    (*(near + 0.87 * X * s + UP * 1.537), 0.186),
                    (*(near + 1.219 * X * s + UP * 1.98 - Y * 0.479), 0.017),
                ],
                parent,
                F.IVORY,
                n=10,
            )
    for j in range(7):
        a = (j - 3) * 0.496
        d = X * sin(a) - Y * cos(a)
        u = V((sin(a), -0.65 * cos(a), 1)).normalized()
        h = 4.591 + 1.09 * cos(j * 2)
        start = c + d * 0.703 + 0.414 * UP
        end = c + d * 4.181 + UP * h + Y * 1.817
        mid = start.lerp(end, 0.49) + 0.411 * UP
        stalk = m.bone(f"Frond{j}", start, mid, "Skull")
        tip = m.bone(f"Tip{j}", mid, end, stalk)
        m.tine(
            "Quill",
            [(*start, 0.377), (*(start.lerp(mid, 0.5) + 0.22 * d), 0.452), (*mid, 0.349)],
            stalk,
            F.SHELL,
            n=14,
            steps=4,
        )
        m.tine(
            "Filament",
            [
                (*(mid - 0.112 * u), 0.349),
                (*(mid.lerp(end, 0.411) - 0.11 * d), 0.297),
                (*end, 0.132),
                (*(end + UP * 0.587 + 0.271 * d), 0.008),
            ],
            tip,
            F.RIDGE,
            n=14,
            steps=4,
        )
        m.blade(
            "Frill",
            [
                (*(mid + UP * 0.085), 0.194, 0.076),
                (*(end.lerp(mid, 0.46) + UP * 0.431), 0.413, 0.146),
                (*(end + 0.31 * UP), 0.22, 0.076),
                (*(end + 0.932 * UP + 0.416 * d), 0.013, 0.014),
            ],
            -d,
            tip,
            thickness=0.09,
            n=13,
        )
        m.oval("Beacon", end.lerp(mid, 0.269) + UP * 0.296, (0.091, 0.11, 0.292), tip, F.AMBER, n=11)
    for s, side in SIDES:
        gate = m.hinge("Cowl" + side, p + X * 0.514 * s + 1.292 * UP, "Skull")
        m.blade(
            "Face plate",
            [
                (*(p + X * s * x + Y * y + UP * z), w, h)
                for x, y, z, w, h in (
                    (0.18, -0.68, 2.476, 0.51, 0.137),
                    (0.59, 0.035, 1.986, 0.921, 0.359),
                    (1.643, 0.412, 1.051, 0.696, 0.311),
                    (2.01, 0.127, 0.199, 0.428, 0.251),
                    (2.31, -0.32, -0.569, 0.008, 0.011),
                )
            ],
            (0.4 * s, 1, 0.52),
            gate,
            thickness=0.163,
            n=20,
        )
        for j in range(3):
            m.eye_set(
                str(j) + side,
                p + X * s * (1.618 + 0.149 * j) + UP * (1.242 - 0.303 * j) + Y * (0.878 - 0.128 * j),
                (0.365 * s, 0.97, -0.09),
                0.224 - j * 0.043,
                gate,
                not j,
            )
        for j in range(4):
            m.tine(
                "Tooth",
                [
                    (*(p + X * s * (1.112 + 0.091 * j) + UP * (0.792 - 0.359 * j) - Y * 0.53), 0.244),
                    (*(p + X * s * (1.532 + 0.025 * j) + UP * (0.557 - 0.456 * j) + Y * 0.277), 0.196),
                    (*(p + X * s * (1.129 - 0.112 * j) + UP * (0.327 - 0.493 * j) + Y * 1.109), 0.019),
                ],
                gate,
                n=13,
                steps=4,
            )
    core = m.attachment("Pearl", p, "Skull")
    m.oval("Seed", p, (1.395, 1.396, 1.43), core, F.AMBER, n=39)
    for i in range(10):
        d = direction((i + 0.43) * tau / 10)
        m.tine(
            "Cage",
            [
                (*(p + 0.362 * d - UP * 1.36), 0.221),
                (*(p + d * 1.149 - UP * 0.792), 0.161),
                (*(p + d * 1.426 - UP * 0.041), 0.098),
                (*(p + d * 1.281 + UP * 0.587), 0.011),
            ],
            core,
            F.SHELL,
            n=12,
            steps=3,
        )
    # Concentric gold ridges, viewed from the stair, point to the vulnerable centre.
    for r in (0.484, 0.79):
        m.ring(
            "Concentric ridge",
            p + Y * (1.33 if r < 0.5 else 1.184),
            Y,
            r,
            0.093,
            core,
            F.BRASS,
            n=31,
            bore=0.889,
        )


def build(m):
    trunk(m)
    for i in range(3):
        bulb(m, i)
    crown(m)
