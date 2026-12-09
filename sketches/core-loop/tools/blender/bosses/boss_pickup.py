"""Old Works Boss Pickup Relic Chunk (NB3 Wave 4 PR-16 — STRICT ZERO-BOLT stoneware ceramic!).

Zero bolts, zero rivets, zero screws, zero metal hinge pins!
Carved architectural petrol-jade stoneware cube with bold 45-deg corner chamfers,
dark stepped plinth, narrow glowing recessed live-mint/#9DFF3C equatorial fissure wrapping
all 4 sides, recessed dark basalt-slate hexagonal side keystones inside carved bevel pockets,
subtly cantilevered beveled stoneware lid with integrated flush carved rear spine, and a
hovering beveled octagonal petrol-jade puck with glowing mint rim above the lid corner.

Hard runtime & test contracts (boss_pickup_asset_test.gd + boss.gd):
  - Single mesh named `ScrapChunk` under `BrindleScrap`
  - Single opaque material slot named `field` (`vc: True`)
  - <= 270 tris, <= 610 verts, 1 draw
  - Strictly inside [-0.350, +0.350] cube (0.7 m)
  - 1.0000 watertight manifold, UVMap + UV2 edge=0.0 (0.0% edge_lift washout)

Run headless:
  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 -P boss_pickup.py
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

# Old Works carved stoneware ceramic + luminous inlay palette (STRICT ZERO-BOLT)
JADE_BASE = "376862"
JADE_MID = "4a8278"
JADE_LID = "5f998c"
JADE_CHIP = "88afa0"
JADE_DARK = "182829"
BASALT_KEY = "2e383e"
LIVE_MINT = "4ce69e"
ANCIENT_LIME = "8ef03c"


def _chamfer_oct(half, cut):
    return [
        (-half + cut, -half), (half - cut, -half),
        (half, -half + cut), (half, half - cut),
        (half - cut, half), (-half + cut, half),
        (-half, half - cut), (-half, -half + cut),
    ]


def _hex_pts(rx, ry):
    return [
        (rx * math.cos(k * math.tau / 6.0), ry * math.sin(k * math.tau / 6.0))
        for k in range(6)
    ]


def _add_box_uv(obj, scale=1.6):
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


def build():
    common.reset()
    # Single opaque vertex-colored ceramic slot named "field" (matches boss.gd + boss_pickup_asset_test.gd)
    common.SLOTS["field"] = {"vc": True, "rough": 0.50, "metal": 0.0}
    polish.enable(
        detail=1,
        bevel=0.0,
        sharp_angle=46.0,
        ao_strength=0.46,
        ao_reach=0.30,
        edge=0.0,
        bake_keep=(common.rgba(LIVE_MINT)[:3], common.rgba(ANCIENT_LIME)[:3]),
    )
    root = common.empty("BrindleScrap")
    p = Part("ScrapChunk")

    # 1. Stepped dark stoneware plinth (12T) + chunky beveled petrol-jade lower masonry cube (28T)
    p.box("field", (0.44, 0.44, 0.056), loc=(0.0, 0.0, -0.272), color=JADE_DARK)
    p.prism("field", _chamfer_oct(0.292, 0.082), 0.240,
            matrix=common.mtx((0.0, 0.0, -0.132)), color=JADE_BASE,
            side_slot="field", side_color=JADE_BASE)

    # 2. Tight recessed glowing equatorial fissure wrapping all 4 sides (28T + 12T)
    p.prism("field", _chamfer_oct(0.264, 0.072), 0.082,
            matrix=common.mtx((0.0, 0.0, 0.028)), color=LIVE_MINT,
            side_slot="field", side_color=LIVE_MINT)
    # Recessed vivid #9DFF3C inner energy core peeking narrowly under the front lid lip
    p.box("field", (0.30, 0.30, 0.048), loc=(0.018, 0.0, 0.062), color=ANCIENT_LIME)

    # 3. Subtly cantilevered beveled stoneware lid (ajar 5.5 deg — tight glowing fissure, NOT a gaping mouth!)
    lid_m = (
        Matrix.Translation((-0.010, 0.005, 0.132))
        @ Matrix.Rotation(math.radians(5.5), 4, "Y")
        @ Matrix.Rotation(math.radians(-2.5), 4, "Z")
    )
    p.prism("field", _chamfer_oct(0.288, 0.080), 0.105, matrix=lid_m, color=JADE_LID)
    # Stepped carved masonry crown slab (28T) + incised top seam channel (12T)
    p.prism("field", _chamfer_oct(0.222, 0.062), 0.036,
            matrix=lid_m @ Matrix.Translation((0.0, 0.0, 0.064)), color=JADE_CHIP,
            side_slot="field", side_color=JADE_DARK)
    p.box("field", (0.21, 0.032, 0.018),
          loc=(-0.010, 0.005, 0.215), rot=(0.0, math.radians(5.5), math.radians(-2.5)), color=JADE_DARK)

    # 4. Flush integrated carved petrol-stone rear keystone spine (12T, ZERO protruding black slab!)
    p.box("field", (0.068, 0.19, 0.21), loc=(-0.258, 0.0, 0.022), color=JADE_MID)

    # 5. Deeply framed dark basalt-slate hexagonal side keystones nestled inside carved bevel pockets (+/-Y)
    for sy in (-1.0, 1.0):
        # Dark carved recess socket backing (12T) + raised basalt hex keystone (20T)
        p.box("field", (0.22, 0.024, 0.175), loc=(0.0, sy * 0.282, -0.118), color=JADE_DARK)
        key_m = Matrix.Translation((0.0, sy * 0.294, -0.118)) @ Matrix.Rotation(math.pi / 2.0, 4, "X")
        p.prism("field", _hex_pts(0.098, 0.078), 0.024, matrix=key_m, color=BASALT_KEY,
                side_slot="field", side_color=JADE_DARK)

    # 6. Hovering beveled octagonal petrol-jade relic puck with bright mint edge bevel (28T)!
    puck_m = (
        Matrix.Translation((0.185, 0.130, 0.278))
        @ Matrix.Rotation(math.radians(16.0), 4, "X")
        @ Matrix.Rotation(math.radians(24.0), 4, "Z")
    )
    p.prism("field", _chamfer_oct(0.088, 0.028), 0.040, matrix=puck_m,
            color=JADE_MID, side_slot="field", side_color=LIVE_MINT)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    obj = p.to_object(parent=root)
    _add_box_uv(obj, scale=1.6)

    tris = common.tris(obj)
    verts = len(obj.data.vertices)
    lo = [min(v.co[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in obj.data.vertices) for i in range(3)]
    print(f"BOSS_PICKUP {tris}T {verts}V 1D bounds=({lo[0]:.3f}..{hi[0]:.3f}, {lo[1]:.3f}..{hi[1]:.3f}, {lo[2]:.3f}..{hi[2]:.3f})")
    assert tris <= 270, f"boss_pickup exceeds 270T budget: {tris}"
    assert verts <= 610, f"boss_pickup exceeds 610V budget: {verts}"
    assert all(abs(c) <= 0.350 for v in obj.data.vertices for c in v.co), f"boss_pickup exceeds 0.7m cube: {lo}..{hi}"
    return root


if __name__ == "__main__":
    root = build()
    path = common.args()["out"] or os.path.join(common.MODELS, "bosses", "boss_pickup.glb")
    common.export(root, path)
    print("PICKUP TRIS", common.tri_total(root), "DRAWS", 1)
