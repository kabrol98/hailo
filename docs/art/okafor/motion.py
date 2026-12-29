"""Okafor's clips, 60 Hz. Each is a function of time that returns a Pose."""
import json
import sys
from math import cos, pi, sin, tau

import numpy as np

import body
import rig
from body import Pose, unit
from rig import OUT

FPS = 60
CLIPS = {}


def clip(name, length, loop=False, **meta):
    def wrap(fn):
        CLIPS[name] = dict(fn=fn, length=length, loop=loop, **meta)
        return fn
    return wrap


def ease(t, a, b):
    x = min(1.0, max(0.0, (t - a) / (b - a)))
    return x * x * x * (x * (6 * x - 15) + 10)


v = lambda *a: np.array(a, float)


class Key:
    """Smooth curve through (time, value) pairs. Values may be vectors. The
    slope is zero wherever the direction turns, so a hold really holds."""

    def __init__(self, *keys):
        from scipy.interpolate import PchipInterpolator
        t, x = zip(*keys)
        x = np.array([np.atleast_1d(np.asarray(k, float)) for k in x])
        t = np.r_[t[0] - 1, t, t[-1] + 1]
        self.f = PchipInterpolator(t, np.r_[x[:1], x, x[-1:]])
        self.a, self.b, self.n = t[1], t[-2], x.shape[1]

    def __call__(self, t):
        y = self.f(min(max(t, self.a), self.b))
        return y if self.n > 1 else float(y[0])


def kick(tau, rise=.012, fall=.05):
    """What one shot does to something: up fast, back slowly."""
    if tau < 0:
        return 0.0
    return (1 - np.exp(-tau / rise)) * np.exp(-tau / fall) * (1 + rise / fall) ** 1.5


SHOT = .095                             # the carbine's cadence in scripts/weapons.gd


def burst(t, length, delay=0.0, **kw):
    """Every shot of a loop that is still being felt."""
    return sum(kick(t - delay - k * SHOT, **kw) for k in range(-6, round(length / SHOT)) if t - delay - k * SHOT > 0)


def aim(p, gun=(.118, 1.440, -.515), yaw=32):
    """Shouldered: bladed to his right, cheek down on the stock."""
    p.hips_e = v(yaw * .50, 4, 0)
    p.spine = v(yaw * .20, 5, -1)
    p.chest = v(yaw * .30, 6, -1)
    p.head = v(1, 5, 7)
    p.gun, p.gun_e = v(*gun), v(0, 0, 0)
    p.clav = {"R": v(4, 3), "L": v(9, 0)}
    p.elbow = {"R": v(.75, -.85, .15), "L": v(-.50, -1, .35)}
    return p


def shoot(p, t, length, scale=1.0):
    """Recoil runs back through the gun, the shoulder, the chest and the head, each later than the last."""
    g = burst(t, length, rise=.007, fall=.034) * scale
    c = burst(t, length, .014, rise=.014, fall=.055) * scale
    h = burst(t, length, .030, rise=.018, fall=.060) * scale
    p.gun = p.gun + v(.0010 * g, .0016 * g, .0150 * g)
    p.gun_e = p.gun_e + v(.12 * g, -.62 * g, .25 * g)
    p.clav["R"] = p.clav["R"] + v(-3.6 * g, 1.1 * g)
    p.clav["L"] = p.clav["L"] + v(-1.4 * g, .5 * g)
    p.chest = p.chest + v(1.0 * c, -1.15 * c, .30 * c)
    p.spine = p.spine + v(.3 * c, -.45 * c, 0)
    p.hips = p.hips + v(0, -.0010 * c, .0042 * c)
    p.head = p.head + v(.30 * h, -.55 * h, .30 * h)
    p.trigger = 1.0
    return p


def stride(p, t, T, speed, duty, width, lift, centre=0.0, back=False, heel=34, strike=14, phase=0.0):
    """Feet of a walk on the spot. A planted ball moves with the floor at exactly
    `speed`; the swing leaves and lands with the floor's velocity."""
    span = speed * T * duty
    sign = -1 if back else 1
    out = {}
    for s in body.SIDES:
        u = (t / T + phase + (.5 if s == "L" else 0)) % 1
        x = 1 if s == "R" else -1
        if u < duty:
            k = u / duty
            z = sign * span * (k - .5)
            y = up = tilt = 0.0
            if not back:
                up = heel * ease(k, .62, 1.0) ** 1.15
                tilt = strike * (1 - ease(k, 0, .17))
            else:
                # backwards: down on the ball, then the heel; off again from the ball
                up = 26 * (1 - ease(k, .0, .30)) + 9 * ease(k, .80, 1.0)
            side = 0.0
            p.planted[s] = tilt < .4
        else:
            k = (u - duty) / (1 - duty)
            gap = T * (1 - duty)
            m = speed * gap * sign
            a, b = sign * span / 2, -sign * span / 2
            h00, h10, h01, h11 = 2 * k ** 3 - 3 * k * k + 1, k ** 3 - 2 * k * k + k, -2 * k ** 3 + 3 * k * k, k ** 3 - k * k
            z = h00 * a + h10 * m + h01 * b + h11 * m
            y = lift * sin(pi * k ** .85) ** 2 * (1 + .25 * (1 - k))
            if not back:
                up = heel * (1 - ease(k, .05, .75)) + 10 * sin(pi * min(1, k * 1.6)) * (k < .625)
                tilt = strike * ease(k, .55, 1.0) - 12 * sin(pi * k) * (k < .5) * 0
            else:
                up, tilt = 9 + 17 * ease(k, .1, .9) + 16 * sin(pi * k) ** 2, 0.0
            side = .018 * sin(pi * k)
            p.planted[s] = False
        y += .222 * sin(np.radians(tilt))
        p.foot[s] = v(x * (width + side), y, z + centre)
        p.foot_e[s] = v(x * 9, tilt, 0)
        p.lift[s] = up
        out[s] = u
    return out


