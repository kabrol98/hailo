"""An aged pressure gun clipped into the animal's dorsal harness."""

from math import cos, sin, tau

from forms import Finish as F
from mathutils import Vector as V


def build(m):
    p = V((0.066, 0, 1.151))
    cradle = m.bone("Cradle", p, (0.21, 0, p.z), "Thorax")
    slide = m.bone("Barrel", (0.172, 0, p.z), (0.485, 0, p.z), cradle)
    m.tube(
        "Saddle",
        [
            (-0.155, 0, 0.98, 0.049, 0.031),
            (-0.086, 0, 1.021, 0.1, 0.047),
            (0.058, 0, 1.056, 0.144, 0.048),
            (0.172, 0, 1.062, 0.117, 0.048),
            (0.207, 0, 1.05, 0.048, 0.02),
        ],
        "Thorax",
        F.SHELL,
        n=18,
    )
    for sign in (-1, 1):
        m.tube(
            "Clasp",
            [
                (0.005, sign * 0.072, 1.052, 0.023),
                (0.045, sign * 0.063, 1.106, 0.031),
                (0.066, sign * 0.058, 1.15, 0.03),
                (0.092, sign * 0.057, 1.182, 0.018),
            ],
            "Thorax",
            F.STEEL,
            guide=(1, 0, 0),
            n=12,
        )
        m.lathe(
            "Axle",
            [(0.056, 0.029), (0.08, 0.029), (0.084, 0.025), (0.084, 0.006), (0.056, 0.006)],
            "Thorax",
            F.BRASS,
            p,
            axis=(0, sign, 0),
            n=16,
        )
        m.lathe(
            "Nut",
            [(0.079, 0.018), (0.087, 0.018), (0.087, 0.001), (0.079, 0.001)],
            "Thorax",
            F.STEEL,
            p,
            axis=(0, sign, 0),
            n=6,
        )

    def sleeve(name, a, b, r, r2, mat, joint=slide, n=28, bore=0.001, bevel=0.002, **kw):
        m.lathe(
            name,
            [(a, r - bevel), (a + bevel, r), (b - bevel, r2), (b, r2 - bevel), (b, bore), (a, bore)],
            joint,
            mat,
            p,
            n=n,
            **kw,
        )

    sleeve("Receiver", -0.231, 0.124, 0.054, 0.058, F.STEEL, cradle, n=16)
    sleeve("Breech cap", -0.244, -0.206, 0.032, 0.059, F.BRASS, cradle, n=12)
    sleeve("Power cell", -0.199, -0.11, 0.0555, 0.0575, F.AMBER, cradle, n=20)
    sleeve("Charge collar", -0.126, -0.103, 0.061, 0.061, F.BRASS, cradle)
    sleeve("Housing", -0.1, 0.044, 0.062, 0.064, F.BRASS, cradle, n=12, bevel=0.005)
    sleeve("Slide bearing", 0.047, 0.133, 0.058, 0.046, F.STEEL, cradle, n=24)
    sleeve("Compression band", 0.092, 0.115, 0.059, 0.057, F.BRASS, cradle, n=24)
    for x in (-0.084, -0.073, -0.062, 0.052, 0.066, 0.078):
        sleeve("Ring", x, x + 0.006, 0.064, 0.064, F.STEEL, cradle, bevel=0.001)
    sleeve("Charge pilot", 0.117, 0.124, 0.053, 0.05, F.AMBER, cradle, n=24)
    sleeve("Inner tube", 0.037, 0.409, 0.038, 0.032, F.STEEL, bore=0.025, n=32)
    sleeve("Fluted shroud", 0.139, 0.3, 0.045, 0.042, F.BRASS, n=48, flutes=12, depth=0.002, bore=0.038)
    sleeve("Brake", 0.293, 0.395, 0.046, 0.05, F.STEEL, n=24, bore=0.036)
    sleeve("Lip", 0.38, 0.407, 0.054, 0.054, F.BRASS, n=32, bore=0.031, bevel=0.004)
    sleeve("Black bore", 0.246, 0.408, 0.029, 0.029, F.DARK, bore=0.024, n=28, bevel=0.001)
    sleeve("Emitter", 0.35, 0.365, 0.025, 0.025, F.AMBER, n=20, bore=0.021, bevel=0.001)
    sleeve("Chamber", 0.312, 0.329, 0.024, 0.024, F.DARK, n=20)
    for i in range(8):
        a = tau * i / 8
        direction = V((0, cos(a), sin(a)))

        def rod(x, r, w, direction=direction):
            return (*(p + V((x, 0, 0)) + direction * r), w)

        m.tube(
            "Port",
            [
                rod(0.307, 0.046, 0.001),
                rod(0.314, 0.046, 0.006),
                rod(0.361, 0.048, 0.006),
                rod(0.37, 0.048, 0.001),
            ],
            slide,
            F.DARK,
            n=7,
            steps=1,
        )
        m.tube(
            "Cage",
            [
                rod(-0.211, 0.052, 0.007),
                rod(-0.183, 0.057, 0.007),
                rod(-0.131, 0.058, 0.007),
                rod(-0.109, 0.055, 0.006),
            ],
            cradle,
            F.BRASS,
            n=7,
            steps=1,
        )
        if i in (1, 3):
            for x in (-0.095, -0.055, 0.039):
                m.lathe(
                    "Latch",
                    [(0.055, 0.011), (0.069, 0.011), (0.071, 0.009), (0.071, 0.004), (0.055, 0.004)],
                    cradle,
                    F.STEEL,
                    p + V((x, 0, 0)),
                    axis=direction,
                    n=8,
                )
            # Braided pressure line arcs over the trunnion to the slide bearing.
            line = [
                rod(-0.082, 0.053, 0.006),
                rod(-0.073, 0.08, 0.008),
                rod(-0.018, 0.096, 0.008),
                rod(0.058, 0.081, 0.008),
                rod(0.077, 0.064, 0.006),
            ]
            m.tube("Return line", line, cradle, F.STEEL, n=9, steps=4, guide=(0, 1, 0))
            m.tube("Front ferrule", line[-2:], cradle, F.BRASS, n=10, steps=1)
        if i % 2:
            m.lathe(
                "Rivet",
                [(0.059, 0.008), (0.067, 0.008), (0.067, 0.0002), (0.059, 0.0002)],
                cradle,
                F.STEEL,
                p + V((0.018, 0, 0)),
                axis=direction,
                n=8,
            )
