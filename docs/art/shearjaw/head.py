"""Shearjaw cranium, soft mouth, toothed jaws, protective nictitating lids."""

from math import cos, exp, pi, sin, sqrt, tau

from anatomy import SIDES
from forms import Finish as F
from forms import cross_sections, mix, smooth
from mathutils import Vector as V

UP = V((0, 0, 1))


def cranium(m):
    # The cheeks flare at the roots of the sabres, then tuck under the face.
    m.tube(
        "Zygoma",
        [
            (0.296, 0, 0.881, 0.092, 0.088),
            (0.362, 0, 0.876, 0.139, 0.115),
            (0.434, 0, 0.872, 0.178, 0.111),
            (0.501, 0, 0.866, 0.184, 0.104),
            (0.555, 0, 0.856, 0.164, 0.093),
            (0.62, 0, 0.841, 0.132, 0.075),
            (0.67, 0, 0.825, 0.098, 0.055),
            (0.705, 0, 0.818, 0.066, 0.041),
            (0.725, 0, 0.813, 0.027, 0.024),
            (0.733, 0, 0.81, 0.006, 0.009),
        ],
        n=32,
        steps=4,
    )
    m.tube(
        "Muzzle",
        [
            (0.424, 0, 0.798, 0.121, 0.048),
            (0.50, 0, 0.793, 0.146, 0.042),
            (0.551, 0, 0.795, 0.141, 0.034),
            (0.625, 0, 0.793, 0.109, 0.028),
            (0.668, 0, 0.792, 0.086, 0.027),
            (0.695, 0, 0.794, 0.059, 0.024),
            (0.712, 0, 0.802, 0.023, 0.014),
        ],
        n=24,
    )
    for s, side in SIDES:

        def p(x, y, z, r, s=s):
            return (x, s * y, z, r)

        m.tube(
            "Masseter",
            [
                p(0.334, 0.122, 0.868, 0.044),
                p(0.397, 0.137, 0.849, 0.052),
                p(0.445, 0.141, 0.811, 0.05),
                p(0.492, 0.152, 0.806, 0.04),
                p(0.531, 0.16, 0.802, 0.033),
            ],
        )
        m.tube(
            "Premaxilla",
            [
                p(0.458, 0.145, 0.827, 0.031),
                p(0.503, 0.158, 0.815, 0.043),
                p(0.526, 0.165, 0.799, 0.043),
                p(0.539, 0.171, 0.786, 0.04),
            ],
        )
        m.tube(
            "Brow",
            [
                p(0.342, 0.133, 0.947, 0.026),
                p(0.447, 0.167, 0.93, 0.033),
                p(0.523, 0.174, 0.916, 0.025),
                p(0.589, 0.16, 0.888, 0.027),
                p(0.642, 0.114, 0.866, 0.024),
                p(0.691, 0.065, 0.857, 0.011),
            ],
            steps=4,
        )
        m.tube(
            "Eye bag",
            [
                p(0.397, 0.154, 0.875, 0.016),
                p(0.469, 0.175, 0.856, 0.022),
                p(0.525, 0.176, 0.821, 0.016),
                p(0.577, 0.154, 0.822, 0.019),
                p(0.646, 0.11, 0.83, 0.014),
            ],
        )
        m.tube(
            "Snout ridge",
            [
                p(0.526, 0.155, 0.887, 0.012),
                p(0.602, 0.133, 0.851, 0.014),
                p(0.646, 0.108, 0.846, 0.014),
                p(0.687, 0.075, 0.844, 0.012),
                p(0.71, 0.047, 0.824, 0.011),
            ],
        )
        # A tapered orbital shelf unites the three eyes. Its low front corner
        # shades the primary lens when seen from above the animal.
        m.tube(
            "Postorbital crest",
            [
                p(0.377, 0.16, 0.916, 0.012),
                p(0.473, 0.185, 0.914, 0.018),
                p(0.533, 0.186, 0.909, 0.016),
                p(0.585, 0.177, 0.888, 0.014),
                p(0.618, 0.15, 0.873, 0.013),
                p(0.644, 0.115, 0.853, 0.01),
                p(0.675, 0.085, 0.844, 0.005),
            ],
            steps=4,
        )
        m.tube(
            "Tear trough",
            [
                p(0.477, 0.184, 0.867, 0.01),
                p(0.521, 0.184, 0.864, 0.009),
                p(0.555, 0.175, 0.862, 0.006),
                p(0.58, 0.162, 0.843, 0.007),
                p(0.613, 0.143, 0.837, 0.009),
                p(0.648, 0.105, 0.823, 0.007),
                p(0.667, 0.083, 0.821, 0.003),
            ],
        )
        # A second narrow ridge forms the flared edge of the bony hood.
        m.tube(
            "Canthal ridge",
            [
                p(0.386, 0.182, 0.929, 0.009),
                p(0.47, 0.197, 0.922, 0.012),
                p(0.54, 0.193, 0.904, 0.01),
                p(0.579, 0.177, 0.884, 0.011),
                p(0.611, 0.154, 0.874, 0.01),
                p(0.641, 0.128, 0.851, 0.006),
                p(0.681, 0.082, 0.845, 0.004),
            ],
            n=12,
            steps=3,
        )
        # A sloping nasal canal cut into the muzzle, surrounded by alar cartilage.
        m.tube(
            "Nasal ala",
            [
                p(0.671, 0.086, 0.821, 0.004),
                p(0.69, 0.08, 0.817, 0.008),
                p(0.709, 0.063, 0.819, 0.006),
                p(0.719, 0.049, 0.832, 0.008),
                p(0.706, 0.067, 0.844, 0.007),
                p(0.683, 0.086, 0.838, 0.003),
            ],
            n=10,
            steps=4,
            guide=(0.62, s * 0.78, 0),
        )
        center = V((0.712, s * 0.059, 0.831))
        normal = V((0.72, s * 0.68, 0.12)).normalized()
        major = V((-0.68, s * 0.72, -0.29)).normalized()
        short = normal.cross(major).normalized() * s
        m.nares.append((center, normal, major, short))
        # Concave inner wall with a dark cul-de-sac behind the skin.
        verts, params = [], []
        for j in range(6):
            r = 1.0 - 0.995 * j / 5
            for k in range(16):
                a = tau * k / 16
                u, v = r * cos(a), r * sin(a)
                verts.append(
                    center + major * u * 0.018 + short * v * 0.0085 + normal * (r * r * 0.014 - 0.016)
                )
                params.append((u, v, r))
        faces = cross_sections(6, 16, True, False)
        faces.append(tuple(range(80, 96)))
        ala = m.bone("Ala" + side, center, center + major * 0.022, "Skull")
        # The dorsal rim rises during an intake. Match the upper lip of the
        # dark recess to the same piece of cartilage as the outer surface.
        weights = []
        for v in verts:
            w = alar_falloff(*v)
            weights.append({ala: w, "Skull": 1 - w})
        m.mesh("Nasal cavity", verts, faces, weights, F.DARK, params, flip=s < 0)
        for i in range(3):
            x, z = 0.37 + i * 0.033, 0.892 - 0.012 * i
            m.tube(
                "Cheek fold",
                [
                    p(x - 0.036, 0.142, z + 0.044, 0.006),
                    p(x, 0.172, z, 0.01),
                    p(x + 0.033, 0.189, z - 0.029, 0.007),
                    p(x + 0.085, 0.177, z - 0.043, 0.004),
                ],
            )
        # The temporal spine follows a bony supraorbital arch.
        m.tube(
            "Temple spur",
            [
                p(0.225, 0.218, 1.036, 0.001),
                p(0.328, 0.202, 0.975, 0.023),
                p(0.409, 0.191, 0.947, 0.031),
                p(0.485, 0.174, 0.934, 0.028),
                p(0.615, 0.146, 0.884, 0.003),
            ],
            "Skull",
            F.SHELL,
            n=12,
            steps=3,
        )
        m.tube(
            "Lateral brow",
            [
                p(0.287, 0.221, 0.935, 0.001),
                p(0.367, 0.19, 0.922, 0.019),
                p(0.448, 0.182, 0.907, 0.022),
                p(0.509, 0.176, 0.902, 0.009),
            ],
            "Skull",
            F.RIDGE,
            n=10,
        )

    def section(t, u, face):
        # Curved central carapace with swept temples, low brow, and three keels.
        r = abs(u)
        arc = sin(t * pi)
        chip = sum(
            a * max(0, 1 - abs(t - b - 0.013 * u) / h)
            for a, b, h in [
                (0.08, 0.12, 0.036),
                (0.105, 0.288, 0.025),
                (0.035, 0.397, 0.02),
                (0.095, 0.54, 0.022),
                (0.117, 0.615, 0.028),
                (0.065, 0.817, 0.023),
            ]
        )
        width = 0.195 + 0.044 * sin(t * pi * 1.2) - 0.057 * t**2
        y = u * (1 - r**4.8 * chip) * (width + 0.01 * sin(t * pi) ** 0.6)
        x = 0.303 + 0.431 * t - (0.073 + 0.031 * (1 - t)) * r**2.4 - 0.014 * r**7 + 0.005 * arc * cos(7 * u)
        z = (
            1.029
            - 0.067 * t
            - 0.111 * t**3
            - (0.051 - 0.062 * t**4) * r**2
            - 0.006 * r
            + 0.053 * r**5 * (1 - t) ** 4
        )
        z += arc * (-0.014 * exp(-84 * u * u) + 0.032 * exp(-24 * (r - 0.51) ** 2))
        z -= 0.009 * exp(-(((t - 0.864) / 0.112) ** 2)) * r**4
        z += 0.0034 * r**2 * sin(25 * t - 6 * r) * arc
        z += face * (0.004 + 0.009 * arc * (1 - r * r)) + 0.003 * cos(8 * t + 6 * r)
        return (x, y, z), (t, u, max(r**16, t**18, (1 - t) ** 16))

    # At the snout, both ends of this section taper toward the nostrils.
    m.shell("Brow shield", 61, 33, section, "Skull", flip=True)


