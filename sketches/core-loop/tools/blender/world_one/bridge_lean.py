"""World 1 Flume leaning torn timber bridge: bridge_lean_{left,middle,right}.glb (+ _lod1, _lod2).

Three 8 m sections placed side-by-side (24 m total) beside the low wall of the trough,
snapped at the knee and leaning over the rider:
  - bridge_lean_left   : local x in [-4, +4] (world -12..-4), torn on -X, flush at +4
  - bridge_lean_middle : local x in [-4, +4] (world  -4..+4), flush at -4 and +4
  - bridge_lean_right  : local x in [-4, +4] (world  +4..+12), flush at -4, torn on +X

Dimensions & contract:
  - Each piece: 8 m along X (trough), 23 m tall (Y up), 2.4 m deep (Z in [-1.2, +1.2], +Z toward trough)
  - Origin: middle of the 8 m (x=0), bottom of posts (y=0), middle of depth (z=0); pivots about z=+1.2
  - Posts: ~0.4 m thick every 6 m across the whole 24 m -> world x = -12, -6, 0, +6, +12
      left   local posts: -4.0 (torn outer edge), +2.0
      middle local posts:  0.0
      right  local posts: -2.0, +4.0 (torn outer edge)
  - Rails: every 4.2 m vertically (y = 4.2, 8.4, 12.6, 16.8, 21.0, plus top cap at 22.4)
  - One diagonal per bay (front/back planes AND side cross-bracing at each post bent)
  - Top: torn walkway deck extending up to +1.3 m toward trough (z=+2.5) and -1.2 m away (z=-2.4)
  - Torn ends: bottom of EVERY post ends in long jagged splinters (pale fresh wood ONLY in the breaks!)
  - Budget: < 6,000 tris per piece, 3 LODs (lod0, _lod1, _lod2), <= 3 draws (timber, timber_beam, sluice_iron)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/bridge_lean.py
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbeam, hn, mix3, g  # noqa: E402
import common  # noqa: E402
from mathutils import Vector  # noqa: E402

HEIGHT = 23.0
HALF_W = 4.0       # 8.0 m per piece
HALF_D = 1.2       # 2.4 m deep frame (front z=+1.2 toward trough, back z=-1.2)
POST_T = 0.40      # ~0.4 m square timber post
POST_Z = 1.00      # post centers at z = -1.00 and +1.00 (outer faces at +-1.20)
RAIL_YS = (4.2, 8.4, 12.6, 16.8, 21.0)
CAP_Y = 22.35
DECK_Y = 22.72

# Silver-weathered trough timber (cool bright tint matches scanned trough silver wood)
C_SILVER = (0.82, 0.84, 0.85)
C_SILVER_MID = (0.68, 0.70, 0.71)
C_SILVER_DK = (0.50, 0.52, 0.53)
# Pale fresh splintered heartwood ONLY at torn breaks!
C_FRESH = (0.97, 0.90, 0.72)
C_FRESH_EDGE = (0.90, 0.78, 0.56)
# Aged riveted tie iron & gusset plates
C_IRON = (0.48, 0.52, 0.49)
C_IRON_DK = (0.30, 0.32, 0.31)
C_RUST = (0.54, 0.28, 0.17)


def _splinter_tip(part, slot, x, z, y_top, y_bot, half_t, seed, n_shards=5, dir_x=0.0):
    """Build jagged pale-wood tapered splinter spikes pointing downward at a broken post bottom."""
    for i in range(n_shards):
        a = math.tau * i / max(1, n_shards) + (hn(seed, i, 3) - 0.5) * 0.4
        rad = half_t * (0.42 if n_shards > 1 else 0.0)
        ox = x + math.cos(a) * rad
        oz = z + math.sin(a) * rad
        ln = (y_top - y_bot) * (0.52 + 0.48 * hn(seed, i, 7))
        yb = y_top - ln
        # Tapered 4-sided pyramid shard: flat base anchored in post bottom, sharp splinter tip below
        sw = half_t * (0.46 if n_shards > 1 else 0.85)
        vb = [
            part.bm.verts.new(Vector(g(ox - sw, y_top, oz - sw))),
            part.bm.verts.new(Vector(g(ox + sw, y_top, oz - sw))),
            part.bm.verts.new(Vector(g(ox + sw, y_top, oz + sw))),
            part.bm.verts.new(Vector(g(ox - sw, y_top, oz + sw))),
        ]
        tip = part.bm.verts.new(Vector(g(ox + dir_x * 0.08 + (hn(seed, i, 11) - 0.5) * 0.07, yb, oz + (hn(seed, i, 17) - 0.5) * 0.07)))
        faces = [
            part.bm.faces.new((vb[3], vb[2], vb[1], vb[0])),
            part.bm.faces.new((vb[0], vb[1], tip)),
            part.bm.faces.new((vb[1], vb[2], tip)),
            part.bm.faces.new((vb[2], vb[3], tip)),
            part.bm.faces.new((vb[3], vb[0], tip)),
        ]
        part.paint(faces, slot, C_FRESH if i % 2 == 0 else C_FRESH_EDGE)


def _beam_broken_x(part, slot, x_anchor, x_end, y, z, h, d, seed, lod=0, side_sign=1.0):
    """Horizontal rail/beam snapped jaggedly at x_end with pale fresh splintered tip."""
    x0, x1 = sorted((x_anchor, x_end))
    _box_raw(part, slot, (x1 - x0, h, d), (0.5 * (x0 + x1), y, z), C_SILVER_MID)
    if lod <= 1:
        n_sh = 3 if lod == 0 else 1
        for i in range(n_sh):
            oz = z + (i - (n_sh - 1) * 0.5) * (d * 0.34)
            oy = y + ((hn(seed, i, 5) - 0.5) * h * 0.45)
            ln = 0.28 + 0.44 * hn(seed, i, 13)
            tip_x = x_end + side_sign * ln
            sw = h * 0.30
            vb = [
                part.bm.verts.new(Vector(g(x_end, oy - sw, oz - sw))),
                part.bm.verts.new(Vector(g(x_end, oy + sw, oz - sw))),
                part.bm.verts.new(Vector(g(x_end, oy + sw, oz + sw))),
                part.bm.verts.new(Vector(g(x_end, oy - sw, oz + sw))),
            ]
            tip = part.bm.verts.new(Vector(g(tip_x, oy + (hn(seed, i, 19) - 0.5) * 0.08, oz)))
            fs = [
                part.bm.faces.new((vb[3], vb[2], vb[1], vb[0])),
                part.bm.faces.new((vb[0], vb[1], tip)),
                part.bm.faces.new((vb[1], vb[2], tip)),
                part.bm.faces.new((vb[2], vb[3], tip)),
                part.bm.faces.new((vb[3], vb[0], tip)),
            ]
            part.paint(fs, slot, C_FRESH)


def _plank_torn_z(part, slot, x, y, z_back, z_front, w, h, seed, lod=0, yaw=0.0, pitch=0.0, fresh_front=True, fresh_back=False):
    """Deck plank overhanging toward trough (+Z) and away (-Z), optionally splintered at ends."""
    length = z_front - z_back
    zc = 0.5 * (z_back + z_front)
    # Build plank with slight natural skew/sag for dramatic underside silhouette against the sky!
    hw, hh, hl = w * 0.5, h * 0.5, length * 0.5
    cy, sy = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)

    def xf(lx, ly, lz):
        y1 = ly * cp - lz * sp
        z1 = ly * sp + lz * cp
        x2 = lx * cy + z1 * sy
        z2 = -lx * sy + z1 * cy
        return (x2 + x, y1 + y, z2 + zc)

    pts = [(-hw, -hh, -hl), (hw, -hh, -hl), (hw, hh, -hl), (-hw, hh, -hl),
           (-hw, -hh, hl), (hw, -hh, hl), (hw, hh, hl), (-hw, hh, hl)]
    vs = [part.bm.verts.new(Vector(g(*xf(*p)))) for p in pts]
    quads = ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7))
    fs = [part.bm.faces.new(tuple(vs[i] for i in q)) for q in quads]
    col = C_SILVER if (seed % 3 != 0) else C_SILVER_MID
    part.paint(fs, slot, col)
    # Paint splintered end caps fresh pale wood!
    if fresh_front:
        part.paint([fs[1]], slot, C_FRESH)
    if fresh_back:
        part.paint([fs[0]], slot, C_FRESH_EDGE)
    if lod == 0 and fresh_front:
        # Thin jagged tip tooth sticking out toward trough
        p0 = xf(0.0, 0.0, hl)
        p1 = xf((hn(seed, 2, 1) - 0.5) * w * 0.4, -0.02, hl + 0.14 + 0.24 * hn(seed, 4, 9))
        gbeam(part, slot, p0, p1, h * 0.85, C_FRESH)


def _box_raw(part, slot, size, loc, color):
    """Exact 12-tri axis-aligned solid box (zero hidden bevel tri bloat)."""
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    cx, cy, cz = loc
    pts = [
        (cx - hx, cy - hy, cz - hz), (cx + hx, cy - hy, cz - hz),
        (cx + hx, cy + hy, cz - hz), (cx - hx, cy + hy, cz - hz),
        (cx - hx, cy - hy, cz + hz), (cx + hx, cy - hy, cz + hz),
        (cx + hx, cy + hy, cz + hz), (cx - hx, cy + hy, cz + hz),
    ]
    vs = [part.bm.verts.new(Vector(g(*p))) for p in pts]
    quads = ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7))
    fs = [part.bm.faces.new(tuple(vs[i] for i in q)) for q in quads]
    part.paint(fs, slot, color)


def _iron_gusset_and_bolts(iron, x, y, z, lod=0, side_x=0.0):
    _box_raw(iron, "sluice_iron", (0.58, 0.52, 0.06), (x + side_x, y, z), C_IRON if (int(y) % 2 == 0) else C_IRON_DK)
    if lod == 0:
        for dx in (-0.18, 0.18):
            for dy in (-0.16, 0.16):
                _box_raw(iron, "sluice_iron", (0.065, 0.065, 0.09), (x + side_x + dx, y + dy, z), C_RUST)


def build_piece(kind, lod=0):
    """kind in ('left', 'middle', 'right'); lod in (0, 1, 2)."""
    fl.setup_flume_slots()
    suffix = "" if lod == 0 else f"_lod{lod}"
    name = f"bridge_lean_{kind}{suffix}"
    root = common.empty(name)
    v_wood = Part("VerticalPosts")     # `timber` slot -> vertical grain along posts!
    h_wood = Part("HorizontalBeams")   # `timber_beam` slot -> horizontal grain along rails & deck!
    iron = Part("TieIron")             # `sluice_iron` slot -> steel gussets & straps

    # Shared global-to-local post positions (every 6 m across [-12, +12]: -12, -6, 0, +6, +12)
    posts = {
        "left": (-4.0, 2.0),
        "middle": (0.0,),
        "right": (-2.0, 4.0),
    }[kind]
    torn_left = kind == "left"
    torn_right = kind == "right"

    # 1. Vertical posts (2 rows at z = -POST_Z, +POST_Z), ALL ending in long pale splinters at bottom!
    for pi, px in enumerate(posts):
        for zi, pz in enumerate((-POST_Z, POST_Z)):
            seed = pi * 17 + zi * 31 + len(kind) * 7
            # Knee break height staggered slightly (~0.9 - 1.9 m) so every post bottom is long sharp splinters
            break_y = 1.05 + 0.85 * hn(seed, 3, 5)
            # Outer torn post on left/right also snapped slightly uneven near top? Keep frame strong up to CAP_Y!
            _box_raw(v_wood, "timber", (POST_T, CAP_Y - break_y, POST_T), (px, 0.5 * (break_y + CAP_Y), pz),
                     C_SILVER if zi == 1 else C_SILVER_MID)
            n_sp = (6 if lod == 0 else (3 if lod == 1 else 1))
            _splinter_tip(v_wood, "timber", px, pz, break_y, 0.0, POST_T * 0.48, seed, n_shards=n_sp)

        # Horizontal side tie-struts & diagonal X cross-brace across the 2.4 m depth at each post bent
        if lod <= 1:
            for ri, ry in enumerate(RAIL_YS):
                _box_raw(h_wood, "timber_beam", (0.20, 0.24, HALF_D * 2.0 - 0.16), (px, ry, 0.0), C_SILVER_DK)
                if lod == 0 or ri % 2 == 0:
                    y_next = RAIL_YS[ri + 1] if ri + 1 < len(RAIL_YS) else CAP_Y
                    if (ri + pi) % 2 == 0:
                        gbeam(h_wood, "timber_beam", (px, ry + 0.1, -POST_Z), (px, y_next - 0.1, POST_Z), 0.18, C_SILVER_MID)
                    else:
                        gbeam(h_wood, "timber_beam", (px, ry + 0.1, POST_Z), (px, y_next - 0.1, -POST_Z), 0.18, C_SILVER_MID)

    # 2. Horizontal rails every 4.2 m (seam-flush at x = -4.0 / +4.0 where pieces join!)
    for ri, ry in enumerate(RAIL_YS):
        for zi, pz in enumerate((-POST_Z, POST_Z)):
            seed = ri * 13 + zi * 29 + ord(kind[0])
            x_l = -HALF_W if not torn_left else (-HALF_W + 0.25 + 0.45 * hn(seed, 1, 7))
            x_r = HALF_W if not torn_right else (HALF_W - 0.25 - 0.45 * hn(seed, 2, 11))
            if torn_left and ri == 0:
                x_l = -HALF_W + 1.15  # lower rail ripped shorter
            if torn_right and ri == 1:
                x_r = HALF_W - 1.25
            # Draw rail continuous flush across any joined seam
            if torn_left:
                _beam_broken_x(h_wood, "timber_beam", x_r, x_l, ry, pz, 0.28, 0.20, seed, lod=lod, side_sign=-1.0)
            elif torn_right:
                _beam_broken_x(h_wood, "timber_beam", x_l, x_r, ry, pz, 0.28, 0.20, seed, lod=lod, side_sign=1.0)
            else:
                _box_raw(h_wood, "timber_beam", (x_r - x_l, 0.28, 0.20), (0.5 * (x_l + x_r), ry, pz), C_SILVER_MID)
            # Riveted iron splice plates at every post-rail joint
            if lod <= 1:
                for px in posts:
                    _iron_gusset_and_bolts(iron, px, ry, pz + (0.14 if zi == 1 else -0.14), lod=lod)

    # 3. Heavy top cap stringer beams (flush across joined seams!)
    for zi, pz in enumerate((-POST_Z, POST_Z)):
        x_l = -HALF_W if not torn_left else -HALF_W + 0.35
        x_r = HALF_W if not torn_right else HALF_W - 0.35
        _box_raw(h_wood, "timber_beam", (x_r - x_l, 0.44, 0.42), (0.5 * (x_l + x_r), CAP_Y, pz), C_SILVER)
        # Iron tie straps at cap joints
        if lod <= 1:
            for px in posts:
                _iron_gusset_and_bolts(iron, px, CAP_Y, pz + (0.24 if zi == 1 else -0.24), lod=lod)

    # 4. One diagonal brace per bay (world bays between -12,-6,0,+6,+12)
    # Map world bay segments clipped cleanly into each piece's [-4, +4] local X
    world_bays = [(-12.0, -6.0), (-6.0, 0.0), (0.0, 6.0), (6.0, 12.0)]
    origin_x = {"left": -8.0, "middle": 0.0, "right": 8.0}[kind]
    levels = list(RAIL_YS) + [CAP_Y]
    for bi, (wx0, wx1) in enumerate(world_bays):
        for li in range(len(levels) - 1):
            y0, y1 = levels[li], levels[li + 1]
            if (bi + li) % 2 == 0:
                ax, ay, bx, by = wx0, y0, wx1, y1
            else:
                ax, ay, bx, by = wx0, y1, wx1, y0
            # Clip segment [ax, bx] to this piece's world interval [origin_x - 4, origin_x + 4]
            lo, hi = origin_x - HALF_W, origin_x + HALF_W
            t0 = max(0.0, (lo - ax) / (bx - ax))
            t1 = min(1.0, (hi - ax) / (bx - ax))
            if t1 - t0 < 0.04:
                continue
            p0 = (ax + (bx - ax) * t0 - origin_x, ay + (by - ay) * t0)
            p1 = (ax + (bx - ax) * t1 - origin_x, ay + (by - ay) * t1)
            for pz in (-POST_Z, POST_Z):
                gbeam(h_wood, "timber_beam", (p0[0], p0[1], pz), (p1[0], p1[1], pz), 0.19 if lod == 0 else 0.22,
                      C_SILVER_MID if pz > 0 else C_SILVER_DK)

    # Bottom bay diagonals hanging snapped from the y=4.2 rail toward torn post knees
    if lod == 0:
        for pi, px in enumerate(posts):
            for pz in (-POST_Z, POST_Z):
                dir_x = 1.0 if px < 0 else -1.0
                if (torn_left and px == -4.0) or (torn_right and px == 4.0):
                    continue
                end_x = max(-HALF_W + 0.2, min(HALF_W - 0.2, px + dir_x * 2.4))
                gbeam(h_wood, "timber_beam", (px, 4.15, pz), (end_x, 2.05, pz), 0.18, C_FRESH_EDGE)

    # 5. Top torn walkway deck: sticks out up to +1.3 m toward trough (z=+2.5) and -1.2 m away (z=-2.4)!
    # Crosswise cantilevered outrigger joists + ragged longitudinal/transverse deck planks
    n_joists = 5 if lod == 0 else (3 if lod == 1 else 2)
    for ji in range(n_joists):
        jx = -3.4 + 6.8 * ji / max(1, n_joists - 1)
        zb = -HALF_D - (0.95 + 0.25 * hn(ji, 3, ord(kind[0])))
        zf = HALF_D + (1.00 + 0.30 * hn(ji, 7, ord(kind[0])))
        _box_raw(h_wood, "timber_beam", (0.20, 0.24, zf - zb), (jx, CAP_Y + 0.26, 0.5 * (zb + zf)), C_SILVER_DK)
    # Continuous longitudinal deck stringers linking EVERY deck plank solidly onto the cap beams
    x_sl = -HALF_W if not torn_left else -HALF_W + 0.35
    x_sr = HALF_W if not torn_right else HALF_W - 0.35
    for sz_s in (-POST_Z, 0.0, POST_Z):
        _box_raw(h_wood, "timber_beam", (x_sr - x_sl, 0.24, 0.22), (0.5 * (x_sl + x_sr), CAP_Y + 0.28, sz_s), C_SILVER_DK)
    # Transverse deck planks across X with dramatic torn overhangs toward sky/trough!
    n_planks = 18 if lod == 0 else (10 if lod == 1 else 6)
    pw = (HALF_W * 2.0) / n_planks
    for i in range(n_planks):
        px = -HALF_W + (i + 0.5) * pw
        seed = i * 23 + ord(kind[0]) * 11
        # Leave a couple torn plank gaps near outer edges so sky shines straight through from below!
        if (torn_left and i in (0, 2)) or (torn_right and i in (n_planks - 1, n_planks - 3)):
            continue
        if lod == 0 and kind == "middle" and i in (6, 11):
            continue
        over_f = 0.65 + 0.65 * hn(seed, 5, 13)   # up to +1.30 m past z=+1.2 -> z=+2.50!
        over_b = 0.55 + 0.65 * hn(seed, 9, 17)   # up to -1.20 m past z=-1.2 -> z=-2.40!
        zb = -HALF_D - over_b
        zf = HALF_D + over_f
        pitch = (hn(seed, 4, 21) - 0.5) * (0.12 if (i % 4 == 0) else 0.03)
        yaw = (hn(seed, 8, 25) - 0.5) * 0.05
        _plank_torn_z(h_wood, "timber_beam", px, DECK_Y + (hn(seed, 2, 3) - 0.5) * 0.02,
                      zb, zf, pw * 0.86, 0.11, seed, lod=lod, yaw=yaw, pitch=pitch,
                      fresh_front=(over_f > 0.95), fresh_back=(over_b > 0.95))

    # Diagonal underside knee-braces supporting the overhanging deck (signature underside silhouette!)
    if lod <= 1:
        for ji in range(n_joists):
            jx = -3.4 + 6.8 * ji / max(1, n_joists - 1)
            gbeam(h_wood, "timber_beam", (jx, CAP_Y - 1.35, POST_Z), (jx, CAP_Y + 0.22, HALF_D + 0.95), 0.14, C_SILVER_MID)
            gbeam(h_wood, "timber_beam", (jx, CAP_Y - 1.35, -POST_Z), (jx, CAP_Y + 0.22, -HALF_D - 0.85), 0.14, C_SILVER_DK)

    # Note: do NOT overwrite pale C_FRESH break colors with wet darkening!
    for p_obj in (v_wood, h_wood, iron):
        bmesh.ops.recalc_face_normals(p_obj.bm, faces=p_obj.bm.faces[:])
        p_obj.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BRIDGE_LEAN_EXPORT {name}: tris={tris} draws={draws}")
    assert tris < 6000, f"{name} exceeded 6000 tris: {tris}"
    assert draws <= 3, f"{name} exceeded 3 draws: {draws}"
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst


def main():
    for kind in ("left", "middle", "right"):
        for lod in (0, 1, 2):
            build_piece(kind, lod=lod)


if __name__ == "__main__":
    main()
