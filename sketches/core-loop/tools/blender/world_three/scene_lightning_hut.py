"""World 3 scene: w3_lightning_hut (timber-and-tarred-canvas hut on unequal posts).

World 3 rule: stone stands on stone; whatever sits on hanging cloth is
timber and cloth. Low squat hut (3.0 x 2.5 m) built of upright silver-grey
boards with visible vertical gaps, roofed with dark tarred canvas stretched
over curved bent poles and lashed down with ropes to iron deck pegs.
No stone walls, no sod, no gable temple.

Stands on a level timber deck carried by short unequal lashed-and-pegged
posts over the sloped grey sailcloth terrace south of Needle Yard in the
Crown. The half-open doorway spills steady warm amber light (never red)
out across the bench, jars, boots, glove, and sloped cloth, with warm
slats glowing through the gaps between upright boards. One bent burnt-black
iron lightning rod rises off the bent-pole roof, cable over glazed ceramic
insulators through the wall.

Node contract:
  - Base       (ash_spar, ash_beam, canvas)
  - Lamp       (lamp — steady warm amber interior light + door gap + board slits)
  - Hit_bell   (cast_bronze) -> pivot at bell hook (0.76, 1.56, 1.38), axis X
  - Hit_spool  (cast_bronze) -> pivot at spool axle (-0.98, 0.96, 1.66), axis X

Outputs:
  assets/models/world_three/w3_lightning_hut.glb
  assets/models/world_three/w3_lightning_hut_lod1.glb
  assets/models/world_three/w3_lightning_hut_lod2.glb
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402

C_BOARD_A = (0.64, 0.61, 0.56)       # silver-grey weathered vertical board
C_BOARD_B = (0.54, 0.52, 0.48)       # slightly darker weathered board
C_BOARD_C = (0.70, 0.66, 0.60)       # sun-bleached pale board
C_TAR_CANVAS = (0.21, 0.20, 0.19)    # dark tarred canvas roof
C_TAR_EDGE = (0.28, 0.26, 0.24)      # frayed tarred hem
C_IRON_BURNT = (0.13, 0.13, 0.14)    # bent rod, pegs, brackets
C_INSULATOR = (0.48, 0.34, 0.22)     # glazed brown ceramic insulator
C_BRASS = (0.86, 0.72, 0.38)         # bell, spark balls, jar caps
C_COPPER = (0.78, 0.44, 0.28)        # copper wire spool
C_GLASS = (0.82, 0.88, 0.84)         # cloudy thick glass jar (~1/3 larger)
C_RUBBER = (0.14, 0.14, 0.15)        # thick matte rubber boots (~1/3 larger)
C_GLOVE = (0.56, 0.44, 0.32)         # single work glove (~1/3 larger)
C_HEMP = (0.90, 0.81, 0.64)          # warm straw hemp lashings & roof tie ropes
C_AMBER = (1.00, 0.76, 0.32)         # steady warm amber oil lamp (never red)

BELL_PIVOT = (1.12, 1.56, 1.38)
SPOOL_PIVOT = (-0.98, 0.96, 1.66)


def _add_post_platform_and_steps(p):
    """Level timber deck on short unequal lashed-and-pegged posts (tilted cloth)."""
    cbox(p, "ash_beam", (3.64, 0.16, 3.82), (0.0, 0.02, 0.34), w3.C_HD_WOOD_LT, ch=0.022)
    for sz in (-1.38, 2.02):
        cbox(p, "ash_beam", (3.58, 0.18, 0.18), (0.0, -0.10, sz), w3.C_HD_WOOD_DK, ch=0.018)
    for sx in (-1.66, 0.0, 1.66):
        cbox(p, "ash_beam", (0.18, 0.18, 3.68), (sx, -0.10, 0.34), w3.C_HD_WOOD_DK, ch=0.018)

    post_specs = [
        (-1.64, -1.36, -1.52),
        (0.0,   -1.36, -1.52),
        (1.64,  -1.36, -1.52),
        (-1.64,  1.96, -1.52),
        (0.0,    1.96, -1.52),
        (1.64,   1.96, -1.52),
    ]
    for px, pz, bot_y in post_specs:
        h = 0.02 - bot_y
        cbox(p, "ash_spar", (0.20, h, 0.20), (px, bot_y + h * 0.5, pz), w3.C_HD_WOOD, ch=0.02)
        pad_y = -1.10 if px < -0.5 else (-0.82 if px < 0.5 else -0.56)
        cbox(p, "ash_beam", (0.40, 0.09, 0.40), (px, pad_y, pz), w3.C_HD_WOOD_DK, ch=0.015)
        ring_g(p, "canvas", 0.11, 0.15, 0.08, segs=8, at=(px, -0.18, pz), color=C_HEMP)
        ring_g(p, "canvas", 0.11, 0.15, 0.06, segs=8, at=(px, -0.28, pz), color=C_HEMP)

    # Diagonal cross-braces
    gbeam(p, "ash_beam", (-1.60, -0.96, 1.96), (-0.04, -0.16, 1.96), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (0.04, -0.86, 1.96), (1.60, -0.16, 1.96), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (-1.64, -0.96, -1.32), (-1.64, -0.16, 1.92), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (1.64, -0.64, -1.32), (1.64, -0.16, 1.92), 0.075, w3.C_HD_WOOD_DK)

    # Two broad timber steps facing the approach (+Z), legs grounded to -1.52 m
    for sy, sz in ((-0.22, 2.40), (-0.50, 2.78)):
        cbox(p, "ash_beam", (1.28, 0.08, 0.34), (0.0, sy, sz), w3.C_HD_WOOD_LT, ch=0.015)
        for sx in (-0.52, 0.52):
            sh = sy - (-1.52)
            cbox(p, "ash_spar", (0.12, sh, 0.12), (sx, -1.52 + sh * 0.5, sz), w3.C_HD_WOOD_DK, ch=0.012)


def _board_col(idx):
    return (C_BOARD_A, C_BOARD_B, C_BOARD_C)[idx % 3]


def _paint_quad_grid(p, slot, x0, x1, y0, y1, z_front, z_back, nx, ny, color_fn):
    """Closed manifold grid slab with smooth per-vertex color interpolation for lamp depth."""
    fg, bg = [], []
    if slot not in p.slots:
        p.slots.append(slot)
    slot_i = p.slots.index(slot)
    for j in range(ny + 1):
        tv = j / float(ny)
        y = y0 + (y1 - y0) * tv
        rf, rb = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            x = x0 + (x1 - x0) * tu
            rf.append(p.bm.verts.new(w3.g(x, y, z_front)))
            rb.append(p.bm.verts.new(w3.g(x, y, z_back)))
        fg.append(rf)
        bg.append(rb)
    faces = []
    for j in range(ny):
        for i in range(nx):
            faces.append(p.bm.faces.new((fg[j][i], fg[j][i + 1], fg[j + 1][i + 1], fg[j + 1][i])))
            faces.append(p.bm.faces.new((bg[j][i + 1], bg[j][i], bg[j + 1][i], bg[j + 1][i + 1])))
    for i in range(nx):
        faces.append(p.bm.faces.new((bg[0][i], bg[0][i + 1], fg[0][i + 1], fg[0][i])))
        faces.append(p.bm.faces.new((fg[ny][i], fg[ny][i + 1], bg[ny][i + 1], bg[ny][i])))
    for j in range(ny):
        faces.append(p.bm.faces.new((fg[j][0], fg[j + 1][0], bg[j + 1][0], bg[j][0])))
        faces.append(p.bm.faces.new((bg[j][nx], bg[j + 1][nx], fg[j + 1][nx], fg[j][nx])))
    for f in faces:
        f.material_index = slot_i
        for loop in f.loops:
            gx, gy, _gz = w3.vec_g(loop.vert.co)
            r, g, b = color_fn(gx, gy)
            loop[p.col] = (r, g, b, 1.0)


def _amber_depth(x, y):
    """Bright golden amber low-left, darker deep amber toward top and edges (no red)."""
    # Hotspot low down and slightly left (-0.22, 0.58)
    dx = (x + 0.22) / 0.85
    dy = (y - 0.56) / 1.15
    d2 = dx * dx + dy * dy
    glow = max(0.0, 1.0 - min(1.0, d2 * 0.78))
    # Extra vertical darkening toward the rafters/ceiling
    top_fade = max(0.0, min(1.0, (1.88 - y) / 1.35))
    k = (glow ** 1.15) * (0.28 + 0.72 * (top_fade ** 0.85))
    # Rich amber/brown-umber edges -> warm golden cream core (always g >= 0.48 * r)
    r = 0.11 + 0.89 * k
    g = 0.055 + 0.745 * (k ** 1.18)
    b = 0.015 + 0.305 * (k ** 1.55)
    return (r, g, b)


def _amber_slit(x, y):
    """Softer vertical amber falloff seen through gaps between upright boards."""
    top_fade = max(0.0, min(1.0, (1.88 - y) / 1.45))
    side_fade = max(0.0, min(1.0, 1.0 - abs(x) / 1.85))
    k = (0.22 + 0.78 * (top_fade ** 0.9)) * (0.55 + 0.45 * side_fade)
    return (0.14 + 0.78 * k, 0.075 + 0.58 * (k ** 1.15), 0.02 + 0.21 * (k ** 1.45))


def _add_board_walls_and_lamp_door(p, lamp_p, detail=True):
    """Upright silver-grey boards with vertical gaps; recessed glowing doorway with silhouette."""
    # Four sturdy corner posts (ash_spar) + horizontal sill & top plate rails (ash_beam)
    for sx in (-1.44, 1.44):
        for sz in (-1.18, 1.18):
            cbox(p, "ash_spar", (0.14, 1.88, 0.14), (sx, 1.04, sz), w3.C_HD_WOOD_DK, ch=0.015)
    for sz in (-1.18, 1.18):
        cbox(p, "ash_beam", (3.02, 0.12, 0.14), (0.0, 1.92, sz), w3.C_HD_WOOD_DK, ch=0.015)
        cbox(p, "ash_beam", (3.02, 0.10, 0.14), (0.0, 0.14, sz), w3.C_HD_WOOD_DK, ch=0.012)
    for sx in (-1.44, 1.44):
        cbox(p, "ash_beam", (0.14, 0.12, 2.50), (sx, 1.92, 0.0), w3.C_HD_WOOD_DK, ch=0.015)
        cbox(p, "ash_beam", (0.14, 0.10, 2.50), (sx, 0.14, 0.0), w3.C_HD_WOOD_DK, ch=0.012)

    gn = 8 if detail else 4
    # Recessed doorway interior glow panel at z = 0.52 (67 cm deep behind outer wall!)
    _paint_quad_grid(lamp_p, "lamp", -0.68, 0.68, 0.08, 1.86, 0.52, 0.46, gn, gn, _amber_depth)
    # Front-wing slit glow panels behind left/right board gaps (z = 1.08)
    sn_x, sn_y = (3, 5) if detail else (2, 3)
    _paint_quad_grid(lamp_p, "lamp", -1.36, -0.52, 0.08, 1.84, 1.09, 1.04, sn_x, sn_y, _amber_slit)
    _paint_quad_grid(lamp_p, "lamp", 0.52, 1.36, 0.08, 1.84, 1.09, 1.04, sn_x, sn_y, _amber_slit)
    # Side & back inner slit liners behind the gaps between side/back upright boards
    cbox(lamp_p, "lamp", (0.06, 1.76, 2.16), (-1.34, 0.96, 0.0), _amber_slit(-1.3, 0.9), ch=0.01)
    cbox(lamp_p, "lamp", (0.06, 1.76, 2.16), (1.34, 0.96, 0.0), _amber_slit(1.3, 0.9), ch=0.01)
    cbox(lamp_p, "lamp", (2.64, 1.76, 0.06), (0.0, 0.96, -1.08), _amber_slit(0.0, 0.9), ch=0.01)

    # Dark interior doorway reveal walls (gives real parallax depth on angled shots!)
    for sx in (-0.54, 0.54):
        cbox(p, "ash_beam", (0.06, 1.78, 0.68), (sx, 0.97, 0.85), (0.28, 0.24, 0.20), ch=0.006)
    cbox(p, "ash_beam", (1.14, 0.06, 0.68), (0.0, 1.83, 0.85), (0.24, 0.20, 0.17), ch=0.006)

    # Dark interior silhouette inside the doorway in front of the amber glow:
    # heavy oilskin coat hanging on a right-side hook + chair back edge on the left!
    c_sil = (0.10, 0.09, 0.09)
    # Hook anchored into inner right jamb (x = 0.54)
    gbeam(p, "canvas", (0.54, 1.54, 0.84), (0.26, 1.50, 0.84), 0.022, c_sil)
    # Draped hanging oilskin coat (peaked collar/yoke, sloped shoulders, hanging sleeves, flared hem)
    gbeam(p, "canvas", (0.26, 1.50, 0.84), (0.26, 1.40, 0.84), 0.065, c_sil)
    cbox(p, "canvas", (0.26, 0.16, 0.13), (0.26, 1.38, 0.84), c_sil, ch=0.03, rot=(0.0, 0.04, 0.06))
    cbox(p, "canvas", (0.32, 0.44, 0.12), (0.25, 1.13, 0.84), c_sil, ch=0.03, rot=(0.01, 0.0, 0.04))
    cbox(p, "canvas", (0.39, 0.30, 0.13), (0.24, 0.82, 0.84), c_sil, ch=0.03, rot=(0.02, 0.0, 0.06))
    cbox(p, "canvas", (0.095, 0.44, 0.095), (0.08, 1.14, 0.85), c_sil, ch=0.02, rot=(0.0, 0.0, 0.16))
    # Subtle dark stool/chair back silhouette low-left seated down into the deck floor (y = 0.08)
    cbox(p, "ash_spar", (0.06, 0.88, 0.06), (-0.42, 0.52, 0.90), c_sil, ch=0.008)
    cbox(p, "ash_beam", (0.28, 0.10, 0.05), (-0.30, 0.88, 0.90), c_sil, ch=0.008)
    cbox(p, "ash_beam", (0.26, 0.08, 0.05), (-0.30, 0.68, 0.90), c_sil, ch=0.008)

    # Upright weathered grey boards with ~3.5 cm gaps between boards!
    # Back wall (-Z)
    for i in range(11):
        bx = -1.28 + i * 0.256
        bh = 1.76 + (0.04 if i % 2 else 0.0)
        cbox(p, "ash_spar", (0.215, bh, 0.055), (bx, 0.99, -1.19), _board_col(i), ch=0.008)

    # Left (-X) and Right (+X) walls
    for side_i, sx in enumerate((-1.45, 1.45)):
        for i in range(9):
            bz = -1.00 + i * 0.25
            bh = 1.76 + (0.03 if (i + side_i) % 2 else -0.02)
            cbox(p, "ash_spar", (0.055, bh, 0.212), (sx, 0.99, bz), _board_col(i + side_i * 2), ch=0.008)

    # Front wall (+Z): wide open doorway (x = -0.52 .. +0.52, full height!)
    for fx_list in ((-1.30, -1.04, -0.78, -0.54), (0.54, 0.78, 1.04, 1.30)):
        for i, fx in enumerate(fx_list):
            cbox(p, "ash_spar", (0.215, 1.76, 0.055), (fx, 0.99, 1.19), _board_col(i + 1), ch=0.008)
    # Horizontal door lintel beam & side jamb posts framing the bright amber doorway
    cbox(p, "ash_beam", (1.28, 0.12, 0.14), (0.0, 1.84, 1.20), w3.C_HD_WOOD_DK, ch=0.015)

    # Heavy weathered plank door hinged at +0.52, swung wide open OUTWARD (+X, +Z) so bell & glow stay clear
    ang_d = 0.88
    dx_step = -math.cos(ang_d) * 0.145
    dz_step = math.sin(ang_d) * 0.145
    for di in range(4):
        d = di + 0.35
        dx = 0.56 + abs(dx_step) * d
        dz = 1.24 + dz_step * d
        cbox(p, "ash_spar", (0.155, 1.72, 0.07), (dx, 0.96, dz), _board_col(di + 2), ch=0.008, rot=(0, 0, ang_d))
    mid_d = 1.85
    for ly in (0.48, 1.44):
        cbox(p, "ash_beam", (0.64, 0.10, 0.11),
             (0.56 + abs(dx_step) * mid_d, ly, 1.24 + dz_step * mid_d),
             w3.C_HD_WOOD_DK, ch=0.008, rot=(0, 0, ang_d))

    # Vertical board infill under the curved tarred-canvas roof ends (slight dark gap kept sealed)
    for gz in (-1.18, 1.18):
        for i in range(9):
            bx = -1.08 + i * 0.27
            t = 1.0 - (bx / 1.35) ** 2
            h = max(0.10, 0.56 * t)
            cbox(p, "ash_spar", (0.23, h, 0.05), (bx, 1.92 + h * 0.5, gz), _board_col(i), ch=0.006)


def _add_bent_pole_tarred_roof_and_rod(p):
    """Dark tarred canvas stretched over curved bent wooden hoop poles, lashed to iron pegs."""
    # Three curved bent-pole ribs arching low & squat over the hut (peak y = 2.48 m)
    for rz in (-1.28, 0.0, 1.28):
        pts = []
        for i in range(9):
            t = i / 8.0
            ang = math.pi * (0.12 + 0.76 * t)
            x = -math.cos(ang) * 1.88
            y = 1.82 + math.sin(ang) * 0.68
            pts.append((x, y, rz))
        w3.rope_poly(p, "ash_beam", pts, r=0.055, segs=6, color=w3.C_HD_WOOD_DK)

    # Dark tarred canvas shell stretched smoothly across the curved poles (sagging slightly between ribs)
    nx = 8
    nz = 6
    ht = 0.025
    top_g, bot_g = [], []
    for j in range(nz + 1):
        tv = j / float(nz)
        z = -1.42 + 2.84 * tv
        sag_z = 0.045 * abs(math.sin(tv * math.pi * 2.0))
        rt, rb = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            ang = math.pi * (0.09 + 0.82 * tu)
            x = -math.cos(ang) * 1.96
            y = 1.86 + math.sin(ang) * 0.71 - sag_z
            nrm_x = -math.cos(ang) * 0.35
            nrm_y = math.sin(ang)
            nl = math.hypot(nrm_x, nrm_y) or 1.0
            nrm_x /= nl
            nrm_y /= nl
            rt.append(p.bm.verts.new(w3.g(x + nrm_x * ht, y + nrm_y * ht, z)))
            rb.append(p.bm.verts.new(w3.g(x - nrm_x * ht, y - nrm_y * ht, z)))
        top_g.append(rt)
        bot_g.append(rb)
    faces = []
    for j in range(nz):
        for i in range(nx):
            ft = p.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = p.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            col = C_TAR_EDGE if (i == 0 or i == nx - 1 or j == 0 or j == nz - 1) else C_TAR_CANVAS
            p.paint([ft, fb], "canvas", col)
            faces.extend([ft, fb])
    for i in range(nx):
        p.paint([
            p.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i])),
            p.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i])),
        ], "canvas", C_TAR_EDGE)
    for j in range(nz):
        p.paint([
            p.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0])),
            p.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx])),
        ], "canvas", C_TAR_EDGE)

    # Hemp hold-down ropes lashed over the tarred canvas down to forged iron pegs on the deck edges!
    for rz in (-0.92, 0.0, 0.92):
        for sx in (-1.0, 1.0):
            ex = sx * 1.86
            px = sx * 1.78
            w3.rope_poly(p, "canvas", [
                (ex, 1.98, rz),
                (px + sx * 0.08, 1.10, rz),
                (px, 0.16, rz),
            ], r=0.024, segs=5, color=C_HEMP)
            # Iron peg driven into deck rim
            gcyl(p, "canvas", 0.032, 0.024, 0.24, segs=6, at=(px, 0.12, rz),
                 rot=(0.0, sx * 0.25, 0.0), color=C_IRON_BURNT)

    # ONE thick bent burnt-black lightning rod rising off the curved roof (same loved silhouette!)
    cbox(p, "canvas", (0.42, 0.16, 0.42), (0.38, 2.48, 0.16), C_IRON_BURNT, ch=0.025)
    w3.rope_poly(p, "canvas", [
        (0.38, 2.48, 0.16),
        (0.42, 3.22, 0.16),
        (0.60, 3.74, 0.22),
        (1.20, 4.24, 0.30),
        (1.48, 4.92, 0.34),
    ], r=0.064, segs=7, color=C_IRON_BURNT)
    # Glazed brown ceramic insulators + grounding cable down the +X board wall
    for iy, iz in ((1.58, 0.18), (1.30, -0.18)):
        gcyl(p, "canvas", 0.065, 0.065, 0.14, segs=8, at=(1.54, iy, iz), rot=(0, math.pi / 2, 0), color=C_INSULATOR)
        ring_g(p, "canvas", 0.05, 0.095, 0.04, segs=8, at=(1.56, iy, iz), rot=(0, math.pi / 2, 0), color=C_INSULATOR)
    w3.rope_poly(p, "canvas", [
        (0.50, 2.86, 0.16),
        (1.76, 2.18, 0.22),
        (1.64, 1.60, 0.18),
        (1.64, 1.32, -0.18),
        (1.42, 1.20, -0.18),
    ], r=0.024, segs=5, color=C_IRON_BURNT)


def _add_front_bench_and_props(p, detail=True):
    """Oversized ~1/3 larger bench, jars, boots, glove on the approach (-X, +Z) side in the door glow."""
    bx, bz = -0.98, 1.66
    cbox(p, "ash_beam", (1.68, 0.09, 0.54), (bx, 0.56, bz), w3.C_HD_WOOD_LT, ch=0.016)
    for lx in (-0.64, 0.64):
        cbox(p, "ash_spar", (0.12, 0.48, 0.44), (bx + lx, 0.30, bz), w3.C_HD_WOOD_DK, ch=0.014)
    for sx in (-0.22, 0.22):
        cbox(p, "ash_spar", (0.07, 0.42, 0.16), (SPOOL_PIVOT[0] + sx, 0.78, SPOOL_PIVOT[2]), w3.C_HD_WOOD_DK, ch=0.012)

    bx_w, by_w, bz_w = BELL_PIVOT
    gbeam(p, "ash_beam", (bx_w, by_w + 0.14, 1.18), (bx_w, by_w + 0.14, bz_w + 0.10), 0.04, w3.C_HD_WOOD_DK)
    gbeam(p, "canvas", (bx_w, by_w + 0.14, bz_w), (bx_w, by_w, bz_w), 0.020, C_HEMP)

    if not detail:
        return

    # Three ~1/3 larger glass jars with brass caps sitting on the bench right beside the lit door
    for jx, jz, jh, jr in (
        (bx + 0.54, bz - 0.08, 0.32, 0.092),
        (bx + 0.34, bz + 0.08, 0.27, 0.078),
        (bx + 0.48, bz + 0.12, 0.36, 0.084),
    ):
        gcyl(p, "canvas", jr, jr, jh, segs=10, at=(jx, 0.60 + jh * 0.5, jz), color=C_GLASS)
        gcyl(p, "canvas", jr * 0.82, jr * 0.82, 0.06, segs=10, at=(jx, 0.60 + jh + 0.025, jz), color=C_BRASS)

    # Thick dark rubber boots (~1/3 larger) right in the warm spill in front of the door threshold
    for rx_off, ryaw in ((0.18, 0.16), (0.44, -0.08)):
        cbox(p, "canvas", (0.16, 0.14, 0.38), (rx_off, 0.16, 1.66), C_RUBBER, ch=0.025, rot=(0, 0, ryaw))
        gcyl(p, "canvas", 0.088, 0.096, 0.38, segs=8, at=(rx_off, 0.37, 1.56), color=C_RUBBER)

    # One ~1/3 larger work glove hanging on a nail beside the glowing door jamb (-X side)
    gbeam(p, "canvas", (-0.62, 1.44, 1.20), (-0.62, 1.46, 1.34), 0.02, C_IRON_BURNT)
    cbox(p, "canvas", (0.18, 0.30, 0.07), (-0.62, 1.29, 1.32), C_GLOVE, ch=0.02)
    cbox(p, "canvas", (0.07, 0.12, 0.05), (-0.50, 1.31, 1.32), C_GLOVE, ch=0.015, rot=(0, 0, 0.4))

    # Two fixed brass spark-gap balls flanking Hit_bell
    for sx in (-0.24, 0.24):
        gbeam(p, "canvas", (bx_w + sx, by_w - 0.16, 1.18), (bx_w + sx, by_w - 0.16, bz_w), 0.02, C_IRON_BURNT)
        gcyl(p, "canvas", 0.068, 0.068, 0.11, segs=10, at=(bx_w + sx, by_w - 0.16, bz_w), color=C_BRASS)


def _add_hit_bell(parent):
    bp = Part("Hit_bell")
    cx, cy, cz = BELL_PIVOT
    gcyl(bp, "cast_bronze", 0.155, 0.060, 0.23, segs=12, at=(cx, cy - 0.15, cz), color=C_BRASS)
    ring_g(bp, "cast_bronze", 0.12, 0.165, 0.035, segs=12, at=(cx, cy - 0.26, cz), color=C_BRASS)
    gcyl(bp, "cast_bronze", 0.038, 0.038, 0.07, segs=8, at=(cx, cy - 0.29, cz), color=C_IRON_BURNT)
    w3.finish_pivot(bp, BELL_PIVOT, parent=parent, weather=False)


def _add_hit_spool(parent):
    sp = Part("Hit_spool")
    cx, cy, cz = SPOOL_PIVOT
    for sx in (-0.17, 0.17):
        gcyl(sp, "cast_bronze", 0.27, 0.27, 0.038, segs=14, at=(cx + sx, cy, cz),
             rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)
    gcyl(sp, "cast_bronze", 0.20, 0.20, 0.30, segs=14, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_COPPER)
    gcyl(sp, "cast_bronze", 0.034, 0.034, 0.54, segs=8, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_IRON_BURNT)
    w3.finish_pivot(sp, SPOOL_PIVOT, parent=parent, weather=False)


def build(detail=True):
    w3.setup_w3_slots()
    common.SLOTS["lamp"]["vc"] = True
    root = common.empty("w3_lightning_hut")
    base = Part("Base")
    lamp_p = Part("Lamp")
    _add_post_platform_and_steps(base)
    _add_board_walls_and_lamp_door(base, lamp_p, detail=detail)
    _add_bent_pole_tarred_roof_and_rod(base)
    _add_front_bench_and_props(base, detail=detail)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 1.00, 0.0), parent=root, weather=False)
    _add_hit_bell(root)
    _add_hit_spool(root)
    return root


def _export_dec(root, out_name, ratio, max_tris):
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name != "Base":
            continue
        mod = o.modifiers.new("LODDec", "DECIMATE")
        mod.ratio = ratio
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return w3.export_w3(root, "w3_lightning_hut", max_tris=max_tris, max_draws=6, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_lightning_hut", max_tris=12000, max_draws=6)
    _export_dec(near_root, "w3_lightning_hut_lod1", ratio=0.52, max_tris=7000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_lightning_hut_lod2", ratio=0.40, max_tris=4000)


if __name__ == "__main__":
    main()
