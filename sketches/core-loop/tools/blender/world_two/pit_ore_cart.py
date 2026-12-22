"""World 2 Pit breakable #1: Ore Cart, Chock Wedge, and Broken Cart (3.0 x 2.4 x 4.0 m).

Exports (assets/models/world_two/):
  - pit_ore_cart.glb       (steel + rock = 2 draws; body on 4 flanged wheels + copper ore heap)
  - pit_ore_chock.glb      (timber = 1 draw; tapered wooden wedge 0.55 x 0.38 x 0.90 m)
  - pit_ore_cart_broken.glb (steel + rock = 2 draws; body on side, two loose wheels, spilled ore)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_ore_cart.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g, g  # noqa: E402
import common  # noqa: E402


def _add_flanged_wheel(part, slot, center_g, r_tread=0.42, r_flange=0.52, width=0.20, inner_side=1.0, rot=(0.0, math.pi * 0.5, 0.0)):
    cx, cy, cz = center_g
    gcyl(part, slot, r_tread, r_tread, width, center_g, w2.C_IRON_DK, segs=16, rot=rot)
    if abs(rot[1] - math.pi * 0.5) < 0.1:
        gcyl(part, slot, r_flange, r_flange, 0.055, (cx + inner_side * (width * 0.42), cy, cz), w2.C_IRON_LT, segs=16, rot=rot)
        gcyl(part, slot, 0.15, 0.15, width + 0.12, center_g, w2.C_RUST, segs=8, rot=rot)
    else:
        gcyl(part, slot, r_flange, r_flange, 0.055, (cx, cy + inner_side * (width * 0.42), cz), w2.C_IRON_LT, segs=16, rot=rot)
        gcyl(part, slot, 0.15, 0.15, width + 0.12, center_g, w2.C_RUST, segs=8, rot=rot)


def _add_ore_heap(part, slot, center_g, sx=1.25, sy=0.55, sz=1.55, seed_base=40):
    cx, cy, cz = center_g
    chunks = [
        ((0.0, 0.22, 0.0), 0.72, 0.42, 0.92, 1, w2.C_ROCK_ORE),
        ((-0.58, 0.10, -0.62), 0.56, 0.34, 0.58, 2, w2.C_VERDIGRIS),
        ((0.55, 0.12, -0.58), 0.58, 0.36, 0.62, 3, w2.C_RUST),
        ((-0.52, 0.14, 0.68), 0.54, 0.34, 0.55, 4, w2.C_ROCK),
        ((0.56, 0.10, 0.62), 0.55, 0.32, 0.60, 5, w2.C_ROCK_ORE),
        ((0.0, 0.42, -0.35), 0.48, 0.30, 0.50, 6, w2.C_VERDIGRIS),
        ((0.12, 0.36, 0.48), 0.46, 0.28, 0.48, 7, w2.C_RUST),
        ((-0.65, 0.05, 0.02), 0.42, 0.28, 0.52, 8, w2.C_ROCK_DK),
        ((0.68, 0.06, -0.05), 0.44, 0.26, 0.50, 9, w2.C_ROCK_ORE),
    ]
    for (ox, oy, oz), rx, ry, rz, sd, col in chunks:
        w2.rock_chunk(part, slot, (cx + ox * sx, cy + oy * sy, cz + oz * sz), rx * sx * 0.85, ry * sy * 1.15, rz * sz * 0.72, seed=seed_base + sd, color=col)


def build_cart():
    w2.setup_w2_slots()
    root = common.empty("PitOreCart")

    base = Part("Base")
    # 4 flanged steel wheels sitting solidly at y = 0.0 (r_flange = 0.50 -> axle y = 0.50!)
    for az in (-1.12, 1.12):
        for sx in (-1.0, 1.0):
            _add_flanged_wheel(base, "steel", (sx * 1.10, 0.50, az), r_tread=0.42, r_flange=0.50, width=0.20, inner_side=-sx)
        # Solid steel axle connecting both wheels straight through underframe bearings
        rod_g(base, "steel", (-1.22, 0.50, az), (1.22, 0.50, az), 0.095, segs=8, color=w2.C_IRON_DK)
        for sx in (-1.0, 1.0):
            cbox(base, "steel", (0.28, 0.36, 0.34), (sx * 0.88, 0.68, az), w2.C_RUST_DK, ch=0.02)

    # Heavy riveted underframe chassis + end link-pin couplers
    cbox(base, "steel", (2.42, 0.24, 3.65), (0.0, 0.82, 0.0), w2.C_IRON_DK, ch=0.03)
    for sz in (-1.0, 1.0):
        cbox(base, "steel", (0.95, 0.22, 0.28), (0.0, 0.78, sz * 1.88), w2.C_RUST, ch=0.02)
        cbox(base, "steel", (0.34, 0.14, 0.36), (0.0, 0.78, sz * 2.02), w2.C_IRON_LT, ch=0.015)

    # Flared battered steel ore tub (4 thick solid walls + bottom floor plate!)
    y_bot, y_top = 0.96, 2.08
    bx, bz = 1.16, 1.56
    tx, tz = 1.44, 1.88
    wall_t = 0.12
    cbox(base, "steel", (bx * 2.0, 0.16, bz * 2.0), (0.0, y_bot, 0.0), w2.C_IRON_DK, ch=0.02)
    w2.slab_quad(base, "steel", (-bx, y_bot, bz), (bx, y_bot, bz), (tx, y_top, tz), (-tx, y_top, tz), wall_t, w2.C_IRON)
    w2.slab_quad(base, "steel", (bx, y_bot, -bz), (-bx, y_bot, -bz), (-tx, y_top, -tz), (tx, y_top, -tz), wall_t, w2.C_IRON_DK)
    w2.slab_quad(base, "steel", (-bx, y_bot, -bz), (-bx, y_bot, bz), (-tx, y_top, tz), (-tx, y_top, -tz), wall_t, w2.C_RUST)
    w2.slab_quad(base, "steel", (bx, y_bot, bz), (bx, y_bot, -bz), (tx, y_top, -tz), (tx, y_top, tz), wall_t, w2.C_RUST_DK)

    # Heavy outer rim lip & reinforcing side angle ribs with seated flat hex bolts
    cbox(base, "steel", (tx * 2.0 + 0.22, 0.16, 0.18), (0.0, y_top, tz + 0.04), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (tx * 2.0 + 0.22, 0.16, 0.18), (0.0, y_top, -tz - 0.04), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (0.18, 0.16, tz * 2.0 - 0.18), (tx + 0.04, y_top, 0.0), w2.C_IRON_DK, ch=0.02)
    cbox(base, "steel", (0.18, 0.16, tz * 2.0 - 0.18), (-tx - 0.04, y_top, 0.0), w2.C_IRON_DK, ch=0.02)
    for sx in (-1.0, 1.0):
        for rz in (-0.95, 0.0, 0.95):
            gbeam(base, "steel", (sx * (bx + 0.08), y_bot + 0.05, rz), (sx * (tx + 0.08), y_top - 0.04, rz), 0.12, w2.C_IRON_DK)
    # Cap-lamp yellow painted stripe on front tub face
    cbox(base, "steel", (1.65, 0.22, 0.08), (0.0, 1.56, 1.76), w2.C_SAFETY_YELLOW, ch=0.015, rot=(math.radians(-16.0), 0.0, 0.0))
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.4)

    ore = Part("OreHeap")
    _add_ore_heap(ore, "rock", (0.0, 1.88, 0.0), sx=1.22, sy=0.72, sz=1.62, seed_base=101)
    w2.finish_pivot(ore, (0.0, 0.0, 0.0), parent=root)

    w2.export_w2_camp(root, "pit_ore_cart", max_tris=8000, max_draws=6)


def build_chock():
    w2.setup_w2_slots()
    root = common.empty("PitOreChock")
    p = Part("Chock")
    # Tapered wooden wedge 0.55 wide x 0.38 tall x 0.90 long, sitting flat on y=0!
    hw = 0.275
    outline = [(-0.45, 0.0), (0.45, 0.0), (0.45, 0.38)]
    vl = [p.bm.verts.new(Vector(g(-hw, y, z))) for (z, y) in outline]
    vr = [p.bm.verts.new(Vector(g(hw, y, z))) for (z, y) in outline]
    faces = [
        p.bm.faces.new((vl[0], vl[2], vl[1])),
        p.bm.faces.new((vr[0], vr[1], vr[2])),
        p.bm.faces.new((vl[0], vl[1], vr[1], vr[0])),
        p.bm.faces.new((vl[1], vl[2], vr[2], vr[1])),
        p.bm.faces.new((vl[2], vl[0], vr[0], vr[2])),
    ]
    p.paint(faces, "timber", w2.C_TIMBER)
    # Thick timber stop cleat bolted across back heel
    cbox(p, "timber", (0.58, 0.14, 0.14), (0.0, 0.28, 0.41), w2.C_TIMBER_DK, ch=0.015)
    w2.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "pit_ore_chock", max_tris=400, max_draws=1)


def build_broken():
    w2.setup_w2_slots()
    root = common.empty("PitOreCartBroken")

    steel = Part("BrokenSteel")
    # Tipped ore tub lying solidly on its side on y=0.0 (horizontal yaw around Blender Z!)
    cbox(steel, "steel", (1.28, 1.28, 3.45), (-0.42, 0.64, -0.15), w2.C_RUST_DK, ch=0.04, rot=(0.0, 0.0, 0.18))
    # Flared bent rim flange resting along the open side facing +X toward the spilled ore
    cbox(steel, "steel", (0.18, 1.48, 3.55), (0.22, 0.74, -0.15), w2.C_IRON_DK, ch=0.025, rot=(0.0, 0.0, 0.18))
    # Broken steel underframe rail stub attached along the underside facing -X
    cbox(steel, "steel", (0.26, 1.18, 2.85), (-1.12, 0.60, -0.15), w2.C_IRON, ch=0.025, rot=(0.0, 0.0, 0.18))
    # Two loose flanged mine wheels lying flat on the ground y=0!
    _add_flanged_wheel(steel, "steel", (1.58, 0.10, 1.45), r_tread=0.40, r_flange=0.50, width=0.18, inner_side=1.0, rot=(0.0, 0.0, 0.0))
    _add_flanged_wheel(steel, "steel", (-0.95, 0.10, 2.05), r_tread=0.40, r_flange=0.50, width=0.18, inner_side=1.0, rot=(0.0, 0.0, 0.0))
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.6)

    ore = Part("BrokenOre")
    # Spilled copper ore mound fanning out beside the open mouth of the tipped tub
    _add_ore_heap(ore, "rock", (0.98, 0.02, -0.10), sx=1.12, sy=0.56, sz=1.45, seed_base=205)
    w2.finish_pivot(ore, (0.0, 0.0, 0.0), parent=root)

    w2.export_w2_camp(root, "pit_ore_cart_broken", max_tris=1500, max_draws=2)


if __name__ == "__main__":
    build_cart()
    build_chock()
    build_broken()
