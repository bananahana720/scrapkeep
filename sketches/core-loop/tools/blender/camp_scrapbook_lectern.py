"""Home-hub scrapbook lectern landmark for camp_scrapbook.gd (beside Moss's fire pit).

blender --background --python tools/blender/camp_scrapbook_lectern.py -- [--out-dir DIR] [--preview DIR]

camp_scrapbook_lectern.glb: origin at base center (0,0,0), Godot +Y up, height ~1.85 m,
angled reading face pointing Godot +Z (Blender -Y).
  - Flared bolted iron-and-oak tripod stand (~1.0 m wide) with riveted cross-bracing & brass collars.
  - Central turned oak/iron pedestal column with stepped brass rings & forged tilt yoke.
  - Forged arched wrought-iron backrest crest rising behind the tray to y ~ 1.85 m.
  - Tilted brass-cornered dark oak desk tray centered at y ~ 1.15 m with front lip rail & plaque.
  - Open thick comic scrapbook resting cleanly on the tilted desk tray: embossed leather/copper spine
    & corner-guarded boards, thick fanned curved cream page blocks, surface-hugging inked comic panel
    blocks, and a swallowtail oxide bookmark ribbon draped cleanly over the front lip.
  - Side horizontal brass ledge holding a stubby glazed ceramic paste pot filled with cream paste
    and a sticking-out bristle brush.
  - Empty marker socket_book at Godot (0, 1.35, 0) (Blender (0, 0, 1.35)).

Two material slots (<= 2 draws, detail class cap <= 4000 tris / <= 8000 verts):
  - lectern_body: dark oak / bolted iron / inked leather / oxide ribbon / comic ink / brush wood
                  (rough=0.68, metal=0.35)
  - lectern_trim: burnished brass / copper spine / cream fanned pages / ceramic paste pot
                  (rough=0.36, metal=0.75)
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import struct
import subprocess
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
import grapple_rigs as gr
import polish
from grapple_rigs import X, Y, Z, Rig, basis, frame

OUT_DIR = os.path.join(common.MODELS, "camp")
CAP = {"tris": 4000, "verts": 8000, "draws": 2}

common.SLOTS.setdefault("lectern_body", {"vc": True, "rough": 0.68, "metal": 0.35})
common.SLOTS.setdefault("lectern_trim", {"vc": True, "rough": 0.36, "metal": 0.75})

# --- Palette (lifted slightly so AO bake preserves rich midtones without crushing to black) ---
OAK_DARK = "4e3222"
OAK = "69442e"
OAK_LIGHT = "80553a"
IRON_DARK = "2b3130"
IRON = "3f4745"
IRON_EDGE = "58625f"
LEATHER = "4a2a20"
LEATHER_DARK = "361d16"
RIBBON = "b84735"
RIBBON_DARK = "8d3124"
BRUSH_WOOD = "9c6c42"
BRISTLE = "7d6a52"
INK = "232827"
PANEL_PETROL = "3f6965"
PANEL_OXIDE = "a8563e"
PANEL_AMBER = "cf9342"
PANEL_SLATE = "606f70"
POT_COLLAR = "6d3e2e"

BRASS = "dab44d"
BRASS_BRIGHT = "edd072"
BRASS_DARK = "a88332"
COPPER = "c57c44"
COPPER_DARK = "94582c"
PAGE_CREAM = "ece2c9"
PAGE_MID = "d9cbb0"
PAGE_EDGE = "bfa984"
CERAMIC = "dfe6df"
CERAMIC_BAND = "b4bcae"
PASTE = "f1ecdf"

# --- Desk frame constants (Blender: X right, Y back, Z up; reader stands at -Y looking +Y) ---
TILT = math.radians(30.0)
DESK_ORIGIN = Vector((0.0, -0.02, 1.15))
DESK_X = X
DESK_Y = Vector((0.0, math.cos(TILT), math.sin(TILT)))
DESK_Z = Vector((0.0, -math.sin(TILT), math.cos(TILT)))
DESK_W = 0.94
DESK_D = 0.64
DESK_THICK = 0.052

BOOK_Y_OFFSET = 0.015
BOOK_HALF_W = 0.40
BOOK_HALF_D = 0.275
PAGE_X_MIN = 0.020
PAGE_X_MAX = 0.365
PAGE_HALF_D = 0.245
BOARD_THICK = 0.020


class Kit(Rig):
    @contextlib.contextmanager
    def using(self, slot):
        prev, self.slot = self.slot, slot
        try:
            yield
        finally:
            self.slot = prev


def desk_pt(lx, ly, lz=0.0):
    return DESK_ORIGIN + DESK_X * lx + DESK_Y * ly + DESK_Z * lz


def desk_box(k, lx, ly, lz, sx, sy, sz, color):
    return k.obox(desk_pt(lx, ly, lz), (DESK_X, DESK_Y, DESK_Z), (sx, sy, sz), color)


def bolt(k, at, normal, r=0.016, h=0.018, color=BRASS_BRIGHT):
    n = Vector(normal).normalized()
    p = Vector(at)
    k.cyl(p - n * (h * 0.25), p + n * h, r, 6, color)


def arch_height(x):
    """Smooth convex open-book page arch height above the desk surface (in local desk Z)."""
    t = max(0.0, min(1.0, (abs(x) - PAGE_X_MIN) / (PAGE_X_MAX - PAGE_X_MIN)))
    # Rises cleanly out of the spine valley, peaks near t=0.40, settles gently at the fore-edge.
    return BOARD_THICK + 0.008 + 0.052 * (1.0 - (1.0 - t) ** 2.2) * (1.0 - 0.16 * (t ** 1.8)) + 0.012 * math.sin(math.pi * t)


def closed_slab_from_grid(k, xs, ys, z_bot_fn, z_top_fn, top_color, bot_color, side_colors, edge_color=None):
    """Closed manifold curved solid defined over a rectangular (xs, ys) grid in local desk coords.
    side_colors: (front_col, back_col, inner_x_col, outer_x_col).
    Guarantees boundary=0, nonmanifold=0, clean quad topology.
    """
    nx, ny = len(xs), len(ys)
    top = [[k.v(desk_pt(x, y, z_top_fn(x, y))) for y in ys] for x in xs]
    bot = [[k.v(desk_pt(x, y, z_bot_fn(x, y))) for y in ys] for x in xs]
    faces = []
    # Top & bottom sheets
    for i in range(nx - 1):
        for j in range(ny - 1):
            c_top = top_color(xs[i], xs[i + 1], ys[j], ys[j + 1]) if callable(top_color) else top_color
            c_bot = bot_color(xs[i], xs[i + 1], ys[j], ys[j + 1]) if callable(bot_color) else bot_color
            ft = k.bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1]))
            fb = k.bm.faces.new((bot[i][j], bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j]))
            faces += k._fin([ft], c_top)
            faces += k._fin([fb], c_bot)
    front_c, back_c, lo_x_c, hi_x_c = side_colors
    # Front (j = 0) & back (j = ny - 1)
    for i in range(nx - 1):
        ff = k.bm.faces.new((bot[i][0], bot[i + 1][0], top[i + 1][0], top[i][0]))
        fk = k.bm.faces.new((top[i][ny - 1], top[i + 1][ny - 1], bot[i + 1][ny - 1], bot[i][ny - 1]))
        faces += k._fin([ff], front_c)
        faces += k._fin([fk], back_c)
    # Leftmost x (i = 0) & rightmost x (i = nx - 1)
    for j in range(ny - 1):
        fl = k.bm.faces.new((top[0][j], top[0][j + 1], bot[0][j + 1], bot[0][j]))
        fr = k.bm.faces.new((bot[nx - 1][j], bot[nx - 1][j + 1], top[nx - 1][j + 1], top[nx - 1][j]))
        faces += k._fin([fl], lo_x_c)
        faces += k._fin([fr], hi_x_c)
    return faces


def build_stand(k):
    """Flared bolted iron-and-oak tripod pedestal (~1.0 m wide) with cross-bracing & brass collars."""
    # Three legs: rear (+Y, 90°), front-left (210°), front-right (330°)
    leg_angles = (math.radians(90), math.radians(210), math.radians(330))
    foot_r = 0.45

    with k.using("lectern_body"):
        with k.part.region(bevel=0):
            # Central hub plinth hovering cleanly above ground (legs carry load to z=0)
            k.lathe(
                frame((0, 0, 0.24), Z),
                [(0.0, 0.16), (0.04, 0.165), (0.14, 0.135), (0.20, 0.115)],
                8,
                [IRON_DARK, IRON, IRON, IRON_DARK],
            )
            # Central turned oak column shaft up to cradle base
            k.lathe(
                frame((0, 0, 0.43), Z),
                [
                    (0.0, 0.088),
                    (0.09, 0.082),
                    (0.22, 0.098),
                    (0.32, 0.078),
                    (0.47, 0.084),
                    (0.56, 0.095),
                ],
                8,
                [OAK_DARK, OAK, OAK_LIGHT, OAK, OAK_DARK],
            )
            # Central lower tie-hub disk under the main plinth
            k.lathe(frame((0, 0, 0.12), Z), [(0.0, 0.095), (0.07, 0.095), (0.12, 0.075)], 8, IRON_DARK)
            # Lower diagonal iron cross-struts & tripod tie-ring braces
            for ang in leg_angles:
                rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                tg = Vector((-math.sin(ang), math.cos(ang), 0.0))
                foot = rad * foot_r
                hip = rad * 0.105 + Z * 0.36
                knee = rad * 0.29 + Z * 0.20
                k.lathe(
                    frame(foot, Z),
                    [(0.0, 0.095), (0.032, 0.095), (0.050, 0.068), (0.078, 0.058)],
                    8,
                    [IRON_DARK, IRON_DARK, IRON, IRON_DARK],
                )
                k.beam(foot + Z * 0.078 - rad * 0.005, hip + Z * 0.022, 0.044, 0.028, IRON_DARK, up=tg)
                k.beam(rad * 0.18 + Z * 0.31, rad * 0.085 + Z * 0.45, 0.046, 0.062, IRON_DARK, up=tg)
                k.beam(knee, rad * 0.095 + Z * 0.16, 0.034, 0.042, IRON, up=tg)
            for i in range(3):
                a0, a1 = leg_angles[i], leg_angles[(i + 1) % 3]
                p0 = Vector((math.cos(a0), math.sin(a0), 0.0)) * 0.295 + Z * 0.19
                p1 = Vector((math.cos(a1), math.sin(a1), 0.0)) * 0.295 + Z * 0.19
                k.beam(p0, p1, 0.028, 0.036, IRON_DARK, up=Z)
            # Cast-iron cradle neck, gusset cheeks, mounting spine & diagonal knee struts
            k.box((0.0, -0.02, 1.01), (0.24, 0.22, 0.07), IRON_DARK)
            for sx in (-0.11, 0.11):
                k.beam((sx, -0.02, 1.01), (sx, -0.18, 1.03), 0.04, 0.06, IRON, up=X)
                k.beam((sx, -0.02, 1.01), (sx, 0.17, 1.21), 0.04, 0.065, IRON, up=X)
            desk_box(k, 0.0, 0.0, -DESK_THICK - 0.024, 0.62, 0.14, 0.044, IRON_DARK)
            desk_box(k, 0.0, -0.02, -DESK_THICK - 0.024, 0.14, 0.44, 0.044, IRON_DARK)
            k.beam((0.0, -0.06, 0.78), (0.0, -0.22, 0.99), 0.042, 0.052, IRON_DARK, up=X)
            k.beam((0.0, 0.06, 0.84), (0.0, 0.16, 1.19), 0.042, 0.052, IRON_DARK, up=X)

        # Flared beveled oak leg beams
        for ang in leg_angles:
            rad = Vector((math.cos(ang), math.sin(ang), 0.0))
            tg = Vector((-math.sin(ang), math.cos(ang), 0.0))
            foot = rad * foot_r
            hip = rad * 0.105 + Z * 0.36
            k.beam(foot + Z * 0.05, hip, 0.072, 0.088, OAK, up=tg)

    # Brass collars, hub rings & foot anchor bolts
    with k.using("lectern_trim"):
        with k.part.region(bevel=0):
            # Stepped brass collars around central oak pedestal
            for z0, r0, h0 in (
                (0.22, 0.175, 0.032),
                (0.42, 0.128, 0.036),
                (0.74, 0.112, 0.040),
                (0.94, 0.114, 0.036),
            ):
                k.lathe(
                    frame((0, 0, z0), Z),
                    [(0.0, r0 - 0.008), (h0 * 0.25, r0), (h0 * 0.75, r0), (h0, r0 - 0.008)],
                    8,
                    [BRASS_DARK, BRASS, BRASS_BRIGHT],
                )
            # Brass bands clamping each leg near knee & foot
            for ang in leg_angles:
                rad = Vector((math.cos(ang), math.sin(ang), 0.0))
                tg = Vector((-math.sin(ang), math.cos(ang), 0.0))
                foot = rad * foot_r
                # 3 hex brass anchor bolts around each iron foot pad
                for b in range(3):
                    ba = ang + (b - 1) * math.radians(105)
                    bp = foot + Vector((math.cos(ba), math.sin(ba), 0.0)) * 0.068 + Z * 0.032
                    bolt(k, bp, Z, r=0.014, h=0.020, color=BRASS_BRIGHT)
                # Knee cuff collar box around leg
                k.obox(rad * 0.295 + Z * 0.195, (rad, tg, Z), (0.068, 0.092, 0.098), BRASS)
            # Pivot rivet bolts on cradle sides (once, not per leg!)
            for sx in (-0.132, 0.132):
                bolt(k, (sx, -0.02, 1.01), X * (1 if sx > 0 else -1), r=0.018, h=0.022, color=COPPER)


def build_desk_and_crest(k):
    """Tilted brass-cornered dark oak desk tray at z~1.15m with lip rail & rear arched iron crest (~1.85m)."""
    hw, hd = DESK_W / 2, DESK_D / 2
    with k.using("lectern_body"):
        # Main dark oak reading board
        desk_box(k, 0.0, 0.0, -DESK_THICK / 2, DESK_W, DESK_D, DESK_THICK, OAK)
        # Perimeter bevel-look raised dark oak frame rails framing the underside & edges
        with k.part.region(bevel=0):
            desk_box(k, 0.0, -hd + 0.024, -DESK_THICK - 0.008, DESK_W - 0.04, 0.048, 0.018, OAK_DARK)
            desk_box(k, 0.0, hd - 0.024, -DESK_THICK - 0.008, DESK_W - 0.04, 0.048, 0.018, OAK_DARK)
            for sx in (-1, 1):
                desk_box(k, sx * (hw - 0.024), 0.0, -DESK_THICK - 0.008, 0.048, DESK_D - 0.08, 0.018, OAK_DARK)
            # Rear oak stop rail
            desk_box(k, 0.0, hd - 0.018, 0.018, DESK_W - 0.06, 0.036, 0.038, OAK_DARK)
        # Stout front oak lip rail keeping the thick scrapbook firmly seated
        desk_box(k, 0.0, -hd + 0.026, 0.032, DESK_W + 0.012, 0.052, 0.068, OAK_DARK)

        # Rear forged wrought-iron arched backrest crest rising to z ~ 1.85 m
        arch_y = 0.255
        arch_pts = []
        for i in range(11):
            a = math.pi * i / 10.0
            ax = math.cos(a) * 0.36
            az = 1.24 + math.sin(a) * 0.56
            arch_pts.append(Vector((ax, arch_y, az)))
        with k.part.region(bevel=0):
            k.sweep(arch_pts, 0.025, 6, IRON_DARK, up=Y)
            # Twin inner diagonal scroll braces tying arch firmly into rear desk frame
            for sx in (-1, 1):
                k.beam((sx * 0.36, arch_y, 1.24), (sx * 0.26, 0.21, 1.27), 0.034, 0.038, IRON, up=Y)
                k.beam((sx * 0.22, arch_y, 1.24), (sx * 0.14, arch_y, 1.72), 0.020, 0.024, IRON, up=Y)
                k.beam((sx * 0.35, arch_y, 1.24), (sx * 0.33, arch_y, 1.07), 0.036, 0.042, IRON_DARK, up=Y)
                k.beam((sx * 0.33, arch_y, 1.07), (sx * 0.11, 0.03, 1.01), 0.032, 0.036, IRON_DARK, up=Z)
            # Horizontal iron crossbar across the crest at z = 1.50
            k.beam((-0.31, arch_y, 1.50), (0.31, arch_y, 1.50), 0.022, 0.028, IRON, up=Y)
            # Center keystone mounting plate at crown (z ~ 1.80)
            k.box((0.0, arch_y, 1.79), (0.14, 0.056, 0.10), IRON_DARK)

    # Burnished brass corners, lip trim rail, nameplate plaque & crest medallion
    with k.using("lectern_trim"):
        with k.part.region(bevel=0):
            # 4 chunky L-shaped brass corner guards clamping the desk tray
            for sx in (-1, 1):
                for sy in (-1, 1):
                    cx = sx * (hw - 0.036)
                    cy = sy * (hd - 0.036)
                    # Horizontal wing along X
                    desk_box(k, cx - sx * 0.026, cy, -DESK_THICK / 2, 0.14, 0.072, DESK_THICK + 0.018, BRASS)
                    # Vertical wing along Y
                    desk_box(k, cx, cy - sy * 0.026, -DESK_THICK / 2, 0.072, 0.14, DESK_THICK + 0.018, BRASS)
                    # Brass corner rivet bolts on reading face
                    bolt(k, desk_pt(cx, cy, 0.009), DESK_Z, r=0.012, h=0.014, color=BRASS_BRIGHT)
                    bolt(k, desk_pt(cx - sx * 0.068, cy, 0.009), DESK_Z, r=0.010, h=0.012, color=BRASS_BRIGHT)
                    bolt(k, desk_pt(cx, cy - sy * 0.068, 0.009), DESK_Z, r=0.010, h=0.012, color=BRASS_BRIGHT)
            # Front lip rail burnished brass cap bar & riveted nameplate plaque
            desk_box(k, 0.0, -hd + 0.026, 0.068, DESK_W + 0.016, 0.056, 0.018, BRASS)
            desk_box(k, 0.0, -hd - 0.004, 0.028, 0.24, 0.014, 0.044, BRASS_BRIGHT)
            for bx in (-0.10, 0.10):
                bolt(k, desk_pt(bx, -hd - 0.011, 0.028), -DESK_Y, r=0.008, h=0.010, color=COPPER)
            # Side brass trim strips along outer desk flanks
            for sx in (-1, 1):
                desk_box(k, sx * (hw + 0.005), 0.0, -DESK_THICK / 2, 0.016, DESK_D - 0.24, 0.022, BRASS_DARK)
            # Rear crest brass crown finial (reaches exact ~1.86 m), rosette medallion & collar bosses
            k.cyl((0.0, arch_y - 0.032, 1.79), (0.0, arch_y + 0.032, 1.79), 0.058, 10, BRASS)
            k.lathe(
                frame((0.0, arch_y, 1.80), Z),
                [(0.0, 0.030), (0.032, 0.042), (0.060, 0.018), (0.072, 0.0)],
                8,
                [BRASS_DARK, BRASS_BRIGHT, BRASS],
            )
            k.cyl((0.0, arch_y - 0.026, 1.50), (0.0, arch_y + 0.026, 1.50), 0.052, 8, COPPER)
            bolt(k, (0.0, arch_y - 0.026, 1.50), -Y, r=0.018, h=0.016, color=BRASS_BRIGHT)
            for sx in (-1, 1):
                k.cyl((sx * 0.36, arch_y - 0.03, 1.24), (sx * 0.36, arch_y + 0.03, 1.24), 0.034, 8, COPPER)


def build_scrapbook(k):
    """Open thick comic scrapbook with copper spine, fanned curved cream pages, comic panels & ribbon."""
    by = BOOK_Y_OFFSET

    # --- Leather boards & dark inked comic panel blocks on lectern_body ---
    with k.using("lectern_body"):
        with k.part.region(bevel=0):
            # Central leather spine backing resting flush on desk surface (z = 0.0)
            desk_box(k, 0.0, by, BOARD_THICK * 0.55, 0.078, BOOK_HALF_D * 2 + 0.012, BOARD_THICK * 1.1, LEATHER_DARK)
            # Left & right thick inked-leather cover boards resting flush on desk surface
            for sx in (-1, 1):
                desk_box(
                    k,
                    sx * (BOOK_HALF_W * 0.5 + 0.012),
                    by,
                    BOARD_THICK * 0.5,
                    BOOK_HALF_W - 0.010,
                    BOOK_HALF_D * 2,
                    BOARD_THICK,
                    LEATHER,
                )
            # Comic panel blocks hugging the exact curvature of the left & right open pages!
            # Each panel is a thin closed curved manifold slab with dark inked gutter border look.
            left_panels = [
                (-0.335, -0.055, by + 0.045, by + 0.215, PANEL_PETROL),   # Top wide establishing panel
                (-0.335, -0.205, by - 0.145, by + 0.020, PANEL_AMBER),   # Mid-left action panel
                (-0.185, -0.055, by - 0.145, by + 0.020, PANEL_OXIDE),   # Mid-right inset panel
                (-0.335, -0.055, by - 0.215, by - 0.165, INK),           # Bottom caption bar
            ]
            right_panels = [
                (0.055, 0.195, by + 0.060, by + 0.215, PANEL_OXIDE),     # Top-left hero burst
                (0.215, 0.335, by + 0.060, by + 0.215, PANEL_SLATE),     # Top-right portrait
                (0.055, 0.335, by - 0.105, by + 0.035, PANEL_PETROL),    # Center wide comic strip
                (0.055, 0.210, by - 0.215, by - 0.125, PANEL_AMBER),     # Lower-left pasted photo
                (0.230, 0.335, by - 0.215, by - 0.125, INK),             # Lower-right stamp block
            ]
            for x0, x1, y0, y1, col in left_panels + right_panels:
                nseg = 4 if (x1 - x0) > 0.20 else 2
                pxs = [x0 + (x1 - x0) * t / float(nseg) for t in range(nseg + 1)]
                pys = [y0, y1]
                # Dark inked frame slightly wider & proud of the curved page arch (zero poke-through)
                fxs = [x0 - 0.008 + (x1 - x0 + 0.016) * t / float(nseg) for t in range(nseg + 1)]
                fys = [y0 - 0.008, y1 + 0.008]
                closed_slab_from_grid(
                    k, fxs, fys,
                    lambda x, y: arch_height(x) - 0.004,
                    lambda x, y: arch_height(x) + 0.007,
                    INK, INK, (INK, INK, INK, INK),
                )
                # Tinted painted comic panel fill proud of ink frame
                closed_slab_from_grid(
                    k, pxs, pys,
                    lambda x, y: arch_height(x) - 0.002,
                    lambda x, y: arch_height(x) + 0.011,
                    col, col, (INK, INK, INK, INK),
                )

            # Draped oxide bookmark ribbon emerging from top of spine, gliding cleanly over
            # the copper ribs & front brass lip cap, and hanging down off the front edge!
            ribbon_spine = [
                desk_pt(0.0, by + PAGE_HALF_D - 0.01, BOARD_THICK + 0.022),
                desk_pt(0.0, by + 0.12, BOARD_THICK + 0.024),
                desk_pt(0.0, by - 0.12, BOARD_THICK + 0.026),
                desk_pt(0.006, -DESK_D / 2 + 0.072, 0.064),
                desk_pt(0.012, -DESK_D / 2 + 0.050, 0.092),
                desk_pt(0.016, -DESK_D / 2 + 0.004, 0.095),
                desk_pt(0.019, -DESK_D / 2 - 0.026, 0.072),
            ]
            # Convert tail overhang cleanly into vertical hanging drape in world space
            last = ribbon_spine[-1]
            ribbon_spine += [
                Vector((last.x + 0.002, last.y - 0.024, last.z - 0.085)),
                Vector((last.x - 0.004, last.y - 0.030, last.z - 0.185)),
                Vector((last.x + 0.003, last.y - 0.018, last.z - 0.255)),
            ]
            # Build closed flat ribbon mesh strip (width 0.038 m, thickness 0.009 m)
            rw, rt = 0.019, 0.0045
            rings = []
            for idx, p in enumerate(ribbon_spine):
                if idx == 0:
                    tg = (ribbon_spine[1] - p).normalized()
                elif idx == len(ribbon_spine) - 1:
                    tg = (p - ribbon_spine[-2]).normalized()
                else:
                    tg = (ribbon_spine[idx + 1] - ribbon_spine[idx - 1]).normalized()
                side = X.copy()
                side = (side - tg * side.dot(tg)).normalized()
                nrm = tg.cross(side).normalized()
                rings.append([
                    k.v(p - side * rw - nrm * rt),
                    k.v(p + side * rw - nrm * rt),
                    k.v(p + side * rw + nrm * rt),
                    k.v(p - side * rw + nrm * rt),
                ])
            for i in range(len(rings) - 1):
                a, b = rings[i], rings[i + 1]
                col = RIBBON if i % 2 == 0 else RIBBON_DARK
                for s in range(4):
                    ns = (s + 1) % 4
                    k._fin([k.bm.faces.new((a[s], a[ns], b[ns], b[s]))], col)
            k._fin([k.bm.faces.new(list(reversed(rings[0])))], RIBBON_DARK)
            k._fin([k.bm.faces.new(rings[-1])], RIBBON_DARK)

    # --- Embossed copper spine ribs, brass book corners & thick fanned cream page blocks ---
    with k.using("lectern_trim"):
        with k.part.region(bevel=0):
            # Copper spine guard plate and 4 raised embossed ribs at top/bottom ends
            desk_box(k, 0.0, by, BOARD_THICK * 0.62, 0.056, BOOK_HALF_D * 2 + 0.022, 0.022, COPPER)
            for ry in (-BOOK_HALF_D + 0.02, -BOOK_HALF_D * 0.42, BOOK_HALF_D * 0.42, BOOK_HALF_D - 0.02):
                is_end = abs(ry) > 0.2
                desk_box(
                    k, 0.0, by + ry,
                    BOARD_THICK + (0.008 if is_end else 0.005),
                    0.072, 0.024, 0.016 if is_end else 0.012,
                    BRASS if is_end else COPPER_DARK,
                )
            # Spine center gutter roller cap
            k.cyl(
                desk_pt(0.0, by - BOOK_HALF_D - 0.008, BOARD_THICK * 0.6),
                desk_pt(0.0, by + BOOK_HALF_D + 0.008, BOARD_THICK * 0.6),
                0.022,
                8,
                COPPER,
            )
            # Outer burnished brass corner guards on the leather scrapbook boards
            for sx in (-1, 1):
                for sy in (-1, 1):
                    bx = sx * (BOOK_HALF_W - 0.022)
                    byc = by + sy * (BOOK_HALF_D - 0.022)
                    desk_box(k, bx, byc, BOARD_THICK * 0.55, 0.058, 0.058, BOARD_THICK + 0.008, BRASS)

            # Thick fanned curved cream page blocks (left & right), built with 3 stepped fanning tiers
            # so side/front angles read unmistakably as thick stacked comic pages!
            def page_side_color(step_idx):
                return PAGE_EDGE if step_idx % 2 == 0 else PAGE_MID

            for sx in (-1, 1):
                # Lower thick fanned page tier (extends slightly wider like fanned leaves)
                xs_outer = [sx * (PAGE_X_MIN + (PAGE_X_MAX + 0.012 - PAGE_X_MIN) * i / 4.0) for i in range(5)]
                if sx < 0:
                    xs_outer.reverse()
                ys_outer = [by - PAGE_HALF_D - 0.007, by + PAGE_HALF_D + 0.007]
                closed_slab_from_grid(
                    k, xs_outer, ys_outer,
                    lambda x, y: BOARD_THICK - 0.002,
                    lambda x, y: arch_height(x) - 0.030,
                    PAGE_EDGE, PAGE_EDGE, (PAGE_EDGE, PAGE_EDGE, PAGE_EDGE, PAGE_EDGE),
                )
                # Middle fanned page tier
                xs_mid = [sx * (PAGE_X_MIN + (PAGE_X_MAX + 0.006 - PAGE_X_MIN) * i / 5.0) for i in range(6)]
                if sx < 0:
                    xs_mid.reverse()
                ys_mid = [by - PAGE_HALF_D - 0.003, by + PAGE_HALF_D + 0.003]
                closed_slab_from_grid(
                    k, xs_mid, ys_mid,
                    lambda x, y: arch_height(x) - 0.032,
                    lambda x, y: arch_height(x) - 0.014,
                    PAGE_MID, PAGE_MID, (PAGE_MID, PAGE_MID, PAGE_MID, PAGE_MID),
                )
                # Top bright cream open spread sheet
                xs_top = [sx * (PAGE_X_MIN + (PAGE_X_MAX - PAGE_X_MIN) * i / 6.0) for i in range(7)]
                if sx < 0:
                    xs_top.reverse()
                ys_top = [by - PAGE_HALF_D, by + PAGE_HALF_D]
                closed_slab_from_grid(
                    k, xs_top, ys_top,
                    lambda x, y: arch_height(x) - 0.016,
                    lambda x, y: arch_height(x),
                    PAGE_CREAM, PAGE_MID, (PAGE_CREAM, PAGE_CREAM, PAGE_MID, PAGE_CREAM),
                )


def build_paste_pot(k):
    """Side horizontal brass ledge (+X flank) holding a stubby ceramic paste pot & bristle brush."""
    shelf_x = 0.57
    shelf_y = -0.02
    shelf_z = 1.03
    shelf_r = 0.125

    with k.using("lectern_body"):
        with k.part.region(bevel=0):
            # Forged bolted iron cantilever bracket tying shelf solidly into desk underside & side
            k.beam((0.36, shelf_y, 1.02), (shelf_x, shelf_y, shelf_z - 0.022), 0.042, 0.036, IRON_DARK, up=Z)
            k.beam((0.29, shelf_y, 0.90), (shelf_x - 0.03, shelf_y, shelf_z - 0.025), 0.032, 0.032, IRON, up=Y)
            k.beam((0.29, shelf_y, 0.90), (0.09, shelf_y, 0.87), 0.036, 0.040, IRON_DARK, up=Z)
            # Dark terracotta/iron band collar around ceramic pot waist so it reads unmistakably as stoneware
            k.lathe(
                frame((shelf_x, shelf_y, shelf_z + 0.052), Z),
                [(0.0, 0.089), (0.024, 0.089)],
                8,
                POT_COLLAR,
            )
            # Dark rim lip under the paste dome for crisp depth cue
            k.torus((shelf_x, shelf_y, shelf_z + 0.156), Z, 0.054, 0.008, 8, 5, POT_COLLAR)
            # Sticking-out wooden brush handle leaning boldly out of the paste pot
            b_base = Vector((shelf_x - 0.014, shelf_y + 0.006, shelf_z + 0.115))
            b_dir = Vector((0.48, -0.22, 0.85)).normalized()
            b_mid = b_base + b_dir * 0.095
            b_tip = b_base + b_dir * 0.295
            k.cyl(b_mid, b_tip, 0.012, 6, BRUSH_WOOD, r2=0.008)
            # Slight overlap into shaft end so cap rings never coincide into nonmanifold edges
            k.lathe(
                frame(b_tip - b_dir * 0.008, b_dir),
                [(0.0, 0.009), (0.026, 0.013), (0.044, 0.006)],
                6,
                [BRUSH_WOOD, OAK_DARK],
            )
            # Flared bristle tuft partly buried in the paste fill
            k.cyl(b_base - b_dir * 0.018, b_base + b_dir * 0.052, 0.024, 6, BRISTLE, r2=0.017)

    with k.using("lectern_trim"):
        with k.part.region(bevel=0):
            # Horizontal burnished brass shelf disc & retaining gallery collar
            k.lathe(
                frame((shelf_x, shelf_y, shelf_z - 0.024), Z),
                [(0.0, shelf_r - 0.014), (0.010, shelf_r), (0.024, shelf_r), (0.034, shelf_r - 0.008)],
                8,
                [BRASS_DARK, BRASS, BRASS_BRIGHT],
            )
            k.torus((shelf_x, shelf_y, shelf_z + 0.028), Z, shelf_r - 0.012, 0.010, 8, 5, BRASS)
            # Brass gallery stanchions connecting ledge rim to guard ring
            for i in range(4):
                a = i * math.pi / 2 + math.pi / 4
                px = shelf_x + math.cos(a) * (shelf_r - 0.012)
                py = shelf_y + math.sin(a) * (shelf_r - 0.012)
                k.cyl((px, py, shelf_z + 0.002), (px, py, shelf_z + 0.028), 0.008, 6, BRASS_DARK)

            # Stubby glazed ceramic paste pot seated cleanly ON shelf top (z = shelf_z + 0.008)
            k.lathe(
                frame((shelf_x, shelf_y, shelf_z + 0.008), Z),
                [
                    (0.0, 0.068),
                    (0.018, 0.078),
                    (0.058, 0.086),
                    (0.104, 0.076),
                    (0.128, 0.058),
                    (0.148, 0.068),
                    (0.156, 0.058),
                ],
                8,
                [CERAMIC_BAND, CERAMIC, CERAMIC, CERAMIC, CERAMIC_BAND, CERAMIC],
            )
            # Full cream paste dome crowning the open mouth ("The paste pot is full and has been waiting.")
            k.lathe(
                frame((shelf_x, shelf_y, shelf_z + 0.146), Z),
                [(0.0, 0.052), (0.016, 0.044), (0.026, 0.022), (0.030, 0.0)],
                8,
                PASTE,
            )
            # Brass ferrule clamping the brush bristles to the wooden handle
            b_base = Vector((shelf_x - 0.014, shelf_y + 0.006, shelf_z + 0.115))
            b_dir = Vector((0.48, -0.22, 0.85)).normalized()
            k.cyl(b_base + b_dir * 0.048, b_base + b_dir * 0.098, 0.018, 6, BRASS_BRIGHT, r2=0.013)


def lectern(k):
    build_stand(k)
    build_desk_and_crest(k)
    build_scrapbook(k)
    build_paste_pot(k)


def build(out_dir):
    common.reset()
    polish.enable(bevel=0.012, bevel_min=0.14, sharp_angle=34.0, detail=1)
    k = Kit("CampScrapbookLecternMesh", "lectern_body")
    lectern(k)
    bmesh.ops.recalc_face_normals(k.bm, faces=k.bm.faces[:])
    root = common.empty("CampScrapbookLectern")
    obj = k.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    # Requested marker at Godot (0, 1.35, 0) -> Blender (0, 0, 1.35)
    common.empty("socket_book", (0.0, 0.0, 1.35), root)
    path = os.path.join(out_dir, "camp_scrapbook_lectern.glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    data = open(path, "rb").read()
    g = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    lo, hi = [9e9] * 3, [-9e9] * 3
    for mesh in g["meshes"]:
        for p in mesh["primitives"]:
            acc = g["accessors"][p["attributes"]["POSITION"]]
            lo = [min(a, b) for a, b in zip(lo, acc["min"])]
            hi = [max(a, b) for a, b in zip(hi, acc["max"])]
    m.update({
        "file": os.path.basename(path),
        "sha256": hashlib.sha256(data).hexdigest(),
        "closed": closed,
        "bounds_min": [round(v, 4) for v in lo],
        "bounds_max": [round(v, 4) for v in hi],
    })
    print("LECTERN_EXPORT", json.dumps(m, sort_keys=True))
    return root, closed and all(m[c] <= CAP[c] for c in ("tris", "verts", "draws"))


def preview(root, outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "ice", 0.45))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0.0))
    bpy.context.active_object.data.materials.append(common._flat("ground", "sandstone"))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.4
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(46), math.radians(10), math.radians(-38))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.angle_y = math.radians(34)
    cam.data.sensor_fit = "VERTICAL"
    scene.render.resolution_x, scene.render.resolution_y = 512, 640
    os.makedirs(outdir, exist_ok=True)
    paths = []
    t = Vector((0.06, 0.0, 0.96))
    dist = 3.55
    for yaw in (0, 50, 145, 265):
        a = math.radians(yaw)
        cam.location = t + Vector((math.sin(a) * dist, -math.cos(a) * dist, 1.05))
        common._look(cam, t)
        path = os.path.join(outdir, "camp_scrapbook_lectern_%03d.png" % yaw)
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        paths.append(path)
    sheet = os.path.join(outdir, "camp_scrapbook_lectern_sheet.png")
    subprocess.run(["montage", *paths, "-tile", "4x", "-geometry", "+4+4", "-background", "#242a28", sheet], check=True)
    print("SHEET", sheet)

    # Close-up hero inspection shot of open scrapbook, comic panels, ribbon & paste pot
    scene.render.resolution_x, scene.render.resolution_y = 800, 600
    t_close = Vector((0.10, -0.06, 1.18))
    cam.location = t_close + Vector((0.46, -1.32, 0.88))
    common._look(cam, t_close)
    close_path = os.path.join(outdir, "camp_scrapbook_lectern_closeup.png")
    scene.render.filepath = close_path
    bpy.ops.render.render(write_still=True)
    print("CLOSEUP", close_path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=OUT_DIR)
    ap.add_argument("--preview")
    args = ap.parse_args(argv)
    root, ok = build(args.out_dir)
    if args.preview:
        preview(root, args.preview)
    if not ok:
        raise SystemExit("camp_scrapbook_lectern: over budget or open")


if __name__ == "__main__":
    main()
