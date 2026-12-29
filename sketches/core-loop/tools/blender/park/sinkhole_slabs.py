"""The sinkhole's small authored pieces (stage 4, the authored pass of 17 October 2026): the drop lips, the miners' breach
caps, the great room's floor and the haulage rail bed. Each id builds <id>.glb (the drawn mesh <id> and the collision mesh
<id>-col) plus the detail shells <id>_detail1.glb and <id>_detail2.glb.

Each replaces a greybox stand-in, so its -col is the greybox's solid (park_recipes.gd place_greybox): a drop is
the falling wedge (_wedge, rise -1: full height at the near end, nothing at the far end), a bowl or grind line is a box,
both sitting on y 0 and centred on the footprint (registry origin "centre"). The rows use the seat fit, so a 4 m piece
stretches to a 3 m row along +Z; the width is authored per id because the fit never scales across.

Two of them lie in the open where a ball comes from every side, so they are swells and not steps: low, the same flat slope
all round, and running on under the ground, because the ground beside them is not level. A step takes a rolling ball's
speed. Their -col is the drawn surface, and the seat fit reads the length from their sockets.

  skylight_lip    W 18 L 4 swell  skylight_1..3: the roof's broken edge, glassy along the lip where the ball leaves it
  tube_mouth_lip  W 16 L 4 wedge  tube_mouth: the lava tube's mouth, crust bulging at the lip
  breach_lip      W 8 L 3 wedge   crater_breach: the crater wall breached into the channel, scoria rubble at the sides
  miners_cap      W 18 L 4 wedge  upper_tube_cap, great_room_cap: the miners' steel cap plate over a breach, slammed open
  great_room_deck W 44 L 8 box    great_room_floor: the bank's floor, basalt flags with a polish ring
  haulage_bed     W 16 L 4 swell  haulage_rails, bore_rails: the miners' rail bed, sleepers and two copper-capped rails
  haulage_run     W 48 L 4 swell  wasteway_rails: one long bed without a joint, flush at 0.1 m, its two copper rails along the way it is ridden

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

LANDFORM = {"tris": 6000}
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
    "ballast": common.mix("charcoal", "sandstone", .52),
    "ballast_dark": common.mix("charcoal", "sandstone", .34),
    "ballast_light": common.mix("charcoal", "bone", .58),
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
    "skylight_lip": {"shape": "swell", "length": 4.0, "height": 0.25, "slope": 0.07, "flat": 0.0, "deep": -0.25, "width": 18.0, "look": "lip"},
    "tube_mouth_lip": {"shape": "wedge", "length": 4.0, "height": 0.5, "width": 16.0, "look": "mouth"},
    "breach_lip": {"shape": "wedge", "length": 3.0, "height": 0.5, "width": 8.0, "look": "breach"},
    "miners_cap": {"shape": "wedge", "length": 4.0, "height": 0.5, "width": 18.0, "look": "cap"},
    "great_room_deck": {"shape": "box", "length": 8.0, "height": 0.5, "width": 44.0, "look": "deck"},
    "haulage_bed": {"shape": "swell", "length": 4.0, "height": 0.3, "slope": 0.0875, "flat": 0.5, "width": 16.0, "look": "rails"},
    "haulage_run": {"shape": "swell", "length": 4.0, "height": 0.1, "slope": 0.05, "flat": 0.5, "width": 48.0, "look": "ballast"},
}


# A swell falls away from its crest: rounded over CREST_M, then at its own slope until it is SWELL_DEEP under the seat, then
# steeper down to SWELL_FOOT, for the places where the ground drops away beside it. The park lays a piece on falling ground
# itself, so one that lies where the ground falls ends sooner ("deep").
CREST_M = 1.0
# What wears the ground of the park it lies in: the game gives this slot the ground's own paint. Its colour here is the pale
# dust that shows where nobody does.
GROUND_SLOT = "park_ground"
GROUND = "8f8a80"
SWELL_DEEP = -0.6
SWELL_FOOT = -3.0
SWELL_TURN = 4


def swell_y(spec, d):
    """The swell's height d metres outside its crest."""
    if d <= CREST_M:
        return spec["height"] - spec["slope"] * d * d / (2 * CREST_M)
    y = spec["height"] - spec["slope"] * (d - CREST_M / 2)
    under = spec.get("deep", SWELL_DEEP)
    if y >= under:
        return y
    return max(under - (under - y) / spec["slope"], SWELL_FOOT)


