"""Detachable Thorn weapons. The drop and the held view reuse these exact surfaces.

All rigid parts belong to Cradle or Barrel. The barrel's bind axis is +X for
every weapon, including the launcher which pitches up in its firing pose.
"""

from math import cos, sin, tau

from forms import Finish as F
from mathutils import Vector as V
from tissue import SIDES, UP, X, Y


class Mount:
    def __init__(self, m, parent, p, end):
        self.m = m
        self.p = V(p)
        self.base = m.bone("Cradle", p, self.p + X * 0.132, parent)
        self.slide = m.bone("Barrel", self.p + X * 0.132, self.p + X * end, self.base)
        m.grip = self.p
        m.bore = self.p + X * end

    def sleeve(self, name, a, b, r, mat=F.STEEL, *, bore=0.002, n=24, o=(0, 0, 0), moving=False, flutes=0):
        w = min(0.006, (b - a) * 0.22, (r - bore) * 0.4)
        self.m.lathe(
            name,
            [(a, r - w), (a + w, r), (b - w, r), (b, r - w), (b, bore), (a, bore)],
            self.slide if moving else self.base,
            mat,
            self.p + V(o),
            n=n,
            depth=0.0017 if flutes else 0,
            flutes=flutes,
        )

    def rail(self, name, rows, joint, mat=F.SHELL, n=10):
        self.m.tube(name, [(*(self.p + V(q[:3])), *q[3:]) for q in rows], joint, mat, n=n)

    def stud(self, x, y, z, side):
        q = self.p + V((x, y, z))
        self.m.ring("Escutcheon", q, Y * side, 0.017, 0.014, self.base, F.BRASS, n=12, bore=0.61)
        self.m.lathe(
            "Retaining pin",
            [(-0.004, 0.009), (0.009, 0.009), (0.011, 0.008), (0.011, 0.001), (-0.004, 0.001)],
            self.base,
            F.STEEL,
            q,
            axis=Y * side,
            n=6,
        )

    def breech(self, x, r, n):
        """Recessed pressure gauge in the cap that faces the player.
        Keep the short stroke marks on a rigid ring and light the inner arc
        with the same current as the front of the barrel.
        """
        p = self.p + X * x
        g = self.base
        m = self.m
        for label, u, width, length, bore, mat in [
            ("Collar", 0.026, 1.06, 0.53, 0.81, F.STEEL),
            ("Copper seal", 0.279, 0.932, 0.1, 0.86, F.BRASS),
            ("Reservoir", 0.116, 0.86, 0.177, 0.13, F.DARK),
            ("Gauge", 0.239, 0.698, 0.072, 0.79, F.AMBER),
            ("Pupil", 0.235, 0.458, 0.157, 0.21, F.STEEL),
            ("Spindle", 0.304, 0.296, 0.104, 0.55, F.BRASS),
            ("Emitter", 0.322, 0.16, 0.082, 0.14, F.AMBER),
        ]:
            m.ring(label, p - X * (u * r), -X, width * r, length * r, g, mat, n=n * 4, bore=bore)
        for j in range(n):
            a = j * tau / n
            d = UP * cos(a) + Y * sin(a)
            v = X.cross(d)
            q = p + d * 0.77 * r - X * 0.247 * r
            m.tube(
                "Ratchet",
                [
                    (*(q + v * t * r), radius * r)
                    for t, radius in [(-0.092, 0.031), (0, 0.076), (0.171, 0.063)]
                ],
                g,
                F.BRASS if j % 3 == 0 else F.STEEL,
                n=7,
                steps=2,
            )
            if j % 2 == 0:
                m.lathe(
                    "Countersunk bolt",
                    [
                        (-0.033 * r, 0.091 * r),
                        (0.092 * r, 0.099 * r),
                        (0.119 * r, 0.077 * r),
                        (0.119 * r, 0.032 * r),
                        (-0.033 * r, 0.032 * r),
                    ],
                    g,
                    F.BRASS,
                    q + d * r * 0.228,
                    axis=-X,
                    n=6,
                )
            else:
                m.tube(
                    "Stop",
                    [(*(q - X * 0.044 * r), 0.035 * r), (*(q - d * 0.24 * r - X * 0.042 * r), 0.055 * r)],
                    g,
                    F.STEEL,
                    n=7,
                )

    def sight(self, x, r):
        for s, _ in SIDES:
            self.rail(
                "Rear sight",
                [
                    (x, 0.059 * s * r, 0.049 * r, 0.011 * r),
                    (x - 0.02 * r, 0.037 * s * r, 0.081 * r, 0.013 * r),
                    (x - 0.01 * r, 0.023 * s * r, 0.095 * r, 0.008 * r),
                ],
                self.base,
                F.STEEL,
                n=9,
            )
            self.rail(
                "Alignment notch",
                [
                    (x - 0.021 * r, 0.022 * s * r, 0.091 * r, 0.0036 * r),
                    (x - 0.023 * r, 0.028 * s * r, 0.082 * r, 0.0043 * r),
                ],
                self.base,
                F.AMBER,
                n=8,
            )
        for i in range(6):
            y = x + 0.039 * r * i
            self.rail(
                "Top rib",
                [
                    (y, -0.029 * r, 0.065 * r, 0.006 * r),
                    (y, 0, 0.074 * r, 0.009 * r),
                    (y, 0.029 * r, 0.065 * r, 0.006 * r),
                ],
                self.base,
                F.BRASS if i in [0, 5] else F.STEEL,
                n=8,
            )


