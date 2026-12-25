"""World 1 Enemy Camp #6: winch_drone — Winch Mast (4.8 x 9.2 x 4.8 m).

Flew loads over the river.
Silhouette: tallest narrow tower in the lineup (9.2 m!) — splayed 4-leg pylon base, open
steel lattice mast rising past a massive mid-height horizontal cable drum to a forward
cantilevered boom arm with a hanging pulley head & beacon cap.

Nodes (camp_winch_drone.glb):
  Base (2 draws: concrete + steel), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (launch cage gate at foot, pivot at top edge (0, 2.15, 1.88), opens +Z),
  Lamp (emissive `lamp` top beacon cap), Empties Mouth (0, 0.2, 3.4) and Smoke (0.0, 9.2, -0.1).
Remains (camp_winch_drone_remains.glb): <= 2.1 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_winch_drone.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_common as cc  # noqa: E402
from _camp_common import Part, cbox, gbox, gcyl, gbolt, gbeam, ring_g, g  # noqa: E402
import _ph_common as ph  # noqa: E402
import common  # noqa: E402


def build_whole():
    cc.setup_camp_slots()
    root = common.empty("CampWinchDrone")

    # Base: concrete pad + 4 splayed footing shoes + inner central steel pylon spine & cage bay frame
    base = Part("Base")
    cbox(base, "concrete", (4.6, 0.55, 4.6), (0.0, 0.275, 0.0), ph.C_CONCRETE, ch=0.06)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            # Corner anchor shoe + splayed base leg
            cbox(base, "concrete", (0.85, 0.36, 0.85), (sx * 1.68, 0.62, sz * 1.68), ph.C_CONCRETE_DK, ch=0.03)
            gbeam(base, "steel", (sx * 1.68, 0.65, sz * 1.68), (sx * 0.52, 4.25, -0.1 + sz * 0.52), 0.28, ph.C_STEEL_DK)
            gbolt(base, "steel", (sx * 1.68, 0.80, sz * 1.68), (0, 1, 0), r=0.055, h=0.05)
    # Central vertical mast spine (remains inside lattice when collars/drum tear off!)
    gbeam(base, "steel", (0.0, 0.55, -0.1), (0.0, 8.20, -0.1), 0.42, ph.C_STEEL_DK)
    # Foot launch cage frame (+Z)
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.32, 2.05, 1.25), (sx * 1.08, 1.55, 1.28), ph.C_RUST_DK, ch=0.02)
    cbox(base, "steel", (2.48, 0.30, 1.32), (0.0, 2.48, 1.28), ph.C_STEEL, ch=0.02)
    cc.add_lamp_cage_round(base, (0.0, 8.88, -0.10), 0.44, 0.56, rot=(0, 0, 0), facing_z=False)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: lower open lattice cage section (teal_paint, X-braced 4-chord truss!)
    p1 = Part("Part_1")
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            gbeam(p1, "teal_paint", (sx * 0.56, 2.60, -0.1 + sz * 0.56), (sx * 0.52, 5.65, -0.1 + sz * 0.52), 0.16, ph.C_TEAL)
    for y0, y1 in ((2.65, 3.65), (3.65, 4.65), (4.65, 5.60)):
        for sx in (-1.0, 1.0):
            gbeam(p1, "teal_paint", (sx * 0.54, y0, -0.64), (sx * 0.54, y1, 0.44), 0.10, ph.C_TEAL_DK)
            gbeam(p1, "teal_paint", (sx * 0.54, y0, 0.44), (sx * 0.54, y1, -0.64), 0.10, ph.C_TEAL_DK)
        for sz in (-1.0, 1.0):
            gbeam(p1, "teal_paint", (-0.54, y0, -0.1 + sz * 0.54), (0.54, y1, -0.1 + sz * 0.54), 0.10, ph.C_TEAL_DK)
            gbeam(p1, "teal_paint", (0.54, y0, -0.1 + sz * 0.54), (-0.54, y1, -0.1 + sz * 0.54), 0.10, ph.C_TEAL_DK)
        cbox(p1, "teal_paint", (1.36, 0.22, 1.36), (0.0, y1, -0.1), ph.C_TEAL_DK, ch=0.02)
    cc.finish_part_com(p1, parent=root)

    # Part_2: upper open lattice mast tower (teal_paint, y = 5.65..8.55 m)
    p2 = Part("Part_2")
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            gbeam(p2, "teal_paint", (sx * 0.52, 5.65, -0.1 + sz * 0.52), (sx * 0.42, 8.55, -0.1 + sz * 0.42), 0.14, ph.C_TEAL)
    for y0, y1 in ((5.70, 6.65), (6.65, 7.60), (7.60, 8.50)):
        for sx in (-1.0, 1.0):
            gbeam(p2, "teal_paint", (sx * 0.46, y0, -0.56), (sx * 0.46, y1, 0.36), 0.09, ph.C_TEAL_DK)
            gbeam(p2, "teal_paint", (sx * 0.46, y0, 0.36), (sx * 0.46, y1, -0.56), 0.09, ph.C_TEAL_DK)
        cbox(p2, "teal_paint", (1.16, 0.20, 1.16), (0.0, y1, -0.1), cc.C_BRASS, ch=0.02)
    cc.finish_part_com(p2, parent=root)

    # Part_3: oversized horizontal cable spool drum mid-mast (steel)
    p3 = Part("Part_3")
    gcyl(p3, "steel", 1.12, 1.12, 2.05, (0.0, 3.85, 0.85), cc.C_CABLE, segs=18, rot=(0, math.pi / 2, 0))
    for k in range(5):
        ring_g(p3, "steel", 1.06, 1.22, 0.22, segs=18, at=(-0.72 + k * 0.36, 3.85, 0.85), rot=(0, math.pi / 2, 0), color=ph.C_STEEL_DK)
    for sx in (-1.10, 1.10):
        gcyl(p3, "steel", 1.56, 1.56, 0.22, (sx, 3.85, 0.85), cc.C_BRASS, segs=18, rot=(0, math.pi / 2, 0))
    cc.finish_part_com(p3, parent=root)

    # Part_4: cantilevered forward boom arm + stay strut (teal_paint)
    p4 = Part("Part_4")
    cbox(p4, "teal_paint", (0.66, 0.64, 4.45), (0.0, 8.22, 1.25), ph.C_TEAL, ch=0.03)
    gbeam(p4, "teal_paint", (0.0, 6.45, 0.32), (0.0, 8.10, 2.35), 0.24, cc.C_OLD_PAINT)
    for sx in (-0.34, 0.34):
        gbeam(p4, "teal_paint", (sx, 8.48, -0.10), (sx, 8.48, 3.10), 0.10, cc.C_BRASS)
    cc.finish_part_com(p4, parent=root)

    # Part_5: hanging pulley sheave block & winch cable drop (steel)
    p5 = Part("Part_5")
    gcyl(p5, "steel", 0.54, 0.54, 0.34, (0.0, 7.72, 3.18), cc.C_OLD_PAINT, segs=14, rot=(0, math.pi / 2, 0))
    gcyl(p5, "steel", 0.065, 0.065, 4.45, (0.0, 5.45, 3.18), cc.C_CABLE, segs=8)
    cbox(p5, "steel", (0.48, 0.38, 0.42), (0.0, 3.15, 3.18), cc.C_OLD_PAINT, ch=0.02)
    cc.finish_part_com(p5, parent=root)

    # Door: launch cage hatch gate at foot (+Z), pivot at top edge!
    door = Part("Door")
    cbox(door, "teal_paint", (1.82, 1.56, 0.20), (0.0, 1.48, 1.92), ph.C_TEAL_DK, ch=0.02)
    cbox(door, "teal_paint", (1.86, 0.18, 0.24), (0.0, 0.92, 1.96), cc.C_OLD_PAINT, ch=0.015)
    door_obj = cc.finish_pivot(door, (0.0, 2.26, 1.90), parent=root)
    door_obj.rotation_euler = (math.radians(18.0), 0.0, 0.0)

    # Lamp: warm amber aviation beacon lens inside iron cage right at tower top (9.2 m!)
    cc.make_lamp(root, "cyl", (0.0, 8.88, -0.10), (0.38, 0.42, 0.54, 12, (0, 0, 0)))

    cc.empty_g("Mouth", (0.0, 0.2, 3.4), parent=root)
    cc.empty_g("Smoke", (0.0, 9.2, -0.1), parent=root)

    cc.export_camp(root, "camp_winch_drone", is_remains=False)


def build_remains():
    """<= 2.1 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampWinchDroneRemains")

    base = Part("RemainsBase")
    cbox(base, "concrete", (4.6, 0.55, 4.6), (0.0, 0.275, 0.0), ph.C_CONCRETE_DK, ch=0.06)
    cbox(base, "concrete", (3.4, 0.06, 3.4), (0.0, 0.56, 0.2), cc.C_SCORCH, ch=0.02)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    # Snapped leaning mast stump (<= 2.02 m!) + fallen spool + fallen boom
    cbox(scrap, "teal_paint", (0.98, 1.26, 0.98), (-0.25, 1.15, -0.15), ph.C_TEAL_DK, ch=0.04, rot=(0.14, 0.10, -0.20))
    gcyl(scrap, "teal_paint", 1.02, 1.02, 1.65, (1.28, 0.88, 1.15), ph.C_RUST_DK, segs=16, rot=(0.22, 0.16, 1.15))
    cbox(scrap, "teal_paint", (0.58, 0.50, 3.65), (-1.22, 0.72, 1.25), ph.C_TEAL_DK, ch=0.03, rot=(0.04, 0.08, -0.45))
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_winch_drone_remains", is_remains=True, max_height=2.1)


if __name__ == "__main__":
    build_whole()
    build_remains()
