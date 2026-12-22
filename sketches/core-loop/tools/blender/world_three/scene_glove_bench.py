"""World 3 scene: w3_glove_bench (pale pegboard behind low empty bench, hanging gloves).

Tall bleached ash pegboard (3.60 m wide x 1.72 m high above the low empty seat)
capped with a dark weather plank, standing on slope-fitted legs with one uphill
storm tie rope built at runtime in world3_scenes.gd.

Five wooden pegs in a row facing the incoming ball (+Z); four pairs of limp
leather work gloves hang by their cuffs at ~2.0x life size, fingers down:
  - Slot 0 (-1.26): very large dark-oiled heavy rigging gloves
  - Slot 1 (-0.63): empty peg over a dark unbleached print of one hanging pair
  - Slot 2 ( 0.00): mended raw-canvas gloves with dark contrasting cross-stitches
  - Slot 3 (+0.63): very small narrow brown-tan leather gloves
  - Slot 4 (+1.26): weathered leather gloves with charred burnt fingertips

No card plaques, no text, no sign, no teal, no stripes, nothing glowing, no
collision.

Outputs:
  assets/models/world_three/w3_glove_bench.glb
  assets/models/world_three/w3_glove_bench_lod1.glb
  assets/models/world_three/w3_glove_bench_lod2.glb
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

C_BOARD_A = (0.94, 0.90, 0.82)         # sun-bleached pale ash plank (paler than cloth!)
C_BOARD_B = (0.89, 0.85, 0.77)         # subtle plank-to-plank shade
C_BOARD_C = (0.96, 0.92, 0.84)         # brightest weathered plank
C_SOFT_PRINT = (0.81, 0.77, 0.70)      # ~12% darker than surrounding pale board (no fingers)
C_PEG_WORN = (0.92, 0.85, 0.70)        # longer worn pale wood on empty peg (variant B)
C_CAP_DARK = (0.24, 0.21, 0.18)        # dark overhanging top weather cap plank
C_BENCH_SEAT = (0.72, 0.67, 0.59)      # weathered ash low empty seat
C_BENCH_FRAME = (0.58, 0.53, 0.46)     # apron / posts / pegs
C_PEG = (0.40, 0.34, 0.28)             # slightly darker pegs

C_GLOVE_LARGE = (0.34, 0.24, 0.16)     # very large heavy dark oiled leather
C_GLOVE_LARGE_CUFF = (0.24, 0.17, 0.12)
C_GLOVE_MEND = (0.72, 0.65, 0.52)      # mended raw canvas (contrasts clearly on pale board)
C_GLOVE_THREAD = (0.14, 0.11, 0.09)    # bold dark contrasting cross-stitches
C_GLOVE_SMALL = (0.55, 0.44, 0.33)     # very small warm-brown leather
C_GLOVE_BURN = (0.46, 0.36, 0.26)      # weathered mid-brown leather (burnt tips)
C_CHAR = (0.09, 0.08, 0.08)            # matte charred fingertips

PEG_Y = 1.38
BOARD_Z = -0.34
SLOTS_X = (-1.26, -0.63, 0.00, 0.63, 1.26)
SLOT1_MODE = os.environ.get("SLOT1_MODE", "B").strip().upper()


def _add_hanging_glove(p, slot, peg_x, peg_y, face_z, scale, col, cuff_col,
                       handed=1.0, hang_off_x=0.09, hang_z_off=0.0, sway_x=0.0,
                       mended=False, burnt_tips=False, detail=True):
    """Limp hanging work glove (~2.0x life size) hooked onto the single peg, fingers down.

    No boxes: rounded tube cuff/palm/fingers + drooping separated thumb.
    """
    s = scale * 1.95
    # Stagger left/right gloves subtly in Z so they nest cleanly on the shared peg
    gz = face_z + 0.095 + hang_z_off
    cx = peg_x + hang_off_x

    def pt(lx, ly, lz):
        return (cx + (lx * handed + sway_x * abs(ly)) * s, peg_y + ly * s, gz + lz * s)

    # Short soft cuff tab looping directly onto the peg at (peg_x, peg_y, gz)
    w3.rope_poly(p, slot, [
        (peg_x + hang_off_x * 0.25, peg_y + 0.015, gz),
        (peg_x + hang_off_x * 0.55, peg_y - 0.025 * s, gz + 0.008),
        pt(0.0, -0.048, 0.004),
    ], r=0.024 * s, segs=6, color=cuff_col)
    # Soft open rounded cuff collar hanging directly below the peg loop
    gcyl(p, slot, 0.044 * s, 0.038 * s, 0.072 * s, segs=8,
         at=pt(0.0, -0.064, 0.005), rot=(0.06, 0.0, 0.03 * sway_x), color=cuff_col)

    # Limp rounded palm (two soft overlapping vertical cylinders for organic oval width, zero boxiness)
    for px_off in (-0.019, 0.019):
        gcyl(p, slot, 0.033 * s, 0.036 * s, 0.118 * s, segs=8,
             at=pt(px_off, -0.142, 0.010), rot=(0.05, 0.0, -0.04 * handed), color=col)

    # Separated thumb drooping outward & slightly forward
    th_a = pt(-0.040, -0.115, 0.014)
    th_m = pt(-0.072, -0.162, 0.024)
    th_b = pt(-0.076, -0.212, 0.028)
    w3.rope_poly(p, slot, [th_a, th_m, th_b], r=0.0185 * s, segs=6, color=col)

    # Four thicker limp fingers slightly bent together near the tips
    f_specs = (
        (-0.034, 0.105, -0.025),  # index
        (-0.011, 0.122, -0.008),  # middle
        ( 0.012, 0.112,  0.008),  # ring
        ( 0.034, 0.088,  0.022),  # pinky
    )
    for fi, (fx, flen, pull_x) in enumerate(f_specs):
        fa = pt(fx, -0.189, 0.012)
        fm = pt(fx + pull_x * 0.35, -0.189 - flen * 0.54, 0.020)
        fb = pt(fx + pull_x * 0.85, -0.189 - flen * 1.00, 0.015)
        tip_col = C_CHAR if (burnt_tips and fi in (0, 1)) else col
        w3.rope_poly(p, slot, [fa, fm], r=0.0155 * s, segs=6, color=col)
        w3.rope_poly(p, slot, [fm, fb], r=0.0140 * s, segs=6, color=tip_col)

    if mended and detail:
        # Bold dark contrasting whip-stitches across the hanging palm & thumb base
        for sy in (-0.115, -0.145, -0.173):
            w3.rope_poly(p, slot, [pt(-0.038, sy - 0.008, 0.046), pt(0.038, sy + 0.008, 0.046)],
                         r=0.0065 * s, segs=4, color=C_GLOVE_THREAD)
            w3.rope_poly(p, slot, [pt(-0.038, sy + 0.008, 0.046), pt(0.038, sy - 0.008, 0.046)],
                         r=0.0065 * s, segs=4, color=C_GLOVE_THREAD)
        w3.rope_poly(p, slot, [pt(-0.064, -0.139, 0.044), pt(-0.030, -0.163, 0.044)],
                     r=0.0065 * s, segs=4, color=C_GLOVE_THREAD)


def _add_soft_missing_print(p, cx, peg_y, face_z):
    """Variant A: subtle ~12% darker single rounded shadow-stain flush on plank, no fingers."""
    pz = face_z + 0.005
    # Flat vertical rounded stain covering the silhouette of the missing pair (no fingers)
    gcyl(p, "ash_spar", 0.22, 0.22, 0.010, segs=16, at=(cx, peg_y - 0.35, pz),
         rot=(math.pi / 2, 0.0, 0.0), color=C_SOFT_PRINT)
    cbox(p, "ash_spar", (0.44, 0.26, 0.010), (cx, peg_y - 0.23, pz), C_SOFT_PRINT, ch=0.003)
    gcyl(p, "ash_spar", 0.19, 0.19, 0.010, segs=14, at=(cx, peg_y - 0.11, pz),
         rot=(math.pi / 2, 0.0, 0.0), color=C_SOFT_PRINT)


def _add_bench_and_pegboard(p):
    """Low empty weathered ash bench + tall pale upright-plank pegboard with dark top cap."""
    # Low empty bench seat (top at y = +0.09, legs attached below at runtime)
    for pz in (-0.17, 0.17):
        cbox(p, "ash_beam", (3.60, 0.09, 0.30), (0.0, 0.045, pz), C_BENCH_SEAT, ch=0.016)
    for pz in (-0.28, 0.28):
        cbox(p, "ash_beam", (3.44, 0.14, 0.12), (0.0, -0.07, pz), C_BENCH_FRAME, ch=0.012)
    for px in (-1.56, 0.0, 1.56):
        cbox(p, "ash_beam", (0.14, 0.14, 0.62), (px, -0.07, 0.0), C_BENCH_FRAME, ch=0.012)

    # Sturdy vertical corner posts framing the tall pegboard (seat +0.09 -> cap +1.84)
    for px in (-1.68, 1.68):
        cbox(p, "ash_spar", (0.16, 1.88, 0.16), (px, 0.90, BOARD_Z - 0.04), C_BENCH_FRAME, ch=0.016)
    # Two horizontal back stringers holding the upright planks
    for ry in (0.48, 1.38):
        cbox(p, "ash_beam", (3.48, 0.10, 0.10), (0.0, ry, BOARD_Z - 0.09), C_BENCH_FRAME, ch=0.012)

    # Pale sun-bleached upright planks (15 planks across 3.24 m, tight narrow seams)
    board_cols = (C_BOARD_A, C_BOARD_B, C_BOARD_C)
    n_planks = 15
    pw = 3.24 / n_planks
    for i in range(n_planks):
        bx = -1.62 + pw * (i + 0.5)
        cbox(p, "ash_spar", (pw - 0.012, 1.68, 0.065), (bx, 0.95, BOARD_Z),
             board_cols[i % 3], ch=0.008)

    # Dark overhanging cap plank across top so the silhouette pops sharply against the cloth
    cbox(p, "ash_beam", (3.76, 0.12, 0.30), (0.0, 1.84, BOARD_Z + 0.02), C_CAP_DARK, ch=0.016)

    # Five sturdy wooden pegs in a row along the upper third (facing +Z)
    face_z = BOARD_Z + 0.032
    for idx, sx in enumerate(SLOTS_X):
        is_empty_b = (idx == 1 and SLOT1_MODE == "B")
        plen = 0.34 if is_empty_b else 0.22
        pcol = C_PEG_WORN if is_empty_b else C_PEG
        prad = 0.040 if is_empty_b else 0.036
        gcyl(p, "ash_beam", prad, prad * 0.80, plen, segs=8,
             at=(sx, PEG_Y, face_z + plen * 0.5 - 0.01),
             rot=(math.pi / 2, 0.0, 0.0), color=pcol)
        gcyl(p, "ash_beam", prad * 1.24, prad * 1.02, 0.042 if is_empty_b else 0.035, segs=8,
             at=(sx, PEG_Y, face_z + plen - 0.01),
             rot=(math.pi / 2, 0.0, 0.0), color=pcol)


def _add_five_pegs_contents(p, detail=True):
    """Four hanging limp glove pairs + slot 1 empty with dark unbleached shadow-print."""
    face_z = BOARD_Z + 0.032

    # Slot 0: VERY LARGE heavy dark-oiled rigging gloves
    cx = SLOTS_X[0]
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.22, C_GLOVE_LARGE, C_GLOVE_LARGE_CUFF,
                       handed=-1.0, hang_off_x=-0.145, hang_z_off=0.025, sway_x=-0.04, detail=detail)
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.22, C_GLOVE_LARGE, C_GLOVE_LARGE_CUFF,
                       handed=1.0, hang_off_x=0.145, hang_z_off=-0.015, sway_x=0.05, detail=detail)

    # Slot 1: Variant A = soft ~12% darker single shape; Variant B = bare board, longer shiny empty peg
    if SLOT1_MODE == "A":
        _add_soft_missing_print(p, SLOTS_X[1], PEG_Y, face_z)

    # Slot 2: MENDED pale raw-canvas gloves with bold dark contrasting cross-stitches
    cx = SLOTS_X[2]
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.00, C_GLOVE_MEND, C_BENCH_FRAME,
                       handed=-1.0, hang_off_x=-0.125, hang_z_off=0.020, sway_x=0.03, mended=True, detail=detail)
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.00, C_GLOVE_MEND, C_BENCH_FRAME,
                       handed=1.0, hang_off_x=0.125, hang_z_off=-0.012, sway_x=-0.02, mended=True, detail=detail)

    # Slot 3: VERY SMALL narrow warm-brown leather gloves
    cx = SLOTS_X[3]
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 0.72, C_GLOVE_SMALL, C_GLOVE_MEND,
                       handed=-1.0, hang_off_x=-0.095, hang_z_off=0.016, sway_x=-0.03, detail=detail)
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 0.72, C_GLOVE_SMALL, C_GLOVE_MEND,
                       handed=1.0, hang_off_x=0.095, hang_z_off=-0.010, sway_x=0.04, detail=detail)

    # Slot 4: BURNT FINGERTIPS (lightning yard)
    cx = SLOTS_X[4]
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.04, C_GLOVE_BURN, C_GLOVE_LARGE_CUFF,
                       handed=-1.0, hang_off_x=-0.128, hang_z_off=0.020, sway_x=-0.02, detail=detail)
    _add_hanging_glove(p, "canvas", cx, PEG_Y, face_z, 1.04, C_GLOVE_BURN, C_GLOVE_LARGE_CUFF,
                       handed=1.0, hang_off_x=0.128, hang_z_off=-0.014, sway_x=0.04, burnt_tips=True, detail=detail)


def build(detail=True):
    w3.setup_w3_slots()
    root = common.empty("w3_glove_bench")
    base = Part("Base")
    _add_bench_and_pegboard(base)
    _add_five_pegs_contents(base, detail=detail)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def _export_dec(root, out_name, ratio, max_tris):
    for o in list(common.tree(root)):
        if o.type != "MESH":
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
    return w3.export_w3(root, "w3_glove_bench", max_tris=max_tris, max_draws=6, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_glove_bench", max_tris=6000, max_draws=6)
    _export_dec(near_root, "w3_glove_bench_lod1", ratio=0.55, max_tris=4000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_glove_bench_lod2", ratio=0.40, max_tris=2500)


if __name__ == "__main__":
    main()