def repeater(m, p):
    """A staggered, three-chambered counter-recoil repeater."""
    gun = Mount(m, "Palm.R", p, 0.485)
    g, h = gun.base, gun.slide
    gun.sleeve("Sear housing", -0.184, 0.115, 0.073, flutes=12)
    gun.sleeve("Back stop", -0.198, -0.161, 0.066, F.BRASS, n=12)
    gun.breech(-0.198, 0.069, 12)
    gun.sight(-0.114, 1)
    gun.sleeve("Gas return", -0.176, -0.123, 0.081, bore=0.067)
    gun.sleeve("Transfer cell", 0.113, 0.305, 0.045, F.AMBER)
    gun.sleeve("Slide", 0.201, 0.402, 0.05, moving=True)
    gun.sleeve("Sleeve", 0.31, 0.411, 0.057, F.BRASS, moving=True, bore=0.046, flutes=10, n=30)
    gun.sleeve("Flash hider", 0.389, 0.481, 0.066, moving=True, bore=0.04, n=16)
    gun.sleeve("Muzzle well", 0.41, 0.436, 0.041, F.DARK, moving=True)
    gun.sleeve("Refractor", 0.434, 0.44, 0.036, F.AMBER, moving=True)
    for x, r in ((-0.12, 0.083), (0.076, 0.078), (0.13, 0.077), (0.276, 0.079), (0.45, 0.068)):
        gun.sleeve("Ferrule", x, x + 0.013, r, F.BRASS, bore=r - 0.012, moving=x > 0.21)
    for i in range(3):
        a = tau * i / 3
        v = UP * cos(a) + Y * sin(a)
        c = v * 0.064
        gun.sleeve("Injector", 0.088, 0.27, 0.022, F.AMBER, o=c, n=14)
        gun.sleeve("Piston", 0.257, 0.365, 0.019, F.STEEL, o=c, n=14, moving=True)
        for x in [0.109, 0.161, 0.224, 0.26]:
            gun.sleeve("Contact", x, x + 0.012, 0.026, F.STEEL, o=c, n=14, bore=0.02)
        m.blade(
            "Barrel vane",
            [
                (*(gun.p + X * x + v * z), w, d)
                for x, z, w, d in [
                    (0.23, 0.076, 0.016, 0.009),
                    (0.293, 0.084, 0.046, 0.016),
                    (0.398, 0.067, 0.032, 0.013),
                    (0.47, 0.074, 0.001, 0.002),
                ]
            ],
            v,
            h,
            thickness=0.009,
            n=9,
        )
    for s, _ in SIDES:
        m.blade(
            "Receiver shell",
            [
                (*(gun.p + X * x + Y * y * s + UP * z), w, d)
                for x, y, z, w, d in [
                    (-0.19, 0.052, 0.018, 0.026, 0.004),
                    (-0.094, 0.068, 0.02, 0.075, 0.023),
                    (0.018, 0.067, 0.006, 0.069, 0.022),
                    (0.129, 0.065, 0.008, 0.041, 0.014),
                    (0.233, 0.064, 0.033, 0.004, 0.001),
                ]
            ],
            Y * s,
            g,
            n=11,
            thickness=0.011,
        )
        gun.rail(
            "Cooling pipe",
            [
                (-0.122, s * 0.041, 0.051, 0.008),
                (-0.053, s * 0.073, 0.069, 0.009),
                (0.07, s * 0.066, 0.068, 0.009),
                (0.16, s * 0.033, 0.05, 0.008),
            ],
            g,
            F.BRASS,
        )
        for x in (-0.12, 0.028):
            gun.stud(x, s * 0.087, 0.023, s)
        for i in range(3):
            x = -0.066 + 0.029 * i
            gun.rail(
                "Magazine tell",
                [
                    (x, s * 0.091, 0.044, 0.004),
                    (x + 0.012, s * 0.098, 0.012, 0.007),
                    (x + 0.022, s * 0.084, -0.013, 0.004),
                ],
                g,
                F.AMBER,
                n=8,
            )
    gun.rail(
        "Grip",
        [(-0.047, 0, -0.03, 0.046), (-0.065, 0, -0.108, 0.038), (-0.105, 0, -0.167, 0.039)],
        g,
        F.STEEL,
    )
    gun.rail(
        "Guard",
        [
            (-0.111, 0, -0.154, 0.016),
            (-0.027, 0, -0.163, 0.011),
            (0.064, 0, -0.118, 0.012),
            (0.073, 0, -0.037, 0.02),
        ],
        g,
        F.BRASS,
    )


