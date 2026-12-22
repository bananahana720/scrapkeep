"""World 3 scene: w3_rope_walk (24 m long x 2.3 m wide open ropewalk shed).

Long open timber shed beside the Tram Halt main line in the Islands.
A spoked jack wheel turns on the X axis facing the line; three separated
hemp strands converge at a grooved wooden top roughly one third down the
shed into a finished three-strand laid rope stretching two thirds to a
stone-weighted sledge on wooden guide rails.

Budgets (near / lod1 / lod2):
  <= 16,000 tris near, <= 4 draw calls total across Base + Hit_wheel + Hit_strands.

Node contract:
  - Base         (ash_beam, canvas)  -> 2 draws
  - Hit_wheel    (ash_beam)          -> 1 draw, pivot at hub (-0.48, 1.38, -11.20), axis X
  - Hit_strands  (tarred_rope)       -> 1 draw, pivot at hook face (0.0, 1.05, -10.85), axis X

Outputs:
  assets/models/world_three/w3_rope_walk.glb
  assets/models/world_three/w3_rope_walk_lod1.glb
  assets/models/world_three/w3_rope_walk_lod2.glb
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, g  # noqa: E402
import common  # noqa: E402

C_FLUFF = (0.94, 0.87, 0.72)      # raw hemp fluff tufts on the floor
C_JACKET = (0.58, 0.50, 0.38)     # weathered ochre-brown work coat
C_TIN = (0.78, 0.80, 0.79)        # enamel/tin cup at real 0.09 m scale
C_IRON_VC = (0.46, 0.44, 0.42)    # vertex-tinted dark iron over ash_beam/canvas
C_STONE_BALLAST = (0.74, 0.73, 0.70)

WHEEL_HUB = (-0.54, 1.38, -11.20)
HOOK_ORIGIN = (0.0, 1.05, -10.85)
TOP_Z = -2.20
SLEDGE_Z = 10.20


def _add_trestle(p, z_pos, with_top=False):
    """A-frame trestle horse straddling the guide rails."""
    # Wide sill feet seated cleanly down below ground for gentle deck slopes
    for sx in (-1.0, 1.0):
        px = sx * 0.54
        cbox(p, "ash_beam", (0.14, 0.24, 0.52), (px, 0.00, z_pos), w3.C_HD_WOOD_DK, ch=0.015)
        gbeam(p, "ash_beam", (px, 0.08, z_pos - 0.18), (sx * 0.34, 1.02, z_pos), 0.065, w3.C_HD_WOOD)
        gbeam(p, "ash_beam", (px, 0.08, z_pos + 0.18), (sx * 0.34, 1.02, z_pos), 0.065, w3.C_HD_WOOD)
        gbeam(p, "ash_beam", (sx * 0.46, 0.44, z_pos - 0.11), (sx * 0.46, 0.44, z_pos + 0.11), 0.045, w3.C_HD_WOOD_DK)
    # Cross bar carrying the strands at y = 1.05 m
    cbox(p, "ash_beam", (0.98, 0.11, 0.14), (0.0, 1.00, z_pos), w3.C_HD_WOOD_LT, ch=0.015)
    # Notched divider pegs keeping separated strands apart before the top
    if z_pos < TOP_Z:
        for px in (-0.36, -0.14, 0.14, 0.36):
            cbox(p, "ash_beam", (0.055, 0.15, 0.07), (px, 1.11, z_pos), w3.C_HD_WOOD_NEW, ch=0.008)
    elif with_top:
        # Grooved conical wooden laying top sitting centered on the carriage bar
        gcyl(p, "ash_beam", 0.19, 0.095, 0.38, segs=10, at=(0.0, 1.05, z_pos),
             rot=(math.pi / 2, 0, 0), color=w3.C_HD_WOOD_NEW)
        gbeam(p, "ash_beam", (-0.28, 1.05, z_pos), (0.28, 1.05, z_pos), 0.036, w3.C_HD_WOOD_DK)
    else:
        for px in (-0.16, 0.16):
            cbox(p, "ash_beam", (0.06, 0.14, 0.08), (px, 1.10, z_pos), w3.C_HD_WOOD_NEW, ch=0.008)


def _add_jack_frame(p):
    """Upright timber jack frame holding the side flywheel and three hook spindles."""
    jz = -11.20
    # Heavy bedplate & skids seated flush to y = -0.12 m
    cbox(p, "ash_beam", (1.28, 0.36, 1.10), (0.0, 0.06, jz), w3.C_HD_WOOD_DK, ch=0.025)
    for sx in (-0.38, 0.38):
        gbeam(p, "ash_beam", (sx, 0.12, jz - 0.36), (sx, 1.78, jz - 0.08), 0.095, w3.C_HD_WOOD)
        gbeam(p, "ash_beam", (sx, 0.12, jz + 0.32), (sx, 1.78, jz + 0.08), 0.095, w3.C_HD_WOOD)
    # Crosshead housing
    cbox(p, "ash_beam", (0.98, 0.52, 0.34), (0.0, 1.10, jz), w3.C_HD_WOOD_LT, ch=0.02)
    cbox(p, "ash_beam", (0.94, 0.16, 0.28), (0.0, 1.74, jz), w3.C_HD_WOOD_DK, ch=0.015)
    # Axle sleeve projecting out to -X for Hit_wheel
    gcyl(p, "ash_beam", 0.085, 0.085, 0.28, segs=8, at=(-0.44, 1.38, jz),
         rot=(0, math.pi / 2, 0), color=C_IRON_VC)
    # Three short iron hook spindles facing +Z at HOOK_ORIGIN offsets
    for ox, oy in ((-0.28, 0.08), (0.28, 0.08), (0.0, -0.16)):
        hy = 1.05 + oy
        gcyl(p, "ash_beam", 0.036, 0.036, 0.30, segs=6, at=(ox, hy, jz + 0.24),
             rot=(math.pi / 2, 0, 0), color=C_IRON_VC)
        ring_g(p, "ash_beam", 0.03, 0.062, 0.03, segs=8, at=(ox, hy, jz + 0.37),
               rot=(0, math.pi / 2, 0), color=C_IRON_VC, arc=(0.0, math.pi * 1.45))


def _add_weighted_sledge(p):
    """Heavy timber sledge on runners with stacked granite ballast blocks."""
    sz = SLEDGE_Z
    # Runners seated into the flat guide rails
    for sx in (-0.42, 0.42):
        cbox(p, "ash_beam", (0.18, 0.16, 1.85), (sx, 0.14, sz + 0.15), w3.C_HD_WOOD_DK, ch=0.02)
        gbeam(p, "ash_beam", (sx, 0.16, sz - 0.72), (sx, 0.34, sz - 1.02), 0.065, w3.C_HD_WOOD_DK)
    # Plank sledge bed
    cbox(p, "ash_beam", (1.28, 0.12, 1.72), (0.0, 0.26, sz + 0.18), w3.C_HD_WOOD_LT, ch=0.02)
    # Front upright swivel frame receiving the laid rope
    for sx in (-0.34, 0.34):
        gbeam(p, "ash_beam", (sx, 0.30, sz - 0.36), (sx * 0.62, 1.12, sz - 0.30), 0.075, w3.C_HD_WOOD)
        gbeam(p, "ash_beam", (sx, 0.30, sz + 0.22), (sx * 0.62, 1.12, sz - 0.30), 0.06, w3.C_HD_WOOD_DK)
    cbox(p, "ash_beam", (0.64, 0.24, 0.18), (0.0, 1.06, sz - 0.30), w3.C_HD_WOOD_LT, ch=0.015)
    gcyl(p, "ash_beam", 0.045, 0.045, 0.26, segs=6, at=(0.0, 1.05, sz - 0.40),
         rot=(math.pi / 2, 0, 0), color=C_IRON_VC)
    # Stone ballast blocks piled on the sledge bed (uses canvas slot for 4-draw budget)
    for bx, bz, sx_b, sy_b, sz_b, rot_z in (
        (-0.26, sz + 0.22, 0.46, 0.32, 0.42, 0.08),
        (0.24, sz + 0.20, 0.48, 0.36, 0.44, -0.06),
        (-0.04, sz + 0.52, 0.44, 0.28, 0.40, 0.14),
        (0.06, sz + 0.68, 0.38, 0.26, 0.34, -0.11),
    ):
        cbox(p, "canvas", (sx_b, sy_b, sz_b), (bx, 0.32 + sy_b * 0.5, bz),
             C_STONE_BALLAST, ch=0.035, rot=(0, 0, rot_z))


def _add_shed_frame(p):
    """24 m long x 2.3 m wide light open shed on thin timber posts."""
    half_w = 1.18
    eave_y = 2.28
    ridge_y = 2.98
    post_zs = [-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0]

    # Long flat wooden sledge guide rails seated flush to y = -0.12 m
    for sx in (-0.42, 0.42):
        cbox(p, "ash_beam", (0.16, 0.22, 24.4), (sx, -0.01, 0.0), w3.C_HD_WOOD_DK, ch=0.015)

    # Side sill sleepers connecting post feet along both edges
    for sx in (-1.0, 1.0):
        px = sx * half_w
        cbox(p, "ash_beam", (0.18, 0.24, 24.4), (px, 0.00, 0.0), w3.C_HD_WOOD_DK, ch=0.018)
        # Longitudinal eave plate beam
        cbox(p, "ash_beam", (0.14, 0.14, 24.8), (px, eave_y, 0.0), w3.C_HD_WOOD, ch=0.015)
        # Waist-height rail on the back (+X) wall only so the main-line (-X) side stays wide open
        if sx > 0:
            cbox(p, "ash_beam", (0.09, 0.10, 24.2), (px, 1.24, 0.0), w3.C_HD_WOOD_LT, ch=0.01)

    # Ridge beam
    cbox(p, "ash_beam", (0.13, 0.15, 25.0), (0.0, ridge_y, 0.0), w3.C_HD_WOOD_DK, ch=0.015)

    # Thin posts, cross tie beams, and diagonal knee braces
    for pz in post_zs:
        for sx in (-1.0, 1.0):
            px = sx * half_w
            cbox(p, "ash_beam", (0.16, 2.48, 0.16), (px, 1.12, pz), w3.C_HD_WOOD, ch=0.018)
            gbeam(p, "ash_beam", (px, 1.72, pz), (px - sx * 0.50, eave_y - 0.04, pz), 0.06, w3.C_HD_WOOD_DK)
        cbox(p, "ash_beam", (half_w * 2.0 + 0.18, 0.12, 0.12), (0.0, eave_y, pz), w3.C_HD_WOOD_DK, ch=0.012)

    # Open rafters every 2.0 m + sparse purlins so light falls straight onto the ropework
    for ri in range(13):
        rz = -12.0 + ri * 2.0
        for sx in (-1.0, 1.0):
            gbeam(p, "ash_beam", (sx * (half_w + 0.24), eave_y - 0.08, rz), (0.0, ridge_y + 0.02, rz), 0.052, w3.C_HD_WOOD_LT)
    for frac in (0.32, 0.68):
        px = (half_w + 0.14) * frac
        py = ridge_y + (eave_y - ridge_y) * frac + 0.06
        for sx in (-1.0, 1.0):
            cbox(p, "ash_beam", (0.08, 0.05, 24.8), (sx * px, py, 0.0), w3.C_HD_WOOD_NEW, ch=0.006)

    # Partial weathered canvas roof awnings resting cleanly above the purlins
    for z0, z1, col in (
        (-12.2, -8.0, w3.C_HD_CANVAS),
        (-8.0, -4.0, w3.C_HD_CANVAS_OCHRE),
        (0.0, 4.0, w3.C_HD_CANVAS),
        (8.0, 12.2, w3.C_HD_CANVAS_OCHRE),
    ):
        for sx in (-1.0, 1.0):
            x_e = sx * (half_w + 0.28)
            y_e = eave_y + 0.02
            if sx < 0:
                p00, p10, p11, p01 = (x_e, y_e, z0), (0.0, ridge_y + 0.14, z0), (0.0, ridge_y + 0.14, z1), (x_e, y_e, z1)
            else:
                p00, p10, p11, p01 = (0.0, ridge_y + 0.14, z0), (x_e, y_e, z0), (x_e, y_e, z1), (0.0, ridge_y + 0.14, z1)
            w3.canvas_sheet(p, "canvas", p00, p10, p11, p01, thick=0.045, sag=0.07, nx=3, nz=3,
                            stripe_v=None, color=col, sag_dir=(0, -1, 0))


def _add_human_signs(p):
    """Jacket on the last post, stool, real-scale tin cup, hanging spare coil, hemp fluff."""
    # Draped work jacket on a wooden peg at the last post facing the line (-X, +Z end)
    jx, jy, jz = -1.18, 1.38, 12.0
    gbeam(p, "ash_beam", (jx - 0.02, jy + 0.22, jz), (jx - 0.24, jy + 0.28, jz), 0.032, w3.C_HD_WOOD_NEW)
    cbox(p, "canvas", (0.14, 0.56, 0.42), (jx - 0.16, jy - 0.04, jz), C_JACKET, ch=0.04, rot=(0.06, 0.0, 0.12))
    gbeam(p, "canvas", (jx - 0.16, jy + 0.16, jz - 0.18), (jx - 0.20, jy - 0.28, jz - 0.24), 0.062, C_JACKET)
    gbeam(p, "canvas", (jx - 0.16, jy + 0.16, jz + 0.18), (jx - 0.21, jy - 0.26, jz + 0.26), 0.062, C_JACKET)

    # Low wooden mender's stool (0.38 m high — real size!) beside the last post
    sx, sz = -1.52, 10.65
    gcyl(p, "ash_beam", 0.22, 0.21, 0.06, segs=10, at=(sx, 0.36, sz), color=w3.C_HD_WOOD_LT)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.35
        gbeam(p, "ash_beam", (sx + math.cos(a) * 0.18, -0.12, sz + math.sin(a) * 0.18),
              (sx + math.cos(a) * 0.12, 0.34, sz + math.sin(a) * 0.12), 0.032, w3.C_HD_WOOD_DK)

    # Real-size tin cup (0.09 m tall) resting right on the stool top
    gcyl(p, "canvas", 0.042, 0.044, 0.09, segs=10, at=(sx + 0.05, 0.435, sz - 0.04), color=C_TIN)

    # Spare hemp fluff piles on the floor under the jack and the laying top
    for fx, fz, rx, rz, ry in (
        (-0.22, -10.35, 0.36, 0.28, 0.18),
        (0.32, -9.90, 0.28, 0.22, 0.16),
        (-0.18, -2.55, 0.34, 0.24, 0.16),
        (0.24, -1.95, 0.26, 0.22, 0.15),
        (-0.62, 6.20, 0.24, 0.20, 0.15),
    ):
        cbox(p, "canvas", (rx, ry, rz), (fx, -0.04, fz), C_FLUFF, ch=0.02, rot=(0, 0, fx * 2.5))

    # Spare hemp coil hung cleanly on the back (+X) waist rail
    w3.rope_coil(p, "canvas", (1.06, 1.00, -5.6), r_major=0.20, r_tube=0.04, turns=3, axis="x", color=C_FLUFF)
    w3.rope_coil(p, "canvas", (1.06, 1.00, -1.6), r_major=0.22, r_tube=0.045, turns=3, axis="x", color=w3.C_HD_CANVAS_OCHRE)


def _add_hit_wheel(parent):
    """Big spoked hand-crank flywheel facing -X (toward the main line), pivoted on axis X."""
    wh = Part("Hit_wheel")
    cx, cy, cz = WHEEL_HUB
    r_out = 0.78
    # Forged rim & tyre (cast_bronze: 1 draw, zero wood-grain orientation conflict)
    ring_g(wh, "cast_bronze", r_out - 0.10, r_out, 0.12, segs=18, at=(cx, cy, cz),
           rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_LT)
    ring_g(wh, "cast_bronze", r_out, r_out + 0.025, 0.125, segs=18, at=(cx, cy, cz),
           rot=(0, math.pi / 2, 0), color=C_IRON_VC)
    # Hub & projecting iron crank boss
    gcyl(wh, "cast_bronze", 0.14, 0.14, 0.18, segs=10, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_IRON_VC)
    # Six tapered spokes
    for k in range(6):
        a = k * math.tau / 6.0
        p0 = (cx, cy + math.cos(a) * 0.11, cz + math.sin(a) * 0.11)
        p1 = (cx, cy + math.cos(a) * (r_out - 0.07), cz + math.sin(a) * (r_out - 0.07))
        gbeam(wh, "cast_bronze", p0, p1, 0.048, w3.C_HD_WOOD)
    # Protruding hand-crank pin anchored deeply through the spoke so LODs stay welded
    gbeam(wh, "cast_bronze", (cx + 0.04, cy + 0.56, cz), (cx - 0.32, cy + 0.56, cz), 0.052, w3.C_HD_WOOD_NEW)
    w3.finish_pivot(wh, WHEEL_HUB, parent=parent)


def _add_hit_strands(parent):
    """Three open strands twisting into one laid 3-helix rope (two thirds laid)."""
    st = Part("Hit_strands")
    hx, hy, hz = HOOK_ORIGIN

    # Stage A (z = -10.85 .. -2.20, ~1/3): three separated strands converging into the wooden top
    offsets = [
        (-0.28, 0.08, w3.C_HD_ROPE_LT),
        (0.28, 0.08, w3.C_HD_ROPE),
        (0.0, -0.16, w3.C_HD_ROPE_DK),
    ]
    n_seg_a = 18
    for idx, (ox, oy, col) in enumerate(offsets):
        pts = []
        for i in range(n_seg_a + 1):
            t = i / float(n_seg_a)
            z = hz + (TOP_Z - hz) * t
            # Slight inward convergence and gentle quarter-twist as strands meet the top
            spread = 1.0 - 0.72 * (t ** 1.4)
            ang = t * math.pi * 0.75 + idx * math.tau / 3.0
            rad_base = math.hypot(ox, oy) * spread
            sag = 0.045 * math.sin(t * math.pi * 2.0) ** 2
            x = math.cos(ang) * rad_base if t > 0.15 else ox * spread
            y = hy + (math.sin(ang) * rad_base * 0.65 if t > 0.15 else oy * spread) - sag
            pts.append((x, y, z))
        w3.rope_poly(st, "tarred_rope", pts, r=0.042, segs=6, color=col)

    # Stage B (z = -2.20 .. +9.85, ~2/3): real 3-helix laid rope showing the growing twist!
    z_end = SLEDGE_Z - 0.36
    n_seg_b = 54
    for idx in range(3):
        col = offsets[idx][2]
        pts = []
        phase0 = idx * math.tau / 3.0
        for i in range(n_seg_b + 1):
            t = i / float(n_seg_b)
            z = TOP_Z + (z_end - TOP_Z) * t
            # Tighter twist along the finished length so players see rope forming as they roll beside it
            turns = 3.5 + 9.0 * (t ** 1.25)
            ang = phase0 + turns * math.tau
            r_h = 0.056 - 0.008 * t
            pts.append((math.cos(ang) * r_h, hy + math.sin(ang) * r_h, z))
        w3.rope_poly(st, "tarred_rope", pts, r=0.044, segs=5, color=col)

    w3.finish_pivot(st, HOOK_ORIGIN, parent=parent)


def build():
    w3.setup_w3_slots()
    root = common.empty("w3_rope_walk")
    base = Part("Base")
    _add_shed_frame(base)
    _add_jack_frame(base)
    for tz in (-6.80, 1.80, 5.40, 8.20):
        _add_trestle(base, tz, with_top=False)
    _add_trestle(base, TOP_Z, with_top=True)
    _add_weighted_sledge(base)
    _add_human_signs(base)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    _add_hit_wheel(root)
    _add_hit_strands(root)
    return root


def _export_lod(root, name, out_name, ratio, max_tris, max_draws):
    for o in list(common.tree(root)):
        if o.type != "MESH":
            continue
        if o.name == "Hit_wheel" and out_name.endswith("_lod2"):
            # Keep wheel silhouette manifold at far range rather than inverting thin rim.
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
    return w3.export_w3(root, name, max_tris=max_tris, max_draws=max_draws, out_name=out_name)


def main():
    root = build()
    w3.export_w3(root, "w3_rope_walk", max_tris=16000, max_draws=4)
    _export_lod(root, "w3_rope_walk", "w3_rope_walk_lod1", ratio=0.45, max_tris=8000, max_draws=4)
    _export_lod(root, "w3_rope_walk", "w3_rope_walk_lod2", ratio=0.38, max_tris=3500, max_draws=4)


if __name__ == "__main__":
    main()
