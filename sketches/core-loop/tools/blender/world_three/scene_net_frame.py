"""World 3 scene: w3_net_frame (leaning net menders' frame at Loom deck).

Leaning timber frame on two braced rear props holding a torn piece of the
Islands catch net halfway mended with lighter raw-linen twine (no red, no
mint). A wooden netting needle stays stuck in the last unfinished mesh.
Beside it: a low 0.38 m mender's stool with a coil of twine, an empty spot
beside it, a row of wooden barrel floats (`Hit_floats`), and a steady warm
amber storm lantern hanging on the post.

Node contract:
  - Base       (ash_spar, ash_beam, canvas)
  - Lamp       (lamp — steady amber storm lantern flame, never red)
  - Hit_frame  (tarred_rope — half-mended net + needle, pivot on top beam axis X)
  - Hit_floats (ash_beam — five wooden barrel floats on cord, pivot axis X)

Outputs:
  assets/models/world_three/w3_net_frame.glb
  assets/models/world_three/w3_net_frame_lod1.glb
  assets/models/world_three/w3_net_frame_lod2.glb
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402

C_OLD_HEMP = (0.58, 0.50, 0.39)      # aged weathered catch net cord
C_RAW_LINEN = (0.94, 0.87, 0.74)     # lighter mended patch & needle twine (no red/mint)
C_NEEDLE = (0.86, 0.79, 0.65)        # carved pale ash netting needle
C_FLOAT_A = (0.74, 0.66, 0.54)       # weathered wooden drum float
C_FLOAT_B = (0.62, 0.55, 0.45)       # darker worn float
C_IRON_DARK = (0.20, 0.21, 0.22)     # lantern cage & hooks

FRAME_PIVOT = (0.0, 3.46, -0.44)
FLOATS_PIVOT = (-1.18, 0.14, 0.62)


def _add_leaning_frame(p, lamp_p):
    """4.2 m wide leaning timber frame on two braced rear props, seated down to y=-0.18 m."""
    # Two stout front posts leaning slightly backward (-Z) from z=0.14 to z=-0.46 at y=3.54
    for sx in (-1.92, 1.92):
        # Sill foot pad seated to y=-0.18 m
        cbox(p, "ash_beam", (0.44, 0.24, 0.66), (sx, -0.06, 0.14), w3.C_HD_WOOD_DK, ch=0.02)
        gbeam(p, "ash_spar", (sx, -0.02, 0.14), (sx, 3.56, -0.46), 0.125, w3.C_HD_WOOD)
        # Rear raking prop strut bracing the lean down to z=-1.75 m
        cbox(p, "ash_beam", (0.40, 0.24, 0.54), (sx, -0.06, -1.72), w3.C_HD_WOOD_DK, ch=0.02)
        gbeam(p, "ash_spar", (sx, -0.02, -1.72), (sx, 3.16, -0.42), 0.105, w3.C_HD_WOOD_DK)
        # Low horizontal cross-tie connecting post foot to rear prop foot
        gbeam(p, "ash_beam", (sx, 0.28, 0.10), (sx, 0.28, -1.56), 0.08, w3.C_HD_WOOD_DK)
        # Corner knee brace near top beam
        sgn = -1.0 if sx > 0 else 1.0
        gbeam(p, "ash_beam", (sx, 2.86, -0.34), (sx + sgn * 0.58, 3.44, -0.44), 0.072, w3.C_HD_WOOD_DK)
        # Wooden pegs holding the top joint
        cbox(p, "ash_beam", (0.10, 0.10, 0.38), (sx, 3.48, -0.45), w3.C_HD_WOOD_NEW, ch=0.01)

    # Heavy horizontal top crossbar (extends slightly past posts like real drying racks)
    cbox(p, "ash_beam", (4.58, 0.22, 0.22), (0.0, 3.54, -0.46), w3.C_HD_WOOD_LT, ch=0.024)

    # Hanging wooden peg + storm lantern on the right post (+X) facing the player (-Z / +Z)
    lx, ly, lz = 1.92, 1.88, 0.24
    gbeam(p, "ash_beam", (1.92, 1.96, -0.14), (lx, ly + 0.12, lz), 0.04, w3.C_HD_WOOD_NEW)
    # Lantern hood, base, and four wire guard bars
    gcyl(p, "canvas", 0.11, 0.04, 0.08, segs=8, at=(lx, ly + 0.04, lz), color=C_IRON_DARK)
    gcyl(p, "canvas", 0.095, 0.095, 0.05, segs=8, at=(lx, ly - 0.22, lz), color=C_IRON_DARK)
    for k in range(4):
        a = k * math.pi * 0.5 + 0.4
        ox, oz = math.cos(a) * 0.085, math.sin(a) * 0.085
        gbeam(p, "canvas", (lx + ox, ly - 0.20, lz + oz), (lx + ox, ly + 0.02, lz + oz), 0.014, C_IRON_DARK)
    # Warm steady amber flame core on dedicated Lamp node (never red!)
    gcyl(lamp_p, "lamp", 0.052, 0.045, 0.16, segs=8, at=(lx, ly - 0.09, lz), color=(0.98, 0.72, 0.28))


def _add_mender_spot(p):
    """Low stool with wound raw-linen twine coil + empty space beside it + one spare float."""
    # Low 3-legged mender's stool (0.38 m high — real size!) beside right post (+X, front)
    sx, sz = 1.24, 0.78
    gcyl(p, "ash_beam", 0.23, 0.22, 0.06, segs=10, at=(sx, 0.36, sz), color=w3.C_HD_WOOD_LT)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.25
        gbeam(p, "ash_spar", (sx + math.cos(a) * 0.18, -0.18, sz + math.sin(a) * 0.18),
              (sx + math.cos(a) * 0.12, 0.34, sz + math.sin(a) * 0.12), 0.032, w3.C_HD_WOOD_DK)
    # Coil of light raw-linen mending twine resting squarely on the stool top
    w3.rope_coil(p, "canvas", (sx - 0.02, 0.46, sz + 0.01), r_major=0.11, r_tube=0.032, turns=3, axis="y", color=C_RAW_LINEN)
    # One spare worn wooden float resting on the ground near the stool (seated to -0.18 m for L35)
    gcyl(p, "ash_beam", 0.11, 0.11, 0.24, segs=10, at=(0.56, -0.07, 0.88),
         rot=(0, math.pi / 2, 0.35), color=C_FLOAT_B)
    # Short rope tether securing Hit_floats near the left post
    w3.rope_poly(p, "canvas", [
        (-1.92, 0.46, 0.10),
        (-1.72, 0.22, 0.36),
        (-1.46, 0.08, 0.56),
    ], r=0.028, segs=5, color=C_OLD_HEMP)


def _add_hit_frame(parent, detail=True):
    """Torn piece of catch net (1-2 old meshes) half-mended in raw linen + netting needle."""
    nf = Part("Hit_frame")
    # Slung border rope hanging along the top beam
    seg_x = [-1.62, -1.08, -0.54, 0.0, 0.54, 1.08, 1.62]
    w3.rope_poly(nf, "tarred_rope", [(x, 3.44, -0.44) for x in seg_x], r=0.068, segs=6, color=C_OLD_HEMP)
    # Loop ties attaching net border over the crossbar
    for x in (-1.50, -0.75, 0.0, 0.75, 1.50):
        ring_g(nf, "tarred_rope", 0.11, 0.15, 0.045, segs=8, at=(x, 3.52, -0.46),
               rot=(0, math.pi / 2, 0), color=C_OLD_HEMP)

    # LEFT HALF (x = -1.55 .. 0.05): torn big old-net meshes (~2 wide panels, weathered dark hemp)
    old_nodes = [
        (-1.55, 3.40), (-0.75, 3.40), (0.05, 3.40),
        (-1.42, 2.38), (-0.68, 2.28), (0.06, 2.32),
        (-1.32, 1.24), (-0.62, 1.18),
    ]
    old_edges = [
        (0, 3), (3, 6), (1, 4), (4, 7), (2, 5),
        (3, 4), (4, 5), (6, 7), (0, 4), (1, 3), (1, 5), (2, 4),
    ]
    for i0, i1 in old_edges:
        x0, y0 = old_nodes[i0]
        x1, y1 = old_nodes[i1]
        # Slight drape forward (+Z) near the bottom
        z0 = -0.42 + (3.40 - y0) * 0.14
        z1 = -0.42 + (3.40 - y1) * 0.14
        w3.rope_poly(nf, "tarred_rope", [(x0, y0, z0), (x1, y1, z1)], r=0.052, segs=5, color=C_OLD_HEMP)
    # Ragged loose torn cord tails hanging open below the tear
    for tx, ty, drop in ((-1.32, 1.24, 0.62), (-0.62, 1.18, 0.78), (0.06, 2.32, 0.56)):
        tz = -0.42 + (3.40 - ty) * 0.14
        w3.rope_poly(nf, "tarred_rope", [
            (tx, ty, tz),
            (tx + 0.08, ty - drop * 0.5, tz + 0.10),
            (tx - 0.04, ty - drop, tz + 0.18),
        ], r=0.044, segs=5, color=C_OLD_HEMP)

    # RIGHT HALF (x = 0.05 .. 1.55): finer tighter RAW LINEN mended patch (no red, no mint!)
    cols = 4
    rows = 4
    for r in range(rows):
        for c in range(cols):
            x0 = 0.08 + c * 0.36
            x1 = x0 + 0.36
            y0 = 3.38 - r * 0.52
            y1 = y0 - 0.52
            # Leave bottom-left corner open so it reads HALF-DONE!
            if r >= 2 and c == 0:
                continue
            z0 = -0.40 + (3.40 - y0) * 0.14
            z1 = -0.40 + (3.40 - y1) * 0.14
            # Diamond lacing
            w3.rope_poly(nf, "tarred_rope", [(x0, y0, z0), (x1, y1, z1)], r=0.032, segs=5, color=C_RAW_LINEN)
            w3.rope_poly(nf, "tarred_rope", [(x1, y0, z0), (x0, y1, z1)], r=0.032, segs=5, color=C_RAW_LINEN)
            if c == cols - 1 or r == 0:
                w3.rope_poly(nf, "tarred_rope", [(x0, y0, z0), (x1, y0, z0)], r=0.034, segs=5, color=C_RAW_LINEN)

    if detail:
        # Carved pale ash wooden netting needle piercing the last unfinished mesh crossing!
        nx, ny = 0.22, 2.08
        nz = -0.40 + (3.40 - ny) * 0.14 + 0.02
        gbeam(nf, "tarred_rope", (nx - 0.16, ny - 0.14, nz + 0.07), (nx + 0.24, ny + 0.16, nz - 0.05), 0.036, C_NEEDLE)
        # Trailing mending twine hanging down from the needle eye
        w3.rope_poly(nf, "tarred_rope", [
            (nx - 0.14, ny - 0.12, nz + 0.07),
            (nx - 0.10, ny - 0.50, nz + 0.15),
            (nx - 0.02, ny - 0.88, nz + 0.22),
        ], r=0.022, segs=5, color=C_RAW_LINEN)

    w3.finish_pivot(nf, FRAME_PIVOT, parent=parent, weather=False)


def _add_hit_floats(parent):
    """Five weathered wooden barrel floats on the deck near the left post, pivoted on axis X."""
    fl = Part("Hit_floats")
    specs = [
        (-1.52, 0.56, 0.05),
        (-1.32, 0.72, -0.12),
        (-1.12, 0.54, 0.18),
        (-0.92, 0.68, -0.08),
        (-0.74, 0.56, 0.22),
    ]
    for i, (fx, fz, yaw) in enumerate(specs):
        col = C_FLOAT_A if i % 2 == 0 else C_FLOAT_B
        # Grounded solidly down to y = -0.14 m inside deck slope
        gcyl(fl, "ash_beam", 0.13, 0.13, 0.30, segs=10, at=(fx, 0.01, fz),
             rot=(0, math.pi / 2, yaw), color=col)
    w3.finish_pivot(fl, FLOATS_PIVOT, parent=parent)


def build(detail=True):
    w3.setup_w3_slots()
    root = common.empty("w3_net_frame")
    base = Part("Base")
    lamp_p = Part("Lamp")
    _add_leaning_frame(base, lamp_p)
    _add_mender_spot(base)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (1.92, 1.79, 0.24), parent=root, weather=False)
    _add_hit_frame(root, detail=detail)
    _add_hit_floats(root)
    return root


def _export_dec(root, out_name, ratio, max_tris):
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name != "Base":
            continue
        mod = o.modifiers.new("LODDec", "DECIMATE")
        mod.ratio = ratio
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return w3.export_w3(root, "w3_net_frame", max_tris=max_tris, max_draws=6, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_net_frame", max_tris=12000, max_draws=6)
    _export_dec(near_root, "w3_net_frame_lod1", ratio=0.52, max_tris=7000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_net_frame_lod2", ratio=0.40, max_tris=4000)


if __name__ == "__main__":
    main()