@clip("Idle", 4.0, loop=True)
def idle(t):
    """Low ready: the gun hangs across him, weight on one leg then the other."""
    w = tau * t / 4.0
    p = Pose()
    p.planted = {"R": True, "L": True}
    breath = sin(w * 1 - .5) + .18 * sin(2 * w)          # one deep breath a loop
    late = sin(w - 1.15) + .18 * sin(2 * w - .9)
    shift = sin(w + .9)
    p.foot = {"R": v(.165, 0, -.02), "L": v(-.150, 0, -.215)}
    p.foot_e = {"R": v(24, 0, 0), "L": v(-7, 0, 0)}
    p.knee = {"R": v(.42, 0, -1), "L": v(-.10, 0, -1)}
    p.hips = v(.012 + .013 * shift, .952 + .003 * breath - .003 * cos(2 * w), -.030 + .004 * sin(w * 2))
    p.hips_e = v(14 + 1.2 * shift, 2.0, -1.4 * shift)
    p.spine = v(4, 3.2 - .7 * breath, 1.0 * shift)
    p.chest = v(8 - .8 * shift, 5.0 - 1.4 * breath, .6 * shift)
    p.head = v(-2 + 3.0 * sin(w + 2.2) + 1.2 * sin(2 * w + .4), 4 + 1.1 * late, .8 * sin(w + 1.6))
    rise = .0065 * late
    p.gun = v(.022 + .006 * shift, 1.205 + rise, -.372 + .004 * breath)
    p.gun_e = v(-42 + .9 * shift, 31 - 1.1 * late, 7 + .7 * sin(w + 2.6))
    p.clav = {"R": v(6, 2 + 1.7 * breath), "L": v(16, 1 + 1.7 * breath)}
    p.elbow = {"R": v(.55, -.95, .55), "L": v(-.60, -.95, .10)}
    return p


# ---------------------------------------------------------------- moving
CREEP = dict(T=.96, speed=1.4, duty=.62)


def creep_pose(t):
    T, speed, duty = CREEP["T"], CREEP["speed"], CREEP["duty"]
    p = Pose()
    p.planted = {"R": True, "L": True}
    stride(p, t, T, speed, duty, .118, .085, centre=.035, heel=40)
    w = tau * t / T                                  # right heel down at 0
    # lowest just after each heel, highest as the other leg passes
    dip = cos(2 * w - .95)
    late = cos(2 * w - 1.75)
    over = sin(w - .10)                              # toward the leg that carries him
    aim(p, gun=(.112, 1.262, -.610), yaw=32)
    p.hips = v(.026 * over, .765 - .017 * dip, .010 + .010 * sin(2 * w))
    p.hips_e = v(15 + 6.0 * cos(w), 17 + 1.6 * dip, -2.4 * over)
    p.spine = v(7 - 2.6 * cos(w - .35), 11 + .8 * late, 1.4 * over)
    p.chest = v(10 - 3.2 * cos(w - .55), 8 + 1.2 * late, 1.0 * sin(w - .5))
    p.head = v(1 + .8 * cos(w - .9), 7 - .8 * late, 6 - .7 * over)
    # the gun floats: a quarter of the body's bob, and late
    p.gun = p.gun + v(.007 * sin(w - .5), -.0052 * cos(2 * w - 1.9), .004 * sin(2 * w - .8))
    p.gun_e = v(-.6 * cos(w - .8), .7 * cos(2 * w - 2.3), 1.0 * sin(w - .6))
    p.clav["R"] = v(5 + 1.2 * cos(w), 4 + .8 * late)
    p.clav["L"] = v(10, 1 + .8 * late)
    p.knee = {"R": v(.26, 0, -1), "L": v(-.26, 0, -1)}
    return p


@clip("Creep", CREEP["T"], loop=True, speed=CREEP["speed"])
def creep(t):
    """Crouched advance with the gun up."""
    return creep_pose(t)


BRACE = 1.14


def brace_pose(t, length):
    p = aim(Pose())
    w = tau * t / length
    p.foot = {"R": v(.185, 0, .215), "L": v(-.150, 0, -.300)}
    p.foot_e = {"R": v(38, 0, 0), "L": v(4, 0, 0)}
    p.knee = {"R": v(.62, 0, -1), "L": v(-.16, 0, -1)}
    p.hips = v(.004 + .004 * sin(w), .868 + .004 * cos(w), -.070)
    p.planted = {"R": True, "L": True}
    # he leans on the recoil, and the muzzle wanders and is pulled back
    p.gun = p.gun + v(.003 * sin(w + .6), -.045 + .003 * sin(w - .4), -.045 + .004 * cos(w))
    p.gun_e = v(.55 * sin(w + 1.1), -.35 * cos(w + .2), 0)
    p.hips_e, p.spine, p.chest = p.hips_e + v(0, 4, 0), p.spine + v(0, 2, 0), p.chest + v(0, 2, 0)
    return p


@clip("Fire", BRACE, loop=True, shot=SHOT)
def fire(t):
    """Braced, automatic."""
    return shoot(brace_pose(t, BRACE), t, BRACE)


BACK = dict(T=.76, speed=1.8, duty=.58)


@clip("Backpedal", BACK["T"], loop=True, speed=-BACK["speed"], shot=SHOT)
def backpedal(t):
    """Gives ground without taking the gun off the target."""
    T = BACK["T"]
    p = aim(Pose(), gun=(.118, 1.395, -.505), yaw=30)
    stride(p, t, T, BACK["speed"], BACK["duty"], .128, .075, centre=-.03, back=True)
    w = tau * t / T
    dip = cos(2 * w - 1.1)
    late = cos(2 * w - 2.0)
    over = sin(w - .15)
    p.hips = v(.030 * over, .868 - .019 * dip, .035 + .008 * sin(2 * w))
    p.hips_e = v(14 - 7 * cos(w), 7 - 1.2 * dip, -2.8 * over)
    p.spine = v(6 + 3 * cos(w - .3), 5 + 1.2 * late, 1.6 * over)
    p.chest = v(10 + 3.2 * cos(w - .5), 7 + 1.4 * late, 1.1 * sin(w - .6))
    p.head = v(1, 6 - .9 * late, 7 - .8 * over)
    p.gun = p.gun + v(.010 * sin(w - .6), -.010 * cos(2 * w - 2.0), .006 * sin(2 * w - .9))
    p.gun_e = v(.9 * sin(w - .9), .8 * cos(2 * w - 2.4), 1.2 * sin(w - .7))
    p.knee = {"R": v(.30, 0, -1), "L": v(-.26, 0, -1)}
    return shoot(p, t, T, .9)


# ---------------------------------------------------------------- kneeling
BREATH = 3.0
_KNEEL = dict(
    hips=v(.022, .578, .040), hips_e=v(10, 4, 1.5), spine=v(4, 5, -1), chest=v(4, 6, -1.5), head=v(0, 3, 0),
    gun=v(.235, 1.000, -.345), gun_e=v(-9, 17, -6))


