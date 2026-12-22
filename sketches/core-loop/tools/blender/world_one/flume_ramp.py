"""World 1 Flume covered plank ramp pieces & trestles (branch t3/look-flume-ramp).

Old mine snow-shed / covered flume walkway climbing from the boarded gate (211, 381) to the
pump drum rim (222, 432). Models only — no park layout rows.

Coordinate convention (Godot Y-up):
  - X across, Y up, +Z in rolling direction.
  - Ramp pieces: origin (0, 0, 0) at middle of the rolling floor at the lower end (z = 0).
    Rolling floor 8.0 m wide (x in [-4.0, +4.0]), smooth top surface at y = 0.0.
    Underside: two longitudinal beams (x=+-2.45) and cross beams every 2.5 m across ALL LODs.
  - Camera clearance: paired posts stand OUTSIDE the 8 m floor (inner face x = +-4.16 m);
    door opening and all interior rafters/ties stay at y >= 7.35 m.
  - Outer walls, posts, trestle legs, and gates use the existing lighter weathered wood slot
    `canal_timber` (tint 2.06x in spillway_scenery.gd — no new material, no new shader).
    Shut gate boards are painted one step lighter than the surrounding mouth walls.
  - Trestles (ramp_trestle_4, _8, _12, _16): origin at TOP MIDDLE (0, 0, 0) sitting flush
    against the floor underside, 8.6 m wide at top, 4 battered legs, cross braces, sill beam
    at -H extending -1.5 m deeper into uneven ground (-H - 1.5).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_ramp.py
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, hn, g  # noqa: E402
import common  # noqa: E402
from mathutils import Vector  # noqa: E402

# Cross-section geometry
FLOOR_HALF = 4.0       # 8.0 m clear rolling floor (x in [-4, +4])
FLOOR_THICK = 0.42
POST_CENTER_X = 4.35   # inner face at 4.16 m (outside 8.0 m clear floor!)
POST_W = 0.38
POST_D = 0.38
DOOR_H = 7.35          # matches interior height so 6 m high trailing camera clears door cleanly!
EAVE_Y = 7.45          # >= 7.35 m clear interior height everywhere!
RIDGE_Y = 8.48         # shallow gable peak over rolling floor
ROOF_OVER = 0.55       # overhang beyond post outer edge
LEN_SEG = 10.0

# 24 deg bend arc radius (arc length = 24 deg * R = 10.05 m)
BEND_DEG = 24.0
BEND_R = 24.0

# Weathered silver-grey palette on `canal_timber` (2.06x lifted) so shaded exteriors stay legible!
# Gate boards are one full step brighter than surrounding wall siding for 100 m read.
C_GATE_BRIGHT = (1.00, 0.99, 0.95)
C_GATE_ALT = (0.92, 0.92, 0.89)
C_WALL_SUN = (0.86, 0.87, 0.86)
C_WALL_OUT = (0.74, 0.76, 0.77)
C_WALL_ALT = (0.64, 0.67, 0.69)
C_POST_SILVER = (0.76, 0.78, 0.79)
C_TRESTLE_LEG = (0.78, 0.80, 0.80)
C_BEAM_LIGHT = (0.96, 0.96, 0.93)
C_BEAM_MID = (0.82, 0.84, 0.84)
C_FLOOR_DRY = (0.92, 0.90, 0.86)
C_FLOOR_RUT = (0.58, 0.54, 0.50)
C_SILL = (0.70, 0.68, 0.65)
C_FRESH = (0.99, 0.93, 0.76)
C_IRON = (0.58, 0.62, 0.59)
C_IRON_DK = (0.36, 0.38, 0.38)
C_RUST = (0.58, 0.31, 0.19)


def _setup_slots():
    fl.setup_flume_slots()
    common.SLOTS["canal_timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    common.SLOTS["enamel"] = {"vc": True, "rough": 0.90, "metal": 0.0}


def _hull(part, slot, ring_a, ring_b, color):
    """Closed convex solid between two same-length rings in Godot space."""
    n = len(ring_a)
    va = [part.bm.verts.new(Vector(g(*p))) for p in ring_a]
    vb = [part.bm.verts.new(Vector(g(*p))) for p in ring_b]
    fs = [
        part.bm.faces.new(tuple(reversed(va))),
        part.bm.faces.new(tuple(vb)),
    ]
    for i in range(n):
        j = (i + 1) % n
        fs.append(part.bm.faces.new((va[i], va[j], vb[j], vb[i])))
    part.paint(fs, slot, color)


def _box_xf(part, slot, xf, x0, x1, y0, y1, z0, z1, color):
    ra = [xf(x0, y0, z0), xf(x1, y0, z0), xf(x1, y1, z0), xf(x0, y1, z0)]
    rb = [xf(x0, y0, z1), xf(x1, y0, z1), xf(x1, y1, z1), xf(x0, y1, z1)]
    _hull(part, slot, ra, rb, color)


def _beam_pts(part, slot, p0, p1, hw, hd, color):
    """Axis-general rectangular strut from p0 to p1 in Godot space (12 tris)."""
    dx, dy, dz = p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    if ln < 1e-4:
        return
    d = (dx / ln, dy / ln, dz / ln)
    ref = (0.0, 0.0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0.0, 0.0)
    ux = d[1] * ref[2] - d[2] * ref[1]
    uy = d[2] * ref[0] - d[0] * ref[2]
    uz = d[0] * ref[1] - d[1] * ref[0]
    ul = math.sqrt(ux * ux + uy * uy + uz * uz)
    u = (ux / ul * hw, uy / ul * hw, uz / ul * hw)
    vx = d[1] * u[2] - d[2] * u[1]
    vy = d[2] * u[0] - d[0] * u[2]
    vz = d[0] * u[1] - d[1] * u[0]
    vl = math.sqrt(vx * vx + vy * vy + vz * vz)
    v = (vx / vl * hd, vy / vl * hd, vz / vl * hd)

    def ring(pt):
        return [
            (pt[0] - u[0] - v[0], pt[1] - u[1] - v[1], pt[2] - u[2] - v[2]),
            (pt[0] + u[0] - v[0], pt[1] + u[1] - v[1], pt[2] + u[2] - v[2]),
            (pt[0] + u[0] + v[0], pt[1] + u[1] + v[1], pt[2] + u[2] + v[2]),
            (pt[0] - u[0] + v[0], pt[1] - u[1] + v[1], pt[2] - u[2] + v[2]),
        ]

    _hull(part, slot, ring(p0), ring(p1), color)


def _straight_xf(x, y, z):
    return (x, y, z)


def _bend_xf_factory(turn_sign=-1.0):
    """turn_sign=-1.0 turns RIGHT (-X when rolling +Z); +1.0 turns LEFT (+X)."""
    rad_total = math.radians(BEND_DEG)

    def xf(lx, ly, lz):
        t = lz / LEN_SEG
        th = t * rad_total
        ct, st = math.cos(th), math.sin(th)
        cx = turn_sign * BEND_R * (1.0 - ct)
        cz = BEND_R * st
        wx = cx + lx * ct
        wz = cz - turn_sign * lx * st
        return (wx, ly, wz)

    return xf


def _roof_y(abs_x):
    t = min(1.0, abs_x / (POST_CENTER_X + 0.25))
    return RIDGE_Y - (RIDGE_Y - EAVE_Y) * t


def _add_floor(h_wood, col_p, xf, length, n_segs, lod=0, exit_lip=False):
    """Smooth flat rolling floor (y=0.0) + two long beams + cross beams every 2.5 m on ALL LODs."""
    for i in range(n_segs):
        za = length * i / n_segs
        zb = length * (i + 1) / n_segs
        _box_xf(col_p, "enamel", xf, -FLOOR_HALF, FLOOR_HALF, -FLOOR_THICK, 0.0, za, zb, C_SILL)

    bands = [
        (-FLOOR_HALF, -2.05, C_FLOOR_DRY),
        (-2.05, -0.85, C_FLOOR_RUT),
        (-0.85, 0.85, C_FLOOR_DRY),
        (0.85, 2.05, C_FLOOR_RUT),
        (2.05, FLOOR_HALF, C_FLOOR_DRY),
    ]
    n_z = n_segs if lod <= 1 else max(1, n_segs // 2)
    for i in range(n_z):
        za = length * i / n_z
        zb = length * (i + 1) / n_z
        _box_xf(h_wood, "timber_beam", xf, -FLOOR_HALF - 0.55, FLOOR_HALF + 0.55, -FLOOR_THICK, -0.06, za, zb, C_SILL)
        for bx0, bx1, col in bands:
            if lod <= 1 or abs(bx1 - bx0) > 1.0:
                _box_xf(h_wood, "timber_beam", xf, bx0, bx1, -0.06, 0.0, za, zb, col)
    # Two heavy outer edge stringer beams
    for sg in (-1.0, 1.0):
        ex0, ex1 = sorted((sg * (FLOOR_HALF + 0.05), sg * (FLOOR_HALF + 0.58)))
        for i in range(n_z):
            za = length * i / n_z
            zb = length * (i + 1) / n_z
            _box_xf(h_wood, "timber_beam", xf, ex0, ex1, -0.58, 0.08, za, zb, C_BEAM_MID)

    # UNDERSIDE STRUCTURE (ALL LODs): 2 heavy longitudinal beams + cross beams every 2.5 m!
    for lx in (-2.45, 2.45):
        for i in range(n_z):
            za = length * i / n_z
            zb = length * (i + 1) / n_z
            _box_xf(h_wood, "timber_beam", xf, lx - 0.22, lx + 0.22, -0.98, -0.38, za, zb, C_BEAM_MID)
    for cz in (0.19, 2.5, 5.0, 7.5, length - 0.19):
        _box_xf(h_wood, "timber_beam", xf, -FLOOR_HALF - 0.52, FLOOR_HALF + 0.52, -0.82, -0.38, cz - 0.19, cz + 0.19, C_BEAM_LIGHT)

    # Torn exit overhanging plank tips outside/below rolling lip (left +X shorter for pump sightline)
    if exit_lip and lod <= 1:
        for sg in (-1.0, 1.0):
            over = 1.35 if sg < 0 else 0.70
            _box_xf(h_wood, "timber_beam", xf, sg * (FLOOR_HALF + 0.12) - 0.22, sg * (FLOOR_HALF + 0.12) + 0.22,
                    -0.38, -0.04, length, length + over, C_FRESH)
        for ox in (-3.2, -1.6, 0.2, 1.8, 3.1):
            ln = 0.45 + 0.65 * hn(int((ox + 5) * 10), 7, 19)
            _box_xf(h_wood, "timber_beam", xf, ox - 0.22, ox + 0.22, -0.34, -0.08, length, length + ln, C_FRESH)


def _add_hook(iron, xf, x, y, z, side_sign=1.0):
    """Small forged iron J-hook (no lamp!) mounted on an inside bend post for an oil can."""
    px = x - side_sign * 0.19
    _box_xf(iron, "sluice_iron", xf, px - 0.02, px + 0.02, y - 0.10, y + 0.10, z - 0.08, z + 0.08, C_IRON_DK)
    _box_xf(iron, "sluice_iron", xf, px - side_sign * 0.18, px, y - 0.03, y + 0.03, z - 0.03, z + 0.03, C_IRON)
    _box_xf(iron, "sluice_iron", xf, px - side_sign * 0.20, px - side_sign * 0.14, y - 0.03, y + 0.16, z - 0.03, z + 0.03, C_RUST)


def _add_bent_frame(v_wood, h_wood, iron, xf, z, height_l=EAVE_Y, height_r=EAVE_Y, has_roof=True, lod=0, strap=True):
    """One pair of heavy `canal_timber` posts OUTSIDE the 8 m floor, overhead rafters (y >= 7.35 m), iron straps."""
    hw = POST_W * 0.5
    hd = POST_D * 0.5
    for sg, h_top in ((1.0, height_l), (-1.0, height_r)):
        px = sg * POST_CENTER_X
        _box_xf(v_wood, "canal_timber", xf, px - hw, px + hw, -0.42, h_top, z - hd, z + hd, C_POST_SILVER if sg > 0 else C_WALL_ALT)
        if strap and lod == 0 and h_top > 3.0:
            _box_xf(iron, "sluice_iron", xf, px - hw - 0.02, px + hw + 0.02, 0.25, 0.55, z - hd - 0.02, z + hd + 0.02, C_IRON_DK)
            _box_xf(iron, "sluice_iron", xf, px - hw - 0.02, px + hw + 0.02, h_top - 0.65, h_top - 0.35, z - hd - 0.02, z + hd + 0.02, C_IRON)

    if has_roof:
        _box_xf(h_wood, "timber_beam", xf, -POST_CENTER_X - hw, POST_CENTER_X + hw, EAVE_Y - 0.10, EAVE_Y + 0.24, z - 0.14, z + 0.14, C_BEAM_MID)
        for sg in (-1.0, 1.0):
            ra = [
                xf(0.0, RIDGE_Y - 0.18, z - 0.14),
                xf(sg * (POST_CENTER_X + ROOF_OVER), EAVE_Y - 0.14, z - 0.14),
                xf(sg * (POST_CENTER_X + ROOF_OVER), EAVE_Y + 0.16, z - 0.14),
                xf(0.0, RIDGE_Y + 0.12, z - 0.14),
            ]
            rb = [
                xf(0.0, RIDGE_Y - 0.18, z + 0.14),
                xf(sg * (POST_CENTER_X + ROOF_OVER), EAVE_Y - 0.14, z + 0.14),
                xf(sg * (POST_CENTER_X + ROOF_OVER), EAVE_Y + 0.16, z + 0.14),
                xf(0.0, RIDGE_Y + 0.12, z + 0.14),
            ]
            _hull(h_wood, "timber_beam", ra, rb, C_BEAM_LIGHT)
        if lod == 0:
            _box_xf(iron, "sluice_iron", xf, -0.35, 0.35, RIDGE_Y - 0.22, RIDGE_Y + 0.16, z - 0.17, z + 0.17, C_IRON)
            for sg in (-1.0, 1.0):
                px = sg * (POST_CENTER_X - hw)
                kx = sg * (POST_CENTER_X - 0.95)
                ra = [xf(px, EAVE_Y - 0.95, z - 0.10), xf(px, EAVE_Y - 0.65, z - 0.10),
                      xf(kx, EAVE_Y - 0.08, z - 0.10), xf(kx - sg * 0.28, EAVE_Y - 0.08, z - 0.10)]
                rb = [xf(px, EAVE_Y - 0.95, z + 0.10), xf(px, EAVE_Y - 0.65, z + 0.10),
                      xf(kx, EAVE_Y - 0.08, z + 0.10), xf(kx - sg * 0.28, EAVE_Y - 0.08, z + 0.10)]
                _hull(h_wood, "timber_beam", ra, rb, C_BEAM_MID)


def _add_walls_and_roof(v_wood, h_wood, col_p, xf, length, n_segs, seed, lod=0, mode="normal"):
    """Lighter weathered silver-grey vertical siding (`canal_timber`) + striped slatted roof."""
    for i in range(n_segs):
        za = length * i / n_segs
        zb = length * (i + 1) / n_segs
        if mode == "exit":
            wl = 1.35 if za >= 3.0 else EAVE_Y
            wr = 2.6 if za >= 6.5 else EAVE_Y
            _box_xf(col_p, "enamel", xf, FLOOR_HALF + 0.18, FLOOR_HALF + 0.56, 0.0, wl, za, zb, C_SILL)
            _box_xf(col_p, "enamel", xf, -FLOOR_HALF - 0.56, -FLOOR_HALF - 0.18, 0.0, wr, za, zb, C_SILL)
            if za < 3.0:
                _box_xf(col_p, "enamel", xf, -POST_CENTER_X - 0.3, POST_CENTER_X + 0.3, EAVE_Y + 0.12, EAVE_Y + 0.42, za, zb, C_SILL)
        else:
            _box_xf(col_p, "enamel", xf, FLOOR_HALF + 0.18, FLOOR_HALF + 0.56, 0.0, EAVE_Y, za, zb, C_SILL)
            _box_xf(col_p, "enamel", xf, -FLOOR_HALF - 0.56, -FLOOR_HALF - 0.18, 0.0, EAVE_Y, za, zb, C_SILL)
            _box_xf(col_p, "enamel", xf, -POST_CENTER_X - 0.3, POST_CENTER_X + 0.3, EAVE_Y + 0.12, EAVE_Y + 0.42, za, zb, C_SILL)

    girt_ys = (0.35, 1.8, 4.4, EAVE_Y - 0.15) if lod == 0 else (0.35, EAVE_Y - 0.15)
    for gy in girt_ys:
        for sg in (-1.0, 1.0):
            gx0, gx1 = sorted((sg * (POST_CENTER_X + 0.12), sg * (POST_CENTER_X + 0.28)))
            z_end = length
            if mode == "exit":
                z_end = 3.2 if (sg > 0 and gy > 2.2) else (7.0 if (sg < 0 and gy > 4.0) else length)
            for i in range(n_segs):
                za = length * i / n_segs
                zb = min(z_end, length * (i + 1) / n_segs)
                if zb <= za + 0.05:
                    continue
                _box_xf(h_wood, "timber_beam", xf, gx0, gx1, gy - 0.10, gy + 0.10, za, zb, C_BEAM_MID)

    # Vertical siding planks on `canal_timber` (brighter weathered silver-grey even in shade!)
    n_boards = 16 if lod == 0 else (8 if lod == 1 else 4)
    bw = length / n_boards
    for sg in (-1.0, 1.0):
        ox0, ox1 = sorted((sg * (POST_CENTER_X + 0.24), sg * (POST_CENTER_X + 0.35)))
        for bi in range(n_boards):
            za = bi * bw + 0.02
            zb = (bi + 1) * bw - 0.02
            zm = 0.5 * (za + zb)
            hval = hn(seed + bi * 3, 1 if sg > 0 else 2, 17)
            if mode != "exit" and hval > 0.84 and bi not in (0, n_boards - 1):
                continue
            top_h = EAVE_Y - (0.35 if (hval > 0.68 and lod == 0) else 0.0)
            col = C_WALL_SUN if bi % 4 == 0 else (C_WALL_OUT if bi % 2 == 0 else C_WALL_ALT)
            if mode == "exit":
                if sg > 0:
                    if zm > 3.2:
                        top_h = 0.95 + 0.65 * hn(bi, 5, 23)
                        col = C_FRESH if zm > 4.2 else C_WALL_OUT
                    elif zm > 1.8:
                        top_h = 3.2 + 2.4 * hn(bi, 7, 29)
                        col = C_FRESH
                else:
                    if zm > 7.4:
                        top_h = 1.9 + 1.8 * hn(bi, 9, 31)
                        col = C_FRESH
                    elif zm > 5.0:
                        top_h = 4.6 + 2.5 * hn(bi, 11, 37)
                        col = C_FRESH
            _box_xf(v_wood, "canal_timber", xf, ox0, ox1, 0.04, top_h, za, zb, col)

    # Longitudinal roof purlins (ridge + mid-slope) tying every roof slat down across ALL LODs
    z_purlin_r = 3.5 if mode == "exit" else length
    z_purlin_l = 2.5 if mode == "exit" else length
    for i in range(n_segs):
        za = length * i / n_segs
        zb = length * (i + 1) / n_segs
        if za < z_purlin_r:
            zr = min(z_purlin_r, zb)
            _box_xf(h_wood, "timber_beam", xf, -0.14, 0.14, RIDGE_Y + 0.02, RIDGE_Y + 0.18, za, zr, C_BEAM_MID)
            _box_xf(h_wood, "timber_beam", xf, -2.55, -2.25, _roof_y(2.4) + 0.02, _roof_y(2.4) + 0.18, za, zr, C_BEAM_MID)
        if za < z_purlin_l:
            zl = min(z_purlin_l, zb)
            _box_xf(h_wood, "timber_beam", xf, 2.25, 2.55, _roof_y(2.4) + 0.02, _roof_y(2.4) + 0.18, za, zl, C_BEAM_MID)

    # Slatted gable roof with sun-stripe gaps
    n_slats = 10 if lod <= 1 else 5
    sw = length / n_slats
    for si in range(n_slats):
        za = si * sw + 0.03
        zb = (si + 1) * sw - 0.03
        zm = 0.5 * (za + zb)
        if mode == "exit":
            if zm > 3.6:
                continue
        else:
            if si in (2, 3, 6, 7) and mode != "mouth":
                continue
            if mode == "mouth" and si in (3, 4, 8):
                continue
        for sg in (-1.0, 1.0):
            if mode == "exit" and sg > 0 and zm > 2.2:
                continue
            x_out = sg * (POST_CENTER_X + ROOF_OVER + 0.15)
            y_out = EAVE_Y + 0.16
            col = C_FRESH if (mode == "exit" and zm > 2.0) else (C_BEAM_LIGHT if si % 2 == 0 else C_BEAM_MID)
            ra = [xf(0.0, RIDGE_Y + 0.12, za), xf(x_out, y_out, za), xf(x_out, y_out + 0.13, za), xf(0.0, RIDGE_Y + 0.25, za)]
            rb = [xf(0.0, RIDGE_Y + 0.12, zb), xf(x_out, y_out, zb), xf(x_out, y_out + 0.13, zb), xf(0.0, RIDGE_Y + 0.25, zb)]
            _hull(h_wood, "timber_beam", ra, rb, col)


def _add_mouth_portal(v_wood, h_wood, iron, col_p, xf, lod=0):
    """Frame the 8.0 x 7.35 m clear gate opening at z=0 (header underside sits flush at DOOR_H=7.35 m!)."""
    for sg in (-1.0, 1.0):
        jx0, jx1 = sorted((sg * FLOOR_HALF, sg * (POST_CENTER_X + 0.35)))
        _box_xf(v_wood, "canal_timber", xf, jx0, jx1, -0.42, EAVE_Y + 0.15, 0.0, 0.48, C_WALL_OUT)
        _box_xf(col_p, "enamel", xf, jx0, jx1, 0.0, EAVE_Y, 0.0, 0.45, C_SILL)
    # Header beam sits strictly at y = DOOR_H (7.35 m) .. 7.72 m -> zero lintel clipping for 6 m trailing camera!
    _box_xf(h_wood, "timber_beam", xf, -POST_CENTER_X - 0.35, POST_CENTER_X + 0.35, DOOR_H, DOOR_H + 0.37, 0.0, 0.48, C_BEAM_LIGHT)
    _box_xf(col_p, "enamel", xf, -FLOOR_HALF, FLOOR_HALF, DOOR_H, DOOR_H + 0.37, 0.0, 0.45, C_SILL)
    # Gable triangle apron above header closing up to RIDGE_Y
    ra = [xf(-POST_CENTER_X - 0.35, DOOR_H + 0.32, 0.02), xf(POST_CENTER_X + 0.35, DOOR_H + 0.32, 0.02),
          xf(0.0, RIDGE_Y + 0.22, 0.02)]
    rb = [(p[0], p[1], 0.38) for p in ra]
    _hull(h_wood, "timber_beam", ra, rb, C_BEAM_MID)
    if lod == 0:
        for sg in (-1.0, 1.0):
            _box_xf(iron, "sluice_iron", xf, sg * 3.85 - 0.22, sg * 3.85 + 0.22, DOOR_H - 0.04, DOOR_H + 0.42, -0.02, 0.50, C_IRON)


def _export(root, name, max_tris=4000, max_draws=3):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH" and not o.name.endswith("-col-col"))
    print(f"RAMP_EXPORT {name}: tris={tris} draws={draws}")
    assert tris <= max_tris, f"{name} exceeded {max_tris} tris: {tris}"
    assert draws <= max_draws, f"{name} exceeded {max_draws} draws: {draws}"
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)


def build_section(name, xf, mode="normal", hook=False, lod=0):
    _setup_slots()
    suffix = "" if lod == 0 else f"_lod{lod}"
    full_name = f"{name}{suffix}"
    root = common.empty(full_name)
    v_wood = Part("RampPosts")
    h_wood = Part("RampBeams")
    iron = Part("RampIron")
    col_p = Part(name + "-col-col")

    n_segs = 5 if ("bend" in name) else 2
    _add_floor(h_wood, col_p, xf, LEN_SEG, n_segs, lod=lod, exit_lip=(mode == "exit"))
    _add_walls_and_roof(v_wood, h_wood, col_p, xf, LEN_SEG, n_segs, seed=len(name) * 13, lod=lod, mode=mode)

    bent_zs = (0.25, 3.5, 6.75, 9.75) if lod == 0 else (0.25, 5.0, 9.75)
    for bz in bent_zs:
        if mode == "exit":
            hl = EAVE_Y if bz < 2.2 else (2.4 if bz < 4.5 else 1.25)
            hr = EAVE_Y if bz < 5.5 else (4.6 if bz < 7.8 else 2.2)
            _add_bent_frame(v_wood, h_wood, iron, xf, bz, height_l=hl, height_r=hr, has_roof=(bz < 3.0), lod=lod)
        else:
            _add_bent_frame(v_wood, h_wood, iron, xf, bz, has_roof=True, lod=lod)

    if mode == "mouth":
        _add_mouth_portal(v_wood, h_wood, iron, col_p, xf, lod=lod)
    if hook and lod <= 1:
        _add_hook(iron, xf, POST_CENTER_X, 2.15, 5.0, side_sign=1.0)

    for p_obj in (v_wood, h_wood, iron):
        if len(p_obj.bm.verts) == 0:
            continue
        bmesh.ops.recalc_face_normals(p_obj.bm, faces=p_obj.bm.faces[:])
        p_obj.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    if lod == 0:
        bmesh.ops.recalc_face_normals(col_p.bm, faces=col_p.bm.faces[:])
        col_p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export(root, full_name, max_tris=4000, max_draws=3)


def _add_gate_leaf(v_wood, h_wood, iron, x0, x1, hinge_x, pivot_origin=0.0, lod=0):
    """Build one 4.0 x 7.35 m boarded gate leaf on `canal_timber` — one step lighter than the wall!"""
    def lxf(x, y, z):
        return (x - pivot_origin, y, z)

    w = abs(x1 - x0)
    n_planks = 9 if lod == 0 else (5 if lod == 1 else 3)
    pw = w / n_planks
    for i in range(n_planks):
        px0 = x0 + i * pw + 0.015
        px1 = x0 + (i + 1) * pw - 0.015
        col = C_GATE_BRIGHT if i % 2 == 0 else C_GATE_ALT
        _box_xf(v_wood, "canal_timber", lxf, px0, px1, 0.0, DOOR_H, -0.07, 0.07, col)
    # Crosswise nailed ledger rails (top, mid, bottom) + diagonal Z-brace
    for ry in (0.75, 3.65, DOOR_H - 0.75):
        _box_xf(h_wood, "timber_beam", lxf, x0 + 0.08, x1 - 0.08, ry - 0.19, ry + 0.19, -0.17, 0.17, C_BEAM_LIGHT)
    xa, xb = x0 + 0.25, x1 - 0.25
    if hinge_x > x0:
        xa, xb = x1 - 0.25, x0 + 0.25
    ra = [lxf(xa, 0.95, -0.16), lxf(xa, 1.30, -0.16), lxf(xb, DOOR_H - 0.95, -0.16), lxf(xb, DOOR_H - 1.30, -0.16)]
    rb = [(p[0], p[1], 0.16) for p in ra]
    _hull(h_wood, "timber_beam", ra, rb, C_BEAM_MID)
    # Forged iron strap hinges anchored toward hinge_x
    sg = 1.0 if hinge_x < 0.5 * (x0 + x1) else -1.0
    for hy in (1.35, DOOR_H - 1.35):
        hx0, hx1 = sorted((hinge_x - sg * 0.05, hinge_x + sg * 1.50))
        _box_xf(iron, "sluice_iron", lxf, hx0, hx1, hy - 0.13, hy + 0.13, -0.20, 0.20, C_IRON_DK)
        _box_xf(iron, "sluice_iron", lxf, hinge_x - 0.09, hinge_x + 0.09, hy - 0.22, hy + 0.22, -0.22, 0.22, C_IRON)


def build_gate_shut(lod=0):
    _setup_slots()
    suffix = "" if lod == 0 else f"_lod{lod}"
    full_name = f"ramp_gate_shut{suffix}"
    root = common.empty(full_name)
    v_wood = Part("GatePlanks")
    h_wood = Part("GateRails")
    iron = Part("GateIron")
    col_p = Part("ramp_gate_shut-col-col")
    _add_gate_leaf(v_wood, h_wood, iron, 0.02, 4.0, 4.0, pivot_origin=0.0, lod=lod)
    _add_gate_leaf(v_wood, h_wood, iron, -4.0, -0.02, -4.0, pivot_origin=0.0, lod=lod)
    # Crosswise locking planks across the middle seam proving it is boarded shut
    _box_xf(h_wood, "timber_beam", _straight_xf, -3.9, 3.9, 2.75, 3.12, -0.24, -0.14, C_FRESH)
    _box_xf(h_wood, "timber_beam", _straight_xf, -3.9, 3.9, 4.35, 4.72, 0.14, 0.24, C_FRESH)
    _box_xf(col_p, "enamel", _straight_xf, -4.0, 4.0, 0.0, DOOR_H, -0.20, 0.20, C_SILL)
    for p_obj in (v_wood, h_wood, iron):
        bmesh.ops.recalc_face_normals(p_obj.bm, faces=p_obj.bm.faces[:])
        p_obj.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    if lod == 0:
        bmesh.ops.recalc_face_normals(col_p.bm, faces=col_p.bm.faces[:])
        col_p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export(root, full_name, max_tris=4000, max_draws=3)


def build_gate_leaves(lod=0):
    """Separate Leaf_L (hinge at x=+4.0) and Leaf_R (hinge at x=-4.0) pivot nodes, 8 x 7.35 m."""
    _setup_slots()
    suffix = "" if lod == 0 else f"_lod{lod}"
    full_name = f"ramp_gate_leaves{suffix}"
    root = common.empty(full_name)
    for node_name, x0, x1, hinge_x in (("Leaf_L", 0.03, 4.0, 4.0), ("Leaf_R", -4.0, -0.03, -4.0)):
        pivot = common.empty(node_name, g(hinge_x, 0.0, 0.0), root)
        v_wood = Part(node_name + "_Planks")
        h_wood = Part(node_name + "_Rails")
        iron = Part(node_name + "_Iron")
        _add_gate_leaf(v_wood, h_wood, iron, x0, x1, hinge_x, pivot_origin=hinge_x, lod=lod)
        for p_obj in (v_wood, h_wood, iron):
            bmesh.ops.recalc_face_normals(p_obj.bm, faces=p_obj.bm.faces[:])
            obj = p_obj.to_object(origin=(0.0, 0.0, 0.0), parent=pivot)
            obj.matrix_parent_inverse.identity()
            obj.location = (0.0, 0.0, 0.0)
    _export(root, full_name, max_tris=4000, max_draws=6)


def build_trestle(height_m, lod=0):
    """Timber bent trestle: origin at TOP MIDDLE (0, 0, 0), 8.6 m wide at top, battered legs,
    cross braces, and a sill beam extending -1.5 m deeper below -H for uneven canyon ground!"""
    _setup_slots()
    suffix = "" if lod == 0 else f"_lod{lod}"
    base_name = f"ramp_trestle_{height_m}"
    full_name = f"{base_name}{suffix}"
    root = common.empty(full_name)
    v_wood = Part("TrestleLegs")
    h_wood = Part("TrestleBraces")
    iron = Part("TrestleIron")
    col_p = Part(base_name + "-col-col")

    half_top = 4.30          # 8.6 m wide at top
    leg_xs = (-4.05, -1.55, 1.55, 4.05)
    batters = (-0.17, -0.06, 0.06, 0.17)  # outward batter leaning cleanly down!
    y_bot = -float(height_m)
    y_skirt = y_bot - 1.50   # buried sill extension for uneven terrain (no floating gap!)

    # Heavy cap beam at y = -0.52 .. 0.0 (origin sits flush at top middle y = 0.0!)
    _box_xf(h_wood, "timber_beam", _straight_xf, -half_top, half_top, -0.54, 0.0, -0.34, 0.34, C_BEAM_LIGHT)
    # 4 battered heavy legs running from cap beam down into buried sill skirt
    for lx, bat in zip(leg_xs, batters):
        bx = lx + bat * height_m
        bx_s = lx + bat * (height_m + 1.50)
        _beam_pts(v_wood, "canal_timber", (lx, -0.25, 0.0), (bx_s, y_skirt, 0.0), 0.22, 0.24, C_TRESTLE_LEG)
        if lod == 0:
            # Top iron collar strap under cap beam
            _box_xf(iron, "sluice_iron", _straight_xf, lx - 0.26, lx + 0.26, -0.78, -0.46, -0.28, 0.28, C_IRON)

    # Horizontal cross girts & X-bracing every ~4 m story height
    n_bays = max(1, int(round(height_m / 4.0)))
    for bi in range(n_bays):
        ya = -height_m * bi / n_bays - (0.35 if bi == 0 else 0.0)
        yb = -height_m * (bi + 1) / n_bays
        xa_l = leg_xs[0] + batters[0] * (-ya)
        xa_r = leg_xs[3] + batters[3] * (-ya)
        xb_l = leg_xs[0] + batters[0] * (-yb)
        xb_r = leg_xs[3] + batters[3] * (-yb)
        # Mid horizontal girt beam (all stories except very bottom which gets the heavy sill)
        if bi < n_bays - 1:
            _box_xf(h_wood, "timber_beam", _straight_xf, xb_l - 0.15, xb_r + 0.15, yb - 0.16, yb + 0.16, -0.30, 0.30, C_BEAM_MID)
        # Bold X cross-braces on both front (+Z) and back (-Z) faces
        if lod <= 1 or bi % 2 == 0:
            for sz_b in (-0.28, 0.28):
                _beam_pts(h_wood, "timber_beam", (xa_l, ya, sz_b), (xb_r, yb, sz_b), 0.11, 0.09, C_BEAM_LIGHT)
                _beam_pts(h_wood, "timber_beam", (xa_r, ya, sz_b), (xb_l, yb, sz_b), 0.11, 0.09, C_BEAM_MID)

    # Heavy sill beam at y = -H + 0.15 .. -H - 1.50 (buried 1.5 m into uneven canyon ground!)
    foot_l = leg_xs[0] + batters[0] * (height_m + 1.50) - 0.45
    foot_r = leg_xs[3] + batters[3] * (height_m + 1.50) + 0.45
    _box_xf(h_wood, "timber_beam", _straight_xf, foot_l, foot_r, y_skirt, y_bot + 0.18, -0.44, 0.44, C_SILL)

    # Simple trapezoidal solid collider matching top width down to ground level (-H)
    bot_c_l = leg_xs[0] + batters[0] * height_m - 0.25
    bot_c_r = leg_xs[3] + batters[3] * height_m + 0.25
    _hull(col_p, "enamel",
          [(-half_top, 0.0, -0.34), (half_top, 0.0, -0.34), (bot_c_r, y_bot, -0.34), (bot_c_l, y_bot, -0.34)],
          [(-half_top, 0.0, 0.34), (half_top, 0.0, 0.34), (bot_c_r, y_bot, 0.34), (bot_c_l, y_bot, 0.34)],
          C_SILL)

    for p_obj in (v_wood, h_wood, iron):
        if len(p_obj.bm.verts) == 0:
            continue
        bmesh.ops.recalc_face_normals(p_obj.bm, faces=p_obj.bm.faces[:])
        p_obj.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    if lod == 0:
        bmesh.ops.recalc_face_normals(col_p.bm, faces=col_p.bm.faces[:])
        col_p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export(root, full_name, max_tris=4000, max_draws=3)


def main():
    for lod in (0, 1, 2):
        build_section("ramp_cover_straight", _straight_xf, mode="normal", hook=False, lod=lod)
        build_section("ramp_cover_bend", _bend_xf_factory(-1.0), mode="normal", hook=True, lod=lod)
        build_section("ramp_cover_bend_l", _bend_xf_factory(1.0), mode="normal", hook=True, lod=lod)
        build_section("ramp_cover_mouth", _straight_xf, mode="mouth", hook=False, lod=lod)
        build_section("ramp_cover_exit", _straight_xf, mode="exit", hook=False, lod=lod)
        build_gate_shut(lod=lod)
        build_gate_leaves(lod=lod)
        for h in (4, 8, 12, 16):
            build_trestle(h, lod=lod)


if __name__ == "__main__":
    main()
