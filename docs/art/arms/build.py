"""Sculpts and bakes the two boss guns for package.gd.

  blender -b --factory-startup --python-exit-code 1 -P docs/art/arms/build.py -- [brood_launcher] [hive_lance] [--draft]

Writes build/arms/<name>.{json,bin} and <name>_{form,colour,finish}.png.
"""

import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "growths")]
import field as fd  # noqa: E402
import sculpt as sc  # noqa: E402
import brood  # noqa: E402
import lance  # noqa: E402
from tissue import CLEAR, GLOW, METAL, ROUGH, WET, F, V  # noqa: E402

fd.POOL = ThreadPoolExecutor(4)
REPO = HERE.parents[2]
OUT = REPO / "build" / "arms"
UNIT = 0.1      # metres in a decimetre


def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c < 0.0031308, 12.92 * c, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def flatten(me, pos, tri, label):
    """As the growths', which cannot lay down a chart whose sides cancel out."""
    a, b, c = (pos[tri[:, i]].astype(float) for i in range(3))
    cr = np.cross(b - a, c - a)
    label = label.copy()
    for l in np.unique(label):
        m = np.flatnonzero(label == l)
        if np.linalg.norm(cr[m].sum(0)) < 0.05 * np.linalg.norm(cr[m], axis=1).sum():
            facing = cr[m] @ cr[m[np.argmax(np.linalg.norm(cr[m], axis=1))]] > 0
            label[m[facing]] = label.max() + 1
    sc.flatten(me, pos, tri, label)
    data = me.uv_layers.active.data
    uv = np.zeros(len(data) * 2, F)
    data.foreach_get("uv", uv)
    data.foreach_set("uv", np.nan_to_num(uv))


def folded(uv, label):
    """The triangles that lie on another of their own chart."""
    bad = np.zeros(len(uv), bool)
    for l in np.unique(label):
        mine = np.flatnonzero(label == l)
        q = uv[mine] - uv[mine].min((0, 1))
        q = q / F(max(q.max(), 1e-9)) * F(np.clip(8.0 * np.sqrt(len(mine)), 24, 400))
        on = np.zeros(np.ceil(q.max((0, 1))).astype(int) + 1, np.int16)
        for i, (a, b, c) in zip(mine, q):
            lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
            hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
            x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]), indexing="ij")
            det = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
            if abs(det) < 1e-6:
                continue
            u = ((x + 0.5 - a[0]) * (c[1] - a[1]) - (y + 0.5 - a[1]) * (c[0] - a[0])) / det
            w = ((b[0] - a[0]) * (y + 0.5 - a[1]) - (b[1] - a[1]) * (x + 0.5 - a[0])) / det
            m = (u > 0.02) & (w > 0.02) & (u + w < 0.98)
            bad[i] = on[x[m], y[m]].any()
            if not bad[i]:
                on[x[m], y[m]] = 1
    return bad


