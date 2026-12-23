"""Draws look.gd's recorded poses in software, so checking the choreography
needs neither a window nor the graphics card.

    uv run --with numpy --with numba --with pillow python docs/art/vk9/look.py \
        TAKE OUT.png [--fov=78] [--ticks=0,6,12 | --every=6] [--size=640x360]
        [--cols=4] [--zoom=1] [--center=0,0]
"""
import json
import sys

import numba as nb
import numpy as np
from PIL import Image, ImageDraw

from anatomy import OUT
from meshio import load

TONE = dict(Body=(0.34, 0.35, 0.36), Magazine=(0.62, 0.48, 0.28), Handle=(0.80, 0.82, 0.85), Gloves=(0.46, 0.50, 0.38),
            Round=(0.9, 0.6, 0.25), Dots=(0.6, 1.0, 0.4))
KEY = np.array([-0.45, 0.80, 0.40]) / np.linalg.norm([-0.45, 0.80, 0.40])


@nb.njit(fastmath=True, cache=True)
def fill(xy, w, shade, tris, img, depth):
    hh, ww = depth.shape
    for t in range(len(tris)):
        a, b, c = tris[t]
        if w[a] < 0.03 or w[b] < 0.03 or w[c] < 0.03:
            continue
        ax, ay = xy[a]; bx, by = xy[b]; cx, cy = xy[c]
        area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
        if area >= 0:
            continue
        x0 = max(int(min(ax, bx, cx)), 0); x1 = min(int(max(ax, bx, cx)) + 1, ww - 1)
        y0 = max(int(min(ay, by, cy)), 0); y1 = min(int(max(ay, by, cy)) + 1, hh - 1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px, py = x + 0.5, y + 0.5
                u = ((bx - px) * (cy - py) - (by - py) * (cx - px)) / area
                v = ((cx - px) * (ay - py) - (cy - py) * (ax - px)) / area
                q = 1 - u - v
                if u < 0 or v < 0 or q < 0:
                    continue
                z = u / w[a] + v / w[b] + q / w[c]
                if z > depth[y, x]:
                    depth[y, x] = z
                    for k in range(3):
                        img[y, x, k] = (u * shade[a, k] / w[a] + v * shade[b, k] / w[b] + q * shade[c, k] / w[c]) / z


def mat(f):
    m = np.array(f).reshape(3, 4)
    return m[:, :3], m[:, 3]


def posed(meshes, frame):
    """Every visible part in camera space: name -> vertices, normals, triangles."""
    out = {}
    for name, m in meshes.items():
        if name == "Gloves":
            b = np.array(frame["bones"]).reshape(-1, 3, 4)
            x = np.einsum("ij,ijkl->ikl", m["weights"], b[m["bones"]])
            v = np.einsum("ikl,il->ik", x[:, :, :3], m["vertex"]) + x[:, :, 3]
            n = np.einsum("ikl,il->ik", x[:, :, :3], m["normal"])
        elif name in frame["parts"]:
            r, p = mat(frame["parts"][name])
            v, n = m["vertex"] @ r.T + p, m["normal"] @ r.T
        else:
            continue
        out[name] = (v, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9), m["index"].reshape(-1, 3), m.get("color"))
    return out


def render(parts, fov, size, zoom=1.0, center=(0, 0), ss=2):
    w, h = size[0] * ss, size[1] * ss
    img = np.zeros((h, w, 3), np.float32) + np.linspace(0.16, 0.07, h)[:, None, None].astype(np.float32)
    depth = np.zeros((h, w), np.float32)
    f = h / 2 / np.tan(np.radians(fov) / 2) * zoom
    for name, (v, n, tris, color) in parts.items():
        z = -v[:, 2]
        safe = np.maximum(z, 1e-4)
        xy = np.column_stack([w / 2 - center[0] * f + v[:, 0] / safe * f, h / 2 + center[1] * f - v[:, 1] / safe * f])
        view = -v / np.linalg.norm(v, axis=1, keepdims=True)
        half = view + KEY
        half /= np.linalg.norm(half, axis=1, keepdims=True)
        light = 0.22 + 0.10 * n[:, 1] + 0.80 * np.clip(n @ KEY, 0, 1) + 0.16 * np.clip(n @ [0.7, 0.1, 0.5], 0, 1)
        base = np.array(TONE.get(name, (0.5, 0.5, 0.5))) if color is None else np.sqrt(np.clip(color[:, :3], 0, 1))
        shade = base * light[:, None] + 0.25 * (np.clip((n * half).sum(1), 0, 1) ** 24)[:, None]
        # negative area faces the camera with y down
        fill(xy.astype(np.float64), z.astype(np.float64), shade.astype(np.float64), tris.astype(np.int64), img, depth)
    a = np.clip(img, 0, 1).reshape(size[1], ss, size[0], ss, 3).mean((1, 3))
    return Image.fromarray((a * 255).astype(np.uint8))


def sheet(images, labels, cols):
    w, h = images[0].size
    rows = -(-len(images) // cols)
    out = Image.new("RGB", (cols * w, rows * h))
    d = ImageDraw.Draw(out)
    for i, (im, s) in enumerate(zip(images, labels)):
        out.paste(im, (i % cols * w, i // cols * h))
        d.text((i % cols * w + 6, i // cols * h + 4), s, fill=(255, 210, 120))
    return out


if __name__ == "__main__":
    opt = dict(fov="78", ticks="", every="6", size="640x360", cols="4", zoom="1", center="0,0")
    pos = []
    for a in sys.argv[1:]:
        if a.startswith("--"):
            k, v = a[2:].split("=", 1)
            assert k in opt, k
            opt[k] = v
        else:
            pos.append(a)
    take = json.loads((OUT / "look.json").read_text())[pos[0]]
    meshes = load(OUT / "mesh")
    ticks = [int(v) for v in opt["ticks"].split(",")] if opt["ticks"] else range(0, len(take), int(opt["every"]))
    size = tuple(int(v) for v in opt["size"].split("x"))
    ims = [render(posed(meshes, take[i]), float(opt["fov"]), size, float(opt["zoom"]), tuple(float(v) for v in opt["center"].split(","))) for i in ticks]
    sheet(ims, [f"{pos[0]} {take[i]['t']:.2f}s" for i in ticks], int(opt["cols"])).save(pos[1])
