"""Dam plunge pool hero #2 (R2): dam_level_board{,_lod1,_lod2}.glb.

Exact spec (Godot Y-up, metres, origin on floor at base, gauge face looks along -Z):
  - Tall ~14.4 m x ~5.6 m old-kind level gauge board (5.0 m upright frame + footing/eaves):
      * Pale weathered ash/slate backing behind the drum's track so the board separates cleanly
        from the dark rock wall at 110+ m.
      * Heavy dark-iron roof cap at top, heavy bolted feet + rear timber struts at bottom.
      * ZERO digits, ZERO letters: 3 thick dark horizontal marks (EMPTY, MID, FULL) + 4 calm thin ticks.
      * Side red float drum REMOVED so ONLY ONE thing moves (`Needle`).
  - Node `Needle`: thick ~1.2 m high horizontal WORN CREAM float drum (~3.8 m wide) lying across
    the front between twin vertical dark-iron guide rails, with bold dark-iron end rings,
    guide shoes, and shadow gap (NO arrowhead, NO point, NO direction!).
    Moves strictly along Y:
      FULL  -> Needle.position.y = 12.40 m (top thick mark)
      MID   -> Needle.position.y =  7.40 m (middle thick mark)
      EMPTY -> Needle.position.y =  2.40 m (bottom thick mark)
  - Solid box collider: dam_level_board-col-col -> dam_level_board-col.
  - Existing materials (`sluice_iron`, `timber`, `timber_beam`, vertex colour, 0 new shaders,
    0 extra textures, no glow, no red, no teal). Budget <= 3,500 tris, <= 4 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dam_level_board.py
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_x, g, gbeam, hex_bolt_g  # noqa: E402
import common  # noqa: E402

C_IRON = (0.30, 0.32, 0.33)
C_IRON_DK = (0.14, 0.16, 0.17)       # Bold dark iron rails, roof, feet, drum end rings
C_IRON_LT = (0.44, 0.46, 0.47)
C_TIMBER_PALE = (0.64, 0.59, 0.50)   # Pale old weathered timber (vertical uprights/struts)
C_TIMBER_DK = (0.46, 0.42, 0.36)
C_BACK_PALE = (0.62, 0.58, 0.53)     # Pale weathered back behind drum track (stands out vs dark cliff!)
C_BACK_RECESS = (0.40, 0.38, 0.35)   # Subtle darker vertical channel shadow behind the drum
C_MARK_DK = (0.18, 0.20, 0.21)       # Crisp dark horizontal bars on pale back (zero digits/letters!)
C_CREAM_DRUM = (0.97, 0.93, 0.80)    # Bright worn cream STRICTLY on moving horizontal float drum!

NEEDLE_EMPTY_Y = 2.40
NEEDLE_MID_Y = 7.40
NEEDLE_FULL_Y = 12.40
RAIL_X = 2.08
BOARD_H = 14.00
DRUM_Z = -0.78                       # Offset forward so drum casts a crisp shadow gap on pale back!
DRUM_R = 0.60                        # Exact 1.20 m tall horizontal float drum!


def _build_board(lod):
    p = Part("Board")
    ch = 1.0 if lod == 0 else 0.0

    # Heavy bolted footing plinth (exact ground contact y=0.0, 5.6 m wide)
    cbox(p, "sluice_iron", (5.60, 0.52, 1.90), (0.0, 0.26, 0.10), C_IRON_DK, ch=0.04 * ch)
    cbox(p, "sluice_iron", (5.10, 0.38, 1.24), (0.0, 0.68, 0.10), C_IRON, ch=0.03 * ch)

    # Two tall pale old timber outer uprights (vertical grain `timber`, exact 5.0 m span +-2.30 +- 0.26 = +-2.56 m)
    for sx in (-2.30, 2.30):
        cbox(p, "timber", (0.52, 13.00, 0.56), (sx, 7.12, 0.18), C_TIMBER_PALE, ch=0.03 * ch)
        # Heavy dark-iron base shoes anchoring uprights into footing
        cbox(p, "sluice_iron", (0.68, 1.32, 0.72), (sx, 1.14, 0.18), C_IRON_DK, ch=0.03 * ch)

    # Small sloped dark-iron rain roof & heavy timber eaves beam (y = 13.50 .. 14.36 m)
    cbox(p, "timber_beam", (5.48, 0.48, 0.88), (0.0, 13.66, 0.12), C_TIMBER_DK, ch=0.03 * ch)
    cbox(p, "sluice_iron", (5.92, 0.24, 1.72), (0.0, 14.00, -0.22), C_IRON_DK, ch=0.03 * ch)
    cbox(p, "sluice_iron", (5.56, 0.22, 1.02), (0.0, 14.22, -0.02), C_IRON, ch=0.02 * ch)

    # Rear horizontal timber cross-braces (horizontal grain `timber_beam`)
    for cy in (2.20, 6.40, 10.60, 13.00):
        cbox(p, "timber_beam", (4.86, 0.36, 0.28), (0.0, cy, 0.58), C_TIMBER_DK, ch=0.02 * ch)

    # Rear diagonal struts bracing the 14 m board solidly to the ground footing (no lollipop!)
    if lod <= 1:
        for sx in (-2.30, 2.30):
            gbeam(p, "timber", (sx, 0.36, 2.25), (sx, 8.20, 0.38), 0.34, C_TIMBER_PALE)
            cbox(p, "sluice_iron", (0.64, 0.40, 0.64), (sx, 0.20, 2.25), C_IRON_DK, ch=0.025 * ch)

    # Pale weathered backing panel behind the drum's track (4.20 m wide x 12.60 m high, y = 0.82 .. 13.42 m)
    cbox(p, "sluice_iron", (4.20, 12.60, 0.32), (0.0, 7.12, 0.06), C_BACK_PALE, ch=0.03 * ch)
    # Subtle darker outer trim frame along top & bottom edges of pale panel
    cbox(p, "sluice_iron", (4.36, 0.26, 0.40), (0.0, 13.34, 0.04), C_IRON_DK, ch=0.02 * ch)
    cbox(p, "sluice_iron", (4.36, 0.28, 0.42), (0.0, 0.90, 0.04), C_IRON_DK, ch=0.02 * ch)
    # Twin subtle darker recess strips tucked behind the rails to deepen the track shadow!
    for sx in (-RAIL_X + 0.16, RAIL_X - 0.16):
        cbox(p, "sluice_iron", (0.28, 12.20, 0.12), (sx, 7.12, -0.10), C_BACK_RECESS, ch=0.01 * ch)

    # Calm dark horizontal gauge marks on the pale back — ZERO digits, ZERO letters!
    # 3 THICK bars (EMPTY 2.40, MID 7.40, FULL 12.40) + 4 calm thin ticks between them.
    for ty in (NEEDLE_EMPTY_Y, NEEDLE_MID_Y, NEEDLE_FULL_Y):
        cbox(p, "sluice_iron", (3.60, 0.46, 0.10), (0.0, ty, -0.13), C_MARK_DK, ch=0.01 * ch)
    for ty in (4.07, 5.73, 9.07, 10.73):
        cbox(p, "sluice_iron", (2.10, 0.16, 0.07), (0.0, ty, -0.12), C_MARK_DK, ch=0.005 * ch)

    # Twin heavy dark-iron vertical guide rails flanking the drum's track (drum slides cleanly between them!)
    for sx in (-RAIL_X, RAIL_X):
        cbox(p, "sluice_iron", (0.28, 12.76, 0.54), (sx, 7.16, -0.34), C_IRON_DK, ch=0.02 * ch)
        # Front flange lip of each I-rail so drum clearly sits inside a real machine channel
        cbox(p, "sluice_iron", (0.34, 12.70, 0.14), (sx, 7.16, -0.60), C_IRON, ch=0.01 * ch)
        # Heavy bracket ties bolting rails back into the timber uprights every 3 m
        for ty in (1.60, 4.90, 8.20, 11.50):
            cbox(p, "sluice_iron", (0.48, 0.24, 0.52), (sx * 1.04, ty, -0.08), C_IRON_DK, ch=0.01 * ch)

    # Anchor bolts on base footing & upright shoes (LOD0 only)
    if lod == 0:
        for bx in (-2.30, -1.10, 1.10, 2.30):
            hex_bolt_g(p, "sluice_iron", (bx, 0.54, -0.68), (0.0, 1.0, 0.0), r=0.10, h=0.10, color=C_IRON_LT)
        for sx in (-RAIL_X, RAIL_X):
            for ty in (2.40, 5.73, 9.07, 12.40):
                hex_bolt_g(p, "sluice_iron", (sx, ty, -0.68), (0.0, 0.0, -1.0), r=0.06, h=0.06, color=C_IRON_LT)
    return p


def _build_needle(lod):
    """Big horizontal WORN CREAM float drum (~1.2 m high, ~3.8 m wide) with bold dark-iron end rings
    and rail guide shoes. NO arrowhead, NO point, NO direction! Only moving part on the board."""
    p = Part("Needle")
    ch = 1.0 if lod == 0 else 0.0
    segs = 20 if lod == 0 else (12 if lod == 1 else 8)

    # Main bright worn-cream cylindrical float drum lying horizontally across the front (r=0.60 -> 1.20 m high!)
    cyl_x(p, "sluice_iron", DRUM_R, DRUM_R, 3.68, segs, (0.0, 0.0, DRUM_Z), C_CREAM_DRUM)
    # Two subtle slim dark-iron stiffening hoops near the inner thirds for cylindrical shading/readability
    if lod <= 1:
        for hx in (-1.12, 1.12):
            cyl_x(p, "sluice_iron", DRUM_R + 0.035, DRUM_R + 0.035, 0.14, segs, (hx, 0.0, DRUM_Z), C_IRON_DK)

    # Bold heavy dark-iron end rings / cheek collars framing the cream drum (high contrast NOT color alone!)
    for sx in (-1.0, 1.0):
        cyl_x(p, "sluice_iron", DRUM_R + 0.13, DRUM_R + 0.13, 0.30, segs, (sx * 1.84, 0.0, DRUM_Z), C_IRON_DK)
        # End axle boss cap
        cyl_x(p, "sluice_iron", 0.24, 0.20, 0.42, max(8, segs // 2), (sx * 1.98, 0.0, DRUM_Z), C_IRON_LT)
        # Heavy guide carriage shoe wrapping backward around the vertical I-rail at x = +-RAIL_X (no floating gap!)
        cbox(p, "sluice_iron", (0.48, 0.92, 0.78), (sx * RAIL_X, 0.0, -0.46), C_IRON_DK, ch=0.02 * ch)
        # Connecting dark-iron arm bridging drum end ring solidly to guide shoe
        cbox(p, "sluice_iron", (0.36, 0.56, 0.54), (sx * 1.94, 0.0, -0.62), C_IRON, ch=0.02 * ch)
    return p


def _build_collider():
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g(0.0, 7.15, 0.25))
    co = bpy.context.active_object
    co.name = "dam_level_board-col-col"
    co.scale = (5.60, 2.30, 14.30)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return co


def export_lod(suf, lod):
    dw.setup_dw_slots()
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    root = common.empty("dam_level_board")
    board = _build_board(lod)
    needle = _build_needle(lod)
    dw.finish_dw(board, (0.0, 0.0, 0.0), parent=root, rust_strength=0.14)
    # Place Needle at FULL (12.40 m) by default; moves along Y to MID (7.40 m) and EMPTY (2.40 m).
    dw.finish_dw(needle, (0.0, 0.0, 0.0), parent=root, rust_strength=0.03)
    bpy.data.objects["Needle"].location = g(0.0, NEEDLE_FULL_Y, 0.0)
    if lod == 0:
        col = _build_collider()
        col.parent = root
    name = f"dam_level_board{suf}"
    dw.export_dw(root, name, max_tris=3500, max_draws=4)


def main():
    export_lod("", 0)
    export_lod("_lod1", 1)
    export_lod("_lod2", 2)


if __name__ == "__main__":
    main()
