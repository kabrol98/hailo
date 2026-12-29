"""Poses to bones. A Pose says where the hips, feet, gun and hands are and which
way he looks; solve() finds the joints. Nothing is keyed on a limb directly, so
planted feet stay planted and both hands stay on the gun.

Angles are (yaw to his right, lean forward, roll to his right) in degrees.
"""
import numpy as np

import rig
from rig import A, INDEX, JOINTS, M, NAMES
from sdf import frame, rot

X, Y, Z = np.eye(3)
UP = Y
SIDES = ("R", "L")


def rotm(axis, deg):
    return rot(axis, float(deg)).astype(float)


def euler(e):
    return rotm(Y, -e[0]) @ rotm(X, -e[1]) @ rotm(Z, -e[2])


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def slerp(a, b, t):
    """Part of the way from rotation a to b."""
    from scipy.spatial.transform import Rotation as Q
    d = Q.from_matrix(a.T @ b).as_rotvec()
    return a @ Q.from_rotvec(d * t).as_matrix()


def twist(r, axis):
    """Angle of r about axis."""
    from scipy.spatial.transform import Rotation as Q
    q = Q.from_matrix(r).as_quat()
    return 2 * np.arctan2(q[:3] @ axis, q[3])


# grasps solved against the real gun in docs/art/vk9
GRASP = A.solve(verbose=False)
REST_ANGLES = {d: dict(angles=list(rig.REST[d]), spread=0.0, aim=None) for d in A.DIGITS}
GRIPS = {k: v["pose"] for k, v in GRASP.items()}
GRIPS["rest"] = REST_ANGLES
flat = lambda **kw: {d: dict(angles=list(map(float, kw[d][:3])), spread=float(kw[d][3]) if len(kw[d]) > 3 else 0.0,
                            aim=((.62, .74, -.28), (.72, -.30, .62)) if d == "thumb" else None) for d in A.DIGITS}
GRIPS["fist"] = flat(index=(82, 96, 58), middle=(84, 98, 60), ring=(84, 98, 60), pinky=(84, 96, 58), thumb=(24, 44, 40))
GRIPS["reach"] = flat(index=(4, 12, 8, 6), middle=(8, 16, 10, 1), ring=(11, 20, 12, -3), pinky=(12, 22, 12, -8), thumb=(-12, 6, 6))
GRIPS["clasp"] = flat(index=(38, 46, 24, 2), middle=(42, 50, 26), ring=(44, 52, 26, -1), pinky=(46, 52, 26, -3), thumb=(12, 26, 22))
GRIPS["limp"] = flat(index=(16, 26, 14, 2), middle=(22, 32, 18), ring=(27, 36, 20), pinky=(30, 38, 22, -3), thumb=(4, 14, 14))
GRIPS["press"] = flat(index=(14, 20, 10, 5), middle=(16, 22, 12), ring=(18, 24, 12, -3), pinky=(20, 26, 14, -8), thumb=(0, 14, 10))


def finger_frames(name):
    """Local rotation of the three joints of each digit, for the left hand."""
    out = {}
    for bone, d in rig.FINGERS.items():
        e = GRIPS[name][d]
        aim = e["aim"] or None
        r, _ = A.base(d, aim)
        a = e["angles"]
        out[bone] = [r @ A.rot(A.Z, -e["spread"] * A.DEG) @ A.rot(A.X, -a[0] * A.DEG), A.rot(A.X, -a[1] * A.DEG), A.rot(A.X, -a[2] * A.DEG)]
    return out


FINGERS = {k: finger_frames(k) for k in GRIPS}
HOLD = {"R": (GRASP["grip"]["r"], GRASP["grip"]["p"]), "L": (GRASP["fore"]["r"], GRASP["fore"]["p"])}


