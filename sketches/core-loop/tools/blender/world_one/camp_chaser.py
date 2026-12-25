"""World 1 Enemy Camp #1: chaser — Pig Launcher (5.4 x 4.4 x 7.6 m).

Shot heavy cleaning pigs down the penstocks.
Silhouette: fat horizontal riveted barrel on twin timber-lined concrete cradles, tall rear
pressure dome & exhaust stack, round hinged breech door at +Z front.

Nodes (camp_chaser.glb):
  Base (2 draws: concrete + steel), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (pivot at left hinge (-1.92, 2.55, 2.95), opens toward +Z),
  Lamp (emissive `lamp` inside launch bore), Empties Mouth (0, 0.2, 4.8) and Smoke (1.1, 4.85, -2.2).
Remains (camp_chaser_remains.glb): <= 1.3 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_chaser.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_common as cc  # noqa: E402
from _camp_common import Part, cbox, gbox, gcyl, gbolt, gbeam, ring_g, g, mix3  # noqa: E402
import _ph_common as ph  # noqa: E402
import common  # noqa: E402

BARREL_Y = 2.45
RX = (math.pi / 2, 0.0, 0.0)


def build_whole():
    cc.setup_camp_slots()
    root = common.empty("CampChaser")

    # Base: concrete pad, twin cradles with pinned timber saddles, INNER steel bore liner & flange stub
    # (so tearing off Part_1/Part_2 reveals real inner pipe ribs & baffles, never an empty shell!)
    base = Part("Base")
    cbox(base, "concrete", (5.2, 0.45, 7.2), (0.0, 0.225, 0.0), ph.C_CONCRETE, ch=0.06)
    for z_off in (-1.85, 1.35):
        cbox(base, "concrete", (4.5, 1.35, 0.90), (0.0, 0.95, z_off), ph.C_CONCRETE_DK, ch=0.05)
        # Side buttress gussets
        for sx in (-1.0, 1.0):
            cbox(base, "concrete", (0.45, 1.65, 1.15), (sx * 2.05, 1.15, z_off), ph.C_CONCRETE, ch=0.04)
            # Timber cradle cushion blocks anchored inside steel straps
            cbox(base, "steel", (0.85, 0.34, 0.96), (sx * 1.45, 1.72, z_off), cc.C_TIMBER_DK, ch=0.025)
    # Inner steel core cylinder & rear baffle flange (visible behind torn shell parts!)
    gcyl(base, "steel", 1.54, 1.54, 5.8, (0.0, BARREL_Y, -0.25), ph.C_STEEL_DK, segs=18, rot=RX)
    for z_rib in (-2.5, -1.3, -0.1, 1.1, 2.2):
        ring_g(base, "steel", 1.50, 1.70, 0.14, segs=18, at=(0.0, BARREL_Y, z_rib), rot=RX, color=ph.C_RUST_DK)
    # Front hinge mounting bracket welded to left cradle collar
    cbox(base, "steel", (0.48, 1.25, 0.62), (-1.92, BARREL_Y, 2.86), ph.C_STEEL, ch=0.02)
    # Inner recessed bore lip (creates deep dark throat when Door opens!)
    ring_g(base, "steel", 1.25, 1.62, 0.30, segs=18, at=(0.0, BARREL_Y, 2.75), rot=RX, color=ph.C_STEEL_DK)
    # Recessed iron cage + hood framing the amber bore signal lens
    cc.add_lamp_cage_round(base, (0.0, BARREL_Y, 2.74), 0.48, 0.16, rot=RX, facing_z=True)
    # Anchor bolts on pad corners
    for sx in (-2.25, 2.25):
        for sz in (-3.25, 3.25):
            gbolt(base, "steel", (sx, 0.45, sz), (0, 1, 0), r=0.06, h=0.06)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: front outer barrel jacket collar (teal_paint, bolts, heavy flange!)
    p1 = Part("Part_1")
    ring_g(p1, "teal_paint", 1.68, 1.88, 2.5, segs=20, at=(0.0, BARREL_Y, 1.45), rot=RX, color=ph.C_TEAL)
    for zb in (0.35, 2.58):
        ring_g(p1, "teal_paint", 1.86, 2.08, 0.24, segs=20, at=(0.0, BARREL_Y, zb), rot=RX, color=ph.C_TEAL_DK)
    for k in range(10):
        a = k * math.tau / 10
        gbolt(p1, "teal_paint", (1.96 * math.cos(a), BARREL_Y + 1.96 * math.sin(a), 2.70), (0, 0, 1), r=0.045, h=0.05)
    cc.finish_part_com(p1, parent=root)

    # Part_2: rear outer barrel jacket shroud (teal_paint)
    p2 = Part("Part_2")
    ring_g(p2, "teal_paint", 1.68, 1.88, 3.2, segs=20, at=(0.0, BARREL_Y, -1.45), rot=RX, color=ph.C_TEAL)
    for zb in (-2.95, -1.35):
        ring_g(p2, "teal_paint", 1.86, 2.08, 0.24, segs=20, at=(0.0, BARREL_Y, zb), rot=RX, color=ph.C_TEAL_DK)
    cbox(p2, "teal_paint", (0.26, 0.34, 2.9), (1.88, BARREL_Y + 0.1, -1.45), cc.C_OLD_PAINT, ch=0.02)
    cc.finish_part_com(p2, parent=root)

    # Part_3: top pressure dome & relief valve manifold (steel)
    p3 = Part("Part_3")
    gcyl(p3, "steel", 0.56, 0.68, 0.58, (0.0, 4.02, -1.25), ph.C_STEEL, segs=14)
    gcyl(p3, "steel", 0.72, 0.72, 0.14, (0.0, 3.72, -1.25), cc.C_OLD_PAINT, segs=14)
    p3.ring("steel", 0.32, 0.44, 0.10, segs=12, loc=g(0.0, 4.35, -1.25), color=cc.C_BRASS)
    gbeam(p3, "steel", (0.0, 4.18, -1.25), (0.85, 4.18, -1.85), 0.18, ph.C_STEEL_DK)
    cc.finish_part_com(p3, parent=root)

    # Part_4: side exhaust stack & flange bracket (steel)
    p4 = Part("Part_4")
    gcyl(p4, "steel", 0.28, 0.34, 1.55, (1.1, 3.95, -2.2), ph.C_STEEL_DK, segs=12)
    gcyl(p4, "steel", 0.42, 0.36, 0.18, (1.1, 4.72, -2.2), cc.C_OLD_PAINT, segs=12)
    cbox(p4, "steel", (0.65, 0.18, 0.65), (1.1, 3.25, -2.2), ph.C_STEEL, ch=0.02)
    cc.finish_part_com(p4, parent=root)

    # Part_5: dished rear pressure cap (teal_paint)
    p5 = Part("Part_5")
    gcyl(p5, "teal_paint", 1.88, 1.52, 0.68, (0.0, BARREL_Y, -3.42), ph.C_TEAL_DK, segs=18, rot=RX)
    ring_g(p5, "teal_paint", 1.84, 2.08, 0.22, segs=18, at=(0.0, BARREL_Y, -3.12), rot=RX, color=cc.C_OLD_PAINT)
    for k in range(6):
        a = k * math.tau / 6
        gbeam(p5, "teal_paint", (0.4 * math.cos(a), BARREL_Y + 0.4 * math.sin(a), -3.72),
              (1.45 * math.cos(a), BARREL_Y + 1.45 * math.sin(a), -3.48), 0.12, ph.C_TEAL)
    cc.finish_part_com(p5, parent=root)

    # Door: round heavy hinged breech door swung slightly ajar toward +Z from left (-X) hinge!
    door = Part("Door")
    hinge_at = (-1.92, BARREL_Y, 2.95)
    # Build in hinged-local coordinates (door extends along +X from hinge, slightly open ~32 deg toward +Z)
    gcyl(door, "teal_paint", 1.66, 1.66, 0.28, (-0.12, BARREL_Y, 3.08), ph.C_TEAL, segs=20, rot=RX)
    ring_g(door, "teal_paint", 1.56, 1.80, 0.14, segs=20, at=(-0.12, BARREL_Y, 3.20), rot=RX, color=cc.C_OLD_PAINT)
    cbox(door, "teal_paint", (1.2, 0.24, 0.22), (0.85, BARREL_Y, 3.28), cc.C_BRASS, ch=0.02)
    gcyl(door, "teal_paint", 0.22, 0.22, 0.12, (1.35, BARREL_Y, 3.38), cc.C_OLD_PAINT, segs=10, rot=RX)
    door_obj = cc.finish_pivot(door, hinge_at, parent=root)
    door_obj.rotation_euler = (0.0, 0.0, math.radians(-26.0))

    # Lamp: warm amber convex glass lens inside iron bore cage
    cc.make_lamp(root, "cyl", (0.0, BARREL_Y, 2.74), (0.46, 0.46, 0.16, 14, RX))

    # Required empties
    cc.empty_g("Mouth", (0.0, 0.2, 4.8), parent=root)
    cc.empty_g("Smoke", (1.1, 4.85, -2.2), parent=root)

    cc.export_camp(root, "camp_chaser", is_remains=False)


def build_remains():
    """<= 1.3 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampChaserRemains")

    base = Part("RemainsBase")
    cbox(base, "concrete", (5.2, 0.45, 7.2), (0.0, 0.225, 0.0), ph.C_CONCRETE_DK, ch=0.06)
    cbox(base, "concrete", (4.4, 0.72, 0.85), (0.0, 0.58, -1.85), ph.C_CONCRETE_DK, ch=0.05, rot=(0.0, 0.06, 0.04))
    cbox(base, "concrete", (3.8, 0.48, 0.80), (-0.3, 0.46, 1.35), ph.C_CONCRETE_DK, ch=0.04, rot=(0.05, -0.14, -0.06))
    # Dark burnt scorch patch
    cbox(base, "concrete", (3.4, 0.06, 4.6), (0.0, 0.46, 0.35), cc.C_SCORCH, ch=0.02)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    # Crushed half-flattened barrel stump lying low on its side (kept <= 1.25 m!)
    gcyl(scrap, "teal_paint", 1.52, 1.46, 0.60, (0.15, 0.68, -1.55), ph.C_TEAL_DK, segs=16, rot=(0.08, 0.06, 0.05))
    # Fallen round breech door resting nearly flat on front apron
    gcyl(scrap, "teal_paint", 1.48, 1.48, 0.24, (-1.15, 0.58, 2.05), ph.C_RUST_DK, segs=16, rot=(0.06, 0.14, 0.08))
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_chaser_remains", is_remains=True, max_height=1.3)


if __name__ == "__main__":
    build_whole()
    build_remains()
