"""World 2 Pit piece #10: pit_hoist_house.glb (+ _detail1, _detail2).

44 x 16 x 26 m OPEN winding house:
  - Brick lower walls (`brick_infill`) to y = 4.0 m (with huge wide open arched/framed gable doors!)
  - Heavy open squared-timber frame posts & pitched roof trusses (`timber`) from y = 4.0..16.0 m
  - Tall broken window bays along both flanks so players see straight through inside!
  - Separate `Drum` node (`9.0 m` diameter x `12 m` wide ribbed winding drum centered on axle
    at `(0, 5.4, 0)`, rotating around `+X`) clearly visible from outside!

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_hoist_house.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g, g  # noqa: E402
import common  # noqa: E402

C_BRICK = (0.68, 0.42, 0.32)
C_BRICK_DK = (0.50, 0.30, 0.24)


def _setup_hoist_slots():
    w2.setup_w2_slots()
    common.SLOTS["brick_infill"] = {"vc": True, "rough": 0.90, "metal": 0.0}


def build_base():
    _setup_hoist_slots()
    root = common.empty("PitHoistHouse")
    brick = Part("BrickWalls")
    timber = Part("TimberFrame")
    steel = Part("RoofSteel")
    drum = Part("Drum")

    hw = 22.0  # 44 m wide (X)
    hd = 13.0  # 26 m deep (Z)

    # --- 1. BRICK WALLS TO y = 4.0 m (wide open gable doorways on ±X & ±Z flanks!) ---
    # Floor foundation concrete/brick plinth kept low at edge so interior pit shows drum cleanly
    cbox(brick, "brick_infill", (44.0, 0.40, 26.0), (0.0, 0.20, 0.0), C_BRICK_DK, ch=0.03)
    # Front (+Z) and Back (-Z) brick dado walls split by huge 12 m central open cable/viewing doors!
    for sz in (-1.0, 1.0):
        for sx in (-1.0, 1.0):
            cbox(brick, "brick_infill", (15.4, 3.85, 0.95), (sx * 13.8, 2.05, sz * (hd - 0.5)), C_BRICK, ch=0.04)
            # Stone/brick corner pier pilaster
            cbox(brick, "brick_infill", (1.65, 4.10, 1.65), (sx * (hw - 0.8), 2.05, sz * (hd - 0.8)), C_BRICK_DK, ch=0.04)
    # Left (-X) and Right (+X) gable brick walls split by wide 10 m open entry arches!
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(brick, "brick_infill", (0.95, 3.85, 7.6), (sx * (hw - 0.5), 2.05, sz * 8.6), C_BRICK, ch=0.04)

    # --- 2. HEAVY OPEN TIMBER FRAME (y = 4.0 .. 11.4 m eave, pitched trusses to 16.0 m ridge!) ---
    eave_y = 10.6
    ridge_y = 16.0
    col_xs = (-21.2, -13.5, -6.2, 6.2, 13.5, 21.2)
    for cx in col_xs:
        for sz in (-1.0, 1.0):
            # Tall squared main posts standing down onto brick pilasters / floor
            cbox(timber, "timber", (0.85, eave_y - 0.3, 0.85), (cx, eave_y * 0.5 + 0.15, sz * (hd - 0.65)), w2.C_TIMBER_DK, ch=0.03)
        # Overhead tie beam + pitched roof rafters + queen posts (completely open to see drum!)
        cbox(timber, "timber", (0.72, 0.72, hd * 2.0 - 0.6), (cx, eave_y - 0.2, 0.0), w2.C_TIMBER, ch=0.025)
        for sz in (-1.0, 1.0):
            gbeam(timber, "timber", (cx, eave_y, sz * (hd + 0.6)), (cx, ridge_y, 0.0), 0.58, w2.C_TIMBER_LT)
            gbeam(timber, "timber", (cx, eave_y + 0.15, sz * 6.0), (cx, 13.2, sz * 6.0), 0.42, w2.C_TIMBER)
            gbeam(timber, "timber", (cx, eave_y + 0.15, sz * 6.0), (cx, ridge_y - 0.2, 0.0), 0.34, w2.C_TIMBER_DK)
    # Longitudinal eave & mid-height window sill beams (open window bays from y=4.0 to y=10.2!)
    for sz in (-1.0, 1.0):
        cbox(timber, "timber", (44.4, 0.65, 0.88), (0.0, 4.05, sz * (hd - 0.55)), w2.C_TIMBER_LT, ch=0.025)
        cbox(timber, "timber", (44.4, 0.76, 0.92), (0.0, eave_y, sz * (hd - 0.55)), w2.C_TIMBER_LT, ch=0.025)
    # Gable end mid posts flanking wide 10 m openings
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(timber, "timber", (0.78, eave_y - 0.2, 0.78), (sx * (hw - 0.55), eave_y * 0.5 + 0.1, sz * 5.2), w2.C_TIMBER, ch=0.025)

    # Heavy drum pillow-block concrete/timber bearing pedestals supporting drum axle at (±7.8, 5.4, 0)
    for sx in (-1.0, 1.0):
        cbox(brick, "brick_infill", (2.4, 4.6, 5.8), (sx * 7.8, 2.35, 0.0), C_BRICK_DK, ch=0.04)
        cbox(steel, "steel", (2.6, 0.85, 2.8), (sx * 7.8, 5.05, 0.0), w2.C_IRON_LT, ch=0.03)

    # --- 3. PITCHED CORRUGATED IRON ROOF (skylight gap along center ridge for light!) ---
    for sz in (-1.0, 1.0):
        slope_ang = sz * math.atan2(ridge_y - eave_y, hd + 0.6)
        slope_len = math.hypot(ridge_y - eave_y, hd + 0.6)
        cbox(steel, "steel", (45.6, 0.34, slope_len * 0.90),
             (0.0, (eave_y + ridge_y) * 0.5 - 0.12, sz * (hd * 0.52)),
             w2.C_IRON_DK, ch=0.02, rot=(slope_ang, 0.0, 0.0))
        # Lighter ridge cap strip flanking central open monitor
        cbox(steel, "steel", (45.6, 0.42, 1.15), (0.0, ridge_y - 0.15, sz * 1.45), w2.C_IRON_LT, ch=0.02)
    # Corner iron truss tie plates
    for cx in (-21.2, 21.2):
        for sz in (-1.0, 1.0):
            cbox(steel, "steel", (1.15, 0.85, 1.15), (cx, eave_y - 0.1, sz * (hd - 0.6)), w2.C_RUST, ch=0.02)

    # --- 4. SEPARATE `Drum` NODE (9.0 m diameter x 13 m wide, origin at axle (0, 5.4, 0), spins around +X!) ---
    r_drum = 4.50
    gcyl(drum, "steel", r_drum, r_drum, 12.6, (0.0, 5.4, 0.0), w2.C_IRON_DK, segs=24, rot=(0.0, math.pi * 0.5, 0.0))
    # Flanged cheek rims & center divider ring (brighter edges so rotation reads unmistakably!)
    for fx in (-6.15, 0.0, 6.15):
        gcyl(drum, "steel", r_drum + 0.42, r_drum + 0.42, 0.48, (fx, 5.4, 0.0), w2.C_IRON_LT if fx != 0.0 else w2.C_SAFETY_YELLOW, segs=24, rot=(0.0, math.pi * 0.5, 0.0))
    # Horizontal timber cable-wrap ribs around circumference so turning reads clearly
    for k in range(8):
        a = 2.0 * math.pi * k / 8.0
        ry = 5.4 + math.sin(a) * (r_drum + 0.08)
        rz = math.cos(a) * (r_drum + 0.08)
        cbox(drum, "steel", (11.8, 0.24, 0.24), (0.0, ry, rz), w2.C_IRON_LT if k % 2 == 0 else w2.C_RUST, ch=0.015)
    # Main steel drive axle running cleanly into both pedestal bearings (±7.8 m)
    gcyl(drum, "steel", 0.58, 0.58, 17.6, (0.0, 5.4, 0.0), w2.C_IRON_LT, segs=12, rot=(0.0, math.pi * 0.5, 0.0))

    w2.finish_pivot(brick, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=4.0)
    w2.finish_pivot(drum, (0.0, 5.4, 0.0), parent=root, verdigris_y=5.4)
    w2.export_w2_camp(root, "pit_hoist_house", max_tris=8000, max_draws=4)


def build_detail1():
    """Window mullions, interior brake levers, catwalk guardrails."""
    _setup_hoist_slots()
    root = common.empty("PitHoistHouseDetail1")
    steel = Part("Detail1Steel")
    # Tall steel window mullions framing open broken window bays along ±Z walls
    for sz in (-1.0, 1.0):
        for bx in (-17.3, -9.8, 9.8, 17.3):
            cbox(steel, "steel", (0.20, 6.2, 0.20), (bx, 7.25, sz * 12.45), w2.C_IRON_LT, ch=0.015)
            cbox(steel, "steel", (7.1, 0.18, 0.18), (bx, 7.25, sz * 12.45), w2.C_IRON_DK, ch=0.015)
    # Operator safety railing overlooking winding drum from +Z door side
    for rx in (-5.0, -2.5, 0.0, 2.5, 5.0):
        cbox(steel, "steel", (0.14, 1.18, 0.14), (rx, 0.98, 7.2), w2.C_SAFETY_YELLOW, ch=0.01)
    cbox(steel, "steel", (10.2, 0.12, 0.16), (0.0, 1.54, 7.2), w2.C_SAFETY_YELLOW, ch=0.01)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=4.0)
    w2.export_w2_camp(root, "pit_hoist_house_detail1", max_tris=2000, max_draws=1)


def build_detail2():
    """Roof ridge louver ventilator, cable guide brackets, hanging lamp hoods."""
    _setup_hoist_slots()
    root = common.empty("PitHoistHouseDetail2")
    steel = Part("Detail2Steel")
    for lx in (-13.5, -6.2, 6.2, 13.5):
        cbox(steel, "steel", (0.8, 1.25, 2.6), (lx, 16.0, 0.0), w2.C_IRON_DK, ch=0.02)
        gcyl(steel, "steel", 0.55, 0.25, 0.35, (lx, 10.1, 0.0), w2.C_IRON_LT, segs=10)
    # Roof cap spanning louvers cleanly
    cbox(steel, "steel", (32.0, 0.26, 3.2), (0.0, 16.68, 0.0), w2.C_IRON_LT, ch=0.02)
    # Front cable guide rollers flanking main doorway (+Z)
    for sx in (-1.0, 1.0):
        cbox(steel, "steel", (0.42, 0.72, 1.12), (sx * 4.2, 4.35, 12.6), w2.C_IRON_LT, ch=0.015)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=5.0)
    w2.export_w2_camp(root, "pit_hoist_house_detail2", max_tris=1500, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
    build_detail2()
