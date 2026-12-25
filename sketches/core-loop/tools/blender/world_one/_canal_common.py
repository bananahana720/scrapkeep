"""Shared builder for the Dam's canal kit: the pieces the ball meets in the first minute.

Godot axes, metres: x across the canal, y up, z downstream. A piece's face the player meets
first is -z, and it is placed unrotated in a canal that runs towards +z. Pivots sit on the floor
at the middle of the piece unless a recipe says otherwise.

Built on ph_kit (Build, noise, finish). Surfaces are the World 1 sets: canal_timber, dam_concrete,
brick_infill, sluice_iron, flat_paint. The colour painted on the corners multiplies the
texture, so paint and stains are colours on those slots. Edges, straps and bolts are painted lighter than
the faces behind them, which is what reads in the Dam's shade.

Each recipe writes its own rows of assets/registry.d/canal_kit.json with the counts, the nodes, the
pivot and collision boxes measured from the vertices it just built.
"""
import contextlib
import json
import math
import os
import sys

import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ph_kit as kit  # noqa: E402
from ph_kit import TAU, V, g, mix, noise, shade  # noqa: E402,F401
import common  # noqa: E402

Build = kit.Build

common.SLOTS.update({
    "canal_timber": {"vc": True, "rough": 0.86},
    "dam_concrete": {"vc": True, "rough": 0.92},
    "brick_infill": {"vc": True, "rough": 0.9},
})
# ph_kit lifts metal for the powerhouse's shade; the canal paints true values and lets the light do it.
kit.GAIN.clear()

# canal_timber multipliers (the set holds the wood colour): heart, sun-bleached, check shadow, wet,
# end grain, freshly torn, the pale silt crust at the old water line, weed stain on wet wood.
TIMBER = "c6c1ba"
TIMBER_DRY = "dedcd8"
TIMBER_DARK = "a49689"
TIMBER_WET = "6f6a66"
TIMBER_END = "e2d6c4"
TIMBER_FRESH = "fff8ea"
SILT = "f6f0e0"
WEED_STAIN = "8ea866"
# Weed and grass, on the flat_paint set.
WEED = "77854a"
# Iron and paint.
IRON = "8b837a"
IRON_EDGE = "c4bbae"
IRON_DARK = "5d5650"
# Old plate: brown where the paint went and the skin held, darker in its folds.
PLATE = "93806f"
PLATE_DARK = "6a5b4f"
RUST = "a45f3c"
RUST_DARK = "774229"
PAINT_WHITE = "e9e1ca"
# Red is kept for what hurts. Painted iron went to rust, painted marks are blue-grey, and cream says "hit here".
PAINT_RUST = "7a5238"
PAINT_BLUE = "566878"
PAINT_BLACK = "34302c"
# Concrete and the tide on it.
CONCRETE = "d6d0c4"
CONCRETE_EDGE = "ece8dd"
CONCRETE_DARK = "a8a194"
CONCRETE_WET = "7d7466"
CONCRETE_SILT = "c3ae86"

# The old water line, above the canal floor. Stoplogs, lining and frame share it.
TIDE = 4.25

# Stroke digits on a 2 x 4 grid (x right, y up), each a list of polylines.
DIGITS = {
    "0": [[(0, 0.5), (0, 3.5), (0.5, 4), (1.5, 4), (2, 3.5), (2, 0.5), (1.5, 0), (0.5, 0), (0, 0.5)]],
    "1": [[(0.3, 3.1), (1.1, 4), (1.1, 0)]],
    "2": [[(0, 3.3), (0.6, 4), (1.5, 4), (2, 3.4), (2, 2.7), (0, 0), (2, 0)]],
    "3": [[(0, 4), (2, 4), (0.9, 2.4), (1.6, 2.2), (2, 1.5), (2, 0.6), (1.4, 0), (0.5, 0), (0, 0.5)]],
    "4": [[(1.5, 0), (1.5, 4), (0, 1.3), (2, 1.3)]],
    "5": [[(1.9, 4), (0.2, 4), (0, 2.3), (1.3, 2.5), (2, 1.8), (2, 0.6), (1.4, 0), (0.4, 0), (0, 0.4)]],
    "6": [[(1.8, 4), (0.6, 3.2), (0, 2), (0, 0.6), (0.6, 0), (1.5, 0), (2, 0.6), (2, 1.6), (1.4, 2.2), (0, 2)]],
    "7": [[(0, 4), (2, 4), (0.7, 0)]],
    "8": [[(0.5, 2.1), (0.1, 2.7), (0.1, 3.4), (0.6, 4), (1.4, 4), (1.9, 3.4), (1.9, 2.7), (1.5, 2.1), (0.5, 2.1),
           (0, 1.5), (0, 0.6), (0.6, 0), (1.4, 0), (2, 0.6), (2, 1.5), (1.5, 2.1)]],
    "9": [[(0.2, 0), (1.4, 0.8), (2, 2), (2, 3.4), (1.4, 4), (0.5, 4), (0, 3.4), (0, 2.4), (0.6, 1.8), (2, 2)]],
}