def kneel(t):
    """Right knee down, left fist up. Breath is a function of t alone, so Hold runs into Look."""
    p = Pose()
    b = sin(tau * t / BREATH - .4)
    late = sin(tau * t / BREATH - 1.1)
    k = _KNEEL
    p.hips = k["hips"] + v(0, .0016 * b, 0)
    p.hips_e, p.spine, p.chest = k["hips_e"], k["spine"] - v(0, .7 * b, 0), k["chest"] - v(0, 1.3 * b, 0)
    p.head = k["head"] + v(.5 * late, .7 * late, 0)
    p.foot = {"R": v(.118, 0, .455), "L": v(-.150, 0, -.375)}
    p.foot_e = {"R": v(4, 0, 0), "L": v(-8, 0, 0)}
    p.lift = {"R": 74.0, "L": 0.0}
    p.knee = {"R": v(.16, -.7, -1), "L": v(-.30, .3, -1)}
    p.gun, p.gun_e = k["gun"] + v(0, .0050 * late, 0), k["gun_e"] + v(0, -.5 * late, 0)
    p.clav = {"R": v(2, 2 + 1.5 * b), "L": v(-4, 6 + 1.5 * b)}
    p.elbow = {"R": v(.60, -.9, .55), "L": v(-1.0, -.50, -.25)}
    p.on["L"] = 0.0
    p.hand["L"] = v(-.395, 1.305 + .005 * late, -.150)
    p.palm["L"] = (v(.10, 1, -.06), v(-.42, .02, .90))
    p.grip["L"] = ("fist", "fist", 0.0)
    p.planted = {"R": True, "L": True}
    return p


def mix(a, b, k, body_k=None):
    """Blends two poses channel by channel: targets, not joints."""
    p = Pose()
    for n in ("hips", "hips_e", "spine", "chest", "head", "gun", "gun_e"):
        setattr(p, n, getattr(a, n) * (1 - k) + getattr(b, n) * k)
    for n in ("foot", "foot_e", "lift", "knee", "elbow", "clav"):
        setattr(p, n, {s: getattr(a, n)[s] * (1 - k) + getattr(b, n)[s] * k for s in body.SIDES})
    return p


# the creep frame he stops on: left heel just down, right leg trailing
STOP = CREEP["T"] * .53


@clip("Hold", 3.0)
def hold(t):
    """Out of the creep, down on one knee, fist up. Then nothing but breath."""
    a, b = creep_pose(STOP), kneel(t)
    drop = ease(t, .02, .62)
    p = mix(a, b, drop)
    p.gun = p.gun + v(.02, 0, -.10) * sin(pi * drop)
    # he is still travelling: the front leg takes it, then he sits back
    p.hips = p.hips + v(0, 0, -1).astype(float) * Key((0, 0), (.20, .125), (.46, .085), (.74, -.014), (1.05, 0))(t)
    p.hips = p.hips + v(0, Key((.44, 0), (.60, -.012), (.76, .007), (.98, 0))(t), 0)
    p.spine = p.spine + v(0, Key((0, 0), (.24, 4), (.62, 8), (.90, -1.6), (1.25, 0))(t), 0)
    p.chest = p.chest + v(0, Key((0, 0), (.30, 3), (.70, 6), (1.0, -1.5), (1.35, 0))(t), Key((.3, 0), (.62, 2), (1.0, 0))(t))
    p.head = p.head + v(Key((.5, 0), (.95, -9), (1.35, -10), (1.75, 8), (2.15, 9), (2.6, 0))(t), Key((0, 0), (.30, -5), (.68, 7), (.98, -1.5), (1.3, 0))(t), 0)
    # feet: the front one has landed and stays; the back toes dig in where they are
    front = a.foot["L"] * v(1, 0, 1)
    p.foot["L"] = v(front[0], a.foot["L"][1] * (1 - ease(t, 0, .13)), front[2])
    p.foot_e["L"] = v(a.foot_e["L"][0], a.foot_e["L"][1] * (1 - ease(t, 0, .13)), 0)
    p.foot["R"] = a.foot["R"] * v(1, 0, 1)
    p.foot_e["R"] = v(a.foot_e["R"][0], 0, 0)
    p.lift["R"] = Key((0, a.lift["R"]), (.30, 52), (.62, 78), (.80, 73), (1.0, 74))(t)
    p.lift["L"] = 0.0
    p.planted = {"R": True, "L": t > .14}
    # the fist: off the gun, a small dip, then up past its mark and back
    p.on["L"] = 1 - ease(t, .14, .44)
    path = Key((.20, (-.10, .985, -.50)), (.36, (-.200, .930, -.420)), (.58, (-.400, 1.080, -.300)), (.80, (-.402, 1.340, -.140)),
               (.96, (-.394, 1.297, -.153)), (1.14, (-.395, 1.305, -.150)))
    p.hand["L"] = path(t) + v(0, b.hand["L"][1] - 1.305, 0)
    turn = ease(t, .36, .80)
    fingers, back_ = v(.35, -.05, -1) * (1 - turn) + b.palm["L"][0] * turn, v(-.75, .45, .10) * (1 - turn) + b.palm["L"][1] * turn
    p.palm["L"] = (unit(fingers), unit(back_))
    p.grip["L"] = ("fore", "fist", ease(t, .24, .62)) if t < .62 else ("fist", "fist", 0.0)
    return p


@clip("Look", 3.0)
def look(t):
    """Holds the fist, turns the helmet to the player, turns back."""
    p = hold(3.0)
    q = kneel(t)
    for n in ("spine", "chest", "gun", "gun_e", "clav", "hips"):
        setattr(p, n, getattr(q, n))
    p.hand["L"] = q.hand["L"]
    # the head leads, the shoulders give a little after it, and settle first
    turn = Key((.30, 0), (.42, -1.6), (1.02, 51.5), (1.22, 49.6), (1.45, 50), (1.98, 50), (2.08, 51), (2.62, -1.2), (2.82, 0))(t)
    follow = Key((.48, 0), (1.18, 1), (2.10, 1), (2.76, 0))(t)
    nod = Key((.30, 0), (.70, 4.5), (1.05, 2), (1.42, 2), (1.58, 6.5), (1.76, 2), (1.98, 2), (2.36, 5), (2.8, 0))(t)
    p.head = q.head + v(turn, nod, -3.5 * sin(pi * min(1, max(0, turn / 50))) - 2.0 * follow)
    p.chest = p.chest + v(6.5 * follow, -.8 * follow, 1.2 * follow)
    p.spine = p.spine + v(3.0 * follow, 0, .5 * follow)
    p.hand["L"] = p.hand["L"] + v(.012, .004, .020) * follow
    return p


