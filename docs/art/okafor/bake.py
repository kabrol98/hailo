"""Bakes the maps straight from the distance fields: every texel is moved on to
the exact surface, so panel lines, bolts and bevels need no high-poly mesh.

    python bake.py [--size=1024] [--only=regex]     (draft with a small --size)
"""
import os
import re
import sys
import time
from concurrent.futures import ProcessPoolExecutor

import numba as nb
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

import mesh as M
import paint
import sdf
from rig import OUT


@nb.njit(parallel=True, cache=True)
def raster(uv, f, size):
    """Triangle and barycentrics of every texel, two texels past the edges."""
    tri = np.full((size, size), -1, np.int32)
    bar = np.zeros((size, size, 2), np.float32)
    best = np.full((size, size), 1e9, np.float32)
    bands = 24
    for band in nb.prange(bands):
        r0, r1 = band * size // bands, (band + 1) * size // bands
        for i in range(len(f)):
            ax, ay = uv[f[i, 0]] * size - .5
            bx, by = uv[f[i, 1]] * size - .5
            cx, cy = uv[f[i, 2]] * size - .5
            det = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
            if abs(det) < 1e-9:
                continue
            y0, y1 = max(r0, int(np.floor(min(ay, by, cy))) - 2), min(r1 - 1, int(np.ceil(max(ay, by, cy))) + 2)
            if y0 > y1:
                continue
            x0, x1 = max(0, int(np.floor(min(ax, bx, cx))) - 2), min(size - 1, int(np.ceil(max(ax, bx, cx))) + 2)
            la = np.hypot(cx - bx, cy - by) / abs(det)
            lb = np.hypot(cx - ax, cy - ay) / abs(det)
            lc = np.hypot(bx - ax, by - ay) / abs(det)
            for y in range(y0, y1 + 1):
                for x in range(x0, x1 + 1):
                    v = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / det
                    w = ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / det
                    u = 1 - v - w
                    # texels outside the triangle by at most 2 are gutter
                    out = max(-u / la, -v / lb, -w / lc, 0.0)
                    if out < 2.2 and out < best[y, x]:
                        best[y, x] = out
                        tri[y, x] = i
                        bar[y, x, 0], bar[y, x, 1] = v, w
    return tri, bar


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-9)


def seat(fn, p, n):
    """Slides p along n on to the surface."""
    s = np.zeros(len(p), np.float32)
    h = np.float32(3e-4)
    for _ in range(4):
        q = p + n * s[:, None]
        d = sdf.run(fn, q)[0]
        slope = (sdf.run(fn, q + n * h)[0] - d) / h
        s -= np.clip(d / np.maximum(slope, .4), -.0016, .0016)
    q = p + n * s[:, None]
    # past a silhouette the normal misses: take the nearest point instead
    lost = np.abs(sdf.run(fn, q)[0]) > .0006
    if lost.any():
        q[lost] = M.snap(fn, p[lost], 5, .008)
        lost[lost] = np.abs(sdf.run(fn, q[lost])[0]) > .0012
    return q, lost


TETRA = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], np.float32)


def look(fn, p):
    """Normal, curvature and finish on the surface."""
    g = np.zeros_like(p)
    for o in TETRA:
        g += o * sdf.run(fn, p + o * np.float32(2.2e-4))[0][:, None]
    g = unit(g)
    lap = -4 * 0
    h = np.float32(.0013)
    d0, fin = sdf.run(fn, p - g * np.float32(1.5e-4))
    d0 = sdf.run(fn, p)[0]
    total = -4 * d0
    for o in TETRA:
        total = total + sdf.run(fn, p + o * h)[0]
    lap = total / (2 * h * h)
    return g, lap, fin


def srgb(x):
    return np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)


def fill(img, mask):
    """Runs the edge colours out into the gutters, so mipmaps stay clean."""
    idx = distance_transform_edt(~mask, return_distances=False, return_indices=True)
    return img[idx[0], idx[1]]


