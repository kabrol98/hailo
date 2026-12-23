"""VK-9 dimensions, the glove's joints and the grasps, all in metres.

Everything uses Godot's axes in gun space: +X right, +Y up, -Z down range,
origin at the top of the pistol grip, sight line at y = 0.105 so that
Viewmodel.AIM_POS puts it on the camera's axis.

A left hand has its origin at the wrist, +Y toward the knuckles, +Z out of
the back of the hand and +X on the thumb side. The right hand is its mirror
image in X. Fingers flex about -X in either hand.

Run it on its own to solve and print the grasps:
    uv run --with numpy python docs/art/vk9/anatomy.py
"""
import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build" / "vk9"

# ---------------------------------------------------------------- the gun
SIGHT_Y = 0.105
BORE_Y = 0.018
MUZZLE = (0.0, BORE_Y, -0.502)
GUARD = dict(half=(0.0235, 0.030), center_y=0.018, corner=0.011, z=(-0.405, -0.165))
MAG = dict(half=(0.0115, 0.0300), corner=0.005, length=0.182, top=(0.0, 0.002, -0.1040), lean=np.radians(8.0))
WELL = dict(half=(0.0190, 0.0385), y=(-0.050, 0.004), z=-0.1085)
GRIP = dict(half=(0.0150, 0.0235), corner=0.0135, top=(0.0, -0.022, 0.0230), bottom=(0.0, -0.122, 0.0520))
HANDLE = dict(knob=(-0.0385, 0.036, -0.1220), half=(0.0085, 0.0065, 0.0080), travel=0.058)
TRIGGER = (0.0, -0.040, -0.0260)


def unit(v):
    v = np.asarray(v, float)
    return v / np.linalg.norm(v)


def rot(axis, a):
    x, y, z = unit(axis)
    c, s = np.cos(a), np.sin(a)
    k = 1 - c
    return np.array([[c + x * x * k, x * y * k - z * s, x * z * k + y * s],
                     [y * x * k + z * s, c + y * y * k, y * z * k - x * s],
                     [z * x * k - y * s, z * y * k + x * s, c + z * z * k]])


X, Y, Z = np.eye(3)


def mag_frame():
    """Magazine space: origin at the feed lips, +Y back up into the gun."""
    return rot(X, MAG["lean"]), np.array(MAG["top"])


# ---------------------------------------------------------------- the hand
DEG = np.pi / 180
# knuckle position, splay toward the thumb, phalanx lengths, radii at each joint
FINGERS = {
    "index": dict(at=(0.0300, 0.0905, 0.0010), splay=3.0, len=(0.0440, 0.0275, 0.0215), r=(0.0112, 0.0101, 0.0093, 0.0082)),
    "middle": dict(at=(0.0095, 0.0935, 0.0040), splay=0.5, len=(0.0480, 0.0310, 0.0225), r=(0.0114, 0.0103, 0.0095, 0.0084)),
    "ring": dict(at=(-0.0115, 0.0885, 0.0030), splay=-2.5, len=(0.0450, 0.0290, 0.0220), r=(0.0109, 0.0099, 0.0091, 0.0080)),
    "pinky": dict(at=(-0.0310, 0.0800, -0.0015), splay=-6.5, len=(0.0350, 0.0215, 0.0195), r=(0.0099, 0.0089, 0.0082, 0.0073)),
}
REST = dict(index=(26, 30, 18), middle=(28, 32, 18), ring=(30, 34, 20), pinky=(32, 34, 20), thumb=(6, 16, 14))
THUMB = dict(at=(0.0235, 0.0220, -0.0085), len=(0.0450, 0.0345, 0.0275), r=(0.0165, 0.0128, 0.0118, 0.0098),
             toward=(0.66, 0.70, -0.27), nail=(0.72, -0.30, 0.62))
DIGITS = list(FINGERS) + ["thumb"]


