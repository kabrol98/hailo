"""Original heavy powered-armour gauntlet, faceted wrist cuff and broad layered
forearm vambrace for Verdant Hold, built in Blender bmesh (left-hand space).

Imported by bake.py. Every face carries:
  - "finish" (int): material finish id (matte-satin olive plates, dark satin
    gunmetal frame/bridges, steel fasteners, dark matte ribbed techsuit core,
    one recessed HUD-cyan shield-capacitor light on the forearm + micro slit on
    the dorsal hand)
  - "bone" (int): local bone index into bake.py's bone table so every hard
    plate moves 100% rigidly with its bone (hand, fore, or individual phalanx)
    and never stretches like cloth or rubber.

Axes (left hand rest space, metres):
  +X radial / thumb side (faces the camera when elbow sits out to the left!),
  -X ulnar / pinky side,
  +Y toward knuckles, -Y down the forearm toward elbow / upper arm,
  +Z dorsal (back of hand & top-outer forearm), -Z palmar (weapon side).
"""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import anatomy as A

# Material finishes (shared with bake.py's ARMOUR_FINISH table)
OLIVE_MAIN, OLIVE_DARK, GUNMETAL, STEEL_BOLT, TECHSUIT, GRIP_PAD, CYAN_LIGHT = range(7)

LOCAL_BONES = ["hand", "fore"] + [f"{d}{j + 1}" for d in A.DIGITS for j in range(3)]
BONE_ID = {n: i for i, n in enumerate(LOCAL_BONES)}


