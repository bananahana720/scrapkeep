"""The sinkhole's small authored pieces (stage 4, the authored pass of 17 October 2026): the drop lips, the miners' breach
caps, the great room's floor and the haulage rail bed. Each id builds <id>.glb (the drawn mesh <id> and the collision mesh
<id>-col) plus the detail shells <id>_detail1.glb and <id>_detail2.glb.

Each replaces a greybox stand-in, so its -col is exactly the greybox's solid (park_recipes.gd place_greybox): a drop is
the falling wedge (_wedge, rise -1: full height at the near end, nothing at the far end), a bowl or grind line is a box,
both sitting on y 0 and centred on the footprint (registry origin "centre"). The rows use the seat fit, so a 4 m piece
stretches to a 3 m row along +Z; the width is authored per id because the fit never scales across.

  skylight_lip    W 18 L 4 wedge  skylight_1..3: the roof's broken edge, glassy along the lip where the ball leaves it
  tube_mouth_lip  W 16 L 4 wedge  tube_mouth: the lava tube's mouth, crust bulging at the lip
  breach_lip      W 8 L 3 wedge   crater_breach: the crater wall breached into the channel, scoria rubble at the sides
  miners_cap      W 18 L 4 wedge  upper_tube_cap, great_room_cap: the miners' steel cap plate over a breach, slammed open
  great_room_deck W 44 L 8 box    great_room_floor: the bank's floor, basalt flags with a polish ring
  haulage_bed     W 16 L 4 box    haulage_rails: the miners' rail bed, sleepers and two copper-capped rails

Run (memory-capped with prlimit, 12 GiB of address space):
  prlimit <address-space cap> -- blender --background --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/park/sinkhole_slabs.py -- [--out DIR] [--only ID[,ID]] [--count-only]
"""
import argparse
import json
import math
from pathlib import Path
import sys

from mathutils import Euler, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
import common
import tunnels
from tunnels import C, Soup, hash01, make_object, tint

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models/park"

LANDFORM = {"tris": 6000, "draws": 2}
DETAIL = {"tris": 1500, "draws": 1}

SLATE = "4b5663"
COL = dict(C)
COL.update({
    "basalt": common.mix("charcoal", SLATE, .24),
    "basalt_dark": common.mix("charcoal", SLATE, .10),
    "scoria": common.mix("charcoal", "oxide", .26),
    "polish": common.mix(SLATE, "bone", .38),
    "steel": common.mix("charcoal", SLATE, .38),
    "steel_dark": common.mix("charcoal", SLATE, .18),
    "steel_hi": common.mix(SLATE, "bone", .42),
    "iron_rust": common.mix("oxide", "charcoal", .45),
    "stencil": common.mix("bone", "sandstone", .18),
})


def chisel_block(soup, center, size, side_col, top_col, yaw=0.0, roll=0.0, taper=0.76):
    """A closed chiseled hexagonal volcanic basalt slab with a lighter beveled top face."""
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    rot = Euler((0.0, math.radians(yaw), math.radians(roll)), "YXZ").to_matrix()
    ring_xy = [(-hx, -hz * 0.55), (-hx * 0.55, -hz), (hx * 0.55, -hz), (hx, -hz * 0.55),
               (hx, hz * 0.55), (hx * 0.55, hz), (-hx * 0.55, hz), (-hx, hz * 0.55)]
    bot = [soup.add_vert(Vector(center) + rot @ Vector((x, -hy, z))) for x, z in ring_xy]
    top = [soup.add_vert(Vector(center) + rot @ Vector((x * taper, hy, z * taper))) for x, z in ring_xy]
    n = len(ring_xy)
    for k in range(n):
        k1 = (k + 1) % n
        soup.outward((bot[k], bot[k1], top[k1], top[k]), center, side_col)
    soup.outward(tuple(top), center, top_col)
    soup.outward(tuple(reversed(bot)), center, COL["basalt_dark"])


def shoring_rib(soup, x, y, z, side, h, steel_col, timber_col):
    """An industrial iron-and-timber retaining buttress bracing a slab flank."""
    soup.box(Vector((x, y + h * 0.5, z)), (0.36, h, 0.36), timber_col)
    soup.box(Vector((x + side * 0.24, y + h * 0.45, z)), (0.20, h * 0.96, 0.24), timber_col, roll=-side * 22.0)
    soup.box(Vector((x - side * 0.16, y + h * 0.5, z)), (0.14, h * 0.92, 0.85), steel_col)
    for by in (y + h * 0.25, y + h * 0.78):
        soup.box(Vector((x, by, z)), (0.44, 0.12, 0.44), COL["steel_dark"])

