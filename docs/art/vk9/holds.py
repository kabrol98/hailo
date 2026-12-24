"""The VK-9's gloves on the Thorn's guns: solves the two grasps and writes
scripts/firstperson/grasps.gd.

    uv run --with numpy --with scipy python docs/art/vk9/holds.py [--dry]

Every Thorn gun is grown round the same two places to hold it: a post for the
right hand and a keel for the left. The solids below are those places, and the
grasps solved on them fit all six. Over the keel the bodies differ, so where
build/vk9/thorn.bin is there (unpack.gd writes it) the left hand is solved again
on each gun's own mesh. Run both again after changing a gun. Same axes and the
same solver as anatomy.py.
"""
import json
import sys

import numpy as np

import anatomy as A
from anatomy import X, close, cone_points, frame, free, links, mirror, quat, seat_palm, unit

# ---------------------------------------------------------------- the two holds
POST = dict(top=(0.0, -0.045, 0.000), bottom=(0.0, -0.135, 0.028), half=(0.017, 0.024), waist=0.0012)
SPUR = (0.0, -0.055, -0.045)
SADDLE = dict(at=(0.0, -0.058, -0.25), half=0.0275, length=0.09)
UNDERSIDE = -0.045  # the gun's body over the post
# The Spore Launcher's ribs hang below its keel further forward. A hand this
# much further back closes all four fingers behind them.
BACK = {"spore_launcher": 0.040}


def ellipse(x, z, a, b):
    k = np.sqrt((x / a) ** 2 + (z / b) ** 2) + 1e-9
    g = np.sqrt((x / a ** 2) ** 2 + (z / b ** 2) ** 2) + 1e-9
    return k * (k - 1) / g


def post_sdf(p):
    a, b = np.array(POST["top"]), np.array(POST["bottom"])
    r = frame(a - b, (0, 0, 1))
    q = (p - b) @ r
    n = np.linalg.norm(a - b)
    t = np.clip(q[:, 1] / n, 0, 1)
    waist = POST["waist"] * np.sin(np.pi * t)
    side = ellipse(q[:, 0], q[:, 2], POST["half"][0] - waist, POST["half"][1] - waist)
    end = -q[:, 1] - 0.004  # rounded heel; the top runs on into the body
    return A.rounded(np.stack([side, end], -1) + 0.006, 0.006)


def saddle_sdf(p):
    """A keel with a round underside that runs on up into the body."""
    c = np.array(SADDLE["at"]) + [0, SADDLE["half"], 0]
    q = p - c
    side = np.where(q[:, 1] < 0, np.hypot(q[:, 0], q[:, 1]), np.abs(q[:, 0])) - SADDLE["half"]
    end = np.abs(q[:, 2]) - 0.075
    return A.rounded(np.stack([side, end], -1) + 0.006, 0.006)


# ---------------------------------------------------------------- the grasps
def right():
    """Solved as a left hand: the post is the same in a mirror. The turn and the
    lift are the VK-9's own firing grip, laid on an axis one degree steeper."""
    up = unit(np.array(POST["top"]) - np.array(POST["bottom"]))
    n = np.array([0.966, 0.0, -0.259])
    n = unit(n - up * np.dot(n, up))
    f = np.cross(up, n)
    f = f * np.sign(f @ np.array([0, 0, -1.0]))
    f = unit(f + up * 0.10)
    f = unit(f - n * np.dot(f, n))
    r = frame(f, -n)
    mid = np.array(POST["top"]) * 0.51 + np.array(POST["bottom"]) * 0.49
    p = mid - n * 0.070 - f * 0.086
    p = seat_palm(r, p, post_sdf, n)
    # Lower than on the VK-9, whose thumb rests on the receiver: this one has
    # to pass under the body. From a search over the skinned glove for a thumb
    # that lies on the post, clear of all six bodies, and neither stretches the
    # web behind it nor turns it inside out (web() below).
    thumb = ((0.540, 0.513, -0.668), (0.777, -0.608, 0.161))
    rest = (18.7, 29.7, 2.7)
    # round the near side of the spur, its pad just off the front of it
    first = (11.4, 39.6, 26.2)
    pose = A.grasp("grip", r, p, post_sdf, dict(index=first, middle=(0, 10, 4), ring=(0, 10, 4), pinky=(0, 10, 4), thumb=rest),
                   stop=dict(index=first, thumb=rest), spread=dict(index=3.9, middle=-3, ring=2, pinky=8), thumb=thumb, wrap=True)
    top = max((c @ r.T + p)[:, 1].max() + rr.max() for d in A.DIGITS for c, rr in links(d, pose[d]["angles"], pose[d]["spread"], pose[d]["aim"]))
    tip = A.chain("index", pose["index"]["angles"], pose["index"]["spread"])[1] @ r.T + p
    print("  firing hand: highest point y %.3f (body at %.3f), palm top %.3f, trigger pad at %s, spur at %s" % (
        top, UNDERSIDE, ((A.PALM_P @ r.T + p)[:, 1] + A.PALM_R).max(), tip.round(3), SPUR))
    pull = json.loads(json.dumps(pose))
    pull["index"]["angles"] = [10.5, 45.0, 33.0]  # closed on it
    return dict(r=r, p=p, pose=pose, side="r"), dict(pose=pull, side="r")


