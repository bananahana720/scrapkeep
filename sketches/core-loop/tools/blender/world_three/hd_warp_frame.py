"""Highdraft kit piece: hd_warp_frame (6.0 m wide x 9.0 m high).

A real standing weavers' loom (replaces the pale white ladder!):
- Heavy weathered timber A-frame with pegged cross-braces & bolted skids.
- Top warp beam with wooden ratchet gear/pegs feeding taut vertical warp threads
  (`Threads` node, ochre/raw linen/charcoal — NO bright blue or red candy stripes!)
  down through two horizontal lease/heddle rods. `Threads` snaps cleanly when hit!
- Finished woven cloth rolled thick along the lower cloth beam (`Base` foot-side,
  clear of the central opening) and a hanging swath along the outer frame edge.
- Hanging carved stone tension weights tied on hemp loops behind the lower beam.
- A wooden boat shuttle wedged sideways between the shed threads.
- Human scale: a low wooden weaver's bench with splayed pegged legs beside the left
  post, wooden beater/comb resting against the frame, small yarn basket/spool.
- Preserves exact node contract (`Base`, `Threads` pivoted at (0, 4.5, 0)) & 7-draw cap.

Outputs:
  assets/models/world_three/hd_warp_frame.glb
  assets/models/world_three/hd_warp_frame_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def _weavers_bench(p, at_g):
    cx, cy, cz = at_g
    # Beveled plank seat (~0.48 m high, made for one seated weaver)
    cbox(p, "ash_planks", (1.32, 0.10, 0.46), (cx, cy + 0.48, cz), w3.C_HD_WOOD_LT, ch=0.02)
    for sx in (-0.48, 0.48):
        for sz in (-0.14, 0.14):
            gbeam(p, "ash_spar", (cx + sx * 1.12, cy - 0.36, cz + sz * 1.35), (cx + sx, cy + 0.46, cz + sz), 0.075, w3.C_HD_WOOD_DK)
        gbeam(p, "ash_beam", (cx + sx * 1.06, cy + 0.18, cz - 0.17), (cx + sx * 1.06, cy + 0.18, cz + 0.17), 0.06, w3.C_HD_WOOD)
    gbeam(p, "ash_beam", (cx - 0.56, cy + 0.18, cz), (cx + 0.56, cy + 0.18, cz), 0.065, w3.C_HD_WOOD)


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_warp_frame")

    base = Part("Base")
    # Heavy weathered timber A-frame uprights framing a 4.6 m clear opening
    for sx in (-1.0, 1.0):
        px = sx * 2.55
        cbox(base, "ash_planks", (0.96, 0.72, 2.55), (px, 0.0, 0.0), w3.C_HD_WOOD_DK, ch=0.03)
        gbeam(base, "ash_spar", (px, 0.34, -0.78), (px, 8.65, -0.18), 0.34, w3.C_HD_WOOD)
        gbeam(base, "ash_spar", (px, 0.34, 0.78), (px, 8.65, 0.18), 0.34, w3.C_HD_WOOD_LT)
        # Iron anchor straps bolting uprights to skids
        cbox(base, "cast_bronze", (0.42, 0.46, 0.16), (px, 0.42, 0.78), w3.C_HD_IRON, ch=0.015)
        cbox(base, "cast_bronze", (0.42, 0.46, 0.16), (px, 0.42, -0.78), w3.C_HD_IRON, ch=0.015)
        # Mid cross-tie block + iron bobbin spindle + wooden ratchet wheel
        cbox(base, "ash_beam", (0.40, 0.36, 1.24), (px, 2.85, 0.0), w3.C_HD_WOOD_DK, ch=0.025)
        gcyl(base, "cast_bronze", 0.16, 0.16, 0.68, segs=8, at=(px + sx * 0.24, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_HI)
        # Small pegged side ladder rungs (0.30 m spacing) for reaching the upper warp beam!
        if sx < 0:
            for ri in range(10):
                ry = 1.05 + ri * 0.30
                gbeam(base, "ash_beam", (px - 0.12, ry, -0.58), (px - 0.12, ry, 0.58), 0.048, w3.C_HD_WOOD_NEW)

    # Heavy top header beam + wound upper warp roller + wooden ratchet wheel on right end
    cbox(base, "ash_beam", (6.15, 0.52, 0.72), (0.0, 8.68, 0.0), w3.C_HD_WOOD_DK, ch=0.04)
    gcyl(base, "ash_beam", 0.30, 0.30, 5.15, segs=10, at=(0.0, 8.15, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD)
    ring_g(base, "cast_bronze", 0.26, 0.46, 0.14, segs=10, at=(2.62, 8.15, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)

    # Lower cloth beam (thick rolled finished cloth!) grounded low along y = 0.42 m
    gcyl(base, "canvas", 0.34, 0.34, 4.75, segs=10, at=(0.0, 0.46, -0.45), rot=(0, math.pi / 2, 0), color=w3.C_HD_CANVAS_OCHRE)
    gcyl(base, "ash_beam", 0.18, 0.18, 5.35, segs=8, at=(0.0, 0.46, -0.45), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)
    # Finished cloth panel gathered smoothly down the rear edge / lower third side-skirt + woven weft bands
    w3.canvas_sheet(base, "canvas", (-2.25, 0.46, -0.45), (2.25, 0.46, -0.45), (2.25, 2.95, -0.22), (-2.25, 2.95, -0.22),
                    thick=0.09, sag=-0.10, nx=8, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, -1))
    for wy_band, w_col in ((1.05, w3.C_HD_CANVAS_DK), (1.78, w3.C_HD_WOOD_DK), (2.42, w3.C_HD_CANVAS_DK)):
        wz_band = -0.45 + (wy_band - 0.46) / (2.95 - 0.46) * 0.23
        cbox(base, "canvas", (4.54, 0.14, 0.13), (0.0, wy_band, wz_band), w_col, ch=0.015)
    # Subtle woven top hem valance
    w3.canvas_sheet(base, "canvas", (-2.55, 7.65, 0.30), (2.55, 7.65, 0.30), (2.55, 8.55, 0.34), (-2.55, 8.55, 0.34),
                    thick=0.08, sag=0.10, nx=6, nz=2, stripe_v=None, color=w3.C_HD_CANVAS_DK, sag_dir=(0, 0, 1))

    # Diagonal top corner brace struts
    for sx in (-1.0, 1.0):
        gbeam(base, "ash_beam", (sx * 2.45, 7.05, 0.0), (sx * 1.40, 8.52, 0.0), 0.20, w3.C_HD_WOOD_DK)

    # Hanging carved stone tension weights behind the lower beam (what keeps warp threads taut!)
    for wi in range(7):
        wx = -1.80 + wi * 0.60
        wy = 1.05 + (wi % 2) * 0.28
        cbox(base, "cast_bronze", (0.34, 0.42, 0.28), (wx, wy, -0.88), w3.C_HD_STONE_WT, ch=0.035)
        w3.rope_poly(base, "canvas", [(wx, wy + 0.20, -0.88), (wx, 2.90, -0.24)], r=0.036, segs=5, color=w3.C_HD_ROPE_LT)

    # Human-scale weaver's bench beside left post + spare yarn spool + resting beater comb (footed to y=-0.36)
    _weavers_bench(base, (-3.65, 0.0, 0.45))
    gcyl(base, "canvas", 0.26, 0.22, 0.84, segs=8, at=(3.42, 0.06, 0.55), color=w3.C_HD_CANVAS)
    gbeam(base, "ash_spar", (2.82, -0.36, 0.92), (2.72, 1.55, 0.55), 0.08, w3.C_HD_WOOD_NEW)

    # Threads: own separate node strung tightly with weathered linen/ochre/charcoal warp threads (snaps when hit!)
    threads = Part("Threads")
    palette_cycle = [w3.C_HD_CANVAS, w3.C_HD_CANVAS_OCHRE, w3.C_HD_CANVAS_DK, w3.C_HD_CANVAS, w3.C_HD_WOOD_DK]
    for i in range(15):
        tx = -2.10 + i * 0.30
        col = palette_cycle[i % len(palette_cycle)]
        s = 1.0 if i % 2 == 0 else -1.0
        w3.rope_poly(threads, "canvas", [
            (tx, 2.85, -0.18),
            (tx, 3.60, 0.04 + 0.04 * s),
            (tx, 4.50, 0.08 * s),
            (tx, 5.80, -0.04 - 0.04 * s),
            (tx, 8.15, 0.0),
        ], r=0.052, segs=5, color=col)
    # Two horizontal lease/heddle rods woven across the warp threads (touching every thread!)
    for hy, hz in ((3.6, 0.04), (5.8, -0.04)):
        gbeam(threads, "ash_beam", (-2.28, hy, hz), (2.28, hy, hz), 0.105, w3.C_HD_WOOD_LT)
    # Wooden boat shuttle wedged squarely between the shed threads (zero floating!)
    cbox(threads, "ash_beam", (0.88, 0.14, 0.20), (0.35, 4.45, 0.0), w3.C_HD_WOOD_NEW, ch=0.03, rot=(0, 0, 0.06))

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(threads, (0.0, 4.5, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_warp_frame", max_tris=12000, max_draws=7)
    w3.make_lod1_copy(root, "hd_warp_frame", ratio=0.45, max_tris=5000, max_draws=7)


if __name__ == "__main__":
    main()
