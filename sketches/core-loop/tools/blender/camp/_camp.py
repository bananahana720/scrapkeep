"""Shared helpers for the camp hub kit (wave 19 camp, storyboard 7 "hub ring", PR-10 NB3 overhaul):
one enamel draw with COLOR_0 vertex colour + UV2 AO/edge-wear bake per GLB, an optional "<id>-col-col"
trimesh node (the Godot importer strips one "-col", so the imported node is "<id>-col", the name
park_recipes.gd looks for), named socket empties, class budgets from assets/asset_budgets.json,
strict 1.0000 watertight manifold validation, and one CAMP_EXPORT row per GLB with its sha256.

Convention for every camp recipe (kept in each header): metres at game scale, Godot +Y up, origin on the
ground at the piece's footprint centre unless the header says otherwise. Local +Z faces the plaza, the
side the player rolls in from; the layout's yaw turns it. The player is a 1 m ball that grows with heft,
so walk-up parts are ball-sized, not person-sized.

Palette: the game palette (common.HEX), Southwest salvage NB3 tones, and park dam-era tones (_park.TONES).
Copper #b77843 for machinery, brass #d9b44a for Fleet requisition tags and trim hardware. Mint #8bf0d3
marks only things the player uses: launch pad, shortcut, station thresholds, skee-ball lane, trial start.
Amber #e5a044 pays (scores, medals, warm fire/lantern glow). Hazard red and Kindness purple stay strictly
off the camp. Pilot class colours (class_def.gd) mark each locker.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE.parent / "park" / "contraptions"))
import _park as pk
from _park import kit, common
import polish

SKETCH = kit.SKETCH
MODELS = SKETCH / "assets/models/camp"
CLASSES = json.loads((SKETCH / "assets/asset_budgets.json").read_text())["classes"]
SLOT = "enamel"
COL_NODE = "%s-col-col"

T = dict(pk.TONES)
T.update({
    "mint": common.HEX["mint"],
    "mint_dk": "5fb39c",
    "amber": common.HEX["amber"],
    "amber_dk": "9a6a16",
    "amber_hi": "ff9e28",
    "ember": "c94a18",
    "ember_hi": "eb6a1e",
    "flame_core": "ffb830",
    "petrol": common.HEX["petrol"],
    "petrol_dk": "263e3c",
    "petrol_lt": "4a726d",
    "sandstone": common.HEX["sandstone"],
    "plaza": "dcd0b4",
    "plaza_lt": "e6dcc4",
    "plaza_dk": "b5a27d",
    "stone_lt": "c9b898",
    "stone_mid": "a89474",
    "stone_dk": "766854",
    "terracotta": "b37252",
    "canvas": "c9b48a",
    "canvas_lt": "dfd0ad",
    "canvas_dk": "9c865d",
    "timber_dk": "523624",
    "timber": "6d4a33",
    "timber_lt": "8f6845",
    "timber_hi": "aa8058",
    "iron": "2a2724",
    "iron_hi": "433d37",
    "iron_rim": "5b544c",
    "copper_dk": "83512a",
    "copper": common.HEX["copper"],
    "copper_hi": "cf8f57",
    "brass": common.HEX["brass"],
    "brass_dk": "a68532",
    "felt": "4f6b52",
    "felt_dk": "3c543f",
    "felt_lt": "638466",
    "glass_lt": "f2f7ec",
    "glass_warm": "ffe4a6",
    "ancient": common.HEX["ancient"],
    "ledger": "e6d9b8",
    "parchment": "ded1b1",
})

# Bright emissive/verb/glow tones preserved verbatim during AO darkening.
BAKE_KEEP = tuple(common.rgba(T[k]) for k in ("mint", "glass_lt", "glass_warm", "flame_core", "ember_hi", "amber", "amber_hi", "ancient"))

PILOTS = [("sable", "mint", "ring"), ("rivet", "copper", "chevron"), ("kest", "amber", "burst"),
          ("tarn", "oxide", "cross"), ("tally", "ledger", "square"), ("remembered_cannon", "ancient", "lane")]


def around(n, start=0.0):
    return pk.around(n, start)


def obox(s, size, center, color, yaw=0.0, pitch=0.0, roll=0.0):
    """A closed box of size (x, y, z) turned by yaw about +Y, then pitch about local X, then roll about local Z (radians)."""
    hx, hy, hz = (v / 2 for v in size)
    m = Matrix.Rotation(yaw, 3, "Y") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Z")
    c = Vector(center)
    pts = [tuple(c + m @ Vector((a * hx, b * hy, d * hz)))
           for a, b, d in [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]]
    s.add(pts, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)], color)


def chamfer_box(s, size, center, color, bevel=0.04, yaw=0.0):
    """A closed octagonal-plan chamfered block (chamfered vertical corners + beveled top lip) for stone/timber masonry."""
    hx, hy, hz = (v / 2 for v in size)
    b = min(bevel, hx * 0.35, hz * 0.35, hy * 0.35)
    bt = b * 0.7
    ca, sa = math.cos(yaw), math.sin(yaw)
    cx, cy, cz = center

    def p(x, y, z):
        return (cx + x * ca + z * sa, cy + y, cz - x * sa + z * ca)

    ring_xz = [
        (-hx + b, -hz), (hx - b, -hz), (hx, -hz + b), (hx, hz - b),
        (hx - b, hz), (-hx + b, hz), (-hx, hz - b), (-hx, -hz + b),
    ]
    top_xz = [
        (-hx + b + bt, -hz + bt), (hx - b - bt, -hz + bt), (hx - bt, -hz + b + bt), (hx - bt, hz - b - bt),
        (hx - b - bt, hz - bt), (-hx + b + bt, hz - bt), (-hx + bt, hz - b - bt), (-hx + bt, -hz + b + bt),
    ]
    n = 8
    verts = [p(x, -hy, z) for x, z in ring_xz]
    verts += [p(x, hy - bt, z) for x, z in ring_xz]
    verts += [p(x, hy, z) for x, z in top_xz]
    faces = [tuple(reversed(range(n))), tuple(range(2 * n, 3 * n))]
    for band in range(2):
        o0, o1 = band * n, (band + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((o0 + i, o0 + j, o1 + j, o1 + i))
    s.add(verts, faces, color)


def wedge(s, w, l, h0, h1, center, color, yaw=0.0):
    """A closed ramp block: w across X, l along Z, top rising from h0 at -Z/2 to h1 at +Z/2, bottom at center.y."""
    cx, cy, cz = center
    ca, sa = math.cos(yaw), math.sin(yaw)

    def p(x, y, z):
        return (cx + x * ca + z * sa, cy + y, cz - x * sa + z * ca)

    h0 = max(h0, 1e-4)
    h1 = max(h1, 1e-4)
    pts = [p(-w / 2, 0, -l / 2), p(w / 2, 0, -l / 2), p(w / 2, 0, l / 2), p(-w / 2, 0, l / 2),
           p(-w / 2, h0, -l / 2), p(w / 2, h0, -l / 2), p(w / 2, h1, l / 2), p(-w / 2, h1, l / 2)]
    s.add(pts, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], color)


def flat_prism(s, outline, y, h, color, at=(0.0, 0.0), yaw=0.0):
    """A thin closed solid from a 2D (x, z) simple polygon extruded vertically from y to y + h."""
    n = len(outline)
    ca, sa = math.cos(yaw), math.sin(yaw)
    pts = [(at[0] + x * ca + z * sa, y + dy, at[1] - x * sa + z * ca) for dy in (0.0, h) for x, z in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
    s.add(pts, faces, color)


def disc_y(s, r0, r1, y0, y1, n, color, at=(0.0, 0.0), arc=None):
    """A closed flat drum (r0 = 0) or annulus about +Y, from y0 to y1, centred at (x, z) = at."""
    if r0 <= 0.0 and arc is None:
        pk.frustum(s, r1, r1, y0, y1, n, color, caps=(True, True), at=at)
    else:
        pk.ring_y(s, max(r0, 0.0), r1, y0, y1, n, color, at=at, arc=arc)


def lamp(s, x, y, z, r, color="glass_warm"):
    """A closed lit workshop bulb: an 8-sided faceted spindle/lantern core, watertight."""
    c = T[color] if color in T else color
    n = 8
    aa = around(n, math.pi / n)
    verts = [(x, y - r, z)]
    verts += [(x + r * 0.72 * math.sin(a), y - r * 0.42, z + r * 0.72 * math.cos(a)) for a in aa]
    verts += [(x + r * math.sin(a), y, z + r * math.cos(a)) for a in aa]
    verts += [(x + r * 0.72 * math.sin(a), y + r * 0.42, z + r * 0.72 * math.cos(a)) for a in aa]
    verts.append((x, y + r, z))
    top = len(verts) - 1
    faces = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)]
    for b in range(2):
        o0, o1 = 1 + b * n, 1 + (b + 1) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((o0 + i, o0 + j, o1 + j, o1 + i))
    o_last = 1 + 2 * n
    faces += [(top, o_last + i, o_last + (i + 1) % n) for i in range(n)]
    s.add(verts, faces, c)


def lantern_cage(s, x, y, z, r=0.16, h=0.46, hood_col="copper", bar_col="iron_hi", bulb_col="glass_warm"):
    """A detailed hanging hammered-copper workshop lantern with vented dome cap, 4 iron cage bars, and glowing glass core."""
    pk.frustum(s, r * 1.15, r * 0.95, y - h * 0.52, y - h * 0.42, 8, T[hood_col], caps=(True, True), at=(x, z))
    pk.frustum(s, r * 0.44, r * 0.14, y - h * 0.64, y - h * 0.50, 6, T["copper_dk"], caps=(True, True), at=(x, z))
    pk.frustum(s, r * 1.38, r * 0.56, y + h * 0.36, y + h * 0.64, 8, T[hood_col], caps=(True, True), at=(x, z))
    pk.frustum(s, r * 0.48, r * 0.30, y + h * 0.61, y + h * 0.80, 8, T["copper_dk"], caps=(True, True), at=(x, z))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        bx, bz = x + r * 1.06 * math.cos(a), z + r * 1.06 * math.sin(a)
        obox(s, (0.032, h * 0.84, 0.032), (bx, y - h * 0.03, bz), T[bar_col], yaw=-a)
    lamp(s, x, y - h * 0.04, z, r * 0.78, bulb_col)


def pipe_run(s, pts, r=0.06, segs=6, color="copper", flange_color="copper_dk"):
    """A watertight multi-segment pipe/hose run with flanged copper couplings at each bend."""
    for idx, (a, b) in enumerate(zip(pts, pts[1:])):
        va, vb = Vector(a), Vector(b)
        d = vb - va
        ln = d.length
        if ln > 1e-4:
            dn = d / ln
            pa = va + dn * (r * 0.25 if idx > 0 else 0.0)
            pb = vb - dn * (r * 0.25 if idx < len(pts) - 2 else 0.0)
            if (pb - pa).length > 1e-4:
                rr = r * (1.0 if idx % 2 == 0 else 0.96)
                pk.tube(s, tuple(pa), tuple(pb), rr, rr, segs, T.get(color, color), caps=(True, True))
    for p in pts[1:-1]:
        pk.frustum(s, r * 1.48, r * 1.48, p[1] - r * 0.95, p[1] + r * 0.95, segs, T.get(flange_color, flange_color),
                   caps=(True, True), at=(p[0], p[2]))


def rivet_row(s, a, b, n, normal, r=0.045, h=0.035, color="copper_dk"):
    """n evenly spaced closed hex bolt heads along segment a..b standing out along normal."""
    a, b = Vector(a), Vector(b)
    for k in range(n):
        t = 0.5 if n == 1 else k / (n - 1)
        p = a.lerp(b, t)
        pk.hexstud(s, tuple(p), normal, r, h, T.get(color, color))


def tone(name):
    return T.get(name, name)


def jitter_tone(name, k, amount=0.06):
    """A fixed brightness wobble per index, so long runs of planks or plates do not read as one flat colour."""
    base = common.srgb(tone(name))
    g = 1.0 + amount * (((k * 7919) % 13) / 6.0 - 1.0)
    return "%02x%02x%02x" % tuple(max(0, min(255, int(round(c * g * 255)))) for c in base)


def options():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    parser.add_argument("--count-only", action="store_true", help="build and print triangle counts; write nothing")
    return parser.parse_args(argv)


def surface(name, fn):
    s = kit.Surface(name, SLOT, smooth=False)
    fn(s)
    assert len(s.verts) == len(s.colors) and all(all(0 <= i < len(s.verts) for i in f) for f in s.faces), name
    s.colors = [tone(c) if isinstance(c, str) else c for c in s.colors]
    return s


def tri_count(s):
    return sum(len(f) - 2 for f in s.faces)


def bounds(s):
    return pk.bounds(s)


def inside(shell, base, grow=0.3):
    pk.inside(shell, [base], grow)


def _col_object(c, name, root):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([kit.xyz(v) for v in c.verts], [], c.faces)
    mesh.update()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    return obj


def metrics(path):
    data = path.read_bytes()
    length = int.from_bytes(data[12:16], "little")
    doc = json.loads(data[20:20 + length])
    tris = verts = draws = col_tris = 0
    names = {i: m.get("name", "") for i, m in enumerate(doc["meshes"])}
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            n = doc["accessors"][prim["indices"]]["count"] // 3
            if node["name"].endswith("-col-col"):
                col_tris += n
                continue
            tris += n
            verts += doc["accessors"][prim["attributes"]["POSITION"]]["count"]
            draws += 1
    return {"triangles": tris, "vertices": verts, "draws": draws, "col_triangles": col_tris,
            "materials": [m["name"] for m in doc.get("materials", [])], "nodes": [n["name"] for n in doc["nodes"]],
            "meshes": sorted(names.values())}


def manifold_stats(obj):
    """Counts shared (2-face), boundary (1-face), non-manifold (>2-face) edges and degenerate tris on a mesh."""
    me = obj.data
    edge_counts = {}
    degen = 0
    for poly in me.polygons:
        vs = [me.vertices[vi].co for vi in poly.vertices]
        if len(vs) >= 3 and (vs[1] - vs[0]).cross(vs[2] - vs[0]).length_squared < 1e-12:
            degen += 1
            continue
        qs = [(round(v.x * 10000), round(v.y * 10000), round(v.z * 10000)) for v in vs]
        m = len(qs)
        for i in range(m):
            a, b = qs[i], qs[(i + 1) % m]
            if a == b:
                continue
            key = (a, b) if a < b else (b, a)
            edge_counts[key] = edge_counts.get(key, 0) + 1
    shared = sum(1 for c in edge_counts.values() if c == 2)
    boundary = sum(1 for c in edge_counts.values() if c == 1)
    non_man = sum(1 for c in edge_counts.values() if c > 2)
    total = shared + boundary + non_man
    return {
        "manifold": round(shared / max(total, 1), 4),
        "boundary": boundary,
        "non_manifold": non_man,
        "degenerate": degen,
    }


def flipped(obj, n=48):
    """Casts a grid of rays at the drawn mesh from above and from the four sides and counts first hits on a face that points
    away from the ray (a back face). Godot culls back faces, so each such hit is a hole or an inside-out patch in game.
    Open sheets lose to recalc_face_normals; build every part as a closed solid. Returns (back-facing hits, hits)."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    lo = Vector([min(v.co[k] for v in bm.verts) for k in range(3)])
    hi = Vector([max(v.co[k] for v in bm.verts) for k in range(3)])
    bm.free()
    bad = hits = 0
    for axis, sign in ((2, -1), (0, 1), (0, -1), (1, 1), (1, -1)):
        a, b = [k for k in range(3) if k != axis]
        d = Vector((0, 0, 0))
        d[axis] = sign
        for i in range(n):
            for j in range(n):
                p = Vector((0, 0, 0))
                p[a] = lo[a] + (hi[a] - lo[a]) * (i + 0.5) / n
                p[b] = lo[b] + (hi[b] - lo[b]) * (j + 0.5) / n
                p[axis] = hi[axis] + 1.0 if sign < 0 else lo[axis] - 1.0
                loc, nrm, _, _ = tree.ray_cast(p, d)
                if loc is None:
                    continue
                hits += 1
                bad += nrm.dot(d) > 0.2
    return bad, hits


