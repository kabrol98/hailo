"""Cuts game meshes out of the distance fields: marching cubes near the surface
only, quadric decimation, then every vertex is put back on the exact surface."""
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor

import fast_simplification
import numpy as np
from skimage.measure import marching_cubes

import kit
import sdf
from rig import OUT


def field(part, res):
    """Dense grid, but fn is called only in blocks the surface can reach."""
    # off the round numbers: a plane that meets the grid exactly makes slivers
    lo, hi = part.lo - np.array([2.37, 2.61, 2.43]) * res, part.hi + 2 * res
    n = np.ceil((hi - lo) / res).astype(int) + 1
    b = 8
    m = (n + b - 1) // b
    n = m * b + 1
    c = np.stack(np.meshgrid(*[(np.arange(k) + .5) * b for k in m], indexing="ij"), -1).reshape(-1, 3)
    d, _ = sdf.run(part.fn, lo + c * res)
    live = np.abs(d) < b * res * .87 * 1.9 + .003
    vol = np.repeat(np.repeat(np.repeat(np.where(d < 0, -.05, .05).reshape(m).astype(np.float32), b, 0), b, 1), b, 2)
    vol = np.pad(vol, ((0, 1),) * 3, mode="edge")
    cells = np.argwhere(live.reshape(m))
    k = np.stack(np.meshgrid(*[np.arange(b + 1)] * 3, indexing="ij"), -1).reshape(-1, 3)
    for i in range(0, len(cells), 4000):
        idx = (cells[i:i + 4000, None] * b + k[None]).reshape(-1, 3)
        v, _ = sdf.run(part.fn, lo + idx * res)
        vol[idx[:, 0], idx[:, 1], idx[:, 2]] = v
    return lo, vol


def gradient(fn, p, e=4e-4):
    g = np.empty((len(p), 3), np.float32)
    for k in range(3):
        o = np.zeros(3, np.float32)
        o[k] = e
        g[:, k] = sdf.run(fn, p + o)[0] - sdf.run(fn, p - o)[0]
    return g / (2 * e)


def snap(fn, p, steps=4, limit=.004):
    q = p.astype(np.float32)
    for _ in range(steps):
        d = sdf.run(fn, q)[0]
        g = gradient(fn, q)
        gg = np.maximum((g * g).sum(1), .2)
        q = q - np.clip(d / gg, -.0015, .0015)[:, None] * g
    far = np.linalg.norm(q - p, axis=1) > limit
    q[far] = p[far]
    return q


def carve(part, quick=False):
    sdf.FINE[0] = False
    res = part.res * (1.6 if quick else 1)
    lo, vol = field(part, res)
    v, f, _, _ = marching_cubes(vol, 0.0)
    v = v * res + lo
    dense = len(f)
    if part.tris and not quick:
        f = f.astype(np.int32)
        # most of the way here; decimate.py finishes it
        v, f = fast_simplification.simplify(v.astype(np.float32), f, target_count=min(len(f), part.tris * 5), agg=3)
    # skimage winds faces outward for a field that grows outward
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    g = gradient(part.fn, v[f].mean(1).astype(np.float32), 1e-3)
    if (n * g).sum() < 0:
        f = f[:, ::-1]
    return v, f, dense


def load(only=""):
    import re
    import armour  # noqa: F401
    import suit  # noqa: F401
    return [p for p in kit.PARTS if re.search(only, p.name)]


def work(name, quick):
    t = time.time()
    p = next(p for p in load() if p.name == name)
    v, f, dense = carve(p, quick)
    fin = sdf.run(p.fn, v[f].mean(1).astype(np.float32))[1]
    return name, v.astype(np.float32), f.astype(np.int32), fin, dense, time.time() - t


if __name__ == "__main__":
    # one process per part: marching cubes and the decimation use one core each
    os.environ["OKAFOR_THREADS"] = "2"
    quick = "--quick" in sys.argv
    only = next((a[7:] for a in sys.argv if a.startswith("--only=")), "")
    OUT.mkdir(parents=True, exist_ok=True)
    parts = [p for p in load(only) if not (quick and p.left and not only)]
    parts.sort(key=lambda p: -np.prod((p.hi - p.lo) / p.res))
    out, total, start = {}, 0, time.time()
    with ProcessPoolExecutor(8) as pool:
        for r in [pool.submit(work, p.name, quick) for p in parts]:
            name, v, f, fin, dense, took = r.result()
            out[name + "|v"], out[name + "|f"], out[name + "|m"], out[name + "|t"] = v, f, fin, next(p.tris for p in parts if p.name == name)
            total += len(f)
            if "--verbose" in sys.argv:
                print(f"{name:20s} {dense:8d} -> {len(f):6d}  {took:5.1f}s", flush=True)
    np.savez(OUT / ("quick.npz" if quick else "low.npz"), **out)
    print("total", total, f"{time.time() - start:.0f}s")