def left(sdf=saddle_sdf, name="saddle", turn=(0.66, 0.75, 0.0), along=(0.82, 0.0, -0.57), back=0.004, slide=0.0):
    """Palm up under the keel, turned a little to the near side: the thumb lies
    along the flank the player sees, the fingers come up the far one."""
    n = unit(turn)
    f = np.array(along, float)
    f = unit(f - n * np.dot(n, f))
    r = frame(f, -n)
    c = np.array(SADDLE["at"]) + [0, SADDLE["half"], 0]
    c[2] += slide
    p = c - n * 0.085 - f * 0.060
    while (sdf((A.PALM_P @ r.T) + p) - A.PALM_R).min() < 0:
        p = p - n * 0.002
    p = seat_palm(r, p, sdf, n) - n * back
    # the thumb lies along the flank, or under it where the body is too wide
    best = None
    for side in (0.60, 0.45, 0.30, 0.15, 0.0):
        for lift in (-0.12, 0.10, 0.30):
            aim = ((side, 0.76, lift), (0.60, -0.35, 0.72))
            start = (-20, 0, 0)
            sunk = -min((sdf(c @ r.T + p) - rr).min() for c, rr in links("thumb", start, 0.0, aim))
            _, gaps = close("thumb", r, p, sdf, start, aim=aim, limit=(12, 30, 24), give=0.0010)
            cost = max(sunk, 0) * 5000 + max(gaps[2], 0) + 0.3 * max(gaps[1], 0) + 6 * (0.60 - side) + 6 * abs(lift + 0.12)
            if best is None or cost < best[0]:
                best = (cost, aim)
    start = dict(thumb=(-20, 0, 0), index=(-4, 6, 4), middle=(-4, 6, 4), ring=(-4, 6, 4), pinky=(-4, 6, 4))
    for d in A.FINGERS:   # out from under a belly that hangs lower than the keel
        a = np.array(start[d], float)
        while a[0] > -34 and min((sdf(c @ r.T + p) - rr).min() for c, rr in links(d, a)) < 0:
            a[0] -= 2
        start[d] = tuple(a)
    pose = A.grasp(name, r, p, sdf, start, thumb=best[1], give=0.0010, stop=dict(thumb=(12, 30, 24)))
    # a finger that hung up on something with its tip in the air tries other ways round it
    for d in A.FINGERS:
        ways = [(close(d, r, p, sdf, start[d], give=0.0010), 0.0)] + [
            (close(d, r, p, sdf, start[d], spread=s, ratio=bend, give=0.0010, wrap=w), s)
            for s in (0.0, -5.0, 5.0) for bend in ((1.0, 1.0, 0.6), (0.5, 1.0, 0.8)) for w in (False, True)]
        (a, gaps), s = ways[0]
        if gaps[2] > 3.0:
            (a, gaps), s = min(ways, key=lambda k: abs(k[0][1][2]) + 0.2 * abs(k[1]))
            print(f"  {name:8s} {d:7s} again {a}  spread {s}  gap mm {gaps}")
            pose[d] = dict(angles=a, spread=s, aim=None)
    low = min((c @ r.T + p)[:, 1].min() - rr.max() for d in A.DIGITS for c, rr in links(d, pose[d]["angles"], pose[d]["spread"], pose[d]["aim"]))
    print("  support hand: lowest finger y %.3f, wrist at %s" % (low, p.round(3)))
    return dict(r=r, p=p, pose=pose)


