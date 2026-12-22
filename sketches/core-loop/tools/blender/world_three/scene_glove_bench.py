"""World 3 scene: w3_glove_bench (work bench with four pairs of gloves and one gap).

Five places in a row along a sturdy weathered ash bench (3.60 m x 0.86 m)
over the sloped sailcloth of the Needle Yard. Four pairs (~1.65x life size
so they read at 7 m from a rolling ball) sit with distinct wear:
  - Slot 0 (-1.26): very large heavy dark-oiled rigging gloves
  - Slot 1 (-0.63): empty gap with a cleaner pale outline of one pair in the dust
  - Slot 2 ( 0.00): pale raw-canvas gloves mended with dark contrasting cross-stitches
  - Slot 3 (+0.63): very small narrow undyed leather gloves
  - Slot 4 (+1.26): weathered leather gloves with burnt fingertips and soot mark

No card plaques, no text, no sign, no teal, no stripes, nothing glowing, no
collision. Ground-fitted legs, broad slope-aligned foot boards, and one
uphill storm tie rope are constructed at runtime via world3_scenes.gd.

Outputs:
  assets/models/world_three/w3_glove_bench.glb
  assets/models/world_three/w3_glove_bench_lod1.glb
  assets/models/world_three/w3_glove_bench_lod2.glb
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

C_BENCH_DUSTY = (0.60, 0.56, 0.50)     # dust-settled weathered ash top
C_BENCH_CLEAN = (0.97, 0.92, 0.82)     # clean bleached ash exposed where pair was lifted
C_BENCH_EDGE = (0.72, 0.67, 0.59)      # worn bench apron / rails
C_BENCH_POST = (0.66, 0.62, 0.55)      # darker end posts
C_GLOVE_LARGE = (0.44, 0.32, 0.22)     # heavy oiled saddle leather (very large)
C_GLOVE_LARGE_CUFF = (0.31, 0.23, 0.16)
C_GLOVE_MEND = (0.86, 0.80, 0.67)      # undyed raw canvas (mended pair)
C_GLOVE_THREAD = (0.19, 0.15, 0.12)    # bold dark contrasting mending stitches
C_GLOVE_SMALL = (0.78, 0.69, 0.56)     # soft undyed leather (very small pair)
C_GLOVE_BURN = (0.64, 0.53, 0.40)      # mid-tan leather (burnt fingertip pair)
C_CHAR = (0.10, 0.09, 0.09)            # charred fingertip + soot smudge
C_ROPE = (0.88, 0.79, 0.62)            # warm straw hemp coil hung on end rail


def _pt_rot(ox, oy, oz, lx, ly, lz, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    return (ox + lx * c + lz * s, oy + ly, oz - lx * s + lz * c)


def _add_glove(p, slot, cx, cy, cz, yaw, scale, col, cuff_col, handed=1.0,
               curl=0.14, mended=False, burnt_tips=False, detail=True):
    """Sculpted work glove resting flat on the bench (y = cy is plank top).

    handed = +1 for right hand (thumb on -X when pointing +Z), -1 for left hand.
    """
    s = scale * 1.65  # ~1.65x life size so pairs read clearly at 7 m

    def pt(lx, ly, lz):
        return _pt_rot(cx, cy, cz, lx * s * handed, ly * s, lz * s, yaw)

    # Flared gauntlet cuff resting along -Z
    p_c0 = pt(0.0, 0.022, -0.145)
    p_c1 = pt(0.0, 0.026, -0.055)
    gbeam(p, slot, p_c0, p_c1, 0.044 * s, cuff_col)
    if detail:
        # Slight wrist seam band
        gbeam(p, slot, pt(0.0, 0.027, -0.068), pt(0.0, 0.027, -0.048), 0.047 * s, cuff_col)

    # Broad padded palm
    cbox(p, slot, (0.094 * s, 0.036 * s, 0.112 * s),
         pt(0.0, 0.022, 0.005), col, ch=0.012 * s, rot=(0.0, 0.0, yaw))

    # Splayed thumb
    th_a = pt(-0.042, 0.022, -0.010)
    th_b = pt(-0.088, 0.026 + curl * 0.02, 0.044)
    gbeam(p, slot, th_a, th_b, 0.019 * s, col)

    # Four separate tapered fingers pointing toward +Z with slight natural curl
    f_specs = (
        (-0.032, 0.105, -0.08),   # index
        (-0.009, 0.118,  0.00),   # middle
        ( 0.015, 0.108,  0.06),   # ring
        ( 0.036, 0.084,  0.14),   # pinky
    )
    for fi, (fx, flen, spread) in enumerate(f_specs):
        fa = pt(fx, 0.022, 0.052)
        fb = pt(fx + spread * flen, 0.022 + curl * 0.035, 0.052 + flen * 0.96)
        tip_col = C_CHAR if (burnt_tips and fi in (0, 1)) else col
        mid = ((fa[0] + fb[0]) * 0.5, (fa[1] + fb[1]) * 0.5, (fa[2] + fb[2]) * 0.5)
        gbeam(p, slot, fa, mid, 0.0145 * s, col)
        gbeam(p, slot, mid, fb, 0.013 * s, tip_col)

    if mended and detail:
        # Contrasting dark cross-stitches sewn prominently across the palm and thumb seam
        for sz in (-0.018, 0.008, 0.032):
            gbeam(p, slot, pt(-0.036, 0.041, sz - 0.010), pt(0.036, 0.041, sz + 0.010), 0.006 * s, C_GLOVE_THREAD)
            gbeam(p, slot, pt(-0.036, 0.041, sz + 0.010), pt(0.036, 0.041, sz - 0.010), 0.006 * s, C_GLOVE_THREAD)
        gbeam(p, slot, pt(-0.056, 0.040, -0.004), pt(-0.024, 0.040, 0.030), 0.006 * s, C_GLOVE_THREAD)


def _add_dust_outline_pair(p, cx, cy, cz):
    """Crisp cleaner ash silhouette of one missing glove pair exposed in the dust."""
    s = 1.68
    for handed, dx, yaw in ((-1.0, -0.15, 0.06), (1.0, 0.15, -0.05)):
        gx, gz = cx + dx, cz + (0.015 if handed < 0 else -0.010)

        def pt(lx, ly, lz):
            return _pt_rot(gx, cy + 0.004, gz, lx * s * handed, ly, lz * s, yaw)

        # Clean flat cuff + palm + thumb + finger prints sitting slightly above plank top
        cbox(p, "ash_beam", (0.092 * s, 0.010, 0.118 * s), pt(0.0, 0.0, -0.095), C_BENCH_CLEAN, ch=0.002, rot=(0.0, 0.0, yaw))
        cbox(p, "ash_beam", (0.104 * s, 0.010, 0.122 * s), pt(0.0, 0.0, 0.006), C_BENCH_CLEAN, ch=0.002, rot=(0.0, 0.0, yaw))
        cbox(p, "ash_beam", (0.038 * s, 0.010, 0.080 * s), pt(-0.068, 0.0, 0.022), C_BENCH_CLEAN, ch=0.002, rot=(0.0, 0.0, yaw - 0.52 * handed))
        for fx, flen in ((-0.034, 0.104), (-0.010, 0.118), (0.014, 0.108), (0.036, 0.082)):
            cbox(p, "ash_beam", (0.024 * s, 0.010, flen * s), pt(fx, 0.0, 0.054 + flen * 0.45), C_BENCH_CLEAN, ch=0.002, rot=(0.0, 0.0, yaw))


def _add_bench(p, detail=True):
    """Sturdy 3.60 m ash crew bench with dusty plank top and low open drying rail."""
    # Two broad thick seat planks (top surface at y = +0.09)
    for pz in (-0.215, 0.215):
        cbox(p, "ash_beam", (3.60, 0.09, 0.40), (0.0, 0.045, pz), C_BENCH_DUSTY, ch=0.016)
    # Apron frame beams directly under the seat (legs attach below at runtime)
    for pz in (-0.34, 0.34):
        cbox(p, "ash_beam", (3.44, 0.14, 0.12), (0.0, -0.07, pz), C_BENCH_EDGE, ch=0.012)
    for px in (-1.56, 0.0, 1.56):
        cbox(p, "ash_beam", (0.14, 0.14, 0.72), (px, -0.07, 0.0), C_BENCH_EDGE, ch=0.012)

    # Low open back rail (~0.62 m above seat) so the outline reads as a bench at 30 m
    # and gives one stout uphill post for the storm rope.
    for px in (-1.62, 1.62):
        cbox(p, "ash_spar", (0.14, 0.68, 0.14), (px, 0.36, -0.35), C_BENCH_POST, ch=0.016)
    cbox(p, "ash_beam", (3.42, 0.09, 0.10), (0.0, 0.64, -0.35), C_BENCH_EDGE, ch=0.014)
    cbox(p, "ash_beam", (3.42, 0.06, 0.07), (0.0, 0.34, -0.35), C_BENCH_EDGE, ch=0.010)

    if detail:
        # Coiled straw hemp spare line draped casually over the right rail corner
        for r_off in (-0.04, 0.0, 0.04):
            ring_g(p, "canvas", 0.11, 0.145, 0.032, segs=12, at=(1.40 + r_off, 0.56, -0.35),
                   rot=(0, math.pi / 2, 0), color=C_ROPE)


def _add_five_slots(p, detail=True):
    """Five evenly spaced places along the bench: four distinct pairs, slot 1 empty."""
    top_y = 0.090
    slots_x = (-1.26, -0.63, 0.00, 0.63, 1.26)

    # Slot 0: VERY LARGE heavy oiled rigging gloves
    cx = slots_x[0]
    _add_glove(p, "canvas", cx - 0.16, top_y, 0.02, 0.08, 1.26, C_GLOVE_LARGE, C_GLOVE_LARGE_CUFF, handed=-1.0, curl=0.22, detail=detail)
    _add_glove(p, "canvas", cx + 0.16, top_y, -0.02, -0.10, 1.26, C_GLOVE_LARGE, C_GLOVE_LARGE_CUFF, handed=1.0, curl=0.14, detail=detail)

    # Slot 1: EMPTY GAP — cleaner pale outline of one missing pair in the dust!
    _add_dust_outline_pair(p, slots_x[1], top_y, 0.01)

    # Slot 2: MENDED pale raw-canvas gloves with bold dark cross-stitches
    cx = slots_x[2]
    _add_glove(p, "canvas", cx - 0.13, top_y, 0.00, -0.06, 1.00, C_GLOVE_MEND, C_BENCH_EDGE, handed=-1.0, curl=0.10, mended=True, detail=detail)
    _add_glove(p, "canvas", cx + 0.13, top_y, 0.03, 0.12, 1.00, C_GLOVE_MEND, C_BENCH_EDGE, handed=1.0, curl=0.18, mended=True, detail=detail)

    # Slot 3: VERY SMALL narrow undyed leather gloves
    cx = slots_x[3]
    _add_glove(p, "canvas", cx - 0.10, top_y, -0.03, 0.10, 0.72, C_GLOVE_SMALL, C_GLOVE_MEND, handed=-1.0, curl=0.08, detail=detail)
    _add_glove(p, "canvas", cx + 0.10, top_y, 0.01, -0.08, 0.72, C_GLOVE_SMALL, C_GLOVE_MEND, handed=1.0, curl=0.12, detail=detail)

    # Slot 4: BURNT FINGERTIPS (lightning yard) + subtle soot smudge under right fingertips
    cx = slots_x[4]
    _add_glove(p, "canvas", cx - 0.14, top_y, -0.01, -0.04, 1.04, C_GLOVE_BURN, C_GLOVE_LARGE_CUFF, handed=-1.0, curl=0.14, detail=detail)
    _add_glove(p, "canvas", cx + 0.14, top_y, 0.02, 0.14, 1.04, C_GLOVE_BURN, C_GLOVE_LARGE_CUFF, handed=1.0, curl=0.22, burnt_tips=True, detail=detail)
    if detail:
        gcyl(p, "ash_beam", 0.11, 0.11, 0.008, segs=10, at=(cx + 0.16, top_y + 0.004, 0.25), color=C_CHAR)


def build(detail=True):
    w3.setup_w3_slots()
    root = common.empty("w3_glove_bench")
    base = Part("Base")
    _add_bench(base, detail=detail)
    _add_five_slots(base, detail=detail)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def _export_dec(root, out_name, ratio, max_tris):
    for o in list(common.tree(root)):
        if o.type != "MESH":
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
    return w3.export_w3(root, "w3_glove_bench", max_tris=max_tris, max_draws=6, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_glove_bench", max_tris=6000, max_draws=6)
    _export_dec(near_root, "w3_glove_bench_lod1", ratio=0.55, max_tris=4000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_glove_bench_lod2", ratio=0.40, max_tris=2500)


if __name__ == "__main__":
    main()