def _file_totals(path):
    """Triangles and vertices over every primitive in the GLB, the way asset-inspect.mjs counts them."""
    data = path.read_bytes()
    length = int.from_bytes(data[12:16], "little")
    doc = json.loads(data[20:20 + length])
    prims = [p for m in doc["meshes"] for p in m["primitives"]]
    return (sum(doc["accessors"][p["indices"]]["count"] // 3 for p in prims),
            sum(doc["accessors"][p["attributes"]["POSITION"]]["count"] for p in prims))


def export(name, fn, cls, args, col=None, sockets=None, check=None, bevel=0.0, ao_strength=0.42, edge=0.18,
           bevel_min=0.16, sharp_angle=52.0):
    """Builds one GLB: the drawn mesh "Body" (one enamel draw with 24-ray AO + edge-wear + UV2 Bake),
    the optional collision mesh and socket empties. Fails loud on budget, check(surface), flipped faces,
    or non-watertight manifold topology. Returns its metrics row."""
    s = surface(name, fn)
    if check is not None:
        check(s)
    cap = CLASSES[cls]
    tris = tri_count(s)
    if bevel == 0.0:
        assert tris <= cap["tris"], (name, "triangles", tris, cap["tris"], cls)
    c = surface(name + "-col", col) if col is not None else None
    total = tris + (tri_count(c) if c else 0)
    if bevel == 0.0:
        assert total <= cap["tris"], (name, "triangles incl. collision", total, cap["tris"], cls)
    lo, hi = bounds(s)
    row = {"file": name + ".glb", "class": cls, "tris": tris, "col_tris": tri_count(c) if c else 0,
           "bounds_min": [round(v, 3) for v in lo], "bounds_max": [round(v, 3) for v in hi],
           "sockets": sorted((sockets or {}).keys())}
    if args.count_only:
        print("CAMP_COUNT", json.dumps(row, sort_keys=True))
        return row
    common.reset()
    kit.PARTS.clear()
    opts = polish.enable(
        detail=1,
        bevel=bevel,
        bevel_angle=34.0,
        bevel_min=bevel_min,
        sharp_angle=sharp_angle,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.20,
        ao_strength=ao_strength,
        edge=edge,
        bake_slots=(SLOT,),
        bake_keep=BAKE_KEEP,
    )
    root = common.empty(name)
    s.name = "Body"
    s.bevel = bevel
    s.subsurf = 0
    body = s.finish(root)
    # Bake AO + edge-wear + UV2 strictly on Body BEFORE attaching -col-col so colliders never shadow visual faces.
    polish.bake(root, opts)
    bad, hits = flipped(body)
    assert bad <= max(2, 0.003 * hits), (name, "back faces visible from outside", bad, hits)
    mf = manifold_stats(body)
    assert mf["boundary"] == 0 and mf["non_manifold"] == 0 and mf["degenerate"] == 0, (name, "not watertight manifold", mf)
    if c is not None:
        _col_object(c, COL_NODE % name, root)
    for sname, loc in sorted((sockets or {}).items()):
        kit.empty(sname, loc, root)
    path = Path(args.out_dir) / (name + ".glb")
    path.parent.mkdir(parents=True, exist_ok=True)
    # Export without running polish.bake a second time (already baked cleanly onto Body above).
    saved_polish = common.POLISH
    common.POLISH = None
    try:
        common.export(root, str(path))
        common.canonical_indices(str(path), vertices=True)
    finally:
        common.POLISH = saved_polish
    m = metrics(path)
    assert m["triangles"] <= cap["tris"] and m["vertices"] <= cap["verts"] and m["draws"] <= cap["draws"], (name, m, cap)
    all_tris, all_verts = _file_totals(path)
    assert all_tris <= cap["tris"] and all_verts <= cap["verts"], (name, "file totals incl. collision", all_tris, all_verts, cap)
    assert m["materials"] == [SLOT], (name, m["materials"])
    if c is not None:
        assert COL_NODE % name in m["nodes"], (name, "missing collision node")
    for sname in sockets or {}:
        assert sname in m["nodes"], (name, "missing socket", sname)
    row.update({"tris": m["triangles"], "verts": m["vertices"], "draws": m["draws"], "col_tris": m["col_triangles"],
                "manifold": mf["manifold"], "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    print("CAMP_EXPORT", json.dumps(row, sort_keys=True))
    return row
