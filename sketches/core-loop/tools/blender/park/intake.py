"""The Dam's intake gate, the first thing a run rolls under: two concrete piers, a riveted lifting gate hung above
the opening, the crane beam that carries it, its hoist ropes and one lamp.

The hoist block under the gate is the grapple eye. Its rim, bore and hub keep the place harpoon.gd CABLE_EYES reads
(centre y 19.33, radius 1.89, faces at z 2.52, hub 2.98), and the hull carries the same barrel.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/intake.py
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
for place in (HERE, os.path.join(HERE, ".."), os.path.join(HERE, "..", "world_one")):
    sys.path.insert(0, place)
import _canal_common as c  # noqa: E402
from _canal_common import V, kit, mix, noise, shade  # noqa: E402
import common  # noqa: E402

NAME = "intake_headworks"
common.SLOTS["lamp"] = {"color": "ffb052", "emit": 5.0, "rough": 0.3}
common.SLOTS["col"] = {"color": "ffffff", "rough": 1.0}
CAST, IRON = "dam_concrete", "sluice_iron"

PIER_X = 15.0
PIER_TOP = 26.9
# The land beside the deck falls away, so the piers go down to it.
FOOT = -8.0
EYE_Y = 19.33
GATE = (21.15, 25.6)
BEAM = (31.2, 33.5)
SAFETY = "e8b84a"
ROPE = "57524d"
STREAK = "a08066"
PAINTED = "b9aea0"
STAIN = "a79c8b"


def pier_ring(x, y, w, d, nose):
    """A pier in plan: square to the opening, its two ends cut to a blunt nose for the water."""
    u, v = w / 2.0, d / 2.0
    return [V(x - u, y, -v + nose), V(x - u + nose, y, -v), V(x + u - nose, y, -v), V(x + u, y, -v + nose),
            V(x + u, y, v - nose), V(x + u - nose, y, v), V(x - u + nose, y, v), V(x - u, y, v - nose)]


def wet(y, colour):
    """What water left on concrete: dark where it stood, a pale silt line at its top."""
    if y < 4.8:
        return mix(colour, c.CONCRETE_WET if y < 2.2 else c.CONCRETE_SILT, 0.75 if y < 1.0 else 0.55)
    return mix(colour, c.CONCRETE_SILT, max(0.0, 0.5 - 0.09 * (y - 4.8)))


def pier(b, side):
    x = side * PIER_X
    # Lifts a man could pour, each a hair in from the one below, so the joints cast a line.
    levels = [(FOOT, 9.0, 10.0), (0.6, 9.0, 10.0), (1.9, 9.0, 10.0), (3.0, 9.0, 10.0), (4.7, 7.6, 8.8), (5.0, 6.72, 7.9)]
    levels += [(5.0 + 2.55 * k, 6.72 - 0.03 * k, 7.9 - 0.03 * k) for k in range(1, 8)]
    rings = []
    for y, w, d in levels:
        rings.append(pier_ring(x, y, w, d, 0.8 if y > 4.9 else 1.2))

    def paint(seg, k):
        if seg < 0:
            return c.CONCRETE_DARK
        y = levels[min(seg, len(levels) - 1)][0]
        return wet(y + 0.5, shade(c.CONCRETE, 0.93 + 0.13 * noise("pier", side, seg, k)))
    c.loft(b, CAST, rings, paint)
    for k in range(1, 8):
        y = 5.0 + 2.55 * k
        w, d = 6.72 - 0.03 * k + 0.05, 7.9 - 0.03 * k + 0.05
        c.loft(b, CAST, [pier_ring(x, y - 0.05, w, d, 0.8), pier_ring(x, y + 0.05, w, d, 0.8)], c.CONCRETE_DARK)
    # The corbelled head that carries the crane's legs.
    for step, (y0, y1) in enumerate(((22.8, 23.5), (23.5, 24.3), (24.3, PIER_TOP))):
        w, d = 6.98 + 0.36 * step, 8.18 + 0.36 * step
        c.loft(b, CAST, [pier_ring(x, y0, w, d, 0.8), pier_ring(x, y1 - 0.1, w, d, 0.8), pier_ring(x, y1, w - 0.2, d - 0.2, 0.8)],
               lambda seg, k: c.CONCRETE_EDGE if seg == 1 else shade(c.CONCRETE, 0.95 + 0.08 * noise("head", side, step, seg, k)))
    # The gate's guides: two rails either side of the dark slot they stand in.
    inner = x - side * 3.4
    c.slab(b, IRON, (min(inner, inner - side * 0.06), 3.2, -0.62), (max(inner, inner - side * 0.06), 22.8, 0.62), "3a3431", chamfer=0.0)
    for z in (-0.85, 0.85):
        c.slab(b, IRON, (min(inner, inner - side * 0.26), 3.2, z - 0.16), (max(inner, inner - side * 0.26), 23.0, z + 0.16), c.IRON,
               chamfer=0.05, edge=c.IRON_EDGE)


def pier_face(y):
    """How far the pier's upstream and downstream faces stand from its middle at a height."""
    return 3.95 - 0.015 * (y - 5.0) / 2.55


