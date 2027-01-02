"""What the glass places' recipes share on top of _fired_common.py: turned and bent round pieces, and their registry rows."""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import bpy  # noqa: E402,F401  (brings bmesh and mathutils)
import _fired_common as kc  # noqa: E402
from mathutils import Vector  # noqa: E402

SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
MODELS = os.path.join(SKETCH, "assets", "models", "kilns")
FRAGMENT = os.path.join(SKETCH, "assets", "registry.d", "glass_works.json")


def skin(b, slot, rings, closed=True, smooth=True):
    """Joins rings of points (Godot metres) into a skin. A ring of one point closes an end."""
    made = [[b.bm.verts.new(kc.g(*(Vector(p) - b.origin))) for p in ring] for ring in rings]
    faces = []
    for low, high in zip(made, made[1:]):
        n = max(len(low), len(high))
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            corners = [low[i % len(low)], low[j % len(low)], high[j % len(high)], high[i % len(high)]]
            corners = [v for k, v in enumerate(corners) if v not in corners[:k]]
            if len(corners) > 2:
                faces.append(b.bm.faces.new(corners))
    b._paint(faces, slot)
    for f in faces:
        f.smooth = smooth
    return faces


def turned(b, slot, profile, segs=24, at=(0.0, 0.0, 0.0), axis=(0.0, 1.0, 0.0), rough=None, smooth=True):
    """Turns [radius, along] about an axis. rough(turn, along) gives a share the radius grows by."""
    up = Vector(axis).normalized()
    side = up.cross(Vector((0.0, 0.0, 1.0) if abs(up.z) < 0.9 else (1.0, 0.0, 0.0))).normalized()
    front = side.cross(up)
    rings = []
    for r, s in profile:
        if r <= 1e-5:
            rings.append([Vector(at) + up * s])
            continue
        ring = []
        for i in range(segs):
            a = math.tau * i / segs
            wide = r * (1.0 + (rough(a, s) if rough else 0.0))
            ring.append(Vector(at) + up * s + (side * math.cos(a) + front * math.sin(a)) * wide)
        rings.append(ring)
    return skin(b, slot, rings, smooth=smooth)


def bent(b, slot, path, radius, segs=8, closed=False):
    """A round bar along a path of points."""
    pts = [Vector(p) for p in path]
    rings = []
    for i, p in enumerate(pts):
        before = pts[i - 1] if i > 0 or closed else p
        after = pts[(i + 1) % len(pts)] if i + 1 < len(pts) or closed else p
        way = (after - before).normalized()
        side = way.cross(Vector((0.0, 1.0, 0.0)) if abs(way.y) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
        up = side.cross(way)
        rings.append([p + (side * math.cos(math.tau * k / segs) + up * math.sin(math.tau * k / segs)) * radius for k in range(segs)])
    if closed:
        made = [[b.bm.verts.new(kc.g(*(Vector(p) - b.origin))) for p in ring] for ring in rings]
        made.append(made[0])
        faces = []
        for low, high in zip(made, made[1:]):
            for k in range(segs):
                faces.append(b.bm.faces.new((low[k], low[(k + 1) % segs], high[(k + 1) % segs], high[k])))
        b._paint(faces, slot)
        for f in faces:
            f.smooth = True
        return faces
    return skin(b, slot, [[pts[0]]] + rings + [[pts[-1]]])


def piece(name, build, root, soot=(), seed=1, wear=True):
    b = kc.Builder(name)
    build(b)
    if wear:
        b.auto_wear(seed, soot)
    else:
        # White, so a flying piece shows the colour its particle has.
        for f in b.bm.faces:
            for loop in f.loops:
                loop[b.col] = (1.0, 1.0, 1.0, 1.0)
    return b.to_object(parent=root)


def finish(asset, root, tris, loader, note):
    """Checks the budget, writes the model and its row in the asset list."""
    n = kc.tri_count(root)
    assert n <= tris, f"{asset}: {n} triangles, {tris} allowed"
    os.makedirs(MODELS, exist_ok=True)
    kc._export_sel(root, os.path.join(MODELS, asset + ".glb"))
    rows = json.load(open(FRAGMENT))["assets"] if os.path.exists(FRAGMENT) else []
    rows = [r for r in rows if r["id"] != "kilns_" + asset]
    nodes = sum(1 for o in root.children_recursive if o.type == "MESH")
    rows.append({"id": "kilns_" + asset, "path": f"res://assets/models/kilns/{asset}.glb", "class": "prop", "ships": True,
                 "loader": loader, "provenance": {"recipe": f"tools/blender/kilns/{asset}.py", "note": note},
                 "exception": {"tris": tris, "verts": tris * 3, "draws": nodes * 3},
                 "exception_why": "A kit of separately placed pieces, drawn many at a time from one buffer each. The recipe checks the limit."})
    rows.sort(key=lambda r: r["id"])
    with open(FRAGMENT, "w") as out:
        out.write(json.dumps({"assets": rows}, indent=1) + "\n")
    print(f"WROTE {asset}: {n} triangles in {nodes} pieces")