def occlusion(P, N, tri, size):
    """Ray-cast sky visibility on a sparse grid, spread over the charts."""
    import trimesh
    import unwrap
    z = np.load(OUT / "occluder.npz")
    tm = trimesh.Trimesh(z["v"], z["f"], process=False)
    s = max(1, size // 1024)
    ys, xs = np.mgrid[s // 2:size:s, s // 2:size:s]
    ok = tri[ys, xs] >= 0
    y, x = ys[ok], xs[ok]
    a = unwrap.openness(tm, P[y, x].astype(float), N[y, x].astype(float), 40, .22, lift=.0035)
    small = np.zeros(ys.shape, np.float32)
    small[ok] = a
    w = ok.astype(np.float32)
    small, w = gaussian_filter(small, 1.0), gaussian_filter(w, 1.0)
    small = fill(small / np.maximum(w, 1e-4), w > .05)
    full = np.asarray(Image.fromarray(small).resize((size, size), Image.BICUBIC))
    return np.clip(full, 0, 1)


def surface(name, p, nn, tt, bb, ao):
    """All maps for the texels of one part."""
    sdf.FINE[0] = True
    fn = next(q for q in M.load() if q.name == name).fn
    q, lost = seat(fn, p, nn)
    g, curv, fin = look(fn, q)
    bad = lost | ((g * nn).sum(1) < .05)
    g[bad] = nn[bad]
    curv[lost] = 0
    c, r, me, e, h = sdf.run(lambda x, *rest: paint.shade(name, x, *rest), q, g, fin, curv, ao)
    # relief, as a slope across the tangent plane
    step = np.float32(4e-4)
    T = unit(tt - g * (tt * g).sum(1, keepdims=True))
    B = np.cross(g, T)
    h0 = sdf.run(paint.relief, q, fin)
    ht = sdf.run(paint.relief, q + T * step, fin)
    hb = sdf.run(paint.relief, q + B * step, fin)
    g = unit(g - T * ((ht - h0) / step)[:, None] - B * ((hb - h0) / step)[:, None])
    near = np.clip(1 - np.maximum(-curv / 900, 0), .55, 1)
    orm = np.column_stack([np.clip(ao * 1.12, 0, 1) ** .8 * near, r, me])
    nm = np.column_stack([(g * tt).sum(1), (g * bb).sum(1), np.maximum((g * nn).sum(1), .12)])
    return c, orm, nm, e[:, None] * np.asarray(paint.LIVERY["light"], np.float32), int(lost.sum())


def main():
    arg = lambda k, d: next((a.split("=", 1)[1] for a in sys.argv if a.startswith(f"--{k}=")), d)
    size, only = int(arg("size", 4096)), arg("only", "")
    t0 = time.time()
    m = np.load(OUT / "mesh.npz")
    v, n, t, uv, f, part, names = (m[k] for k in ("v", "n", "t", "uv", "f", "part", "names"))
    tri, bar = raster(uv.astype(np.float64), f, size)
    mask = tri >= 0
    b = np.dstack([1 - bar.sum(2), bar])[mask].astype(np.float32)
    ids = tri[mask]
    lerp = lambda a: (a[f[ids]] * b[:, :, None]).sum(1)
    p, nn, tt = lerp(v), unit(lerp(n)), lerp(t[:, :3])
    tt = unit(tt - nn * (tt * nn).sum(1, keepdims=True))
    bb = np.cross(nn, tt) * t[f[ids, 0], 3][:, None]
    print(f"raster {mask.mean():.0%} {time.time() - t0:.0f}s", flush=True)
    P, N = np.zeros((size, size, 3), np.float32), np.zeros((size, size, 3), np.float32)
    P[mask], N[mask] = p, nn
    ao = occlusion(P, N, tri, size)[mask]
    print(f"occlusion {time.time() - t0:.0f}s", flush=True)
    who = part[ids]
    order = np.argsort(who, kind="stable")
    ends = np.searchsorted(who[order], np.arange(len(names) + 1))
    color, orm, nm, glow = (np.zeros((len(p), 3), np.float32) for _ in range(4))
    nm[:] = (0, 0, 1)
    lostn = 0
    jobs = []
    for i, name in enumerate(names):
        k = order[ends[i]:ends[i + 1]]
        if len(k) and re.search(only, str(name)):
            jobs += [(str(name), c) for c in np.array_split(k, len(k) // 400000 + 1)]
    jobs.sort(key=lambda j: -len(j[1]))
    os.environ["OKAFOR_THREADS"] = "2"
    with ProcessPoolExecutor(8) as pool:
        futures = [pool.submit(surface, name, p[k], nn[k], tt[k], bb[k], ao[k]) for name, k in jobs]
        for (name, k), r in zip(jobs, futures):
            color[k], orm[k], nm[k], glow[k], lost = r.result()
            lostn += lost
            if "--verbose" in sys.argv and lost > .02 * len(k):
                print("  lost", name, f"{lost / len(k):.0%}")
    print(f"surface {time.time() - t0:.0f}s, texels off the surface {lostn / len(p):.2%}", flush=True)
    nm = unit(nm)
    maps = OUT / "maps"
    maps.mkdir(exist_ok=True)

    def save(key, a, scale=1):
        img = np.zeros((size, size, 3), np.float32)
        img[mask] = a
        img = fill(img, mask)
        if scale > 1:
            img = img.reshape(size // scale, scale, size // scale, scale, 3).mean((1, 3))
        Image.fromarray((np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)).save(maps / f"{key}.png", compress_level=1)
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(4) as pool:
        for r in [pool.submit(save, "color", srgb(color)), pool.submit(save, "orm", orm, 2), pool.submit(save, "normal", nm * .5 + .5), pool.submit(save, "glow", glow, 4)]:
            r.result()
    print(f"saved {time.time() - t0:.0f}s", color.mean(0).round(3), "roughness", orm[:, 1].mean().round(2))


if __name__ == "__main__":
    main()