RECIPES = {
    "skylight_lip": {"shape": "wedge", "length": 4.0, "height": 0.5, "width": 18.0, "look": "lip"},
    "tube_mouth_lip": {"shape": "wedge", "length": 4.0, "height": 0.5, "width": 16.0, "look": "mouth"},
    "breach_lip": {"shape": "wedge", "length": 3.0, "height": 0.5, "width": 8.0, "look": "breach"},
    "miners_cap": {"shape": "wedge", "length": 4.0, "height": 0.5, "width": 18.0, "look": "cap"},
    "great_room_deck": {"shape": "box", "length": 8.0, "height": 0.5, "width": 44.0, "look": "deck"},
    "haulage_bed": {"shape": "box", "length": 4.0, "height": 0.5, "width": 16.0, "look": "rails"},
}


def wedge_points(spec):
    """park_recipes.gd _wedge for a drop: base at y 0, the top edge at the near end (z -L/2)."""
    hw, hl, h = spec["width"] / 2, spec["length"] / 2, spec["height"]
    return [Vector((-hw, 0, -hl)), Vector((hw, 0, -hl)), Vector((hw, 0, hl)), Vector((-hw, 0, hl)),
            Vector((-hw, h, -hl)), Vector((hw, h, -hl))]


def top_y(spec, z):
    """The solid's top at z: the wedge falls from full height at -L/2 to 0 at +L/2; a box is flat."""
    if spec["shape"] == "box":
        return spec["height"]
    return spec["height"] * (0.5 - z / spec["length"])


def solid(soup, spec, color_fn):
    """The greybox solid itself, faces coloured by color_fn(lane, row) in cells about 1 m across."""
    hw, hl = spec["width"] / 2, spec["length"] / 2
    nx = max(2, int(round(spec["width"])))
    nz = max(2, int(round(spec["length"])))
    xs = [-hw + spec["width"] * k / nx for k in range(nx + 1)]
    zs = [-hl + spec["length"] * k / nz for k in range(nz + 1)]
    rings = [[Vector((x, top_y(spec, z), z)) for x in xs] for z in zs]
    soup.strip(rings, lambda r, i: color_fn(i, r), "out", lambda r: Vector((0, -50, 0)), closed=False)
    inside = Vector((0, spec["height"] * 0.3, -hl * 0.3))
    if spec["shape"] == "wedge":
        p = [soup.add_vert(v) for v in wedge_points(spec)]
        soup.outward((p[0], p[1], p[5], p[4]), inside, COL["basalt_dark"])
        soup.outward((p[0], p[4], p[3]), inside, COL["basalt_dark"])
        soup.outward((p[1], p[2], p[5]), inside, COL["basalt_dark"])
    else:
        h = spec["height"]
        for z in (-hl, hl):
            q = [soup.add_vert(Vector((x, y, z))) for x, y in ((-hw, 0), (hw, 0), (hw, h), (-hw, h))]
            soup.outward(tuple(q), inside, COL["basalt_dark"])
        for x in (-hw, hw):
            q = [soup.add_vert(Vector((x, y, z))) for y, z in ((0, -hl), (0, hl), (h, hl), (h, -hl))]
            soup.outward(tuple(q), inside, COL["basalt_dark"])