def pier_marks(b, side):
    """Rust below each plate let into the concrete, damp from the top edge, and the ladder."""
    x = side * PIER_X
    for face in (-1, 1):
        n = (0, 0, face)
        for k, px in enumerate((-1.3, 1.35)):
            for y in (8.9, 16.55):
                z = face * pier_face(y)
                c.slab(b, IRON, (x + px - 0.42, y - 0.42, min(z, z + face * 0.09)), (x + px + 0.42, y + 0.42, max(z, z + face * 0.09)), mix(c.IRON, c.RUST, 0.4),
                       chamfer=0.03, edge=c.IRON_EDGE)
                run = 2.6 + 3.4 * noise("run", side, face, k, y)
                for s in (-0.34, -0.2, -0.05, 0.12, 0.24, 0.36):
                    long = run * (0.5 + 0.5 * noise("streak", side, face, k, y, s))
                    b.drip(CAST, [((x + px + s, y - 0.4, z + face * 0.03), 0.075), ((x + px + s, y - 0.4 - long * 0.6, z + face * 0.03), 0.05),
                                  ((x + px + s, y - 0.4 - long, z + face * 0.03), 0.0)], n, STREAK)
        z = face * pier_face(12.0)
        for k in range(7):
            px = -2.0 + 4.0 * noise("damp", side, face, k)
            long = 2.5 + 6.0 * noise("damp long", side, face, k)
            b.drip(CAST, [((x + px, 22.6, z + face * 0.012), 0.24), ((x + px, 22.6 - long * 0.5, z + face * 0.012), 0.17),
                          ((x + px, 22.6 - long, z + face * 0.012), 0.0)], n, STAIN)
    # Rungs up the upstream face, on the outer edge.
    lx = x + side * 1.95
    for hand in (-0.28, 0.28):
        b.tube(IRON, [V(lx + hand, 5.4, -4.12), V(lx + hand, 24.0, -4.12)], 0.05, 6, c.IRON)
    for k in range(36):
        b.tube(IRON, [V(lx - 0.28, 5.7 + 0.5 * k, -4.12), V(lx + 0.28, 5.7 + 0.5 * k, -4.12)], 0.035, 5, c.RUST)


def gate_leaf(b):
    """The gate, up: a skin plate, three girders across and ribs between them on both faces, wet along its foot."""
    lo, hi = GATE
    half = 11.45
    cols = 23
    for k in range(cols):
        x0, x1 = -half + 2 * half * k / cols, -half + 2 * half * (k + 1) / cols
        tone = shade(mix(PAINTED, c.RUST, 0.1 + 0.4 * noise("skin", k)), 0.9 + 0.2 * noise("skin tone", k))
        rows = [(lo, mix(tone, c.RUST, 0.6)), (lo + 1.1, tone), (hi - 0.9, shade(tone, 1.08))]
        for (y0, colour), y1 in zip(rows, (lo + 1.1, hi - 0.9, hi)):
            c.slab(b, IRON, (x0, y0, -0.35), (x1, y1, 0.35), colour, chamfer=0.0)
    for y, deep in ((lo + 0.35, 1.5), ((lo + hi) / 2.0, 1.75), (hi - 0.3, 1.5)):
        for face in (-1, 1):
            z0, z1 = sorted((face * 0.35, face * deep))
            c.slab(b, IRON, (-half, y - 0.07, z0), (half, y + 0.07, z1), PAINTED, chamfer=0.0)
            z0, z1 = sorted((face * deep, face * (deep + 0.14)))
            c.slab(b, IRON, (-half, y - 0.3, z0), (half, y + 0.3, z1), mix(PAINTED, c.RUST, 0.15), chamfer=0.04, edge=c.IRON_EDGE)
    for k in range(9):
        x = -half + 0.6 + (2 * half - 1.2) * k / 8.0
        for face in (-1, 1):
            z0, z1 = sorted((face * 0.35, face * 1.42))
            c.slab(b, IRON, (x - 0.09, lo + 0.4, z0), (x + 0.09, hi - 0.35, z1), mix(PAINTED, c.RUST, 0.1 + 0.35 * noise("rib", k, face)),
                   chamfer=0.03, edge=c.IRON_EDGE)
    # The seal along the foot, and a wheel at each corner in the guide.
    c.slab(b, IRON, (-half, lo - 0.28, -0.24), (half, lo, 0.24), "4a4038", chamfer=0.05)
    for sx in (-1, 1):
        for y in (lo + 0.8, hi - 0.8):
            b.tube(IRON, [V(sx * (half + 0.12), y, -0.42), V(sx * (half + 0.12), y, 0.42)], 0.5, 14, c.IRON_DARK, smooth=False)


