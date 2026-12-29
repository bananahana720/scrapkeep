"""Dam plunge pool hero #1: dam_sluice_wheel{,_lod1,_lod2}.glb.

Exact spec (Godot Y-up, metres, origin on floor beneath stand base):
  - Nodes: dam_sluice_wheel > Stand (fixed), Wheel (pivot on axle (0, 3.20, -1.05), turns about Z),
           Spindle (threaded rod moving down along Y as wheel turns), plus dam_sluice_wheel_stand-col.
  - Upright cast-iron hand wheel: 5.0 m outer diameter (r = 2.50 m), 6 thick spokes,
    worn cream grips ONLY on the rim ("you can use this").
  - Existing material slot `sluice_iron` (vertex colour, 0 new shaders, 0 extra textures,
    no glow, no red, no teal). Budget <= 6,000 tris, 3 draws (1 per moving/fixed mesh).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dam_sluice_wheel.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_z, g, gbeam, hex_bolt_g, ring_z  # noqa: E402
import common  # noqa: E402

C_IRON = (0.34, 0.36, 0.37)
C_IRON_DK = (0.21, 0.23, 0.25)
C_IRON_LT = (0.45, 0.47, 0.48)
C_WORN = (0.72, 0.73, 0.71)
C_RUST = (0.48, 0.23, 0.14)
C_CREAM_GRIP = (0.94, 0.89, 0.76)   # Worn cream ONLY on usable wheel grips!

AXLE_Y = 3.20
WHEEL_Z = -1.08
WHEEL_R = 2.50          # Exact 5.0 m outer diameter!
WHEEL_R_IN = 2.24


def _cyl_y(p, slot, r_bot, r_top, height, segs, at_g, color):
    return p.cyl(slot, r_bot, r_top, height, segs=segs, loc=g(*at_g), color=color)


def _torus_ring_z(p, slot, r_mid, tube_r, segs_m, segs_t, at_g, color_fn):
    """Smooth upright torus ring centered at at_g with axis along Godot Z."""
    cx, cy, cz = at_g
    rings = []
    for i in range(segs_m):
        a = i * math.tau / segs_m
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(segs_t):
            b = j * math.tau / segs_t
            cb, sb = math.cos(b), math.sin(b)
            rr = r_mid + tube_r * cb
            px = cx + rr * ca
            py = cy + rr * sa
            pz = cz + tube_r * sb
            ring.append(p.bm.verts.new(Vector(g(px, py, pz))))
        rings.append(ring)
    faces = []
    for i in range(segs_m):
        ni = (i + 1) % segs_m
        for j in range(segs_t):
            nj = (j + 1) % segs_t
            f = p.bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
            f.smooth = True
            faces.append(f)
    idx = p._slot(slot)
    for f in faces:
        f.material_index = idx
        c = f.calc_center_median()
        gx, gy, gz = c.x, c.z, -c.y
        ang = math.atan2(gy - cy, gx - cx)
        col = common.rgba(color_fn(gx, gy, gz, ang))
        for lp in f.loops:
            lp[p.col] = col
    return faces


def _build_stand(lod):
    p = Part("Stand")
    segs = 20 if lod == 0 else (12 if lod == 1 else 8)
    # Bolted heavy square base plate (seated exact at y=0.0!)
    cbox(p, "sluice_iron", (2.60, 0.28, 2.60), (0.0, 0.14, 0.0), C_IRON_DK, ch=0.03)
    cbox(p, "sluice_iron", (1.96, 0.24, 1.96), (0.0, 0.38, 0.0), C_IRON, ch=0.025)
    # 8 heavy anchor bolts on base plate (skipped on LOD2)
    if lod <= 1:
        for bx in (-1.04, 0.0, 1.04):
            for bz in (-1.04, 0.0, 1.04):
                if bx == 0.0 and bz == 0.0:
                    continue
                hex_bolt_g(p, "sluice_iron", (bx, 0.29, bz), (0.0, 1.0, 0.0), r=0.10, h=0.12, color=C_WORN)
    # Tapered ribbed cast-iron pedestal column (y = 0.42 .. 2.72)
    _cyl_y(p, "sluice_iron", 0.72, 0.50, 2.30, segs, (0.0, 1.57, 0.0), C_IRON)
    # 4 structural vertical stiffening ribs around pedestal
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(a), math.sin(a)
        gbeam(p, "sluice_iron", (ca * 0.86, 0.38, sa * 0.86), (ca * 0.54, 2.65, sa * 0.54), 0.18, C_IRON_DK)
    # Raised cast collar ring below gear head
    _cyl_y(p, "sluice_iron", 0.72, 0.72, 0.24, segs, (0.0, 2.68, 0.0), C_IRON_DK)

    # Heavy bevel-gear box housing (y = 2.76 .. 3.76)
    cbox(p, "sluice_iron", (1.68, 1.00, 1.32), (0.0, 3.26, 0.0), C_IRON_DK, ch=0.05)
    # Side gear inspection plates & bolts
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.14, 0.68, 0.90), (sx * 0.86, 3.26, 0.0), C_IRON_LT, ch=0.02)
    # Top threaded nut cap housing
    _cyl_y(p, "sluice_iron", 0.52, 0.44, 0.38, segs, (0.0, 3.92, 0.0), C_IRON_LT)
    # Front axle bearing snout pointing -Z toward Wheel hub
    cyl_z(p, "sluice_iron", 0.42, 0.38, 0.52, segs, (0.0, AXLE_Y, -0.78), C_IRON_DK)
    ring_z(p, "sluice_iron", 0.28, 0.48, 0.16, segs, (0.0, AXLE_Y, -0.58), C_IRON_LT)
    # Floor shaft guide collar sunk flush at y=0
    _cyl_y(p, "sluice_iron", 0.36, 0.36, 0.14, segs, (0.0, 0.07, 0.0), C_IRON_DK)
    return p


def _build_wheel(lod):
    p = Part("Wheel")
    segs_m = 32 if lod == 0 else (20 if lod == 1 else 12)
    segs_t = 10 if lod == 0 else (6 if lod == 1 else 5)
    hub_s = 18 if lod == 0 else (12 if lod == 1 else 8)

    # Heavy cast central hub + axle cap nut
    cyl_z(p, "sluice_iron", 0.52, 0.46, 0.48, hub_s, (0.0, AXLE_Y, WHEEL_Z), C_IRON_DK)
    cyl_z(p, "sluice_iron", 0.24, 0.24, 0.64, hub_s, (0.0, AXLE_Y, WHEEL_Z - 0.12), C_WORN)

    # 6 thick structural spokes radiating from hub out to 5.0 m rim (slightly dished like real sluice wheels)
    for k in range(6):
        a = k * math.tau / 6.0
        ca, sa = math.cos(a), math.sin(a)
        p0 = (ca * 0.38, AXLE_Y + sa * 0.38, WHEEL_Z)
        p1 = (ca * (WHEEL_R - 0.18), AXLE_Y + sa * (WHEEL_R - 0.18), WHEEL_Z - 0.08)
        gbeam(p, "sluice_iron", p0, p1, 0.24, C_IRON)
        if lod == 0:
            # Cast boss collar where each thick spoke joins the rim
            cyl_z(p, "sluice_iron", 0.20, 0.20, 0.30, 8, (ca * (WHEEL_R - 0.24), AXLE_Y + sa * (WHEEL_R - 0.24), WHEEL_Z - 0.08), C_IRON_DK)

    # Outer 5.0 m diameter cast-iron rim (r_mid = 2.37, tube_r = 0.13 -> outer r = 2.50 exact!)
    def rim_color(gx, gy, gz, ang):
        # Worn cream grips strictly on the 6 outer gripping bands between spokes!
        deg = (math.degrees(ang) + 360.0) % 60.0
        if 14.0 <= deg <= 46.0:
            return C_CREAM_GRIP
        if deg < 6.0 or deg > 54.0:
            return C_IRON_LT
        return C_IRON_DK

    _torus_ring_z(p, "sluice_iron", 2.37, 0.13, segs_m, segs_t, (0.0, AXLE_Y, WHEEL_Z - 0.08), rim_color)

    # Smooth curved tubular cream grip sleeves hugging the circular rim (reads round, never boxy!)
    if lod <= 1:
        g_segs = 5 if lod == 0 else 3
        t_segs = 8 if lod == 0 else 6
        for k in range(6):
            a_mid = k * math.tau / 6.0 + math.tau / 12.0
            a_half = math.radians(13.5)
            # Swept curved grip sleeve + flanking dark iron ferrule collars
            def _arc_sleeve(a0, a1, tube_r, col, n_arc):
                rings = []
                for si in range(n_arc + 1):
                    a = a0 + (a1 - a0) * (si / float(n_arc))
                    ca, sa = math.cos(a), math.sin(a)
                    ring = []
                    for tj in range(t_segs):
                        b = tj * math.tau / t_segs
                        cb, sb = math.cos(b), math.sin(b)
                        rr = 2.37 + tube_r * cb
                        ring.append(p.bm.verts.new(Vector(g(rr * ca, AXLE_Y + rr * sa, WHEEL_Z - 0.08 + tube_r * sb))))
                    rings.append(ring)
                faces = []
                for si in range(n_arc):
                    for tj in range(t_segs):
                        nt = (tj + 1) % t_segs
                        f = p.bm.faces.new((rings[si][tj], rings[si + 1][tj], rings[si + 1][nt], rings[si][nt]))
                        f.smooth = True
                        faces.append(f)
                faces.append(p.bm.faces.new(list(reversed(rings[0]))))
                faces.append(p.bm.faces.new(rings[-1]))
                p.paint(faces, "sluice_iron", col)

            _arc_sleeve(a_mid - a_half, a_mid + a_half, 0.175, C_CREAM_GRIP, g_segs)
            _arc_sleeve(a_mid - a_half - math.radians(2.2), a_mid - a_half + math.radians(0.4), 0.195, C_IRON_DK, 1)
            _arc_sleeve(a_mid + a_half - math.radians(0.4), a_mid + a_half + math.radians(2.2), 0.195, C_IRON_DK, 1)
    return p


def _build_spindle(lod):
    p = Part("Spindle")
    segs = 12 if lod == 0 else (8 if lod == 1 else 6)
    # Long forged vertical threaded screw rod going down into the floor (-1.40 .. +4.35)
    _cyl_y(p, "sluice_iron", 0.15, 0.15, 5.75, segs, (0.0, 1.475, 0.0), C_IRON_DK)
    # Carved square-thread screw rings on visible upper shaft (y = 3.95 .. 4.95)
    if lod == 0:
        _cyl_y(p, "sluice_iron", 0.15, 0.15, 1.25, segs, (0.0, 4.55, 0.0), C_IRON_LT)
        for ti in range(14):
            ty = 4.02 + ti * 0.082
            _cyl_y(p, "sluice_iron", 0.195, 0.195, 0.036, segs, (0.0, ty, 0.0), C_WORN)
    else:
        _cyl_y(p, "sluice_iron", 0.18, 0.18, 1.15, segs, (0.0, 4.55, 0.0), C_WORN)
    # Top cap stop-nut
    _cyl_y(p, "sluice_iron", 0.24, 0.20, 0.16, segs, (0.0, 5.20, 0.0), C_IRON_DK)
    return p


def _build_stand_collider():
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g(0.0, 1.95, 0.0))
    co = bpy.context.active_object
    co.name = "dam_sluice_wheel_stand-col-col"
    co.scale = (2.60, 2.60, 3.90)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return co


def export_lod(suf, lod):
    dw.setup_dw_slots()
    root = common.empty("dam_sluice_wheel")
    stand = _build_stand(lod)
    wheel = _build_wheel(lod)
    spindle = _build_spindle(lod)
    dw.finish_dw(stand, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.finish_dw(wheel, (0.0, AXLE_Y, WHEEL_Z), parent=root, rust_strength=0.06)
    dw.finish_dw(spindle, (0.0, 0.0, 0.0), parent=root, rust_strength=0.12)
    if lod == 0:
        col = _build_stand_collider()
        col.parent = root
    name = f"dam_sluice_wheel{suf}"
    dw.export_dw(root, name, max_tris=6000, max_draws=3)


def main():
    export_lod("", 0)
    export_lod("_lod1", 1)
    export_lod("_lod2", 2)


if __name__ == "__main__":
    main()