class ArmourKit:
    """Collects bevelled hard-surface plates with per-face finish & bone tags."""

    def __init__(self, name="Armour"):
        self.name = name
        self.bm = bmesh.new()
        self.finish_layer = self.bm.faces.layers.int.new("finish")
        self.bone_layer = self.bm.faces.layers.int.new("bone")

    def add(self, bm, finish, bone_name, bevel_w=0.0, bevel_seg=1, bevel_ang=26.0):
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel_w > 0.0:
            edges = [e for e in bm.edges if len(e.link_faces) == 2
                     and e.calc_face_angle(0) > math.radians(bevel_ang)]
            if edges:
                bmesh.ops.bevel(bm, geom=edges, offset=bevel_w, segments=bevel_seg,
                                profile=0.5, affect="EDGES", clamp_overlap=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        fl = bm.faces.layers.int.get("finish") or bm.faces.layers.int.new("finish")
        bl = bm.faces.layers.int.get("bone") or bm.faces.layers.int.new("bone")
        bid = BONE_ID[bone_name] + 1
        fid = finish + 1
        for f in bm.faces:
            if f[fl] == 0:
                f[fl] = fid
            if f[bl] == 0:
                f[bl] = bid
        me = bpy.data.meshes.new("tmp_armour")
        bm.to_mesh(me)
        bm.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def done(self):
        for f in self.bm.faces:
            f[self.finish_layer] -= 1
            f[self.bone_layer] -= 1
            f.smooth = True
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.collection.objects.link(ob)
        return ob


# ---------------------------------------------------------------- primitives

def loft_shell(outer_rings, inner_rings, closed_u=False):
    """Builds a solid manifold thick shell between matching outer and inner
    (M x N x 3) vertex grids. If closed_u=True, wraps around the ring."""
    outer = np.asarray(outer_rings, float)
    inner = np.asarray(inner_rings, float)
    m, n = outer.shape[:2]
    bm = bmesh.new()
    ov = [[bm.verts.new(tuple(outer[i, j])) for j in range(n)] for i in range(m)]
    iv = [[bm.verts.new(tuple(inner[i, j])) for j in range(n)] for i in range(m)]
    j_end = n if closed_u else n - 1
    for i in range(m - 1):
        for j in range(j_end):
            jn = (j + 1) % n
            bm.faces.new((ov[i][j], ov[i][jn], ov[i + 1][jn], ov[i + 1][j]))
            bm.faces.new((iv[i][j], iv[i + 1][j], iv[i + 1][jn], iv[i][jn]))
    for j in range(j_end):
        jn = (j + 1) % n
        bm.faces.new((ov[0][j], iv[0][j], iv[0][jn], ov[0][jn]))
        bm.faces.new((ov[m - 1][j], ov[m - 1][jn], iv[m - 1][jn], iv[m - 1][j]))
    if not closed_u:
        for i in range(m - 1):
            bm.faces.new((ov[i][0], ov[i + 1][0], iv[i + 1][0], iv[i][0]))
            bm.faces.new((ov[i][n - 1], iv[i][n - 1], iv[i + 1][n - 1], ov[i + 1][n - 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def loft_tube(rings, cap_start=True, cap_end=True):
    """Builds a solid closed faceted tube from a list of rings (M x N x 3)."""
    pts = np.asarray(rings, float)
    m, n = pts.shape[:2]
    bm = bmesh.new()
    vs = [[bm.verts.new(tuple(pts[i, j])) for j in range(n)] for i in range(m)]
    for i in range(m - 1):
        for j in range(n):
            jn = (j + 1) % n
            bm.faces.new((vs[i][j], vs[i][jn], vs[i + 1][jn], vs[i + 1][j]))
    if cap_start:
        bm.faces.new(vs[0][::-1])
    if cap_end:
        bm.faces.new(vs[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def box_at(center, size, rot_mat=None):
    """Creates an oriented box of `size=(sx, sy, sz)` centered at `center`."""
    bm = bmesh.new()
    m = Matrix.Translation(center)
    if rot_mat is not None:
        r4 = Matrix.Identity(4)
        for i in range(3):
            for j in range(3):
                r4[i][j] = float(rot_mat[i, j])
        m = m @ r4
    m = m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def hex_bolt(center, normal, r=0.0032, h=0.0024):
    """Creates a hexagonal armour fastener pin aligned along `normal`."""
    bm = bmesh.new()
    n = Vector(normal).normalized()
    up = Vector((0, 1, 0)) if abs(n.y) < 0.9 else Vector((1, 0, 0))
    x = up.cross(n).normalized()
    y = n.cross(x).normalized()
    rot = Matrix(((x.x, y.x, n.x, center[0]),
                  (x.y, y.y, n.y, center[1]),
                  (x.z, y.z, n.z, center[2]),
                  (0, 0, 0, 1)))
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6,
                          radius1=r, radius2=r * 0.85, depth=h, matrix=rot)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


# ---------------------------------------------------------------- hand plates

def hand_dorsal_z(x, y):
    """Smooth dorsal surface of the back of the left hand (matches sculpt.py)."""
    crown = 0.0210 - 0.0042 * np.clip((y - 0.010) / 0.075, 0.0, 1.0)
    arch = -0.0090 * ((x - 0.004) / 0.045) ** 2
    return crown + arch


def build_hand_plates(kit):
    """Heavy, substantial powered-armour hand carapace proportional to the
    vambrace: bold dorsal shell, radial/ulnar side armour guards, wide angular
    knuckle bridge, recessed bolts and a micro cyan status slit."""
    # 1. Dark gunmetal sub-frame wrapping the back of the hand + wrist bridge lip
    ys_sub = [-0.014, 0.004, 0.024, 0.054, 0.080]
    widths_sub = [(-0.038, 0.036), (-0.042, 0.040), (-0.046, 0.043), (-0.047, 0.044), (-0.045, 0.043)]
    u_fracs = [0.0, 0.18, 0.50, 0.82, 1.0]
    outer, inner = [], []
    for k, y in enumerate(ys_sub):
        x0, x1 = widths_sub[k]
        o_row, i_row = [], []
        for uf in u_fracs:
            x = x0 + (x1 - x0) * uf
            z0 = hand_dorsal_z(x, max(y, 0.004))
            edge_drop = 0.0044 if uf in (0.0, 1.0) else 0.0
            wrist_lip = 0.0020 if k == 0 else 0.0
            o_row.append((x, y, z0 + 0.0048 - edge_drop + wrist_lip))
            i_row.append((x * 0.88, y, z0 - 0.0055 - edge_drop * 0.4))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), GUNMETAL, "hand", bevel_w=0.0014, bevel_seg=1)

    # 2. Main broad faceted olive-drab dorsal carapace (bold thickness & sharp bevels)
    ys_main = [-0.002, 0.022, 0.054, 0.075]
    x_spans = [(-0.034, 0.032), (-0.042, 0.040), (-0.044, 0.041), (-0.041, 0.039)]
    u_prof = [0.0, 0.22, 0.36, 0.64, 0.78, 1.0]
    z_lift = [0.0028, 0.0088, 0.0110, 0.0110, 0.0088, 0.0028]
    y_taper = [0.78, 1.00, 1.05, 0.88]
    outer, inner = [], []
    for k, y in enumerate(ys_main):
        x0, x1 = x_spans[k]
        o_row, i_row = [], []
        for uf, zl in zip(u_prof, z_lift):
            x = x0 + (x1 - x0) * uf
            y_loc = y + (0.0055 if (k == 0 and 0.35 < uf < 0.65) else 0.0)
            z0 = hand_dorsal_z(x, max(y_loc, 0.004))
            o_row.append((x, y_loc, z0 + zl * y_taper[k]))
            i_row.append((x * 0.92, y_loc, z0 - 0.0015))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_MAIN, "hand", bevel_w=0.0016, bevel_seg=1)

    # 3. Stepped dark-olive forward bridge plate leading into the knuckle bar
    ys_fwd = [0.048, 0.064, 0.078]
    x_fwd = [(-0.026, 0.027), (-0.031, 0.032), (-0.034, 0.034)]
    u_f = [0.0, 0.24, 0.76, 1.0]
    z_f = [0.0082, 0.0126, 0.0126, 0.0082]
    outer, inner = [], []
    for k, y in enumerate(ys_fwd):
        x0, x1 = x_fwd[k]
        o_row, i_row = [], []
        for uf, zl in zip(u_f, z_f):
            x = x0 + (x1 - x0) * uf
            z0 = hand_dorsal_z(x, y)
            o_row.append((x, y, z0 + zl * (0.86 if k == 2 else 1.0)))
            i_row.append((x * 0.94, y, z0 + 0.003))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_DARK, "hand", bevel_w=0.0014, bevel_seg=1)

    # 4a. Ulnar (outer pinky-side) armoured blade guard wrapping the side of the hand
    ys_uln = [0.006, 0.042, 0.076]
    outer, inner = [], []
    for k, y in enumerate(ys_uln):
        rx = -0.045 - 0.004 * (k == 1)
        z0 = hand_dorsal_z(rx, y)
        o_row = [(rx + 0.006, y, z0 + 0.005), (rx - 0.004, y, z0 - 0.002),
                 (rx - 0.005, y, z0 - 0.012), (rx + 0.002, y, z0 - 0.017)]
        i_row = [(rx + 0.011, y, z0 - 0.001), (rx + 0.004, y, z0 - 0.004),
                 (rx + 0.004, y, z0 - 0.012), (rx + 0.009, y, z0 - 0.014)]
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_DARK, "hand", bevel_w=0.0012, bevel_seg=1)

    # 4b. Radial (thumb-side / camera-facing!) armoured carpal guard
    # Bridges visually between the hand carapace, thumb1 and the angled wrist cuff
    ys_rad = [-0.014, 0.010, 0.036, 0.062]
    outer, inner = [], []
    for k, y in enumerate(ys_rad):
        rx = 0.040 + 0.004 * (k in (1, 2))
        z0 = hand_dorsal_z(rx, max(y, 0.004))
        # Stay above the thumb web on k=3 so thumb mobility is clean
        drop = 0.009 if k == 3 else 0.016
        o_row = [(rx - 0.007, y, z0 + 0.006), (rx + 0.004, y, z0 + 0.001),
                 (rx + 0.005, y, z0 - drop * 0.65), (rx - 0.001, y, z0 - drop)]
        i_row = [(rx - 0.012, y, z0 - 0.001), (rx - 0.004, y, z0 - 0.003),
                 (rx - 0.003, y, z0 - drop * 0.65), (rx - 0.008, y, z0 - drop * 0.85)]
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_MAIN, "hand", bevel_w=0.0013, bevel_seg=1)

    # 5. Recessed hex fasteners on the dorsal carapace
    for sx in (-0.024, 0.022):
        fy = 0.022
        fz = hand_dorsal_z(sx, fy) + 0.0090
        kit.add(hex_bolt((sx, fy, fz), (sx * 6.0, -0.15, 1.0), r=0.0028, h=0.0024),
                STEEL_BOLT, "hand", bevel_w=0.0004, bevel_seg=1)

    # 6. Heavy Knuckle Impact Bridge across all four MCP knuckles
    knuckles = [np.array(A.FINGERS[d]["at"]) for d in ("pinky", "ring", "middle", "index")]
    outer, inner = [], []
    for k_pt in knuckles:
        x, y, z = k_pt
        o_row = [(x, y - 0.012, z + 0.0140), (x, y - 0.005, z + 0.0205),
                 (x, y + 0.005, z + 0.0200), (x, y + 0.011, z + 0.0135)]
        i_row = [(x, y - 0.012, z + 0.0050), (x, y - 0.005, z + 0.0085),
                 (x, y + 0.005, z + 0.0085), (x, y + 0.011, z + 0.0050)]
        outer.append(o_row)
        inner.append(i_row)
    outer.insert(0, [(p[0] - 0.010, p[1] - 0.003, p[2] - 0.004) for p in outer[0]])
    inner.insert(0, [(p[0] - 0.007, p[1] - 0.003, p[2] - 0.003) for p in inner[0]])
    outer.append([(p[0] + 0.010, p[1] - 0.002, p[2] - 0.003) for p in outer[-1]])
    inner.append([(p[0] + 0.007, p[1] - 0.002, p[2] - 0.002) for p in inner[-1]])
    kit.add(loft_shell(outer, inner), GUNMETAL, "hand", bevel_w=0.0014, bevel_seg=1)

    # Individual bold faceted knuckle crests over each MCP joint
    for idx, d in enumerate(("pinky", "ring", "middle", "index")):
        at = np.array(A.FINGERS[d]["at"])
        r_kn = A.FINGERS[d]["r"][0]
        w = r_kn * 1.62
        l = 0.0180
        h = 0.0108
        center = at + np.array([0.0, 0.0008, r_kn + 0.0068])
        splay = A.rot(A.Z, math.radians(-A.FINGERS[d]["splay"])) @ A.rot(A.X, math.radians(-12.0))
        kit.add(box_at(center, (w, l, h), splay),
                OLIVE_MAIN if idx in (1, 2) else OLIVE_DARK, "hand", bevel_w=0.0022, bevel_seg=1)


