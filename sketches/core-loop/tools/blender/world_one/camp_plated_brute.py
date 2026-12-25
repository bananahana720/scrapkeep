"""World 1 Enemy Camp #2: plated_brute — Stoplog Gantry (7.2 x 6.2 x 4.2 m).

Lowered thick steel plates in vertical guides to shut a bay.
Silhouette: heavy twin concrete piers with overhanging riveted header, twin hoist caps,
three stacked horizontal steel stoplog plates in side guides with open bay beneath.

Nodes (camp_plated_brute.glb):
  Base (2 draws: concrete + steel), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (lower stoplog gate leaf, pivot at top edge (0, 2.15, 0.35), swings out toward +Z),
  Lamp (bay clearance lantern under header), Empties Mouth (0, 0.2, 3.3) and Smoke (0, 6.2, 0.0).
Remains (camp_plated_brute_remains.glb): <= 1.9 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_plated_brute.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_common as cc  # noqa: E402
from _camp_common import Part, cbox, gbox, gcyl, gbolt, gbeam, g  # noqa: E402
import _ph_common as ph  # noqa: E402
import common  # noqa: E402


def build_whole():
    cc.setup_camp_slots()
    root = common.empty("CampPlatedBrute")

    # Base: concrete apron + twin fortress battered concrete piers + steel guide rails & hoist screw stubs
    base = Part("Base")
    cbox(base, "concrete", (7.2, 0.45, 4.2), (0.0, 0.225, 0.0), ph.C_CONCRETE, ch=0.06)
    for sx in (-1.0, 1.0):
        px = sx * 2.82
        cbox(base, "concrete", (1.42, 3.85, 3.15), (px, 2.38, 0.0), ph.C_CONCRETE, ch=0.07)
        # Flared pier footing shoulder
        cbox(base, "concrete", (1.68, 0.85, 3.60), (px, 0.85, 0.0), ph.C_CONCRETE_DK, ch=0.06)
        # Vertical steel guide slot channel facing inward
        cbox(base, "steel", (0.36, 3.55, 0.78), (sx * 2.02, 2.22, 0.30), ph.C_STEEL_DK, ch=0.025)
        # Tall slender steel hoist guide horns rising from header into Part_4/Part_5 (unmistakable silhouette!)
        gcyl(base, "steel", 0.16, 0.16, 1.45, (px, 5.10, 0.0), cc.C_OLD_PAINT, segs=8)
        for sz in (-1.2, 1.2):
            gbolt(base, "steel", (px, 0.45, sz * 1.4), (0, 1, 0), r=0.06, h=0.06)
    # Low recessed bay backing wall ONLY behind lower doorway (leaves wide sky gap between header & stoplogs!)
    cbox(base, "concrete", (4.05, 1.85, 0.65), (0.0, 1.38, -1.20), ph.C_CONCRETE_DK, ch=0.04)
    cbox(base, "steel", (4.10, 0.22, 1.4), (0.0, 0.56, 0.15), ph.C_RUST_DK, ch=0.02)
    cc.add_lamp_cage_box(base, (0.0, 1.32, -0.15), 1.42, 0.46, 0.16)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: overhanging header girder beam (teal_paint, clear sky gap below it from y=2.95..4.12!)
    p1 = Part("Part_1")
    cbox(p1, "teal_paint", (7.2, 0.76, 3.45), (0.0, 4.48, 0.0), ph.C_TEAL, ch=0.05)
    cbox(p1, "teal_paint", (7.2, 0.20, 3.65), (0.0, 4.86, 0.0), ph.C_TEAL_DK, ch=0.03)
    for sx in (-2.2, 0.0, 2.2):
        gbolt(p1, "teal_paint", (sx, 4.48, 1.74), (0, 0, 1), r=0.06, h=0.05)
    cc.finish_part_com(p1, parent=root)

    # Part_2: upper steel stoplog plate (steel, sits at y=2.30..2.94 leaving >= 1.15 m sky gap under header!)
    p2 = Part("Part_2")
    cbox(p2, "steel", (4.06, 0.62, 0.74), (0.0, 2.62, 0.36), ph.C_STEEL, ch=0.035)
    cbox(p2, "steel", (4.14, 0.14, 0.84), (0.0, 2.62, 0.39), cc.C_OLD_PAINT, ch=0.02)
    for lx in (-1.2, 1.2):
        p2.ring("steel", 0.09, 0.16, 0.06, segs=8, loc=g(lx, 3.00, 0.38), rot=(math.pi / 2, 0, 0), color=cc.C_BRASS)
    cc.finish_part_com(p2, parent=root)

    # Part_3: middle steel stoplog plate (teal_paint, sits at y=1.68..2.28)
    p3 = Part("Part_3")
    cbox(p3, "teal_paint", (4.06, 0.58, 0.74), (0.0, 1.98, 0.36), ph.C_TEAL, ch=0.035)
    cbox(p3, "teal_paint", (4.14, 0.14, 0.84), (0.0, 1.98, 0.39), cc.C_OLD_PAINT, ch=0.02)
    for lx in (-1.2, 1.2):
        gbox(p3, "teal_paint", (0.18, 0.50, 0.88), (lx, 1.98, 0.38), ph.C_TEAL_DK)
    cc.finish_part_com(p3, parent=root)

    # Part_4 & Part_5: tall twin hoist horns/sheave towers well above header (reach y = 6.18 m inside 6.2 cap!)
    for idx, sx in ((4, -1.0), (5, 1.0)):
        px = sx * 2.78
        pk = Part(f"Part_{idx}")
        cbox(pk, "steel", (0.92, 1.28, 1.12), (px, 5.52, 0.0), ph.C_STEEL_DK, ch=0.04)
        cbox(pk, "steel", (1.10, 0.24, 1.32), (px, 6.06, 0.0), cc.C_OLD_PAINT, ch=0.03)
        gcyl(pk, "steel", 0.34, 0.34, 0.48, (px, 5.55, 0.62), cc.C_BRASS, segs=12, rot=(0, math.pi / 2, 0))
        cc.finish_part_com(pk, parent=root)

    # Door: lower hanging stoplog gate leaf, pivot at TOP edge (0, 1.66, 0.35), swings out toward +Z!
    door = Part("Door")
    cbox(door, "teal_paint", (3.88, 0.96, 0.40), (0.0, 1.18, 0.44), ph.C_TEAL_DK, ch=0.03)
    cbox(door, "teal_paint", (3.94, 0.20, 0.48), (0.0, 0.80, 0.46), cc.C_OLD_PAINT, ch=0.02)
    for lx in (-1.3, 1.3):
        cbox(door, "teal_paint", (0.20, 0.82, 0.50), (lx, 1.18, 0.46), cc.C_OLD_PAINT, ch=0.015)
    door_obj = cc.finish_pivot(door, (0.0, 1.66, 0.35), parent=root)
    door_obj.rotation_euler = (math.radians(16.0), 0.0, 0.0)

    # Lamp: warm amber bay lantern inside iron cage beneath stoplogs
    cc.make_lamp(root, "box", (0.0, 1.32, -0.15), (1.38, 0.42, 0.14, (0, 0, 0)))

    cc.empty_g("Mouth", (0.0, 0.2, 3.3), parent=root)
    cc.empty_g("Smoke", (0.0, 6.2, 0.0), parent=root)

    cc.export_camp(root, "camp_plated_brute", is_remains=False)


def build_remains():
    """<= 1.9 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampPlatedBruteRemains")

    base = Part("RemainsBase")
    cbox(base, "concrete", (7.2, 0.45, 4.2), (0.0, 0.225, 0.0), ph.C_CONCRETE_DK, ch=0.06)
    cbox(base, "concrete", (1.52, 1.28, 3.15), (-2.82, 1.08, 0.0), ph.C_CONCRETE_DK, ch=0.06, rot=(0.03, 0.0, 0.04))
    cbox(base, "concrete", (1.52, 1.08, 3.05), (2.82, 0.98, 0.0), ph.C_CONCRETE_DK, ch=0.06, rot=(-0.04, 0.0, -0.05))
    cbox(base, "concrete", (4.6, 0.06, 2.8), (0.0, 0.46, 0.2), cc.C_SCORCH, ch=0.02)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    # Fallen bent stoplog slab + torn header chunk (both <= 1.85 m!)
    cbox(scrap, "teal_paint", (4.05, 0.85, 0.88), (0.25, 0.88, 0.72), ph.C_TEAL_DK, ch=0.035, rot=(0.42, 0.20, -0.14))
    cbox(scrap, "teal_paint", (4.65, 0.78, 2.05), (-0.75, 0.84, -0.65), ph.C_RUST_DK, ch=0.04, rot=(-0.14, 0.14, 0.20))
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_plated_brute_remains", is_remains=True, max_height=1.9)


if __name__ == "__main__":
    build_whole()
    build_remains()
