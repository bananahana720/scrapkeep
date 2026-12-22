"""World 2 Pit piece #9: pit_kest_skip.glb, pit_kest_cage.glb, pit_kest_sheave.glb.

  - pit_kest_skip.glb   : 6 x 4 x 6 m counterweight skip. Separate `Floor` node (flat steel deck
                          at y=0..0.34 m). Origin ground center (0, 0, 0).
  - pit_kest_cage.glb   : 4 x 5 x 4 m barred hoist cage with timber deck, roof crosshead, clevis,
                          separate hinged `Door` node (pivot on left hinge (-1.82, 0.30, 1.90),
                          opens outward +Z around +Y), and emissive `Lamp` node inside.
                          Origin ground center (0, 0, 0).
  - pit_kest_sheave.glb : 5.0 m diameter spoked pulley wheel with deep cable groove and axle collar.
                          Origin exact rotation axle (0, 0, 0), spins around +Z.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_kest_rig.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g, g  # noqa: E402
import common  # noqa: E402


def build_skip():
    w2.setup_w2_slots()
    root = common.empty("PitKestSkip")
    base = Part("Base")

    # Heavy corner structural posts & timber bumper rails around 6 x 4 x 6 m skip
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(base, "steel", (0.46, 3.85, 0.46), (sx * 2.77, 1.95, sz * 2.77), w2.C_IRON_LT, ch=0.025)
    # Three steel side walls (keep front +Z lower rim readable as a slam-into-it bucket!)
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.24, 3.30, 5.42), (sx * 2.86, 1.98, 0.0), w2.C_IRON_DK, ch=0.02)
        cbox(base, "timber", (0.22, 0.44, 5.20), (sx * 2.94, 3.68, 0.0), w2.C_TIMBER_LT, ch=0.02)
        # Lighter steel cross ribs
        for rz in (-1.4, 0.0, 1.4):
            cbox(base, "steel", (0.36, 3.10, 0.22), (sx * 2.88, 1.88, rz), w2.C_IRON_LT, ch=0.015)
    cbox(base, "steel", (5.42, 3.30, 0.24), (0.0, 1.98, -2.86), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (5.42, 1.25, 0.24), (0.0, 0.96, 2.86), w2.C_RUST, ch=0.02)
    # Cap-lamp yellow top edge band marking the counterweight target from 150 m
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.34, 0.34, 6.02), (sx * 2.85, 3.84, 0.0), w2.C_SAFETY_YELLOW, ch=0.02)
    cbox(base, "steel", (6.02, 0.34, 0.34), (0.0, 3.84, -2.85), w2.C_SAFETY_YELLOW, ch=0.02)
    # Overhead diagonal lifting bail crossbar (sits at side edge so top stays open to slam into!)
    for sx in (-1.0, 1.0):
        gbeam(base, "steel", (sx * 2.75, 3.65, -2.2), (sx * 2.75, 3.65, 2.2), 0.26, w2.C_IRON_LT)
        cbox(base, "steel", (0.36, 0.56, 0.42), (sx * 2.75, 4.02, 0.0), w2.C_IRON_LT, ch=0.02)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.4)

    # Separate `Floor` node (solid flat 5.9 x 0.34 x 5.9 m steel deck at y=0..0.34)
    floor = Part("Floor")
    cbox(floor, "steel", (5.92, 0.34, 5.92), (0.0, 0.17, 0.0), w2.C_IRON_LT, ch=0.02)
    w2.finish_pivot(floor, (0.0, 0.17, 0.0), parent=root, verdigris_y=0.3)

    w2.export_w2_camp(root, "pit_kest_skip", max_tris=4000, max_draws=3)


def build_cage():
    w2.setup_w2_slots()
    root = common.empty("PitKestCage")
    base = Part("Base")

    # Heavy timber & steel floor deck (4 x 0.30 x 4 m)
    cbox(base, "timber", (3.92, 0.28, 3.92), (0.0, 0.14, 0.0), w2.C_TIMBER_DK, ch=0.025)
    cbox(base, "steel", (4.00, 0.24, 4.00), (0.0, 0.16, 0.0), w2.C_IRON_LT, ch=0.02)
    # Four corner angle posts rising to y=4.65 m
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(base, "steel", (0.28, 4.58, 0.28), (sx * 1.86, 2.42, sz * 1.86), w2.C_IRON_LT, ch=0.02)
    # Barred vertical steel cage rails on left, right, and rear walls
    for i in range(5):
        off = -1.2 + i * 0.6
        for sx in (-1.0, 1.0):
            rod_g(base, "steel", (sx * 1.86, 0.28, off), (sx * 1.86, 4.55, off), 0.055, segs=6, color=w2.C_IRON_DK)
        rod_g(base, "steel", (off, 0.28, -1.86), (off, 4.55, -1.86), 0.055, segs=6, color=w2.C_IRON_DK)
    # Mid-height safety yellow horizontal belt around 3 closed sides
    for sx in (-1.0, 1.0):
        cbox(base, "steel", (0.16, 0.26, 3.76), (sx * 1.86, 2.35, 0.0), w2.C_SAFETY_YELLOW, ch=0.015)
    cbox(base, "steel", (3.76, 0.26, 0.16), (0.0, 2.35, -1.86), w2.C_SAFETY_YELLOW, ch=0.015)
    # Small timber bench inside against rear wall (room for Kest!)
    cbox(base, "timber", (2.8, 0.18, 0.62), (0.0, 0.92, -1.35), w2.C_TIMBER_LT, ch=0.015)
    for sx in (-1.0, 1.0):
        cbox(base, "timber", (0.20, 0.68, 0.56), (sx * 1.15, 0.56, -1.35), w2.C_TIMBER_DK, ch=0.015)
    # Roof plate + crosshead hoist beam + top cable clevis lug (y=4.55..5.00 m)
    cbox(base, "steel", (4.00, 0.22, 4.00), (0.0, 4.62, 0.0), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (4.12, 0.28, 0.56), (0.0, 4.82, 0.0), w2.C_IRON_LT, ch=0.02)
    cbox(base, "steel", (0.48, 0.34, 0.42), (0.0, 4.92, 0.0), w2.C_SAFETY_YELLOW, ch=0.02)
    # Interior hanging lamp rod
    rod_g(base, "steel", (0.0, 4.55, 0.0), (0.0, 3.85, 0.0), 0.04, segs=6, color=w2.C_IRON_LT)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.2)

    # Separate hinged `Door` node on front +Z face (pivot at left hinge (-1.82, 0.30, 1.90))
    door = Part("Door")
    cbox(door, "steel", (3.56, 0.18, 0.16), (0.0, 0.42, 1.90), w2.C_IRON_LT, ch=0.015)
    cbox(door, "steel", (3.56, 0.18, 0.16), (0.0, 4.38, 1.90), w2.C_IRON_LT, ch=0.015)
    cbox(door, "steel", (3.56, 0.24, 0.18), (0.0, 2.35, 1.90), w2.C_SAFETY_YELLOW, ch=0.015)
    for i in range(6):
        dx = -1.55 + i * 0.62
        rod_g(door, "steel", (dx, 0.34, 1.90), (dx, 4.46, 1.90), 0.055, segs=6, color=w2.C_IRON_DK)
    # Left & right vertical door stiles + hinge pin bosses
    cbox(door, "steel", (0.18, 4.18, 0.18), (-1.72, 2.40, 1.90), w2.C_IRON_LT, ch=0.015)
    cbox(door, "steel", (0.18, 4.18, 0.18), (1.72, 2.40, 1.90), w2.C_IRON_LT, ch=0.015)
    w2.finish_pivot(door, (-1.82, 0.30, 1.90), parent=root, verdigris_y=1.2)

    lamp = Part("Lamp")
    gcyl(lamp, "lamp", 0.22, 0.18, 0.42, (0.0, 3.68, 0.0), w2.C_SAFETY_YELLOW, segs=10)
    w2.finish_pivot(lamp, (0.0, 3.68, 0.0), parent=root, weather=False)

    w2.export_w2_camp(root, "pit_kest_cage", max_tris=4000, max_draws=4)


def build_sheave():
    """5.0 m diameter spoked headframe pulley wheel; origin at rotation axle (0,0,0), spins around +Z."""
    w2.setup_w2_slots()
    root = common.empty("PitKestSheave")
    steel = Part("SheaveSteel")

    r_out = 2.50
    r_mid = 2.18
    r_in = 1.96
    segs = 28

    # Closed manifold grooved pulley rim built from 4 radial rings per station
    prof = [
        (r_in, -0.34), (r_out, -0.36), (r_out, -0.18), (r_mid, -0.06),
        (r_mid, 0.06), (r_out, 0.18), (r_out, 0.36), (r_in, 0.34),
    ]
    rings = []
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        ca, sa = math.cos(a), math.sin(a)
        rings.append([steel.bm.verts.new(Vector(g(ca * rr, sa * rr, dz))) for (rr, dz) in prof])
    np_ = len(prof)
    for i in range(segs):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs]
        col = w2.C_IRON_LT if i % 2 == 0 else w2.C_IRON_DK
        fs = [steel.bm.faces.new((r0[k], r1[k], r1[(k + 1) % np_], r0[(k + 1) % np_])) for k in range(np_)]
        steel.paint(fs, "steel", col)

    # Eight thick flat-bar spokes spanning hub to inner rim
    for k in range(8):
        a = math.pi * k / 4.0
        ca, sa = math.cos(a), math.sin(a)
        gbeam(steel, "steel", (ca * 0.42, sa * 0.42, 0.0), (ca * (r_in + 0.08), sa * (r_in + 0.08), 0.0), 0.22, w2.C_RUST if k % 2 == 0 else w2.C_IRON_LT)

    # Heavy riveted central hub & axle boss
    gcyl(steel, "steel", 0.62, 0.62, 0.88, (0.0, 0.0, 0.0), w2.C_IRON_DK, segs=16, rot=(math.pi * 0.5, 0.0, 0.0))
    gcyl(steel, "steel", 0.28, 0.28, 1.24, (0.0, 0.0, 0.0), w2.C_IRON_LT, segs=12, rot=(math.pi * 0.5, 0.0, 0.0))

    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.0)
    w2.export_w2_camp(root, "pit_kest_sheave", max_tris=2400, max_draws=1)


if __name__ == "__main__":
    build_skip()
    build_cage()
    build_sheave()