def solid(b, faces):
    """Turns a closed set of faces outward. Blender's recalculation can pick the wrong side of a
    strongly bent shell, so the enclosed volume has the last word."""
    b.bm.normal_update()
    bmesh.ops.recalc_face_normals(b.bm, faces=faces)
    volume = 0.0
    for f in faces:
        first = f.verts[0].co
        for i in range(1, len(f.verts) - 1):
            volume += first.dot(f.verts[i].co.cross(f.verts[i + 1].co))
    if volume < 0.0:
        bmesh.ops.reverse_faces(b.bm, faces=faces)
    return faces


def loft(b, mat, rings, color, caps=(True, True), smooth=False):
    """A closed skin through outlines of equal length (lists of Godot points). color is one colour or
    fn(segment, side) -> colour; caps are painted fn(-1 or len(rings) - 1, side)."""
    rows = [[b.bm.verts.new(g(q)) for q in ring] for ring in rings]
    n = len(rows[0])
    pick = color if callable(color) else (lambda _i, _k: color)
    faces = []
    for i in range(len(rows) - 1):
        for k in range(n):
            j = (k + 1) % n
            f = b.bm.faces.new((rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k]))
            f.smooth = smooth
            b.p.paint([f], mat, pick(i, k))
            faces.append(f)
    for on, row, i in ((caps[0], list(reversed(rows[0])), -1), (caps[1], rows[-1], len(rows) - 1)):
        if on:
            f = b.bm.faces.new(row)
            b.p.paint([f], mat, pick(i, 0))
            faces.append(f)
    return solid(b, faces)


def slab(b, mat, lo, hi, color, chamfer=0.04, edge=None):
    """A box from lo to hi with its twelve edges chamfered; edge paints the chamfers."""
    lo, hi = V(lo), V(hi)
    size = hi - lo
    c = min(chamfer, *(s * 0.3 for s in size))
    mid = (lo + hi) / 2.0
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0)
    bmesh.ops.scale(sub, vec=tuple(size), verts=sub.verts)
    if c > 1e-4:
        bmesh.ops.bevel(sub, geom=list(sub.edges), offset=c, segments=1, affect="EDGES", clamp_overlap=True)
    sub.verts.index_update()
    verts = [b.bm.verts.new(g(mid + V(v.co))) for v in sub.verts]
    faces = []
    for f in sub.faces:
        new = b.bm.faces.new([verts[v.index] for v in f.verts])
        n = f.normal
        flat = max(abs(n.x), abs(n.y), abs(n.z)) > 0.9
        b.p.paint([new], mat, color if flat or edge is None else edge)
        faces.append(new)
    sub.free()
    return faces


def stood_in_water(b, level=TIDE):
    """Dirt where water stood: browner and darker towards the floor, clean above the level."""
    def dirt(at, colour):
        deep = max(0.0, min(1.0, 1.0 - at.y / level)) ** 0.6
        return tuple(v * (1.0 + (k - 1.0) * deep) for v, k in zip(colour, (0.62, 0.52, 0.42)))
    b.tint(b.all_faces(), dirt)


def pick(key, *colors):
    return colors[int(noise(*(key if isinstance(key, tuple) else (key,))) * len(colors))]


def stroke(b, mat, points, width, normal, color, lift=0.012, key=None, wear=0.0):
    """A painted line on a flat face: thin closed bars along points, standing `lift` proud. wear
    drops and narrows pieces of it, so paint looks old."""
    n = V(normal).normalized()
    pts = [V(q) for q in points]
    for s, (a, c) in enumerate(zip(pts, pts[1:])):
        d = c - a
        length = d.length
        if length < 1e-4:
            continue
        along = d / length
        side = n.cross(along).normalized()
        steps = max(1, int(math.ceil(length / 0.45))) if wear else 1
        for i in range(steps):
            if wear and noise(key, s, i, "gone") < wear * 0.5:
                continue
            w = width / 2.0 * (1.0 - wear * noise(key, s, i, "thin"))
            p0 = a + along * (length * i / steps - (width * 0.3 if i == 0 else 0.0))
            p1 = a + along * (length * (i + 1) / steps + (width * 0.3 if i == steps - 1 else 0.0))
            ring = [p0 - side * w - n * 0.01, p0 + side * w - n * 0.01, p0 + side * w + n * lift,
                    p0 - side * w + n * lift]
            loft(b, mat, [ring, [q + (p1 - p0) for q in ring]], color)


