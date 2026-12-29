"""Okafor's skeleton. Metres, Godot's axes: +X is his right, +Y up, -Z forward.

Every limb bone points down its local +Y with +Z on the armoured side (front of
the leg, back of the hand), so a plate is drawn in the frame of its own bone.
The left side is the right side mirrored in X. Hands are the VK-9 gloves' hands:
docs/art/vk9/anatomy.py holds their joints and the solved grasps.
"""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
OUT = ROOT / "build" / "okafor"
sys.path.append(str(HERE.parent / "vk9"))    # after this folder: both have an armour.py
import anatomy as A  # noqa: E402
from sdf import frame, rot  # noqa: E402

M = np.diag([-1.0, 1.0, 1.0])
UPPER, FORE, THIGH, SHIN = 0.300, 0.272, 0.452, 0.420
FINGERS = {"Thumb": "thumb", "Index": "index", "Middle": "middle", "Ring": "ring", "Little": "pinky"}

R = np.eye(3)
JOINTS = {}     # name: (parent, rotation, origin) in rest space


def _put(name, parent, r, p):
    JOINTS[name] = (parent, np.asarray(r, float), np.asarray(p, float))


def _build():
    _put("Root", None, R, (0, 0, 0))
    _put("Hips", "Root", R, (0, 1.015, 0.0))
    _put("Spine", "Hips", R, (0, 1.135, 0.004))
    _put("Chest", "Spine", R, (0, 1.290, 0.010))
    _put("Neck", "Chest", R, (0, 1.575, 0.022))
    _put("Head", "Neck", R, (0, 1.655, 0.004))
    # right side, then its mirror image
    side = {}
    clav = np.array([0.035, 1.520, -0.010])
    shoulder = np.array([0.214, 1.528, 0.020])
    side["Clavicle"] = ("Chest", frame(shoulder - clav, (0, 1, 0)), clav)
    down = np.array([np.sin(np.radians(36)), -np.cos(np.radians(36)), 0.0])
    out = (np.cos(np.radians(36)), np.sin(np.radians(36)), 0.0)
    side["UpperArm"] = ("Clavicle", frame(down, out), shoulder)
    elbow = shoulder + down * UPPER
    fore = np.array([0.555, -0.800, -0.235])
    fore /= np.linalg.norm(fore)
    side["Forearm"] = ("UpperArm", frame(fore, out), elbow)
    wrist = elbow + fore * FORE
    hand = frame(fore, out)
    side["Hand"] = ("Forearm", hand, wrist)
    for bone, digit in FINGERS.items():
        chain, _ = A.chain(digit, REST[digit])
        for j, (r, o) in enumerate(chain):
            # anatomy.py draws a left hand; mirror it into the right
            side[f"{bone}{j + 1}"] = (f"{bone}{j}" if j else "Hand", hand @ (M @ r @ M), wrist + hand @ (M @ o))
    hip = np.array([0.104, 0.975, 0.002])
    leg = np.array([0.045, -1, 0.012])
    leg /= np.linalg.norm(leg)
    side["Thigh"] = ("Hips", frame(leg, (0, 0, -1)), hip)
    knee = hip + leg * THIGH
    calf = np.array([0.022, -1, 0.068])
    calf /= np.linalg.norm(calf)
    side["Shin"] = ("Thigh", frame(calf, (0, 0, -1)), knee)
    ankle = knee + calf * SHIN
    toe_out = np.array([np.sin(np.radians(9)), 0, -np.cos(np.radians(9))])
    side["Foot"] = ("Shin", frame(toe_out, (0, 1, 0)), ankle)
    ball = np.array([ankle[0], 0.034, ankle[2]]) + toe_out * 0.150
    side["Toe"] = ("Foot", frame(toe_out, (0, 1, 0)), ball)
    for s in ("R", "L"):
        for name, (parent, r, p) in side.items():
            own = parent in side
            _put(f"{name}.{s}", f"{parent}.{s}" if own else parent, r if s == "R" else M @ r @ M, p if s == "R" else M @ p)
    # The gun sits in the right hand exactly as the first-person view holds it.
    grip = A.solve(verbose=False)["grip"]
    hr, hp = JOINTS["Hand.R"][1:]
    gun_r = hr @ grip["r"].T
    _put("Weapon", "Hand.R", gun_r, hp - gun_r @ grip["p"])


REST = dict(index=(14, 18, 10), middle=(14, 18, 10), ring=(15, 20, 10), pinky=(16, 20, 10), thumb=(4, 12, 10))
_build()
NAMES = list(JOINTS)
INDEX = {n: i for i, n in enumerate(NAMES)}


def at(name):
    return JOINTS[name][2]


def basis(name):
    return JOINTS[name][1]


def rest_local():
    """(parent index, rotation, translation) of every bone against its parent."""
    out = []
    for name in NAMES:
        parent, r, p = JOINTS[name]
        if parent is None:
            out.append((-1, r, p))
        else:
            _, pr, pp = JOINTS[parent]
            out.append((INDEX[parent], pr.T @ r, pr.T @ (p - pp)))
    return out


if __name__ == "__main__":
    for n in NAMES:
        print(f"{n:12s} {JOINTS[n][0] or '-':12s}", np.round(at(n), 3))
    print(len(NAMES), "bones")