class Pose:
    def __init__(s):
        s.root, s.root_r = np.zeros(3), np.eye(3)
        s.hips, s.hips_e = np.array([0, .955, 0.]), np.zeros(3)
        s.spine, s.chest, s.head = np.zeros(3), np.zeros(3), np.zeros(3)
        s.head_free = 0.0            # 1: head is relative to the chest, not to the root
        s.foot = {"R": np.array([.150, 0, -.10]), "L": np.array([-.150, 0, -.10])}     # under the ball of the foot
        s.foot_e = {"R": np.array([10., 0, 0]), "L": np.array([-10., 0, 0])}           # yaw, tilt, roll of the sole
        s.lift = {"R": 0.0, "L": 0.0}                    # heel up, about the ball
        s.knee = {"R": np.array([.22, 0, -1.]), "L": np.array([-.22, 0, -1.])}
        s.gun, s.gun_e = np.array([.05, 1.25, -.35]), np.zeros(3)
        s.on = {"R": 1.0, "L": 1.0}                      # share of each hand's gun grasp
        s.hand = {"R": np.array([.3, .9, 0.]), "L": np.array([-.3, .9, 0.])}          # wrist, when off the gun
        s.palm = {"R": (np.array([0, -1., 0]), X.copy()), "L": (np.array([0, -1., 0]), -X)}   # fingers, back of hand
        s.elbow = {"R": np.array([.55, -.75, .35]), "L": np.array([-.55, -.75, .35])}
        s.clav = {"R": np.zeros(2), "L": np.zeros(2)}    # forward, up
        s.grip = {"R": ("grip", "grip", 0.0), "L": ("fore", "fore", 0.0)}
        s.carry = 1.0                                    # 1: the gun leads the hand; 0: the hand carries it
        s.trigger = 0.0
        s.spin = (0.0, 0.0)
        s.press = None               # left hand held to the chest: (wrist, fingers, back) in the chest's frame
        s.loose = None               # (share, position, rotation): the gun on its own, in root space
        s.sling = 0.0                # share of the gun that the left hand carries by itself
        s.feet_in = s.hands_in = 0.0  # 1: feet follow the hips, hands follow the chest
        s.slack = {"R": 0.0, "L": 0.0}                   # share of the hand that just follows the forearm
        s.droop = {"R": 0.0, "L": 0.0}                   # and how far it hangs back (+) or closes (-)
        s.lie = {}                   # limbs lying where they fell, in root space: footR: (share, ball, angles), handR: (share, wrist, fingers, back)
        s.planted = {"R": False, "L": False}


def two_bone(a, target, l1, l2, pole, soft=0.0):
    """soft: the last few centimetres of reach come slower and slower, so a limb never snaps straight."""
    d = target - a
    dist = np.linalg.norm(d)
    n = d / max(dist, 1e-6)
    reach = np.clip(dist, abs(l1 - l2) + 1e-3, l1 + l2 - 6e-4)
    if soft and dist > l1 + l2 - soft:
        reach = min(reach, l1 + l2 - soft * np.exp(-(dist - (l1 + l2 - soft)) / soft))
    along = (l1 * l1 - l2 * l2 + reach * reach) / (2 * reach)
    side = np.asarray(pole, float) - n * (n @ pole)
    side = unit(side)
    mid = a + n * along + side * np.sqrt(max(0, l1 * l1 - along * along))
    end = a + n * reach
    return mid, end, dist - reach


def bend(d1, d2):
    return unit(np.cross(d1, d2))


REST_BEND = {}
for _s in SIDES:
    for _u, _f, _e in (("UpperArm", "Forearm", "Hand"), ("Thigh", "Shin", "Foot")):
        p0, p1, p2 = (JOINTS[f"{b}.{_s}"][2] for b in (_u, _f, _e))
        d1, d2 = unit(p1 - p0), unit(p2 - p1)
        n = bend(d1, d2)
        REST_BEND[_u + _s] = np.column_stack([d1, n, np.cross(d1, n)]).T @ JOINTS[f"{_u}.{_s}"][1]
        REST_BEND[_f + _s] = np.column_stack([d2, n, np.cross(d2, n)]).T @ JOINTS[f"{_f}.{_s}"][1]


def off(child, parent):
    """Rest offset of a joint in its parent's frame."""
    return JOINTS[parent][1].T @ (JOINTS[child][2] - JOINTS[parent][2])


ARM = (rig.UPPER, rig.FORE)
LEG = (rig.THIGH, rig.SHIN)
ANKLE = {s: JOINTS["Foot." + s][1].T @ (JOINTS["Foot." + s][2] - JOINTS["Toe." + s][2]) for s in SIDES}
BALL = JOINTS["Toe.R"][2][1]
FLAT = {s: rotm(Y, 9 if s == "R" else -9) @ JOINTS["Foot." + s][1] for s in SIDES}      # the foot's frame pointing at -Z
UPPER_REST = {s: JOINTS["Clavicle." + s][1].T @ JOINTS["UpperArm." + s][1] for s in SIDES}


def plate_turn(t, most=48.0):
    """Follows t, levels off at `most`, and is back at nothing by half a turn, where left and right meet."""
    return most * np.tanh(t / most) * (1 - np.clip((abs(t) - 100) / 80, 0, 1) ** 2 * (3 - 2 * np.clip((abs(t) - 100) / 80, 0, 1)))


