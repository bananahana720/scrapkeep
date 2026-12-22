"""World 3 prop: w3_mender_stool (low 3-legged stool with cap, gloves, and 42 cm needle).

Standalone storytelling prop kept from the net menders' station:
- Low sturdy 3-legged silver-grey ash stool (origin at floor y = 0.0)
- Weathered oatmeal-grey wool cap resting slightly crooked on the seat
- Pair of russet-tan worn work gloves tossed beside the cap
- 42 cm carved wooden netting needle loaded with pale raw-linen twine lying
  diagonally across the seat edge with a short trailing twine end

No red, no teal, no mint, no glowing parts. Registered in assets/registry.json;
placement belongs to the Islands park builder.

Outputs:
  assets/models/world_three/w3_mender_stool.glb
  assets/models/world_three/w3_mender_stool_lod1.glb
  assets/models/world_three/w3_mender_stool_lod2.glb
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

C_SEAT = (0.86, 0.80, 0.70)        # weathered pale ash stool top
C_LEG = (0.70, 0.64, 0.56)         # darker damp lower legs
C_CAP = (0.48, 0.45, 0.39)         # muted oatmeal-grey wool cap
C_CAP_DK = (0.37, 0.34, 0.30)      # cap band / brim edge
C_GLOVE = (0.58, 0.45, 0.32)       # worn russet-tan leather work gloves
C_NEEDLE = (0.50, 0.39, 0.28)      # darker carved ash netting needle (42 cm)
C_LINEN = (0.95, 0.88, 0.74)       # pale raw-linen twine wound on the needle


def _add_stool(p, segs_seat=16):
    """Sturdy round ash seat at y = 0.40 m on three splayed pegged legs (grounded y = 0.0)."""
    # Slight chamfered look via wide cylinder + thin beveled top lip
    gcyl(p, "ash_beam", 0.285, 0.275, 0.068, segs=segs_seat, at=(0.0, 0.40, 0.0), color=C_SEAT)
    gcyl(p, "ash_beam", 0.270, 0.258, 0.016, segs=segs_seat, at=(0.0, 0.436, 0.0), color=w3.C_HD_WOOD_LT)
    feet = []
    mids = []
    for k in range(3):
        a = k * math.tau / 3.0 + 0.32
        fx, fz = math.cos(a) * 0.235, math.sin(a) * 0.235
        tx, tz = math.cos(a) * 0.145, math.sin(a) * 0.145
        gbeam(p, "ash_spar", (fx, 0.0, fz), (tx, 0.38, tz), 0.036, C_LEG)
        # Small foot pad collar seated cleanly to y = 0.0
        gcyl(p, "ash_spar", 0.044, 0.038, 0.030, segs=8, at=(fx, 0.015, fz), color=w3.C_HD_WOOD_DK)
        feet.append((fx, fz))
        mids.append((fx + (tx - fx) * 0.38, 0.145, fz + (tz - fz) * 0.38))
    # Horizontal wooden stretcher triangle bracing all three splayed legs
    for k in range(3):
        a = mids[k]
        b = mids[(k + 1) % 3]
        gbeam(p, "ash_beam", a, b, 0.022, w3.C_HD_WOOD_DK)


def _add_cap_and_gloves(p, detail=True):
    """Soft wool cap and tossed pair of worn leather work gloves resting flush on the seat."""
    # Wool cap resting left-rear (y base = 0.440)
    cx, cz = -0.07, -0.04
    gcyl(p, "canvas", 0.148, 0.132, 0.088, segs=12, at=(cx, 0.484, cz), color=C_CAP)
    gcyl(p, "canvas", 0.132, 0.075, 0.046, segs=12, at=(cx, 0.542, cz), color=C_CAP)
    ring_g(p, "canvas", 0.132, 0.156, 0.026, segs=12, at=(cx, 0.453, cz), color=C_CAP_DK)
    # Soft curved visor brim pointing front-left
    cbox(p, "canvas", (0.145, 0.022, 0.115), (cx - 0.04, 0.450, cz + 0.115),
         C_CAP_DK, ch=0.009, rot=(0.10, 0.0, 0.36))

    # Pair of work gloves tossed beside the cap (right-rear of seat)
    gx, gz = 0.115, 0.015
    # Bottom glove palm + thumb + flat cuff
    cbox(p, "canvas", (0.105, 0.036, 0.170), (gx, 0.458, gz), C_GLOVE, ch=0.013, rot=(0.0, 0.0, -0.38))
    cbox(p, "canvas", (0.042, 0.028, 0.072), (gx - 0.056, 0.456, gz + 0.018), C_GLOVE, ch=0.010, rot=(0.0, 0.0, 0.32))
    cbox(p, "canvas", (0.095, 0.032, 0.040), (gx + 0.032, 0.456, gz - 0.088), C_CAP_DK, ch=0.009, rot=(0.0, 0.0, -0.38))
    # Top overlapping glove
    cbox(p, "canvas", (0.098, 0.034, 0.162), (gx - 0.030, 0.486, gz + 0.044), C_GLOVE, ch=0.013, rot=(0.05, -0.03, 0.28))
    cbox(p, "canvas", (0.038, 0.026, 0.066), (gx + 0.028, 0.482, gz + 0.056), C_GLOVE, ch=0.010, rot=(0.0, 0.0, -0.45))
    if detail:
        cbox(p, "canvas", (0.088, 0.030, 0.036), (gx - 0.052, 0.482, gz - 0.038), C_CAP_DK, ch=0.009, rot=(0.05, -0.03, 0.28))


def _add_netting_needle(p, detail=True):
    """42 cm carved dark-ash netting needle loaded with pale linen twine across front edge."""
    # Lying diagonally along front edge of stool top (y = 0.458), extending ~0.10 m past rim
    p0 = (-0.20, 0.460, 0.19)
    p1 = (0.16, 0.460, 0.15)
    # Main flat shuttle body
    gbeam(p, "ash_beam", p0, p1, 0.020, C_NEEDLE)
    # Tapered flat pointed tips extending to full 0.42 m length
    gcyl(p, "ash_beam", 0.018, 0.005, 0.055, segs=6, at=(-0.222, 0.460, 0.192),
         rot=(0.0, -math.pi / 2 + 0.10, 0.0), color=C_NEEDLE)
    gcyl(p, "ash_beam", 0.018, 0.005, 0.055, segs=6, at=(0.182, 0.460, 0.148),
         rot=(0.0, math.pi / 2 - 0.10, 0.0), color=C_NEEDLE)
    # Plump wound raw-linen twine belly around center of needle
    gbeam(p, "canvas", (-0.11, 0.462, 0.180), (0.07, 0.462, 0.161), 0.030, C_LINEN)
    if detail:
        # Short loose trailing linen thread draping softly down off the front rim of the stool
        w3.rope_poly(p, "canvas", [
            (0.05, 0.458, 0.175),
            (0.07, 0.448, 0.258),
            (0.08, 0.375, 0.296),
            (0.09, 0.255, 0.302),
        ], r=0.008, segs=5, color=C_LINEN)


def build(detail=True, segs_seat=16):
    w3.setup_w3_slots()
    root = common.empty("w3_mender_stool")
    base = Part("Base")
    _add_stool(base, segs_seat=segs_seat)
    _add_cap_and_gloves(base, detail=detail)
    _add_netting_needle(base, detail=detail)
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
    return w3.export_w3(root, "w3_mender_stool", max_tris=max_tris, max_draws=3, out_name=out_name)


def main():
    near_root = build(detail=True, segs_seat=16)
    w3.export_w3(near_root, "w3_mender_stool", max_tris=3000, max_draws=3)
    _export_dec(near_root, "w3_mender_stool_lod1", ratio=0.55, max_tris=2000)
    lod2_root = build(detail=False, segs_seat=10)
    _export_dec(lod2_root, "w3_mender_stool_lod2", ratio=0.45, max_tris=1200)


if __name__ == "__main__":
    main()
