"""Three digitigrade gaits. Joint centres are shared by the sculpt and the solver."""

from forms import Finish as F
from mathutils import Vector as V
from tissue import SIDES, UP, X, Y, chain

# Hip, knee, heel, pad, limb girth. The pad pivot sits directly above the
# weight-bearing lobe. The toe rolls forward off this point on push-off.
LEGS = {
    "trooper": (
        (-0.068, 0.14, 0.912),
        (0.133, 0.186, 0.554),
        (-0.171, 0.18, 0.245),
        (0.004, 0.186, 0.087),
        1.0,
    ),
    "bulwark": (
        (-0.151, 0.33, 1.13),
        (0.225, 0.34, 0.68),
        (-0.173, 0.36, 0.298),
        (0.005, 0.385, 0.146),
        1.81,
    ),
    "howler": (
        (-0.085, 0.103, 0.823),
        (0.083, 0.128, 0.533),
        (-0.26, 0.149, 0.294),
        (0.00, 0.142, 0.066),
        0.739,
    ),
}


def legs(m):
    heavy = m.kind in ("bulwark", "rime")
    *p, k = LEGS["bulwark" if heavy else m.kind]
    for s, side in SIDES:
        lat = s * Y
        a, b, c, d = [V((x, s * y, z)) for x, y, z in p]
        femur = m.bone("Thigh" + side, a, b, "Pelvis")
        tibia = m.bone("Shin" + side, b, c, femur)
        heel = m.bone("Heel" + side, c, d, tibia)
        pad = m.bone("Foot" + side, d, d + X * 0.18 * k, heel)
        m.treads.append(pad)

        def crease(x, y, z):
            ripple = (x - b.x) * 0.69 + (z - b.z)
            import numpy as np

            return (
                -0.004
                * np.cos((ripple + np.sin(y * 33) * 0.002) * 223 / k)
                * np.exp(-((x - b.x + 0.087 * k) ** 2 + (z - b.z) ** 2) / (0.085 * k) ** 2)
            )

        with m.flesh(
            "Haunch" + side,
            chain(m, [femur, tibia, heel, pad], [0.104 * k, 0.069 * k, 0.064 * k]),
            5350 if heavy else 4250,
            relief=crease,
        ):
            m.tube(
                "Strong thigh",
                [
                    (*(a + UP * 0.08 * k), 0.067 * k, 0.11 * k),
                    (*a, 0.127 * k, 0.157 * k),
                    (*a.lerp(b, 0.41), 0.129 * k, 0.151 * k),
                    (*a.lerp(b, 0.76), 0.092 * k, 0.121 * k),
                    (*b, 0.078 * k, 0.083 * k),
                    (*(b - UP * 0.045 * k), 0.032 * k),
                ],
                n=20,
            )
            m.oval("Gluteus", a - X * 0.06 * k - UP * 0.022 * k, (0.125 * k, 0.128 * k, 0.146 * k), n=16)
            m.tube(
                "Tensor",
                [
                    (*(a + lat * 0.069 * k), 0.051 * k),
                    (*(a.lerp(b, 0.35) + lat * 0.091 * k), 0.066 * k),
                    (*(a.lerp(b, 0.76) + lat * 0.074 * k), 0.045 * k),
                    (*(b + lat * 0.04 * k), 0.021 * k),
                ],
            )
            m.tube(
                "Vastus",
                [
                    (*(a + X * 0.08 * k), 0.06 * k),
                    (*(a.lerp(b, 0.47) + X * 0.119 * k), 0.079 * k),
                    (*(b + X * 0.047 * k), 0.046 * k),
                    (*(b - UP * 0.042 * k), 0.027 * k),
                ],
            )
            m.tube(
                "Calf",
                [
                    (*b, 0.08 * k),
                    (*b.lerp(c, 0.25), 0.096 * k, 0.113 * k),
                    (*b.lerp(c, 0.58), 0.07 * k, 0.079 * k),
                    (*c, 0.049 * k),
                    (*(c - X * 0.037 * k), 0.028 * k),
                ],
                n=18,
            )
            m.tube(
                "Soleus",
                [
                    (*(b - X * 0.079 * k), 0.055 * k),
                    (*(b.lerp(c, 0.42) + UP * 0.075 * k), 0.069 * k),
                    (*(b.lerp(c, 0.78) + UP * 0.041 * k), 0.031 * k),
                    (*(c - X * 0.026 * k), 0.019 * k),
                ],
            )
            m.tube(
                "Instep",
                [
                    (*(c - X * 0.031 * k), 0.042 * k),
                    (*c, 0.057 * k),
                    (*c.lerp(d, 0.51), 0.045 * k, 0.054 * k),
                    (*d, 0.072 * k),
                ],
            )
            for u in [-1, 1]:
                m.tube(
                    "Heel cords",
                    [
                        (*(c + Y * u * 0.029 * k), 0.024 * k),
                        (*(c.lerp(d, 0.4) + Y * u * 0.034 * k + X * 0.025 * k), 0.016 * k),
                        (*(d + Y * u * 0.053 * k), 0.023 * k),
                    ],
                )
        # Overlapping cuisses leave the medial surface soft, with a floating
        # knee guard that folds down over the tibia rather than piercing it.
        for i in range(3 if heavy else 2):
            a0 = a.lerp(b, 0.1 + i * 0.25)
            m.blade(
                "Cuisses",
                [
                    (
                        *(a0 + X * 0.082 * k + lat * (0.092 - 0.012 * i) * k + UP * 0.083 * k),
                        0.033 * k,
                        0.012 * k,
                    ),
                    (*(a0 + X * 0.032 * k + lat * (0.115 - 0.013 * i) * k), 0.148 * k, 0.048 * k),
                    (
                        *(a0 - X * 0.012 * k + lat * (0.127 - 0.013 * i) * k - UP * 0.099 * k),
                        0.128 * k,
                        0.044 * k,
                    ),
                    (
                        *(a0 - X * 0.094 * k + lat * (0.13 - 0.011 * i) * k - UP * 0.165 * k),
                        0.006 * k,
                        0.002 * k,
                    ),
                ],
                lat,
                femur,
                thickness=0.024 * k,
            )
        m.blade(
            "Knee",
            [
                (*(b + UP * 0.103 * k + X * 0.045 * k), 0.027 * k, 0.014 * k),
                (*(b + UP * 0.047 * k + X * 0.071 * k), 0.091 * k, 0.067 * k),
                (*(b - UP * 0.049 * k + X * 0.058 * k), 0.078 * k, 0.051 * k),
                (*(b - UP * 0.15 * k - X * 0.004 * k), 0.007 * k, 0.008 * k),
            ],
            X,
            tibia,
            thickness=0.032 * k,
        )
        for i in range(2):
            base = b.lerp(c, 0.19 + i * 0.21)
            m.blade(
                "Greave",
                [
                    (*(base + lat * 0.074 * k + X * 0.034 * k), 0.035 * k, 0.018 * k),
                    (*(base + lat * 0.08 * k - UP * 0.036 * k), 0.086 * k, 0.031 * k),
                    (*(base + lat * 0.077 * k - X * 0.122 * k - UP * 0.017 * k), 0.064 * k, 0.026 * k),
                    (*(base + lat * 0.08 * k - X * 0.19 * k + UP * 0.022 * k), 0.004 * k, 0.003 * k),
                ],
                lat,
                tibia,
                n=9,
                thickness=0.019 * k,
            )
        m.tine(
            "Spur",
            [
                (*c, 0.031 * k),
                (*(c - X * 0.061 * k), 0.026 * k),
                (*(c - X * 0.126 * k + UP * 0.044 * k), 0.001 * k),
            ],
            heel,
        )
        # Each toe has an independent bone, armour scale, sole and a curved,
        # darker nail. Flatten the actual pad vertices to a contact patch.
        m.oval("Foot bed", d + X * 0.026 * k, (0.123 * k, 0.097 * k, d.z * 0.97), pad, F.HIDE, n=18)
        m.blade(
            "Metatarsal",
            [
                (*(d - X * 0.077 * k + UP * 0.06 * k), 0.031 * k, 0.006 * k),
                (*(d - X * 0.033 * k + UP * 0.081 * k), 0.071 * k, 0.025 * k),
                (*(d + X * 0.049 * k + UP * 0.056 * k), 0.109 * k, 0.034 * k),
                (*(d + X * 0.12 * k + UP * 0.029 * k), 0.052 * k, 0.014 * k),
                (*(d + X * 0.149 * k + UP * 0.024 * k), 0.007 * k, 0.002 * k),
            ],
            (0.28, 0, 1),
            pad,
            thickness=0.018 * k,
            n=11,
        )

        def sole(p, r, owner):
            o = m.oval("Pad", p, r, owner, F.SOLE, n=14)
            for vertex in o.data.vertices:
                vertex.co.z = max(0.001, vertex.co.z)

        sole(d + X * 0.016 * k - UP * 0.045 * k, (0.088 * k, 0.082 * k, 0.052 * k), pad)
        for i in (-1, 0, 1):
            t = d + X * 0.072 * k + Y * i * 0.052 * k
            end = d + V((0.181 - 0.031 * abs(i), 0.089 * i, -0.049)) * k
            name = m.bone(f"Toe{i}" + side, t, end, pad)
            m.tube(
                "Knuckle", [(*t, 0.047 * k), (*t.lerp(end, 0.4), 0.043 * k), (*end, 0.032 * k)], name, n=14
            )
            sole((end + t) * 0.5 - UP * 0.023 * k, (0.071 * k, 0.044 * k, 0.048 * k), name)
            m.tine(
                "Talon",
                [
                    (*(end - X * 0.016 * k + UP * 0.013 * k), 0.034 * k),
                    (*(end + X * 0.029 * k + Y * 0.009 * k * i), 0.027 * k),
                    (end.x + 0.064 * k, end.y + 0.019 * k * i, 0.004, 0.001 * k),
                ],
                name,
                F.NAIL,
                n=12,
                steps=3,
            )
            m.tube(
                "Scale",
                [
                    (*(t + UP * 0.032 * k), 0.027 * k, 0.012 * k),
                    (*(t.lerp(end, 0.61) + UP * 0.037 * k), 0.046 * k, 0.018 * k),
                    (*(end + UP * 0.019 * k), 0.013 * k, 0.012 * k),
                ],
                name,
                F.SHELL,
                n=10,
            )


