"""Headless recipe for keeper marks (wave 46 E3-02, PR-10 NB3 overhaul): the camp's shift board of bolted timber
planks with stamped copper keeper plaque & work-order sheets, plus optional rescue keeper scarf (world_one).
Camp kit conventions (_camp.py header): metres at game scale, Godot +Y up, one enamel draw with COLOR_0 vertex colour +
24-ray AO/UV2 bake, every part a closed watertight solid (1.0000 manifold). Keeper hands made both: patched, bolted,
hand-made; no mint, no lettering, no hazard red, no purple.

camp_shift_board: three chunky timber planks clamped in an iron-and-copper frame with a stamped copper Keeper gear
  plaque, bone-white hash tallies, pinned parchment work orders, corrugated copper rain visor with warm bulbs, leaning
  back on iron-shod stakes. Origin on the ground under the board's middle, marks facing local +Z (the plaza).
  Collision: one box round the board and its stakes.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/keeper_marks.py [-- --out-dir DIR] [--count-only] [--include-scarf]

By default writes ONLY camp_shift_board.glb into assets/models/camp so camp-only rebuilds never touch world_one/.
Pass --include-scarf to also rebuild rescue_keeper_scarf.glb in assets/models/world_one (or --out-dir).
"""
import argparse
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk
WORLD_ONE = cp.SKETCH / "assets/models/world_one"

WOOL, WOOL_DK, WOOL_LT, FRINGE = "d4703a", "a9542c", "e08a52", "b8602f"
POLE_R = 0.14
BOARD_LEAN = math.radians(16.0)


def band(s, r_in, r_out, h, y, tilt, n, color):
    """A closed wool wrap round the pole: an annulus tilted by tilt about X, its middle at height y."""
    ct, st = math.cos(tilt), math.sin(tilt)
    quad = [(r_in, -h / 2), (r_out, -h / 2), (r_out, h / 2), (r_in, h / 2)]
    verts = []
    for k in range(n):
        a = math.tau * k / n
        for r, dy in quad:
            x, yy, z = r * math.cos(a), dy, r * math.sin(a)
            verts.append((x, y + yy * ct - z * st, yy * st + z * ct))
    faces = []
    for k in range(n):
        j = (k + 1) % n
        for q in range(4):
            m = (q + 1) % 4
            faces.append((k * 4 + q, k * 4 + m, j * 4 + m, j * 4 + q))
    s.add(verts, faces, color)


def tail(s, root, yaw, drop, swing, width, segments, phase):
    """One hanging tail: thin knit segments falling from the knot in a soft S, kicked out from the pole, striped two
    wools to one, with a fringe of loose strands at the end."""
    x, y, z = root
    seg = drop / segments
    out_x, out_z = math.sin(yaw), math.cos(yaw)
    end = (x, y, z)
    for k in range(segments):
        u = (k + .5) / segments
        out = swing * math.sin(u * math.pi * .5) + .05 * math.sin(u * math.tau + phase)
        cx, cz = x + out_x * out, z + out_z * out
        cy = y - seg * (k + .5)
        color = WOOL_LT if k % 3 == 2 else (WOOL if (k + phase) % 2 == 0 else WOOL_DK)
        cp.obox(s, (width, seg * 1.15, .075), (cx, cy, cz), color, yaw=yaw + .1 * math.sin(k + phase), pitch=.12 * math.cos(u * math.pi), roll=.04 * math.sin(2 * k + phase))
        end = (cx, cy - seg / 2, cz)
    for f in range(6):
        v = (f - 2.5) * width * .17
        cp.obox(s, (.035, .24 + .05 * (f % 2), .035), (end[0] + math.cos(yaw) * v, end[1] - .11 - .025 * (f % 2), end[2] - math.sin(yaw) * v),
                FRINGE, yaw=yaw, roll=.1 * (f - 2.5))


def scarf(s):
    band(s, POLE_R + .005, POLE_R + .19, .2, .16, .14, 14, WOOL)
    band(s, POLE_R + .02, POLE_R + .21, .22, 0.0, -.12, 14, WOOL_DK)
    band(s, POLE_R + .01, POLE_R + .19, .2, -.17, .1, 14, WOOL_LT)
    cp.obox(s, (.3, .24, .24), (.28, -.08, .28), WOOL, yaw=math.pi / 4, pitch=.3, roll=.2)
    cp.obox(s, (.22, .2, .2), (.33, -.2, .3), WOOL_DK, yaw=math.pi / 4 + .5, pitch=-.2)
    tail(s, (.36, -.22, .26), math.radians(58), 1.35, .34, .28, 8, 0)
    tail(s, (.26, -.26, .38), math.radians(30), 1.0, .24, .26, 6, 1)


def plank_marks(s, y, x0, x1, z, k, pitch):
    """Bone hash marks along one plank face: groups of four strokes and a slash, the last group still open."""
    x = x0
    group = 0
    while x + .5 < x1:
        strokes = 4 if x + 1.1 < x1 or group % 2 else 2 + k % 2
        for i in range(strokes):
            cp.obox(s, (.05, .25, .022), (x + i * .1, y + .01 * ((i + k) % 2), z), T["bone"], pitch=pitch, roll=.06 * (i - 1.5))
        if strokes == 4:
            cp.obox(s, (.48, .05, .022), (x + .15, y, z + .016), T["bone"], pitch=pitch, roll=-.5)
        x += .62
        group += 1


def board_frame(z, y):
    """A point on the leaning board's face plane: z out of the face, y up the board from its foot."""
    return z * math.cos(BOARD_LEAN) - y * math.sin(BOARD_LEAN), y * math.cos(BOARD_LEAN) + z * math.sin(BOARD_LEAN)