PINHOLE = 3  # voxels


def solid(m, step=0.0015):
    """Distance to the outside of a mesh of many shells: voxels that a flood
    from outside can't reach are inside."""
    from scipy import ndimage
    s = samples(m, 1500000)[0]
    lo = s.min(0) - 0.12
    n = np.ceil((s.max(0) + 0.12 - lo) / step).astype(int)
    shell = np.zeros(n, bool)
    shell[tuple(((s - lo) / step).astype(int).T)] = True
    # the shells have pinholes: swell the wall to stop them, fill, and shrink back
    away = ndimage.distance_transform_edt
    full = ndimage.binary_fill_holes(away(~shell) <= PINHOLE)
    inside = shell | (away(full) > PINHOLE)
    field = (away(~inside) - away(inside)).astype(np.float32) * step
    field -= np.sign(field) * step / 2
    return lambda p: ndimage.map_coordinates(field, ((p - lo) / step - 0.5).T, order=1, mode="nearest")


def samples(m, count):
    t = m["vertex"][m["index"]]
    n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
    area = np.linalg.norm(n, axis=1) / 2
    rng = np.random.default_rng(1)
    pick = rng.choice(len(t), count, p=area / area.sum())
    a, b = rng.random((2, len(pick)))
    flip = a + b > 1
    a, b = np.where(flip, 1 - a, a), np.where(flip, 1 - b, b)
    return t[pick, 0] + a[:, None] * (t[pick, 1] - t[pick, 0]) + b[:, None] * (t[pick, 2] - t[pick, 0]), pick


# ---------------------------------------------------------------- output
def joints(g):
    s = -1 if g.get("side") == "r" else 1
    out = []
    for d in A.DIGITS:
        e = g["pose"][d]
        for q in A.local_quats(d, e["angles"], e["spread"], e["aim"]):
            out.append([q[0], s * q[1], s * q[2], q[3]])
    return out


def hold(g):
    r, p = (mirror(g["r"], g["p"]) if g.get("side") == "r" else (g["r"], g["p"]))
    return quat(r), p


def skinned(m, holds):
    """The glove mesh in gun space: holds is {side: grasp}."""
    names = [f"{b}_{s}" for s in "lr" for b in ["fore", "hand"] + [f"{d}{j + 1}" for d in A.DIGITS for j in range(3)]]
    bones = np.zeros((len(names), 3, 4))
    rest = A.export({})["bones"]
    at = {}
    for i, b in enumerate(rest):
        assert b["name"] == names[i]
        r, p = unquat(b["rest"]), np.array(b["at"])
        if b["parent"]:
            pr, pp = at[b["parent"]]
            r, p = pr @ r, pr @ p + pp
        at[b["name"]] = (r, p)
    now = {}
    for side, g in holds.items():
        q, p = hold(g)
        now["hand_" + side] = now["fore_" + side] = (unquat(q), p)
        js = joints(g)
        for k, d in enumerate(A.DIGITS):
            for j in range(3):
                b = next(b for b in rest if b["name"] == f"{d}{j + 1}_{side}")
                pr, pp = now[b["parent"]]
                now[b["name"]] = (pr @ unquat(js[k * 3 + j]), pr @ np.array(b["at"]) + pp)
    for i, n in enumerate(names):
        if n in now:
            r0, p0 = at[n]
            r, p = now[n]
            bones[i, :, :3] = r @ r0.T
            bones[i, :, 3] = p - r @ r0.T @ p0
    top = m["bones"][np.arange(len(m["bones"])), m["weights"].argmax(1)]
    keep = np.array([names[i] in now and not names[i].startswith("fore") for i in top])
    x = np.einsum("ij,ijkl->ikl", m["weights"][keep], bones[m["bones"][keep]])
    return np.einsum("ikl,il->ik", x[:, :, :3], m["vertex"][keep]) + x[:, :, 3], np.array(names)[top[keep]], keep


