"""World 1 Enemy Camp #5: hooker — Mooring Capstan (5.6 x 4.8 x 5.6 m).

Hauled barges in.
Silhouette: wide round stepped concrete base with flanking angled mooring bollards,
oversized waisted capstan drum wrapped in coiled steel hawser cable, radial wooden
turnstile capstan bars at the crown, and a diagonal harpoon launch rail.

Nodes (camp_hooker.glb):
  Base (2 draws: concrete + steel), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (arched dockside hatch, pivot at left hinge (-0.82, 1.0, 2.38), opens +Z),
  Lamp (emissive `lamp` inside hatch bay), Empties Mouth (0, 0.2, 3.8) and Smoke (0.0, 4.95, -0.2).
Remains (camp_hooker_remains.glb): <= 1.3 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_hooker.py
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
    root = common.empty("CampHooker")

    # Base: stepped round concrete dock plinth + central capstan gear shaft (revealed when drum tears off!) + bollards
    base = Part("Base")
    gcyl(base, "concrete", 2.75, 2.90, 0.72, (0.0, 0.36, 0.0), ph.C_CONCRETE, segs=16)
    gcyl(base, "concrete", 2.15, 2.30, 0.62, (0.0, 1.02, -0.15), ph.C_CONCRETE_DK, segs=16)
    # Central vertical steel drive spindle & cog base inside drum
    gcyl(base, "steel", 0.78, 0.85, 2.95, (0.0, 2.75, -0.20), ph.C_STEEL_DK, segs=12)
    ring_g(base, "steel", 0.78, 1.25, 0.26, segs=12, at=(0.0, 1.60, -0.20), color=ph.C_RUST_DK)
    # Front arched hatch frame recessed into plinth (+Z)
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.28, 1.48, 0.54), (sx * 0.88, 1.0, 2.24), ph.C_STEEL_DK, ch=0.02)
    cbox(base, "steel", (2.05, 0.28, 0.58), (0.0, 1.76, 2.24), ph.C_STEEL, ch=0.02)
    # Two bolted anchor rings on front plinth corners
    for sx in (-1.0, 1.0):
        gbolt(base, "steel", (sx * 2.1, 0.72, 1.85), (0, 1, 0), r=0.08, h=0.06)
    cc.add_lamp_cage_box(base, (0.0, 0.94, 2.18), 0.78, 0.58, 0.14)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: waisted steel capstan drum wrapped in coiled hawser cable (steel)
    p1 = Part("Part_1")
    gcyl(p1, "steel", 1.85, 2.02, 0.44, (0.0, 1.56, -0.20), ph.C_STEEL_DK, segs=18)
    gcyl(p1, "steel", 1.28, 1.42, 1.85, (0.0, 2.68, -0.20), ph.C_STEEL, segs=18)
    # Stacked coiled cable rings wrapping around the waist!
    for k in range(6):
        ry = 1.98 + k * 0.22
        rr = 1.38 + 0.08 * math.sin(k * 0.9)
        ring_g(p1, "steel", rr - 0.14, rr + 0.14, 0.18, segs=18, at=(0.0, ry, -0.20), color=cc.C_CABLE)
    cc.finish_part_com(p1, parent=root)

    # Part_2: flared upper capstan head & crown cap (teal_paint)
    p2 = Part("Part_2")
    gcyl(p2, "teal_paint", 1.92, 1.52, 0.72, (0.0, 3.92, -0.20), ph.C_TEAL, segs=18)
    gcyl(p2, "teal_paint", 0.92, 1.26, 0.44, (0.0, 4.48, -0.20), cc.C_BRASS, segs=14)
    # Four radial capstan bar sockets around head
    for i in range(4):
        a = i * math.pi * 0.5 + 0.35
        cbox(p2, "teal_paint", (0.34, 0.34, 0.46),
             (1.75 * math.sin(a), 4.02, -0.20 + 1.75 * math.cos(a)), ph.C_TEAL_DK, ch=0.02, rot=(0, 0, a))
    cc.finish_part_com(p2, parent=root)

    # Part_3: four radial pinned timber capstan bars sticking prominently past the head!
    p3 = Part("Part_3")
    for i in range(4):
        a = i * math.pi * 0.5 + 0.35
        cbox(p3, "timber", (0.24, 0.22, 5.50), (0.0, 4.02, -0.20), cc.C_TIMBER, ch=0.02, rot=(0, 0, a))
    cc.finish_part_com(p3, parent=root)

    # Part_4: pair of angled mooring bollards (teal_paint)
    p4 = Part("Part_4")
    for sx in (-1.0, 1.0):
        bx = sx * 2.08
        gcyl(p4, "teal_paint", 0.40, 0.46, 1.38, (bx, 1.35, 1.82), ph.C_TEAL_DK, segs=12, rot=(0.0, 0.0, -sx * 0.14))
        gcyl(p4, "teal_paint", 0.58, 0.50, 0.22, (bx + sx * 0.09, 2.02, 1.82), cc.C_BRASS, segs=12)
    cc.finish_part_com(p4, parent=root)

    # Part_5: diagonal harpoon launch rail & guide chute (steel)
    p5 = Part("Part_5")
    gbeam(p5, "steel", (1.25, 1.35, -0.65), (1.78, 3.35, 2.25), 0.38, ph.C_RUST, h=0.34)
    gbeam(p5, "steel", (1.42, 1.62, -0.55), (1.92, 3.55, 2.20), 0.14, cc.C_BRASS, h=0.14)
    cc.finish_part_com(p5, parent=root)

    # Door: hinged dockside hatch opening toward +Z from left (-X) hinge
    door = Part("Door")
    cbox(door, "teal_paint", (1.46, 1.24, 0.20), (0.0, 1.00, 2.40), ph.C_TEAL, ch=0.025)
    cbox(door, "teal_paint", (0.95, 0.18, 0.24), (0.0, 1.00, 2.50), cc.C_BRASS, ch=0.015)
    door_obj = cc.finish_pivot(door, (-0.73, 1.00, 2.38), parent=root)
    door_obj.rotation_euler = (0.0, 0.0, math.radians(-26.0))

    cc.make_lamp(root, "box", (0.0, 0.94, 2.18), (0.74, 0.54, 0.14, (0, 0, 0)))

    cc.empty_g("Mouth", (0.0, 0.2, 3.8), parent=root)
    cc.empty_g("Smoke", (0.0, 4.95, -0.2), parent=root)

    cc.export_camp(root, "camp_hooker", is_remains=False)


def build_remains():
    """<= 1.3 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampHookerRemains")

    base = Part("RemainsBase")
    gcyl(base, "concrete", 2.75, 2.90, 0.72, (0.0, 0.36, 0.0), ph.C_CONCRETE_DK, segs=16)
    gcyl(base, "concrete", 2.05, 2.05, 0.06, (0.0, 0.74, 0.1), cc.C_SCORCH, segs=14)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    # Tipped capstan drum stump (kept <= 1.25 m!) + snapped bollard + fallen bar lying flat
    gcyl(scrap, "teal_paint", 1.50, 1.62, 0.44, (-0.25, 0.90, -0.22), ph.C_TEAL_DK, segs=16, rot=(0.08, 0.06, 0.06))
    gcyl(scrap, "teal_paint", 0.40, 0.44, 0.46, (2.02, 0.92, 1.78), ph.C_RUST_DK, segs=12, rot=(0.10, 0.0, -0.12))
    cbox(scrap, "teal_paint", (0.22, 0.20, 2.85), (0.78, 0.84, 1.58), ph.C_RUST, ch=0.02, rot=(0.0, 0.0, 0.65))
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_hooker_remains", is_remains=True, max_height=1.3)


if __name__ == "__main__":
    build_whole()
    build_remains()
