"""Sculpts the Thorn's guns and bakes them for package.gd.

  blender -b --factory-startup --python-exit-code 1 -P docs/art/ordnance/guns.py -- [names] [--draft] [--paint]

Writes build/ordnance/<name>.{json,bin} and <name>_{form,skin,matter}.png. --paint
only colours what the last sculpt of that size left in <name>.npz: seconds, not minutes.
Everything written is in the frame of the gun on the ground: +X along the bore, its
origin where the Thorn holds it. The forms (forms.py) are in the player's.
"""

import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from math import tau
from pathlib import Path

import numpy as np

sys.path[:0] = [str(Path(__file__).parent), str(Path(__file__).parents[1] / "growths")]
import field  # noqa: E402
import sculpt as growths  # noqa: E402  (docs/art/growths: reduction, unwrap, files)
from field import F, _chunks, cells, coarse, coarsen, fbm, fill, gradient, noise, raster, snap, spill, step, surface  # noqa: E402
from forms import GUNS, Stuff, pack  # noqa: E402

REPO = Path(__file__).resolve().parents[3]
OUT = REPO / "build" / "ordnance"
UNIT = 0.05          # metres: what the relief and the shade in the maps are measured by
TRIS = 27000
field.POOL = ThreadPoolExecutor(4)
growths.OUT = OUT


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], F)


# dark, light, worn edge of the chitin; horn root and tip; iron, its oil and its bare edge
SKIN = {
    "spitter": dict(chitin=("2e190e", "8d5a2a", "d3ab72"), horn=("35231a", "b59a72"), iron=("3a332b", "75644a", "c0a273")),
    "repeater": dict(chitin=("0a2a32", "35808a", "a3c9ba"), horn=("30282a", "b3a792"), iron=("332f35", "6c6470", "b0a2ab")),
    "spore_launcher": dict(chitin=("23260f", "76803c", "bdba7a"), horn=("3e2f20", "ddd0b4"), bone=0.20, iron=("3a3325", "756440", "c3a96e")),
    "lance": dict(chitin=("262138", "7a70a8", "cbc1d6"), horn=("2f2529", "bfb3a6"), iron=("35313a", "6a5b5a", "bd9f88")),
    "quillcaster": dict(chitin=("0c2420", "2f6f60", "a8cdb4"), horn=("20302c", "d9e2cf"), iron=("2c3332", "5a6c68", "a5b8b0")),
    "maw": dict(chitin=("2c0c0b", "7d2a22", "c98468"), horn=("4a2c1c", "efe0bd"), bone=0.22, iron=("3a2f2a", "755c48", "c3a07c")),
    "gall_cannon": dict(chitin=("1b1418", "54383a", "b58a72"), horn=("241a1a", "9c8268"), iron=("2c2829", "66544a", "c79a72")),
}
SINEW = ("120707", "42201a", "94674f")


def ramp(t, *c):
    """Through the colours c, evenly spaced, at t 0..1."""
    c = np.array([rgb(x) for x in c])
    x = np.clip(t, 0, 1) * (len(c) - 1)
    i = np.minimum(x.astype(int), len(c) - 2)
    return c[i] + (c[i + 1] - c[i]) * (x - i)[:, None]