# ---------------------------------------------------------------- the blow
HIT = .10
LAND = .84
_YAW = Key((0, 0), (HIT, 4), (.20, -34), (.50, -150), (LAND, -262), (1.02, -286), (1.36, -322), (1.78, -278), (2.02, -286), (2.2, -285))
_TILT = Key((0, 0), (HIT, 0), (.24, 16), (.48, 50), (LAND, 74), (.96, 82), (1.14, 76), (1.36, 78), (1.8, 67), (2.2, 67))
_X = Key((0, 0), (HIT, 0), (.14, -.12), (LAND, -3.36), (1.02, -3.98), (1.30, -4.58), (1.62, -4.92), (1.90, -5.0), (2.2, -5.0))


def thrown_height(t):
    """Free flight until his back meets the ground; after that floor() decides."""
    if t < HIT:
        return .90
    k = t - HIT
    return .90 + 3.05 * k - 4.905 * k * k


@clip("Thrown", 2.2, floor=(LAND - .04, 1.0))
def thrown(t):
    """Struck from his right: folds round the blow, spins in the air, lands on his pack, slides, rolls to rest."""
    a = brace_pose(0, BRACE)
    go = ease(t, HIT - .02, HIT + .14)
    p = mix(a, a, 0)
    p.root = v(_X(t), 0, Key((0, 0), (HIT, 0), (LAND, .34), (1.4, .52), (2.2, .55))(t))
    p.planted = {"R": t < HIT, "L": t < HIT}
    air = v(0, thrown_height(t), 0)
    p.hips = a.hips * (1 - go) + air * go
    if t > HIT:
        p.hips = p.hips + v(0, max(0, .0), 0)
    # tilt about the way he came, spin about his own spine
    p.hips_e = a.hips_e * (1 - go)
    p.spin = (_YAW(t), _TILT(t))
    fold = Key((0, 0), (HIT, 0), (.19, 1), (.40, .45), (.70, .30), (LAND + .04, -.15), (1.02, .55), (1.35, .15), (2.2, .20))(t)
    limp = ease(t, .9, 1.7)
    p.spine = a.spine * (1 - go) + v(-10 * fold, 12 * fold - 9 * limp, -20 * fold)
    p.chest = a.chest * (1 - go) + v(-8 * fold, 9 * fold - 13 * limp, -17 * fold)
    # the head is left behind by the blow and thrown forward by the landing
    p.head_free = go
    p.head = a.head * (1 - go) + v(Key((HIT, 0), (.20, 24), (.45, -18), (.8, -8), (1.05, 10), (1.5, -26), (2.2, -30))(t),
                                   Key((HIT, 0), (.20, -8), (.42, 14), (.78, 18), (LAND + .07, 38), (1.06, -14), (1.32, 4), (1.75, -12), (2.2, -9))(t),
                                   Key((HIT, 0), (.20, 30), (.42, -14), (.8, 6), (1.3, 0), (2.2, -4))(t))
    # legs trail, whip over, and drop after the hips
    p.feet_in = go
    R = Key((HIT, (.18, -.86, .10)), (.24, (.40, -.72, .16)), (.46, (.30, -.66, .42)), (.70, (.26, -.62, -.24)), (.88, (.24, -.56, -.46)), (1.08, (.26, -.74, -.12)), (1.5, (.25, -.76, -.10)), (2.2, (.26, -.75, -.16)))
    L = Key((HIT, (-.12, -.86, -.26)), (.24, (.10, -.80, .02)), (.46, (-.18, -.76, .30)), (.70, (-.22, -.56, .06)), (.90, (-.24, -.50, -.40)), (1.14, (-.20, -.64, -.34)), (1.6, (-.16, -.66, -.30)), (2.2, (-.15, -.66, -.28)))
    p.foot = {"R": a.foot["R"] * (1 - go) + R(t) * go, "L": a.foot["L"] * (1 - go) + L(t) * go}
    p.foot_e = {"R": v(24, -42 * go, 0), "L": v(-12, -36 * go, 0)}
    p.lift = {"R": 0.0, "L": 0.0}
    p.knee = {"R": v(.45, 0, -1), "L": v(-.35, 0, -1)}
    # arms: the blow tears both hands off the gun; they lag the spin and slap down after him
    off = ease(t, HIT - .01, HIT + .20)
    p.on = {"R": 1 - off, "L": 1 - off}
    p.hands_in = go
    R = Key((HIT, (.10, .06, -.42)), (.22, (.34, .24, -.34)), (.44, (.56, .20, .02)), (.70, (.50, .32, -.24)), (.92, (.44, .30, -.30)), (1.06, (.56, .02, .06)), (1.35, (.53, .00, .08)), (1.7, (.42, -.06, -.12)), (2.2, (.41, -.08, -.14)))
    L = Key((HIT, (-.02, .04, -.52)), (.22, (-.10, .34, -.46)), (.44, (-.48, .30, -.18)), (.70, (-.50, .40, .06)), (.92, (-.46, .36, -.22)), (1.10, (-.56, .12, .08)), (1.4, (-.55, .08, .09)), (2.2, (-.53, .06, .06)))
    p.hand = {"R": R(t), "L": L(t)}
    p.palm = {"R": (unit(v(.7, .25 - .6 * limp, -.35)), unit(v(.25, .30, 1.0 - 1.4 * limp))), "L": (unit(v(-.8, .25 - .3 * limp, -.25)), unit(v(-.2, .30, 1.0 - 1.5 * limp)))}
    flat_ = ease(t, .92, 1.12)
    p.elbow = {"R": v(.6, -.7, .5 - .6 * flat_), "L": v(-.6, -.7, .5 - 1.5 * flat_)}
    p.slack = {"R": ease(t, HIT + .02, HIT + .30), "L": ease(t, HIT + .02, HIT + .30)}
    whip = Key((HIT, 0), (.24, -30), (.48, 26), (LAND, 10), (1.0, -28), (1.3, 8), (1.8, 0), (2.2, 0))
    p.droop = {"R": whip(t), "L": whip(t - .03)}
    loosen = ease(t, HIT, .34)
    p.grip = {"R": ("grip", "limp", loosen), "L": ("fore", "limp", loosen)}
    p.lie = {
        "footR": (ease(t, 1.12, 1.62), v(.83, .200, .13), v(48, 48, -30)),
        "footL": (ease(t, 1.04, 1.50), v(.50, .030, -.20), v(80, 0, -8)),
        "handR": (ease(t, 1.34, 1.80), v(-.34, .125, .62), v(.50, -.06, .80), v(0, 1, .06)),
        "handL": (ease(t, .96, 1.20), v(-.74, .095, -.52), v(-.35, -.06, -.90), v(0, 1, -.06))}
    p.clav = {"R": v(4, 8 * (1 - limp)), "L": v(10, 8 * (1 - limp))}
    p.trigger = 0.0
    # the gun goes its own way: over and over, one bounce, flat on its side
    if t > HIT:
        k = t - HIT
        x = Key((HIT, -.02), (.90, -2.30), (1.14, -2.72), (1.50, -3.02), (2.2, -3.04))(t)
        fall = .62
        y = 1.43 + 1.55 * k - 4.905 * k * k if k < fall + .115 else .055 + .5 * max(0, .16 ** 2 - (k - fall - .115 - .16) ** 2) * 9
        z = -.42 - Key((HIT, 0), (.9, .72), (1.5, .98), (2.2, 1.0))(t)
        spin = Key((HIT, 0), (.84, 300), (1.05, 338), (1.5, 385), (2.2, 392))(t)
        flat = Key((HIT, 0), (.84, 74), (.98, 104), (1.16, 90), (2.2, 90))(t)
        r = body.rotm(body.Y, spin * .55) @ body.rotm(body.Z, flat) @ body.rotm(body.X, -26 * sin(pi * min(1, k / .74)))
        p.loose = (off, v(x, max(y, .034), z) - p.root, r)
    return p