def rivets(b):
    lo, hi = GATE
    for face in (-1, 1):
        for y, deep in ((lo + 0.35, 1.5), ((lo + hi) / 2.0, 1.75), (hi - 0.3, 1.5)):
            for k in range(20):
                x = -11.0 + 22.0 * k / 19.0
                for dy in (-0.18, 0.18):
                    b.bolt(IRON, (x, y + dy, face * (deep + 0.14)), (0, 0, face), 0.065, c.IRON_EDGE, h=0.04)


def tower(b, side):
    """One leg of the crane: a braced iron frame on the pier's head."""
    x = side * PIER_X
    y0, y1 = PIER_TOP, BEAM[0]
    for sx in (-1, 1):
        for sz in (-1, 1):
            c.slab(b, IRON, (x + sx * 2.4 - 0.32, y0, sz * 2.6 - 0.32), (x + sx * 2.4 + 0.32, y1, sz * 2.6 + 0.32), mix(PAINTED, c.RUST, 0.25),
                   chamfer=0.05, edge=c.IRON_EDGE)
            c.slab(b, IRON, (x + sx * 2.4 - 0.6, y0, sz * 2.6 - 0.6), (x + sx * 2.4 + 0.6, y0 + 0.16, sz * 2.6 + 0.6), c.IRON_DARK, chamfer=0.03)
    for sz in (-1, 1):
        for a, d in ((-1, 1), (1, -1)):
            b.beam(IRON, V(x + a * 2.4, y0 + 0.3, sz * 2.6), V(x + d * 2.4, y1 - 0.2, sz * 2.6), 0.2, 0.2, c.RUST)
    for sx in (-1, 1):
        b.beam(IRON, V(x + sx * 2.4, y0 + 0.4, -2.6), V(x + sx * 2.4, y1 - 0.2, 2.6), 0.2, 0.2, c.RUST)