# ---------------------------------------------------------------- fingers

def build_finger_plates(kit):
    """Chunky rigid bevelled dorsal carapace shells on every phalanx."""
    angles_deg = [-80.0, -44.0, 0.0, 44.0, 80.0]
    for name in A.DIGITS:
        joints, _ = A.chain(name, A.REST[name])
        radii = A.spec(name)["r"]
        lens = A.spec(name)["len"]
        is_thumb = name == "thumb"
        for j, (m, o) in enumerate(joints):
            bone_name = f"{name}{j + 1}"
            n = lens[j]
            r0, r1 = radii[j], radii[j + 1]
            if is_thumb:
                t_bounds = ((0.14, 0.85), (0.14, 0.85), (0.16, 0.82))[j]
                thick = (0.0028, 0.0034, 0.0020)[j]
                fin = (OLIVE_MAIN, OLIVE_DARK, GUNMETAL)[j]
            else:
                t_bounds = ((0.15, 0.85), (0.14, 0.84), (0.17, 0.83))[j]
                thick = (0.0038, 0.0031, 0.0024)[j]
                fin = (OLIVE_MAIN, OLIVE_DARK, GUNMETAL)[j]
            ts = [t_bounds[0],
                  t_bounds[0] + (t_bounds[1] - t_bounds[0]) * 0.22,
                  t_bounds[0] + (t_bounds[1] - t_bounds[0]) * 0.78,
                  t_bounds[1]]
            end_scale = [0.64, 1.0, 1.0, 0.66]
            outer, inner = [], []
            for t, es in zip(ts, end_scale):
                rr = r0 * (1.0 - t) + r1 * t
                y = t * n
                o_row, i_row = [], []
                for ad in angles_deg:
                    rad = math.radians(ad)
                    crown = 0.60 + 0.40 * math.cos(rad)
                    ro = rr + thick * crown * es
                    ri = rr - 0.0014
                    ox, oz = math.sin(rad) * ro * 1.08, math.cos(rad) * ro
                    ix, iz = math.sin(rad) * ri * 1.03, math.cos(rad) * ri
                    o_row.append(o + m @ np.array([ox, y, oz]))
                    i_row.append(o + m @ np.array([ix, y, iz]))
                outer.append(o_row)
                inner.append(i_row)
            kit.add(loft_shell(outer, inner), fin, bone_name, bevel_w=0.0009, bevel_seg=1)

            if j == 0 and not is_thumb:
                tc = 0.5 * (t_bounds[0] + t_bounds[1])
                rc = 0.5 * (r0 + r1)
                center = o + m @ np.array([0.0, tc * n, rc + thick * 0.90])
                w_rib = rc * 0.78
                l_rib = n * (t_bounds[1] - t_bounds[0]) * 0.70
                kit.add(box_at(center, (w_rib, l_rib, 0.0022), m),
                        GUNMETAL, bone_name, bevel_w=0.0006, bevel_seg=1)