# ---------------------------------------------------------------- down and hurt
GASP = 1.2


@clip("Hurt", 3.6, loop=True)
def hurt(t):
    """Propped against a wall on his right elbow, left hand pressed to his ribs."""
    p = Pose()
    # three breaths: a catch, a deep one, a shallow one
    w = tau * t / GASP
    n = tau * t / 3.6
    size = 1 + .28 * sin(n + .6)
    b = (sin(w) + .26 * sin(2 * w + .7)) * size
    late = (sin(w - .75) + .26 * sin(2 * w - .8)) * size
    p.hips = v(-.02, .190, .02)
    p.hips_e = v(4, -48 + .5 * b, 10)
    p.spine = v(4, 2 - 1.6 * b, 14)
    p.chest = v(8, 7 - 3.0 * b, 13 + .8 * b)
    p.head = v(-9 + 3.5 * sin(n + 1.9) + .6 * late, 23 + 2.4 * late + 3.2 * sin(n - .7), 11 + 1.5 * sin(n + .4))
    p.foot = {"R": v(.265, .0, -.870), "L": v(-.250, 0, -.560)}
    p.foot_e = {"R": v(42, 62, 16), "L": v(-16, 0, 0)}
    p.foot["R"][1] = .222 * sin(np.radians(62)) + .010
    p.knee = {"R": v(.55, 1, -.25), "L": v(-.42, 1, -.45)}
    p.clav = {"R": v(4, 15 + 2.4 * b), "L": v(18, 2 + 3.2 * b)}
    p.on = {"R": 0.0, "L": 0.0}
    # right forearm along the floor beside him, hand open on the ground
    p.hand["R"] = v(.440, .066, .035)
    p.palm["R"] = (v(.22, -.10, -1), v(.20, 1, -.06))
    p.elbow["R"] = v(.12, -1, .55)
    p.grip["R"] = ("press", "limp", .35 + .2 * sin(n + 2))
    p.planted = {"R": True, "L": True}
    # left hand on the right ribs, riding on them
    p.hands_in = 0.0
    p.press = (v(.066, .070 + .004 * b, -.222 - .004 * b), v(.98, -.22, .16), v(-.05, .14, -1))
    p.elbow["L"] = v(-.62, -.62, -.42)
    p.grip["L"] = ("press", "clasp", .18 + .10 * max(0, late))
    # the gun lies within reach
    p.loose = (1.0, v(.66, .030, -.42), body.rotm(body.Y, 24) @ body.rotm(body.Z, -90))
    return p