def palette(look, spec):
    if look == "lip":
        return lambda i, r: tint(COL["polish"] if r == 0 else COL["basalt"], .06, i * 7 + r)
    if look == "mouth":
        return lambda i, r: tint(COL["scoria"] if hash01(i, r, 3) > .5 else COL["basalt"], .08, i + r * 13)
    if look == "breach":
        return lambda i, r: tint(COL["scoria"], .12, i * 3 + r)
    if look == "cap":
        return lambda i, r: COL["stencil"] if (i % 6 in (2, 3) and r == 1) else tint(COL["steel"] if (i // 3) % 2 else COL["steel_dark"], .04, i)
    if look == "deck":
        centre = spec["width"] / 2
        return lambda i, r: tint(COL["polish"] if abs(i - centre) < 4 else COL["basalt"], .07, i * 5 + r)
    return lambda i, r: tint(COL["dust"], .06, i + r)


def base_mesh(spec):
    soup = Soup()
    solid(soup, spec, palette(spec["look"], spec))
    hw, hl = spec["width"] / 2, spec["length"] / 2
    if spec["look"] == "rails":
        for k in range(int(spec["length"] / 0.8)):
            z = -hl + 0.4 + k * 0.8
            soup.box(Vector((0, spec["height"] - .04, z)), (spec["width"] - 1.0, .12, .32), tint(COL["timber"], .08, k))
            # Bolted iron tie-plates pinning each rail to the heavy timber sleeper
            for rx in (-0.75, 0.75):
                soup.box(Vector((rx, spec["height"] + .01, z)), (.34, .05, .36), COL["steel_dark"])
        for x in (-0.75, 0.75):
            soup.box(Vector((x, spec["height"] + .02, 0)), (.14, .11, spec["length"]), COL["copper"])
    elif spec["look"] == "cap":
        # Heavy bolted iron cheek flanges framing both edges of the miners' breach cap
        for side in (-1, 1):
            soup.box(Vector((side * (hw + 0.14), spec["height"] * 0.45, 0)), (0.28, spec["height"] * 0.90, spec["length"]), COL["steel_dark"])
            soup.box(Vector((side * (hw + 0.18), spec["height"] * 0.85, -hl + 0.55)), (0.34, 0.16, 0.90), COL["iron_rust"])
    elif spec["look"] == "deck":
        # Low bolted foundry-iron gutter curbs along the great room deck's outer flanks
        for side in (-1, 1):
            soup.box(Vector((side * (hw + 0.22), spec["height"] * 0.42, 0)), (0.44, spec["height"] * 0.84, spec["length"]), COL["steel_dark"])
    return soup


def col_mesh(spec):
    soup = Soup()
    solid(soup, spec, lambda i, r: COL["sand"])
    return soup


def shell1(spec):
    """Chiseled volcanic basalt blocks and bolted industrial retaining ribs beside the piece, never on its top."""
    soup = Soup()
    hw, hl = spec["width"] / 2, spec["length"] / 2
    for k in range(6):
        side = -1 if k % 2 else 1
        z = -hl + spec["length"] * (k + .5) / 6
        sz = .52 + hash01(k, 7, 51) * .78
        if spec["look"] == "cap" and k % 2 == 0:
            shoring_rib(soup, side * (hw + 0.46), 0.0, z, side, 0.95, COL["steel"], COL["timber"])
        elif spec["look"] in ("lip", "mouth", "breach") and k in (1, 4):
            shoring_rib(soup, side * (hw + 0.52), 0.0, z, side, 1.05, COL["steel_dark"], COL["timber"])
        else:
            side_c = COL["steel_dark"] if spec["look"] == "cap" else tint(COL["basalt"], .12, k)
            top_c = COL["steel_hi"] if spec["look"] == "cap" else tint(COL["polish"], .08, k + 17)
            chisel_block(soup, Vector((side * (hw + .42 + sz * .5), sz * .42, z)), (sz, sz * .85, sz * 1.15),
                         side_c, top_c, yaw=hash01(k, 8, 52) * 55, roll=side * (hash01(k, 9, 53) - .3) * 14)
    return soup


def shell2(spec):
    """Up close: bolted iron seam clamps & copper rivets along a cap's lip, faceted obsidian rim shards, rail spikes."""
    soup = Soup()
    hw, hl = spec["width"] / 2, spec["length"] / 2
    if spec["look"] in ("cap", "lip", "mouth"):
        n = int(spec["width"] / 1.25)
        for k in range(n):
            x = -hw + 0.62 + k * 1.25
            c = COL["copper"] if spec["look"] == "cap" else COL["polish"]
            soup.box(Vector((x, spec["height"] + .03, -hl + .24)), (.14, .06, .14), c)
            if spec["look"] == "cap" and k % 2 == 0:
                soup.box(Vector((x, spec["height"] + .015, -hl + .55)), (.36, .03, .42), COL["steel_hi"])
    elif spec["look"] == "rails":
        for k in range(int(spec["length"] / 0.8)):
            z = -hl + 0.4 + k * 0.8
            for rx in (-0.90, -0.60, 0.60, 0.90):
                soup.box(Vector((rx, spec["height"] + .05, z)), (.07, .06, .07), COL["iron_rust"])
    else:
        for side in (-1, 1):
            for k in range(4):
                z = -hl + spec["length"] * (k + 0.5) / 4
                soup.box(Vector((side * (hw + .58), .18, z)), (.28, .22, .34), tint(COL["basalt"], .12, k + side * 3), yaw=k * 28)
    return soup


def build_glb(rid, out_dir, count_only):
    spec = dict(RECIPES[rid])
    render, col, shells = base_mesh(spec), col_mesh(spec), [shell1(spec), shell2(spec)]
    counts = {"render": len(render.tris()), "col": len(col.tris()), "shell1": len(shells[0].tris()), "shell2": len(shells[1].tris())}
    if count_only:
        print("SINKHOLE_SLABS_COUNT", rid, json.dumps(counts, sort_keys=True))
        return counts
    rows = {}
    common.reset()
    root = common.empty(rid + "_root")
    make_object(rid, render, root, True)
    make_object(rid + "-col", col, root, False)
    path = Path(out_dir) / (rid + ".glb")
    common.export(root, str(path))
    rows[rid] = tunnels.check_glb(path, rid, counts, LANDFORM, 2, [rid, rid + "-col"], None, None)
    for k, shell in enumerate(shells, 1):
        name = "%s_detail%d" % (rid, k)
        common.reset()
        sroot = common.empty(name + "_root")
        make_object(name, shell, sroot, True)
        spath = Path(out_dir) / (name + ".glb")
        common.export(sroot, str(spath))
        rows[name] = tunnels.check_glb(spath, rid, counts, DETAIL, 1, [name], None, None)
    return rows


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    parser.add_argument("--only", default="")
    parser.add_argument("--count-only", action="store_true")
    args = parser.parse_args(argv)
    ids = [i for i in args.only.split(",") if i] or list(RECIPES)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    for rid in ids:
        build_glb(rid, args.out, args.count_only)


if __name__ == "__main__":
    main()