# ---------------------------------------------------------------- forearm vambrace

def _facet_point(ad, rx_p, rx_n, rz_p, rz_n, xo, zo, sq_amt=0.07):
    """Maps angle `ad` (0=+Z dorsal, +90=+X radial, -90=-X ulnar, 180=-Z palmar)
    to an angular octagonal/chamfered cross-section point (NOT a circle!)."""
    rad = math.radians(ad)
    sx, cz = math.sin(rad), math.cos(rad)
    rx = rx_p if sx >= 0.0 else rx_n
    rz = rz_p if cz >= 0.0 else rz_n
    # Push out on 45-deg corners for crisp angular planar facets
    sq = 1.0 + sq_amt * abs(math.sin(2.0 * rad))
    return xo + sx * rx * sq, zo + cz * rz * sq


def _arc_plate(kit, spec_rows, angles, thick, finish, bone="fore",
               bevel_w=0.0018, bevel_seg=1, y_angle_fn=None, boost_fn=None):
    """Builds a thick faceted armour plate covering `angles` along the forearm.
    `spec_rows`: list of (y, rx_p, rx_n, rz_p, rz_n, xo, zo, thick_scale).
    `y_angle_fn(ad, i, m)`: optional angled leading/trailing edge shift in Y.
    `boost_fn(ad)`: optional extra outward thickness profile (e.g. spine ridge)."""
    outer, inner = [], []
    m = len(spec_rows)
    for idx, (y, rxp, rxn, rzp, rzn, xo, zo, ts) in enumerate(spec_rows):
        o_row, i_row = [], []
        for ad in angles:
            b = boost_fn(ad) if boost_fn is not None else 0.0
            t_loc = thick * ts + b * ts
            dy = y_angle_fn(ad, idx, m) if y_angle_fn is not None else 0.0
            ix, iz = _facet_point(ad, rxp, rxn, rzp, rzn, xo, zo)
            ox, oz = _facet_point(ad, rxp + t_loc, rxn + t_loc, rzp + t_loc, rzn + t_loc, xo, zo)
            o_row.append((ox, y + dy, oz))
            i_row.append((ix, y + dy, iz))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner, closed_u=False), finish, bone,
            bevel_w=bevel_w, bevel_seg=bevel_seg)