def reduce(v, t, gun, size):
    """The growths' reduction, with more triangles where the player's eye is near,
    and with no chart so long that it sets the scale of all the others."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("gun")
    me.from_pydata(v.tolist(), [], t.tolist())
    ob = bpy.data.objects.new("gun", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    group = ob.vertex_groups.new(name="care")
    care = np.round(np.clip(gun.care(v), 0, 1) * 20).astype(int)
    for level in np.unique(care):
        group.add(np.flatnonzero(care == level).tolist(), float(level) / 20, "REPLACE")
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = gun.TRIS / len(t)
    mod.use_collapse_triangulate = True
    mod.vertex_group = "care"
    mod.invert_vertex_group = True
    mod.vertex_group_factor = 40.0
    bpy.ops.object.modifier_apply(modifier="d")
    me = ob.data
    pos = np.array([x.co for x in me.vertices], F)
    tri = np.array([list(f.vertices) for f in me.polygons], np.int32)
    label = sc.charts(pos, tri, 110)
    mid = pos[tri].mean(1)
    for l in np.unique(label):
        m = label == l
        z = mid[m, 2]
        n = int(np.ceil(np.ptp(z) / 1.7))
        if n > 1:
            label[m] = label.max() + 1 + np.clip(((z - z.min()) / np.ptp(z) * n).astype(int), 0, n - 1)
    me.uv_layers.new(name="uv")

    def edit(*steps):
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.select_all(action="SELECT")
        for go in steps:
            go()
        bpy.ops.object.mode_set(mode="OBJECT")
    for turn in range(5):
        me = ob.data
        pairs = {}
        for f, tt in enumerate(tri.tolist()):
            for i in range(3):
                pairs.setdefault(tuple(sorted((tt[i], tt[(i + 1) % 3]))), []).append(label[f])
        for e in me.edges:
            e.use_seam = len(set(pairs.get(tuple(sorted(e.vertices)), []))) > 1
        edit(lambda: bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002))
        flatten(ob.data, pos, tri, label)
        flat = np.zeros(len(tri) * 6, F)
        ob.data.uv_layers.active.data.foreach_get("uv", flat)
        bad = folded(flat.reshape(-1, 3, 2), label)
        print(f"{bad.sum()} triangles lie on their own chart", flush=True)
        if turn == 4 or bad.sum() < 4:
            break
        label[bad] += label.max() + 1      # they get a chart of their own
    edit(bpy.ops.uv.average_islands_scale)
    # and more texels where the eye is near
    data = ob.data.uv_layers.active.data
    uv = np.zeros(len(data) * 2, F)
    data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    worth = gun.texels(mid) if hasattr(gun, "texels") else 0.62 + 0.80 * gun.care(mid)
    for l in np.unique(label):
        m = label == l
        c = uv[m].mean((0, 1))
        uv[m] = c + (uv[m] - c) * F(worth[m].mean())
    data.foreach_set("uv", uv.ravel())
    edit(lambda: bpy.ops.uv.pack_islands(rotate=True, rotate_method="ANY", margin_method="FRACTION", margin=5.0 / size, shape_method="CONCAVE"))
    return pos, tri, np.array([x.uv for x in ob.data.uv_layers.active.data], F)


def bake(form, v, n, uv, tris, size):
    """Object-space normal and openness; colour and inner light; roughness, metal,
    clearness and wetness."""
    tri, bary = fd.raster(uv, tris, size)
    used = (tri >= 0).mean()
    tri, bary = fd.spill(tri, bary, uv, tris, size, 4)
    on = tri >= 0
    t, b = tris[tri[on]], bary[on]
    p = np.einsum("ij,ijk->ik", b, v[t]).astype(F)
    m = np.einsum("ij,ijk->ik", b, n[t]).astype(F)
    m /= np.linalg.norm(m, axis=1, keepdims=True) + F(1e-9)
    start, travel = p, np.zeros(len(p), F)
    for _ in range(4):
        travel = np.clip(travel - 0.9 * fd._chunks(lambda q: form(q).d, p), -0.05, 0.05)
        p = start + m * travel[:, None]
    g = fd.gradient(form, p, 0.0035)
    away = np.einsum("ij,ij->i", g, m) < 0.05
    g[away] = m[away]
    open_ = fd.occlusion(form, p, g, 0.32)
    look = fd._chunks(lambda q: form(q).skin(), p)
    out = []
    for a in (np.column_stack([g * 0.5 + 0.5, open_]), np.column_stack([srgb(look[:, :3]), look[:, GLOW]]),
              look[:, [ROUGH, METAL, CLEAR, WET]]):
        im = np.zeros((size, size, 4), F)
        im[on] = np.clip(a, 0, 1)
        out.append(fd.fill(im, on))
    return out, used


def half(im):
    """A quarter of the texels: colour and finish are softer than the relief."""
    s = im.shape[0] // 2
    return im.reshape(s, 2, s, 2, 4).mean((1, 3))


def build(gun, draft):
    began = time.time()
    form = gun.form
    h = gun.CELL * (1.6 if draft else 1.0)
    v, t = fd.coarse(fd.surface)(form, gun.LO, gun.HI, h)
    parts = [(v, t)]
    if hasattr(gun, "EGG"):
        v2, t2 = fd.coarse(fd.surface)(form, tuple(gun.EGG - 0.4), tuple(gun.EGG + 0.4), h)
        parts.append((v2, t2))
    t = np.concatenate([sc.outside(a, b) + o for (a, b), o in zip(parts, (0, len(v)))])
    v = np.concatenate([a for a, _ in parts])
    print(f"{gun.NAME}: {len(t)} sculpted triangles, {time.time() - began:.0f} s", flush=True)
    size = gun.SIZE // (2 if draft else 1)
    pos, tri, uv = reduce(v, t, gun, size)
    print(f"reduced to {len(tri)}, {time.time() - began:.0f} s", flush=True)
    pos = fd.coarse(fd.snap)(form, pos, 0.012)
    n = fd.coarse(fd.gradient)(form, pos, 0.010)
    order, uv2, tri2 = sc.weld(pos, tri, uv)
    maps, used = bake(form, pos[order], n[order], uv2, tri2, size)
    sc.png(OUT / f"{gun.NAME}_form.png", maps[0])
    sc.png(OUT / f"{gun.NAME}_colour.png", half(maps[1]))
    sc.png(OUT / f"{gun.NAME}_finish.png", half(maps[2]))
    p, nn = pos[order], n[order]
    move = gun.moves(p)
    heart = np.zeros((len(p), 4), F)
    if hasattr(gun, "EGG"):
        # four of the one egg, which take turns along the groove
        mine = p[:, 0] > 2.0
        flat = pos[:, 0] > 2.0
        q, f = [p[~mine]], [~mine[tri2[:, 0]]]
        body = np.cumsum(~mine) - 1
        eggs = np.cumsum(mine) - 1
        nb, ne = int((~mine).sum()), int(mine.sum())
        fb, fe = np.cumsum(~flat) - 1, np.cumsum(flat) - 1
        mb, me = int((~flat).sum()), int(flat.sum())
        tb, te = tri2[f[0]], tri2[~f[0]]
        wb, we = tri[f[0]], tri[~f[0]]
        egg = p[mine] - gun.EGG
        P, N, U, M, H = [p[~mine]], [nn[~mine]], [uv2[~mine]], [move[~mine]], [heart[~mine]]
        T, W, X = [body[tb]], [fb[wb]], [pos[~flat]]
        for i in range(4):
            P.append(egg * F(gun.SLOTS[i][3]) + V(*gun.SLOTS[i][:3]))      # as the shader puts it at rest
            N.append(nn[mine])
            U.append(uv2[mine])
            M.append(np.column_stack([egg, np.zeros(ne, F)]))
            H.append(np.broadcast_to(V(0.0, 0.0, 0.0, i + 1.0), (ne, 4)))
            T.append(eggs[te] + nb + i * ne)
            W.append(fe[we] + mb + i * me)
            X.append(pos[flat] - gun.EGG + V(0, 3.0, 9.0 * i))
        p, nn, uv2, move, heart = (np.concatenate(a) for a in (P, N, U, M, H))
        tri2, tri, pos = np.concatenate(T), np.concatenate(W), np.concatenate(X)
    move[:, :3] *= UNIT
    levels = fd.coarsen(pos, tri, tri2, [(len(tri) // 3, 0.03), (len(tri) // 9, 0.09)])
    data = dict(vertex=p * UNIT, normal=nn, uv=uv2, stir=move, heart=heart, index=tri2)
    sc.OUT = OUT
    sc.save(gun.NAME, data, [(l, e * UNIT) for l, e in levels])
    index = json.loads((OUT / f"{gun.NAME}.json").read_text())
    for key in ("hearts", "slots"):
        if hasattr(gun, key.upper()):
            index[key] = [[c * (UNIT if i < 3 or key == "hearts" else 1.0) for i, c in enumerate(row)] for row in getattr(gun, key.upper())]
    (OUT / f"{gun.NAME}.json").write_text(json.dumps(index))
    print(f"SCULPTED {gun.NAME}: {len(tri2)} triangles, {len(p)} vertices, {used:.0%} of a {size} atlas, far "
          + " ".join(f"{len(l)}@{e * UNIT:.4f}" for l, e in levels) + f", {time.time() - began:.0f} s", flush=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    OUT.mkdir(parents=True, exist_ok=True)
    (REPO / "build" / ".gdignore").touch()
    for gun in (brood, lance):
        if gun.NAME in args or all(a.startswith("--") for a in args):
            build(gun, "--draft" in args)