HAND_REST = {s: JOINTS["Forearm." + s][1].T @ JOINTS["Hand." + s][1] for s in SIDES}


def solve(p, report=None):
    """World rotation and origin of every bone."""
    R, P = {}, {}

    def put(name, r, o):
        R[name], P[name] = r, o
    put("Root", p.root_r, p.root)
    wr = lambda v: p.root + p.root_r @ np.asarray(v, float)
    dr = lambda v: p.root_r @ np.asarray(v, float)
    yaw, tilt = p.spin                    # a body in the air: over to his left, round its own spine
    put("Hips", p.root_r @ rotm(Z, tilt) @ rotm(Y, -yaw) @ euler(p.hips_e), wr(p.hips))
    put("Spine", R["Hips"] @ euler(p.spine), P["Hips"] + R["Hips"] @ off("Spine", "Hips"))
    put("Chest", R["Spine"] @ euler(p.chest), P["Spine"] + R["Spine"] @ off("Chest", "Spine"))
    goal = p.root_r @ euler(p.head)
    if p.head_free:
        goal = slerp(goal, R["Chest"] @ euler(p.head), p.head_free)
    put("Neck", slerp(R["Chest"], goal, .42), P["Chest"] + R["Chest"] @ off("Neck", "Chest"))
    put("Head", goal, P["Neck"] + R["Neck"] @ off("Head", "Neck"))
    miss = {}

    def carried(share, r, o, bone):
        """A target given in a bone's frame instead of the root's."""
        if share <= 0:
            return r, o
        r2 = R[bone] @ (p.root_r.T @ r)
        o2 = P[bone] + R[bone] @ (p.root_r.T @ (o - p.root))
        return slerp(r, r2, share), o * (1 - share) + o2 * share
    # legs
    for s in SIDES:
        yaw, tilt, roll = p.foot_e[s]
        base = p.root_r @ rotm(Y, -yaw) @ rotm(X, tilt) @ rotm(Z, -roll)
        toe = base @ FLAT[s]
        # the ball turns about the sole's own plane
        ball = wr(p.foot[s]) + base @ np.array([0, BALL, 0])
        foot = base @ rotm(X, -p.lift[s]) @ FLAT[s]
        if p.feet_in:
            foot, _ = carried(p.feet_in, foot, ball, "Hips")
            toe, ball = carried(p.feet_in, toe, ball, "Hips")
        if "foot" + s in p.lie:
            q, at, (yaw, tilt, roll) = p.lie["foot" + s]
            lie = p.root_r @ rotm(Y, -yaw) @ rotm(X, tilt) @ rotm(Z, -roll) @ FLAT[s]
            foot, toe, ball = slerp(foot, lie, q), slerp(toe, lie, q), ball * (1 - q) + wr(at) * q
        ankle = ball + foot @ ANKLE[s]
        hip = P["Hips"] + R["Hips"] @ off("Thigh." + s, "Hips")
        k, e, m = two_bone(hip, ankle, *LEG, dr(p.knee[s]) * (1 - p.feet_in) + R["Hips"] @ p.knee[s] * p.feet_in)
        miss["foot" + s] = m
        d1, d2 = unit(k - hip), unit(e - k)
        n = bend(d1, d2)
        put("Thigh." + s, np.column_stack([d1, n, np.cross(d1, n)]) @ REST_BEND["Thigh" + s], hip)
        put("Shin." + s, np.column_stack([d2, n, np.cross(d2, n)]) @ REST_BEND["Shin" + s], k)
        put("Foot." + s, foot, e)
        put("Toe." + s, toe, e - foot @ ANKLE[s])
    # the gun, then the hands on it
    gun_r, gun_p = p.root_r @ euler(p.gun_e), wr(p.gun)
    for s in SIDES:
        x = 1 if s == "R" else -1
        cl = "Clavicle." + s
        fwd, up = p.clav[s]
        put(cl, R["Chest"] @ rotm(Y, x * fwd) @ rotm(Z, x * up) @ JOINTS[cl][1], P["Chest"] + R["Chest"] @ off(cl, "Chest"))
        sh = P[cl] + R[cl] @ off("UpperArm." + s, cl)
        hr, hp = HOLD[s]
        if s == "L" and p.on["L"] > 0 and p.carry < 1:
            # the right hand has the gun: read its true place from there
            gr, gp = HOLD["R"]
            g2 = R["Hand.R"] @ gr.T
            gun_r, gun_p = g2, P["Hand.R"] - g2 @ gp
        on_r, on_p = gun_r @ hr, gun_p + gun_r @ hp
        y, z = p.palm[s]
        free_r, free_p = p.root_r @ frame(y, z), wr(p.hand[s])
        free_r, free_p = carried(p.hands_in, free_r, free_p, "Chest")
        if s == "L" and p.press:
            free_r, free_p = R["Chest"] @ frame(p.press[1], p.press[2]), P["Chest"] + R["Chest"] @ p.press[0]
        if "hand" + s in p.lie:
            q, at, y, z = p.lie["hand" + s]
            free_r, free_p = slerp(free_r, p.root_r @ frame(unit(y), unit(z)), q), free_p * (1 - q) + wr(at) * q
        w = p.on[s]
        goal_r = on_r if w >= 1 else free_r if w <= 0 else slerp(free_r, on_r, w)
        goal_p = on_p * w + free_p * (1 - w)
        e, h, m = two_bone(sh, goal_p, *ARM, dr(p.elbow[s]) * (1 - p.hands_in) + R["Chest"] @ p.elbow[s] * p.hands_in, .035)
        miss["hand" + s] = m
        d1, d2 = unit(e - sh), unit(h - e)
        n = bend(d1, d2)
        ur = np.column_stack([d1, n, np.cross(d1, n)]) @ REST_BEND["UpperArm" + s]
        # a shoulder plate floats: it takes a small turn of the arm in full and a large one only in part
        t = np.degrees(twist(UPPER_REST[s].T @ R[cl].T @ ur, Y))
        t = (t + 180) % 360 - 180
        put("UpperArm." + s, ur @ rotm(Y, plate_turn(t) - t), sh)
        fr = np.column_stack([d2, n, np.cross(d2, n)]) @ REST_BEND["Forearm" + s]
        if p.slack[s]:
            # nothing holds the hand: it hangs from the wrist
            goal_r = slerp(goal_r, fr @ HAND_REST[s] @ rotm(X, p.droop[s]), p.slack[s])
        # the forearm carries part of the hand's turn, the wrist the rest
        t = twist(HAND_REST[s].T @ (fr.T @ goal_r), Y)
        t = (t + np.pi) % (2 * np.pi) - np.pi
        fr = fr @ rotm(Y, np.degrees(t) * .45)
        put("Forearm." + s, fr, e)
        put("Hand." + s, goal_r, h)
        rel = fr.T @ goal_r
        miss["wrist" + s] = np.degrees(np.arccos(np.clip(rel[1, 1], -1, 1)))
        # fingers
        a, b, k = p.grip[s]
        for bone in rig.FINGERS:
            r, o = goal_r, h
            for j in range(3):
                f = FINGERS[a][bone][j]
                if k > 0:
                    f = slerp(f, FINGERS[b][bone][j], k)
                if p.trigger and s == "R" and bone == "Index" and j:
                    f = f @ A.rot(A.X, -p.trigger * 9 * A.DEG)
                if s == "R":
                    f = M @ f @ M
                name = f"{bone}{j + 1}.{s}"
                o = o + r @ off(name, JOINTS[name][0])
                r = r @ f
                put(name, r, o)
    gr, gp = HOLD["R"]
    g2 = R["Hand.R"] @ gr.T
    g2, o = g2, P["Hand.R"] - g2 @ gp
    if p.sling:
        lr, lp = HOLD["L"]
        l2 = R["Hand.L"] @ lr.T
        g2, o = slerp(g2, l2, p.sling), o * (1 - p.sling) + (P["Hand.L"] - l2 @ lp) * p.sling
    if p.loose:
        k, at, r = p.loose
        g2, o = slerp(g2, p.root_r @ r, k), o * (1 - k) + wr(at) * k
    put("Weapon", g2, o)
    if report is not None:
        report.append(miss)
    return R, P


def quats(m):
    """Rotation matrices (n, 3, 3) to x, y, z, w."""
    from scipy.spatial.transform import Rotation as Q
    return Q.from_matrix(m).as_quat()


def locals_of(R, P):
    """Local rotation per bone, plus the translations of Root and Hips."""
    out = np.empty((len(NAMES), 3, 3))
    for i, name in enumerate(NAMES):
        parent = JOINTS[name][0]
        out[i] = R[name] if parent is None else R[parent].T @ R[name]
    return out, P["Root"], R["Root"].T @ (P["Hips"] - P["Root"]), R["Hand.R"].T @ (P["Weapon"] - P["Hand.R"])