def paint(name, p, n, ao, edge, look):
    """Colour, roughness, metal, light and wet film at every texel."""
    k = {key: look[:, i] for i, key in enumerate(Stuff.KEYS)}
    s = SKIN[name]
    big = fbm(p * F(21.0), 700, 3)
    mid = fbm(p * F(75.0), 710, 3)
    small = noise(p * F(340.0), 720)
    dirt = np.clip(step(0.62, 0.16, ao) + 0.25 * mid * step(0.8, 0.3, ao), 0, 1)
    worn = np.clip(edge * (0.75 + 0.8 * mid + 0.35 * small), 0, 1)
    tone = k["tone"]
    # chitin: deep in its colour, paler where it has grown last, bare horn where it rubs
    c = ramp(np.clip(tone * 0.95 + 0.30 * big + 0.12 * small - 0.05, 0, 1), s["chitin"][0], s["chitin"][0], s["chitin"][1])
    spots, _ = cells(p * F(140.0), 731)
    c = c * (1 - 0.35 * step(0.36, 0.18, spots)[:, None] * step(-0.1, 0.3, big)[:, None])
    c = c + (rgb(s["chitin"][2]) - c) * (0.80 * worn * worn)[:, None]
    col = c * k["chitin"][:, None]
    rough = k["chitin"] * (0.40 + 0.16 * mid - 0.12 * tone + 0.20 * worn)
    # horn: from the dark root to the pale tip
    t = np.clip(0.24 + s.get("bone", 0.0) + 0.72 * (tone - 0.40) + 0.20 * big + 0.50 * worn + 0.55 * np.clip(k["mark"], 0, 1), 0, 1)
    col += ramp(t, s["horn"][0], s["horn"][0], s["horn"][1]) * k["horn"][:, None]
    rough += k["horn"] * (0.46 + 0.14 * mid + 0.10 * small)
    # iron: black with oil, brown where it was quenched, rubbed bright on its edges
    t = np.clip(0.38 + 0.45 * (tone - 0.5) + 0.30 * big, 0, 1)
    c = ramp(t, "1c1a1b", s["iron"][0], s["iron"][1])
    heat = np.clip(k["mark"], 0, 1)
    film_ = 0.5 + 0.5 * np.sin(tau * (1.4 * heat + 0.55 * big + 0.3 * mid)[:, None] + np.array([0.0, 2.1, 4.2], F))
    c = c + (film_ * rgb("5a5058") - c * 0.35) * (0.30 * heat * step(0.05, 0.4, heat))[:, None]
    c = c + (rgb(s["iron"][2]) - c) * np.clip(1.1 * worn + 0.12 * np.maximum(small, 0), 0, 1)[:, None]
    col += c * k["metal"][:, None]
    rough += k["metal"] * (0.42 + 0.17 * mid + 0.09 * small - 0.16 * worn + 0.16 * dirt)
    # sinew: wet and dark between its strands
    col += ramp(np.clip(tone + 0.2 * big, 0, 1), *SINEW) * (1 + 0.2 * mid[:, None]) * k["sinew"][:, None]
    rough += k["sinew"] * (0.36 + 0.14 * mid + 0.12 * tone)
    # a membrane: its colour comes from the light behind it (the shader's tint)
    col += ramp(tone, "0a0706", "2a201d", "57483f") * k["gland"][:, None]
    rough += k["gland"] * (0.20 + 0.06 * mid)
    col = col * (1 - 0.62 * dirt)[:, None]
    rough = rough + 0.18 * dirt * (1 - k["gland"])
    metal = k["metal"] * (0.62 - 0.35 * dirt)
    # 0.2 to 1: a membrane and the light behind it. Under 0.2: what leaks from the folds
    shine = k["light"] * step(0.3, 0.6, k["gland"])
    leak = 0.17 * step(0.50, 0.14, ao) * (1 - k["gland"]) * step(-0.045, -0.025, p[:, 1])
    light = np.where(shine > 0.02, 0.22 + 0.78 * np.clip(shine, 0, 1) * (0.30 + 0.70 * tone), leak)
    film = np.clip(k["gland"] + k["sinew"] * 0.75 + k["chitin"] * (0.55 - 0.35 * worn) + 0.18 * k["horn"] + 0.35 * k["metal"] * dirt, 0, 1)
    return np.clip(col, 0, 1), np.clip(np.stack([rough, metal, light, film], 1), 0, 1)


def ground_frame(k, v):
    """From the hand's frame to the ground's."""
    return pack((-v[:, 2] - 0.20) / k["size"], (v[:, 1] - k["bore"]) / k["size"], v[:, 0] / k["size"])


def turned(n):
    return pack(-n[:, 2], n[:, 1], n[:, 0])


