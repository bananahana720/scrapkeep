"""Powerhouse tailrace steel folding shutter (4 x 14 x 0.4 m), whole and folded in two.

Three shutters stand side-by-side in the 12 x 14 m tailrace mouth.
- ph_steel_shutter.glb (park_large, 3 draws — separate hinged nodes!):
  * `ShutterGuide`: anchored side U-channels, lintel head box, floor sill threshold.
  * `UpperLeaf` (pivot at top hinge y = 13.8 m): corrugated steel slats, stiffeners,
    barrel hinge knuckles along the center fold line (y = 7.0 m).
  * `LowerLeaf` (pivot right on center fold hinge y = 7.0 m): matching corrugated slats,
    station/caution weathered stripe, bottom lifting rings, heavy flood tide line at y = 3.85 m.
  When a ball hits, UpperLeaf rotates forward from top and LowerLeaf folds along y = 7.0 m
  and drops onto the threshold — it does NOT vanish!
- ph_steel_shutter_folded.glb (park_large, 2 draws: guides + folded leaves):
  Resting folded-in-two state with leaves hinged outward (+Z, ball direction) and slumped
  over the floor sill!

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_steel_shutter.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbolt, mix3, mul3  # noqa: E402
import common  # noqa: E402

W = 4.0
H = 14.0
D = 0.40
TRACK_W = 0.24
LEAF_W = W - 2 * TRACK_W + 0.08  # sits inside side U-channel guides
HINGE_Y = 7.0
TOP_Y = 13.72
BOT_Y = 0.12


def shutter_rust(col, gx, gy, gz, nx, ny, nz):
    # Subtle rust drip under center hinge line and bottom edge
    if HINGE_Y - 0.9 < gy < HINGE_Y + 0.15:
        t = (gy - (HINGE_Y - 0.9)) / 1.05
        col = mix3(col, ph.C_RUST, 0.35 * t)
    if gy < 0.75:
        col = mix3(col, ph.C_RUST_DK, 0.42 * (1.0 - gy / 0.75))
    return col


def _build_guide(p):
    # Left & right heavy vertical U-channel tracks (anchored to jamb concrete)
    for sx in (-1.0, 1.0):
        tx = sx * (W * 0.5 - TRACK_W * 0.5)
        cbox(p, "teal_paint", (TRACK_W, H, D * 0.28), (tx, H * 0.5, D * 0.36), ph.C_TEAL_DK, ch=0.015)
        cbox(p, "teal_paint", (TRACK_W, H, D * 0.28), (tx, H * 0.5, -D * 0.36), ph.C_TEAL_DK, ch=0.015)
        cbox(p, "teal_paint", (0.08, H, D), (sx * (W * 0.5 - 0.04), H * 0.5, 0.0), ph.C_TEAL_DK, ch=0.012)
    # Top lintel housing
    cbox(p, "teal_paint", (W, H - TOP_Y, D), (0.0, 0.5 * (H + TOP_Y), 0.0), ph.C_TEAL, ch=0.02)
    # Floor threshold sill plate
    cbox(p, "teal_paint", (W, BOT_Y, D), (0.0, BOT_Y * 0.5, 0.0), ph.C_RUST_DK, ch=0.015)


def _build_leaf(p, y0, y1, is_lower):
    lh = y1 - y0
    cy = 0.5 * (y0 + y1)
    # Solid steel leaf backing plate
    gbox(p, "teal_paint", (LEAF_W, lh - 0.04, 0.14), (0.0, cy, 0.0), ph.C_TEAL)

    # Corrugated horizontal slat ribs (real depth so dawn sunlight rakes across them!)
    slat_step = 0.52
    y = y0 + 0.28
    k = 0
    while y < y1 - 0.20:
        col = ph.C_TEAL
        if is_lower and 0.85 < y < 1.65:
            # Weathered diagonal/horizontal station warning stripe band
            col = ph.C_STENCIL if (k % 2 == 0) else ph.C_HAZARD
        cbox(p, "teal_paint", (LEAF_W - 0.12, 0.22, 0.22), (0.0, y, 0.0), col, ch=0.02)
        y += slat_step
        k += 1

    # Vertical edge & center stiffener channels + bolted cross plates
    for sx in (-LEAF_W * 0.5 + 0.12, 0.0, LEAF_W * 0.5 - 0.12):
        cbox(p, "teal_paint", (0.14, lh - 0.08, 0.26), (sx, cy, 0.0), ph.C_TEAL_DK, ch=0.015)

    # Heavy barrel hinge knuckles right along the y = HINGE_Y fold line (interlocking!)
    hinge_x = (-1.35, -0.45, 0.45, 1.35) if is_lower else (-0.90, 0.0, 0.90)
    for hx in hinge_x:
        gcyl(p, "teal_paint", 0.085, 0.085, 0.28, (hx, HINGE_Y, 0.14), ph.C_RUST, segs=8, rot=(0, math.pi / 2, 0))
    # Continuous hinge pin bar visual on lower leaf
    if is_lower:
        gcyl(p, "teal_paint", 0.04, 0.04, LEAF_W - 0.2, (0.0, HINGE_Y, 0.14), ph.C_STEEL_DK, segs=6, rot=(0, math.pi / 2, 0))
        # Steel lifting rings near bottom corners (shows how crews hauled it!)
        for rx in (-1.25, 1.25):
            for fz in (-1.0, 1.0):
                p.ring("teal_paint", 0.09, 0.14, 0.04, segs=10, loc=ph.g(rx, 0.65, fz * 0.15), rot=(math.pi / 2, 0, 0), color=ph.C_RUST)
    else:
        # Top hinge barrels anchored under the lintel
        for hx in (-1.2, 0.0, 1.2):
            gcyl(p, "teal_paint", 0.08, 0.08, 0.30, (hx, TOP_Y - 0.02, 0.12), ph.C_RUST, segs=8, rot=(0, math.pi / 2, 0))

    # Bolt rivets on stiffeners
    for sx in (-LEAF_W * 0.5 + 0.12, LEAF_W * 0.5 - 0.12):
        for by_t in (0.15, 0.5, 0.85):
            by = y0 + lh * by_t
            gbolt(p, "teal_paint", (sx, by, 0.13), (0, 0, 1), r=0.032, h=0.03)
            gbolt(p, "teal_paint", (sx, by, -0.13), (0, 0, -1), r=0.032, h=0.03)


def build_whole():
    ph.setup_slots()
    root = common.empty("SteelShutter")

    guide = Part("ShutterGuide")
    _build_guide(guide)
    ph.paint_height_weather(guide, tide=1.0, stain_fn=shutter_rust)
    ph.finish_part(guide, origin_g=(0, 0, 0), parent=root)

    upper = Part("UpperLeaf")
    _build_leaf(upper, HINGE_Y, TOP_Y, is_lower=False)
    ph.paint_height_weather(upper, tide=0.0, stain_fn=shutter_rust)
    # Pivot cleanly at TOP_Y so runtime folds it from the top lintel!
    ph.finish_part(upper, origin_g=(0, TOP_Y, 0), parent=root)

    lower = Part("LowerLeaf")
    _build_leaf(lower, BOT_Y, HINGE_Y, is_lower=True)
    ph.paint_height_weather(lower, tide=1.0, stain_fn=shutter_rust)
    # Pivot cleanly on HINGE_Y so runtime folds it along the hinge line!
    ph.finish_part(lower, origin_g=(0, HINGE_Y, 0), parent=root)

    ph.check_and_export(root, "ph_steel_shutter", max_tris=16000, max_draws=3)


def build_folded():
    """Static resting state: folded in two along the center hinge line and dropped onto the sill (+Z outward)."""
    ph.setup_slots()
    root = common.empty("SteelShutterFolded")

    guide = Part("ShutterGuideFolded")
    _build_guide(guide)
    ph.paint_height_weather(guide, tide=1.0, stain_fn=shutter_rust)
    ph.finish_part(guide, origin_g=(0, 0, 0), parent=root)

    # Exact accordion fold geometry:
    # Both leaves meet cleanly at the barrel hinge crease (0, y_hinge, z_hinge).
    # Lower leaf bottom edge rests on the floor sill (y = BOT_Y, z = 0).
    # Upper leaf top edge stays slid down inside the side U-channel tracks (y = y_hinge + y_span_u, z = 0).
    z_hinge = 5.6
    len_l = HINGE_Y - BOT_Y   # 6.88 m
    len_u = TOP_Y - HINGE_Y   # 6.72 m
    y_span_l = math.sqrt(len_l * len_l - z_hinge * z_hinge)
    y_span_u = math.sqrt(len_u * len_u - z_hinge * z_hinge)
    y_hinge = BOT_Y + y_span_l
    # In Blender coords (x, -z, y):
    #   +Y Godot up is +Z Blender; +Z Godot outward is -Y Blender.
    #   Rotating +Z Blender toward -Y Blender (outward +Z Godot) is rot_x = +angle.
    #   UpperLeaf extends +Z Blender from its hinge origin -> rot_x = +alpha bends top INWARD (-Y -> wait:
    #   R_x(a) * (0,0,1) = (0, -sin(a), cos(a)) -> Godot (0, cos(a), +sin(a))!).
    #   So to put top edge at (0, +y_span_u, -z_hinge) relative to hinge, use rot_x = -alpha!
    #   LowerLeaf extends -Z Blender from its hinge origin -> R_x(+beta) * (0,0,-1) = (0, +sin(b), -cos(b))
    #   -> Godot (0, -cos(b), -sin(b)), putting bottom edge EXACTLY back at (0, BOT_Y, 0)!
    alpha = math.atan2(z_hinge, y_span_u)
    beta = math.atan2(z_hinge, y_span_l)

    upper = Part("UpperLeafFolded")
    _build_leaf(upper, HINGE_Y, TOP_Y, is_lower=False)
    ph.paint_height_weather(upper, tide=0.0, stain_fn=shutter_rust)
    upper_obj = ph.finish_part(upper, origin_g=(0, HINGE_Y, 0.0), parent=root)
    upper_obj.location = ph.g(0.0, y_hinge, z_hinge)
    upper_obj.rotation_euler = (-alpha, 0.0, 0.0)

    lower = Part("LowerLeafFolded")
    _build_leaf(lower, BOT_Y, HINGE_Y, is_lower=True)
    ph.paint_height_weather(lower, tide=1.0, stain_fn=shutter_rust)
    lower_obj = ph.finish_part(lower, origin_g=(0, HINGE_Y, 0.0), parent=root)
    lower_obj.location = ph.g(0.0, y_hinge, z_hinge)
    lower_obj.rotation_euler = (beta, 0.0, 0.0)

    ph.check_and_export(root, "ph_steel_shutter_folded", max_tris=16000, max_draws=3)


if __name__ == "__main__":
    build_whole()
    build_folded()