def mortar(m, p):
    """Petalled breech around a spore reservoir, a bored muzzle and six vents."""
    gun = Mount(m, "Thorax", p, 0.642)
    g, h = gun.base, gun.slide
    m.oval("Reservoir", gun.p - X * 0.086, (0.237, 0.184, 0.191), g, F.SHELL, n=24)
    gun.breech(-0.323, 0.109, 6)
    gun.sleeve("Ram", -0.237, 0.18, 0.142, F.STEEL, n=28)
    gun.sleeve("Thrust chamber", 0.073, 0.37, 0.161, F.BRASS, bore=0.132, n=30, flutes=10)
    gun.sleeve("Plasma", 0.159, 0.45, 0.14, F.AMBER, bore=0.12)
    gun.sleeve("Mortar", 0.333, 0.637, 0.176, F.STEEL, bore=0.126, n=36, moving=True)
    gun.sleeve("Sleeve lining", 0.393, 0.626, 0.127, F.DARK, bore=0.121, n=32, moving=True)
    gun.sleeve("Seed", 0.391, 0.444, 0.12, F.AMBER, moving=True)
    for x in (-0.24, 0.056, 0.129, 0.253, 0.344, 0.45, 0.57):
        r = 0.17 if x < 0.3 else 0.189
        gun.sleeve("Lock", x, x + 0.029, r, F.BRASS, bore=r - 0.019, moving=x > 0.3)
    for i in range(6):
        a = tau * i / 6
        v = UP * cos(a) + Y * sin(a)
        m.oval("Developing spore", gun.p + v * 0.163 - X * 0.079, (0.121, 0.061, 0.065), g, F.AMBER, n=14)
        m.tine(
            "Clutch",
            [
                (*(gun.p + X * x + v * z), r)
                for x, z, r in [
                    (-0.29, 0.06, 0.026),
                    (-0.216, 0.169, 0.036),
                    (-0.104, 0.233, 0.024),
                    (0.009, 0.198, 0.012),
                    (0.063, 0.173, 0.001),
                ]
            ],
            g,
            F.IVORY,
            guide=X,
        )
        gun.sleeve("Vent", 0.103, 0.391, 0.021, F.AMBER, o=v * 0.165, n=12)
        for x in [0.123, 0.206, 0.325]:
            gun.sleeve("Valve", x, x + 0.03, 0.029, F.STEEL, bore=0.019, o=v * 0.165, n=10)
        m.blade(
            "Spore cup",
            [
                (*(gun.p + X * x + v * z), w, d)
                for x, z, w, d in [
                    (0.288, 0.147, 0.027, 0.008),
                    (0.387, 0.173, 0.095, 0.032),
                    (0.484, 0.181, 0.075, 0.033),
                    (0.596, 0.192, 0.047, 0.019),
                    (0.646, 0.21, 0.002, 0.002),
                ]
            ],
            v,
            h,
            thickness=0.014,
            n=11,
        )
    for s, _ in SIDES:
        gun.stud(-0.222, s * 0.15, 0.012, s)
        gun.rail(
            "Bail",
            [
                (-0.17, s * 0.108, -0.104, 0.02),
                (-0.192, s * 0.135, -0.176, 0.024),
                (0.021, s * 0.15, -0.185, 0.024),
                (0.074, s * 0.104, -0.106, 0.024),
            ],
            g,
            F.BRASS,
        )