def forelimb(m, s, side, a, b, c, k):
    """Arm laid along two bones. Both the triceps and the radii are visible."""
    a, b, c = map(V, (a, b, c))
    lateral = Y * s
    upper = m.bone("Arm" + side, a, b, "Thorax")
    lower = m.bone("Forearm" + side, b, c, upper)
    m.wrist[side] = c
    with m.flesh("Deltoid to wrist" + side, chain(m, [upper, lower], [0.126 * k]), 4800 if k > 1 else 3650):
        m.oval("Deltoid", a, (0.157 * k, 0.149 * k, 0.139 * k), n=20)
        m.tube(
            "Arm",
            [
                (*a, 0.128 * k),
                (*a.lerp(b, 0.45), 0.12 * k, 0.132 * k),
                (*b, 0.08 * k),
                (*(b - UP * 0.023 * k), 0.049 * k),
            ],
            n=16,
        )
        m.tube(
            "Brachialis",
            [
                (*(a + X * 0.092 * k), 0.068 * k),
                (*(a.lerp(b, 0.56) + X * 0.098 * k), 0.077 * k),
                (*(b + X * 0.022 * k), 0.038 * k),
            ],
        )
        m.tube(
            "Triceps",
            [
                (*(a - X * 0.078 * k), 0.08 * k),
                (*(a.lerp(b, 0.63) - X * 0.103 * k), 0.074 * k),
                (*(b - X * 0.053 * k), 0.045 * k),
            ],
        )
        m.tube(
            "Forearm",
            [
                (*b, 0.093 * k),
                (*b.lerp(c, 0.26), 0.116 * k, 0.118 * k),
                (*b.lerp(c, 0.62), 0.092 * k),
                (*c, 0.068 * k),
            ],
            n=18,
        )
        for i in [-1, 1]:
            m.tube(
                "Wrist flexors",
                [
                    (*(b + Y * i * 0.049 * k), 0.039 * k),
                    (*(b.lerp(c, 0.36) + Y * 0.084 * k * i), 0.051 * k),
                    (*(c + Y * i * 0.048 * k), 0.021 * k),
                ],
            )
    m.tine(
        "Elbow spur",
        [
            (*b, 0.054 * k),
            (*(b - X * 0.088 * k + lateral * 0.047 * k), 0.039 * k),
            (*(b - X * 0.177 * k + lateral * 0.069 * k + UP * 0.016 * k), 0.002 * k),
        ],
        lower,
        F.RIDGE,
        n=14,
    )
    return upper, lower


