"""low.npz to one skinned mesh: hidden faces out, charts packed, normals,
tangents and weights in. Writes build/okafor/mesh.npz."""
import sys

import numpy as np
import trimesh
import trimesh.ray.ray_pyembree
import xatlas
from scipy.sparse import coo_matrix

import mesh as M
import rig
from kit import GLASS
from rig import A, INDEX, OUT
from sdf import cone, step, to



def hemisphere(n):
    """Cosine-weighted directions about +Z."""
    i = np.arange(n) + .5
    r = np.sqrt(i / n)
    a = np.pi * (1 + 5 ** .5) * i
    return np.column_stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)])


def frames(n):
    s = np.where(n[:, 2] >= 0, 1.0, -1.0)
    a = -1 / (s + n[:, 2])
    b = n[:, 0] * n[:, 1] * a
    return np.column_stack([1 + s * n[:, 0] ** 2 * a, s * b, -s * n[:, 0]]), np.column_stack([b, s + n[:, 1] ** 2 * a, -n[:, 1]])


def openness(tm, p, n, rays, reach, lift=.0012):
    """Share of the hemisphere over each point that is clear for `reach` metres."""
    d = hemisphere(rays)
    t, b = frames(n)
    out = np.zeros(len(p), np.float32)
    ray = trimesh.ray.ray_pyembree.RayMeshIntersector(tm, scale_to_box=False)
    for k in range(0, len(p), 20000):
        q, nn, tt, bb = p[k:k + 20000], n[k:k + 20000], t[k:k + 20000], b[k:k + 20000]
        w = d[None, :, :1] * tt[:, None] + d[None, :, 1:2] * bb[:, None] + d[None, :, 2:] * nn[:, None]
        o = np.repeat(q + nn * lift, rays, 0)
        w = w.reshape(-1, 3)
        # distance to the first hit decides it: far walls don't shade
        dist = ray._scene.run(o.astype(np.float32), w.astype(np.float32), dists=np.full(len(o), 4.0, np.float32), query="DISTANCE")
        out[k:k + 20000] = np.clip(dist / reach, 0, 1).reshape(-1, rays).mean(1)
    return out


def cull(v, f, tm, soft):
    """Drops faces nothing outside can see, keeping two rings past the visible ones."""
    c = v[f].mean(1)
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    seen = openness(tm, c, n, 96, .60) > (.10 if soft else .19)
    for _ in range(3 if soft else 1):
        hit = np.zeros(len(v), bool)
        hit[f[seen]] = True
        seen = hit[f].any(1)
    f = f[seen]
    used, inv = np.unique(f, return_inverse=True)
    return v[used], inv.reshape(-1, 3)


# ---------------------------------------------------------------- weights
def ramp(x, a, b):
    return step(a, b, x)


def smooth_weights(w, f, n):
    i = f[:, [0, 1, 2]].ravel()
    j = f[:, [1, 2, 0]].ravel()
    m = coo_matrix((np.ones(len(i)), (i, j)), (len(w), len(w))).tocsr()
    m = ((m + m.T) > 0).astype(float)
    deg = np.maximum(np.asarray(m.sum(1)).ravel(), 1)
    for _ in range(n):
        w = .5 * w + .5 * (m @ w) / deg[:, None]
    return w