def unquat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def write(path, grasps, keels):
    v = lambda q: "Quaternion(%.6f, %.6f, %.6f, %.6f)" % tuple(q)
    at = lambda g: "Transform3D(Basis(%s), Vector3(%.6f, %.6f, %.6f))" % (v(hold(g)[0]), *hold(g)[1])
    lines = ["## How the VK-9's gloves hold a Thorn gun. Written by docs/art/vk9/holds.py;",
             "## change the numbers there. Joints run index, middle, ring, pinky, thumb, three each.", "extends RefCounted", ""]
    for name, g in grasps.items():
        if "r" in g:
            lines += [f"static var {name}_hold := {at(g)}"]
        lines += [f"static var {name}: Array[Quaternion] = ["] + [f"\t{v(q)}," for q in joints(g)] + ["]", ""]
    lines += ["## The support hand on each gun's own underside; a gun not listed gets the saddle.", "static var keels := {"]
    for name, g in keels.items():
        lines += [f'\t"{name}": {{"hold": {at(g)}, "joints": [']+ [f"\t\t{v(q)}," for q in joints(g)] + ["\t] as Array[Quaternion]},"]
    path.write_text("\n".join(lines + ["}"]) + "\n")


def web(m, g):
    """How much the glove stretches between the thumb and the hand: the area of
    those triangles, in cm2, times how far over half as long again as at rest
    their longest edge is."""
    v, who, keep = skinned(m, dict(r=g))
    t = m["index"][keep[m["index"]].all(1)]
    edge = lambda x, t: np.linalg.norm(x[t] - x[np.roll(t, 1, 1)], axis=2)
    was = edge(m["vertex"], t)
    t = (np.cumsum(keep) - 1)[t]
    long = (edge(v, t) / np.maximum(was, 1e-6)).max(1)
    area = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1) / 2
    near = np.char.startswith(who[t], "thumb").any(1)
    return float((area * np.maximum(long - 1.5, 0) * near).sum() * 1e4)


def report(grasps, keels, solids):
    from meshio import load
    if not (A.OUT / "mesh.json").exists():
        return
    m = load(A.OUT / "mesh")["Gloves"]
    vk9 = A.solve(False)["grip"]
    r, p = mirror(vk9["r"], vk9["p"])
    print("  thumb web stretch: %.1f, on the VK-9 %.1f" % (web(m, grasps["grip"]), web(m, dict(vk9, r=r, p=p))))
    for name in ["the two solids", *solids]:
        if name not in ("the two solids", "spitter") and name not in keels:
            continue
        v, who, _ = skinned(m, dict(l=keels.get(name, grasps["saddle"]), r=grasps["grip"]))
        ours = np.array([w.endswith("_r") for w in who])
        out = []
        for side, mask in (("right", ours), ("left", ~ours)):
            if side == "left" and name == "spitter":
                continue
            sdf = solids.get(name, post_sdf if side == "right" else saddle_sdf)
            d = sdf(v[mask])
            tips = " ".join("%s %.1f" % (f, d[[w.startswith(f + "3") for w in who[mask]]].min() * 1000) for f in A.DIGITS)
            out.append("%s sinks %.1f mm at most (%s); fingertips %s" % (side, -d.min() * 1000, who[mask][d.argmin()], tips))
        print(f"  {name:15s}", "\n                  ".join(out))


if __name__ == "__main__":
    grip, pull = right()
    grasps = dict(grip=grip, pull=pull, saddle=left())
    grasps["loose"] = dict(pose=free(index=(4, 14, 10, 6), middle=(5, 16, 10, 1), ring=(6, 18, 12, -3), pinky=(8, 20, 12, -7), thumb=(-26, 6, 8)))
    solids, keels = {}, {}
    if (A.OUT / "thorn.json").exists():
        from meshio import load
        for name, m in load(A.OUT / "thorn").items():
            solids[name] = solid(m)
            if name != "spitter":
                keels[name] = left(solids[name], name, slide=BACK.get(name, 0.0))
    report(grasps, keels, solids)
    if "--dry" not in sys.argv:
        write(A.ROOT / "scripts" / "firstperson" / "grasps.gd", grasps, keels)
