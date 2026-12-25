"""World 1 Enemy Camp #4: mag_trapper — Rack Magnet (6.0 x 5.0 x 3.0 m).

Lifted scrap off the intake.
Silhouette: wide braced A-frame portal gantry straddling a concrete deck with a huge
suspended round electromagnet hanging on twin chains directly in the center gap.

Nodes (camp_mag_trapper.glb):
  Base (2 draws: concrete + steel), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (deploy bay hatch, pivot at top edge (0, 1.72, 1.00), opens +Z),
  Lamp (emissive `lamp` under magnet core), Empties Mouth (0, 0.2, 2.5) and Smoke (0.0, 5.15, 0.0).
Remains (camp_mag_trapper_remains.glb): <= 1.4 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_mag_trapper.py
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
    root = common.empty("CampMagTrapper")

    # Base: concrete footings + central deck + inner steel A-frame leg cores (legs fold/stay visible!)
    base = Part("Base")
    cbox(base, "concrete", (3.8, 0.34, 2.65), (0.0, 0.17, 0.0), ph.C_CONCRETE, ch=0.04)
    for sx in (-1.0, 1.0):
        px = sx * 2.42
        cbox(base, "concrete", (1.22, 0.54, 2.95), (px, 0.27, 0.0), ph.C_CONCRETE_DK, ch=0.05)
        # Inner steel leg stubs anchored in gusset base shoes
        for sz in (-0.82, 0.82):
            gbeam(base, "steel", (px, 0.50, sz), (px, 4.35, sz * 0.45), 0.34, ph.C_STEEL_DK)
        # Cross tie strut between front/back legs
        gbeam(base, "steel", (px, 2.15, -0.68), (px, 2.15, 0.68), 0.22, ph.C_RUST_DK)
        for sz in (-1.1, 1.1):
            gbolt(base, "steel", (px, 0.54, sz), (0, 1, 0), r=0.055, h=0.05)
    # Rear service bay doorway backing frame
    cbox(base, "concrete", (2.55, 1.75, 0.42), (0.0, 1.04, 0.85), ph.C_CONCRETE_DK, ch=0.03)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: heavy overhead cross-girder bridge beam (teal_paint)
    p1 = Part("Part_1")
    cbox(p1, "teal_paint", (6.0, 0.72, 1.56), (0.0, 4.46, 0.0), ph.C_TEAL, ch=0.045)
    cbox(p1, "teal_paint", (5.6, 0.18, 1.72), (0.0, 4.82, 0.0), cc.C_BRASS, ch=0.025)
    for sx in (-2.4, -0.8, 0.8, 2.4):
        gbolt(p1, "teal_paint", (sx, 4.46, 0.80), (0, 0, 1), r=0.05, h=0.045)
    cc.finish_part_com(p1, parent=root)

    # Part_2: rooftop winch gearbox & pulley block (steel)
    p2 = Part("Part_2")
    cbox(p2, "steel", (1.42, 0.54, 1.24), (0.0, 4.96, -0.10), ph.C_STEEL_DK, ch=0.035)
    gcyl(p2, "steel", 0.32, 0.32, 0.82, (0.0, 4.96, -0.10), cc.C_OLD_PAINT, segs=12, rot=(0, math.pi / 2, 0))
    cc.finish_part_com(p2, parent=root)

    # Part_3: huge suspended round electromagnet disc + twin chain slings (steel)
    p3 = Part("Part_3")
    gcyl(p3, "steel", 1.52, 1.58, 0.56, (0.0, 2.48, 0.0), ph.C_STEEL_DK, segs=20)
    ring_g(p3, "steel", 1.54, 1.70, 0.22, segs=20, at=(0.0, 2.52, 0.0), color=cc.C_OLD_PAINT)
    # Cooling fins atop magnet housing
    for k in range(6):
        a = k * math.tau / 6
        gbeam(p3, "steel", (0.35 * math.cos(a), 2.82, 0.35 * math.sin(a)),
              (1.42 * math.cos(a), 2.82, 1.42 * math.sin(a)), 0.10, cc.C_OLD_PAINT)
    # Twin chain links hanging up to cross-girder
    for sx in (-0.65, 0.65):
        for ky in range(6):
            cy = 2.85 + ky * 0.24
            gbox(p3, "steel", (0.12, 0.22, 0.08 if ky % 2 == 0 else 0.16), (sx, cy, 0.0), cc.C_BRASS)
    # Iron cage rim framing amber magnet coil lens on underside of disc
    cc.add_lamp_cage_round(p3, (0.0, 2.16, 0.0), 0.96, 0.14, rot=(0, 0, 0), facing_z=False)
    cc.finish_part_com(p3, parent=root)

    # Part_4 & Part_5: left & right diagonal riveted gusset cowls (teal_paint)
    for idx, sx in ((4, -1.0), (5, 1.0)):
        px = sx * 2.42
        pk = Part(f"Part_{idx}")
        cbox(pk, "teal_paint", (0.58, 3.65, 0.64), (px, 2.45, 0.72), ph.C_TEAL, ch=0.03, rot=(-0.10, 0, 0))
        cbox(pk, "teal_paint", (0.58, 3.65, 0.64), (px, 2.45, -0.72), ph.C_TEAL_DK, ch=0.03, rot=(0.10, 0, 0))
        gbeam(pk, "teal_paint", (px, 2.35, -0.68), (px, 3.95, 0.55), 0.24, cc.C_OLD_PAINT)
        cc.finish_part_com(pk, parent=root)

    # Door: hinged deploy bay hatch on front face (+Z), pivot at top edge!
    door = Part("Door")
    cbox(door, "teal_paint", (1.92, 1.32, 0.22), (0.0, 1.05, 1.08), ph.C_TEAL_DK, ch=0.025)
    cbox(door, "teal_paint", (1.98, 0.18, 0.26), (0.0, 0.56, 1.12), cc.C_OLD_PAINT, ch=0.015)
    door_obj = cc.finish_pivot(door, (0.0, 1.72, 1.04), parent=root)
    door_obj.rotation_euler = (math.radians(18.0), 0.0, 0.0)

    # Lamp: warm energized coil glow right under magnet face
    cc.make_lamp(root, "cyl", (0.0, 2.16, 0.0), (1.02, 1.02, 0.12, 16, (0, 0, 0)))

    cc.empty_g("Mouth", (0.0, 0.2, 2.5), parent=root)
    cc.empty_g("Smoke", (0.0, 5.15, 0.0), parent=root)

    cc.export_camp(root, "camp_mag_trapper", is_remains=False)


def build_remains():
    """<= 1.4 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampMagTrapperRemains")

    base = Part("RemainsBase")
    for sx in (-1.0, 1.0):
        cbox(base, "concrete", (1.22, 0.54, 2.95), (sx * 2.42, 0.27, 0.0), ph.C_CONCRETE_DK, ch=0.05)
    cbox(base, "concrete", (4.0, 0.06, 2.4), (0.0, 0.04, 0.0), cc.C_SCORCH, ch=0.02)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    # Fallen round magnet disc + bent folded gantry beam (both <= 1.35 m!)
    gcyl(scrap, "teal_paint", 1.50, 1.55, 0.48, (0.35, 0.42, 0.40), ph.C_RUST_DK, segs=18, rot=(0.14, 0.22, -0.10))
    cbox(scrap, "teal_paint", (3.85, 0.52, 1.02), (-0.65, 0.56, -0.68), ph.C_TEAL_DK, ch=0.03, rot=(0.10, 0.22, -0.12))
    for sx in (-1.0, 1.0):
        cbox(scrap, "teal_paint", (0.48, 0.88, 0.54), (sx * 2.38, 0.68, 0.1), ph.C_TEAL_DK, ch=0.03, rot=(0.10 * sx, 0.06, -0.18 * sx))
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_mag_trapper_remains", is_remains=True, max_height=1.4)


if __name__ == "__main__":
    build_whole()
    build_remains()
