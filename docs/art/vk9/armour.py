"""Original heavy powered-armour gauntlet, wrist collar and broad plated
forearm vambrace for Verdant Hold, built in Blender bmesh (left-hand space).

Imported by bake.py. Every face carries:
  - "finish" (int): material finish id (olive plates, gunmetal frame, bolts,
    dark flexible techsuit core, cyan shield-capacitor light accents)
  - "bone" (int): local bone index into bake.py's bone table so every hard
    plate moves 100% rigidly with its bone (hand, fore, or individual phalanx)
    and never stretches like cloth or rubber.

Axes (left hand rest space, metres):
  +X radial / thumb side, -X ulnar / pinky side,
  +Y toward knuckles, -Y down the forearm toward elbow / upper arm,
  +Z dorsal (back of hand & outer forearm), -Z palmar (weapon side).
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

    def add(self, bm, finish, bone_name, bevel_w=0.0, bevel_seg=1, bevel_ang=28.0):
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
    # end caps (i=0 and i=m-1)
    for j in range(j_end):
        jn = (j + 1) % n
        bm.faces.new((ov[0][j], iv[0][j], iv[0][jn], ov[0][jn]))
        bm.faces.new((ov[m - 1][j], ov[m - 1][jn], iv[m - 1][jn], iv[m - 1][j]))
    # side walls if open arc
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


# ---------------------------------------------------------------- hand surface

def hand_dorsal_z(x, y):
    """Smooth dorsal surface of the back of the left hand (matches sculpt.py)."""
    # Slight metacarpal crown centered near middle/index, sloping down toward edges
    crown = 0.0205 - 0.0045 * np.clip((y - 0.010) / 0.075, 0.0, 1.0)
    arch = -0.0095 * ((x - 0.004) / 0.042) ** 2
    return crown + arch


def build_hand_plates(kit):
    """Heavy layered dorsal carapace, ulnar edge guard, knuckle impact bridge,
    fasteners and subtle cyan telemetry slit on the back of the hand."""
    # 1. Dark gunmetal under-frame plate spanning the back of the hand + wrist lip
    ys_sub = [-0.012, 0.006, 0.024, 0.052, 0.078]
    widths_sub = [(-0.034, 0.033), (-0.038, 0.036), (-0.042, 0.039), (-0.043, 0.040), (-0.041, 0.039)]
    u_fracs = [0.0, 0.18, 0.50, 0.82, 1.0]
    outer, inner = [], []
    for k, y in enumerate(ys_sub):
        x0, x1 = widths_sub[k]
        o_row, i_row = [], []
        for uf in u_fracs:
            x = x0 + (x1 - x0) * uf
            z0 = hand_dorsal_z(x, max(y, 0.004))
            edge_drop = 0.0040 if uf in (0.0, 1.0) else 0.0
            wrist_lip = 0.0022 if k == 0 else 0.0
            o_row.append((x, y, z0 + 0.0040 - edge_drop + wrist_lip))
            i_row.append((x * 0.90, y, z0 - 0.0055 - edge_drop * 0.4))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), GUNMETAL, "hand", bevel_w=0.0014, bevel_seg=1)

    # 2. Main thick faceted olive-drab dorsal carapace (stepped proudly above sub-frame)
    ys_main = [0.002, 0.024, 0.054, 0.073]
    x_spans = [(-0.030, 0.028), (-0.037, 0.035), (-0.039, 0.037), (-0.036, 0.035)]
    u_prof = [0.0, 0.24, 0.38, 0.62, 0.76, 1.0]
    z_lift = [0.0024, 0.0076, 0.0094, 0.0094, 0.0076, 0.0024]
    y_taper = [0.76, 1.00, 1.04, 0.86]
    outer, inner = [], []
    for k, y in enumerate(ys_main):
        x0, x1 = x_spans[k]
        o_row, i_row = [], []
        for uf, zl in zip(u_prof, z_lift):
            x = x0 + (x1 - x0) * uf
            y_loc = y + (0.0050 if (k == 0 and 0.35 < uf < 0.65) else 0.0)
            z0 = hand_dorsal_z(x, max(y_loc, 0.004))
            o_row.append((x, y_loc, z0 + zl * y_taper[k]))
            i_row.append((x * 0.94, y_loc, z0 - 0.0020))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_MAIN, "hand", bevel_w=0.0016, bevel_seg=1)

    # 3. Secondary dark-olive forward bridge plate locking into the knuckles
    ys_fwd = [0.050, 0.064, 0.077]
    x_fwd = [(-0.023, 0.024), (-0.028, 0.028), (-0.031, 0.031)]
    u_f = [0.0, 0.25, 0.75, 1.0]
    z_f = [0.0070, 0.0110, 0.0110, 0.0070]
    outer, inner = [], []
    for k, y in enumerate(ys_fwd):
        x0, x1 = x_fwd[k]
        o_row, i_row = [], []
        for uf, zl in zip(u_f, z_f):
            x = x0 + (x1 - x0) * uf
            z0 = hand_dorsal_z(x, y)
            o_row.append((x, y, z0 + zl * (0.85 if k == 2 else 1.0)))
            i_row.append((x * 0.95, y, z0 + 0.002))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_DARK, "hand", bevel_w=0.0014, bevel_seg=1)

    # 4. Ulnar (outer pinky-side) armoured blade guard wrapping the side of the hand
    ys_uln = [0.010, 0.042, 0.074]
    outer, inner = [], []
    for k, y in enumerate(ys_uln):
        rx = -0.041 - 0.004 * (k == 1)
        z0 = hand_dorsal_z(rx, y)
        o_row = [(rx + 0.006, y, z0 + 0.004), (rx - 0.003, y, z0 - 0.002),
                 (rx - 0.004, y, z0 - 0.011), (rx + 0.002, y, z0 - 0.016)]
        i_row = [(rx + 0.010, y, z0 - 0.001), (rx + 0.004, y, z0 - 0.004),
                 (rx + 0.004, y, z0 - 0.011), (rx + 0.008, y, z0 - 0.014)]
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), GUNMETAL, "hand", bevel_w=0.0012, bevel_seg=1)

    # 4b. Radial (thumb-side) wrist/carpal armour shield so the camera-facing
    # thumb flank reads as plated instead of bare black undersuit
    ys_rad = [-0.008, 0.012, 0.034]
    outer, inner = [], []
    for k, y in enumerate(ys_rad):
        rx = 0.037 + 0.003 * (k == 1)
        z0 = hand_dorsal_z(rx, max(y, 0.004))
        o_row = [(rx - 0.006, y, z0 + 0.005), (rx + 0.003, y, z0 + 0.001),
                 (rx + 0.005, y, z0 - 0.009), (rx - 0.001, y, z0 - 0.015)]
        i_row = [(rx - 0.010, y, z0 - 0.001), (rx - 0.004, y, z0 - 0.003),
                 (rx - 0.003, y, z0 - 0.009), (rx - 0.007, y, z0 - 0.013)]
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner), OLIVE_DARK, "hand", bevel_w=0.0012, bevel_seg=1)

    # 5. Recessed hex fasteners on the dorsal carapace
    for sx in (-0.022, 0.020):
        fy = 0.024
        fz = hand_dorsal_z(sx, fy) + 0.0076
        kit.add(hex_bolt((sx, fy, fz), (sx * 6.0, -0.15, 1.0), r=0.0028, h=0.0025),
                STEEL_BOLT, "hand", bevel_w=0.0004, bevel_seg=1)

    # 6. Small cyan shield telemetry accent on the camera-facing radial dorsal slope
    # Dark gunmetal bezel + crisp glowing cyan slit (matching HUD C_SHIELD)
    cx, cy = 0.0245, 0.040
    cz = hand_dorsal_z(cx, cy) + 0.0078
    # tilt normal slightly outward along +X to sit flush on the radial cheek slope
    tilt = A.rot(A.Y, math.radians(24.0)) @ A.rot(A.X, math.radians(-5.0))
    kit.add(box_at((cx, cy, cz - 0.0005), (0.0072, 0.0210, 0.0038), tilt),
            GUNMETAL, "hand", bevel_w=0.0008, bevel_seg=1)
    kit.add(box_at((cx + 0.0006, cy, cz + 0.0012), (0.0030, 0.0150, 0.0018), tilt),
            CYAN_LIGHT, "hand", bevel_w=0.0003, bevel_seg=1)

    # 7. Heavy Knuckle Impact Bridge across all four MCP knuckles
    knuckles = [np.array(A.FINGERS[d]["at"]) for d in ("pinky", "ring", "middle", "index")]
    # Continuous dark gunmetal base bar following the knuckle arch
    outer, inner = [], []
    for k_pt in knuckles:
        x, y, z = k_pt
        o_row = [(x, y - 0.011, z + 0.0130), (x, y - 0.005, z + 0.0185),
                 (x, y + 0.004, z + 0.0180), (x, y + 0.010, z + 0.0120)]
        i_row = [(x, y - 0.011, z + 0.0050), (x, y - 0.005, z + 0.0080),
                 (x, y + 0.004, z + 0.0080), (x, y + 0.010, z + 0.0050)]
        outer.append(o_row)
        inner.append(i_row)
    # extend ends slightly past pinky (-X) and index (+X)
    outer.insert(0, [(p[0] - 0.008, p[1] - 0.003, p[2] - 0.004) for p in outer[0]])
    inner.insert(0, [(p[0] - 0.006, p[1] - 0.003, p[2] - 0.003) for p in inner[0]])
    outer.append([(p[0] + 0.008, p[1] - 0.002, p[2] - 0.003) for p in outer[-1]])
    inner.append([(p[0] + 0.006, p[1] - 0.002, p[2] - 0.002) for p in inner[-1]])
    kit.add(loft_shell(outer, inner), GUNMETAL, "hand", bevel_w=0.0014, bevel_seg=1)

    # Individual faceted armour domes over each MCP knuckle for bold silhouette
    for idx, d in enumerate(("pinky", "ring", "middle", "index")):
        at = np.array(A.FINGERS[d]["at"])
        r_kn = A.FINGERS[d]["r"][0]
        w = r_kn * 1.48
        l = 0.0165
        h = 0.0095
        center = at + np.array([0.0, 0.0005, r_kn + 0.0055])
        splay = A.rot(A.Z, math.radians(-A.FINGERS[d]["splay"])) @ A.rot(A.X, math.radians(-12.0))
        kit.add(box_at(center, (w, l, h), splay),
                OLIVE_DARK if idx in (1, 2) else GUNMETAL, "hand", bevel_w=0.0022, bevel_seg=1)


# ---------------------------------------------------------------- fingers

def build_finger_plates(kit):
    """Rigid bevelled dorsal carapace shells on every phalanx of all 5 digits."""
    angles_deg = [-74.0, -40.0, 0.0, 40.0, 74.0]
    for name in A.DIGITS:
        joints, _ = A.chain(name, A.REST[name])
        radii = A.spec(name)["r"]
        lens = A.spec(name)["len"]
        is_thumb = name == "thumb"
        for j, (m, o) in enumerate(joints):
            bone_name = f"{name}{j + 1}"
            n = lens[j]
            r0, r1 = radii[j], radii[j + 1]
            # Leave clean techsuit joint gaps so 90-deg bends never collide
            if is_thumb:
                t_bounds = ((0.16, 0.84), (0.14, 0.84), (0.18, 0.80))[j]
                thick = (0.0024, 0.0028, 0.0016)[j]
                fin = (OLIVE_MAIN, OLIVE_DARK, GUNMETAL)[j]
            else:
                t_bounds = ((0.16, 0.84), (0.15, 0.83), (0.18, 0.82))[j]
                thick = (0.0031, 0.0025, 0.0020)[j]
                fin = (OLIVE_MAIN, GUNMETAL, GUNMETAL)[j]
            ts = [t_bounds[0],
                  t_bounds[0] + (t_bounds[1] - t_bounds[0]) * 0.22,
                  t_bounds[0] + (t_bounds[1] - t_bounds[0]) * 0.78,
                  t_bounds[1]]
            end_scale = [0.62, 1.0, 1.0, 0.65]
            outer, inner = [], []
            for t, es in zip(ts, end_scale):
                rr = r0 * (1.0 - t) + r1 * t
                y = t * n
                o_row, i_row = [], []
                for ad in angles_deg:
                    rad = math.radians(ad)
                    # thickest on the dorsal spine (ad=0), tapering on flanks
                    crown = 0.58 + 0.42 * math.cos(rad)
                    ro = rr + thick * crown * es
                    ri = rr - 0.0014
                    # Flatten slightly like real finger armour
                    ox, oz = math.sin(rad) * ro * 1.05, math.cos(rad) * ro
                    ix, iz = math.sin(rad) * ri * 1.02, math.cos(rad) * ri
                    o_row.append(o + m @ np.array([ox, y, oz]))
                    i_row.append(o + m @ np.array([ix, y, iz]))
                outer.append(o_row)
                inner.append(i_row)
            kit.add(loft_shell(outer, inner), fin, bone_name, bevel_w=0.0009, bevel_seg=1)

            # Extra central bevelled ridge strip on proximal phalanges (sleek on thumb1 for receiver clearance)
            if j == 0 and not is_thumb:
                tc = 0.5 * (t_bounds[0] + t_bounds[1])
                rc = 0.5 * (r0 + r1)
                center = o + m @ np.array([0.0, tc * n, rc + thick * 0.90])
                w_rib = rc * 0.72
                l_rib = n * (t_bounds[1] - t_bounds[0]) * 0.68
                kit.add(box_at(center, (w_rib, l_rib, 0.0020), m),
                        GUNMETAL, bone_name, bevel_w=0.0006, bevel_seg=1)


# ---------------------------------------------------------------- forearm vambrace

def _oct_ring(y, rx_pos, rx_neg, rz_pos, rz_neg, x_off=0.0, z_off=0.0,
              angles=None, y_palmar_shift=0.0):
    """Architectural faceted cross-section ring in forearm space (-Y down arm).
    `angles` are degrees where 0 = +Z dorsal, +90 = +X radial, -90 = -X ulnar,
    ±180 = -Z palmar."""
    if angles is None:
        # 12-point faceted armoured profile (flat dorsal crown + crisp bevels)
        angles = [-160, -128, -96, -68, -42, -16, 16, 42, 68, 96, 128, 160]
    row = []
    for ad in angles:
        rad = math.radians(ad)
        sx, cz = math.sin(rad), math.cos(rad)
        rx = rx_pos if sx >= 0.0 else rx_neg
        rz = rz_pos if cz >= 0.0 else rz_neg
        # Push slightly outward on 45-deg chamfers for chunky octagonal look
        sq = 1.0 + 0.06 * abs(math.sin(2.0 * rad))
        # Optional palmar scallop (pulls -Z lip back down -Y for wrist clearance)
        y_loc = y + y_palmar_shift * max(0.0, -cz)
        row.append((x_off + sx * rx * sq, y_loc, z_off + cz * rz * sq))
    return row


def _arc_shell(kit, spec_rows, angles, thick, finish, bone="fore",
               bevel_w=0.0020, bevel_seg=1, y_palmar_shift=0.0, spine_boost=0.0):
    """Builds a thick faceted armour plate covering an angular arc of the forearm.
    `spec_rows`: list of (y, rx_p, rx_n, rz_p, rz_n, x_off, z_off, thick_scale)."""
    outer, inner = [], []
    for y, rxp, rxn, rzp, rzn, xo, zo, ts in spec_rows:
        o_row, i_row = [], []
        for ad in angles:
            rad = math.radians(ad)
            sx, cz = math.sin(rad), math.cos(rad)
            rx = rxp if sx >= 0.0 else rxn
            rz = rzp if cz >= 0.0 else rzn
            sq = 1.0 + 0.055 * abs(math.sin(2.0 * rad))
            # Optional raised dorsal ridge
            boost = spine_boost * max(0.0, cz) ** 3
            t_loc = thick * ts + boost
            y_loc = y + y_palmar_shift * max(0.0, -cz)
            ix = xo + sx * rx * sq
            iz = zo + cz * rz * sq
            ox = xo + sx * (rx + t_loc) * sq
            oz = zo + cz * (rz + t_loc) * sq
            o_row.append((ox, y_loc, oz))
            i_row.append((ix, y_loc, iz))
        outer.append(o_row)
        inner.append(i_row)
    kit.add(loft_shell(outer, inner, closed_u=False), finish, bone,
            bevel_w=bevel_w, bevel_seg=bevel_seg)


def build_forearm(kit):
    """Heavy wrist collar, broad layered vambrace, cyan shield-capacitor module,
    flared elbow cowling, and solid upper-arm continuation to y = -0.76 m."""
    # Gentle ergonomic bow along the arm so it sweeps naturally toward the body
    def bow(y):
        v = np.clip((-y - 0.04) / 0.68, 0.0, 1.0)
        return 0.008 * math.sin(math.pi * v), 0.012 * math.sin(math.pi * v)

    # 1. Inner pressurized dark techsuit core (y = -0.022 to -0.76, CLOSED end!)
    # Guarantees no hollow seams or see-through gaps anywhere, and never a cut end.
    core_ys = np.linspace(-0.022, -0.76, 36)
    core_rings = []
    for y in core_ys:
        v = np.clip((-y - 0.022) / 0.738, 0.0, 1.0)
        rx = np.interp(v, [0.0, 0.06, 0.20, 0.50, 0.72, 1.0],
                          [0.036, 0.042, 0.049, 0.056, 0.062, 0.067])
        rz = np.interp(v, [0.0, 0.06, 0.20, 0.50, 0.72, 1.0],
                          [0.030, 0.036, 0.044, 0.052, 0.058, 0.063])
        # Corrugated bellows in the wrist zone (-0.022..-0.058) and elbow flex (-0.49..-0.58)
        rib = 0.0
        if -0.058 < y < -0.020:
            rib = 0.0024 * math.sin(y * 2 * math.pi / 0.009)
        elif -0.585 < y < -0.490:
            rib = 0.0032 * math.sin(y * 2 * math.pi / 0.014)
        xo, zo = bow(y)
        core_rings.append(_oct_ring(y, rx + rib, rx + rib, rz + rib, rz + rib, xo, zo))
    kit.add(loft_tube(core_rings, cap_start=True, cap_end=True), TECHSUIT, "fore")

    # 2. Heavy Flared Wrist Collar / Cuff (y = -0.022 to -0.105)
    # Asymmetric: projects close to hand on dorsal/radial sides to eliminate any
    # skinny wrist gap, scalloped back on palmar (-Z) by 18 mm so wrist flexion
    # never clips a weapon or mag!
    collar_rim = [
        (-0.022, 0.043, 0.043, 0.039, 0.034, *bow(-0.022), 0.72),
        (-0.034, 0.048, 0.048, 0.044, 0.036, *bow(-0.034), 1.05),
        (-0.060, 0.052, 0.052, 0.047, 0.038, *bow(-0.060), 1.00),
        (-0.076, 0.050, 0.050, 0.045, 0.038, *bow(-0.076), 0.80),
    ]
    # Closed ring collar (dorsal + flanks + scalloped palm)
    o_col, i_col = [], []
    col_angs = [-160, -128, -96, -68, -42, -16, 16, 42, 68, 96, 128, 160]
    for y, rxp, rxn, rzp, rzn, xo, zo, ts in collar_rim:
        t = 0.0082 * ts
        o_col.append(_oct_ring(y, rxp + t, rxn + t, rzp + t * 1.15, rzn + t * 0.65,
                               xo, zo, col_angs, y_palmar_shift=-0.018))
        i_col.append(_oct_ring(y, rxp - 0.004, rxn - 0.004, rzp - 0.004, rzn - 0.004,
                               xo, zo, col_angs, y_palmar_shift=-0.018))
    kit.add(loft_shell(o_col, i_col, closed_u=True), GUNMETAL, "fore", bevel_w=0.0016, bevel_seg=1)

    # Secondary olive collar band stepped over the rear half of the wrist cuff
    collar_band = [
        (-0.048, 0.052, 0.052, 0.047, 0.040, *bow(-0.048), 0.80),
        (-0.062, 0.056, 0.056, 0.051, 0.042, *bow(-0.062), 1.05),
        (-0.094, 0.059, 0.059, 0.054, 0.044, *bow(-0.094), 1.00),
        (-0.108, 0.057, 0.057, 0.052, 0.044, *bow(-0.108), 0.75),
    ]
    _arc_shell(kit, collar_band, [-118, -84, -46, -15, 15, 46, 84, 118],
               thick=0.0075, finish=OLIVE_DARK, bevel_w=0.0016, bevel_seg=1,
               y_palmar_shift=-0.010)

    # Chunky wrist side lock-clasp blocks (radial +X and ulnar -X) with steel pins
    for s in (-1.0, 1.0):
        xo, zo = bow(-0.066)
        cx = xo + s * 0.0595
        cy = -0.066
        cz = zo + 0.006
        kit.add(box_at((cx, cy, cz), (0.011, 0.042, 0.022)),
                GUNMETAL, "fore", bevel_w=0.0016, bevel_seg=1)
        for py in (-0.053, -0.079):
            kit.add(hex_bolt((cx + s * 0.0055, py, cz), (s, 0.0, 0.0), r=0.0030, h=0.0026),
                    STEEL_BOLT, "fore", bevel_w=0.0005, bevel_seg=1)

    # 3. Main Broad Layered Forearm Vambrace Outer Shell (OLIVE_MAIN)
    # Bold, chunky, wide (~14.5 cm across mid-forearm!) with faceted bevels
    vambrace_main = [
        (-0.090, 0.054, 0.054, 0.050, 0.042, *bow(-0.090), 0.72),
        (-0.114, 0.060, 0.060, 0.055, 0.044, *bow(-0.114), 1.00),
        (-0.220, 0.065, 0.065, 0.059, 0.048, *bow(-0.220), 1.08),
        (-0.340, 0.068, 0.068, 0.062, 0.052, *bow(-0.340), 1.10),
        (-0.415, 0.067, 0.067, 0.061, 0.052, *bow(-0.415), 0.95),
        (-0.438, 0.062, 0.062, 0.056, 0.050, *bow(-0.438), 0.65),
    ]
    _arc_shell(kit, vambrace_main, [-108, -76, -44, -14, 14, 44, 76, 108],
               thick=0.0115, finish=OLIVE_MAIN, bevel_w=0.0024, bevel_seg=1,
               spine_boost=0.0040)

    # 4. Stepped Dorsal Overlay Reinforcement Plate (OLIVE_DARK) bolted over main shell
    overlay = [
        (-0.145, 0.066, 0.066, 0.061, 0.050, *bow(-0.145), 0.55),
        (-0.172, 0.070, 0.070, 0.065, 0.050, *bow(-0.172), 1.00),
        (-0.310, 0.073, 0.073, 0.068, 0.052, *bow(-0.310), 1.05),
        (-0.375, 0.072, 0.072, 0.067, 0.052, *bow(-0.375), 0.95),
        (-0.402, 0.068, 0.068, 0.062, 0.050, *bow(-0.402), 0.50),
    ]
    _arc_shell(kit, overlay, [-52, -26, -10, 10, 26, 52],
               thick=0.0072, finish=OLIVE_DARK, bevel_w=0.0018, bevel_seg=1,
               spine_boost=0.0030)

    # Recessed gunmetal dorsal spine rib & 4 hex bolts anchoring the overlay plate
    xo_mid, zo_mid = bow(-0.265)
    kit.add(box_at((xo_mid, -0.268, zo_mid + 0.0755), (0.015, 0.175, 0.0075)),
            GUNMETAL, "fore", bevel_w=0.0016, bevel_seg=1)
    for by in (-0.185, -0.355):
        xo, zo = bow(by)
        for sx in (-1.0, 1.0):
            rad = math.radians(sx * 34.0)
            bx = xo + math.sin(rad) * 0.076
            bz = zo + math.cos(rad) * 0.074
            kit.add(hex_bolt((bx, by, bz), (math.sin(rad), 0.0, math.cos(rad)), r=0.0036, h=0.0030),
                    STEEL_BOLT, "fore", bevel_w=0.0005, bevel_seg=1)

    # 5. Lower / Inner Forearm Gunmetal Cradle + Layered Radial Side Plate + Ribs
    cradle = [
        (-0.100, 0.052, 0.052, 0.044, 0.043, *bow(-0.100), 0.70),
        (-0.125, 0.057, 0.057, 0.048, 0.047, *bow(-0.125), 1.00),
        (-0.260, 0.062, 0.062, 0.052, 0.052, *bow(-0.260), 1.05),
        (-0.395, 0.064, 0.064, 0.054, 0.055, *bow(-0.395), 1.00),
        (-0.425, 0.059, 0.059, 0.050, 0.050, *bow(-0.425), 0.65),
    ]
    _arc_shell(kit, cradle, [116, 146, 180, 214, 244],
               thick=0.0095, finish=GUNMETAL, bevel_w=0.0018, bevel_seg=1)

    # Stepped olive side-cheek armour plates on both flanks (+X radial faces camera!)
    flank = [
        (-0.118, 0.067, 0.067, 0.060, 0.052, *bow(-0.118), 0.65),
        (-0.142, 0.071, 0.071, 0.063, 0.054, *bow(-0.142), 1.00),
        (-0.300, 0.075, 0.075, 0.066, 0.057, *bow(-0.300), 1.05),
        (-0.345, 0.072, 0.072, 0.064, 0.055, *bow(-0.345), 0.65),
    ]
    _arc_shell(kit, flank, [68, 86, 106], thick=0.0052, finish=OLIVE_DARK, bevel_w=0.0015, bevel_seg=1)
    _arc_shell(kit, flank, [-106, -86, -68], thick=0.0052, finish=OLIVE_DARK, bevel_w=0.0015, bevel_seg=1)

    # 5 transverse machined structural ribs along both lower flanks
    for i in range(5):
        ry = -0.155 - i * 0.042
        xo, zo = bow(ry)
        for s in (-1.0, 1.0):
            rad = math.radians(s * 124.0)
            rx_r = 0.066 + i * 0.0012
            rz_r = 0.056 + i * 0.0012
            cx = xo + math.sin(rad) * rx_r
            cz = zo + math.cos(rad) * rz_r
            rot = A.rot(A.Y, rad)
            kit.add(box_at((cx, ry, cz), (0.022, 0.013, 0.0085), rot),
                    GUNMETAL, "fore", bevel_w=0.0014, bevel_seg=1)

    # 6. Forearm Shield-Capacitor Light Accent Module:
    # Placed right on the camera-facing upper-radial (+84 deg) and upper-dorsal (-24 deg)
    # bevels so the player sees a crisp, restrained HUD-cyan powered-armour accent
    # at rest, aiming, and mid-reload!
    for ang_deg, cy, bar_len, rx_s, rz_s in (
        (82.0, -0.155, 0.054, 0.0750, 0.0680),   # radial flank: directly facing camera at rest!
        (-22.0, -0.150, 0.046, 0.0735, 0.0730),  # upper-dorsal bevel: visible at rest & reload!
    ):
        xo, zo = bow(cy)
        rad = math.radians(ang_deg)
        cx = xo + math.sin(rad) * rx_s
        cz = zo + math.cos(rad) * rz_s
        nrm = A.unit([math.sin(rad) / rx_s, 0.0, math.cos(rad) / rz_s])
        rot = A.frame((0.0, 1.0, 0.0), nrm)
        # Heavy dark gunmetal housing bezel
        kit.add(box_at((cx, cy, cz), (0.0185, bar_len + 0.032, 0.0085), rot),
                GUNMETAL, "fore", bevel_w=0.0016, bevel_seg=1)
        # Recessed dark inner channel
        kit.add(box_at(np.array([cx, cy, cz]) + nrm * 0.0030, (0.0105, bar_len + 0.018, 0.0038), rot),
                TECHSUIT, "fore", bevel_w=0.0005, bevel_seg=1)
        # Main glowing HUD-cyan shield emitter bar
        kit.add(box_at(np.array([cx, cy - 0.007, cz]) + nrm * 0.0042, (0.0048, bar_len * 0.68, 0.0024), rot),
                CYAN_LIGHT, "fore", bevel_w=0.0003, bevel_seg=1)
        # Forward micro status cell
        kit.add(box_at(np.array([cx, cy + bar_len * 0.42, cz]) + nrm * 0.0042, (0.0048, 0.0100, 0.0024), rot),
                CYAN_LIGHT, "fore", bevel_w=0.0003, bevel_seg=1)

    # 7. Heavy Flared Elbow Cowling / Cop (y = -0.405 to -0.545, ~16.4 cm wide!)
    elbow_cop = [
        (-0.405, 0.068, 0.068, 0.063, 0.056, *bow(-0.405), 0.70),
        (-0.435, 0.074, 0.074, 0.069, 0.060, *bow(-0.435), 1.15),
        (-0.495, 0.076, 0.076, 0.072, 0.062, *bow(-0.495), 1.10),
        (-0.540, 0.072, 0.072, 0.066, 0.058, *bow(-0.540), 0.70),
    ]
    _arc_shell(kit, elbow_cop, [-124, -86, -48, -16, 16, 48, 86, 124],
               thick=0.0120, finish=OLIVE_MAIN, bevel_w=0.0028, bevel_seg=1,
               spine_boost=0.0045)

    # Elbow gunmetal hinge guard plates on inner/outer sides
    for s in (-1.0, 1.0):
        xo, zo = bow(-0.485)
        kit.add(box_at((xo + s * 0.079, -0.485, zo - 0.005), (0.014, 0.088, 0.052)),
                GUNMETAL, "fore", bevel_w=0.0028, bevel_seg=1)

    # 8. Broad Upper-Arm / Bicep Armour Cuff (y = -0.555 to -0.76, ~17 cm wide!)
    # Ensures the arm ALWAYS reads as massive and attached to an armoured torso,
    # even at 100-deg FOV or during melee / sprint / reload swings.
    bicep = [
        (-0.555, 0.072, 0.072, 0.068, 0.062, *bow(-0.555), 0.75),
        (-0.590, 0.077, 0.077, 0.073, 0.066, *bow(-0.590), 1.05),
        (-0.710, 0.080, 0.080, 0.076, 0.070, *bow(-0.710), 1.05),
        (-0.755, 0.075, 0.075, 0.071, 0.065, *bow(-0.755), 0.70),
    ]
    o_bi, i_bi = [], []
    for y, rxp, rxn, rzp, rzn, xo, zo, ts in bicep:
        t = 0.0105 * ts
        o_bi.append(_oct_ring(y, rxp + t, rxn + t, rzp + t, rzn + t, xo, zo, col_angs))
        i_bi.append(_oct_ring(y, rxp - 0.005, rxn - 0.005, rzp - 0.005, rzn - 0.005, xo, zo, col_angs))
    kit.add(loft_shell(o_bi, i_bi, closed_u=True), OLIVE_DARK, "fore", bevel_w=0.0026, bevel_seg=1)


def build():
    """Builds and returns the Blender object for the left-arm powered armour."""
    kit = ArmourKit("ArmourLeft")
    build_hand_plates(kit)
    build_finger_plates(kit)
    build_forearm(kit)
    ob = kit.done()
    return ob