def suit_weights(v, f):
    import suit
    w = np.zeros((len(v), len(INDEX)))
    left = v[:, 0] < 0
    q = (v * np.where(left, -1, 1)[:, None] ** np.array([1, 0, 0])).astype(np.float32)
    x, y, z = q.T
    trunk = suit.TRUNK(x, y, -z + .006)
    a, u, fo = suit.arm(q)
    l, t, k = suit.leg(q)
    b, g = suit.boot(q)
    arm = ramp(u[:, 1], -.035, .055) * ramp(trunk - a, -.045, .02)
    clav = ramp(x, .05, .14) * ramp(y, 1.43, 1.51) * (1 - arm)
    # the hip crease runs diagonally from the crotch to the hip bone
    leg = ramp(.985 - y - .30 * (x - .10), -.045, .075) * (x > 0)
    for side, m in (("R", ~left), ("L", left)):
        own = (1 - leg) * (1 - arm)
        body = own * (1 - clav)
        r1, r2, r3, r4 = ramp(y, 1.085, 1.185), ramp(y, 1.235, 1.345), ramp(y, 1.545, 1.605), ramp(y, 1.625, 1.690)
        cols = {"Hips": body * (1 - r1), "Spine": body * r1 * (1 - r2), "Chest": body * r2 * (1 - r3), "Neck": body * r3 * (1 - r4), "Head": body * r4,
                f"Clavicle.{side}": own * clav}
        bend = np.where(u[:, 1] < rig.UPPER, u[:, 1] - rig.UPPER, np.maximum(fo[:, 1], 0))
        e = ramp(bend, -.035, .035)
        cols[f"UpperArm.{side}"], cols[f"Forearm.{side}"] = arm * (1 - e), arm * e
        bend = np.where(t[:, 1] < rig.THIGH, t[:, 1] - rig.THIGH, np.maximum(k[:, 1], 0))
        kn = ramp(bend, -.050, .050)
        ank = ramp(-g[:, 2], -.040, .030)
        toe = ramp(g[:, 1], .135, .165) * ank
        cols[f"Thigh.{side}"] = leg * (1 - kn)
        cols[f"Shin.{side}"] = leg * kn * (1 - ank)
        cols[f"Foot.{side}"] = leg * kn * ank * (1 - toe)
        cols[f"Toe.{side}"] = leg * kn * ank * toe
        for name, c in cols.items():
            w[m, INDEX[name]] += c[m]
    return smooth_weights(w, f, 6)


def glove_weights(v, f, side):
    import suit
    h = v * [-1 if side == "L" else 1, 1, 1]
    h = ((h - rig.at("Hand.R")) @ rig.basis("Hand.R")).astype(np.float32)
    w = np.zeros((len(v), len(INDEX)))
    gaps, ramps = [], []
    for bone, links in suit.DIG.items():
        gaps.append(np.min([cone(h, a, b, ra, rb) for _, a, b, ra, rb, _ in links], 0))
        r0, a0 = links[0][0], links[0][1]
        s = (h - a0) @ r0[:, 1]
        root = ramp(s, -.006, .030) if bone == "Thumb" else ramp(s, -.010, .010)
        joints = [ramp((h - links[j][1]) @ ((links[j - 1][0] + links[j][0])[:, 1] / 2), -.006, .006) for j in (1, 2)]
        ramps.append((root, *joints))
    gaps = np.stack(gaps, 1)
    share = np.exp(-np.maximum(gaps - gaps.min(1, keepdims=True), 0) / .0011)
    share[share < .04] = 0
    share /= share.sum(1, keepdims=True)
    hold = np.ones(len(v))
    for i, bone in enumerate(suit.DIG):
        root, a, b = ramps[i]
        m = share[:, i] * root
        hold -= m
        for j, c in enumerate((m * (1 - a), m * a * (1 - b), m * a * b)):
            w[:, INDEX[f"{bone}{j + 1}.{side}"]] += c
    fore = ramp(-h[:, 1], -.004, .030)
    w *= (1 - fore)[:, None]
    w[:, INDEX[f"Hand.{side}"]] += hold * (1 - fore)
    w[:, INDEX[f"Forearm.{side}"]] += fore
    return smooth_weights(w, f, 1)