def crane(b):
    """Two plate girders from tower to tower, the winch house on them and its ropes down to the gate."""
    lo, hi = BEAM
    for z in (-1.9, 1.9):
        c.slab(b, IRON, (-18.4, lo + 0.18, z - 0.14), (18.4, hi - 0.18, z + 0.14), mix(PAINTED, c.RUST, 0.15), chamfer=0.0)
        for y in (lo, hi - 0.2):
            c.slab(b, IRON, (-18.6, y, z - 0.52), (18.6, y + 0.2, z + 0.52), PAINTED, chamfer=0.04, edge=c.IRON_EDGE)
        for k in range(19):
            x = -18.0 + 2.0 * k
            for face in (-1, 1):
                z0, z1 = sorted((z + face * 0.14, z + face * 0.46))
                c.slab(b, IRON, (x - 0.06, lo + 0.18, z0), (x + 0.06, hi - 0.18, z1), mix(PAINTED, c.RUST, 0.45 * noise("stiff", k, face, z)), chamfer=0.0)
    for x in (-18.3, -9.0, 9.0, 18.3):
        c.slab(b, IRON, (x - 0.16, lo + 0.3, -1.8), (x + 0.16, hi - 0.3, 1.8), c.IRON_DARK, chamfer=0.0)
    # The winch house: corrugated iron, a pitched roof and one shuttered window each way.
    y0, y1 = hi, hi + 3.6
    for k in range(14):
        x0 = -4.2 + 0.6 * k
        tone = mix(PAINTED, c.RUST, 0.1 + 0.6 * noise("sheet", k))
        for face in (-1, 1):
            deep = 2.35 + (0.09 if k % 2 else 0.0)
            z0, z1 = sorted((face * 2.2, face * deep))
            c.slab(b, IRON, (x0, y0, z0), (x0 + 0.6, y1, z1), tone, chamfer=0.0)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 4.05, sx * 4.2))
        c.slab(b, IRON, (x0, y0, -2.2), (x1, y1, 2.2), mix(c.IRON, c.RUST, 0.5), chamfer=0.0)
        c.loft(b, IRON, [[V(sx * 4.12 + e, y1, -2.3), V(sx * 4.12 + e, y1, 2.3), V(sx * 4.12 + e, y1 + 1.0, 0.0)] for e in (-0.08, 0.08)], mix(c.IRON, c.RUST, 0.5))
        for face in (-1, 1):
            c.loft(b, IRON, [[V(e, y1 - 0.12, face * 2.75), V(e, y1 + 0.02, face * 2.75), V(e, y1 + 1.14, 0.0), V(e, y1 + 1.0, 0.0)] for e in sorted((0.0, sx * 4.6))],
                   mix(c.RUST, c.IRON, 0.35))
    for face in (-1, 1):
        z0, z1 = sorted((face * 2.45, face * 2.52))
        c.slab(b, IRON, (-1.1, y0 + 1.2, z0), (1.1, y0 + 2.5, z1), "2c2a28", chamfer=0.0)
    # Four falls of rope to lugs on the gate, spread as a real lifting beam spreads them.
    for sx in (-1, 1):
        for z in (-0.55, 0.55):
            b.tube(IRON, [V(sx * 7.2, hi + 0.1, z), V(sx * 7.6, GATE[1] + 0.5, z * 0.5)], 0.085, 6, ROPE)
        b.tube(IRON, [V(sx * 7.2, hi + 0.35, -1.2), V(sx * 7.2, hi + 0.35, 1.2)], 0.62, 14, c.IRON_DARK, smooth=False)
        c.slab(b, IRON, (sx * 7.6 - 0.5, GATE[1] - 0.05, -0.3), (sx * 7.6 + 0.5, GATE[1] + 0.75, 0.3), c.RUST, chamfer=0.12, edge=c.IRON_EDGE)
    # A lightning rod, the highest thing in the canal.
    b.tube(IRON, [V(-PIER_X, hi, 0), V(-PIER_X, 38.5, 0), V(-PIER_X, 43.6, 0)], [0.16, 0.1, 0.04], 6, c.IRON)


def rails(b):
    """The walkway's handrail along both girders, and the bolts of the towers' feet."""
    y = BEAM[1]
    for z in (-2.35, 2.35):
        for h in (0.55, 1.1):
            for x0, x1 in ((-18.4, -4.6), (4.6, 18.4)):
                b.tube(IRON, [V(x0, y + h, z), V(x1, y + h, z)], 0.04, 5, c.IRON_EDGE)
        for k in range(16):
            x = -18.4 + 36.8 * k / 15.0
            if abs(x) > 4.5:
                b.tube(IRON, [V(x, y, z), V(x, y + 1.1, z)], 0.04, 5, c.IRON)


def hoist_block(b, hull):
    """The great sheave under the gate: the grapple's eye."""
    for out, mat in ((b, IRON), (hull, "col")):
        out.tube(mat, [V(0, EYE_Y, -2.52), V(0, EYE_Y, 2.52)], 1.89, 20, c.IRON_DARK, smooth=False)
        out.box(mat, (2.6, 1.54, 4.4), (0, EYE_Y + 1.54, 0), c.IRON)
    for side in (-1, 1):
        z = 2.51 * side
        for r, h, colour in ((1.85, 0.08, SAFETY), (1.52, 0.15, c.IRON), (1.3, 0.22, c.IRON_DARK), (0.8, 0.32, c.RUST), (0.42, 0.47, c.IRON_EDGE)):
            b.tube(IRON, [V(0, EYE_Y, z), V(0, EYE_Y, z + h * side)], r, 20, colour, smooth=False)
        for k in range(6):
            a = math.tau * (k + 0.5) / 6
            b.beam(IRON, V(0.6 * math.cos(a), EYE_Y + 0.6 * math.sin(a), z + 0.24 * side), V(1.4 * math.cos(a), EYE_Y + 1.4 * math.sin(a), z + 0.24 * side),
                   0.26, 0.12, c.IRON)


def lamp(b):
    """One caged lamp on an arm from the right-hand pier, over the opening's edge."""
    x, y, z = -10.35, 14.2, -4.3
    b.tube(IRON, [V(-13.4, 14.4, -3.8), V(-12.1, 15.5, -4.1), V(-10.9, 15.9, z), V(x, 15.6, z), V(x, 15.2, z)], 0.09, 8, c.IRON)
    b.lathe(IRON, (x, y, z), [(0.0, 0.55), (0.78, 0.5), (0.3, 0.95), (0.16, 1.1), (0.0, 1.1)], 14, c.RUST)
    b.lathe("lamp", (x, y, z), [(0.0, -0.42), (0.3, -0.34), (0.44, 0.0), (0.4, 0.5), (0.0, 0.5)], 14, "ffffff")
    for k in range(5):
        a = math.tau * k / 5
        b.tube(IRON, [V(x + r * math.cos(a), y + h, z + r * math.sin(a)) for r, h in ((0.52, 0.5), (0.54, 0.0), (0.36, -0.42), (0.0, -0.54))], 0.03, 5, c.IRON_EDGE)