# ---------------------------------------------------------------- a hand up
@clip("Help", 2.4)
def help_(t):
    """Gun into the left hand, a step in, down to the player, a grip, and up."""
    p = Pose()
    step_ = ease(t, .10, .54)
    down = Key((0, 0), (.16, -.05), (.92, 1), (1.26, 1.045), (1.44, 1.07), (2.02, .06), (2.18, -.03), (2.4, 0))(t)
    pull = Key((1.30, 0), (1.44, -.10), (1.98, 1), (2.16, 1.04), (2.4, 1))(t)
    settle = Key((.44, 0), (.62, 1), (.84, 0))(t)
    z = Key((0, .20), (.14, .21), (.62, -.10), (.92, -.17), (1.44, -.19), (1.96, .015), (2.4, .0))(t)
    p.hips = v(Key((0, .02), (.30, .045), (.66, -.03), (1.3, -.02), (1.9, .035), (2.4, .015))(t), .945 - .150 * down - .014 * settle, z + .075 * max(0, down))
    p.hips_e = v(-4 + 6 * sin(pi * step_) - 10 * down + 8 * pull, 5 + 34 * down, 2 * down)
    p.spine = v(-3 - 5 * down, 4 + 16 * down - 3 * pull * (1 - down), 2 * down)
    p.chest = v(-4 - 9 * down + 10 * pull * (1 - down), 4 + 14 * down - 4 * pull * (1 - down), 5 * down)
    p.head = v(Key((0, 0), (.5, 3), (1.3, 4), (2.4, 2))(t), Key((0, 14), (.50, 27), (.95, 40), (1.44, 42), (2.05, 12), (2.4, 5))(t), Key((0, 0), (.9, 6), (1.5, 4), (2.2, 0))(t))
    p.foot = {"R": v(.150, 0, .215), "L": v(-.145, .085 * sin(pi * step_) ** 2, .38 + (-.345 - .38) * step_)}
    p.foot_e = {"R": v(16, 0, 0), "L": v(-7, 11 * sin(pi * min(1, max(0, (t - .30) / .32))), 0)}
    p.foot["L"][1] += .222 * sin(np.radians(p.foot_e["L"][1]))
    p.lift = {"R": Key((0, 0), (.25, 3), (.55, 28), (.95, 38), (1.44, 40), (1.95, 8), (2.2, 0))(t), "L": Key((0, 30), (.14, 34), (.40, 0))(t)}
    p.knee = {"R": v(.30, 0, -1), "L": v(-.28, 0, -1)}
    p.planted = {"R": True, "L": t > .64}
    # right hand: out and down, open; closes on theirs; hauls back to his hip
    p.on = {"R": 0.0, "L": 0.0}
    p.hand["R"] = Key((0, (.33, .98, .10)), (.22, (.34, .96, .13)), (.60, (.25, .82, -.42)), (.98, (.14, .520, -.755)), (1.12, (.14, .512, -.765)), (1.24, (.14, .502, -.770)),
                      (1.44, (.14, .490, -.765)), (1.70, (.15, .700, -.660)), (2.00, (.17, 1.045, -.480)), (2.18, (.172, 1.082, -.462)), (2.4, (.17, 1.070, -.468)))(t)
    f = Key((0, (0, -1, -.25)), (.55, (-.05, -.75, -.75)), (.98, (-.10, -.62, -.80)), (1.44, (-.12, -.58, -.82)), (2.05, (-.22, -.10, -1)), (2.4, (-.22, -.10, -1)))(t)
    b = Key((0, (1, 0, 0)), (.55, (.92, .30, -.10)), (.98, (.80, .42, -.40)), (1.24, (.88, .32, -.30)), (2.05, (1, .15, -.2)), (2.4, (1, .15, -.2)))(t)
    p.palm["R"] = (unit(f), unit(b))
    g = Key((0, 0), (.35, 0), (.80, 1))(t)
    p.grip["R"] = ("limp", "reach", g) if t < 1.12 else ("reach", "clasp", ease(t, 1.12, 1.30))
    p.elbow["R"] = v(.62, -.45, .65)
    p.clav["R"] = v(3 + 22 * max(0, down), 2 - 5 * down + 7 * Key((1.3, 0), (1.55, 1), (2.1, 0))(t))
    # left arm keeps the gun out of the way and swings back for balance
    swing = Key((0, 0), (.35, .35), (.95, 1), (1.5, 1.05), (2.1, .1), (2.4, 0))(t)
    p.hand["L"] = v(-.375 - .030 * swing, .900 - .165 * swing, .02 - .130 * swing)
    p.palm["L"] = (unit(v(.06, -1, -.22 + .12 * swing)), unit(v(-1, -.05, .05)))
    p.elbow["L"] = v(-.55, -.4, .8)
    p.grip["L"] = ("fore", "fore", 0.0)
    p.clav["L"] = v(-2 - 5 * swing, 2)
    p.sling = 1.0
    return p


# ---------------------------------------------------------------- between fights
WALK = dict(T=1.06, speed=1.35, duty=.62)


@clip("Walk", WALK["T"], loop=True, speed=WALK["speed"])
def walk(t):
    """Upright and in no hurry, the gun hanging across him as in Idle."""
    T = WALK["T"]
    p = idle(0)
    stride(p, t, T, WALK["speed"], WALK["duty"], .098, .060, centre=.0, heel=38, strike=15)
    w = tau * t / T
    dip, late, over = cos(2 * w - .95), cos(2 * w - 1.8), sin(w - .10)
    p.hips = v(.024 * over, .912 - .016 * dip, -.005 + .008 * sin(2 * w))
    p.hips_e = v(5 + 6.0 * cos(w), 5 + .9 * dip, -3.0 * over)
    p.spine = v(3 - 3.0 * cos(w - .35), 4 + .7 * late, 1.8 * over)
    p.chest = v(6 - 4.0 * cos(w - .55), 5 + 1.1 * late, 1.2 * sin(w - .5))
    p.head = v(0 + .8 * cos(w - .9), 4 - .9 * late, -.7 * over)
    p.gun = v(.022 + .012 * sin(w - .6), 1.190 - .009 * cos(2 * w - 1.9), -.372 + .005 * sin(2 * w - .8))
    p.gun_e = v(-42 - 1.8 * cos(w - .8), 31 + 1.2 * cos(2 * w - 2.3), 7 + 1.4 * sin(w - .6))
    p.knee = {"R": v(.22, 0, -1), "L": v(-.20, 0, -1)}
    return p


RUN = dict(T=.68, speed=4.2, duty=.30)


@clip("Run", RUN["T"], loop=True, speed=RUN["speed"])
def run(t):
    """Flat out with the gun held up across him."""
    T = RUN["T"]
    p = idle(0)
    stride(p, t, T, RUN["speed"], RUN["duty"], .085, .24, centre=.03, heel=58, strike=5)
    w = tau * t / T
    # lowest in the middle of each step, highest in the air
    dip, late, over = cos(2 * w - 2.2), cos(2 * w - 3.0), sin(w - .15)
    p.hips = v(.020 * over, .845 - .034 * dip, -.01)
    p.hips_e = v(3 + 11 * cos(w), 15 + 1.6 * dip, -3.2 * over)
    p.spine = v(2 - 7 * cos(w - .3), 9 + 1.4 * late, 2.0 * over)
    p.chest = v(4 - 10 * cos(w - .45), 6 + 1.8 * late, 1.2 * over)
    p.head = v(1.5 * cos(w - .9), 6 - 1.6 * late, -.8 * over)
    swing = cos(w - .55)
    p.gun = v(.075 - .040 * swing, 1.190 - .020 * cos(2 * w - 3.1), -.430 + .012 * sin(2 * w))
    p.gun_e = v(-26 - 7 * swing, 24 + 2.5 * cos(2 * w - 3.3), 8 + 4 * sin(w - .7))
    p.knee = {"R": v(.16, 0, -1), "L": v(-.16, 0, -1)}
    return p


EXAMINE = 9.0