def frame(y, z):
    y = unit(y)
    z = unit(np.asarray(z, float) - y * np.dot(z, y))
    return np.column_stack([np.cross(y, z), y, z])


def base(digit, aim=None):
    """`aim` turns the thumb's root joint: (direction, nail), both in hand space."""
    if digit == "thumb":
        return frame(*(aim or (THUMB["toward"], THUMB["nail"]))), np.array(THUMB["at"])
    f = FINGERS[digit]
    return rot(Z, -f["splay"] * DEG), np.array(f["at"])


def spec(digit):
    return THUMB if digit == "thumb" else FINGERS[digit]


def chain(digit, angles, spread=0.0, aim=None):
    """Joint frames of one digit in hand space: [(R, origin)] * 3 and the tip."""
    r, p = base(digit, aim)
    r = r @ rot(Z, -spread * DEG)
    out = []
    for a, n in zip(angles, spec(digit)["len"]):
        r = r @ rot(X, -a * DEG)
        out.append((r, p))
        p = p + r[:, 1] * n
    return out, p


def local_quats(digit, angles, spread=0.0, aim=None):
    r, _ = base(digit, aim)
    first = r @ rot(Z, -spread * DEG) @ rot(X, -angles[0] * DEG)
    return [quat(first), quat(rot(X, -angles[1] * DEG)), quat(rot(X, -angles[2] * DEG))]


