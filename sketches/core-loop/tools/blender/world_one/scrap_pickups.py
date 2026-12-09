"""Four shared rigid Fleet salvage steel meshes and the steel spur cog (NB3 Wave 4 PR-16).

Centred strictly inside the field's 0.8 m cube ([-0.40, +0.40]).
One opaque vertex-colour surface (`field`) per variant, <= 270 tris / <= 610 verts / 1 draw each,
1.0000 watertight manifold, proper box-projected UVMap, UV2 edge=0.0 (0.0% edge_lift washout).

Palette law (NB3 Board 3 TL + W1-21 visual audit):
  - Strictly gunmetal / slate steel (#4a5158..#7b838a), charcoal ink crevices (#242a28),
    and bone-worn neutral steel highlights/teeth (#c7c1b2..#dad3c4).
  - ZERO yellow brass (brass belongs to Fleet tags / amber relics, never salvage steel or cog).

Run headless:
  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 -P scrap_pickups.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish
from common import Part

SLOT = "field"
# Strict salvaged steel palette (ZERO yellow brass, ZERO purple, ZERO white-out!)
INK_DARK = "1f2327"
CHARCOAL = "282e33"
GUNMETAL = "4a5158"
STEEL_MID = "666f77"
STEEL_HI = "868f96"
BONE_STEEL = "cbc5b6"
BONE_TIP = "dbd5c6"
COG_TEETH = 8


def _chamfer_rect(w, h, c):
    hw, hh = w * 0.5, h * 0.5
    return [
        (-hw + c, -hh), (hw - c, -hh),
        (hw, -hh + c), (hw, hh - c),
        (hw - c, hh), (-hw + c, hh),
        (-hw, hh - c), (-hw, -hh + c),
    ]


def _add_box_uv(obj, scale=1.5):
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


def finish(part, root):
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    _add_box_uv(obj, scale=1.5)
    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    print(f"PICKUP {part.name:14s} {tris:3d}T {verts:3d}V 1D")
    assert 12 < tris <= 270, f"{part.name} prop triangle budget: {tris}"
    assert verts <= 610, f"{part.name} prop vertex budget: {verts}"
    assert all(max(abs(c) for c in v.co) <= 0.4000 for v in obj.data.vertices), f"{part.name} bounds exceeded"
    return obj


def build():
    common.reset()
    common.SLOTS[SLOT] = {"vc": True, "rough": 0.46, "metal": 0.55}
    polish.enable(detail=1, bevel=0.0, sharp_angle=48.0, ao_strength=0.46, ao_reach=0.30, edge=0.0)
    root = common.empty("ScrapPickups")

    # 1. BentPlate: folded beveled gunmetal steel hinge bracket w/ reinforcing rib & 2 crisp hex bolts
    plate = Part("BentPlate")
    plate.prism(SLOT, [(-0.37, -0.30), (0.24, -0.30), (0.37, -0.17),
                       (0.35, 0.28), (-0.23, 0.31), (-0.37, 0.17)], 0.10,
                matrix=common.mtx((0.0, 0.0, -0.10)), color=GUNMETAL)
    # Angled upper folded steel flange + dark crease weld rib
    plate.box(SLOT, (0.50, 0.44, 0.068), loc=(-0.03, 0.01, 0.045), rot=(0.0, 0.26, -0.06), color=STEEL_HI)
    plate.box(SLOT, (0.11, 0.45, 0.070), loc=(-0.18, 0.01, 0.145), rot=(0.0, -0.24, 0.0), color=STEEL_MID)
    plate.box(SLOT, (0.06, 0.46, 0.050), loc=(-0.12, 0.01, 0.105), color=CHARCOAL)
    # 2 crisp steel hex bolts + dark washer seats
    for x, y in ((0.14, 0.13), (0.13, -0.15)):
        plate.cyl(SLOT, 0.082, 0.082, 0.025, segs=6, loc=(x, y, 0.090), color=CHARCOAL)
        plate.cyl(SLOT, 0.062, 0.056, 0.055, segs=6, loc=(x, y, 0.132), color=BONE_STEEL)
    finish(plate, root)

    # 2. GearSegment: thick snapped half-gear C-ring collar w/ beveled inner charcoal wall & 7 bone-steel teeth
    gear = Part("GearSegment")
    gear.ring(SLOT, 0.16, 0.295, 0.18, segs=8, arc=(-0.32, 3.76), color=GUNMETAL)
    gear.ring(SLOT, 0.14, 0.20, 0.225, segs=8, arc=(-0.32, 3.76), color=CHARCOAL)
    for i in range(7):
        a = -0.14 + i * 0.60
        gear.box(SLOT, (0.125, 0.095, 0.165), loc=(0.312 * math.cos(a), 0.312 * math.sin(a), 0.0),
                 rot=(0.0, 0.0, a), color=BONE_TIP)
    finish(gear, root)

    # 3. PipeStub: heavy flanged gunmetal steel pipe w/ true hollow bore, bottom flange + 3 seated top-face hex bolts
    pipe = Part("PipeStub")
    pipe.ring(SLOT, 0.145, 0.225, 0.56, segs=8, color=GUNMETAL)
    pipe.ring(SLOT, 0.145, 0.330, 0.080, segs=8, loc=(0.0, 0.0, -0.250), color=STEEL_HI)
    pipe.ring(SLOT, 0.145, 0.268, 0.060, segs=8, loc=(0.0, 0.0, 0.252), color=STEEL_MID)
    for k in range(3):
        a = k * math.tau / 3.0
        pipe.cyl(SLOT, 0.042, 0.038, 0.062, segs=6,
                 loc=(0.275 * math.cos(a), 0.275 * math.sin(a), -0.194), color=BONE_STEEL)
    finish(pipe, root)

    # 4. BoltCluster: chamfered gunmetal baseplate carrying 2 tall unmistakable chunky hex-head bolts + washers
    bolts = Part("BoltCluster")
    bolts.prism(SLOT, _chamfer_rect(0.64, 0.52, 0.10), 0.11,
                matrix=common.mtx((0.0, 0.0, -0.21)), color=CHARCOAL)
    # Raised inner mounting boss pad
    bolts.prism(SLOT, _chamfer_rect(0.50, 0.38, 0.07), 0.045,
                matrix=common.mtx((0.0, 0.0, -0.135)), color=GUNMETAL)
    # 2 tall prominent chunky hex-head steel bolts w/ wide bone-steel lock washers + 1 tilted secondary stud
    for x, y, tilt, h_shank in ((-0.15, -0.05, -0.10, 0.44), (0.14, 0.06, 0.12, 0.40)):
        bolts.cyl(SLOT, 0.125, 0.125, 0.036, segs=8, loc=(x, y, -0.095), color=BONE_STEEL)
        bolts.cyl(SLOT, 0.068, 0.068, h_shank, segs=6, loc=(x, y, 0.03), rot=(0.0, tilt, 0.0), color=STEEL_MID)
        bolts.cyl(SLOT, 0.132, 0.124, 0.118, segs=6, loc=(x + tilt * 0.20, y, 0.265),
                  rot=(0.0, tilt, 0.0), color=BONE_TIP)
    # Third compact hex nut boss on corner
    bolts.cyl(SLOT, 0.088, 0.084, 0.11, segs=6, loc=(0.02, -0.14, -0.06), color=STEEL_HI)
    finish(bolts, root)

    # 5. Cog: crisp 8-tooth flat beveled steel spur gear w/ deep tooth roots, bone-steel tips & charcoal hex hub
    cog = Part("Cog")
    cog.ring(SLOT, 0.125, 0.280, 0.115, segs=COG_TEETH, color=GUNMETAL)
    cog.ring(SLOT, 0.100, 0.155, 0.165, segs=6, color=CHARCOAL)
    cog.ring(SLOT, 0.068, 0.115, 0.185, segs=6, color=INK_DARK)
    for i in range(COG_TEETH):
        a = (i + 0.5) * math.tau / COG_TEETH
        cog.box(SLOT, (0.120, 0.092, 0.102),
                loc=(0.320 * math.cos(a), 0.320 * math.sin(a), 0.0),
                rot=(0.0, 0.0, a), color=BONE_TIP)
    finish(cog, root)
    return root


if __name__ == "__main__":
    root = build()
    path = common.args()["out"] or os.path.join(common.MODELS, "world_one", "scrap_pickups.glb")
    common.export(root, path)
    print("SCRAP PICKUPS", common.tri_total(root), "T / 4 variants and the cog / 1 draw per pickup")