@clip("Examine", EXAMINE)
def examine(t):
    """Down on a knee before a crate whose near face is 0.62 m ahead and whose
    lid is 0.80 m up. Wipes the lid three times, leaves his hand on it."""
    a, b = idle(t), kneel(t)
    drop = ease(t, .10, 1.15)
    p = mix(a, b, drop)
    lean = Key((.7, 0), (1.55, 1), (3.35, 1.0), (4.3, .62), (9, .58))(t)
    p.hips = p.hips + v(0, -.020 * lean, -.115 * lean - .06 * sin(pi * drop))
    p.hips_e = p.hips_e * (1 - .75 * drop) + v(0, 7 * lean + 14 * sin(pi * drop), 0)
    p.spine = p.spine + v(6 * lean, 9 * lean + 6 * sin(pi * drop), 0)
    p.chest = p.chest + v(5 * lean, 9 * lean, 0)
    p.head = v(-6 * lean, 4 + 27 * lean, -2 * lean)
    # the left foot steps in, the right toes stay where they are
    step_ = ease(t, .12, .62)
    p.foot["L"] = a.foot["L"] * (1 - step_) + b.foot["L"] * step_ + v(0, .055 * sin(pi * step_) ** 2, 0)
    back_ = ease(t, .55, 1.05)
    p.foot["R"] = a.foot["R"] * (1 - back_) + b.foot["R"] * back_ + v(0, .03 * sin(pi * back_) ** 2, 0)
    p.lift["R"] = 74 * ease(t, .45, 1.12)
    p.planted = {"R": t < .55 or t > 1.05, "L": t < .12 or t > .62}
    # the gun lies back over his thigh in the right hand
    away = ease(t, .8, 1.5)
    p.gun = p.gun + v(.045, -.10, .06) * away
    p.gun_e = p.gun_e + v(-12, 20, 0) * away
    p.on["L"] = 1 - ease(t, .62, 1.0)
    path = Key((.60, (-.12, 1.02, -.46)), (1.05, (-.30, .98, -.50)), (1.55, (-.25, .885, -.70)), (1.95, (.05, .880, -.70)), (2.15, (.05, .895, -.69)),
               (2.5, (-.26, .880, -.70)), (2.72, (-.25, .893, -.68)), (3.15, (.03, .880, -.71)), (3.7, (-.10, .905, -.69)), (4.2, (-.20, .884, -.68)), (9.0, (-.20, .884, -.68)))
    p.hand["L"] = path(t)
    lay = ease(t, 1.0, 1.55)
    p.palm["L"] = (unit(v(.15, -.10 - .12 * (1 - lay), -1)), unit(v(-.5 * (1 - lay), 1, -.08)))
    p.elbow["L"] = v(-.9, -.35, .25)
    p.grip["L"] = ("fore", "press", ease(t, .62, 1.2))
    p.clav["L"] = p.clav["L"] + v(12 * lean, 0)
    return p


@clip("Radio", 4.0, loop=True)
def radio(t):
    """Two fingers to the side of his helmet, listening."""
    p = idle(t)
    late = sin(tau * t / 4 - 1.15)
    p.head = p.head + v(-3, 3, -5)
    p.on["L"] = 0.0
    p.hand["L"] = v(-.250, 1.530 + .003 * late, -.165)
    p.palm["L"] = (unit(v(.42, .72, .42)), unit(v(-1, .42, -.25)))
    p.elbow["L"] = v(-.75, -1, -.45)
    p.grip["L"] = ("press", "press", 0.0)
    p.clav["L"] = v(10, 9 + 1.7 * late)
    p.gun = p.gun + v(.05, -.075, .05)
    p.gun_e = p.gun_e + v(6, 16, 0)
    return p


@clip("Wave", 1.5, loop=True)
def wave(t):
    """Sends a ship away with one long arm."""
    p = idle(0)
    w = tau * t / 1.5
    s, late = sin(w), sin(w - .55)
    p.hips = p.hips + v(.018 * late, .002 * cos(2 * w), 0)
    p.hips_e = p.hips_e + v(-8, 0, 1.2 * late)
    p.spine = p.spine + v(2 * late, -3, 2.5 * late)
    p.chest = p.chest + v(-6 + 3 * late, -7, 3 + 3 * late)
    p.head = v(0, -9, 1.5 * late)
    p.on["L"] = 0.0
    p.hand["L"] = v(-.36 + .26 * s, 1.985 - .07 * s * s, -.16 - .05 * cos(w))
    p.palm["L"] = (unit(v(-.12 + .42 * sin(w - .5), 1, -.10)), unit(v(.10, .10, 1)))
    p.elbow["L"] = v(-1, -.10, .10)
    p.grip["L"] = ("reach", "reach", 0.0)
    p.clav["L"] = v(2, 26 + 3 * s)
    p.gun = p.gun + v(.12, -.14, .10)
    p.gun_e = p.gun_e + v(12, 22, 0)
    return p


# ---------------------------------------------------------------- aboard
SIT = 6.0


def seated(t):
    """On a bench 0.45 m up with a wall 0.35 m behind his hips, the gun across his knees."""
    w = tau * t / SIT
    p = Pose()
    breath, late = sin(2 * w), sin(2 * w - .7)
    p.hips = v(0, .575 + .001 * breath, .120)
    p.hips_e = v(0, -7, 0)
    p.spine = v(0, 9 - .7 * breath, .5 * sin(w))
    p.chest = v(0, 13 - 1.3 * breath, .4 * sin(w - .6))
    p.head = v(0, 14 + 1.0 * late, 0)
    p.foot = {"R": v(.225, 0, -.440), "L": v(-.215, 0, -.500)}
    p.foot_e = {"R": v(14, 0, 0), "L": v(-12, 0, 0)}
    p.knee = {"R": v(.22, 1, -.6), "L": v(-.20, 1, -.6)}
    p.gun, p.gun_e = v(.105, .825 + .002 * late, -.310), v(-46, 6, 14)
    p.clav = {"R": v(5, 1 + 1.4 * breath), "L": v(12, 1.4 * breath)}
    p.elbow = {"R": v(.75, -.75, .45), "L": v(-.75, -.75, .15)}
    p.planted = {"R": True, "L": True}
    return p


@clip("Sit", SIT, loop=True)
def sit(t):
    """Turns the gun over on his knees, looks along it, lays it down again."""
    p = seated(t)
    lift = Key((0, 0), (1.0, 1), (2.7, 1), (3.6, 0), (6.0, 0))(t)
    roll = Key((0, 0), (1.2, 1), (1.8, .8), (2.6, 1), (3.5, 0), (6.0, 0))(t)
    p.gun = p.gun + v(.010, .080, .012) * lift
    p.gun_e = p.gun_e + v(0, 7 * lift, -46 * roll)
    p.head = p.head + v(-10 * lift, 9 * lift, -5 * roll)
    p.chest = p.chest + v(-3 * lift, 2 * lift, 0)
    return p