def number(b, mat, text, centre, height, normal, right, color, key="n", wear=0.25, weight=0.19):
    """Stencilled digits on a flat face; right is the reading direction along it."""
    n, r = V(normal).normalized(), V(right).normalized()
    up = n.cross(r).normalized()
    if up.y < 0:
        up = -up
    unit = height / 4.0
    width = len(text) * 2.0 * unit + (len(text) - 1) * unit
    for k, ch in enumerate(text):
        origin = V(centre) + r * (-width / 2.0 + k * 3.0 * unit) - up * (height / 2.0)
        for j, path in enumerate(DIGITS[ch]):
            stroke(b, mat, [origin + r * (x * unit) + up * (y * unit) for x, y in path], height * weight, n, color,
                   key=(key, k, j), wear=wear)


class Boxes:
    """Collision boxes measured from what a recipe builds inside `with boxes.around(b, name)`."""

    def __init__(self):
        self.rows = []

    @contextlib.contextmanager
    def around(self, b, name, node=None):
        b.bm.verts.ensure_lookup_table()
        start = len(b.bm.verts)
        yield
        b.bm.verts.ensure_lookup_table()
        points = [V(v.co.x, v.co.z, -v.co.y) for v in list(b.bm.verts)[start:]]
        self.add(name, points, node or b.p.name)

    @contextlib.contextmanager
    def hull(self, b, name, node=None):
        """As around(), for a slanted part that a box would wrap far too loosely."""
        b.bm.verts.ensure_lookup_table()
        start = len(b.bm.verts)
        yield
        b.bm.verts.ensure_lookup_table()
        points = [[round(x, 3) for x in (v.co.x, v.co.z, -v.co.y)] for v in list(b.bm.verts)[start:]]
        self.shape(name, node or b.p.name, shape="convex", points=points)

    def add(self, name, points, node):
        lo = [min(p[i] for p in points) for i in range(3)]
        hi = [max(p[i] for p in points) for i in range(3)]
        self.rows.append({"name": name, "node": node, "shape": "box",
                          "center": [round((a + c) / 2.0, 3) for a, c in zip(lo, hi)],
                          "size": [round(c - a, 3) for a, c in zip(lo, hi)]})

    def shape(self, name, node, **fields):
        """A shape that is not a box: a cylinder or a convex hull, given by the recipe."""
        self.rows.append({"name": name, "node": node, **fields})


# How far the pieces that lie against the floor stand above their pivot.
PROUD = 0.025
FRAGMENT = os.path.join(common.SKETCH, "assets", "registry.d", "canal_kit.json")
BUDGETS = os.path.join(common.SKETCH, "assets", "asset_budgets.json")


def ship(root, asset, cls, recipe, note, pivot, boxes=None, exception=None, why=None, lift=0.0):
    """Checks the budget, writes the .glb and upserts its registry row. lift stands the whole model
    (shapes included) that far above its pivot, for faces that would flicker flush with the floor."""
    import bpy
    if lift:
        for child in root.children:
            child.location.z += lift
        for row in (boxes.rows if boxes else []):
            if "center" in row:
                row["center"][1] = round(row["center"][1] + lift, 3)
            for point in row.get("points", []):
                point[1] = round(point[1] + lift, 3)
    bpy.context.view_layer.update()
    meshes = [o for o in common.tree(root) if o.type == "MESH"]
    points = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    lo = [min(p[i] for p in points) for i in range(3)]
    hi = [max(p[i] for p in points) for i in range(3)]
    size = [round(hi[0] - lo[0], 2), round(hi[2] - lo[2], 2), round(hi[1] - lo[1], 2)]
    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in meshes)
    nodes = [o.name for o in meshes]
    with open(BUDGETS, encoding="utf-8") as f:
        cap = dict(json.load(f)["classes"][cls])
    cap.update(exception or {})
    row = {"id": asset, "path": "res://assets/models/world_one/%s.glb" % asset, "class": cls, "ships": True,
           "loader": "the Dam's canal rows (src/world/park/park_dam.json), to be wired",
           "provenance": {"recipe": "tools/blender/world_one/" + recipe, "note": note},
           "nodes": nodes, "size_m": size, "tris": tris, "draws": draws, "pivot": pivot,
           "collision_boxes": boxes.rows if boxes else []}
    if exception:
        row["exception"] = exception
        row["exception_why"] = why
    kit.finish(root, asset + ".glb", cap["tris"], cap["draws"])
    rows = {}
    if os.path.exists(FRAGMENT):
        with open(FRAGMENT, encoding="utf-8") as f:
            rows = {r["id"]: r for r in json.load(f)["assets"]}
    rows[asset] = row
    with open(FRAGMENT, "w", encoding="utf-8") as f:
        json.dump({"assets": [rows[k] for k in sorted(rows)]}, f, indent=1, sort_keys=True)
        f.write("\n")
