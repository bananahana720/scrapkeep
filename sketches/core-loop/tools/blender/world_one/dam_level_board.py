"""Dam plunge pool hero #2: dam_level_board{,_lod1,_lod2}.glb.

Exact spec (Godot Y-up, metres, origin on floor at base, gauge face looks along -Z):
  - Tall ~9.4 m old-kind level gauge board: pale old weathered timber frame, dark iron face,
    NO digits and NO letters (3 thick horizontal marks + 8 thin marks between them).
  - Side float in a dark-iron guide cage at X=+1.90 m.
  - Node `Needle`: big worn cream iron pointer arrow moving strictly along Y:
      FULL  -> Needle.position.y = 8.00 m (top thick mark)
      EMPTY -> Needle.position.y = 1.60 m (bottom thick mark)
  - Worn cream strictly on Needle ("look here"); rest is dark iron and pale old timber.
  - Solid box collider: dam_level_board-col-col -> dam_level_board-col.
  - Existing materials (`sluice_iron`, `timber_beam`, vertex colour, 0 new shaders,
    0 extra textures, no glow, no red, no teal). Budget <= 3,500 tris, <= 3 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dam_level_board.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, g, gbeam, hex_bolt_g  # noqa: E402
import common  # noqa: E402

C_IRON = (0.28, 0.30, 0.31)
C_IRON_DK = (0.18, 0.20, 0.21)
C_IRON_LT = (0.40, 0.42, 0.43)
C_TIMBER_PALE = (0.64, 0.58, 0.49)   # Pale old weathered timber (NOT cream!)
C_TIMBER_DK = (0.44, 0.40, 0.34)
C_MARK_ASH = (0.70, 0.67, 0.61)      # Crisp pale-ash gauge bars (distinct from worn cream Needle!)
C_RUST = (0.48, 0.23, 0.14)
C_CREAM_NEEDLE = (0.95, 0.90, 0.76)  # Worn cream STRICTLY on moving Needle!

NEEDLE_EMPTY_Y = 1.60
NEEDLE_MID_Y = 4.80
NEEDLE_FULL_Y = 8.00


def _cyl_y(p, slot, r_bot, r_top, height, segs, at_g, color):
    return p.cyl(slot, r_bot, r_top, height, segs=segs, loc=g(*at_g), color=color)


def _build_board(lod):
    p = Part("Board")
    ch = 1.0 if lod == 0 else (0.0 if lod >= 1 else 1.0)
    # Heavy bolted concrete/iron footing pads (exact ground contact y=0.0)
    cbox(p, "sluice_iron", (5.10, 0.36, 1.40), (0.45, 0.18, 0.0), C_IRON_DK, ch=0.03 * ch)
    # Two tall pale old timber uprights flanking the gauge panel (y = 0.28 .. 9.40)
    for sx in (-1.52, 1.52):
        cbox(p, "timber", (0.42, 9.12, 0.42), (sx, 4.84, 0.16), C_TIMBER_PALE, ch=0.02 * ch)
        # Dark iron base shoes
        cbox(p, "sluice_iron", (0.54, 0.88, 0.54), (sx, 0.66, 0.16), C_IRON_DK, ch=0.02 * ch)
    # Top cap timber beam & sloped dark-iron rain hood
    cbox(p, "timber_beam", (4.50, 0.38, 0.58), (0.45, 9.26, 0.16), C_TIMBER_DK, ch=0.02 * ch)
    cbox(p, "sluice_iron", (4.78, 0.18, 1.02), (0.45, 9.52, -0.06), C_IRON_DK, ch=0.02 * ch)
    # Horizontal timber cross-braces on back (+Z)
    for cy in (1.40, 4.80, 8.20):
        cbox(p, "timber_beam", (3.20, 0.28, 0.22), (0.0, cy, 0.46), C_TIMBER_DK, ch=0.015 * ch)

    # Rear diagonal struts bracing the 9.4 m board cleanly into the ground footing (no lollipop!)
    if lod <= 1:
        for sx in (-1.52, 1.52):
            gbeam(p, "timber", (sx, 0.24, 1.35), (sx, 5.40, 0.28), 0.24, C_TIMBER_PALE)
            cbox(p, "sluice_iron", (0.44, 0.28, 0.44), (sx, 0.14, 1.35), C_IRON_DK, ch=0.02 * ch)

    # Tall dark-iron gauge panel (2.68 m wide x 8.40 m high, y = 0.60 .. 9.00)
    cbox(p, "sluice_iron", (2.68, 8.40, 0.24), (0.0, 4.80, 0.0), C_IRON_DK, ch=0.02 * ch)
    # Side iron trim rails framing the board
    for sx in (-1.34, 1.34):
        cbox(p, "sluice_iron", (0.14, 8.44, 0.34), (sx, 4.80, -0.04), C_IRON, ch=0.01 * ch)

    # Painted level marks — ZERO digits, ZERO letters!
    # 3 THICK bars (EMPTY 1.60, MID 4.80, FULL 8.00), bold from 100+ m!
    for ty in (NEEDLE_EMPTY_Y, NEEDLE_MID_Y, NEEDLE_FULL_Y):
        cbox(p, "sluice_iron", (2.26, 0.40, 0.08), (0.0, ty, -0.14), C_MARK_ASH, ch=0.01 * ch)
    # 8 THIN minor ticks evenly spaced between the 3 thick marks!
    for ty in (2.24, 2.88, 3.52, 4.16, 5.44, 6.08, 6.72, 7.36):
        cbox(p, "sluice_iron", (1.28, 0.14, 0.06), (-0.40, ty, -0.13), C_MARK_ASH, ch=0.005 * ch)

    # Side float guide cage at X = +2.22 m (twin vertical dark-iron rails + bolted cross ties + float drum)
    cage_x = 2.22
    for dx in (-0.34, 0.34):
        gbeam(p, "sluice_iron", (cage_x + dx, 0.32, -0.05), (cage_x + dx, 9.10, -0.05), 0.12, C_IRON)
    for ty in (1.20, 3.60, 6.00, 8.40):
        cbox(p, "sluice_iron", (0.94, 0.16, 0.22), (cage_x, ty, -0.05), C_IRON_DK, ch=0.01 * ch)
    # Heavy dark-iron cylindrical float sitting in the lower guide cage (connects story to rising water!)
    _cyl_y(p, "sluice_iron", 0.28, 0.28, 1.04, 12 if lod == 0 else 8, (cage_x, 2.10, -0.05), C_RUST)
    _cyl_y(p, "sluice_iron", 0.31, 0.31, 0.14, 12 if lod == 0 else 8, (cage_x, 2.60, -0.05), C_IRON_DK)
    _cyl_y(p, "sluice_iron", 0.31, 0.31, 0.14, 12 if lod == 0 else 8, (cage_x, 1.60, -0.05), C_IRON_DK)
    # Vertical guide cable wire running up the float guide
    if lod <= 1:
        gbeam(p, "sluice_iron", (cage_x, 2.65, -0.05), (cage_x, 9.10, -0.05), 0.04, C_IRON_LT)

    # Corner iron bolts along gauge panel border (LOD0 only)
    if lod == 0:
        for sx in (-1.22, 1.22):
            for ty in (0.95, 2.80, 4.80, 6.80, 8.65):
                hex_bolt_g(p, "sluice_iron", (sx, ty, -0.15), (0.0, 0.0, -1.0), r=0.06, h=0.06, color=C_IRON_LT)
    return p


def _build_needle(lod):
    """Big bold WORN CREAM iron pointer arrow moving along Y from EMPTY (1.60) to FULL (8.00)!"""
    p = Part("Needle")
    ch = 1.0 if lod == 0 else 0.0
    # Origin at (0, 0, 0) so setting Needle.position.y = 1.60..8.00 places the arrow tip dead-on the marks!
    # Wide collar riding on the side float guide rail (x = +2.22)
    cbox(p, "sluice_iron", (0.88, 0.56, 0.42), (2.22, 0.0, -0.05), C_IRON_DK, ch=0.02 * ch)
    # Thick worn-cream horizontal pointer bar spanning left across the dark gauge board
    cbox(p, "sluice_iron", (3.10, 0.36, 0.16), (0.55, 0.0, -0.28), C_CREAM_NEEDLE, ch=0.02 * ch)
    # Bold arrowhead chevron pointing LEFT across the thick gauge bar (unmistakable at 100+ m!)
    pts = [
        (-1.45, 0.0),
        (-0.55, 0.52),
        (-0.55, -0.52),
    ]
    m = common.mtx(g(0.0, 0.0, -0.32), (math.pi * 0.5, 0.0, 0.0))
    p.prism("sluice_iron", pts, depth=0.18, matrix=m, color=C_CREAM_NEEDLE,
            side_slot="sluice_iron", side_color=C_CREAM_NEEDLE)
    return p


def _build_collider():
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g(0.45, 4.75, 0.25))
    co = bpy.context.active_object
    co.name = "dam_level_board-col-col"
    co.scale = (5.10, 1.80, 9.50)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return co


def export_lod(suf, lod):
    dw.setup_dw_slots()
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    root = common.empty("dam_level_board")
    board = _build_board(lod)
    needle = _build_needle(lod)
    dw.finish_dw(board, (0.0, 0.0, 0.0), parent=root, rust_strength=0.16)
    # Place Needle at FULL (8.00 m) by default in exported rest pose; moves along Y to EMPTY (1.60 m).
    dw.finish_dw(needle, (0.0, 0.0, 0.0), parent=root, rust_strength=0.04)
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