@clip("Reach", 3.2)
def reach(t):
    """From Sit's first frame: looks up, reaches over his head, throws a switch, sits back."""
    p = seated(t * SIT / 2 / 3.2)             # one breath, so that it ends where Sit begins
    up = Key((.35, 0), (1.25, 1), (1.95, 1), (2.85, 0))(t)
    push = Key((1.35, 0), (1.52, 1), (1.72, .1), (2.0, 0))(t)
    p.on["L"] = 1 - ease(t, .28, .62) if t < 1.6 else ease(t, 2.55, 2.95)
    p.hips_e = p.hips_e + v(0, 0, 3 * up)
    p.spine = p.spine + v(-3 * up, -6 * up, 4 * up)
    p.chest = p.chest + v(-5 * up, -12 * up, 5 * up)
    look_ = Key((.05, 0), (.75, 1), (1.8, 1), (2.6, 0))(t)
    p.head = p.head + v(-14 * look_, -42 * look_, 0)
    path = Key((.28, (-.20, .86, -.42)), (.72, (-.36, 1.12, -.42)), (1.28, (-.290, 1.468, -.300)), (1.52, (-.290, 1.488, -.318)), (1.72, (-.292, 1.468, -.300)),
               (2.3, (-.36, 1.12, -.42)), (2.8, (-.20, .87, -.40)))
    p.hand["L"] = path(t)
    p.palm["L"] = (unit(v(.10, .35 + .65 * up, -.9 + .6 * up)), unit(v(-.35, .55 - .35 * up, .75 * up + .1)))
    p.elbow["L"] = p.elbow["L"] * p.on["L"] + v(-1, -.55, .10) * (1 - p.on["L"])
    p.grip["L"] = ("fore", "press", min(1, up * 1.6))
    p.clav["L"] = p.clav["L"] + v(4 * up, 19 * up + 2 * push)
    return p


def bake(name):
    c = CLIPS[name]
    n = round(c["length"] * FPS) + 1
    rots, root, hips, gun, world, miss = [], [], [], [], [], []
    planted, held = ({s: [] for s in body.SIDES} for _ in range(2))
    times = np.linspace(0, c["length"], n)
    poses = [c["fn"](t) for t in times]
    if "floor" in c:
        import skin
        skin.settle(poses, times, *c.pop("floor"))
    for t, p in zip(times, poses):
        R, P = body.solve(p, miss)
        a, b, h, g = body.locals_of(R, P)
        rots.append(a), root.append(b), hips.append(h), gun.append(g)
        for s in body.SIDES:
            planted[s].append(bool(p.planted[s]))
            held[s].append(not p.loose and (p.sling == 1 if p.sling else p.on[s] == 1) and (s == "L" or not p.sling))
        world.append((np.stack([R[k] for k in rig.NAMES]), np.stack([P[k] for k in rig.NAMES])))
    q = np.stack([body.quats(r) for r in np.stack(rots)])       # frame, bone, xyzw
    for i in range(1, n):                                       # shortest way round
        q[i] *= np.where((q[i] * q[i - 1]).sum(-1) < 0, -1, 1)[:, None]
    if c["loop"]:
        gap = np.abs((q[0] * q[-1]).sum(-1)).min()
        assert gap > 1 - 1e-7, f"{name} does not close: {gap}"
        assert np.allclose(hips[0], hips[-1], atol=1e-6), name
    keys = sorted({k for m in miss for k in m})
    worst = {k: float(max(abs(m[k]) for m in miss)) for k in keys}
    note = [f"{k} {x * 1000:.0f}mm" for k, x in worst.items() if not k.startswith("wrist") and x > .001] + [f"{k} {x:.0f}deg" for k, x in worst.items() if k.startswith("wrist") and x > 60]
    print(f"{name:10s} {c['length']:.2f}s", "; ".join(note) or "every hand and foot reached")
    return dict(q=q.astype(np.float32), root=np.array(root, np.float32), hips=np.array(hips, np.float32), gun=np.array(gun, np.float32), times=times, planted=spans(planted, times), held=spans(held, times), world=world, miss=miss)


def spans(planted, times):
    """[start, end] of every stretch a foot is on the ground, or a hand on the gun."""
    out = {}
    for s, on in planted.items():
        out[s], start = [], None
        for i, x in enumerate(on + [False]):
            if x and start is None:
                start = i
            if not x and start is not None:
                if i - start > 3:
                    out[s].append([float(times[start]), float(times[i - 1])])
                start = None
    return out


def rest_quats():
    return body.quats(np.stack([r for _, r, _ in rig.rest_local()]))


def main():
    only = next((a[7:].split(",") for a in sys.argv if a.startswith("--only=")), list(CLIPS))
    blob, index = bytearray(), {}
    for name in only:
        b = bake(name)
        e = {k: x for k, x in CLIPS[name].items() if k != "fn"}
        e["planted"], e["held"] = b["planted"], b["held"]
        for k in ("q", "root", "hips", "gun"):
            e[k] = [len(blob), b[k].nbytes]
            blob += b[k].tobytes()
        index[name] = e
    (OUT / "clips.bin").write_bytes(blob)
    data = dict(fps=FPS, clips=index, grip={s: [float(x) for x in body.HOLD[s][1]] for s in body.SIDES}, bones=[dict(name=n, parent=int(p), rest=[float(x) for x in q], at=[float(x) for x in t])
                                             for n, (p, _, t), q in zip(rig.NAMES, rig.rest_local(), rest_quats())])
    (OUT / "rig.json").write_text(json.dumps(data))
    if (OUT / "mesh.npz").exists():
        export_mesh()


def export_mesh():
    """mesh.npz to flat buffers: one surface for the suit, one for the glass."""
    m = np.load(OUT / "mesh.npz")
    glass = list(m["names"]).index("Visor")
    blob, index = bytearray(), []
    for key, mask in (("suit", m["part"] != glass), ("visor", m["part"] == glass)):
        used, f = np.unique(m["f"][mask], return_inverse=True)
        f = f.reshape(-1, 3)[:, ::-1]                            # Godot's front faces wind clockwise
        e = dict(name=key)
        for k, a in (("vertex", m["v"][used]), ("normal", m["n"][used]), ("tangent", m["t"][used]), ("uv", m["uv"][used]),
                     ("bones", m["bones"][used].astype(np.int32)), ("weights", m["weights"][used]), ("index", f.astype(np.int32))):
            a = np.ascontiguousarray(a)
            e[k] = [len(blob), a.nbytes]
            blob += a.tobytes()
        index.append(e)
    (OUT / "mesh.bin").write_bytes(blob)
    (OUT / "mesh.json").write_text(json.dumps(index))


if __name__ == "__main__":
    main()