def shift_board(s):
    lean = -BOARD_LEAN
    # Three chunky timber planks with weathered side end-caps and bolted iron side-clamps.
    rows = [(.34, 3.34, -.02), (.82, 3.12, .05), (1.30, 3.24, -.04)]
    for k, (h, length, dx) in enumerate(rows):
        dz, dy = board_frame(0.0, h)
        cp.obox(s, (length, .43, .18), (dx, dy, dz), cp.jitter_tone("timber", k + 3, 0.11), pitch=lean)
        for side in (-1, 1):
            cp.obox(s, (.30, .12, .10), (dx + side * (length / 2 - .05), dy + .09 * side, dz + .025),
                    cp.jitter_tone("timber_lt", k, .10), roll=.22 * side, pitch=lean)
        fz, fy = board_frame(.105, h)
        plank_marks(s, fy, dx - length / 2 + .35, dx + length / 2 - (.95 if k == 1 else .38), fz, k, lean)

    # Vertical hammered-copper keeper plaque on left with stamped cog-emblem & 6 hex bolts.
    pz, py = board_frame(.115, .82)
    cp.obox(s, (.76, 1.52, .048), (-.88, py, pz), T["copper"], pitch=lean)
    cp.obox(s, (.64, 1.38, .026), (-.88, py, pz + .024), T["petrol_dk"], pitch=lean)
    # Raised copper Keeper gear emblem stamped onto the plaque.
    gz, gy = board_frame(.155, .84)
    cp.obox(s, (.30, .30, .035), (-.88, gy, gz), T["copper_hi"], pitch=lean)
    cp.obox(s, (.30, .30, .032), (-.88, gy, gz + .004), T["copper_hi"], pitch=lean, roll=math.pi / 4)
    cp.obox(s, (.14, .14, .042), (-.88, gy, gz + .008), T["brass"], pitch=lean)
    for bx in (-1.16, -.60):
        for by in (.32, .82, 1.32):
            bz, byy = board_frame(.155, by)
            cp.obox(s, (.09, .09, .045), (bx, byy, bz), T["copper_dk"], pitch=lean)

    # Riveted copper header wayfinding plaque along the top plank edge.
    hz, hy = board_frame(.115, 1.54)
    cp.obox(s, (3.26, .16, .065), (0.0, hy, hz), T["copper_dk"], pitch=lean)
    for bx in (-1.42, -.72, 0.0, .72, 1.42):
        cp.obox(s, (.08, .08, .045), (bx, hy, hz + .035), T["brass"], pitch=lean)

    # Two pinned parchment shift-order notices held by brass tacks on the right side.
    for px, ph, roll_p in ((1.02, 1.18, .06), (1.14, .66, -.08)):
        nz, ny = board_frame(.118, ph)
        cp.obox(s, (.44, .34, .024), (px, ny, nz), T["parchment"], pitch=lean, roll=roll_p)
        cp.obox(s, (.28, .045, .016), (px, ny + .05, nz + .016), T["copper_dk"], pitch=lean, roll=roll_p)
        cp.obox(s, (.22, .035, .016), (px - .02, ny - .04, nz + .016), T["iron_hi"], pitch=lean, roll=roll_p)
        cp.obox(s, (.065, .065, .032), (px, ny + .13, nz + .018), T["brass"], pitch=lean)

    # Small pitched corrugated copper rain hood + two warm hooded bulbs along the crest.
    rz, ry = board_frame(.12, 1.66)
    cp.obox(s, (3.44, .07, .48), (0.0, ry, rz + .14), T["copper"], pitch=0.14)
    for k in range(9):
        cp.obox(s, (.07, .04, .48), (-1.52 + k * .38, ry + .04, rz + .14), T["copper_dk"], pitch=0.14)
    for lx in (-.95, .95):
        cp.lamp(s, lx, ry - .08, rz + .24, 0.068, "glass_warm")

    # Heavy iron-shod timber A-frame support stakes, stone footing blocks, and rear cross-brace.
    for x in (-1.18, 1.18):
        top_z, top_y = board_frame(-.14, 1.48)
        cp.obox(s, (.16, 1.62, .16), (x, .78, top_z - .18), cp.jitter_tone("timber", 7, .10), pitch=-.12)
        cp.chamfer_box(s, (.38, .18, .44), (x, .09, top_z - .26), T["stone_dk"], bevel=0.04)
        cp.obox(s, (.22, .16, .22), (x, 1.48, top_z - .12), T["iron_hi"], pitch=lean)
        # Rear angled kick-strut bracing the frame.
        pk.strut(s, (x, .14, top_z - .56), (x, 1.24, top_z - .14), 0.11, 0.11, T["timber_dk"])
        cp.chamfer_box(s, (.28, .12, .28), (x, .06, top_z - .58), T["iron"], bevel=0.03)
    cp.obox(s, (2.68, .14, .11), (0.0, .52, board_frame(-.14, .52)[0] - .12), cp.jitter_tone("timber", 9, .10))
    cp.obox(s, (2.68, .12, .10), (0.0, 1.18, board_frame(-.14, 1.18)[0] - .12), T["iron_hi"])


def shift_board_col(s):
    cp.obox(s, (3.6, 1.62, 1.0), (0.0, .79, -.37), "iron")


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(cp.MODELS))
    parser.add_argument("--count-only", action="store_true")
    parser.add_argument("--include-scarf", action="store_true", help="also export rescue_keeper_scarf.glb to world_one")
    args = parser.parse_args(argv)
    default = str(cp.MODELS)
    world = str(WORLD_ONE) if args.out_dir == default else args.out_dir
    cp.export("camp_shift_board", shift_board, "prop", args, col=shift_board_col)
    if args.include_scarf:
        args.out_dir = world
        cp.export("rescue_keeper_scarf", scarf, "prop", args)


if __name__ == "__main__":
    main()
