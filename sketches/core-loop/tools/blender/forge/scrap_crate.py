"""Fleet bolted shipping Scrap Crate (NB3 Wave 4 PR-16 rebuild).

Dieselpunk riveted Fleet steel-and-oxblood supply crate within prop budget [150, 1500] tris,
<= 2 draws (`paint` + `hydraulic`), 1.0000 watertight manifold, box-projected UVMap, UV2 edge=0.0.
"""
import json
import math
import os
import random
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish

NAME = "scrap_crate"
PARAMS = json.loads(
    '{"asset": "scrap_crate", "band": [150, 1500], "category": "prop", "kind": "model", '
    '"max_draw_calls": 12, "pack": "core-loop", "parent_version": "v001", "size_range": [0.15, 8.0]}'
)

IRON_DARK = "24282c"
IRON = "2f343a"
IRON_MID = "485057"
STEEL_WORN = "7a838a"
PETROL = "365754"
OXBLOOD = "934c39"
OXBLOOD_DARK = "703728"
COPPER = "b3653e"
BRASS = "cfa24f"
BONE = "d2c5a5"


def _add_box_uv(obj, scale=0.8):
    me = obj.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            pt = me.vertices[me.loops[li].vertex_index].co
            if nz >= nx and nz >= ny:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.y * scale + 0.5)
            elif ny >= nx:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.z * scale + 0.5)
            else:
                uv.data[li].uv = (pt.y * scale + 0.5, pt.z * scale + 0.5)


def build(params):
    rng = random.Random("scrap_crate")
    common.SLOTS["paint"] = {"vc": True, "rough": 0.74, "metal": 0.0}
    common.SLOTS["hydraulic"] = {"vc": True, "rough": 0.38, "metal": 0.58}
    polish.enable(detail=1, bevel=0.0, sharp_angle=48.0, ao_strength=0.46, ao_reach=0.28, edge=0.0)
    root = common.empty("scrap_crate")
    H = 0.80

    p = common.Part("ScrapCrateMesh")

    # 4 heavy chamfered iron skid feet + dark base rail pan
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("hydraulic", (0.18, 0.18, 0.085), (sx * 0.38, sy * 0.38, 0.0425), color=IRON_DARK)
    p.box("hydraulic", (1.02, 1.02, 0.055), (0, 0, 0.095), color=IRON)

    # Recessed petrol-slate inner armored hull core
    p.box("paint", (0.90, 0.90, 0.66), (0, 0, 0.44), color=PETROL)

    # Horizontal weathered oxblood armor slats on all 4 walls
    tones = [OXBLOOD, common.mix(OXBLOOD, COPPER, 0.30), OXBLOOD_DARK]
    for i in range(4):
        z = 0.21 + i * 0.165
        for sy in (-1, 1):
            p.box("paint", (0.82, 0.055, 0.132), (0, sy * 0.465, z), color=tones[rng.randrange(3)])
        for sx in (-1, 1):
            p.box("paint", (0.055, 0.82, 0.132), (sx * 0.465, 0, z), color=tones[rng.randrange(3)])

    # Heavy beveled lid rim + recessed cargo hatch panels + bone stencil plaque
    p.box("paint", (1.06, 1.06, 0.068), (0, 0, H - 0.01), color=OXBLOOD)
    p.box("paint", (0.94, 0.94, 0.036), (0, 0, H + 0.036), color=OXBLOOD_DARK)
    p.box("paint", (0.34, 0.56, 0.024), (-0.22, 0.0, H + 0.056), color=BONE)
    p.box("paint", (0.30, 0.56, 0.024), (0.24, 0.0, H + 0.056), color=PETROL)

    # Heavy riveted gunmetal L-channel corner posts, lid corner bumpers & hex anchor bolts
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box("hydraulic", (0.125, 0.125, H - 0.08), (sx * 0.465, sy * 0.465, 0.085 + (H - 0.08) * 0.5), color=IRON_MID)
            p.box("hydraulic", (0.165, 0.165, 0.048), (sx * 0.46, sy * 0.46, H + 0.052), color=STEEL_WORN)
            for bz in (0.22, 0.64):
                p.cyl("hydraulic", 0.022, 0.020, 0.026, segs=6,
                      loc=(sx * 0.465, sy * 0.535, bz), rot=(math.pi / 2.0, 0.0, 0.0), color=BRASS)
                p.cyl("hydraulic", 0.022, 0.020, 0.026, segs=6,
                      loc=(sx * 0.535, sy * 0.465, bz), rot=(0.0, math.pi / 2.0, 0.0), color=BRASS)

    # Overhead brushed-copper cargo tie-down strap & front brass padlock hasp assembly
    p.box("hydraulic", (0.115, 1.08, 0.028), (0.0, 0.0, H + 0.062), color=COPPER)
    p.box("hydraulic", (0.115, 0.040, H - 0.06), (0.0, -0.515, 0.10 + (H - 0.06) * 0.5), color=COPPER)
    p.box("hydraulic", (0.115, 0.040, H - 0.06), (0.0, 0.515, 0.10 + (H - 0.06) * 0.5), color=COPPER)
    # Front antique-brass latch plate + lock staple + bolts
    p.box("hydraulic", (0.22, 0.045, 0.15), (0.0, -0.535, 0.46), color=BRASS)
    p.box("hydraulic", (0.10, 0.055, 0.12), (0.0, -0.555, 0.62), color=IRON_DARK)
    for bz in (0.24, 0.46, 0.70):
        p.cyl("hydraulic", 0.025, 0.022, 0.028, segs=6,
              loc=(0.0, -0.558 if bz == 0.46 else -0.542, bz),
              rot=(math.pi / 2.0, 0.0, 0.0), color=STEEL_WORN)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    obj = p.to_object((0, 0, 0), root)
    _add_box_uv(obj, scale=0.8)
    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    draws = len(obj.data.materials)
    print(f"SCRAP_CRATE {tris}T {verts}V {draws}D")
    assert 150 <= tris <= 1500, f"scrap_crate tris {tris} outside [150, 1500]"
    assert draws <= 2, f"scrap_crate draws {draws} exceeds 2"
    return root


def _render(root, outdir):
    from mathutils import Vector
    pts = [o.matrix_world @ Vector(c) for o in common.tree(root) if o.type == "MESH" for c in o.bound_box]
    lo = [min(p[i] for p in pts) for i in range(3)]
    hi = [max(p[i] for p in pts) for i in range(3)]
    half = 0.5 * math.dist(lo, hi)
    dist = max(1.0, half * 1.4 / math.sin(math.radians(15)))
    views = [("eye", dist, 0.30, 30, (384, 384)), ("high", dist, 0.95, 30, (384, 384))]
    common.render_turntable(root, NAME, outdir, views, ground_z=0.0, target=(0, 0, (lo[2] + hi[2]) / 2))


def main():
    common.reset()
    a = common.args()
    root = build(PARAMS)
    common.export(root, a["out"] or common.default_out(NAME))
    if a["render"]:
        _render(root, a["render"])


main()