def main():
    low = np.load(OUT / "low.npz")
    parts = [p for p in M.load() if p.name + "|v" in low.files]
    everything, off = [], 0
    for p in parts:
        everything.append((M.snap(p.fn, low[p.name + "|v"]), low[p.name + "|f"]))
    allv = np.concatenate([v for v, _ in everything])
    allf = np.concatenate([f + o for (v, f), o in zip(everything, np.cumsum([0] + [len(v) for v, _ in everything[:-1]]))])
    tm = trimesh.Trimesh(allv, allf, process=False)
    np.savez(OUT / "occluder.npz", v=allv, f=allf)
    kept = [cull(v, f, tm, not p.bone or p.name.startswith("Glove")) for p, (v, f) in zip(parts, everything)]
    co = xatlas.ChartOptions()
    co.max_iterations = 2
    co.normal_deviation_weight = 2.0
    co.normal_seam_weight = 1.0
    co.max_cost = 3.0
    size = int(next((a[7:] for a in sys.argv if a.startswith("--size=")), 4096))

    def pack(density):
        atlas = xatlas.Atlas()
        for p, (v, f) in zip(parts, kept):
            atlas.add_mesh((v * p.density).astype(np.float32), f.astype(np.uint32))
        po = xatlas.PackOptions()
        po.padding = 5
        po.bilinear = True
        po.rotate_charts = True
        po.texels_per_unit = density
        atlas.generate(co, po)
        return atlas

    # xatlas grows the sheet to fit, so find the density that just fits ours
    density, best = 1400 * size / 4096, None
    for _ in range(4):
        atlas = pack(density)
        full = max(atlas.width, atlas.height)
        if full <= size and (best is None or density > best[0]):
            best = (density, atlas)
            if full > size * .985:
                break
        density *= size / full * (.997 if full > size else .999)
    density, atlas = best
    print("texels per metre", round(density))
    print("atlas", atlas.width, atlas.height, "charts", atlas.chart_count, "fill", round(atlas.utilization if np.isscalar(atlas.utilization) else atlas.utilization[0], 3), "sheets", atlas.atlas_count)
    V, N, T, UV, F, PART, B, W = [], [], [], [], [], [], [], []
    base = 0
    for i, (p, (v, f)) in enumerate(zip(parts, kept)):
        vm, idx, uv = atlas[i]
        idx = idx.astype(int)
        uv = uv * [atlas.width / size, atlas.height / size]
        pos = v[vm]
        # normals are averaged inside a chart only: each chart is a smoothing group
        e1, e2 = pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]]
        fn = np.cross(e1, e2)
        nrm = np.zeros_like(pos)
        d1, d2 = uv[idx[:, 1]] - uv[idx[:, 0]], uv[idx[:, 2]] - uv[idx[:, 0]]
        det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
        tg = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * np.sign(det)[:, None]
        tan = np.zeros_like(pos)
        sign = np.zeros(len(pos))
        for k in range(3):
            np.add.at(nrm, idx[:, k], fn)
            np.add.at(tan, idx[:, k], tg / np.maximum(np.linalg.norm(tg, axis=1, keepdims=True), 1e-12))
            np.add.at(sign, idx[:, k], np.sign(det))
        nrm /= np.maximum(np.linalg.norm(nrm, axis=1, keepdims=True), 1e-20)
        tan -= nrm * (tan * nrm).sum(1, keepdims=True)
        bad = np.linalg.norm(tan, axis=1) < 1e-6
        tan[bad] = frames(nrm[bad])[0]
        tan /= np.linalg.norm(tan, axis=1, keepdims=True)
        if not p.bone:
            w = suit_weights(v, f)
        elif p.name.startswith("Glove"):
            w = glove_weights(v, f, p.name[-1])
        else:
            w = np.zeros((len(v), len(INDEX)))
            w[:, INDEX[p.bone]] = 1
        o = np.argsort(-w, 1)[:, :4]
        top = np.take_along_axis(w, o, 1)
        top[top < .01] = 0
        top /= top.sum(1, keepdims=True)
        V.append(pos), N.append(nrm), UV.append(uv), F.append(idx + base), PART.append(np.full(len(idx), i))
        T.append(np.column_stack([tan, np.where(sign >= 0, 1.0, -1.0)])), B.append(o[vm]), W.append(top[vm])
        base += len(pos)
    cat = np.concatenate
    np.savez(OUT / "mesh.npz", v=cat(V).astype(np.float32), n=cat(N).astype(np.float32), t=cat(T).astype(np.float32), uv=cat(UV).astype(np.float32),
             f=cat(F).astype(np.int32), part=cat(PART).astype(np.int32), bones=cat(B).astype(np.int32), weights=cat(W).astype(np.float32),
             names=np.array([p.name for p in parts]), size=size)
    print("triangles", sum(len(f) for f in F), "vertices", base, "before culling", len(allf))


if __name__ == "__main__":
    main()
