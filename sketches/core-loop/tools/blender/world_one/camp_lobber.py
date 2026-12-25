"""World 1 Enemy Camp #3: lobber — Bung Mortar (5.6 x 5.8 x 5.6 m).

Fired heavy plugs into leaks across the river.
Silhouette: octagonal concrete apron, squat cylindrical hopper tub, fat steeply tilted
mortar barrel aimed up & forward (+Z), timber rack of conical bung shells on +X side.

Nodes (camp_lobber.glb):
  Base (2 draws: concrete + timber), Part_1..Part_5 (1 draw each, pivot at own CoM),
  Door (front breech hatch, pivot at left hinge (-0.95, 1.30, 2.24), opens +Z),
  Lamp (emissive `lamp` inside breech bay), Empties Mouth (0, 0.2, 3.9) and Smoke (0.0, 5.85, 2.05).
Remains (camp_lobber_remains.glb): <= 1.6 m height, 2 draws (`concrete` + `teal_paint`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/camp_lobber.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_common as cc  # noqa: E402
from _camp_common import Part, cbox, gbox, gcyl, gbolt, gbeam, ring_g, g  # noqa: E402
import _ph_common as ph  # noqa: E402
import common  # noqa: E402

TILT = (math.radians(34.0), 0.0, 0.0)


def build_whole():
    cc.setup_camp_slots()
    root = common.empty("CampLobber")

    # Base: octagonal concrete apron, inner mortar breech core/trunnion block, pinned timber shell rack!
    base = Part("Base")
    gcyl(base, "concrete", 2.80, 2.98, 0.50, (0.0, 0.25, 0.0), ph.C_CONCRETE, segs=8)
    gcyl(base, "concrete", 2.08, 2.28, 0.55, (0.0, 0.72, -0.15), ph.C_CONCRETE_DK, segs=10)
    # Inner steel breech cylinder & trunnion cradle (visible behind torn tub shroud!)
    gcyl(base, "concrete", 1.48, 1.62, 1.85, (0.0, 1.65, -0.15), ph.C_CONCRETE_DK, segs=10)
    # Timber bung-shell rack bolted on +X apron
    cbox(base, "timber", (1.15, 0.24, 2.35), (2.25, 0.62, 0.0), cc.C_TIMBER, ch=0.025)
    for sz in (-0.95, 0.95):
        cbox(base, "timber", (0.22, 0.60, 0.22), (2.25, 0.42, sz), cc.C_TIMBER_DK, ch=0.015)
        cbox(base, "timber", (0.22, 0.60, 0.22), (1.78, 0.42, sz), cc.C_TIMBER_DK, ch=0.015)
    # Side steel/concrete breech frame flanking front door
    for sx in (-1.0, 1.0):
        cbox(base, "concrete", (0.34, 1.85, 0.52), (sx * 1.08, 1.32, 2.15), ph.C_CONCRETE_DK, ch=0.025)
    cbox(base, "concrete", (2.50, 0.28, 0.56), (0.0, 2.28, 2.15), ph.C_CONCRETE, ch=0.025)
    # Iron hood/cage framing breech bay lamp (also keeps Base strictly 2 draws? Base has concrete+timber -> put cage on p1? No, steel makes 3 draws = 10 total <= 10!)
    cc.add_lamp_cage_box(base, (0.0, 1.22, 2.08), 0.88, 0.66, 0.16)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=True, tide=0.0)

    # Part_1: outer hopper tub jacket (teal_paint, bolts & stiffening rim!)
    p1 = Part("Part_1")
    ring_g(p1, "teal_paint", 1.72, 2.22, 1.75, segs=12, at=(0.0, 1.68, -0.15), color=ph.C_TEAL)
    ring_g(p1, "teal_paint", 2.12, 2.40, 0.28, segs=12, at=(0.0, 2.52, -0.15), color=ph.C_TEAL_DK)
    for k in range(8):
        a = k * math.tau / 8
        gbolt(p1, "teal_paint", (2.26 * math.cos(a), 2.52, -0.15 + 2.26 * math.sin(a)), (math.cos(a), 0, math.sin(a)), r=0.045, h=0.05)
    cc.finish_part_com(p1, parent=root)

    # Part_2: thick-walled HOLLOW tilted mortar barrel tube (steel, concentric reinforcing bands!)
    p2 = Part("Part_2")
    # Note: p.ring local +Z (Godot +Y) tilts by R_x(+a) -> Blender (0, -sin(a), cos(a)) -> Godot (0, +cos(a), +sin(a))!
    ang = math.radians(34.0)
    sa, ca = math.sin(ang), math.cos(ang)
    base_y, base_z = 3.55, 0.48
    # Main hollow steel barrel (deep dark interior visible from 3 m!)
    ring_g(p2, "steel", 0.88, 1.24, 3.65, segs=18, at=(0.0, base_y, base_z), rot=TILT, color=ph.C_STEEL)
    # Concentric thick steel reinforcing bands spaced strictly along the exact barrel axis!
    for off in (-1.15, 0.0, 1.15):
        ring_g(p2, "steel", 1.20, 1.40, 0.28, segs=18,
               at=(0.0, base_y + off * ca, base_z + off * sa), rot=TILT, color=cc.C_OLD_PAINT)
    # Inner dark breech plug cap far down inside the bore
    gcyl(p2, "steel", 0.90, 0.90, 0.25,
         (0.0, base_y - 1.55 * ca, base_z - 1.55 * sa), ph.C_STEEL_DK, segs=16, rot=TILT)
    cc.finish_part_com(p2, parent=root)

    # Part_3: flared muzzle collar (teal_paint, hazard band!) strictly concentric with barrel top
    p3 = Part("Part_3")
    for off, r_in, r_out, dep, col in (
        (1.75, 0.86, 1.46, 0.46, cc.C_OLD_PAINT),
        (2.00, 0.88, 1.32, 0.22, ph.C_TEAL_DK),
    ):
        ring_g(p3, "teal_paint", r_in, r_out, dep, segs=18,
               at=(0.0, base_y + off * ca, base_z + off * sa), rot=TILT, color=col)
    cc.finish_part_com(p3, parent=root)

    # Part_4: trunnion elevation gear & counterweights (steel)
    p4 = Part("Part_4")
    for sx in (-1.0, 1.0):
        gcyl(p4, "steel", 0.52, 0.52, 0.36, (sx * 1.65, 2.75, 0.05), ph.C_STEEL_DK, segs=12, rot=(0, math.pi / 2, 0))
        cbox(p4, "steel", (0.28, 0.78, 0.92), (sx * 1.78, 2.65, -0.35), cc.C_OLD_PAINT, ch=0.03)
    cc.finish_part_com(p4, parent=root)

    # Part_5: three loaded conical bung plugs on rack (timber)
    p5 = Part("Part_5")
    for sz, tilt in ((-0.65, 0.12), (0.05, -0.08), (0.75, 0.16)):
        gcyl(p5, "timber", 0.30, 0.42, 0.98, (2.25, 1.22, sz), cc.C_TIMBER, segs=10, rot=(0.0, 0.0, tilt))
        gcyl(p5, "timber", 0.34, 0.34, 0.14, (2.25, 1.72, sz), cc.C_OLD_PAINT, segs=10, rot=(0.0, 0.0, tilt))
    cc.finish_part_com(p5, parent=root)

    # Door: hinged breech hatch door on front (+Z), pivot on left (-X) hinge!
    door = Part("Door")
    cbox(door, "teal_paint", (1.82, 1.65, 0.24), (0.0, 1.32, 2.34), ph.C_TEAL, ch=0.03)
    cbox(door, "teal_paint", (1.42, 0.22, 0.28), (0.0, 1.32, 2.46), cc.C_BRASS, ch=0.02)
    door_obj = cc.finish_pivot(door, (-0.91, 1.32, 2.30), parent=root)
    door_obj.rotation_euler = (0.0, 0.0, math.radians(-24.0))

    cc.make_lamp(root, "box", (0.0, 1.22, 2.08), (0.84, 0.62, 0.16, (0, 0, 0)))

    cc.empty_g("Mouth", (0.0, 0.2, 3.9), parent=root)
    cc.empty_g("Smoke", (0.0, 5.8, 2.0), parent=root)

    cc.export_camp(root, "camp_lobber", is_remains=False)


def build_remains():
    """<= 1.6 m height, <= 2 draws (concrete + teal_paint)."""
    cc.setup_camp_slots()
    root = common.empty("CampLobberRemains")

    base = Part("RemainsBase")
    gcyl(base, "concrete", 2.80, 2.98, 0.50, (0.0, 0.25, 0.0), ph.C_CONCRETE_DK, segs=8)
    gcyl(base, "concrete", 2.02, 2.28, 0.72, (0.0, 0.85, -0.15), ph.C_CONCRETE_DK, segs=10, rot=(0.06, 0.0, -0.05))
    gcyl(base, "concrete", 2.15, 2.15, 0.06, (0.0, 0.52, 0.1), cc.C_SCORCH, segs=10)
    cc.finish_pivot(base, (0, 0, 0), parent=root, weather=False)

    scrap = Part("RemainsScrap")
    gcyl(scrap, "teal_paint", 1.12, 1.28, 0.68, (0.20, 0.85, 0.35), ph.C_TEAL_DK, segs=14, rot=(0.14, 0.18, 0.10))
    ring_g(scrap, "teal_paint", 0.90, 1.32, 0.38, segs=14, at=(-1.55, 0.68, 1.55), rot=(0.08, 0.12, 0.25), color=cc.C_OLD_PAINT)
    cc.finish_pivot(scrap, (0, 0, 0), parent=root, weather=False)

    cc.export_camp(root, "camp_lobber_remains", is_remains=True, max_height=1.6)


if __name__ == "__main__":
    build_whole()
    build_remains()