def swell_rings(spec):
    """Outlines from the crest outward: the crest's rectangle grown by d, with round corners."""
    seat = CREST_M / 2 + spec["height"] / spec["slope"]
    cx, cz = spec["width"] / 2 - seat, spec["flat"]
    under = spec.get("deep", SWELL_DEEP)
    deep = CREST_M / 2 + (spec["height"] - under) / spec["slope"]
    grown = [0.0, .25, .5, .75, CREST_M, 1.75, (1.75 + seat) / 2, seat, seat + 1.3, seat + 2.6, deep, deep + under - SWELL_FOOT]
    rings = []
    for d in grown:
        ring = []
        for q, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
            for k in range(SWELL_TURN + 1):
                a = math.pi / 2 * (q + k / SWELL_TURN)
                ring.append(Vector((sx * cx + math.cos(a) * d, swell_y(spec, d), sz * cz + math.sin(a) * d)))
            # The long sides are cut into lanes, for the colours.
            if q % 2 == 0:
                a, z = ring[-1].copy(), ring[-1].z
                lanes = int(spec["width"])
                ring += [Vector((sx * cx * (1 - 2 * k / lanes), a.y, z)) for k in range(1, lanes)]
        rings.append(ring)
    return rings


def swell(soup, spec, color_fn):
    rings = swell_rings(spec)
    soup.strip(rings, lambda r, i: color_fn(i, r), "out", lambda r: Vector((0, -50, 0)))
    if spec["flat"] > 0:
        top = [soup.add_vert(p) for p in rings[0]]
        for k in range(1, len(top) - 1):
            a, b, c = (Vector(soup.verts[j]) for j in (top[0], top[k], top[k + 1]))
            if (b - a).cross(c - a).length > 1e-6:
                soup.outward((top[0], top[k], top[k + 1]), Vector((0, -50, 0)), color_fn(k, 0))


def on_swell(spec, x, z):
    """Where a thing lies at x, z on the swell, and how far it leans along z in degrees."""
    cx = spec["width"] / 2 - CREST_M / 2 - spec["height"] / spec["slope"]
    out = lambda at: math.hypot(max(abs(x) - cx, 0), max(abs(at) - spec["flat"], 0))
    lean = (swell_y(spec, out(z + .05)) - swell_y(spec, out(z - .05))) / .1
    return Vector((x, swell_y(spec, out(z)), z)), -math.degrees(math.atan(lean))


def along_swell(spec, s):
    """Where a thing lies s metres along the swell's long middle line, and how far it leans that way in degrees."""
    at, lean = on_swell({**spec, "flat": spec["width"] / 2 - CREST_M / 2 - spec["height"] / spec["slope"]}, 0, s)
    return Vector((at.z, at.y, 0)), lean


TIE_M = 1.4
GAUGE_M = 1.5


def ties(spec):
    n = int((spec["width"] - 2) / TIE_M)
    return [(k - (n - 1) / 2) * TIE_M for k in range(n)]


def track(soup, spec):
    """Ties across and two copper rails along the whole swell, down into the ground at both ends."""
    for k, s in enumerate(ties(spec)):
        at, lean = along_swell(spec, s)
        soup.box(at - Vector((0, .04, 0)), (3.0, .12, .34), tint(COL["timber"], .08, k), yaw=90, tilt=lean)
        for side in (-1, 1):
            soup.box(at + Vector((0, .01, side * GAUGE_M / 2)), (.34, .05, .36), COL["steel_dark"], yaw=90, tilt=lean)
    level = spec["width"] / 2 - CREST_M - spec["height"] / spec["slope"]
    # The rails of the long bed go down into the stones before the bed ends.
    cuts, sunk = [-level - 1.2, -level, level, level + 1.2], [.34, 0, 0, .34]
    for (a, down_a), (b, down_b) in zip(zip(cuts, sunk), list(zip(cuts, sunk))[1:]):
        (p, _), (q, _) = along_swell(spec, a), along_swell(spec, b)
        p, q = p - Vector((0, down_a, 0)), q - Vector((0, down_b, 0))
        lean = -math.degrees(math.atan2(q.y - p.y, b - a))
        for side in (-1, 1):
            soup.box((p + q) / 2 + Vector((0, .02, side * GAUGE_M / 2)), (.14, .11, b - a + .02), COL["copper"], yaw=90, tilt=lean)


