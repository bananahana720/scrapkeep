"""World 3 scene: w3_lightning_hut (low squat 3.0 x 2.5 m hut on unequal pegged posts).

Low squat granite-and-timber keeper's hut perched on the sloped grey sailcloth
terrace south of Needle Yard in the Crown. Because the ground is tilted cloth,
the level floor deck stands on short lashed-and-pegged timber posts of unequal
length with diagonal cross-braces and two timber steps up to the doorway.
A single steady amber oil lamp burns behind a horn/linen pane beside the door
(the only warm light in the deep shade there; never red). One bent burnt-black
iron lightning rod rises off the low sod roof (distinct from the tall thin
needles to the right), its down-cable running over two glazed ceramic insulators
through the wall.

Node contract:
  - Base       (ash_spar, ash_beam, canvas)
  - Lamp       (lamp — steady amber oil lamp behind horn/linen pane)
  - Hit_bell   (cast_bronze) -> pivot at bell hook (-0.78, 1.56, 1.38), axis X
  - Hit_spool  (cast_bronze) -> pivot at spool axle (0.98, 0.80, 1.62), axis X

Outputs:
  assets/models/world_three/w3_lightning_hut.glb
  assets/models/world_three/w3_lightning_hut_lod1.glb
  assets/models/world_three/w3_lightning_hut_lod2.glb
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

C_GRANITE_A = (0.64, 0.63, 0.61)     # pale weathered granite block
C_GRANITE_B = (0.50, 0.49, 0.48)     # darker granite block
C_GRANITE_DK = (0.34, 0.34, 0.33)    # recessed dry joints
C_SOD_TOP = (0.36, 0.40, 0.25)       # mossy mountain turf roof
C_SOD_EDGE = (0.29, 0.28, 0.20)      # overhanging dry peat rim
C_IRON_BURNT = (0.14, 0.14, 0.15)    # charred bent lightning rod & straps
C_INSULATOR = (0.48, 0.34, 0.22)     # glazed brown ceramic insulator
C_BRASS = (0.86, 0.72, 0.38)         # bell, spark balls, jar caps
C_COPPER = (0.78, 0.44, 0.28)        # copper wire spool
C_GLASS = (0.78, 0.84, 0.82)         # cloudy thick glass jar
C_RUBBER = (0.15, 0.15, 0.16)        # thick matte rubber boots
C_GLOVE = (0.52, 0.42, 0.31)         # single work glove on a nail
C_HEMP = (0.90, 0.81, 0.64)          # warm straw hemp lashings & bell cord

BELL_PIVOT = (-0.78, 1.56, 1.38)
SPOOL_PIVOT = (0.98, 0.80, 1.62)


def _add_post_platform_and_steps(p):
    """Level timber deck on short unequal-length lashed-and-pegged posts (tilted cloth)."""
    # Heavy level plank platform deck (top at y = +0.10 m) covering hut + front bench/steps
    cbox(p, "ash_beam", (3.56, 0.16, 3.68), (0.0, 0.02, 0.28), w3.C_HD_WOOD_LT, ch=0.022)
    # Two outer girder beams running along X and Z under the deck
    for sz in (-1.38, 1.94):
        cbox(p, "ash_beam", (3.52, 0.18, 0.18), (0.0, -0.10, sz), w3.C_HD_WOOD_DK, ch=0.018)
    for sx in (-1.62, 0.0, 1.62):
        cbox(p, "ash_beam", (0.18, 0.18, 3.56), (sx, -0.10, 0.28), w3.C_HD_WOOD_DK, ch=0.018)

    # Six short unequal-length timber posts seated deeply into the 1-in-5 sloped canvas
    # Local +X faces up-slope; +Z faces toward (0, -300) slightly down-slope
    post_specs = [
        (-1.60, -1.36, -1.52),
        (0.0,   -1.36, -1.52),
        (1.60,  -1.36, -1.52),
        (-1.60,  1.88, -1.52),
        (0.0,    1.88, -1.52),
        (1.60,   1.88, -1.52),
    ]
    for px, pz, bot_y in post_specs:
        h = 0.02 - bot_y
        cbox(p, "ash_spar", (0.20, h, 0.20), (px, bot_y + h * 0.5, pz), w3.C_HD_WOOD, ch=0.02)
        # Foot collar sits near cloth contact level (-1.15..-0.55) so unequal lengths read clearly
        pad_y = -1.10 if px < -0.5 else (-0.82 if px < 0.5 else -0.56)
        cbox(p, "ash_beam", (0.40, 0.09, 0.40), (px, pad_y, pz), w3.C_HD_WOOD_DK, ch=0.015)
        # Hemp lashing wraps binding each post head under the girder
        ring_g(p, "canvas", 0.11, 0.15, 0.08, segs=8, at=(px, -0.18, pz), color=C_HEMP)
        ring_g(p, "canvas", 0.11, 0.15, 0.06, segs=8, at=(px, -0.28, pz), color=C_HEMP)

    # Diagonal cross-braces between front and side posts
    gbeam(p, "ash_beam", (-1.56, -0.96, 1.88), (-0.04, -0.16, 1.88), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (0.04, -0.86, 1.88), (1.56, -0.16, 1.88), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (-1.60, -0.96, -1.32), (-1.60, -0.16, 1.84), 0.075, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (1.60, -0.64, -1.32), (1.60, -0.16, 1.84), 0.075, w3.C_HD_WOOD_DK)

    # Two sturdy timber steps leading up to the front deck edge (+Z face), legs grounded deep
    for step_i, (sy, sz, s_bot) in enumerate(((-0.24, 2.34, -1.52), (-0.54, 2.74, -1.52))):
        cbox(p, "ash_beam", (1.16, 0.08, 0.34), (0.0, sy, sz), w3.C_HD_WOOD_LT, ch=0.015)
        for sx in (-0.48, 0.48):
            sh = sy - s_bot
            cbox(p, "ash_spar", (0.12, sh, 0.12), (sx, s_bot + sh * 0.5, sz), w3.C_HD_WOOD_DK, ch=0.012)


def _add_walls_door_and_window(p, lamp_p):
    """Low squat 3.0 x 2.5 m dry-stone walls with recessed door, ajar plank leaf, and warm horn window."""
    # Solid inner wall shell up to y = 1.92 m, plus closed gable triangles!
    cbox(p, "canvas", (0.34, 1.86, 2.48), (-1.33, 1.01, 0.0), C_GRANITE_DK, ch=0.025)
    cbox(p, "canvas", (0.34, 1.86, 2.48), (1.33, 1.01, 0.0), C_GRANITE_DK, ch=0.025)
    cbox(p, "canvas", (3.00, 1.86, 0.34), (0.0, 1.01, -1.08), C_GRANITE_DK, ch=0.025)
    cbox(p, "canvas", (1.06, 1.86, 0.34), (-0.97, 1.01, 1.08), C_GRANITE_DK, ch=0.025)
    cbox(p, "canvas", (1.06, 1.86, 0.34), (0.97, 1.01, 1.08), C_GRANITE_DK, ch=0.025)
    # Crisp triangular stone gable prisms under roof pitch (replaces stepped boxes!)
    from _camp_w3_common import g as to_b
    for gz_mid in (-1.08, 1.08):
        z0, z1 = gz_mid - 0.18, gz_mid + 0.18
        vf = [
            p.bm.verts.new(to_b(-1.54, 1.88, z1)),
            p.bm.verts.new(to_b(1.54, 1.88, z1)),
            p.bm.verts.new(to_b(0.0, 2.40, z1)),
        ]
        vb = [
            p.bm.verts.new(to_b(-1.54, 1.88, z0)),
            p.bm.verts.new(to_b(1.54, 1.88, z0)),
            p.bm.verts.new(to_b(0.0, 2.40, z0)),
        ]
        gfaces = [
            p.bm.faces.new((vf[0], vf[1], vf[2])),
            p.bm.faces.new((vb[2], vb[1], vb[0])),
            p.bm.faces.new((vf[0], vb[0], vb[1], vf[1])),
            p.bm.faces.new((vf[1], vb[1], vb[2], vf[2])),
            p.bm.faces.new((vf[2], vb[2], vb[0], vf[0])),
        ]
        p.paint(gfaces, "canvas", C_GRANITE_DK)
    # Gable barge-board rafters under the roof eaves overhang
    for gz in (-1.36, 1.36):
        gbeam(p, "ash_beam", (-1.72, 1.90, gz), (0.0, 2.42, gz), 0.065, w3.C_HD_WOOD_DK)
        gbeam(p, "ash_beam", (1.72, 1.90, gz), (0.0, 2.42, gz), 0.065, w3.C_HD_WOOD_DK)

    # Thick flat granite door lintel
    cbox(p, "canvas", (1.38, 0.26, 0.42), (0.0, 1.76, 1.08), C_GRANITE_A, ch=0.03)
    # Dark interior backing inside doorway
    cbox(p, "canvas", (0.86, 1.62, 0.12), (0.0, 0.88, 0.72), (0.14, 0.13, 0.12), ch=0.01)

    # Outer coursed granite blocks for real dry-stone relief
    for ci in range(5):
        cy = 0.28 + ci * 0.34
        for i in range(5):
            bx = -1.20 + i * 0.60 + (0.10 if ci % 2 else -0.06)
            bx = max(-1.26, min(1.26, bx))
            cbox(p, "canvas", (0.56, 0.31, 0.18), (bx, cy, -1.24),
                 C_GRANITE_A if (i + ci) % 2 == 0 else C_GRANITE_B, ch=0.026)
        for sx in (-1.48, 1.48):
            for i in range(4):
                bz = -0.92 + i * 0.62 + (0.09 if ci % 2 else -0.05)
                bz = max(-0.98, min(0.98, bz))
                cbox(p, "canvas", (0.18, 0.31, 0.58), (sx, cy, bz),
                     C_GRANITE_B if (i + ci) % 2 == 0 else C_GRANITE_A, ch=0.026)
        if ci < 4:
            for fx in (-1.18, -0.74, 0.74, 1.18):
                # Skip right-hand middle block for the warm amber horn/linen window pane!
                if fx > 0.6 and ci == 2:
                    continue
                cbox(p, "canvas", (0.40, 0.31, 0.18), (fx, cy, 1.24),
                     C_GRANITE_A if (int(fx * 3) + ci) % 2 == 0 else C_GRANITE_B, ch=0.026)

    # Heavy weathered plank door set slightly ajar
    cbox(p, "ash_beam", (0.78, 1.56, 0.08), (-0.06, 0.86, 0.92), w3.C_HD_WOOD_DK, ch=0.015, rot=(0, 0, -0.22))
    cbox(p, "ash_beam", (0.74, 0.10, 0.10), (-0.06, 1.28, 0.96), w3.C_HD_WOOD, ch=0.01, rot=(0, 0, -0.22))
    cbox(p, "ash_beam", (0.74, 0.10, 0.10), (-0.06, 0.44, 0.96), w3.C_HD_WOOD, ch=0.01, rot=(0, 0, -0.22))

    # Small recessed amber oil-lamp window behind a linen/horn pane (+Z right of door, never red!)
    wx, wy, wz = 0.96, 1.12, 1.24
    cbox(p, "ash_beam", (0.58, 0.08, 0.16), (wx, wy + 0.24, wz + 0.04), w3.C_HD_WOOD_DK, ch=0.01)
    cbox(p, "ash_beam", (0.58, 0.08, 0.16), (wx, wy - 0.24, wz + 0.04), w3.C_HD_WOOD_DK, ch=0.01)
    cbox(p, "ash_spar", (0.08, 0.48, 0.16), (wx - 0.26, wy, wz + 0.04), w3.C_HD_WOOD_DK, ch=0.01)
    cbox(p, "ash_spar", (0.08, 0.48, 0.16), (wx + 0.26, wy, wz + 0.04), w3.C_HD_WOOD_DK, ch=0.01)
    # Warm steady amber glowing pane on dedicated Lamp node
    cbox(lamp_p, "lamp", (0.44, 0.40, 0.06), (wx, wy, wz + 0.05), (0.98, 0.72, 0.28), ch=0.008)
    # Matching tiny steady side lantern pane facing -X (seen immediately approaching from the line!)
    cbox(p, "ash_beam", (0.14, 0.07, 0.40), (-1.50, 1.24, 0.44), w3.C_HD_WOOD_DK, ch=0.01)
    cbox(p, "ash_beam", (0.14, 0.07, 0.40), (-1.50, 0.88, 0.44), w3.C_HD_WOOD_DK, ch=0.01)
    cbox(lamp_p, "lamp", (0.06, 0.30, 0.32), (-1.50, 1.06, 0.44), (0.98, 0.72, 0.28), ch=0.006)


def _add_sod_roof_and_bent_rod(p):
    """Low squat mossy sod roof + ONE bent burnt-black lightning rod (distinct from tall needles)."""
    for sx in (-1.66, 1.66):
        gcyl(p, "ash_beam", 0.09, 0.09, 2.98, segs=8, at=(sx, 1.90, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_HD_WOOD_DK)
    for sz in (-1.40, 1.40):
        gcyl(p, "ash_beam", 0.08, 0.08, 3.30, segs=8, at=(0.0, 1.88, sz), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)
    cbox(p, "canvas", (3.38, 0.22, 2.90), (0.0, 1.96, 0.0), C_SOD_EDGE, ch=0.06)
    for sx in (-1.0, 1.0):
        x_e = sx * 1.76
        if sx < 0:
            p00, p10, p11, p01 = (x_e, 1.92, -1.48), (0.0, 2.40, -1.48), (0.0, 2.40, 1.48), (x_e, 1.92, 1.48)
        else:
            p00, p10, p11, p01 = (0.0, 2.40, -1.48), (x_e, 1.92, -1.48), (x_e, 1.92, 1.48), (0.0, 2.40, 1.48)
        w3.canvas_sheet(p, "canvas", p00, p10, p11, p01, thick=0.22, sag=-0.09, nx=4, nz=4,
                        stripe_v=None, color=C_SOD_TOP, sag_dir=(0, -1, 0))
    # Low stone chimney stub
    cbox(p, "canvas", (0.48, 0.62, 0.48), (-0.78, 2.40, -0.58), C_GRANITE_B, ch=0.03)
    cbox(p, "canvas", (0.58, 0.10, 0.58), (-0.78, 2.74, -0.58), C_GRANITE_A, ch=0.02)

    # ONE thick bent burnt-black lightning rod rising off the roof ridge (NOT tall/straight like needles!)
    cbox(p, "canvas", (0.44, 0.22, 0.44), (0.52, 2.34, 0.18), C_IRON_BURNT, ch=0.03)
    rod_pts = [
        (0.52, 2.38, 0.18),
        (0.54, 3.18, 0.18),
        (0.68, 3.68, 0.22),
        (1.26, 4.18, 0.30),
        (1.52, 4.86, 0.34),
    ]
    w3.rope_poly(p, "canvas", rod_pts, r=0.062, segs=7, color=C_IRON_BURNT)
    # Two ribbed brown glazed ceramic insulators on the +X wall carrying the down-cable inside
    for iy, iz in ((1.62, 0.18), (1.36, -0.18)):
        gcyl(p, "canvas", 0.065, 0.065, 0.14, segs=8, at=(1.58, iy, iz), rot=(0, math.pi / 2, 0), color=C_INSULATOR)
        ring_g(p, "canvas", 0.05, 0.095, 0.04, segs=8, at=(1.60, iy, iz), rot=(0, math.pi / 2, 0), color=C_INSULATOR)
    w3.rope_poly(p, "canvas", [
        (0.62, 2.78, 0.18),
        (1.76, 2.10, 0.22),
        (1.66, 1.64, 0.18),
        (1.66, 1.38, -0.18),
        (1.42, 1.26, -0.18),
    ], r=0.024, segs=5, color=C_IRON_BURNT)


def _add_front_bench_and_props(p, detail=True):
    """Bench out front with glass jars, brass caps, rubber boots, glove on nail, spark balls."""
    bx, bz = 0.98, 1.62
    cbox(p, "ash_beam", (1.48, 0.07, 0.42), (bx, 0.48, bz), w3.C_HD_WOOD_LT, ch=0.014)
    for lx in (-0.56, 0.56):
        cbox(p, "ash_spar", (0.10, 0.40, 0.34), (bx + lx, 0.28, bz), w3.C_HD_WOOD_DK, ch=0.012)
    for sx in (-0.18, 0.18):
        cbox(p, "ash_spar", (0.06, 0.34, 0.14), (SPOOL_PIVOT[0] + sx, 0.66, SPOOL_PIVOT[2]), w3.C_HD_WOOD_DK, ch=0.01)

    bx_w, by_w, bz_w = BELL_PIVOT
    gbeam(p, "ash_beam", (bx_w, by_w + 0.12, 1.22), (bx_w, by_w + 0.12, bz_w + 0.08), 0.035, w3.C_HD_WOOD_DK)
    gbeam(p, "canvas", (bx_w, by_w + 0.12, bz_w), (bx_w, by_w, bz_w), 0.018, C_HEMP)

    if not detail:
        return

    for jx, jz, jh, jr in (
        (bx - 0.52, bz - 0.05, 0.24, 0.068),
        (bx - 0.34, bz + 0.06, 0.20, 0.058),
        (bx - 0.46, bz + 0.09, 0.27, 0.062),
    ):
        gcyl(p, "canvas", jr, jr, jh, segs=10, at=(jx, 0.51 + jh * 0.5, jz), color=C_GLASS)
        gcyl(p, "canvas", jr * 0.82, jr * 0.82, 0.045, segs=10, at=(jx, 0.51 + jh + 0.02, jz), color=C_BRASS)

    for rx_off, ryaw in ((-1.10, 0.12), (-0.90, -0.06)):
        cbox(p, "canvas", (0.12, 0.10, 0.28), (rx_off, 0.14, 1.56), C_RUBBER, ch=0.02, rot=(0, 0, ryaw))
        gcyl(p, "canvas", 0.065, 0.072, 0.28, segs=8, at=(rx_off, 0.30, 1.48), color=C_RUBBER)

    # One glove on a nail cleanly separated from the spark balls
    gbeam(p, "canvas", (-0.54, 1.18, 1.24), (-0.54, 1.20, 1.36), 0.016, C_IRON_BURNT)
    cbox(p, "canvas", (0.13, 0.22, 0.05), (-0.54, 1.06, 1.34), C_GLOVE, ch=0.016)
    cbox(p, "canvas", (0.05, 0.09, 0.04), (-0.45, 1.08, 1.34), C_GLOVE, ch=0.012, rot=(0, 0, 0.4))

    for sx in (-0.22, 0.22):
        gbeam(p, "canvas", (bx_w + sx, by_w - 0.14, 1.22), (bx_w + sx, by_w - 0.14, bz_w), 0.018, C_IRON_BURNT)
        gcyl(p, "canvas", 0.058, 0.058, 0.095, segs=10, at=(bx_w + sx, by_w - 0.14, bz_w), color=C_BRASS)


def _add_hit_bell(parent):
    """Small brass warning bell between the two spark-gap balls, pivoted on axis X."""
    bp = Part("Hit_bell")
    cx, cy, cz = BELL_PIVOT
    gcyl(bp, "cast_bronze", 0.135, 0.052, 0.20, segs=12, at=(cx, cy - 0.14, cz), color=C_BRASS)
    ring_g(bp, "cast_bronze", 0.105, 0.142, 0.03, segs=12, at=(cx, cy - 0.23, cz), color=C_BRASS)
    gcyl(bp, "cast_bronze", 0.032, 0.032, 0.06, segs=8, at=(cx, cy - 0.26, cz), color=C_IRON_BURNT)
    w3.finish_pivot(bp, BELL_PIVOT, parent=parent, weather=False)


def _add_hit_spool(parent):
    """Coiled copper wire spool on the front bench cradle, pivoted on axis X."""
    sp = Part("Hit_spool")
    cx, cy, cz = SPOOL_PIVOT
    for sx in (-0.14, 0.14):
        gcyl(sp, "cast_bronze", 0.21, 0.21, 0.032, segs=14, at=(cx + sx, cy, cz),
             rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)
    gcyl(sp, "cast_bronze", 0.155, 0.155, 0.25, segs=14, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_COPPER)
    gcyl(sp, "cast_bronze", 0.028, 0.028, 0.44, segs=8, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_IRON_BURNT)
    w3.finish_pivot(sp, SPOOL_PIVOT, parent=parent, weather=False)


def build(detail=True):
    w3.setup_w3_slots()
    root = common.empty("w3_lightning_hut")
    base = Part("Base")
    lamp_p = Part("Lamp")
    _add_post_platform_and_steps(base)
    _add_walls_door_and_window(base, lamp_p)
    _add_sod_roof_and_bent_rod(base)
    _add_front_bench_and_props(base, detail=detail)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.96, 1.12, 1.29), parent=root, weather=False)
    _add_hit_bell(root)
    _add_hit_spool(root)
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
    return w3.export_w3(root, "w3_lightning_hut", max_tris=max_tris, max_draws=6, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_lightning_hut", max_tris=12000, max_draws=6)
    _export_dec(near_root, "w3_lightning_hut_lod1", ratio=0.52, max_tris=7000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_lightning_hut_lod2", ratio=0.36, max_tris=4000)


if __name__ == "__main__":
    main()