def quat(m):
    """x, y, z, w"""
    w = np.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = np.sqrt(max(0.0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2
    y = np.sqrt(max(0.0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2
    z = np.sqrt(max(0.0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2
    x, y, z = (np.copysign(x, m[2, 1] - m[1, 2]), np.copysign(y, m[0, 2] - m[2, 0]), np.copysign(z, m[1, 0] - m[0, 1]))
    q = np.array([x, y, z, w])
    return (q / np.linalg.norm(q)).tolist()


# palm: capsules from the wrist to each knuckle plus the two muscle pads
PALM = [((0.012, 0.004, 0.0), FINGERS["index"]["at"], 0.0150, 0.0118),
        ((0.004, 0.002, 0.001), FINGERS["middle"]["at"], 0.0160, 0.0120),
        ((-0.006, 0.002, 0.001), FINGERS["ring"]["at"], 0.0160, 0.0115),
        ((-0.014, 0.004, -0.001), FINGERS["pinky"]["at"], 0.0145, 0.0105),
        ((0.012, 0.014, -0.0060), (0.030, 0.050, -0.0100), 0.0130, 0.0125),
        ((-0.018, 0.018, -0.0060), (-0.027, 0.056, -0.0075), 0.0118, 0.0110)]


def cone_points(a, b, ra, rb, n):
    t = np.linspace(0, 1, n)[:, None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t, (ra * (1 - t) + rb * t)[:, 0]


PALM_P = np.concatenate([cone_points(a, b, ra, rb, 9)[0] for a, b, ra, rb in PALM])
PALM_R = np.concatenate([cone_points(a, b, ra, rb, 9)[1] for a, b, ra, rb in PALM])


def links(digit, angles, spread=0.0, aim=None, n=7):
    joints, tip = chain(digit, angles, spread, aim)
    r = spec(digit)["r"]
    ends = [j[1] for j in joints] + [tip]
    return [cone_points(ends[i], ends[i + 1], r[i], r[i + 1], n) for i in range(3)]


# ---------------------------------------------------------------- solids
def rounded(d, corner):
    return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - corner


def guard_sdf(p):
    hx, hy = GUARD["half"]
    c = GUARD["corner"]
    q = np.stack([np.abs(p[:, 0]) - hx + c, np.abs(p[:, 1] - GUARD["center_y"]) - hy + c,
                  np.abs(p[:, 2] - np.mean(GUARD["z"])) - np.ptp(GUARD["z"]) / 2 + c], -1)
    return rounded(q, c)


def mag_sdf(p):
    r, o = mag_frame()
    q = (p - o) @ r
    c = MAG["corner"]
    half = np.array([MAG["half"][0], MAG["length"] / 2, MAG["half"][1]])
    return rounded(np.abs(q + [0, MAG["length"] / 2, 0]) - half + c, c)


def well_sdf(p):
    c = 0.004
    half = np.array([WELL["half"][0], np.ptp(WELL["y"]) / 2, WELL["half"][1]])
    return rounded(np.abs(p - [0, np.mean(WELL["y"]), WELL["z"]]) - half + c, c)


def grip_sdf(p):
    a, b = np.array(GRIP["top"]), np.array(GRIP["bottom"])
    r = frame(a - b, (0, 0, 1))
    q = (p - (a + b) / 2) @ r
    c = GRIP["corner"]
    half = np.array([GRIP["half"][0], np.linalg.norm(a - b) / 2 + 0.01, GRIP["half"][1]])
    return rounded(np.abs(q) - half + c, c)


def receiver_sdf(p):
    c = 0.004
    a = rounded(np.abs(p - [0, 0.028, -0.035]) - np.array([0.0215, 0.028, 0.130]) + c, c)
    b = rounded(np.abs(p - [0, -0.013, 0.004]) - np.array([0.0170, 0.018, 0.074]) + c, c)
    return np.minimum(a, b)


def knob_sdf(p, slide=0.0):
    c = 0.003
    at = np.array(HANDLE["knob"]) + [0, 0, slide]
    return rounded(np.abs(p - at) - np.array(HANDLE["half"]) + c, c)


def union(*fs):
    return lambda p: np.min([f(p) for f in fs], axis=0)


# ---------------------------------------------------------------- grasps
SQUEEZE = 0.0012  # glove padding gives this much


def seat_palm(r, p, sdf, push, reach=0.05):
    """Slides the hand along `push` until its palm rests on the solid."""
    push = unit(push)
    clear = lambda d: (sdf((PALM_P @ r.T) + p + push * d) - PALM_R).min() > -SQUEEZE
    assert clear(0.0), "the palm starts inside the solid"
    d = 0.0
    while d < reach and clear(d + 0.0005):
        d += 0.0005
    return p + push * d


def close(digit, r, p, sdf, start, ratio=(1.0, 1.0, 0.6), limit=(95, 105, 70), spread=0.0, aim=None, stop=None, give=SQUEEZE, wrap=False):
    """Closes one digit joint by joint until each phalanx touches."""
    a = np.array(start, float)
    limit = np.array(stop if stop else limit, float)

    def inside(angles, first):
        gap = min((sdf(c @ r.T + p) - rr).min() for c, rr in links(digit, angles, spread, aim)[first:])
        return gap < -give

    live = [True] * 3
    step = 0.5
    while any(live):
        for j in range(3):
            # `wrap`: lay the first phalanx down before bending the next
            if not live[j] or wrap and any(live[:j]):
                continue
            b = a.copy()
            b[j] += step * ratio[j]
            if b[j] > limit[j] or inside(b, j):
                live[j] = False
            else:
                a = b
    gaps = [float((sdf(c @ r.T + p) - rr).min() * 1000) for c, rr in links(digit, a, spread, aim)]
    return a.round(2).tolist(), [round(g, 1) for g in gaps]


def grasp(name, r, p, sdf, starts, spread={}, thumb=None, stop={}, verbose=True, give=SQUEEZE, wrap=False):
    pose = {}
    for d in DIGITS:
        aim = thumb if d == "thumb" else None
        a, gaps = close(d, r, p, sdf, starts.get(d, (-6, 4, 2)), spread=spread.get(d, 0.0), aim=aim, stop=stop.get(d), give=give, wrap=wrap)
        pose[d] = dict(angles=a, spread=spread.get(d, 0.0), aim=aim)
        if verbose:
            print(f"  {name:8s} {d:7s} flex {a}  gap mm {gaps}")
    return pose


def free(aim=None, **kw):
    return {d: dict(angles=list(map(float, kw[d][:3])), spread=float(kw[d][3] if len(kw[d]) > 3 else 0), aim=aim if d == "thumb" else None) for d in DIGITS}


def mirror(r, p):
    m = np.diag([-1.0, 1, 1])
    return m @ r @ m, m @ p


def solve(verbose=True):
    g = {}
    # Support hand on the handguard: palm on its lower left edge, fingers
    # forward and round underneath, thumb along the near side. From the
    # player's eye that shows the thumb, the back of the hand and the knuckles.
    # The palm stands off 6 mm: the wrist strap is thicker than the palm.
    n = unit((0.71, 0.55, 0.0))
    f = np.array([0.22, -0.10, -1.00])
    f = unit(f - n * np.dot(n, f))
    r = frame(f, -n)
    p = np.array([0.0, GUARD["center_y"], -0.230]) - n * 0.075 - f * 0.078 - r[:, 0] * 0.006
    p = seat_palm(r, p, guard_sdf, n) - n * 0.006
    g["fore"] = dict(space="gun", r=r, p=p, pose=grasp("fore", r, p, guard_sdf, dict(thumb=(-20, 0, 0)),
        thumb=((0.55, 0.80, -0.10), (0.60, -0.35, 0.72)), verbose=verbose, give=0.0007))
    # Beer-can grip on the magazine: palm on the left face, fingers round the
    # front edge, thumb round the back. The wrist sits low, clear of the
    # firing hand.
    mr, mo = mag_frame()
    n = unit((1.0, 0.06, -0.10))
    f = np.array([0.10, 0.34, -0.93])
    f = unit(f - n * np.dot(n, f))
    r = frame(f, -n)
    p = np.array([0.0, -0.121, -0.110]) - n * 0.060 - f * 0.066
    p = seat_palm(r, p, mag_sdf, n)
    both = union(mag_sdf, well_sdf)
    pose = grasp("mag", r, p, both, dict(thumb=(-24, 0, 0)), thumb=((0.40, 0.18, -0.90), (0.15, -0.95, -0.12)), verbose=verbose)
    g["mag"] = dict(space="mag", r=mr.T @ r, p=mr.T @ (p - mo), pose=pose)
    if verbose:
        print("  mag palm gap to well mm", round(float((well_sdf(PALM_P @ r.T + p) - PALM_R).min() * 1000), 1),
              "to grip", round(float((grip_sdf(PALM_P @ r.T + p) - PALM_R).min() * 1000), 1))
    # Firing hand, solved as a left hand on the mirrored gun (which is symmetric):
    # web high on the back strap, fingers round the front and on to the near side,
    # the first one on the trigger. Angles and offsets come from a grid search for
    # full contact along all three lower fingers, which spread toward each other
    # so that their tips lie side by side.
    up = unit(np.array(GRIP["top"]) - np.array(GRIP["bottom"]))
    n = np.array([0.966, 0.0, -0.259])
    n = unit(n - up * np.dot(n, up))
    f = np.cross(up, n)
    f = f * np.sign(f @ np.array([0, 0, -1.0]))
    f = unit(f + up * 0.20)
    f = unit(f - n * np.dot(f, n))
    r = frame(f, -n)
    mid = np.array(GRIP["top"]) * 0.42 + np.array(GRIP["bottom"]) * 0.58
    p = mid - up * 0.002 - n * 0.070 - f * 0.085
    p = seat_palm(r, p, grip_sdf, n)
    pose = grasp("grip", r, p, grip_sdf, dict(index=(-5, 58, 32), middle=(0, 10, 4), ring=(0, 10, 4), pinky=(0, 10, 4), thumb=(10.3, 20.9, 24.5)), stop=dict(index=(-5, 58, 32), thumb=(10.3, 20.9, 24.5)),
        spread=dict(index=8, middle=-4, ring=2, pinky=9), thumb=((0.350, 0.503, -0.790), (0.301, -0.822, -0.484)), verbose=verbose, wrap=True)
    if verbose:
        print("  thumb side", r[:, 0].round(2), "palm to receiver mm", round(float((receiver_sdf(PALM_P @ r.T + p) - PALM_R).min() * 1000), 1))
    rr, pp = mirror(r, p)
    g["grip"] = dict(space="gun", r=rr, p=pp, pose=pose, side="r")
    # The support hand catches the charging handle in the web of the thumb.
    # Found by random search over tilt, web point and thumb: 2 mm clear of the
    # receiver, well and handguard at both ends of the handle's travel.
    r = frame((0.025, 0.342, -0.939), (-0.989, 0.143, 0.034))
    web = np.array([0.0264, 0.0566, -0.0128])
    at = np.array(HANDLE["knob"]) + [-0.0057, 0.0030, HANDLE["travel"] + 0.0190]
    g["catch"] = dict(space="gun", r=r, p=at - r @ web, pose=free(aim=((0.967, 0.349, -0.097), (0.35, -0.30, 0.90)),
        index=(2, 8, 6, 4), middle=(2, 10, 6), ring=(4, 12, 8), pinky=(6, 14, 8, -2), thumb=(-5.5, 22.7, 26.0)))
    g["open"] = dict(pose=free(index=(6, 24, 16, 4), middle=(9, 28, 18), ring=(13, 32, 20), pinky=(16, 34, 20, -3), thumb=(-14, 14, 16, 10)))
    g["claw"] = dict(pose=free(aim=((0.42, 0.04, -0.90), (0.15, -0.98, -0.12)), index=(-6, 26, 20, 3), middle=(-5, 28, 20), ring=(-4, 30, 20), pinky=(-2, 30, 20, -2), thumb=(-26, 22, 24)))
    return g


def export(g):
    bones = []
    for side in "lr":
        s = 1 if side == "l" else -1
        bones.append(dict(name=f"fore_{side}", parent="", rest=[0, 0, 0, 1], at=[0, 0, 0]))
        bones.append(dict(name=f"hand_{side}", parent="", rest=[0, 0, 0, 1], at=[0, 0, 0]))
        for d in DIGITS:
            q = local_quats(d, REST[d])
            origin = [np.array(spec(d)["at"])] + [np.array([0, n, 0]) for n in spec(d)["len"][:2]]
            for j in range(3):
                bones.append(dict(name=f"{d}{j + 1}_{side}", parent=f"hand_{side}" if j == 0 else f"{d}{j}_{side}",
                                  rest=[q[j][0], s * q[j][1], s * q[j][2], q[j][3]], at=(origin[j] * [s, 1, 1]).tolist(),
                                  length=float(spec(d)["len"][j]), r=[float(v) for v in spec(d)["r"][j:j + 2]]))
    poses = {}
    for k, v in g.items():
        s = -1 if v.get("side") == "r" else 1
        joints = {}
        for d in DIGITS:
            e = v["pose"][d]
            for j, q in enumerate(local_quats(d, e["angles"], e["spread"], e["aim"])):
                joints[f"{d}{j + 1}"] = [q[0], s * q[1], s * q[2], q[3]]
        poses[k] = dict(joints=joints)
        if "r" in v:
            poses[k].update(space=v["space"], rotation=quat(v["r"]), at=v["p"].tolist())
    mr, mo = mag_frame()
    return dict(bones=bones, poses=poses, muzzle=list(MUZZLE), sight_y=SIGHT_Y, travel=HANDLE["travel"],
                mag=dict(rotation=quat(mr), at=mo.tolist(), length=MAG["length"], half=list(MAG["half"])),
                guard=dict(half=list(GUARD["half"]), y=GUARD["center_y"], z=list(GUARD["z"])))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    data = export(solve())
    (OUT / "rig.json").write_text(json.dumps(data, indent=1))
    print("wrote", OUT / "rig.json", len(data["bones"]), "bones")