def hull(b):
    """What the ball meets: the piers, the gate, the towers and the crane. All of it is drawn."""
    for side in (-1, 1):
        x = side * PIER_X
        c.loft(b, "col", [pier_ring(x, FOOT, 9.0, 10.0, 1.2), pier_ring(x, 3.0, 9.0, 10.0, 1.2), pier_ring(x, 5.0, 6.8, 7.9, 0.8)], "ffffff")
        c.loft(b, "col", [pier_ring(x, 4.9, 6.8, 7.9, 0.8), pier_ring(x, PIER_TOP, 6.8, 8.0, 0.8)], "ffffff")
        c.slab(b, "col", (x - 2.75, PIER_TOP, -2.95), (x + 2.75, BEAM[0], 2.95), "ffffff", chamfer=0.0)
    c.slab(b, "col", (-12.0, GATE[0] - 0.28, -1.9), (12.0, GATE[1], 1.9), "ffffff", chamfer=0.0)
    c.slab(b, "col", (-18.6, BEAM[0], -2.4), (18.6, BEAM[1], 2.4), "ffffff", chamfer=0.0)


def write(name, parts, budget):
    root = kit.node(name + "_root")
    for b in parts:
        b.done(parent=root)
    path = os.path.join(common.SKETCH, "assets", "models", "park", name + ".glb")
    import bpy
    bpy.context.view_layer.update()
    drawn = [o for o in common.tree(root) if o.type == "MESH" and not o.name.endswith("-col")]
    tris = sum(common.tris(o) for o in common.tree(root))
    draws = sum(len(o.data.materials) for o in drawn)
    points = [o.matrix_world @ v.co for o in common.tree(root) if o.type == "MESH" for v in o.data.vertices]
    lo = [min(p[i] for p in points) for i in range(3)]
    hi = [max(p[i] for p in points) for i in range(3)]
    print("INTAKE", name, tris, "of", budget["tris"], "tris", draws, "of", budget["draws"], "draws")
    assert not any(kit.inside_out(o.data) for o in drawn), name + " holds a shell wound inside out"
    assert tris <= budget["tris"] and draws <= budget["draws"], name + " is over budget"
    common.export(root, path)
    if name.endswith("_detail2"):
        common.weld_vertices(path)  # 240 flat rivet heads: a third of the vertices are copies
    low, high = [lo[0], lo[2], -hi[1]], [hi[0], hi[2], -lo[1]]
    return {"min": [round(v, 4) for v in low], "max": [round(v, 4) for v in high],
            "size": [round(p - q, 4) for p, q in zip(high, low)]}


def build():
    with open(c.BUDGETS, encoding="utf-8") as f:
        budgets = json.load(f)["classes"]
    base, near, close, solid = c.Build(NAME), c.Build(NAME + "_detail1"), c.Build(NAME + "_detail2"), c.Build(NAME + "-col")
    for side in (-1, 1):
        pier(base, side)
        tower(base, side)
        pier_marks(near, side)
    gate_leaf(base)
    crane(base)
    hull(solid)
    hoist_block(base, solid)
    lamp(base)
    rails(near)
    rivets(close)
    rows = []
    for name, parts, budget in ((NAME, [base, solid], "park_large"), (NAME + "_detail1", [near], "detail"), (NAME + "_detail2", [close], "detail")):
        rows.append({"id": name, "path": "res://assets/models/park/%s.glb" % name, "class": budget, "ships": True,
                     "loader": "src/world/park/park_recipes.gd place_parts",
                     "provenance": {"recipe": "tools/blender/park/intake.py",
                                    "notes": "The Dam's intake: concrete piers, a riveted lifting gate, its crane and one lamp. The hoist block spans the worn lane."},
                     "bounds": write(name, parts, budgets[budget])})
    with open(os.path.join(common.SKETCH, "assets", "registry.d", "park_intake.json"), "w", encoding="utf-8") as f:
        f.write(json.dumps({"assets": rows}, indent=1) + "\n")


if __name__ == "__main__":
    build()