def alar_falloff(x, y, z, power=exp):
    return power(-(((x - 0.707) / 0.029) ** 2) - ((abs(y) - 0.061) / 0.03) ** 2 - ((z - 0.841) / 0.012) ** 2)


def eyes(m, s, side):
    for i, (x, y, z, r, az) in enumerate(
        [
            (0.606, 0.131, 0.857, 0.024, 0.807),
            (0.532, 0.172, 0.883, 0.018, 0.54),
            (0.544, 0.175, 0.844, 0.0155, 0.54),
        ]
    ):
        n = V((az, s * sqrt(1 - az**2), 0.095)).normalized()
        out = UP.cross(n).normalized() * s
        # The outer corners angle up toward the ear.
        h = (out + 0.59 * UP).normalized()
        v = n.cross(h).normalized() * s
        center = V((x, y * s, z))
        m.sockets.append((center, n, r, v))
        bone = m.bone(f"Eye{i}" + side, center, center + n * 0.026, "Skull")
        m.gaze[bone] = (s, i, n, h, v)
        # Spherical coordinates on the cornea give each lens its own iris.
        vertices, params = [], []
        rings, segments = 11, 24
        for j in range(rings):
            a = mix(0.005, 1.96, j / (rings - 1))
            for k in range(segments):
                b = tau * k / segments
                u, w = sin(a) * cos(b), sin(a) * sin(b)
                vertices.append(center + r * (n * (cos(a) + 0.043 * max(cos(a), 0) ** 6) + h * u + v * w))
                params.append((u, w, cos(a)))
        faces = cross_sections(rings, segments, True, False)
        faces.append(tuple(reversed(range(segments))))
        m.mesh("Cornea", vertices, faces, bone, F.IRIS, params, flip=s > 0)
        # Recessed socket. Each lid rotates into the interpalpebral gap.
        for sign in (1, -1):
            name = m.bone(
                ("Upper" if sign > 0 else "Lower") + str(i) + side, center, center + h * 0.02, "Skull"
            )
            pitch = 0.45 if sign > 0 else 0.52
            m.lids[name] = (i, side, h, sign * s * pitch)
            points, uv = [], []
            rings, seg = 6, 17
            for j in range(rings):
                t = j / (rings - 1)
                phi = mix(pitch - 0.012, 1.98, t)
                for k in range(seg):
                    theta = mix(-1.55, 1.55, k / (seg - 1))
                    depth = 1.068 + 0.06 * sin(t * pi) + 0.075 * exp(-(((t - 0.2) * 9) ** 2))
                    points.append(
                        center
                        + r * depth * (sin(theta) * h + cos(theta) * (sign * sin(phi) * v + cos(phi) * n))
                    )
                    uv.append((t, sign, 0))
            m.mesh(
                "Eyelid", points, cross_sections(rings, seg, False, False), name, F.LIP, uv, flip=sign * s < 0
            )
            # A stationary skin fold overhangs the rotating lid. Continue
            # the outer edge into the cheek and brow instead of ending in a
            # circular tube. The corners sweep back from the tear duct.
            points = []
            for j, (reach, high, depth) in enumerate(
                [
                    (1.0, 0.52, 0.958),
                    (1.12, 0.65, 1.055),
                    (1.25, 0.78, 0.936),
                    (1.39, 0.91, 0.78),
                    (1.47, 1.16, 0.66),
                    (1.63, 1.4, -0.24),
                ]
            ):
                for k in range(19):
                    t = k / 9 - 1
                    arc = max(0, 1 - t * t)
                    swept = 0.116 * t - 0.103 + 0.054 * sin(4.6 * t + i)
                    crest = (high + (0.105 if sign < 0 else -0.018)) * arc**0.83
                    p = h * reach * t + v * (sign * crest + swept * arc)
                    p += n * (depth * arc**0.46 - 0.054 * t**2)
                    points.append(center + r * p)
            m.mesh("Canthus", points, cross_sections(6, 19, False, False), "Skull", F.HIDE, flip=sign * s < 0)
            # The lighter wet margin between the lid and the eye catches a
            # single highlight as the three lids blink in sequence.
            rim = []
            for k in range(11):
                a = mix(-1.29, 1.29, k / 10)
                point = h * sin(a) + cos(a) * (n * cos(pitch) + v * sign * sin(pitch))
                rim.append((*(center + r * point * 1.068), r * 0.046 * cos(a)))
            m.tube("Tear line", rim, name, F.LIP, guide=n, n=6, steps=1)