def lance(m, p):
    """A long forked rail with a clear line through its collimators."""
    gun = Mount(m, "Skull", p, 0.878)
    g, h = gun.base, gun.slide
    gun.sleeve("Capacitor", -0.212, 0.157, 0.08, F.STEEL, n=18)
    gun.breech(-0.218, 0.086, 8)
    gun.sight(-0.117, 1.14)
    gun.sleeve("Cavity", -0.09, 0.258, 0.068, F.AMBER)
    gun.sleeve("Optics", 0.237, 0.333, 0.057, F.STEEL, bore=0.028, moving=True)
    gun.sleeve("Bore", 0.236, 0.26, 0.033, F.AMBER, moving=True)
    for x, r in [
        (-0.212, 0.081),
        (-0.069, 0.087),
        (0.128, 0.091),
        (0.201, 0.085),
        (0.292, 0.067),
        (0.67, 0.057),
        (0.839, 0.045),
    ]:
        gun.sleeve("Inductor", x, x + 0.022, r, F.BRASS, bore=r - 0.015, moving=x >= 0.26)
    for s, _ in SIDES:
        gun.rail(
            "Guide",
            [
                (0.122, 0.076 * s, -0.008, 0.019),
                (0.29, 0.073 * s, 0, 0.023),
                (0.52, 0.057 * s, 0, 0.016),
                (0.868, 0.04 * s, 0, 0.012),
            ],
            h,
            F.STEEL,
        )
        gun.rail(
            "Coherent light",
            [(0.225, 0.052 * s, 0, 0.009), (0.425, 0.045 * s, 0, 0.012), (0.818, 0.024 * s, 0, 0.006)],
            h,
            F.AMBER,
        )
        m.blade(
            "Crystal ferrule",
            [
                (*(gun.p + V((x, y * s, z))), w, d)
                for x, y, z, w, d in [
                    (-0.214, 0.05, 0.027, 0.002, 0.001),
                    (-0.101, 0.074, 0.032, 0.057, 0.019),
                    (0.023, 0.081, 0.026, 0.087, 0.026),
                    (0.156, 0.079, 0.009, 0.056, 0.029),
                    (0.268, 0.065, 0.018, 0.023, 0.013),
                    (0.388, 0.069, 0.053, 0.001, 0.001),
                ]
            ],
            Y * s,
            g,
            thickness=0.012,
        )
        for x in [-0.102, 0.029, 0.115]:
            gun.stud(x, 0.098 * s, 0.045, s)
        for i in range(5):
            x = 0.32 + i * 0.104
            y = 0.075 - i * 0.008
            m.blade(
                "Rail scale",
                [
                    (*(gun.p + V((x + u, y * s, z))), w, d)
                    for u, z, w, d in [
                        (-0.054, 0.012, 0.023, 0.007),
                        (0, 0, 0.042, 0.014),
                        (0.078, 0.007, 0.02, 0.011),
                        (0.135, 0.043, 0.001, 0.001),
                    ]
                ],
                Y * s,
                h,
                n=9,
                steps=2,
                thickness=0.009,
            )
        gun.rail(
            "Rail edge",
            [
                (0.187, 0.074 * s, -0.027, 0.005),
                (0.329, 0.084 * s, -0.031, 0.008),
                (0.611, 0.066 * s, -0.036, 0.005),
                (0.825, 0.047 * s, -0.019, 0.003),
            ],
            h,
            F.AMBER,
            n=8,
        )
        gun.rail(
            "Trigger",
            [
                (-0.023, 0.024 * s, -0.046, 0.021),
                (-0.114, 0.019 * s, -0.113, 0.019),
                (-0.128, 0.015 * s, -0.16, 0.014),
            ],
            g,
            F.STEEL,
        )
