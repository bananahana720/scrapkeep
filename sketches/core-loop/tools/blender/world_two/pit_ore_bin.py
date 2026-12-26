"""World 2 Pit breakable #3: Ore Bin (10 x 14 x 10 m), Empty State, Ore Stream, and Poured Heap.

Exports (assets/models/world_two/):
  - pit_ore_bin.glb        (timber + steel + rock + Gate node = 4 draws; top-hinged chute Gate)
  - pit_ore_bin_empty.glb  (timber + steel = 2 draws; empty bin with gate lifted open)
  - pit_ore_stream.glb     (rock = 1 draw; falling column of copper ore from chute mouth)
  - pit_ore_heap.glb       (rock = 1 draw; 12.4 m wide x 3.3 m tall poured heap, slope ~28 deg < 30 deg, its foot runs out flat!)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/pit_ore_bin.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gcyl, gbeam, rod_g, g  # noqa: E402
import common  # noqa: E402

GATE_PIVOT = (0.0, 4.35, 3.85)


def _add_bin_structure(timber, steel, open_gate=False, simple=False):
    bx_fn = w2.gbox if simple else cbox
    # Four stout braced square-timber legs (0.95 x 0.95 m) standing flush on iron shoes at y=0
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            lx, lz = sx * 3.85, sz * 3.85
            bx_fn(steel, "steel", (1.28, 0.24, 1.28), (lx, 0.12, lz), w2.C_IRON_DK)
            bx_fn(timber, "timber", (0.95, 5.10, 0.95), (lx, 2.75, lz), w2.C_TIMBER_DK)
            if not simple:
                w2.wedge(timber, "timber", (0.68, 0.55, 0.72), (sx * 3.15, 4.78, sz * 3.85), color=w2.C_TIMBER)
                cbox(steel, "steel", (1.06, 0.24, 1.06), (lx, 2.25, lz), w2.C_RUST, ch=0.02)
                cbox(steel, "steel", (1.06, 0.24, 1.06), (lx, 4.55, lz), w2.C_IRON_DK, ch=0.02)

    # Diagonal X-bracing on left, right, and rear leg bays (keep FRONT +Z clear for rolling underneath!)
    for sx in (-1.0, 1.0):
        gbeam(timber, "timber", (sx * 3.85, 0.55, -3.65), (sx * 3.85, 4.75, 3.65), 0.34, w2.C_TIMBER)
        gbeam(timber, "timber", (sx * 3.85, 0.55, 3.65), (sx * 3.85, 4.75, -3.65), 0.34, w2.C_TIMBER_DK)
    gbeam(timber, "timber", (-3.65, 0.55, -3.85), (3.65, 4.75, -3.85), 0.34, w2.C_TIMBER)
    gbeam(timber, "timber", (3.65, 0.55, -3.85), (-3.65, 4.75, -3.85), 0.34, w2.C_TIMBER_DK)

    # Heavy perimeter floor sill beams carrying silo box (y = 5.05..5.65)
    for sz in (-3.85, 3.85):
        bx_fn(timber, "timber", (9.4, 0.65, 0.95), (0.0, 5.25, sz), w2.C_TIMBER_DK)
    for sx in (-3.85, 3.85):
        bx_fn(timber, "timber", (0.95, 0.65, 7.6), (sx, 5.25, 0.0), w2.C_TIMBER_DK)

    # Massive 9.4 x 8.1 x 9.4 m square-timber silo hopper walls (y = 5.4..13.5 m)
    wall_t = 0.52
    hw = 4.45
    y0, y1 = 5.35, 13.65
    ym = (y0 + y1) * 0.5
    yh = y1 - y0
    bx_fn(timber, "timber", (hw * 2.0, yh, wall_t), (0.0, ym, hw), w2.C_TIMBER)
    bx_fn(timber, "timber", (hw * 2.0, yh, wall_t), (0.0, ym, -hw), w2.C_TIMBER_DK)
    bx_fn(timber, "timber", (wall_t, yh, hw * 2.0 - 0.8), (hw, ym, 0.0), w2.C_TIMBER_LT)
    bx_fn(timber, "timber", (wall_t, yh, hw * 2.0 - 0.8), (-hw, ym, 0.0), w2.C_TIMBER)
    bx_fn(timber, "timber", (8.2, 0.48, 8.2), (0.0, 5.52, 0.0), w2.C_TIMBER_DK)

    # Heavy horizontal iron tie-bands + corner vertical angle straps around silo exterior
    for by in ((6.15, 13.05) if simple else (6.15, 8.45, 10.75, 13.05)):
        col = w2.C_IRON_DK if by in (6.15, 13.05) else w2.C_RUST
        bx_fn(steel, "steel", (hw * 2.0 + 0.65, 0.34, 0.24), (0.0, by, hw + 0.28), col)
        bx_fn(steel, "steel", (hw * 2.0 + 0.65, 0.34, 0.24), (0.0, by, -hw - 0.28), col)
        bx_fn(steel, "steel", (0.24, 0.30, hw * 2.0 - 0.10), (hw + 0.28, by, 0.0), col)
        bx_fn(steel, "steel", (0.24, 0.30, hw * 2.0 - 0.10), (-hw - 0.28, by, 0.0), col)
        if not simple:
            for bx in (-3.2, -1.6, 0.0, 1.6, 3.2):
                w2.hex_bolt(steel, "steel", (bx, by, hw + 0.34), (0, 0, 1), r=0.075, h=0.09)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            bx_fn(steel, "steel", (0.48, yh + 0.25, 0.48), (sx * (hw + 0.14), ym, sz * (hw + 0.14)), w2.C_IRON_DK)

    # Sloped steel discharge chute funnel projecting forward from under the hopper floor
    bx_fn(steel, "steel", (3.8, 0.22, 3.8), (0.0, 3.65, 2.35), w2.C_IRON_DK, rot=(math.radians(-26.0), 0.0, 0.0))
    for sx in (-1.0, 1.0):
        bx_fn(steel, "steel", (0.26, 2.05, 3.45), (sx * 1.82, 4.35, 2.35), w2.C_RUST)
    gcyl(steel, "steel", 0.18, 0.18, 4.25, GATE_PIVOT, w2.C_IRON_LT, segs=8 if simple else 10, rot=(0.0, math.pi * 0.5, 0.0))
    bx_fn(steel, "steel", (4.2, 0.38, 0.14), (0.0, 5.25, 4.38), w2.C_SAFETY_YELLOW)

    if open_gate:
        bx_fn(steel, "steel", (3.42, 0.22, 1.85), (0.0, 4.55, 4.78), w2.C_SAFETY_YELLOW, rot=(math.radians(-12.0), 0.0, 0.0))


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("PitOreBin")

    base = Part("Base")
    _add_bin_structure(base, base, open_gate=False)
    # Copper ore heap crest brimming inside the top silo mouth (y = 12.8..13.95)
    for (ox, oz), rx, ry, rz, sd, col in (
        ((0.0, 0.0), 3.6, 1.15, 3.6, 1, w2.C_ROCK_ORE),
        ((-2.1, -1.6), 2.1, 0.95, 2.0, 2, w2.C_VERDIGRIS),
        ((2.2, 1.4), 2.0, 0.90, 2.1, 3, w2.C_RUST),
        ((-1.8, 1.8), 1.9, 0.85, 1.9, 4, w2.C_ROCK),
        ((1.9, -1.9), 2.0, 0.88, 1.8, 5, w2.C_ROCK_ORE),
    ):
        w2.rock_chunk(base, "rock", (ox, 13.05, oz), rx, ry, rz, seed=300 + sd, color=col)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=5.2)

    # Separate top-hinged chute Gate node (pivot EXACTLY at (0.0, 4.35, 3.85), swings UP around Godot +X!)
    gate = Part("Gate")
    cbox(gate, "steel", (3.38, 1.95, 0.22), (0.0, 3.38, 3.92), w2.C_IRON, ch=0.025)
    cbox(gate, "steel", (3.32, 0.26, 0.30), (0.0, 2.55, 3.98), w2.C_SAFETY_YELLOW, ch=0.02)
    for sx in (-1.25, 0.0, 1.25):
        cbox(gate, "steel", (0.20, 1.88, 0.28), (sx, 3.38, 3.98), w2.C_RUST_DK, ch=0.015)
    w2.finish_pivot(gate, GATE_PIVOT, parent=root, verdigris_y=3.4)

    print(f"AXIS pit_ore_bin Gate hinge={GATE_PIVOT} axis_godot=(1.0, 0.0, 0.0)")
    w2.export_w2_camp(root, "pit_ore_bin", max_tris=8000, max_draws=6)


def build_empty():
    w2.setup_w2_slots()
    root = common.empty("PitOreBinEmpty")
    base = Part("EmptyBin")
    _add_bin_structure(base, base, open_gate=True, simple=True)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=5.2)
    w2.export_w2_camp(root, "pit_ore_bin_empty", max_tris=1500, max_draws=2)


def build_stream():
    """Falling column of copper ore pouring down from the chute mouth (bottom y=0.0, height 5.2 m)."""
    w2.setup_w2_slots()
    root = common.empty("PitOreStream")
    ore = Part("Stream")
    for i in range(9):
        t = i / 8.0
        y = 0.32 + t * 4.55
        r = 1.25 - 0.35 * t
        col = w2.C_ROCK_ORE if i % 3 == 0 else (w2.C_VERDIGRIS if i % 3 == 1 else w2.C_RUST)
        w2.rock_chunk(ore, "rock", (math.sin(i * 1.9) * 0.24, y, math.cos(i * 2.1) * 0.22), r, 0.58, r * 0.92, seed=400 + i, color=col)
    w2.finish_pivot(ore, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "pit_ore_stream", max_tris=1500, max_draws=1)


def build_heap():
    """Poured copper ore heap: 3.25 m tall, slope ~27.6 deg, with a foot that runs out flat to 10.3 m
    and on under the ground, so a ball is led up it. The profile is the solid's (pit_props.gd HEAP_CONES)."""
    w2.setup_w2_slots()
    root = common.empty("PitOreHeap")
    ore = Part("Heap")
    segs = 18
    rings = []
    profiles = [
        (17.00, -0.96),
        (10.30, -0.09),
        (7.00, 0.338),
        (5.90, 0.624),
        (4.90, 1.014),
        (3.40, 1.794),
        (2.00, 2.522),
        (0.60, 3.25),
    ]
    for r_i, (rad, h) in enumerate(profiles):
        ring = []
        for k in range(segs):
            a = k * math.tau / segs
            wob = 1.0 + 0.02 * math.sin(a * 3.0 + r_i) + 0.015 * math.cos(a * 5.0 - r_i)
            x = math.cos(a) * rad * wob
            z = math.sin(a) * rad * wob
            ring.append(ore.bm.verts.new(Vector(g(x, h, z))))
        rings.append(ring)
    # Close the base and the top
    f_bot = ore.bm.faces.new(list(reversed(rings[0])))
    f_top = ore.bm.faces.new(rings[-1])
    ore.paint([f_bot], "rock", w2.C_ROCK_DK)
    ore.paint([f_top], "rock", w2.C_ROCK_ORE)
    for r_i in range(len(rings) - 1):
        ra, rb = rings[r_i], rings[r_i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            f = ore.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            # Smoothly blended earthy copper/basalt mottling (never a radial checkerboard!)
            n = w2.hn(k * 7, r_i * 13, 91)
            col = w2.mix3(w2.C_ROCK_DK, w2.C_ROCK_ORE, 0.35 + 0.45 * n)
            if n > 0.72:
                col = w2.mix3(col, w2.C_VERDIGRIS, 0.42)
            elif n < 0.24:
                col = w2.mix3(col, w2.C_RUST, 0.35)
            ore.paint([f], "rock", col)
    w2.finish_pivot(ore, (0.0, 0.0, 0.0), parent=root)
    w2.export_w2_camp(root, "pit_ore_heap", max_tris=1500, max_draws=1)


if __name__ == "__main__":
    build_whole()
    build_empty()
    build_stream()
    build_heap()