def hand(m, side, wrist, axis, out, k):
    """Opposable hook and three articulated fingers, with flexor pads."""
    a = V(wrist)
    d = V(axis).normalized()
    b = V(out).normalized()
    edge = d.cross(b).normalized()
    palm = m.bone("Palm" + side, a, a + d * 0.13 * k, "Forearm" + side)
    m.tube(
        "Palm",
        [
            (*a, 0.069 * k),
            (*(a + d * 0.063 * k), 0.105 * k, 0.077 * k),
            (*(a + d * 0.126 * k), 0.097 * k, 0.056 * k),
            (*(a + d * 0.155 * k), 0.053 * k, 0.041 * k),
        ],
        palm,
        guide=edge,
        n=18,
    )
    m.blade(
        "Hand shield",
        [
            (*(a + b * 0.044 * k), 0.041 * k, 0.013 * k),
            (*(a + b * 0.068 * k + d * 0.06 * k), 0.114 * k, 0.031 * k),
            (*(a + b * 0.052 * k + d * 0.158 * k), 0.089 * k, 0.027 * k),
            (*(a + b * 0.039 * k + d * 0.192 * k), 0.029 * k, 0.002 * k),
        ],
        b,
        palm,
        n=11,
        thickness=0.018 * k,
    )
    for i in (-1, 0, 1):
        x = a + d * (0.115 - 0.019 * abs(i)) * k + edge * i * 0.07 * k
        y = x + d * (0.116 - 0.016 * abs(i)) * k + edge * i * 0.021 * k - b * 0.019 * k
        z = y - b * 0.078 * k + d * 0.058 * k
        j = m.bone(f"Digit{i}" + side, x, y, palm)
        tip = m.bone(f"Hook{i}" + side, y, z, j)
        m.tube("Finger", [(*x, 0.044 * k), (*x.lerp(y, 0.39), 0.039 * k), (*y, 0.038 * k)], j, n=12)
        m.tube(
            "Knuckle",
            [(*(y - d * 0.016 * k), 0.034 * k), (*y, 0.039 * k), (*(z + b * 0.031 * k), 0.023 * k)],
            tip,
            n=12,
        )
        m.tine(
            "Hook",
            [
                (*(y + d * 0.021 * k + b * 0.014 * k), 0.028 * k),
                (*(y + d * 0.062 * k - b * 0.011 * k), 0.024 * k),
                (*z, 0.014 * k),
                (*(z - b * 0.057 * k - d * 0.02 * k), 0.0007 * k),
            ],
            tip,
            F.IVORY,
            steps=3,
        )
    t = a + d * 0.046 * k + edge * 0.07 * k
    opposable = m.bone("Thumb" + side, t, t + d * 0.062 * k - b * 0.118 * k, palm)
    m.tube(
        "Thumb",
        [
            (*t, 0.052 * k),
            (*(t + edge * 0.032 * k - b * 0.062 * k), 0.043 * k),
            (*(t + edge * 0.009 * k - b * 0.119 * k + d * 0.04 * k), 0.036 * k),
        ],
        opposable,
    )
    m.tine(
        "Thumb talon",
        [
            (*(t - b * 0.118 * k + d * 0.03 * k), 0.036 * k),
            (*(t - b * 0.136 * k + d * 0.064 * k), 0.023 * k),
            (*(t - b * 0.124 * k + d * 0.121 * k - edge * 0.023 * k), 0.001 * k),
        ],
        opposable,
    )
    return palm