def build_forearm(kit):
    """Non-cylindrical, multi-layered powered-armour vambrace designed around
    the real anatomical shoulder/elbow camera angle:
      - Recessed matte corrugated techsuit under-core (visible in plate gaps!)
      - Crisp angular wrist cuff (NO round ball!) proportional to the hand
      - Hero camera-facing radial flank (+56..+152 deg): layered olive-drab
        plates, stepped bevels, locking gunmetal bridge, ONE recessed cyan light
      - Stepped dorsal spine carapace (-52..+46 deg) forming a sharp silhouette
      - Matching ulnar flank & faceted palmar under-keel
      - Angular elbow cop & closed upper-arm cuff to y = -0.76 m (no cut end)."""

    def bow(y):
        v = np.clip((-y - 0.04) / 0.70, 0.0, 1.0)
        return 0.006 * math.sin(math.pi * v), 0.008 * math.sin(math.pi * v)

    # 1. Recessed matte dark techsuit under-core with transverse ribbing
    # Narrower than the outer armour shells so every gap reveals dark techsuit!
    core_angs = [-165, -135, -105, -75, -45, -15, 15, 45, 75, 105, 135, 165]
    core_ys = np.linspace(-0.018, -0.76, 44)
    core_rings = []
    for y in core_ys:
        v = np.clip((-y - 0.018) / 0.742, 0.0, 1.0)
        rx = np.interp(v, [0.0, 0.08, 0.25, 0.55, 0.75, 1.0],
                          [0.036, 0.039, 0.044, 0.050, 0.055, 0.059])
        rz = np.interp(v, [0.0, 0.08, 0.25, 0.55, 0.75, 1.0],
                          [0.029, 0.033, 0.038, 0.045, 0.050, 0.054])
        # Deep ribbed bellows at wrist (-0.018..-0.056), subtle structural ribs
        # along forearm seam zones, and deep bellows at elbow flex (-0.49..-0.58)
        if y > -0.056:
            rib = 0.0022 * math.sin(y * 2 * math.pi / 0.0085)
        elif -0.585 < y < -0.490:
            rib = 0.0030 * math.sin(y * 2 * math.pi / 0.013)
        else:
            rib = 0.0014 * math.sin(y * 2 * math.pi / 0.016)
        xo, zo = bow(y)
        ring = [_facet_point(ad, rx + rib, rx + rib, rz + rib, rz + rib, xo, zo, 0.03) for ad in core_angs]
        core_rings.append([(p[0], y, p[1]) for p in ring])
    kit.add(loft_tube(core_rings, cap_start=True, cap_end=True), TECHSUIT, "fore")

    # 2. Sleek, Angular Flared Wrist Cuff (y = -0.036 to -0.100) — NO round ball!
    # Built as three distinct crisp faceted cuff plates separated by dark gaps,
    # flaring cleanly from tight over the wrist seal into the forearm silhouette.
    def cuff_y_shift(ad, i, m):
        # Project forward slightly along +Z dorsal & +X radial, scalloped back on -Z palm
        cz = math.cos(math.radians(ad))
        if i == 0:
            return -0.014 * max(0.0, -cz) + 0.006 * max(0.0, cz)
        return -0.005 * max(0.0, -cz)

    cuff_rows = [
        (-0.038, 0.039, 0.039, 0.035, 0.032, *bow(-0.038), 0.70),
        (-0.054, 0.043, 0.043, 0.039, 0.035, *bow(-0.054), 1.00),
        (-0.086, 0.047, 0.047, 0.043, 0.038, *bow(-0.086), 1.00),
        (-0.100, 0.046, 0.046, 0.042, 0.037, *bow(-0.100), 0.72),
    ]
    # Dorsal cuff plate (OLIVE_DARK)
    _arc_plate(kit, cuff_rows, [-48, -22, 0, 22, 48], thick=0.0062, finish=OLIVE_DARK,
               bevel_w=0.0015, y_angle_fn=cuff_y_shift)
    # Camera-facing radial cuff cheek plate (OLIVE_MAIN with sharp angular chamfer!)
    _arc_plate(kit, cuff_rows, [60, 84, 112, 144], thick=0.0068, finish=OLIVE_MAIN,
               bevel_w=0.0016, y_angle_fn=cuff_y_shift)
    # Ulnar cuff cheek plate (OLIVE_MAIN)
    _arc_plate(kit, cuff_rows, [-144, -112, -84, -60], thick=0.0068, finish=OLIVE_MAIN,
               bevel_w=0.0016, y_angle_fn=cuff_y_shift)
    # Palmar wrist cuff trim (GUNMETAL, recessed & scalloped for wrist bend clearance)
    _arc_plate(kit, cuff_rows, [156, 180, 204], thick=0.0046, finish=GUNMETAL,
               bevel_w=0.0012, y_angle_fn=cuff_y_shift)

    # 3. HERO CAMERA-FACING RADIAL FLANK ARMOUR (+58..+150 deg, y = -0.095..-0.435)
    # Multi-layered, non-cylindrical olive-drab plating with stepped silhouette,
    # clear dark techsuit gaps on top (+48..+58) and bottom (+150..+160), and
    # crisp planar bevels!
    def radial_nose(ad, i, m):
        # Forward-swept chevron leading edge at wrist, angled taper at elbow
        t = abs(ad - 102.0) / 48.0
        if i == 0:
            return 0.014 * (1.0 - t)
        if i == m - 1:
            return -0.012 * (1.0 - t)
        return 0.0

    rad_base = [
        (-0.096, 0.046, 0.046, 0.041, 0.038, *bow(-0.096), 0.72),
        (-0.120, 0.050, 0.050, 0.045, 0.041, *bow(-0.120), 1.00),
        (-0.225, 0.054, 0.054, 0.049, 0.045, *bow(-0.225), 1.08),
        (-0.345, 0.057, 0.057, 0.052, 0.048, *bow(-0.345), 1.06),
        (-0.415, 0.055, 0.055, 0.050, 0.047, *bow(-0.415), 0.90),
        (-0.436, 0.051, 0.051, 0.046, 0.044, *bow(-0.436), 0.65),
    ]
    # Base flank carrier (OLIVE_DARK)
    _arc_plate(kit, rad_base, [58, 76, 102, 128, 150], thick=0.0080, finish=OLIVE_DARK,
               bevel_w=0.0018, y_angle_fn=radial_nose)

    # Stepped OUTER FLOATING HERO PLATE (OLIVE_MAIN) over the radial flank —
    # Split into TWO interlocking plates (forward & rear) separated by a crisp
    # diagonal mechanical seam + gunmetal locking clamp so it NEVER reads as a tube!
    rad_fwd = [
        (-0.104, 0.053, 0.053, 0.048, 0.044, *bow(-0.104), 0.65),
        (-0.126, 0.057, 0.057, 0.051, 0.047, *bow(-0.126), 1.05),
        (-0.225, 0.060, 0.060, 0.054, 0.050, *bow(-0.225), 1.12),
        (-0.246, 0.057, 0.057, 0.051, 0.047, *bow(-0.246), 0.65),
    ]
    _arc_plate(kit, rad_fwd, [66, 84, 104, 126, 142], thick=0.0068, finish=OLIVE_MAIN,
               bevel_w=0.0018, y_angle_fn=radial_nose,
               boost_fn=lambda ad: 0.0028 * math.exp(-((ad - 104.0) / 22.0) ** 2))

    rad_rear = [
        (-0.272, 0.058, 0.058, 0.053, 0.049, *bow(-0.272), 0.68),
        (-0.296, 0.062, 0.062, 0.056, 0.052, *bow(-0.296), 1.15),
        (-0.382, 0.063, 0.063, 0.057, 0.053, *bow(-0.382), 1.12),
        (-0.410, 0.058, 0.058, 0.052, 0.049, *bow(-0.410), 0.62),
    ]
    _arc_plate(kit, rad_rear, [64, 84, 104, 126, 144], thick=0.0074, finish=OLIVE_MAIN,
               bevel_w=0.0020,
               boost_fn=lambda ad: 0.0032 * math.exp(-((ad - 104.0) / 24.0) ** 2))

    # Heavy matte-gunmetal structural clamp bridge in the seam between forward & rear plates
    clamp_rows = [
        (-0.244, 0.053, 0.053, 0.048, 0.045, *bow(-0.244), 0.85),
        (-0.254, 0.056, 0.056, 0.051, 0.047, *bow(-0.254), 1.10),
        (-0.268, 0.056, 0.056, 0.051, 0.047, *bow(-0.268), 1.10),
        (-0.278, 0.053, 0.053, 0.048, 0.045, *bow(-0.278), 0.85),
    ]
    _arc_plate(kit, clamp_rows, [46, 74, 104, 134, 160], thick=0.0095, finish=GUNMETAL, bevel_w=0.0015)

    # Recessed steel hex bolts anchoring the radial plates
    for by, ang in ((-0.138, 128.0), (-0.214, 128.0), (-0.312, 82.0), (-0.312, 126.0), (-0.368, 104.0)):
        xo, zo = bow(by)
        bx, bz = _facet_point(ang, 0.064, 0.064, 0.059, 0.056, xo, zo)
        nrm = A.unit([bx - xo, 0.0, bz - zo])
        kit.add(hex_bolt((bx, by, bz), nrm, r=0.0032, h=0.0024),
                STEEL_BOLT, "fore", bevel_w=0.0004, bevel_seg=1)

    # ONE crisp recessed HUD-cyan shield-capacitor light on the camera-facing radial flank!
    # Mounted cleanly on the upper-radial bevel (+110 deg) in a chamfered gunmetal bezel.
    cy = -0.172
    xo, zo = bow(cy)
    ang_c = 110.0
    cx, cz = _facet_point(ang_c, 0.0648, 0.0648, 0.0590, 0.0560, xo, zo)
    nrm = A.unit([cx - xo, 0.0, cz - zo])
    rot = A.frame((0.0, 1.0, 0.0), nrm)
    # Recessed dark gunmetal housing bezel
    kit.add(box_at((cx, cy, cz), (0.0170, 0.0620, 0.0072), rot),
            GUNMETAL, "fore", bevel_w=0.0015, bevel_seg=1)
    # Recessed matte dark inner channel
    kit.add(box_at(np.array([cx, cy, cz]) + nrm * 0.0024, (0.0096, 0.0500, 0.0032), rot),
            TECHSUIT, "fore", bevel_w=0.0004, bevel_seg=1)
    # Single crisp recessed HUD-cyan emitter bar (matching HUD.C_SHIELD)
    kit.add(box_at(np.array([cx, cy, cz]) + nrm * 0.0034, (0.0044, 0.0410, 0.0018), rot),
            CYAN_LIGHT, "fore", bevel_w=0.0003, bevel_seg=1)

    # 4. DORSAL SPINE CARAPACE (-48..+46 deg, y = -0.092..-0.438)
    # Forms the bold, stepped top-left silhouette edge! Separated from the radial
    # flank by a clear 12-deg dark undersuit gap (+46..+58 deg).
    dors_base = [
        (-0.092, 0.047, 0.047, 0.043, 0.040, *bow(-0.092), 0.72),
        (-0.116, 0.051, 0.051, 0.047, 0.042, *bow(-0.116), 1.02),
        (-0.220, 0.055, 0.055, 0.052, 0.045, *bow(-0.220), 1.12),
        (-0.350, 0.058, 0.058, 0.055, 0.048, *bow(-0.350), 1.10),
        (-0.418, 0.056, 0.056, 0.052, 0.047, *bow(-0.418), 0.92),
        (-0.440, 0.052, 0.052, 0.048, 0.045, *bow(-0.440), 0.65),
    ]
    _arc_plate(kit, dors_base, [-48, -24, -8, 8, 24, 46], thick=0.0095, finish=OLIVE_MAIN,
               bevel_w=0.0020,
               boost_fn=lambda ad: 0.0038 * math.cos(math.radians(ad)) ** 3)

    # Stepped angular dorsal crest plate (OLIVE_DARK) breaking up the upper outline
    dors_crest = [
        (-0.135, 0.055, 0.055, 0.054, 0.046, *bow(-0.135), 0.55),
        (-0.162, 0.058, 0.058, 0.059, 0.048, *bow(-0.162), 1.05),
        (-0.320, 0.061, 0.061, 0.062, 0.050, *bow(-0.320), 1.10),
        (-0.378, 0.059, 0.059, 0.060, 0.049, *bow(-0.378), 0.95),
        (-0.402, 0.055, 0.055, 0.055, 0.047, *bow(-0.402), 0.52),
    ]
    _arc_plate(kit, dors_crest, [-30, -12, 12, 30], thick=0.0068, finish=OLIVE_DARK,
               bevel_w=0.0018,
               boost_fn=lambda ad: 0.0024 * math.cos(math.radians(ad)) ** 2)

    # 5. ULNAR FLANK SHIELD (-150..-58 deg) — mirrors the layered plate work
    _arc_plate(kit, rad_base, [-150, -128, -102, -76, -58], thick=0.0080, finish=OLIVE_DARK,
               bevel_w=0.0018)
    _arc_plate(kit, rad_fwd, [-142, -124, -102, -82, -66], thick=0.0066, finish=OLIVE_MAIN,
               bevel_w=0.0018)
    _arc_plate(kit, rad_rear, [-144, -124, -102, -82, -64], thick=0.0072, finish=OLIVE_MAIN,
               bevel_w=0.0018)
    _arc_plate(kit, clamp_rows, [-160, -134, -104, -74, -46], thick=0.0092, finish=GUNMETAL,
               bevel_w=0.0015)

    # 6. FACETED PALMAR UNDER-KEEL (+158..-158 deg) with two layered inner plates
    keel_rows = [
        (-0.104, 0.046, 0.046, 0.040, 0.039, *bow(-0.104), 0.72),
        (-0.130, 0.050, 0.050, 0.043, 0.043, *bow(-0.130), 1.00),
        (-0.260, 0.054, 0.054, 0.046, 0.047, *bow(-0.260), 1.05),
        (-0.392, 0.055, 0.055, 0.048, 0.049, *bow(-0.392), 1.00),
        (-0.422, 0.051, 0.051, 0.045, 0.046, *bow(-0.422), 0.65),
    ]
    _arc_plate(kit, keel_rows, [158, 180, 202], thick=0.0068, finish=GUNMETAL, bevel_w=0.0016)
    keel_fwd = [
        (-0.114, 0.052, 0.052, 0.044, 0.045, *bow(-0.114), 0.65),
        (-0.134, 0.055, 0.055, 0.046, 0.048, *bow(-0.134), 1.05),
        (-0.226, 0.057, 0.057, 0.048, 0.050, *bow(-0.226), 1.05),
        (-0.244, 0.054, 0.054, 0.046, 0.047, *bow(-0.244), 0.62),
    ]
    _arc_plate(kit, keel_fwd, [164, 180, 196], thick=0.0054, finish=OLIVE_DARK, bevel_w=0.0015)
    keel_rear = [
        (-0.278, 0.056, 0.056, 0.048, 0.049, *bow(-0.278), 0.65),
        (-0.300, 0.059, 0.059, 0.050, 0.052, *bow(-0.300), 1.08),
        (-0.382, 0.059, 0.059, 0.051, 0.053, *bow(-0.382), 1.05),
        (-0.408, 0.055, 0.055, 0.048, 0.049, *bow(-0.408), 0.62),
    ]
    _arc_plate(kit, keel_rear, [164, 180, 196], thick=0.0058, finish=OLIVE_DARK, bevel_w=0.0016)

    # 7. ANGULAR ELBOW COP (y = -0.415..-0.540) — proportioned to the vambrace
    elbow_rows = [
        (-0.415, 0.056, 0.056, 0.052, 0.048, *bow(-0.415), 0.70),
        (-0.445, 0.061, 0.061, 0.057, 0.052, *bow(-0.445), 1.12),
        (-0.502, 0.062, 0.062, 0.059, 0.053, *bow(-0.502), 1.08),
        (-0.542, 0.058, 0.058, 0.054, 0.050, *bow(-0.542), 0.70),
    ]
    _arc_plate(kit, elbow_rows, [-132, -90, -48, -14, 14, 48, 90, 132],
               thick=0.0102, finish=OLIVE_MAIN, bevel_w=0.0022,
               boost_fn=lambda ad: 0.0036 * max(0.0, math.cos(math.radians(ad))) ** 2)
    for s in (-1.0, 1.0):
        xo, zo = bow(-0.485)
        kit.add(box_at((xo + s * 0.066, -0.485, zo - 0.004), (0.012, 0.078, 0.042)),
                GUNMETAL, "fore", bevel_w=0.0022, bevel_seg=1)

    # 8. BROAD FACETED UPPER-ARM / BICEP CUFF (y = -0.560..-0.76, closed!)
    bicep_rows = [
        (-0.560, 0.059, 0.059, 0.056, 0.052, *bow(-0.560), 0.75),
        (-0.596, 0.064, 0.064, 0.060, 0.056, *bow(-0.596), 1.05),
        (-0.715, 0.067, 0.067, 0.063, 0.059, *bow(-0.715), 1.05),
        (-0.758, 0.063, 0.063, 0.059, 0.055, *bow(-0.758), 0.70),
    ]
    o_bi, i_bi = [], []
    col_angs = [-160, -128, -96, -68, -42, -16, 16, 42, 68, 96, 128, 160]
    for y, rxp, rxn, rzp, rzn, xo, zo, ts in bicep_rows:
        t = 0.0092 * ts
        o_bi.append([(_facet_point(ad, rxp + t, rxn + t, rzp + t, rzn + t, xo, zo)[0], y,
                      _facet_point(ad, rxp + t, rxn + t, rzp + t, rzn + t, xo, zo)[1]) for ad in col_angs])
        i_bi.append([(_facet_point(ad, rxp - 0.004, rxn - 0.004, rzp - 0.004, rzn - 0.004, xo, zo)[0], y,
                      _facet_point(ad, rxp - 0.004, rxn - 0.004, rzp - 0.004, rzn - 0.004, xo, zo)[1]) for ad in col_angs])
    kit.add(loft_shell(o_bi, i_bi, closed_u=True), OLIVE_DARK, "fore", bevel_w=0.0022, bevel_seg=1)


def build():
    """Builds and returns the Blender object for the left-arm powered armour."""
    kit = ArmourKit("ArmourLeft")
    build_hand_plates(kit)
    build_finger_plates(kit)
    build_forearm(kit)
    return kit.done()