def jaws(m):
    lower = [
        (0.364, 0, 0.79, 0.081, 0.043),
        (0.409, 0, 0.767, 0.121, 0.054),
        (0.468, 0, 0.731, 0.128, 0.045),
        (0.547, 0, 0.713, 0.111, 0.04),
        (0.616, 0, 0.707, 0.092, 0.037),
        (0.66, 0, 0.71, 0.073, 0.036),
        (0.685, 0, 0.714, 0.049, 0.031),
        (0.7, 0, 0.715, 0.014, 0.016),
    ]
    m.tube("Mandible", lower, "Jaw", F.SOLE, n=22, steps=3)
    m.tube(
        "Inner mouth",
        [
            (0.399, 0, 0.775, 0.095, 0.032),
            (0.455, 0, 0.755, 0.111, 0.029),
            (0.534, 0, 0.744, 0.093, 0.022),
            (0.614, 0, 0.733, 0.077, 0.013),
            (0.669, 0, 0.732, 0.039, 0.01),
        ],
        "Jaw",
        F.THROAT,
        n=16,
    )
    m.tube(
        "Palate",
        [
            (0.393, 0, 0.787, 0.079, 0.034),
            (0.467, 0, 0.782, 0.126, 0.031),
            (0.549, 0, 0.775, 0.115, 0.014),
            (0.633, 0, 0.78, 0.082, 0.015),
            (0.682, 0, 0.78, 0.048, 0.008),
        ],
        "Skull",
        F.THROAT,
        n=16,
    )
    base = m.bone("Tongue", (0.459, 0, 0.749), (0.553, 0, 0.745), "Jaw")
    tip = m.bone("Curl", (0.553, 0, 0.745), (0.629, 0, 0.741), base)
    tongue = m.tube(
        "Tongue",
        [
            (0.404, 0, 0.757, 0.069, 0.035),
            (0.46, 0, 0.759, 0.079, 0.027),
            (0.533, 0, 0.748, 0.062, 0.016),
            (0.613, 0, 0.744, 0.044, 0.01),
            (0.629, 0, 0.742, 0.019, 0.006),
        ],
        "Jaw",
        F.GUM,
        steps=3,
        n=14,
        relief=lambda t, a: 1 - 0.13 * sin(a) ** 20,
    )
    weights = []
    for v in tongue.data.vertices:
        free = smooth((v.co.x - 0.432) / 0.081)
        curl = smooth((v.co.x - 0.519) / 0.072)
        weights.append({"Jaw": 1 - free, base: free - curl, tip: curl})
    m.bind(tongue, weights, F.GUM, m.parts[tongue][2])
    m.tube(
        "Chin hook",
        [
            (0.648, 0, 0.709, 0.02, 0.02),
            (0.68, 0, 0.704, 0.032, 0.023),
            (0.711, 0, 0.715, 0.028, 0.019),
            (0.738, 0, 0.753, 0.016, 0.012),
            (0.74, 0, 0.801, 0.0005),
        ],
        "Jaw",
        F.IVORY,
        n=15,
        steps=3,
    )
    # The soft palate connects the jaw hinge to the roof when stretched.
    points, weights = [], []
    for j in range(8):
        t = j / 7
        for k in range(13):
            u = k / 6 - 1
            points.append((0.401 + 0.032 * u * u - 0.009 * sin(pi * t), u * 0.103, 0.804 - 0.061 * t))
            weights.append({"Skull": 1 - t, "Jaw": t})
    m.mesh("Pharynx", points, cross_sections(8, 13, False, False), weights, F.THROAT, flip=True)
    # A corrugated hard palate is visible on the first frames of a lunge.
    for i in range(5):
        x = 0.481 + 0.027 * i
        r = 0.089 - 0.006 * i
        m.tube(
            "Palatine ridge",
            [
                (x, -r, 0.769, 0.004),
                (x + 0.012, -0.47 * r, 0.757 + 0.001 * i, 0.006),
                (x + 0.019, 0, 0.755 + 0.0017 * i, 0.005),
                (x + 0.012, 0.47 * r, 0.757 + 0.001 * i, 0.006),
                (x, r, 0.769, 0.004),
            ],
            "Skull",
            F.GUM,
            guide=(0, 0, 1),
            n=8,
            steps=2,
        )
    for s, side in SIDES:

        def p(x, y, z, r, s=s):
            return (x, s * y, z, r)

        m.tube(
            "Labial seam",
            [
                p(0.425, 0.116, 0.765, 0.009),
                p(0.50, 0.134, 0.766, 0.011),
                p(0.566, 0.123, 0.768, 0.009),
                p(0.599, 0.112, 0.765, 0.007),
                p(0.622, 0.104, 0.77, 0.008),
                p(0.675, 0.072, 0.768, 0.007),
                p(0.696, 0.031, 0.769, 0.008),
                p(0.699, 0, 0.772, 0.008),
            ],
            "Skull",
            F.LIP,
            n=12,
        )
        m.tube(
            "Lower lip",
            [
                p(0.393, 0.118, 0.777, 0.012),
                p(0.445, 0.119, 0.745, 0.018),
                p(0.475, 0.111, 0.734, 0.015),
                p(0.55, 0.101, 0.731, 0.014),
                p(0.625, 0.077, 0.73, 0.014),
                p(0.657, 0.047, 0.734, 0.014),
                p(0.673, 0.022, 0.735, 0.014),
                p(0.676, 0, 0.735, 0.011),
            ],
            "Jaw",
            F.SOLE,
            n=12,
        )
        # The folded inside cheek stretches with jaw opening. Both ends have
        # constant boundary weights, so it cannot separate from the hinge.
        verts, weights = [], []
        for i in range(8):
            t = i / 7
            for j in range(11):
                u = j / 10
                x = 0.388 + 0.092 * u - 0.028 * sin(pi * t) * u
                y = 0.09 + 0.03 * u + sin(t * pi) * (0.006 * cos(u * 7 * pi) - 0.011)
                z = 0.796 - 0.011 * u - t * (0.03 + 0.043 * u)
                verts.append((x, s * y, z))
                weights.append({"Jaw": t, "Skull": 1 - t})
        m.mesh("Rictus", verts, cross_sections(8, 11, False, False), weights, F.GUM, flip=s < 0)
        m.tube(
            "Gum",
            [
                p(0.453, 0.111, 0.779, 0.012),
                p(0.527, 0.116, 0.77, 0.012),
                p(0.619, 0.093, 0.769, 0.011),
                p(0.681, 0.049, 0.772, 0.01),
                p(0.686, 0, 0.775, 0.01),
            ],
            "Skull",
            F.GUM,
            n=10,
        )
        for i in range(9):
            a = 0.12 + 1.348 * i / 8
            x, y = 0.467 + 0.217 * sin(a), 0.114 * cos(a) + 0.005
            r = 0.011 - 0.002 * (i % 3)
            m.oval("Gingival cuff", (x, s * y, 0.766), (r * 1.3, r * 1.2, 0.009),
                   "Skull", F.GUM, n=8)
            length = [0.018, 0.023, 0.02, 0.023, 0.024, 0.021, 0.018, 0.022, 0.019][i]
            m.tube(
                "Incisor",
                [
                    p(x, y, 0.78, r * 0.79),
                    p(x + 0.002, y, 0.768, r),
                    p(x - 0.004, y - 0.002, 0.771 - length, 0.0006),
                ],
                "Skull",
                F.IVORY,
                n=8,
            )
            a += 0.076
            x, y = 0.475 + 0.18 * sin(a), 0.094 * cos(a)
            m.tube(
                "Lower tooth",
                [
                    p(x, y, 0.731, 0.008),
                    p(x, y, 0.744, 0.007),
                    p(x - 0.004, y - 0.002, 0.755 + 0.005 * (i % 3 == 1), 0.0006),
                ],
                "Jaw",
                F.IVORY,
                n=8,
            )
        m.tube(
            "Tusk socket",
            [
                (0.483, s * 0.151, 0.812, 0.031, 0.027),
                (0.515, s * 0.164, 0.801, 0.044, 0.036),
                (0.539, s * 0.172, 0.783, 0.042, 0.04),
                (0.55, s * 0.174, 0.769, 0.036, 0.036),
            ],
            "Skull",
            F.HIDE,
            n=19,
            steps=3,
            relief=lambda t, a: 1 + 0.055 * sin(a * 8 - t * 2) + 0.04 * sin(t * 13 + 0.61 * cos(a * 5)),
        )
        # A slightly shorter, blunted left tusk and an old growth line on both.
        cut = 0.015 if s == 1 else 0.0
        m.tube(
            "Shear",
            [
                (0.515, s * 0.166, 0.805, 0.035, 0.034),
                (0.548, s * 0.173, 0.773, 0.035, 0.035),
                (0.584, s * 0.181, 0.715, 0.033, 0.036),
                (0.596, s * 0.176, 0.657, 0.022, 0.027),
                (0.581, s * 0.156, 0.612, 0.012, 0.015),
                (0.546 + cut, s * (0.135 + cut), 0.581 + cut, 0.001 + cut * 0.25),
            ],
            "Skull",
            F.IVORY,
            n=24,
            steps=6,
            relief=lambda t, a: (
                1
                + 0.053 * cos(a * 6 + t * 3)
                + 0.026 * sin(33 * t)
                + 0.063 * exp(-(((t - 0.32) * 33) ** 2))
                - 0.083 * exp(-(((t - 0.55 - 0.044 * sin(a * 2)) * 29) ** 2))
            ),
        )


def build(m):
    cranium(m)
    for s, side in SIDES:
        eyes(m, s, side)
    jaws(m)
