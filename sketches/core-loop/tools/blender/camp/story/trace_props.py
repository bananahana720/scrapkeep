"""Story props: dismantled mine lift, glove bench, brass signal horns.

Outputs:
  - `assets/models/camp/story/mine_lift_dismantled.glb`  (8 x 5 m yard, torch-cut stacked parts on sleepers)
  - `assets/models/park/props/crown/glove_bench_a.glb`   (improved existing bench: 5 size slots, 1 dust gap!)
  - `assets/models/camp/story/signal_horns.glb`          (brass, 2 sizes on a cast-iron mast clamp)

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/trace_props.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _glove_mesh as gm  # noqa: E402
import _story_common as sc  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

TEX_OAK = os.path.join(sc.TEX_DIR, "oak_wood.png")
TEX_CANVAS = os.path.join(sc.TEX_DIR, "story_canvas.png")
CROWN_PROPS_DIR = os.path.join(sc.SKETCH, "assets", "models", "park", "props", "crown")

# Add local warm leather and pale dust.
sc.MAT_DEF.setdefault("leather_glove", ((0.58, 0.34, 0.16), 0.78, 0.00))
sc.MAT_DEF.setdefault("leather_cuff",  ((0.46, 0.25, 0.12), 0.84, 0.00))
sc.MAT_DEF.setdefault("dust_pale",     ((0.56, 0.49, 0.40), 0.96, 0.00))
sc.MAT_DEF.setdefault("torch_cut",     ((0.78, 0.74, 0.66), 0.28, 0.92))


# ---------------------------------------------------------------------------
# #2: mine_lift_dismantled.glb (8 x 5 m)
# ---------------------------------------------------------------------------
def _add_i_beam(b, cx, cy, cz, length):
    """A rail along X, open at its ends, where the cut caps sit."""
    outline = [(0.065, 0.070), (0.065, 0.042), (0.016, 0.042), (0.016, -0.042), (0.065, -0.042), (0.065, -0.070)]
    outline += [(-z, y) for z, y in reversed(outline)]
    near, far = ([b.bm.verts.new(sc.g(cx + sx * length * 0.5, cy + y, cz + z)) for z, y in outline] for sx in (-1.0, 1.0))
    faces = [b.bm.faces.new((near[k], far[k], far[k - 1], near[k - 1])) for k in range(len(outline))]
    b._paint(faces, "cast_iron")


def build_mine_lift_dismantled():
    sc.reset()
    root = sc.make_root("mine_lift_dismantled")
    b = sc.Builder("mine_lift_body", (0.0, 0.0, 0.0))

    # Ground timber sleepers neatly laid across the 8 x 5 m yard under every stack (y = 0..0.14 m)
    sleeper_rows = [
        # (center_x, center_z, length_x, count, spacing_z)
        (-2.35, -0.75, 2.50, 3, 0.95),  # under cut cage
        (-0.85, +1.55, 4.40, 2, 0.65),  # under guide rails (front)
        (+2.25, -0.95, 2.30, 3, 0.80),  # under sheave wheel halves
        (+2.55, +1.35, 1.90, 3, 0.68),  # under coiled hoist rope
    ]
    for cx, cz, lx, cnt, sp in sleeper_rows:
        for k in range(cnt):
            sz = cz + (k - (cnt - 1) * 0.5) * sp
            b.box("oak_dark", (lx, 0.14, 0.20), (cx, 0.07, sz), without=("-y",))

    # 1. Cut mine cage frame (left rear, resting on sleepers y = 0.14..1.98)
    c_x, c_z, c_y0 = -2.35, -0.75, 0.14
    cw, cd, ch = 2.05, 1.95, 1.72
    # Plank floor deck
    for pi in range(-3, 4):
        b.box("oak_wood", (cw - 0.10, 0.08, 0.24), (c_x, c_y0 + 0.04, c_z + pi * 0.26), without=("-y",))
    # 4 corner steel angle posts — cleanly torch-cut at top with bright steel cut caps!
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            px, pz = c_x + sx * (cw * 0.5 - 0.06), c_z + sz * (cd * 0.5 - 0.06)
            post_h = ch if sx < 0 else ch * 0.72  # cut shorter on right side so torch-cut reads instantly!
            b.box("cast_iron", (0.11, post_h, 0.11), (px, c_y0 + post_h * 0.5, pz), without=("+y", "-y"))
            b.box("tin_rust", (0.116, 0.10, 0.116), (px, c_y0 + post_h - 0.026, pz), without=("-y",), tint={"+y": "torch_cut"})
    # Horizontal perimeter beams (base + mid rail)
    for ry in (c_y0 + 0.06, c_y0 + 0.92):
        for sz in (-1.0, 1.0):
            b.box("cast_iron", (cw, 0.09, 0.09), (c_x, ry, c_z + sz * (cd * 0.5 - 0.05)))
        for sx in (-1.0, 1.0):
            b.box("cast_iron", (0.09, 0.09, cd - 0.16), (c_x + sx * (cw * 0.5 - 0.05), ry, c_z))
    # Leaning side steel grating bars (one cut crosshead bar lying across front sleepers)
    for bi in range(-2, 3):
        bx = c_x + bi * 0.34
        b.cyl("cast_iron", (bx, c_y0 + 0.08, c_z - cd * 0.46), (bx, c_y0 + 0.92, c_z - cd * 0.46), 0.018, 0.018, segs=6, caps=False)
    # 1. Cut mine cage frame — leaning crosshead bar resting solidly flat on front sleepers (y=0.14)
    b.box("cast_iron", (2.15, 0.14, 0.12), (c_x + 0.15, c_y0 + 0.07, c_z + 1.25), rot_g=(0.0, 0.12, 0.0))
    b.box("torch_cut", (0.025, 0.135, 0.115), (c_x + 1.23, c_y0 + 0.07, c_z + 1.12), rot_g=(0.0, 0.12, 0.0))

    # 2. Stacked guide rails (front center-left, 3 bottom + 2 top I-beams, bright torch-cut ends!)
    rx, rz0 = -0.85, 1.55
    for layer, count, ly in ((0, 3, 0.21), (1, 2, 0.37)):
        for k in range(count):
            rz = rz0 + (k - (count - 1) * 0.5) * 0.28
            rlen = 4.10 if layer == 0 else 3.65
            _add_i_beam(b, rx, ly, rz, rlen)
            for sx, cut, hidden in ((-1.0, "-x", "+x"), (1.0, "+x", "-x")):
                b.box("tin_rust", (0.10, 0.145, 0.138), (rx + sx * (rlen * 0.5 - 0.039), ly, rz), without=(hidden,), tint={cut: "torch_cut"})

    # 3. Sheave head-wheel cleanly torch-cut into TWO matching semicircular halves seated FLUSH on sleepers!
    wx, wz = 2.25, -0.95
    wr = 1.12
    for half_idx, (ox, oz, a_start) in enumerate((
        (0.0, -0.18, 0.0),
        (0.18, +0.26, math.pi + 0.18),
    )):
        cx_w, cy_w, cz_w = wx + ox, 0.225, wz + oz
        segs = 12
        rim_pts = []
        # A short piece at each end shows the bright cut.
        for t in (0.0, 0.008, *(s / segs for s in range(1, segs)), 0.992, 1.0):
            a = a_start + t * math.pi
            px = cx_w + math.cos(a) * wr
            pz = cz_w + math.sin(a) * wr * 0.96
            rim_pts.append((px, cy_w, pz))
        rim = b.swept_tube("cast_iron", rim_pts, radius=0.085, segs=6)
        b._paint(rim[:6] + rim[-8:], "torch_cut")
        # Spokes radiating from cut half-hub
        for si in range(4):
            a = a_start + (si + 0.5) * (math.pi / 4.0)
            b.cyl("cast_iron", (cx_w, cy_w, cz_w),
                  (cx_w + math.cos(a) * wr * 0.94, cy_w, cz_w + math.sin(a) * wr * 0.90),
                  0.042, 0.036, segs=5, caps=False)
        b.cyl("cast_iron", (cx_w, 0.14, cz_w), (cx_w, cy_w + 0.10, cz_w), 0.20, 0.20, segs=12)
        b.box("torch_cut", (0.42, 0.19, 0.024), (cx_w, cy_w, cz_w), rot_g=(0.0, a_start, 0.0))

    # 4. Coiled hoist rope seated FLUSH on timber sleepers (y = 0.14 + 0.048 = 0.188!)
    ropx, ropz = 2.55, 1.35
    for turn, (rr, ry, n) in enumerate(((0.46, 0.188, 12), (0.58, 0.188, 14), (0.70, 0.188, 20), (0.52, 0.276, 14), (0.64, 0.276, 18))):
        pts = [(ropx + math.cos(k * math.tau / n) * rr, ry, ropz + math.sin(k * math.tau / n) * rr) for k in range(n)]
        b.swept_tube("tin_bare" if turn % 2 == 0 else "cast_iron", pts, radius=0.048, segs=5, closed=True)
    # Clean torch-cut rope end resting solidly on sleeper
    end = b.swept_tube("tin_bare", [(ropx - 0.62, 0.22, ropz + 0.18), (ropx - 0.90, 0.188, ropz + 0.44)], radius=0.048, segs=6)
    b._paint(end[-1:], "torch_cut")

    b.to_object(parent=root, image_map={"oak_wood": TEX_OAK, "oak_dark": TEX_OAK}, uv_scale=0.55)
    print(f"BUDGET mine_lift_dismantled near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "mine_lift_dismantled.glb"))


# ---------------------------------------------------------------------------
# #3: glove_bench_a.glb (upgrades existing park/props/crown/glove_bench_a.glb!)
# ---------------------------------------------------------------------------
def _add_work_glove(b, cx, cy, cz, scale, hand=1.0, yaw=0.0):
    """Build one contoured leather gauntlet work glove resting flat on bench top at y=cy."""
    cs, sn = math.cos(yaw), math.sin(yaw)

    def xf(lx, ly, lz):
        lx *= hand * scale
        ly *= scale
        lz *= scale
        return (cx + lx * cs - lz * sn, cy + ly, cz + lx * sn + lz * cs)

    # Flared heavy gauntlet cuff (towards +Z back edge)
    b.box("leather_cuff", (0.095 * scale, 0.022 * scale, 0.088 * scale), xf(0.0, 0.011, +0.072), rot_g=(0.0, yaw, 0.0), ch=0.004 * scale)
    # Palm body
    b.box("leather_glove", (0.086 * scale, 0.024 * scale, 0.082 * scale), xf(0.0, 0.012, -0.005), rot_g=(0.0, yaw, 0.0), ch=0.005 * scale)
    # Separated tapered thumb splayed inward
    b.cyl("leather_glove", xf(0.036, 0.011, +0.012), xf(0.068, 0.010, -0.028), 0.014 * scale, 0.010 * scale, segs=6)
    # Four slightly curled tapered fingers pointing towards -Z front edge
    for fi, (fx, flen) in enumerate(((-0.030, 0.056), (-0.010, 0.068), (0.010, 0.064), (0.030, 0.050))):
        b.cyl("leather_glove", xf(fx, 0.011, -0.042), xf(fx * 1.08, 0.009, -0.042 - flen),
              0.010 * scale, 0.0075 * scale, segs=6)


def _add_dust_outline(b, cx, cy, cz, scale):
    """Crisp dust-free dark oak silhouette where the missing pair of gloves rested (zero overlap)."""
    for hand in (-1.0, 1.0):
        ox = cx + hand * 0.088 * scale
        # Palm + gauntlet silhouette
        b.box("oak_dark", (0.088 * scale, 0.0028, 0.165 * scale), (ox, cy + 0.001, cz + 0.025 * scale))
        # Splayed thumb print pointing inward (clearly separated from the other glove's thumb!)
        b.box("oak_dark", (0.028 * scale, 0.0028, 0.040 * scale), (ox - hand * 0.056 * scale, cy + 0.001, cz - 0.010 * scale))
        # Subtle finger print silhouette bars
        for fi, fx in enumerate((-0.028, -0.009, 0.009, 0.028)):
            flen = (0.048, 0.060, 0.056, 0.042)[fi]
            b.box("oak_dark", (0.015 * scale, 0.0028, flen * scale), (ox + fx * scale, cy + 0.001, cz - (0.058 + flen * 0.5) * scale))


def build_glove_bench():
    sc.reset()
    root = sc.make_root("glove_bench_a")
    b = sc.Builder("glove_bench_body", (0.0, 0.0, 0.0))

    # Exact footprint of existing glove_bench_a: 1.90 m wide x 0.44 m deep x 0.54 m tall!
    W, D, SEAT_Y = 1.90, 0.44, 0.50
    b.box("oak_wood", (W, 0.052, D), (0.0, SEAT_Y - 0.026, 0.0), ch=0.008)
    # Pale dust veil across top face (split neatly leaving the missing pair's silhouette!)
    b.box("dust_pale", (W - 0.06, 0.002, D - 0.06), (0.0, SEAT_Y + 0.0005, 0.0))
    # Sturdy mortised timber slab legs + lower stretcher rail + iron corner brackets
    for sx in (-0.74, +0.74):
        b.box("oak_dark", (0.085, SEAT_Y - 0.04, D - 0.08), (sx, (SEAT_Y - 0.04) * 0.5, 0.0), ch=0.008)
        b.box("cast_iron", (0.11, 0.045, 0.045), (sx, SEAT_Y - 0.065, D * 0.5 - 0.04))
        b.box("cast_iron", (0.11, 0.045, 0.045), (sx, SEAT_Y - 0.065, -D * 0.5 + 0.04))
    b.box("oak_dark", (1.42, 0.072, 0.072), (0.0, 0.14, 0.0), ch=0.006)

    # FIVE pairs' spaces laid out neatly left-to-right by ascending size:
    # slot 0 = XS, slot 1 = S, slot 2 = M (MISSING! outline in dust!), slot 3 = L, slot 4 = XL
    slots = [
        (-0.72, 0.72, False),
        (-0.36, 0.86, False),
        (0.00,  1.00, True),   # <-- missing middle pair!
        (+0.36, 1.14, False),
        (+0.72, 1.28, False),
    ]
    for idx, (sx, scale, is_missing) in enumerate(slots):
        if is_missing:
            _add_dust_outline(b, sx, SEAT_Y + 0.001, 0.0, scale)
        else:
            gm.add_sculpted_glove(b, sx - 0.088 * scale, SEAT_Y + 0.002, 0.0, scale=0.82 * scale, hand=1.0, yaw=0.05, seed=idx * 2 + 1, segs=10, segs_f=5, sub_f=1, from_afar=True)
            gm.add_sculpted_glove(b, sx + 0.088 * scale, SEAT_Y + 0.002, 0.0, scale=0.82 * scale, hand=-1.0, yaw=-0.04, seed=idx * 2 + 2, segs=10, segs_f=5, sub_f=1, from_afar=True)

    b.to_object(parent=root, image_map={"oak_wood": TEX_OAK, "oak_dark": TEX_OAK,
                                        "glove_back": gm.TEX_GLOVE, "glove_palm": gm.TEX_PALM}, uv_scale=1.6)
    print(f"BUDGET glove_bench_a near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(CROWN_PROPS_DIR, "glove_bench_a.glb"))


# ---------------------------------------------------------------------------
# #4: signal_horns.glb (brass, two sizes on a cast-iron mast clamp!)
# ---------------------------------------------------------------------------
def _add_horn(b, origin_g, yaw_deg, pitch_deg, length, mouth_r):
    """Build one smooth flared brass signal horn pointing along +Z rotated by yaw/pitch."""
    ox, oy, oz = origin_g
    yaw, pitch = math.radians(yaw_deg), math.radians(pitch_deg)
    cy, sy = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)

    def xf(lx, ly, lz):
        # Pitch around X, then yaw around Y
        y1 = ly * cp - lz * sp
        z1 = ly * sp + lz * cp
        x2 = lx * cy + z1 * sy
        z2 = -lx * sy + z1 * cy
        return (ox + x2, oy + y1, oz + z2)

    # Rear driver compression bell + curved neck + exponential flared horn bell!
    profile = [
        (0.048, -0.08),
        (0.062, -0.04),
        (0.056,  0.00),
        (0.032,  0.06),
        (0.036,  length * 0.25),
        (0.052,  length * 0.50),
        (0.092,  length * 0.72),
        (mouth_r * 0.76, length * 0.88),
        (mouth_r, length),
    ]
    segs = 20
    rings = []
    for r, pz in profile:
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            p = xf(math.cos(a) * r, math.sin(a) * r, pz)
            ring.append(b.bm.verts.new(sc.g(*p) - sc.g(*b.origin)))
        rings.append(ring)
    faces = []
    for j in range(len(rings) - 1):
        r0, r1 = rings[j], rings[j + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            f = b.bm.faces.new((r0[k], r1[k], r1[kn], r0[kn]))
            f.smooth = True
            faces.append(f)
    # Close rear driver cap + inner horn mouth disc so zero open-shell L33 errors!
    faces.append(b.bm.faces.new(list(reversed(rings[0]))))
    inner_faces = []
    back_ring = [b.bm.verts.new(sc.g(*xf(math.cos(k * math.tau / segs) * (mouth_r * 0.42),
                                         math.sin(k * math.tau / segs) * (mouth_r * 0.42),
                                         length * 0.76)) - sc.g(*b.origin))
                 for k in range(segs)]
    for k in range(segs):
        kn = (k + 1) % segs
        f = b.bm.faces.new((rings[-1][k], rings[-1][kn], back_ring[kn], back_ring[k]))
        f.smooth = True
        inner_faces.append(f)
    inner_faces.append(b.bm.faces.new(back_ring))
    import bmesh as _bm
    _bm.ops.recalc_face_normals(b.bm, faces=faces + inner_faces)
    b._paint(faces, "brass_aged", (0.08, 0.0, 0.14))
    b._paint(inner_faces, "cast_iron", (0.12, 0.0, 0.22))
    # Rolled brass mouth bead ring
    lip_pts = [xf(math.cos(k * math.tau / segs) * mouth_r, math.sin(k * math.tau / segs) * mouth_r, length) for k in range(segs)]
    b.swept_tube("brass_aged", lip_pts, radius=mouth_r * 0.065, segs=6, closed=True)


def build_signal_horns():
    sc.reset()
    root = sc.make_root("signal_horns")
    b = sc.Builder("signal_horns_body", (0.0, 0.0, 0.0))

    # Cast-iron mast clamp collar wrapping around vertical mast (0, y, 0), radius ~0.18 m
    mast_r = 0.185
    segs = 20
    for hy in (-0.10, +0.10):
        pts = [(math.cos(k * math.tau / segs) * mast_r, hy, math.sin(k * math.tau / segs) * mast_r) for k in range(segs)]
        b.swept_tube("cast_iron", pts, radius=0.024, segs=6, closed=True)
    # Bolted clamp vertical straps + front bracket plate facing +Z
    for sx in (-0.19, +0.19):
        b.box("cast_iron", (0.048, 0.28, 0.048), (sx, 0.0, 0.0), ch=0.005)
        b.cyl("tin_bare", (sx - 0.035, 0.0, 0.0), (sx + 0.035, 0.0, 0.0), 0.016, 0.016, segs=6)
    b.box("cast_iron", (0.44, 0.28, 0.042), (0.0, 0.0, 0.20), ch=0.006)
    # Two iron neck brackets supporting the large & small horns
    b.cyl("cast_iron", (-0.15, -0.02, 0.21), (-0.24, -0.02, 0.34), 0.026, 0.026, segs=8)
    b.cyl("cast_iron", (+0.14, +0.06, 0.21), (+0.21, +0.08, 0.32), 0.022, 0.022, segs=8)

    # Large low-tone brass horn (left, slightly down) + Small high-tone brass horn (right, slightly up)
    _add_horn(b, (-0.24, -0.02, 0.34), yaw_deg=-16.0, pitch_deg=-4.0, length=0.92, mouth_r=0.22)
    _add_horn(b, (+0.21, +0.08, 0.32), yaw_deg=+18.0, pitch_deg=+7.0, length=0.58, mouth_r=0.14)

    b.to_object(parent=root)
    print(f"BUDGET signal_horns near={sc.tri_count(root)}")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "signal_horns.glb"))


if __name__ == "__main__":
    if "--glove-only" in sys.argv:
        build_glove_bench()
    else:
        build_mine_lift_dismantled()
        build_glove_bench()
        build_signal_horns()