def bake(form, v, n, uv, tris, size):
    tri, bary = raster(uv, tris, size)
    used = (tri >= 0).mean()
    tri, bary = spill(tri, bary, uv, tris, size, 4)
    on = tri >= 0
    t, b = tris[tri[on]], bary[on]
    p = np.einsum("ij,ijk->ik", b, v[t]).astype(F)
    m = np.einsum("ij,ijk->ik", b, n[t]).astype(F)
    m /= np.linalg.norm(m, axis=1, keepdims=True)
    start, travel = p, np.zeros(len(p), F)
    dist = lambda q: form(q).d
    for _ in range(4):
        travel = np.clip(travel - 0.9 * _chunks(dist, p), -0.09 * UNIT, 0.09 * UNIT)
        p = start + m * travel[:, None]
    g = gradient(form, p, 0.0040 * UNIT)
    away = np.einsum("ij,ij->i", g, m) < 0.05
    g[away] = m[away]
    ao = field.occlusion(form, p, g, 0.5 * UNIT)
    edge = np.zeros(len(p), F)
    for r, w in ((0.0016, 0.6), (0.0040, 0.6)):      # an edge: little lies under it
        edge += w * np.clip(1.0 + _chunks(dist, p - g * F(r)) / F(r) - 0.12, 0, 1)
    look = _chunks(lambda q: (lambda f: np.stack([getattr(f, k) for k in Stuff.KEYS], 1))(form(q)), p)
    return on, p, g, ao, np.clip(edge * 1.3, 0, 1), look, used


def favour(me, pos, tri, label, ground, wide):
    """What the player looks at gets the texels: the back and the top of the gun."""
    data = me.uv_layers.active.data
    uv = np.zeros(len(data) * 2, F)
    data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    mid = pos[tri].mean(1)
    cr = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    down = -cr[:, 1] / (np.linalg.norm(cr, axis=1) + 1e-12)
    far = np.clip((-mid[:, 2] - 0.10) / 0.6, 0, 1)
    weight = 1.10 - 0.42 * far - 0.38 * np.clip(down, 0, 1) - 0.2 * (mid[:, 1] < -0.06)
    for l in np.unique(label):
        m = label == l
        c = uv[m].mean((0, 1))
        uv[m] = c + (uv[m] - c) * F(max(weight[m].mean(), 0.4))
    data.foreach_set("uv", uv.ravel())


growths.favour = favour


def build(name, draft):
    began = time.time()
    k = GUNS[name]
    form = k["form"]
    v, t = coarse(surface)(form, k["lo"], k["hi"], 0.0026 if draft else 0.0019)
    t = growths.outside(v, t)
    print(f"{name}: {len(t)} sculpted triangles, {time.time() - began:.0f} s", flush=True)
    size = 1024 if draft else 2048
    pos, tri, uv = growths.reduce(v, t, TRIS, 90, -9.0, 9.0, size)
    pos = coarse(snap)(form, pos, 0.0012)
    n = coarse(gradient)(form, pos, 0.0010)
    order, uv2, tri2 = growths.weld(pos, tri, uv)
    on, p, g, ao, edge, look, used = bake(form, pos[order], n[order], uv2, tri2, size)
    at = pos[order]
    f = coarse(form)(at)
    data = dict(vertex=ground_frame(k, at), normal=turned(n[order]), uv=uv2, index=tri2,
                stir=np.column_stack([turned(n[order]) * (f.swell * f.gland * np.clip(f.light, 0, 1))[:, None], f.slide]))
    levels = coarsen(pos / k["size"], tri, tri2, [(TRIS // 3, 0.006), (TRIS // 9, 0.02), (TRIS // 30, 0.06)])
    growths.save(name, data, levels)
    np.savez(OUT / f"{name}.npz", on=on, p=p, g=g, ao=ao, edge=edge, look=look)
    print(f"SCULPTED {name}: {len(tri2)} triangles, {len(at)} vertices, {used:.0%} of a {size} atlas, far " + " ".join(f"{len(l)}@{e:.4f}" for l, e in levels) + f", {time.time() - began:.0f} s", flush=True)


def colour(name):
    began = time.time()
    a = np.load(OUT / f"{name}.npz")
    on = a["on"]
    size = len(on)
    col, matter = paint(name, a["p"], a["g"], a["ao"], a["edge"], a["look"])
    for kind, val in (("form", np.column_stack([turned(a["g"]) * 0.5 + 0.5, a["ao"]])), ("skin", np.column_stack([col, a["ao"] * 0 + 1])), ("matter", matter)):
        img = np.zeros((size, size, 4), F)
        img[on] = val
        growths.png(OUT / f"{name}_{kind}.png", fill(img, on))
    print(f"PAINTED {name}, {time.time() - began:.0f} s", flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    OUT.mkdir(parents=True, exist_ok=True)
    (REPO / "build" / ".gdignore").touch()
    for name in [a for a in args if not a.startswith("--")] or [*GUNS]:
        if "--paint" not in args:
            build(name, "--draft" in args)
        colour(name)
