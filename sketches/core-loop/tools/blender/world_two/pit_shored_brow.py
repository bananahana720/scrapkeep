"""World 2 Pit breakable #4: Shored Brow (20 x 8 x 5 m) and Fallen Rubble Slope.

Exports (assets/models/world_two/):
  - pit_shored_brow.glb        (rock + timber + steel = 3 draws; rock overhang held by 8 square props)
  - pit_shored_brow_fallen.glb (rock + timber = 2 draws; collapsed rubble slope under 28 deg!)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_shored_brow.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("PitShoredBrow")

    base = Part("Base")
    # Stratified rock rear buttress wall grounded at y=0, z=-2.4..-0.9
    cbox(base, "rock", (19.6, 5.10, 2.20), (0.0, 2.55, -1.35), w2.C_ROCK_DK, ch=0.22)
    # Massive overhanging rock brow shelf projecting forward to z=+2.5, y=4.7..7.95!
    cbox(base, "rock", (20.0, 3.25, 4.95), (0.0, 6.32, 0.0), w2.C_ROCK, ch=0.28)
    for i in range(9):
        bx = -8.4 + i * 2.1
        w2.rock_chunk(base, "rock", (bx, 6.65 + (i % 2) * 0.25, 1.35 - (i % 3) * 0.35), 1.65, 1.15, 1.45, seed=500 + i, color=w2.C_ROCK_ORE if i % 3 == 0 else w2.C_ROCK)

    # Full-width timber mudsill & cap header beam along the open front face (z = +1.75)
    cbox(base, "timber", (19.4, 0.36, 0.85), (0.0, 0.18, 1.75), w2.C_TIMBER_DK, ch=0.03)
    cbox(base, "timber", (19.4, 0.42, 0.88), (0.0, 4.72, 1.75), w2.C_TIMBER_DK, ch=0.03)

    # Eight stout square timber props (0.55 x 0.55 x 4.5 m) holding up the overhang!
    for i in range(8):
        px = -8.4 + i * 2.4
        cbox(base, "timber", (0.55, 4.55, 0.55), (px, 2.52, 1.75), w2.C_TIMBER if i % 2 == 0 else w2.C_TIMBER_LT, ch=0.03)
        # Wedges seated under the cap beam
        w2.wedge(base, "timber", (0.62, 0.28, 0.62), (px, 4.42, 1.75), color=w2.C_TIMBER_DK)
        # Iron anchor base & head straps
        cbox(base, "steel", (0.66, 0.22, 0.66), (px, 0.44, 1.75), w2.C_IRON_DK, ch=0.015)
        cbox(base, "steel", (0.66, 0.22, 0.66), (px, 3.95, 1.75), w2.C_RUST, ch=0.015)
        # Subtle yellow strike band on the middle four props
        if 2 <= i <= 5:
            cbox(base, "steel", (0.64, 0.28, 0.64), (px, 1.95, 1.75), w2.C_SAFETY_YELLOW, ch=0.012)
        # Diagonal rear brace back into rock wall
        gbeam(base, "timber", (px, 3.65, 1.65), (px, 4.65, -0.35), 0.30, w2.C_TIMBER_DK)

    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.0)
    w2.export_w2_camp(root, "pit_shored_brow", max_tris=8000, max_draws=6)


def build_fallen():
    """Collapsed rubble slope: 20 m wide, rising gently from y=0 at z=+5.6 to y=3.6 at z=-2.2 (~24.8 deg!)."""
    w2.setup_w2_slots()
    root = common.empty("PitShoredBrowFallen")

    rock = Part("FallenRock")
    # Solid closed wedge-profile slope ramp along X (-10..+10) so a ball rolls smoothly right over it!
    profile = [(-2.6, 0.0), (5.8, 0.0), (5.4, 0.18), (1.8, 1.85), (-1.4, 3.35), (-2.6, 3.55)]
    vl = [rock.bm.verts.new(Vector(g(-9.8, y, z))) for (z, y) in profile]
    vr = [rock.bm.verts.new(Vector(g(9.8, y, z))) for (z, y) in profile]
    faces = [rock.bm.faces.new(list(reversed(vl))), rock.bm.faces.new(vr)]
    n = len(profile)
    for i in range(n):
        j = (i + 1) % n
        faces.append(rock.bm.faces.new((vl[i], vl[j], vr[j], vr[i])))
    rock.paint(faces, "rock", w2.C_ROCK)
    # Angular edge boulders framing flanks (kept outside the clear center rolling line, seated >= y=0!)
    for sx in (-1.0, 1.0):
        w2.rock_chunk(rock, "rock", (sx * 8.2, 0.95, 2.2), 1.8, 1.05, 1.8, seed=600 + int(sx), color=w2.C_ROCK_DK)
        w2.rock_chunk(rock, "rock", (sx * 7.4, 1.85, -0.4), 1.9, 1.15, 1.6, seed=610 + int(sx), color=w2.C_ROCK_ORE)
    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)

    timber = Part("FallenTimber")
    # Broken snapped square-timber prop lengths poking organically out of the flank rubble
    for x, y, z, yaw in ((-6.8, 0.95, 2.8, 0.42), (-4.2, 1.45, 1.6, -0.28), (4.6, 1.25, 1.8, 0.35), (7.1, 0.95, 2.5, -0.52)):
        cbox(timber, "timber", (0.52, 0.52, 3.2), (x, y, z), w2.C_TIMBER_DK, ch=0.025, rot=(math.radians(22.0), 0.0, yaw))
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root)

    w2.export_w2_camp(root, "pit_shored_brow_fallen", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_whole()
    build_fallen()
