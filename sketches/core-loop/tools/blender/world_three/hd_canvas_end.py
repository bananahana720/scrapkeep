"""Highdraft kit piece: hd_canvas_end (20.0 m long x 11.0 m high, tiles along X).

Hauled-up sailcloth stop built like a tall ship's storm sail & timber bents:
- Five leaning made timber spars (0.52-0.66 m thick, asymmetric 1.5-3.5 deg cant),
  mortised into heavy bolted timber deck shoes with iron straps and wedges.
- Deeply scalloped multi-bay sailcloth stop with catenary sag between spars, vertical
  panel seams, heavy bolt-rope hems, brass/bronze grommet eyes every ~1.5 m, and
  spiral lacing rope tying cloth to the spars (no pale flat plate, no blue, no red).
- Thick furled spare sail roll tucked across the head spar with diagonal rope gaskets
  and hanging reef lines of varied lengths.
- Tension load path: each spar head carries a lashed tarred backstay dropping straight
  down-and-back (-Z) through an iron turnbuckle and chainplate bolted to a rear deck
  anchor timber, plus lower diagonal kick-braces.
- Human scale: plank inspection catwalk across the rear sill, horned cleats with coiled
  excess rope, and a lashed timber access ladder (rungs every 0.30 m) on one spar.

Outputs:
  assets/models/world_three/hd_canvas_end.glb
  assets/models/world_three/hd_canvas_end_lod1.glb
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, g  # noqa: E402
import common  # noqa: E402


def _iron_collar(p, at_g, r, h, rot=(0, 0, 0), slot="cast_bronze", segs=10):
    ring_g(p, slot, r * 0.88, r + 0.045, h, segs=segs, at=at_g, rot=rot, color=w3.C_HD_IRON)


def _turnbuckle(p, a_g, b_g, slot="cast_bronze"):
    va, vb = Vector(a_g), Vector(b_g)
    mid = (va + vb) * 0.5
    d = (vb - va).normalized()
    p0 = mid - d * 0.42
    p1 = mid + d * 0.42
    gbeam(p, slot, tuple(p0), tuple(p1), 0.11, w3.C_HD_IRON_DK)
    gbeam(p, slot, tuple(p0 - d * 0.22), tuple(p0 + d * 0.04), 0.06, w3.C_HD_IRON_HI)
    gbeam(p, slot, tuple(p1 - d * 0.04), tuple(p1 + d * 0.22), 0.06, w3.C_HD_IRON_HI)


def _furled_roll(p, p0_g, p1_g, r_base=0.44, segs=10, steps=16, seed=1):
    """Lumpy thick roll of spare furled sailcloth lashed across the head spar."""
    v0, v1 = Vector(g(*p0_g)), Vector(g(*p1_g))
    axis = (v1 - v0).normalized()
    up = Vector((0, 0, 1))
    side = axis.cross(up).normalized()
    ortho = side.cross(axis).normalized()
    rings = []
    for i in range(steps + 1):
        t = i / float(steps)
        ctr = v0.lerp(v1, t)
        # Pinch gently where rope gaskets tie the roll every ~2.5 m
        pinch = 1.0 - 0.16 * (0.5 + 0.5 * math.cos(t * 8.0 * math.pi))
        bulge = 0.90 + 0.20 * w3.hn(seed, i, 3)
        rr = r_base * pinch * bulge
        if i == 0 or i == steps:
            rr *= 0.68
        ring = []
        for k in range(segs):
            ang = k * math.tau / segs
            off = (side * math.cos(ang) + ortho * math.sin(ang)) * rr
            ring.append(p.bm.verts.new(ctr + off))
        rings.append(ring)
    faces = [p.bm.faces.new(list(reversed(rings[0]))), p.bm.faces.new(rings[-1])]
    col_layer = p.col
    if "canvas" not in p.slots:
        p.slots.append("canvas")
    c_idx = p.slots.index("canvas")
    for i in range(steps):
        for k in range(segs):
            kn = (k + 1) % segs
            f = p.bm.faces.new((rings[i][k], rings[i][kn], rings[i + 1][kn], rings[i + 1][k]))
            f.smooth = True
            f.material_index = c_idx
            for loop in f.loops:
                vx = loop.vert.co.x
                t_u = max(0.0, min(1.0, (vx + 10.0) / 20.0))
                tone = 0.20 + 0.26 * (0.5 + 0.5 * math.sin(t_u * math.tau * 1.7 + seed))
                shade = 0.90 + 0.10 * math.sin(t_u * math.tau * 4.3 + seed * 0.7)
                c = w3.mul3(w3.mix3(w3.C_HD_CANVAS, w3.C_HD_CANVAS_OCHRE, tone), shade)
                if loop.vert.co.z < 10.35:
                    c = w3.mix3(c, w3.C_HD_CANVAS_DK, 0.26)
                loop[col_layer] = common.rgba(c)
    p.paint(faces, "canvas", w3.C_HD_CANVAS_DK)


def _scalloped_bay(p, b_l, b_r, t_r, t_l, thick=0.14, sag_back=0.82, sag_drop=0.42, nx=6, nz=6, seed=1):
    """Multi-panel sagging sailcloth bay between two leaning spars (deep curve, no flat plate)."""
    v00, v10, v11, v01 = [Vector(g(*pt)) for pt in (b_l, b_r, t_r, t_l)]
    ht = thick * 0.5
    n_base = (v10 - v00).cross(v01 - v00).normalized()
    top_g, bot_g = [], []
    for j in range(nz + 1):
        tv = j / float(nz)
        row_t, row_b = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            pt = (v00.lerp(v10, tu)).lerp(v01.lerp(v11, tu), tv)
            # Belly billows back (-Z in Godot = +Y in Blender) and top edge scallops down slightly
            belly = math.sin(tu * math.pi) * math.sin(tv * math.pi)
            scallop = math.sin(tu * math.pi) * (tv ** 2)
            ripple = 0.07 * math.sin(tu * math.tau * 2.0 + seed) * math.sin(tv * math.pi)
            # Godot (0, -sag_drop*scallop, -sag_back*belly) -> Blender (0, +sag_back*belly, -sag_drop*scallop)
            pt = pt + Vector((0.0, sag_back * belly + 0.18 * scallop + ripple, -sag_drop * scallop))
            row_t.append(p.bm.verts.new(pt + n_base * ht))
            row_b.append(p.bm.verts.new(pt - n_base * ht))
        top_g.append(row_t)
        bot_g.append(row_b)
    col_layer = p.col
    if "canvas" not in p.slots:
        p.slots.append("canvas")
    c_idx = p.slots.index("canvas")
    def _bay_vcol(tu, tv):
        tone = 0.14 + 0.24 * (0.5 + 0.5 * math.sin(tu * math.pi * 1.4 + seed * 1.9))
        base_col = w3.mix3(w3.C_HD_CANVAS, w3.C_HD_CANVAS_OCHRE, tone)
        rain = 1.0 - min(1.0, tv / 0.58)
        streak = 0.16 * (0.5 + 0.5 * math.sin(tu * math.tau * 2.5 + seed * 2.3)) * (1.0 - tv * 0.55)
        c = w3.mix3(base_col, w3.C_HD_CANVAS_WET, 0.44 * rain * rain + streak)
        if tv > 0.78:
            c = w3.mix3(c, w3.C_HD_CANVAS_DK, (tv - 0.78) / 0.22 * 0.30)
        edge = min(tu, 1.0 - tu)
        if edge < 0.18:
            c = w3.mix3(c, w3.C_HD_CANVAS_DK, (0.18 - edge) / 0.18 * 0.22)
        return common.rgba(c)

    for j in range(nz):
        tv0 = j / float(nz)
        tv1 = (j + 1) / float(nz)
        for i in range(nx):
            tu0 = i / float(nx)
            tu1 = (i + 1) / float(nx)
            ft = p.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = p.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            c00, c10, c11, c01 = _bay_vcol(tu0, tv0), _bay_vcol(tu1, tv0), _bay_vcol(tu1, tv1), _bay_vcol(tu0, tv1)
            for face_o, cols in ((ft, (c00, c10, c11, c01)), (fb, (c10, c00, c01, c11))):
                face_o.smooth = True
                face_o.material_index = c_idx
                for lp, cv in zip(face_o.loops, cols):
                    lp[col_layer] = cv
    for i in range(nx):
        f0 = p.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i]))
        f1 = p.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i]))
        p.paint([f0, f1], "canvas", w3.C_HD_CANVAS_DK)
    for j in range(nz):
        fl = p.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0]))
        fr = p.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx]))
        p.paint([fl, fr], "canvas", w3.C_HD_CANVAS_DK)


def _cleat(p, at_g, rot_y=0.0):
    cx, cy, cz = at_g
    cbox(p, "cast_bronze", (0.28, 0.08, 0.14), (cx, cy + 0.04, cz), w3.C_HD_IRON, ch=0.012, rot=(0, rot_y, 0))
    cbox(p, "cast_bronze", (0.14, 0.16, 0.10), (cx, cy + 0.14, cz), w3.C_HD_IRON_DK, ch=0.01, rot=(0, rot_y, 0))
    cbox(p, "cast_bronze", (0.64, 0.09, 0.11), (cx, cy + 0.24, cz), w3.C_HD_IRON_HI, ch=0.015, rot=(0, rot_y, 0))


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_canvas_end")
    base = Part("CanvasEnd")

    # Asymmetric spar stations across x in [-9.4 .. +9.4] so adjacent tiles never read as a rigid grid
    spar_specs = [
        # (x_bot, z_bot, x_top, y_top, z_top, thickness)
        (-9.15, 1.55, -9.45, 10.65, -1.65, 0.54),
        (-4.55, 1.62, -4.32, 10.85, -1.48, 0.62),
        (0.18,  1.52, -0.06, 10.52, -1.78, 0.66),
        (4.78,  1.65,  4.95, 10.78, -1.52, 0.58),
        (9.25,  1.50,  9.52, 10.60, -1.70, 0.55),
    ]

    # Heavy bolted ground sill timber running along front base (extended below y=0 to seal curved canopy seams).
    cbox(base, "ash_beam", (20.8, 1.08, 0.88), (0.0, -0.02, 1.56), w3.C_HD_WOOD, ch=0.04)
    cbox(base, "ash_planks", (20.0, 0.26, 1.15), (0.0, 0.13, -4.75), w3.C_HD_WOOD_DK, ch=0.03)
    # Rear inspection catwalk planks (human-scale working platform between backstay anchors)
    for k, pz in enumerate((-3.85, -3.38)):
        col = w3.C_HD_WOOD if k == 0 else w3.C_HD_WOOD_LT
        cbox(base, "ash_planks", (19.6, 0.14, 0.42), (0.0, 0.34, pz), col, ch=0.02)

    # Leaning main timber spars + iron shoes + wedges + diagonal rear tension backstays
    spar_tops = []
    spar_bots = []
    for idx, (xb, zb, xt, yt, zt, thick) in enumerate(spar_specs):
        vb = Vector((xb, 0.35, zb))
        vt = Vector((xt, yt, zt))
        spar_bots.append((xb, 0.65, zb))
        spar_tops.append((xt, yt - 0.35, zt))
        col = w3.C_HD_WOOD if idx % 2 == 0 else w3.C_HD_WOOD_LT
        if idx == 3:
            col = w3.C_HD_WOOD_NEW  # one visibly newer replaced spar
        # Main leaning spar (round tapered trunk-spar, 0.52-0.66 m thick)
        w3.rod_g(base, "ash_spar", tuple(vb), tuple(vt), r=thick * 0.50, r2=thick * 0.37, segs=10, color=col)
        # Iron deck shoe with twin cheek straps & wedges at spar foot + strap binding the ground sill
        cbox(base, "cast_bronze", (thick * 1.18, 0.56, thick * 1.32), (xb, 0.28, zb), w3.C_HD_IRON, ch=0.025)
        cbox(base, "cast_bronze", (0.28, 1.14, 0.96), (xb, -0.02, 1.56), w3.C_HD_IRON_HI, ch=0.015)
        cbox(base, "canvas", (0.14, 0.34, 0.04), (xb + 0.06, 0.12, 2.02), w3.C_HD_RUST, ch=0.004)
        w3.hex_bolt(base, "cast_bronze", (xb, 0.28, 2.05), (0, 0, 1), r=0.055, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (xb, -0.18, 2.05), (0, 0, 1), r=0.055, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (xb - thick * 0.58, 0.38, zb + 0.18), (-1, 0, 0), r=0.055, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (xb + thick * 0.58, 0.38, zb + 0.18), (1, 0, 0), r=0.055, color=w3.C_HD_IRON_HI)
        # Iron bands (wooldings) clamping each spar
        for frac in (0.28, 0.62, 0.90):
            bp = vb.lerp(vt, frac)
            rr = thick * (0.50 * (1.0 - frac) + 0.37 * frac)
            _iron_collar(base, tuple(bp), rr, 0.18, rot=(0.28, 0, 0))
        # Rope collar + lacing tie at masthead
        head_pt = vb.lerp(vt, 0.94)
        w3.rope_coil(base, "tarred_rope", tuple(head_pt), r_major=thick * 0.44, r_tube=0.068, turns=2, axis="y", color=w3.C_HD_ROPE_DK)

        # Diagonal rear timber kick-brace (lower compression strut, ~52% up spar)
        mid_pt = vb.lerp(vt, 0.50)
        brace_foot = (xb, 0.24, -2.55 - (idx % 2) * 0.42)
        cbox(base, "ash_beam", (0.52, 0.34, 0.72), (brace_foot[0], 0.17, brace_foot[2]), w3.C_HD_WOOD_DK, ch=0.025)
        gbeam(base, "ash_beam", brace_foot, (mid_pt.x, mid_pt.y, mid_pt.z - 0.15), 0.26, w3.C_HD_WOOD_DK)

        # Rear anchor block + iron chainplate + turnbuckle + TAUT TARRED BACKSTAY taking sail pull!
        ax, az = xb + (idx % 2 - 0.5) * 0.28, -4.78
        cbox(base, "ash_beam", (0.92, 0.62, 1.05), (ax, 0.31, az), w3.C_HD_WOOD_DK, ch=0.03)
        cbox(base, "cast_bronze", (0.16, 0.74, 0.42), (ax, 0.48, az + 0.22), w3.C_HD_IRON, ch=0.015)
        shk_pt = (ax, 0.88, az + 0.25)
        w3.shackle(base, shk_pt, rot=(0, 0, 0), s=1.35, slot="cast_bronze", color=w3.C_HD_IRON_HI)
        top_tie = (xt, yt - 0.62, zt - 0.22)
        stay_dir = (Vector(top_tie) - Vector(shk_pt)).normalized()
        tb_a = tuple(Vector(shk_pt) + stay_dir * 0.35)
        tb_b = tuple(Vector(shk_pt) + stay_dir * 1.45)
        _turnbuckle(base, tb_a, tb_b)
        w3.rope_poly(base, "tarred_rope", [tuple(Vector(tb_b) - stay_dir * 0.25), top_tie], r=0.095, segs=6, color=w3.C_HD_ROPE_DK)
        # Double secondary backstay on outer & center spars for visible heavy rigging
        if idx in (0, 2, 4):
            w3.rope_poly(base, "tarred_rope", [(ax + 0.16, 0.30, az + 0.18), (xt, yt - 0.85, zt - 0.08)],
                         r=0.075, segs=6, color=w3.C_HD_ROPE)

    # Head cross-spar tying all spar tops together (tiles seamlessly across x = +-10.0)
    w3.rod_g(base, "ash_beam", (-10.2, 10.22, -1.35), (10.2, 10.18, -1.40), r=0.28, r2=0.27, segs=8, color=w3.C_HD_WOOD)
    # Mid horizontal tie-girt timber crossing directly through the rear kick-braces at y=2.95, z=-1.35!
    w3.rod_g(base, "ash_beam", (-9.9, 2.95, -1.35), (9.9, 2.95, -1.35), r=0.22, r2=0.22, segs=8, color=w3.C_HD_WOOD_DK)

    # Thick furled spare sail roll tucked along the head spar + rope gaskets + hanging reef lines!
    _furled_roll(base, (-9.95, 10.56, -1.05), (9.95, 10.52, -1.08), r_base=0.46, segs=9, steps=16, seed=7)
    for gi in range(9):
        gx = -8.6 + gi * 2.15 + (gi % 2 - 0.5) * 0.22
        w3.rope_coil(base, "tarred_rope", (gx, 10.54, -1.06), r_major=0.44, r_tube=0.048, turns=1, axis="x", color=w3.C_HD_ROPE_DK)
        # Hanging reef line tails of varied lengths draping down the front of the sail
        tail_len = 0.85 + 0.55 * w3.hn(13, gi)
        sway_x = (w3.hn(17, gi) - 0.5) * 0.32
        w3.rope_poly(base, "tarred_rope", [
            (gx, 10.18, -0.78),
            (gx + sway_x * 0.4, 10.18 - tail_len * 0.5, -0.72),
            (gx + sway_x, 10.18 - tail_len, -0.66),
        ], r=0.036, segs=5, color=w3.C_HD_ROPE_LT)

    # Scalloped multi-bay sailcloth stop between every pair of leaning spars (front-facing +Z)
    # Plus outer wing flaps extending to x = +-10.15 so curved row overlaps cleanly with zero gaps.
    bays = [(-10.15, 1.56, -10.25, 10.18, -1.45)] + [
        (s[0], s[1], s[2], s[3] - 0.42, s[4] + 0.28) for s in spar_specs
    ] + [(10.15, 1.52, 10.28, 10.14, -1.48)]

    for bi in range(len(bays) - 1):
        xl_b, zl_b, xl_t, yl_t, zl_t = bays[bi]
        xr_b, zr_b, xr_t, yr_t, zr_t = bays[bi + 1]
        is_wing = (bi == 0 or bi == len(bays) - 2)
        sag_b = 0.18 if is_wing else (0.72 + 0.22 * (bi % 2))
        sag_d = 0.08 if is_wing else (0.36 + 0.14 * ((bi + 1) % 2))
        _scalloped_bay(
            base,
            (xl_b, 0.58, zl_b + 0.14),
            (xr_b, 0.58, zr_b + 0.14),
            (xr_t, yr_t - 0.18, zr_t),
            (xl_t, yl_t - 0.18, zl_t),
            thick=0.14,
            sag_back=sag_b,
            sag_drop=sag_d,
            nx=2 if is_wing else 6,
            nz=4 if is_wing else 6,
            seed=bi + 2,
        )
        # Heavy bolt-rope sewn along top & bottom edges of each bay
        w3.rope_sag(base, "tarred_rope", (xl_t, yl_t - 0.18, zl_t + 0.08), (xr_t, yr_t - 0.18, zr_t + 0.08),
                    sag=sag_d, r=0.075, segs=5, steps=5, color=w3.C_HD_ROPE_DK)
        w3.rope_poly(base, "tarred_rope", [(xl_b, 0.58, zl_b + 0.20), (xr_b, 0.58, zr_b + 0.20)],
                     r=0.08, segs=5, color=w3.C_HD_ROPE_DK)
        # Brass/bronze grommets & zigzag lacing tying sail head to the head spar
        n_eyes = 1 if is_wing else 3
        for ei in range(n_eyes):
            ft = (ei + 0.5) / float(n_eyes)
            ex = xl_t + (xr_t - xl_t) * ft
            ey = yl_t + (yr_t - yl_t) * ft - 0.32 - 4.0 * sag_d * ft * (1.0 - ft)
            ez = zl_t + (zr_t - zl_t) * ft + 0.10
            w3.grommet(base, (ex, ey, ez), rot=(math.pi / 2, 0, 0), r_out=0.17, thick=0.07, slot="cast_bronze", color=w3.C_BRONZE_LT)
            # Lacing loop up to the head spar
            w3.rope_poly(base, "tarred_rope", [(ex - 0.22, yl_t + 0.10, zl_t - 0.06), (ex, ey, ez + 0.04), (ex + 0.22, yl_t + 0.10, zl_t - 0.06)],
                         r=0.044, segs=5, color=w3.C_HD_ROPE_LT)
        # Vertical side lacing spiraling around internal spars (visible from front & back!)
        if 0 < bi < len(bays) - 1:
            sx_b, sz_b, sx_t, sy_t, sz_t = bays[bi]
            lace_pts = []
            for li in range(8):
                ft = li / 7.0
                px = sx_b + (sx_t - sx_b) * ft + (0.28 if li % 2 == 0 else -0.18)
                py = 0.85 + (sy_t - 1.15) * ft
                pz = sz_b + (sz_t - sz_b) * ft + (0.26 if li % 2 == 0 else -0.22)
                lace_pts.append((px, py, pz))
            w3.rope_poly(base, "tarred_rope", lace_pts, r=0.048, segs=5, color=w3.C_HD_ROPE_LT)

    # Human-scale details: timber cleats + coiled excess rope on catwalk + lashed access ladder (0.30 m rungs!)
    for cx in (-7.2, 7.2):
        _cleat(base, (cx, 0.41, -3.62), rot_y=0.15 if cx < 0 else -0.15)
        w3.rope_coil(base, "tarred_rope", (cx + (0.65 if cx < 0 else -0.65), 0.47, -3.55), r_major=0.34, r_tube=0.055, turns=3, axis="y", color=w3.C_HD_ROPE)

    # Lashed climbing ladder up the left-center spar from catwalk height (rungs every 0.30 m)
    lx_base, lz_base = -4.25, -2.55
    for sx in (-0.28, 0.28):
        gbeam(base, "ash_spar", (lx_base + sx, 0.40, lz_base), (lx_base + sx + 0.14, 5.15, -0.58), 0.08, w3.C_HD_WOOD_LT)
    for ri in range(15):
        ft = (ri * 0.30) / 4.75
        if ft > 0.98:
            break
        rx = lx_base + 0.14 * ft
        ry = 0.60 + 4.55 * ft
        rz = lz_base + (-0.58 - lz_base) * ft
        gbeam(base, "ash_beam", (rx - 0.28, ry, rz), (rx + 0.28, ry, rz), 0.052, w3.C_HD_WOOD)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_end", max_tris=16000, max_draws=6)
    w3.make_lod1_copy(root, "hd_canvas_end", ratio=0.52, max_tris=7500, max_draws=6)


if __name__ == "__main__":
    main()
