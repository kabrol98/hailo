"""Apex animation library. Controller times are measured in seconds, 60 Hz.

At run time opening, target tracking, leg damage and the angle of the Colossus
hull come from the fight itself. The standalone clips also cover those poses.
"""

from math import cos, pi, sin, tau

from mathutils import Matrix
from mathutils import Vector as V
from motion import Animator, angles, curve, pulse, solve
from performance import FPS, Player, axis, bake as perform, ramp, record
from tissue import SIDES, UP, X, Y


def advance(u, period, support, speed, lift):
    """Zero slip in contact, matching velocities at touchdown and release."""
    swing = max(0, (u - support) / (1 - support))
    offset = period * speed * (support * 0.5 - u + ramp(swing, 0, 1))
    high = sin(pi * swing) ** 2
    return V((offset, 0, lift * high * (1 + 0.33 * cos(swing * pi)))), swing


class Apex(Player):
    def __init__(self, m, rig):
        Animator.__init__(self, rig)
        self.m = m
        self.floor = None

    def evaluate(self, clip, f, count):
        self.clip = clip
        self.u = u = f / count
        self.beat = b = tau * u
        self.sec = f / FPS
        self.period = count / FPS
        self.pose = {"Root": Matrix.Identity(4)}
        self.hurt = 0
        self.scan = (
            curve(u, (0, 0), (0.21, 0.07), (0.29, 0.91), (0.51, 0.63), (0.692, -0.578), (0.897, 0))
            if clip == "Idle"
            else 0
        )
        self.shock = 0
        self.fall = (
            curve(u, (0, 0), (0.122, 0.033), (0.39, 0.667), (0.514, 1), (0.621, 0.923), (0.798, 1))
            if clip == "Death"
            else 0
        )
        self.breath = (sin(b) + 0.145 * sin(2 * b - 0.38)) * (1 - self.fall)
        getattr(self, self.m.kind)()
        self.face()
        # Rigid gameplay parts stay on their owning actor/collider in game.
        # Keep them with the parent in the artist's portable rig, too.
        for name in self.m.attachments:
            self.pivot(name, angles())
        assert not (self.pose.keys() ^ self.origin.keys()), self.pose.keys() ^ self.origin.keys()

    def brood_mother(self):
        clip = self.clip
        u, t, b = self.u, self.sec, self.beat
        walk = clip == "Walk"
        run = clip == "Run"
        move = walk or run
        stomp = clip == "Stomp"
        charge = clip == "Gather"
        brace = clip == "Stagger"
        fall = self.fall
        rush = ramp(u, 0, 0.78) if charge else float(run)
        stagger = (
            curve(u, (0, 0), (0.11, 1), (0.297, 0.63), (0.54, 0.882), (0.73, 0.55), (0.97, 0)) if brace else 0
        )
        spit = (
            curve(t, (0, 0), (0.39, 1), (0.48, 0.71), (0.55, -0.61), (0.66, 0.231), (0.87, 0))
            if clip == "Spit"
            else 0
        )
        gape = pulse(t, 0.14, 0.495, 0.884) if clip == "Spit" else 0
        lift = curve(t, (0, 0), (0.17, -0.143), (0.46, 0.92), (0.556, 1), (0.75, 0)) if stomp else 0
        hit = curve(t, (0, 0), (0.606, 0), (0.75, 1), (0.873, 0.59), (0.978, 0.71), (1.26, 0)) if stomp else 0
        self.shock = max(hit, 0.91 * stagger)
        breath = self.breath
        heave = 0.053 * breath
        pitch = 0.812 * sin(b - 0.41)
        roll = 0.754 * sin(b)
        if move:
            heave = (-0.069 * cos(b * 2 - 0.76) + 0.018 * sin(4 * b)) if walk else 0.131 * sin(b - 0.93)
            pitch = 1.26 * sin(b) if walk else 3.79 * cos(b)
            roll = 1.31 * cos(b - 0.16) if walk else 0.91 * sin(b)
        offset = V(
            (
                0.13 * hit - 0.17 * lift - 0.14 * stagger - 0.138 * spit,
                0.038 * sin(b),
                heave + 0.174 * lift - 0.154 * rush - 0.219 * hit - 0.253 * stagger - 1.045 * fall,
            )
        )
        self.relative(
            "Root",
            self.origin["Root"] + offset,
            angles(
                pitch - 7.74 * lift + 4.1 * hit + 3 * rush - 1.65 * spit + 2.47 * fall,
                self.scan * 1.955 + stagger * 6.36,
                roll + stagger * 4 + 9.4 * fall,
            ),
        )
        self.pivot(
            "Abdomen", angles(-0.544 * breath - 4.2 * lift + 1.71 * rush - 3.34 * fall, 1.52 * sin(b - 0.39))
        )
        self.pivot("Thorax", angles(0.706 * breath - 6.1 * lift + 4.3 * hit + 1.74 * rush - 2.43 * spit))
        shake = sin(10 * b) * ramp(u, 0.45, 1) if charge else 0
        self.pivot(
            "Neck",
            angles(
                1.95 * sin(b - 0.525) + rush * 5 + 3.15 * hit - 9 * spit,
                3.12 * self.scan - 5 * stagger,
                3.37 * stagger,
            ),
        )
        self.pivot(
            "Skull",
            angles(
                2.38 * sin(b - 0.981) + 9.1 * rush + 4.953 * stagger - 8.13 * spit + 7 * hit + 6 * fall,
                8 * self.scan + 1.71 * shake - 4.97 * stagger,
                -8 * stagger + 1.18 * shake,
            ),
        )
        self.pivot(
            "Jaw",
            angles(
                2.75
                + 2.3 * breath
                + 26.3 * gape
                + 12 * lift
                + 6.93 * hit
                + 17 * stagger
                + 9 * rush
                + 6 * fall
            ),
        )
        for s, side in SIDES:
            self.pivot(
                "Mandible" + side,
                angles(
                    -1.12 * breath - 12 * gape,
                    s * (4.24 * breath + 19.55 * gape + 7 * lift + 8 * rush - 3 * stagger),
                ),
            )
            self.pivot(
                "Whisker" + side,
                angles(
                    9 * sin(b - 0.726) + 15 * hit + 7.4 * fall,
                    s * (8.13 * cos(b - 0.618) + 19 * rush + 10.2 * lift + 2.63 * shake),
                ),
            )
            for j in range(6):
                self.pivot(
                    f"Case{j}" + side,
                    angles(
                        -2.81 * hit,
                        0,
                        s * (1.98 * sin(b - 0.35 * j) + 6 * lift + 3 * rush + 7.69 * stagger + 7 * fall),
                    ),
                )
            for j in range(3):
                self.pivot(
                    f"Style{j}" + side,
                    angles(
                        8.31 * sin(b - 0.66 * j) + 11.2 * lift,
                        s * (7.56 * cos(b - 0.415 * j) + 1.55 * shake + 7.61 * stagger),
                    ),
                )
            for j in range(2):
                self.stride(j, s, side, walk, run, lift, hit, stagger)

    def stride(self, j, s, side, walk, run, lift, hit, stagger):
        suffix = str(j) + side
        hip, thigh, heel, foot = [k + suffix for k in ("Coxa", "Tibia", "Tarsus", "Foot")]
        a, b, c, d = [self.origin[k] for k in (hip, thigh, heel, foot)]
        start = self.pose[self.bones[hip].parent.name] @ a
        point = d.copy()
        phase = high = 0
        if walk or run:
            if run:
                cycle = (self.u + 0.077 * s + 0.478 * j) % 1
                travel, phase = advance(cycle, self.period, 0.267, 15, 0.67)
            else:
                cycle = (self.u + 0.25 * j + (0.5 if s > 0 else 0)) % 1
                travel, phase = advance(cycle, self.period, 0.643, 2.3, 0.378)
            high = sin(phase * pi) ** 2
            point += travel + Y * s * 0.162 * high
        if j == 0:
            point += V((-0.111, s * 0.146, 1.2)) * max(0, lift)
        point += V((-0.593 if j else 0.258, s * 0.594, 0)) * self.fall
        pitch = 31 * high - 24 * (lift if not j else 0) + 22 * self.fall - 14 * hit
        hock = point + angles(pitch, -8 * s * high) @ (c - d)
        reach = (a - b).length + (c - b).length - 0.002
        if (start - hock).length > reach:
            # Rotate the distal segment about a stationary toe instead of
            # stretching it when the chest rises at the edge of support.
            toward = (start - point).normalized()
            axial = ((start - point).length ** 2 + (d - c).length ** 2 - reach**2) / (
                2 * (start - point).length
            )
            off = (hock - point) - toward * toward.dot(hock - point)
            hock = point + toward * axial + off.normalized() * max(0, (d - c).length ** 2 - axial**2) ** 0.5
        pole = V((1, 0.18 * s, 0.184)) if not j else V((0.493, s, 0.754))
        knee, ankle = solve(a, b, c, start, hock, pole)
        self.plant_errors.append((ankle - hock).length)
        self.plant_errors.append(abs((ankle - point).length - (c - d).length))
        self.set_link(hip, start, knee)
        self.set_link(thigh, knee, ankle)
        self.set_link(heel, ankle, point)
        self.relative(
            foot,
            point,
            angles(
                26 * high * cos(phase * pi) + 12 * max(0, lift) * (1 - j),
                s * (11 * high + 17 * self.fall),
                s * 5 * high,
            ),
        )

    def lancer_spire(self):
        opened = ramp(self.u, 0, 1) if self.clip == "Open" else 0
        focus = ramp(self.u, 0, 1) if self.clip == "Focus" else 0
        f = self.fall
        self.pivot("Heart", angles(0, 3 * self.breath, 3 * self.breath))
        self.pivot(
            "Lens",
            angles(0, 23 * self.breath, 23 * focus),
            UP * (0.053 * self.breath + 0.117 * focus - 0.58 * f),
        )
        for j in range(8):
            a = j * tau / 8
            self.pivot(
                f"Petal{j}", axis(Y * cos(a) - X * sin(a), 113 * opened + 101 * f + 0.741 * self.breath)
            )
        for j in range(9):
            a = j * tau / 9
            self.pivot(
                f"Prong{j}",
                axis(Y * cos(a) - X * sin(a), 2.6 * sin(self.beat - 0.6981317 * j) + 24 * focus + 67 * f),
            )

    def spine(self):
        b = self.beat
        t = self.sec
        f = self.fall
        draw = (
            curve(t, (0, 0), (0.98, 1), (1.163, 0.977), (1.3, -0.39), (1.423, 0.226), (1.731, 0))
            if self.clip == "Lash"
            else 0
        )
        expose = ramp(self.u, 0, 1) if self.clip == "Open" else 0
        self.pivot(
            "Nape",
            angles(1.054 * sin(b - 0.31), 0.928 * sin(b), 1.013 * self.breath + 1.917 * draw - 3.772 * f),
        )
        self.pivot(
            "Skull",
            angles(-0.743 * sin(b - 0.52), -1.54 * sin(b), -1.372 * sin(b - 0.16) - 2 * draw - 14.27 * f),
        )
        for i in range(3):
            self.pivot(
                f"Arm{i}",
                angles(
                    0.536 * sin(b - 0.721 * i), 0.73 * draw, 1.09 * sin(b - 0.46 * i) + 2.13 * draw - 5.6 * f
                ),
            )
            self.pivot(
                f"Claw{i}",
                angles(1.19 * sin(b - 0.84 * i), draw * 6.32, 2.043 * self.breath + 4.2 * draw - 14.3 * f),
            )
        for i in range(7):
            lag = 0.391 * i
            self.pivot(
                f"Frond{i}",
                angles(6.71 * sin(b - lag), 4.05 * sin(b - lag), 5.5 * cos(b - lag) - 22 * draw - 57 * f),
            )
            self.pivot(
                f"Tip{i}",
                angles(
                    7.17 * sin(b - lag - 0.74),
                    8 * sin(b - lag - 0.54),
                    10.72 * cos(b - lag - 0.57) - 14.39 * draw - 24 * f,
                ),
            )
        for s, side in SIDES:
            self.pivot("Cowl" + side, angles(-s * (3.2 * self.breath + 33 * expose + 6 * draw + 21 * f)))

    def colossus(self):
        b = self.beat
        t = self.sec
        f = self.fall
        walk = self.clip == "Walk"
        spit = pulse(t, 0, 0.175, 0.672) if self.clip == "Spit" else 0
        topple = (
            curve(self.u, (0, 0), (0.48, 0.88), (0.587, 1), (0.751, 0.968), (0.95, 1))
            if self.clip == "Topple"
            else 0
        )
        self.relative(
            "Root",
            self.origin["Root"] + UP * (0.112 * self.breath - 6.6 * topple - 1.406 * f),
            angles(1.76 * topple + 1.17 * f, 0.474 * sin(b), 9 * topple + 2.812 * f),
        )
        self.pivot(
            "Skull", angles(1.931 * sin(b - 0.41) - 6.51 * spit + 6.934 * f, 5 * self.scan, -3.525 * topple)
        )
        self.pivot("Jaw", angles(2 + 1.51 * sin(b - 1.187) + 26.416 * spit + 5.8 * topple + 10.981 * f))
        self.pivot("Heart", angles(2.3 * self.breath), UP * (-0.15 * self.breath - 0.188 * spit))
        for s, side in SIDES:
            self.pivot(
                "Mandible" + side,
                angles(-3.196 * self.breath - 17 * spit, s * (2.45 * sin(b - 0.55) + 17 * spit + 8 * f)),
            )
            for j in range(7):
                self.pivot(
                    f"Valve{j}" + side,
                    angles(
                        1.13 * sin(b - 0.48 * j),
                        0,
                        s * (2.32 * sin(b - 0.499 * j) + 8 * spit + 6.471 * topple + 16 * f),
                    ),
                )
        for i in range(4):
            names = [part + str(i) for part in ("Upper", "Lower", "Foot")]
            a, c, d = [self.origin[k] for k in names]
            start = self.pose["Root"] @ a
            cycle = (self.u + (0.5 if i in (1, 2) else 0)) % 1
            travel, swing = advance(cycle, self.period, 0.63, 1.34, 1.96) if walk else (V(), 0)
            foot = d + travel
            pole = V((d.x - a.x, d.y - a.y, 3.6))
            knee, end = solve(a, c, d, start, foot, pole)
            self.set_link(names[0], start, knee)
            self.set_link(names[1], knee, end)
            self.relative(names[2], end, angles(16 * sin(pi * swing) ** 2))


def bake(m, rig):
    if m.kind == "rime":
        return perform(m, rig)
    if m.kind == "brood_mother":
        m.signals.update(Walk=dict(speed=2.3, stance=0.643), Run=dict(speed=15.0, stance=0.267))
    counts = {
        "brood_mother": dict(Idle=223, Walk=62, Run=28, Gather=66, Stomp=76, Spit=54, Stagger=91, Death=96),
        "lancer_spire": dict(Idle=171, Open=38, Focus=96, Death=111),
        "spine": dict(Idle=199, Lash=105, Open=49, Death=114),
        "colossus": dict(Idle=224, Walk=126, Topple=135, Spit=42, Death=121),
    }[m.kind]
    return record(Apex(m, rig), counts, ("Idle", "Walk", "Run"))
