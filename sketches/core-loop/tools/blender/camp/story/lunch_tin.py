"""Story prop #1: lunch_tin (4 states + _lod1, _lod2)

Real size: 24 x 16 x 10 cm (0.24 x 0.16 x 0.10 m). Origin strictly at BOTTOM CENTER (0, 0, 0)
so it hops cleanly on the ground beat.
Four states:
  - `lunch_tin_closed.glb`     (+ _lod1, _lod2): dented enamel/tin box, wire catches, arched handle + wood grip, tiny stamped crew dot mark on lid
  - `lunch_tin_string.glb`     (+ _lod1, _lod2): a folded sheet of paper held to its front by crossed twine, tied on the lid
  - `lunch_tin_open_empty.glb` (+ _lod1, _lod2): hinged lid open 115 deg back, clean brushed-tin interior, dangling wire catches
  - `lunch_tin_open_full.glb`  (+ _lod1, _lod2): lid open, crusty scored loaf half-wrapped in cloth + golden dandelions & green leaves inside

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/lunch_tin.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _glove_mesh as gm  # noqa: E402
import _story_common as sc  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

W, D, BASE_H, LID_H = 0.24, 0.10, 0.088, 0.044


def _add_body(b, open_lid=False):
    # Base pan shell: 4 thin riveted walls + bottom plate (hollow inside when open!).
    t = 0.005
    b.box("tin_enamel", (W, t, D), (0.0, t * 0.5, 0.0), ch=0.001)  # floor
    # Front/back walls
    b.box("tin_enamel", (W, BASE_H, t), (0.0, BASE_H * 0.5, D * 0.5 - t * 0.5), ch=0.001)
    b.box("tin_enamel", (W, BASE_H, t), (0.0, BASE_H * 0.5, -D * 0.5 + t * 0.5), ch=0.001)
    # Left/right end walls
    b.box("tin_enamel", (t, BASE_H, D - t * 2), (-W * 0.5 + t * 0.5, BASE_H * 0.5, 0.0), ch=0.001)
    b.box("tin_enamel", (t, BASE_H, D - t * 2), (W * 0.5 - t * 0.5, BASE_H * 0.5, 0.0), ch=0.001)
    # Clean brushed-tin inner liner floor & lip rim!
    b.box("tin_inner", (W - 0.012, 0.003, D - 0.012), (0.0, 0.007, 0.0))
    for sz in (-1.0, 1.0):
        b.box("tin_bare", (W + 0.006, 0.007, 0.007), (0.0, BASE_H, sz * (D * 0.5)), ch=0.001)
    for sx in (-1.0, 1.0):
        b.box("tin_bare", (0.007, 0.007, D + 0.006), (sx * (W * 0.5), BASE_H, 0.0), ch=0.001)
    # Rear hinge barrels (two brass pins along -Z lip!)
    for hx in (-0.068, 0.068):
        b.cyl("tin_bare", (hx - 0.016, BASE_H + 0.002, -D * 0.5 - 0.003), (hx + 0.016, BASE_H + 0.002, -D * 0.5 - 0.003), 0.0045, 0.0045, segs=8)
    # Twin front wire catches! (removed glued-on brown corner postage-stamp patch!)
    for cx in (-0.072, 0.072):
        b.box("tin_bare", (0.014, 0.012, 0.006), (cx, BASE_H - 0.012, D * 0.5 + 0.003))
        if open_lid:
            # Unlatched wire loop hanging loosely downward
            b.swept_tube("tin_bare", [
                (cx - 0.007, BASE_H - 0.014, D * 0.5 + 0.006),
                (cx - 0.008, BASE_H - 0.036, D * 0.5 + 0.012),
                (cx + 0.008, BASE_H - 0.036, D * 0.5 + 0.012),
                (cx + 0.007, BASE_H - 0.014, D * 0.5 + 0.006),
            ], radius=0.0022, segs=6)
        else:
            # Latched wire catch clasping upward onto lid lip
            b.swept_tube("tin_bare", [
                (cx - 0.007, BASE_H - 0.012, D * 0.5 + 0.006),
                (cx - 0.008, BASE_H + 0.014, D * 0.5 + 0.008),
                (cx + 0.008, BASE_H + 0.014, D * 0.5 + 0.008),
                (cx + 0.007, BASE_H - 0.012, D * 0.5 + 0.006),
            ], radius=0.0022, segs=6)


def _add_lid(b, open_deg=0.0):
    """Build domed tin lid pivoted around rear hinge (0, BASE_H, -D/2)."""
    pivot = Vector((0.0, BASE_H + 0.002, -D * 0.5))
    ang = -math.radians(open_deg)
    ca, sa = math.cos(ang), math.sin(ang)

    def xform(x, y, z):
        dy = y - pivot.y
        dz = z - pivot.z
        return (x, pivot.y + dy * ca - dz * sa, pivot.z + dy * sa + dz * ca)

    # Multi-segment rounded dome arched across Z depth (height reaches BASE_H + LID_H ~ 0.132 m)
    n_arc = 6
    lid_w = W + 0.004
    for i in range(n_arc):
        t0 = i / float(n_arc)
        t1 = (i + 1) / float(n_arc)
        a0 = t0 * math.pi
        a1 = t1 * math.pi
        z0 = -math.cos(a0) * (D * 0.5 + 0.002)
        y0 = BASE_H + 0.004 + math.sin(a0) * LID_H
        z1 = -math.cos(a1) * (D * 0.5 + 0.002)
        y1 = BASE_H + 0.004 + math.sin(a1) * LID_H
        p0, p1 = xform(0.0, y0, z0), xform(0.0, y1, z1)
        mid = ((p0[0] + p1[0]) * 0.5, (p0[1] + p1[1]) * 0.5, (p0[2] + p1[2]) * 0.5)
        seg_len = math.hypot(p1[1] - p0[1], p1[2] - p0[2])
        tilt = math.atan2(p1[1] - p0[1], p1[2] - p0[2])
        b.box("tin_enamel", (lid_w, 0.0055, seg_len + 0.004), mid, rot_g=(-tilt, 0.0, 0.0))

    # Left/right domed lid end caps (solid fill matching dome arch — no gap when lid opens!)
    arch = [(-math.cos(k * math.pi / n_arc) * (D * 0.5 + 0.006), BASE_H + 0.003 + math.sin(k * math.pi / n_arc) * (LID_H + 0.0055)) for k in range(n_arc + 1)]
    for sx in (-1.0, 1.0):
        b.slab("tin_enamel", [xform(sx * (W * 0.5 + 0.0045), y, z) for z, y in arch], (-sx * 0.005, 0.0, 0.0))

    # Small recessed scratch mark near front-left lid top (bare metal dot mark, zero words!)
    b.cyl("tin_bare", xform(-0.072, BASE_H + LID_H + 0.001, 0.012), xform(-0.072, BASE_H + LID_H + 0.0035, 0.012), 0.0055, 0.0055, segs=10)

    # Arched wire bail handle with turned wooden grip on lid crown (total height ~ 0.16 m!)
    h_pts = [
        xform(-0.048, BASE_H + LID_H + 0.002, 0.0),
        xform(-0.048, BASE_H + LID_H + 0.026, 0.0),
        xform(-0.028, BASE_H + LID_H + 0.030, 0.0),
        xform(0.028, BASE_H + LID_H + 0.030, 0.0),
        xform(0.048, BASE_H + LID_H + 0.026, 0.0),
        xform(0.048, BASE_H + LID_H + 0.002, 0.0),
    ]
    b.swept_tube("tin_bare", h_pts, radius=0.0028, segs=6)
    b.cyl("grip_wood", xform(-0.028, BASE_H + LID_H + 0.030, 0.0), xform(0.028, BASE_H + LID_H + 0.030, 0.0), 0.0072, 0.0072, segs=10, smooth=True)


def _rounded(pts, cut):
    """A line of straight runs whose corners are broken in two, so that a tube along it keeps its thickness."""
    out = [Vector(pts[0])]
    for a, p, c in zip(pts, pts[1:], pts[2:]):
        a, p, c = Vector(a), Vector(p), Vector(c)
        for to in (a, c):
            way = to - p
            out.append(p + way.normalized() * min(cut, way.length * 0.4))
    out.append(Vector(pts[-1]))
    return out


# Where the two strings cross on the lid, in metres of the tin.
CROSS_Z = 0.014
STRING_R = 0.0017


def _lid_y(z, off):
    """How high something lies on the lid at depth z, `off` above the tin."""
    ring = [(-math.cos(k * math.pi / 6.0) * (D * 0.5 + 0.002), BASE_H + 0.004 + math.sin(k * math.pi / 6.0) * LID_H) for k in range(7)]
    for (z0, y0), (z1, y1) in zip(ring, ring[1:]):
        if z0 <= z <= z1:
            lean = math.hypot(z1 - z0, y1 - y0) / (z1 - z0)
            return y0 + (y1 - y0) * (z - z0) / (z1 - z0) + (0.00275 + off) * lean
    raise ValueError(z)


def _add_paper_and_string(b):
    """A folded sheet held flat against the front by the string, which lies on the tin all the way round."""
    r = STRING_R
    front = D * 0.5
    # The sheet stands a breath off the tin along its fold, and its lower corner curls away. A second leaf looks out behind it.
    pw, y0, y1, nx, ny = 0.092, 0.010, 0.0815, 8, 6
    turned = lambda x, y, z: (x * math.cos(0.05) - (y - 0.045) * math.sin(0.05), 0.045 + x * math.sin(0.05) + (y - 0.045) * math.cos(0.05), z)
    rows = []
    for j in range(ny + 1):
        v = j / ny
        rows.append([])
        for i in range(nx + 1):
            u = i / nx
            z = front + 0.0014 + 0.0040 * (1.0 - abs(v - 0.5) * 2.0) + 0.0012 * (abs(u - 0.5) * 2.0) ** 2
            z += 0.012 * max(0.0, (u - 0.62) / 0.38) ** 2 * max(0.0, 1.0 - v / 0.42) ** 2
            rows[-1].append(turned((u - 0.5) * pw, y0 + (y1 - y0) * v, z))
    # Two pieces that share the crease, so that the light breaks along it.
    b.sheet("note_paper", rows[:ny // 2 + 1], 0.0004, back=False)
    b.sheet("note_paper", rows[ny // 2:], 0.0004, back=False)
    b.sheet("note_paper", [[turned(x + 0.0035, y, front + 0.0008) for x in (-pw * 0.5, pw * 0.5)] for y in (y0 + 0.003, y1 + 0.003)], 0.0004)
    # Round the length of the tin: up the end, over the rim, along the lid.
    over = _lid_y(CROSS_Z, r)
    end, rim = W * 0.5 + 0.005 + r, W * 0.5 + 0.0065 + r
    wall = W * 0.5 + r
    half = [(wall, 0.0015, CROSS_Z), (wall, BASE_H - 0.008, CROSS_Z), (rim, BASE_H - 0.003, CROSS_Z), (rim, BASE_H + 0.004, CROSS_Z),
            (end, BASE_H + 0.012, CROSS_Z), (end, over - 0.004, CROSS_Z), (end - 0.005, over, CROSS_Z)]
    b.swept_tube("twine_string", _rounded([(-x, y, z) for x, y, z in half] + half[::-1], 0.002), radius=r, segs=5)
    # Round its middle: up the front over the sheet, over the lid and down the back.
    face, lip = front + 0.0026 + r, front + 0.0035 + r
    lid = [(0.0, _lid_y(z, r), z) for z in (0.047, 0.0265, 0.0, -0.0265, -0.047)]
    b.swept_tube("twine_string", _rounded([(0.0, 0.0015, front + r), (0.0, 0.012, front + 0.0014 + r), (0.0, 0.0458, front + 0.0056 + r), (0.0, BASE_H - 0.008, face), (0.0, BASE_H - 0.002, lip), (0.0, BASE_H + 0.004, lip)]
        + lid + [(0.0, BASE_H + 0.004, -lip), (0.0, BASE_H - 0.004, -lip), (0.0, 0.0015, -front - r)], 0.002), radius=r, segs=5)
    # The knot where they cross, two loops that lie on the lid, and two ends that hang towards the front.
    knot = Vector((0.0, over + r * 1.4, CROSS_Z))
    for turn in (-0.6, 0.6):
        way = Vector((math.cos(turn), 0.0, math.sin(turn))) * 0.0042
        b.swept_tube("twine_string", [knot - way - Vector((0, 0.0018, 0)), knot - way * 0.5 + Vector((0, 0.0012, 0)),
                                      knot + way * 0.5 + Vector((0, 0.0012, 0)), knot + way - Vector((0, 0.0018, 0))], radius=r * 1.25, segs=6)
    for side in (-1.0, 1.0):
        loop = []
        for k in range(13):
            a = k / 12.0 * math.tau
            out, wide = 0.0165 * (1.0 - math.cos(a)), 0.0085 * math.sin(a)
            z = CROSS_Z + 0.010 * (out / 0.033) + wide
            loop.append((side * out, _lid_y(z, r) + 0.0035 * math.sin(a * 0.5) ** 2 * (1.0 if wide > 0.0 else 0.6) + r * 1.2, z))
        b.swept_tube("twine_string", loop, radius=r * 0.9, segs=5)
        tail = []
        for k in range(6):
            t = k / 5.0
            z = CROSS_Z + 0.0265 * t
            tail.append((side * (0.003 + 0.013 * t + 0.003 * math.sin(t * 5.0 + side)), _lid_y(z, r) + r * 1.4 * (1.0 - t), z))
        b.swept_tube("twine_string", tail, radius=r * 0.9, segs=5)


def _add_loaf_and_dandelions(b, root):
    # Crusty rounded bread loaf sitting proud left-center so it reads clearly over the rim!
    b.box("bread_crust", (0.118, 0.068, 0.072), (-0.044, 0.052, 0.002), rot_g=(0.0, 0.05, 0.0), ch=0.016)
    # 3 diagonal scoring crust slashes across top of loaf!
    for si in (-0.028, 0.0, 0.028):
        b.box("bread_crumb", (0.010, 0.008, 0.046), (-0.046 + si, 0.085, 0.002), rot_g=(0.0, 0.55, 0.0))
    # Pale sliced crumb end facing right
    b.box("bread_crumb", (0.008, 0.056, 0.060), (0.015, 0.050, 0.002), rot_g=(0.0, 0.05, 0.0))
    # Wax paper fold tucked under loaf & peeking slightly over front edge
    b.box("butcher_paper", (0.112, 0.024, 0.076), (-0.048, 0.024, 0.002), rot_g=(0.0, 0.04, 0.0))

    # Fresh green serrated leaves + lush real cushion dandelion heads on thin limp stems!
    for li, (lx, lz, yaw, pitch) in enumerate((
        (0.048, -0.012, 0.3, 0.38), (0.066, 0.020, -0.5, 0.30),
        (0.084, -0.004, 0.1, 0.44), (0.056, 0.024, 0.8, 0.34),
    )):
        b.box("leaf_green", (0.052, 0.005, 0.017), (lx, 0.052 + li * 0.008, lz), rot_g=(pitch, yaw, 0.22))
    dbm = bmesh.new()
    duv = dbm.loops.layers.uv.new("UVMap")
    dcol = dbm.loops.layers.float_color.new("Color")
    for fx, fy, fz, yaw in ((0.058, 0.098, 0.010, 0.3), (0.088, 0.090, -0.014, 1.4), (0.044, 0.086, -0.018, 2.5)):
        gm.add_dandelion_head(dbm, duv, dcol, 0, (fx, fy, fz), radius=0.019, stem_b=b, yaw=yaw)
    bmesh.ops.recalc_face_normals(dbm, faces=dbm.faces[:])
    dm = bpy.data.meshes.new("tin_dandelions")
    dbm.to_mesh(dm)
    dbm.free()
    dm.materials.append(sc.get_mat("dandelion_disc", gm.TEX_DANDELION, alpha=0.98))
    dobj = bpy.data.objects.new("tin_dandelions", dm)
    bpy.context.scene.collection.objects.link(dobj)
    dobj.parent = root


def build_state(name, wrapped=False, open_lid=False, filled=False):
    sc.reset()
    root = sc.make_root(name)
    b = sc.Builder(f"{name}_body", (0.0, 0.0, 0.0))
    _add_body(b, open_lid=open_lid)
    _add_lid(b, open_deg=112.0 if open_lid else 0.0)
    if wrapped:
        _add_paper_and_string(b)
    if filled:
        _add_loaf_and_dandelions(b, root)
    b.to_object(parent=root, image_map={"tin_enamel": os.path.join(sc.TEX_DIR, "tin_enamel.png")}, uv_scale=3.8)
    print(f"BUDGET {name} near={sc.tri_count(root)} (400..1500)")
    sc.export_with_lods(name, root, lod1_ratio=0.45, lod2_ratio=0.22)


STATES = {
    "lunch_tin_closed": {},
    "lunch_tin_string": {"wrapped": True},
    "lunch_tin_open_empty": {"open_lid": True},
    "lunch_tin_open_full": {"open_lid": True, "filled": True},
}

if __name__ == "__main__":
    # Names after `--` build only those.
    for name in sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else STATES:
        build_state(name, **STATES[name])