def ballast(soup, spec):
    """Broken stones between the ties and down both sides, no higher than the rails."""
    long = spec["width"] / 2 - 1.2
    for k in range(85):
        x, z = (hash01(k, 1, 61) * 2 - 1) * long, (hash01(k, 2, 61) * 2 - 1) * 2.1
        at, lean = on_swell(spec, x, z)
        size = .1 + hash01(k, 3, 61) * .13
        col = COL[("ballast", "ballast_dark", "ballast_light")[int(hash01(k, 4, 61) * 3)]]
        soup.box(at, (size * 1.3, .1, size), tint(col, .12, k), yaw=hash01(k, 5, 61) * 90, tilt=lean + 40 * hash01(k, 6, 61) - 20)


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
    if spec["shape"] == "swell":
        return swell(soup, spec, color_fn)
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
        # The roof's tiles along the crest, broken off unevenly. Below them it is the ground that runs up to the edge.
        whole = {0: 1.0, 1: 1.0, 2: 1.0, 3: .72, 4: .38}
        return lambda i, r: tint(COL["polish"], .06, i * 7 + r) if hash01(i, r, 31) < whole.get(r, 0) else GROUND
    if look == "mouth":
        return lambda i, r: tint(COL["scoria"] if hash01(i, r, 3) > .5 else COL["basalt"], .08, i + r * 13)
    if look == "breach":
        return lambda i, r: tint(COL["scoria"], .12, i * 3 + r)
    if look == "cap":
        return lambda i, r: COL["stencil"] if (i % 6 in (2, 3) and r == 1) else tint(COL["steel"] if (i // 3) % 2 else COL["steel_dark"], .04, i)
    if look == "deck":
        centre = spec["width"] / 2
        return lambda i, r: tint(COL["polish"] if abs(i - centre) < 4 else COL["basalt"], .07, i * 5 + r)
    if look == "ballast":
        # Grey-brown stones on top, sand blown over them towards the edge.
        blown = lambda r: min(max((r - 3) / 4, 0), 1)
        return lambda i, r: tint(common.mix("charcoal", "sandstone", .5 + .08 * hash01(i, r, 71) + .42 * blown(r)), .05 * (1 - blown(r)), i * 5 + r)
    return lambda i, r: tint(COL["dust"], .06, i + r)


def base_mesh(spec):
    soup = Soup()
    solid(soup, spec, palette(spec["look"], spec))
    hw, hl = spec["width"] / 2, spec["length"] / 2
    if spec["look"] == "ballast":
        track(soup, spec)
    elif spec["look"] == "rails":
        # The ties and rails lie on the swell and run down with it into the ground.
        reach = CREST_M / 2 + spec["height"] / spec["slope"] + spec["flat"]
        for k in range(int(spec["length"] / 0.8)):
            z = -hl + 0.4 + k * 0.8
            at, lean = on_swell(spec, 0, z)
            soup.box(at - Vector((0, .04, 0)), (spec["width"] - 5.0, .12, .32), tint(COL["timber"], .08, k), tilt=lean)
            # Bolted iron tie-plates pinning each rail to the heavy timber sleeper
            for rx in (-0.75, 0.75):
                soup.box(at + Vector((rx, .01, 0)), (.34, .05, .36), COL["steel_dark"], tilt=lean)
        steps = 12
        for k in range(steps):
            z = -reach + 2 * reach * (k + .5) / steps
            at, lean = on_swell(spec, 0, z)
            for x in (-0.75, 0.75):
                soup.box(at + Vector((x, .02, 0)), (.14, .11, 2 * reach / steps + .02), COL["copper"], tilt=lean)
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


def stones_beside(spec):
    """The stones on the bed, and single ones that rolled off the bed, sunk in the sand along its foot."""
    soup = Soup()
    ballast(soup, spec)
    for k in range(38):
        side = -1 if k % 2 else 1
        at, lean = on_swell(spec, (hash01(k, 1, 81) * 2 - 1) * (spec["width"] / 2 - 1), side * (1.8 + hash01(k, 2, 81) * 1.2))
        size = .1 + hash01(k, 3, 81) * .12
        soup.box(at, (size * 1.2, .08, size), tint(COL["ballast"], .15, k), yaw=hash01(k, 4, 81) * 90, tilt=lean + 40 * hash01(k, 5, 81) - 20)
    return soup


def shell1(spec):
    """Chiseled volcanic basalt blocks and bolted industrial retaining ribs beside the piece, never on its top."""
    soup = Soup()
    hw, hl = spec["width"] / 2, spec["length"] / 2
    if spec["shape"] == "swell" and spec["look"] == "ballast":
        return stones_beside(spec)
    if spec["shape"] == "swell":
        # Broken slabs lying in the slope, no higher than a ball rolls over without a jolt.
        for k in range(10):
            side = -1 if k % 2 else 1
            at, lean = on_swell(spec, (k + .5) / 10 * (spec["width"] - 5) - hw + 2.5, side * (1.2 + hash01(k, 7, 51) * .7))
            size = .5 + hash01(k, 8, 51) * .6
            soup.box(at - Vector((0, .02, 0)), (size * 1.3, .12, size), tint(COL["polish"] if spec["look"] == "lip" else COL["basalt_dark"], .12, k),
                     yaw=(hash01(k, 8, 52) - .5) * 30, tilt=lean)
        return soup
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
    if spec["look"] == "lip":
        for k in range(int((spec["width"] - 5) / 1.25)):
            at, _ = on_swell(spec, -hw + 3.1 + k * 1.25, 0)
            soup.box(at + Vector((0, .005, 0)), (.16, .05, .3), COL["polish"], yaw=k * 28)
    elif spec["look"] in ("cap", "mouth"):
        n = int(spec["width"] / 1.25)
        for k in range(n):
            x = -hw + 0.62 + k * 1.25
            c = COL["copper"] if spec["look"] == "cap" else COL["polish"]
            soup.box(Vector((x, spec["height"] + .03, -hl + .24)), (.14, .06, .14), c)
            if spec["look"] == "cap" and k % 2 == 0:
                soup.box(Vector((x, spec["height"] + .015, -hl + .55)), (.36, .03, .42), COL["steel_hi"])
    elif spec["look"] == "ballast":
        for s in ties(spec):
            at, lean = along_swell(spec, s)
            for side in (-1, 1):
                soup.box(at + Vector((0, .05, side * (GAUGE_M / 2 + .15))), (.07, .06, .07), COL["iron_rust"], yaw=90, tilt=lean)
    elif spec["look"] == "rails":
        for k in range(int(spec["length"] / 0.8)):
            z = -hl + 0.4 + k * 0.8
            at, lean = on_swell(spec, 0, z)
            for rx in (-0.90, -0.60, 0.60, 0.90):
                soup.box(at + Vector((rx, .05, 0)), (.07, .06, .07), COL["iron_rust"], tilt=lean)
        if spec["look"] == "lip":
            # Crumbs of the tiles, thinning out over the ground.
            for k in range(26):
                out = 1.6 + 3.2 * hash01(k, 3, 57) ** 1.6
                at, lean = on_swell(spec, (hash01(k, 1, 57) - .5) * (spec["width"] - 2), (-1 if k % 2 else 1) * out)
                size = .16 + .3 * hash01(k, 5, 57)
                soup.box(at, (size * 1.4, .09, size), tint(COL["polish"], .16, k), yaw=hash01(k, 6, 57) * 90, tilt=lean)
    else:
        for side in (-1, 1):
            for k in range(4):
                z = -hl + spec["length"] * (k + 0.5) / 4
                soup.box(Vector((side * (hw + .58), .18, z)), (.28, .22, .34), tint(COL["basalt"], .12, k + side * 3), yaw=k * 28)
    return soup


def wear_ground(shown, soup):
    ground = [color == GROUND for _, color, _ in soup.tris()]
    if not any(ground):
        return False
    common.SLOTS[GROUND_SLOT] = {"vc": True, "rough": 0.92, "metal": 0.0}
    shown.data.materials.append(common.material(GROUND_SLOT))
    for poly, is_ground in zip(shown.data.polygons, ground):
        poly.material_index = int(is_ground)
    return True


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
    shown, _ = make_object(rid, render, root, True)
    slots = ["enamel"] + ([GROUND_SLOT] if wear_ground(shown, render) else [])
    make_object(rid + "-col", col, root, False)
    names = [rid, rid + "-col"]
    if spec["shape"] == "swell":
        for name, z in (("socket_entry", -spec["length"] / 2), ("socket_exit", spec["length"] / 2)):
            common.empty(name, tunnels.bpy_xyz((0, 0, z)), root)
            names.append(name)
    path = Path(out_dir) / (rid + ".glb")
    common.export(root, str(path))
    rows[rid] = tunnels.check_glb(path, rid, counts, LANDFORM, len(slots) + 1, names, None, None, slots)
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
