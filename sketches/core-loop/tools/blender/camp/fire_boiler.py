"""Camp part 5: fire_boiler (salvaged half riveted steam boiler on cradle stones).

Spec (camp-parts-list.md):
  Size: 3.0 x 1.3 x 2.2 (X, Z-up, Y) -> ~5,000 tris (LOD1 ~35%, LOD2 ~8%).
  Materials (3): camp_iron, camp_concrete, camp_plank.
  Nodes: grate, crane, wood_pile, fire_boiler-colonly.
  Empties: fire, smoke (glTF local +Z points UP).
  Vertex colour (single Color layer): R = red dust, G = wet/oil, B = rust/soot.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import common  # noqa: E402
import parts_kit as pk  # noqa: E402


def _add_strap(part, x_center, width, r_in, r_out, cy, base_z, segs, a_start_deg=178.0, a_end_deg=362.0, rgb=(0.0, 0.0, 0.45)):
    """Build a thick riveted circumferential lap strap hugging the boiler underside."""
    a0 = math.radians(a_start_deg)
    a1 = math.radians(a_end_deg)
    rows = []
    for k in range(segs + 1):
        a = a0 + (a1 - a0) * k / segs
        ca, sa = math.cos(a), math.sin(a)
        pts = [
            (x_center - width * 0.5, cy + ca * r_in, base_z + sa * r_in),
            (x_center - width * 0.5, cy + ca * r_out, base_z + sa * r_out),
            (x_center + width * 0.5, cy + ca * r_out, base_z + sa * r_out),
            (x_center + width * 0.5, cy + ca * r_in, base_z + sa * r_in),
        ]
        rows.append([part.bm.verts.new(Vector(p)) for p in pts])
    faces = []
    for k in range(segs):
        r0, r1 = rows[k], rows[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(part.bm.faces.new((r0[i], r1[i], r1[j], r0[j])))
    faces.append(part.bm.faces.new(list(reversed(rows[0]))))
    faces.append(part.bm.faces.new(rows[-1]))
    return part.paint(faces, "camp_iron", rgb)


def _add_boiler_body_clean(part, cx, cy, base_z, length, r_out, thick, arc_segs, x_segs, lod, rng):
    half_len = length * 0.5
    r_in = r_out - thick
    a_start = math.radians(176.0)
    a_end = math.radians(364.0)

    def shell_pt(x_t, a_t, inner=False):
        x = cx - half_len + x_t * length
        ang = a_start + a_t * (a_end - a_start)
        edge_w = max(0.0, 1.0 - min(a_t, 1.0 - a_t) * 6.0)
        warp_r = 0.008 * math.sin(x_t * math.pi * 2.0 + 0.4) * (1.0 - 0.5 * abs(x_t - 0.5))
        rim_jag = 0.0
        if edge_w > 0.0 and lod <= 1:
            # Mostly straight torch cut with a subtle wobble and two real cut notches.
            wobble = 0.007 * math.sin(x_t * 17.0 + (0.0 if a_t < 0.5 else 1.7))
            notch_a = -0.028 * math.exp(-((x_t - (0.31 if a_t < 0.5 else 0.72)) / 0.055) ** 2)
            notch_b = 0.012 * math.exp(-((x_t - (0.78 if a_t < 0.5 else 0.24)) / 0.08) ** 2)
            rim_jag = edge_w * (wobble + notch_a + notch_b)
        r = (r_in if inner else r_out) + warp_r
        y = cy + math.cos(ang) * r
        z = base_z + math.sin(ang) * r + rim_jag
        d2 = (x_t - 0.68) ** 2 * 14.0 + (a_t - 0.28) ** 2 * 18.0
        if d2 < 1.0 and not inner:
            dent = (1.0 - d2) ** 2 * 0.026
            y -= math.cos(ang) * dent
            z -= math.sin(ang) * dent
        return Vector((x, y, z))

    grid_out, grid_in = [], []
    for ix in range(x_segs + 1):
        xt = ix / x_segs
        row_o, row_i = [], []
        for ia in range(arc_segs + 1):
            at = ia / arc_segs
            row_o.append(part.bm.verts.new(shell_pt(xt, at, False)))
            row_i.append(part.bm.verts.new(shell_pt(xt, at, True)))
        grid_out.append(row_o)
        grid_in.append(row_i)

    faces = []
    for ix in range(x_segs):
        for ia in range(arc_segs):
            faces.append(part.bm.faces.new((
                grid_out[ix][ia], grid_out[ix + 1][ia],
                grid_out[ix + 1][ia + 1], grid_out[ix][ia + 1],
            )))
            faces.append(part.bm.faces.new((
                grid_in[ix][ia], grid_in[ix][ia + 1],
                grid_in[ix + 1][ia + 1], grid_in[ix + 1][ia],
            )))
    for ix in range(x_segs):
        faces.append(part.bm.faces.new((
            grid_out[ix][0], grid_in[ix][0],
            grid_in[ix + 1][0], grid_out[ix + 1][0],
        )))
        faces.append(part.bm.faces.new((
            grid_out[ix][arc_segs], grid_out[ix + 1][arc_segs],
            grid_in[ix + 1][arc_segs], grid_in[ix][arc_segs],
        )))
    for ia in range(arc_segs):
        faces.append(part.bm.faces.new((
            grid_out[0][ia], grid_out[0][ia + 1],
            grid_in[0][ia + 1], grid_in[0][ia],
        )))
        faces.append(part.bm.faces.new((
            grid_out[x_segs][ia], grid_in[x_segs][ia],
            grid_in[x_segs][ia + 1], grid_out[x_segs][ia + 1],
        )))
    part.paint(faces, "camp_iron", (0.0, 0.0, 0.28))

    # Closed thick dished end caps on both -X and +X ends.
    for side in (-1, 1):
        ex = cx + side * (half_len - thick * 0.4)
        cap_r = r_out - 0.008
        # Build flat thick half-disc + slight outward dish center offset.
        outer_arc = []
        inner_arc = []
        for ia in range(arc_segs + 1):
            ang = a_start + (a_end - a_start) * ia / arc_segs
            y = cy + math.cos(ang) * cap_r
            z = base_z + math.sin(ang) * cap_r
            outer_arc.append(part.bm.verts.new(Vector((ex + side * thick * 0.5, y, z))))
            inner_arc.append(part.bm.verts.new(Vector((ex - side * thick * 0.5, y, z))))
        mid_z = base_z - 0.06
        dish = side * (0.085 if lod <= 1 else 0.04)
        co = part.bm.verts.new(Vector((ex + side * thick * 0.5 + dish, cy, mid_z)))
        ci = part.bm.verts.new(Vector((ex - side * thick * 0.5 + dish * 0.85, cy, mid_z)))
        cf = []
        for ia in range(arc_segs):
            if side > 0:
                cf.append(part.bm.faces.new((co, outer_arc[ia], outer_arc[ia + 1])))
                cf.append(part.bm.faces.new((ci, inner_arc[ia + 1], inner_arc[ia])))
                cf.append(part.bm.faces.new((outer_arc[ia], inner_arc[ia], inner_arc[ia + 1], outer_arc[ia + 1])))
            else:
                cf.append(part.bm.faces.new((co, outer_arc[ia + 1], outer_arc[ia])))
                cf.append(part.bm.faces.new((ci, inner_arc[ia], inner_arc[ia + 1])))
                cf.append(part.bm.faces.new((outer_arc[ia], outer_arc[ia + 1], inner_arc[ia + 1], inner_arc[ia])))
        # Top edge closure across the cut chord
        if side > 0:
            cf.append(part.bm.faces.new((co, outer_arc[-1], outer_arc[0])))
            cf.append(part.bm.faces.new((ci, inner_arc[0], inner_arc[-1])))
            cf.append(part.bm.faces.new((outer_arc[-1], inner_arc[-1], inner_arc[0], outer_arc[0])))
        else:
            cf.append(part.bm.faces.new((co, outer_arc[0], outer_arc[-1])))
            cf.append(part.bm.faces.new((ci, inner_arc[-1], inner_arc[0])))
            cf.append(part.bm.faces.new((outer_arc[-1], outer_arc[0], inner_arc[0], inner_arc[-1])))
        part.paint(cf, "camp_iron", (0.0, 0.0, 0.32))

    # Three riveted circumferential lap straps (center + two end collars).
    strap_specs = [(cx, 0.145), (cx - half_len + 0.08, 0.095), (cx + half_len - 0.08, 0.095)]
    if lod == 2:
        strap_specs = [(cx, 0.15)]
    for sx, sw in strap_specs:
        _add_strap(part, sx, sw, r_out - 0.008, r_out + 0.017, cy, base_z, max(8, arc_segs - 2))

    # Longitudinal riveted angle-iron stiffener strip split left/right of the center lap strap.
    if lod <= 1:
        seg_len = (length * 0.5) - 0.165
        for side_y, ang_deg in ((-1.0, 198.0), (1.0, 342.0)):
            ang = math.radians(ang_deg)
            sy = cy + math.cos(ang) * (r_out + 0.008)
            sz = base_z + math.sin(ang) * (r_out + 0.008)
            for side_x in (-1.0, 1.0):
                sx = cx + side_x * (0.078 + seg_len * 0.5)
                part.box(
                    "camp_iron", (seg_len, 0.022, 0.068),
                    loc=(sx, sy, sz), rot=(0.15 * side_y, 0.0, 0.0), rgb=(0.0, 0.0, 0.36),
                )

    # Rivets along lap straps and end flanges (LOD 0 rich staggered rows, LOD 1 sparse).
    if lod == 0:
        for sx, sw in strap_specs:
            offsets = (-sw * 0.28, sw * 0.28) if sw > 0.12 else (0.0,)
            count = 15 if sw > 0.12 else 11
            for r_off in offsets:
                for k in range(count):
                    at = (k + (0.5 if r_off > 0 else 0.0)) / count
                    ang = math.radians(184.0 + at * 172.0)
                    ca, sa = math.cos(ang), math.sin(ang)
                    loc = (sx + r_off, cy + ca * (r_out + 0.017), base_z + sa * (r_out + 0.017))
                    part.rivet("camp_iron", loc, (0.0, ca, sa), r=0.019, h=0.015, segs=6, rgb=(0.0, 0.0, 0.56))
        # Rivets along the split longitudinal side strips (clear of center lap strap).
        for ang_deg in (198.0, 342.0):
            ang = math.radians(ang_deg)
            ca, sa = math.cos(ang), math.sin(ang)
            for side_x in (-1.0, 1.0):
                for k in range(5):
                    rx = cx + side_x * (0.145 + k * ((length * 0.5 - 0.27) / 4.0))
                    loc = (rx, cy + ca * (r_out + 0.019), base_z + sa * (r_out + 0.019))
                    part.rivet("camp_iron", loc, (0.0, ca, sa), r=0.016, h=0.012, segs=6, rgb=(0.0, 0.0, 0.52))
    elif lod == 1:
        for k in range(11):
            ang = math.radians(186.0 + (k / 10.0) * 168.0)
            ca, sa = math.cos(ang), math.sin(ang)
            loc = (cx, cy + ca * (r_out + 0.017), base_z + sa * (r_out + 0.017))
            part.rivet("camp_iron", loc, (0.0, ca, sa), r=0.021, h=0.016, segs=5, rgb=(0.0, 0.0, 0.54))

    # Old plugged boiler flue stub + bolted flange on the -X dished end ("was something else").
    if lod <= 1:
        flue_x = cx - half_len - 0.09
        flue_z = base_z - 0.24
        part.cyl(
            "camp_iron", 0.155, 0.155, 0.22, segs=12 if lod == 0 else 8,
            loc=(flue_x, cy - 0.04, flue_z), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.0, 0.0, 0.44),
        )
        part.cyl(
            "camp_iron", 0.215, 0.215, 0.036, segs=12 if lod == 0 else 8,
            loc=(flue_x - 0.105, cy - 0.04, flue_z), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.0, 0.0, 0.50),
        )
        # Blind plug plate bolted over the end
        part.cyl(
            "camp_iron", 0.195, 0.195, 0.024, segs=10 if lod == 0 else 6,
            loc=(flue_x - 0.132, cy - 0.04, flue_z), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.0, 0.0, 0.36),
        )
        if lod == 0:
            for k in range(8):
                a = k * (2.0 * math.pi / 8.0)
                part.hex_bolt(
                    "camp_iron",
                    (flue_x - 0.144, cy - 0.04 + math.cos(a) * 0.168, flue_z + math.sin(a) * 0.168),
                    (-1.0, 0.0, 0.0), r=0.017, h=0.016, rgb=(0.0, 0.0, 0.62),
                )

        # Secondary handhole inspection plate on +X end (smaller oval/round boss).
        hh_x = cx + half_len + 0.05
        part.cyl(
            "camp_iron", 0.12, 0.12, 0.09, segs=10 if lod == 0 else 6,
            loc=(hh_x, cy + 0.06, base_z - 0.26), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.0, 0.0, 0.48),
        )
        if lod == 0:
            for k in range(6):
                a = k * (2.0 * math.pi / 6.0)
                part.rivet(
                    "camp_iron",
                    (hh_x + 0.046, cy + 0.06 + math.cos(a) * 0.092, base_z - 0.26 + math.sin(a) * 0.092),
                    (1.0, 0.0, 0.0), r=0.013, h=0.011, segs=5, rgb=(0.0, 0.0, 0.58),
                )

    # Leftover cut mounting lug bracket on the front-left shell (tells its past life).
    if lod <= 1:
        bx = cx - 0.56
        ang_b = math.radians(228.0)
        by = cy + math.cos(ang_b) * (r_out + 0.06)
        bz = base_z + math.sin(ang_b) * (r_out + 0.06)
        part.box("camp_iron", (0.20, 0.16, 0.028), loc=(bx, by, bz), rot=(0.7, 0.0, 0.0), rgb=(0.0, 0.0, 0.46))
        part.box("camp_iron", (0.028, 0.16, 0.14), loc=(bx - 0.085, by, bz + 0.04), rot=(0.7, 0.0, 0.0), rgb=(0.0, 0.0, 0.46))
        part.box("camp_iron", (0.028, 0.16, 0.14), loc=(bx + 0.085, by, bz + 0.04), rot=(0.7, 0.0, 0.0), rgb=(0.0, 0.0, 0.46))
        if lod == 0:
            part.hex_bolt("camp_iron", (bx, by - 0.03, bz + 0.04), (0.0, -0.8, 0.6), r=0.022, h=0.02, rgb=(0.0, 0.0, 0.64))

    # Inner ash bed and half-burned split wood stubs resting inside the bottom of the bowl.
    ash_segs = 6 if lod <= 1 else 4
    part.rock(
        "camp_concrete", (cx - 0.06, cy, base_z - 0.56), (0.72, 0.44, 0.16),
        rng, segs_u=ash_segs, flat_top=0.55, rgb=(0.30, 0.0, 0.88),
    )
    if lod == 0:
        for ex, ey, er in ((-0.34, -0.10, 0.08), (-0.08, 0.06, 0.09), (0.18, -0.06, 0.07), (0.42, 0.10, 0.08)):
            part.rock("camp_concrete", (cx + ex, cy + ey, base_z - 0.42), (er, er * 0.85, er * 0.55), rng, segs_u=5, flat_top=0.2, rgb=(0.12, 0.0, 0.96))
    if lod <= 1:
        char_logs = [
            ((-0.44, -0.10, base_z - 0.34), (0.24, 0.14, base_z - 0.24), 0.068),
            ((-0.30, 0.18, base_z - 0.32), (0.36, -0.16, base_z - 0.21), 0.060),
            ((0.02, -0.22, base_z - 0.35), (0.58, 0.08, base_z - 0.27), 0.056),
            ((-0.56, 0.08, base_z - 0.30), (-0.08, -0.02, base_z - 0.17), 0.052),
        ]
        for a, b, rad in char_logs:
            part.rod("camp_plank", a, b, rad, segs=7 if lod == 0 else 5, r2=rad * 0.82, rgb=(0.05, 0.0, 0.96))


def _add_cradle_stones(part, cx, cy, base_z, r_out, lod, rng):
    """Tightly wedged canyon/concrete cradle stones bearing the boiler belly (buried to z = -0.30)."""
    # Positioned directly along the drum's lower arc so steel rests solidly on stone with zero air gap.
    specs = [
        # Four heavy corner/end bearing blocks + two mid belly wedges on front & back
        (-0.80, -0.38, 0.25, (0.34, 0.26, 0.36)),
        (-0.24, -0.44, 0.22, (0.31, 0.25, 0.35)),
        (0.32, -0.42, 0.23, (0.32, 0.25, 0.35)),
        (0.80, -0.36, 0.26, (0.33, 0.26, 0.37)),
        (-0.78, 0.38, 0.26, (0.33, 0.26, 0.37)),
        (-0.20, 0.44, 0.22, (0.31, 0.25, 0.35)),
        (0.36, 0.42, 0.23, (0.32, 0.25, 0.35)),
        (0.82, 0.36, 0.26, (0.33, 0.26, 0.36)),
        # Smaller wedging chock stones tucked right under the outer rim flanks
        (-0.96, -0.02, 0.19, (0.24, 0.32, 0.32)),
        (0.96, 0.02, 0.19, (0.24, 0.32, 0.32)),
    ]
    if lod == 2:
        specs = specs[:4] + specs[4:8:2]
    for dx, dy, top_z, radii in specs:
        rz = max(radii[2], (top_z + 0.34) * 0.60)
        cz = top_z - rz * 0.62
        # Flat-topped bevelled canyon masonry rubble block (no pyramid peaks).
        yaw = rng.uniform(-0.35, 0.35)
        pitch = rng.uniform(-0.08, 0.08)
        roll = rng.uniform(-0.08, 0.08)
        part.box(
            "camp_concrete", (radii[0] * 1.52, radii[1] * 1.58, rz * 1.48),
            loc=(cx + dx, cy + dy, cz), rot=(pitch, roll, yaw),
            rgb=(0.72, 0.0, 0.18), bevel=0.065 if lod <= 1 else 0.0,
        )


def _build_grate(cx, cy, rim_z, lod):
    """Heavy welded rebar grate resting across the left 62% of the boiler mouth."""
    g = pk.CampPart("grate")
    gx = cx - 0.26
    gw = 1.18
    gd = 1.38
    gz = rim_z - 0.015
    bar_r = 0.014

    # Outer flat-bar frame rails along X and Y.
    for sy in (-1.0, 1.0):
        g.box("camp_iron", (gw, 0.036, 0.042), loc=(gx, cy + sy * (gd * 0.5 - 0.02), gz), rgb=(0.0, 0.0, 0.72))
    for sx in (-1.0, 1.0):
        g.box("camp_iron", (0.036, gd, 0.042), loc=(gx + sx * (gw * 0.5), cy, gz), rgb=(0.0, 0.0, 0.72))

    # Four forged hook-ears clamping tight over the front and back boiler rims.
    if lod <= 1:
        for sx in (-0.42, 0.42):
            for sy in (-1.0, 1.0):
                top_y = cy + sy * (gd * 0.5 + 0.036)
                drop_y = cy + sy * (gd * 0.5 + 0.072)
                g.box("camp_iron", (0.048, 0.105, 0.022), loc=(gx + sx, top_y, gz + 0.024), rgb=(0.0, 0.0, 0.64))
                g.box("camp_iron", (0.048, 0.024, 0.095), loc=(gx + sx, drop_y, gz - 0.018), rgb=(0.0, 0.0, 0.64))

    # Parallel fire-bars with slight heat sag in the middle.
    n_bars = 9 if lod == 0 else (6 if lod == 1 else 3)
    for i in range(n_bars):
        t = (i + 0.5) / n_bars
        bx = gx - gw * 0.45 + t * gw * 0.90
        sag = 0.020 * math.sin(t * math.pi)
        segs = 5 if lod == 0 else 4
        p0 = (bx, cy - gd * 0.48, gz + 0.004)
        pm = (bx, cy, gz + 0.004 - sag)
        p1 = (bx, cy + gd * 0.48, gz + 0.004)
        if lod == 0:
            g.rod("camp_iron", p0, pm, bar_r, segs=segs, rgb=(0.0, 0.0, 0.80))
            g.rod("camp_iron", pm, p1, bar_r, segs=segs, rgb=(0.0, 0.0, 0.80))
        else:
            g.rod("camp_iron", p0, p1, bar_r * 1.1, segs=4, rgb=(0.0, 0.0, 0.80))

    # Cross tie bars underneath.
    if lod <= 1:
        for ty in (-0.28, 0.28):
            g.box("camp_iron", (gw - 0.04, 0.030, 0.018), loc=(gx, cy + ty, gz - 0.024), rgb=(0.0, 0.0, 0.86))

    # Two rebar lift handles on the short X sides.
    if lod <= 1:
        for sx in (-1.0, 1.0):
            hx = gx + sx * (gw * 0.5 + 0.075)
            g.rod("camp_iron", (gx + sx * gw * 0.5, cy - 0.16, gz + 0.01), (hx, cy - 0.13, gz + 0.048), 0.013, segs=6, rgb=(0.0, 0.0, 0.22))
            g.rod("camp_iron", (gx + sx * gw * 0.5, cy + 0.16, gz + 0.01), (hx, cy + 0.13, gz + 0.048), 0.013, segs=6, rgb=(0.0, 0.0, 0.22))
            g.rod("camp_iron", (hx, cy - 0.13, gz + 0.048), (hx, cy + 0.13, gz + 0.048), 0.014, segs=6, rgb=(0.0, 0.0, 0.12))

    return g, (gx, cy, gz)


def _add_chain_link(part, center, rx, rz, thick, rot_z=0.0, segs=8, rgb=(0.0, 0.0, 0.48)):
    """Build a solid rectangular-oval chain link around Z axis."""
    c = Vector(center)
    m = Matrix.Translation(c) @ Euler((0.0, 0.0, rot_z)).to_matrix().to_4x4()
    pts = []
    for k in range(segs):
        a = k * (2.0 * math.pi / segs)
        pts.append(m @ Vector((math.cos(a) * rx, 0.0, math.sin(a) * rz)))
    for k in range(segs):
        part.rod("camp_iron", pts[k], pts[(k + 1) % segs], thick, segs=5, rgb=rgb)


def _build_crane(px, py, fire_x, fire_y, top_z, lod):
    """Forged iron kettle crane post beside the boiler, pivoting over the fire."""
    c = pk.CampPart("crane")
    # Buried concrete collar footing around the post base.
    c.cyl("camp_concrete", 0.22, 0.19, 0.42, segs=9 if lod <= 1 else 6, loc=(px, py, -0.09), rgb=(0.82, 0.0, 0.15))

    # Vertical thick iron post buried to z = -0.30.
    c.cyl("camp_iron", 0.048, 0.045, top_z + 0.30, segs=10 if lod == 0 else (7 if lod == 1 else 5),
          loc=(px, py, (top_z - 0.30) * 0.5), rgb=(0.0, 0.0, 0.36))
    # Forged pivot collars on the post.
    c.cyl("camp_iron", 0.072, 0.072, 0.075, segs=10 if lod == 0 else 6, loc=(px, py, top_z - 0.06), rgb=(0.0, 0.0, 0.45))
    c.cyl("camp_iron", 0.072, 0.072, 0.075, segs=10 if lod == 0 else 6, loc=(px, py, top_z - 0.44), rgb=(0.0, 0.0, 0.45))

    # Horizontal boom swinging from post toward the center of the fire.
    dir_v = Vector((fire_x - px, fire_y - py, 0.0))
    dist = dir_v.length
    dir_n = dir_v.normalized()
    yaw = math.atan2(dir_n.y, dir_n.x)
    boom_z = top_z - 0.06
    p_end = Vector((px, py, boom_z)) + dir_n * (dist + 0.10)
    c.beam("camp_iron", (px, py, boom_z), p_end, 0.044, 0.062, roll=0.0, rgb=(0.0, 0.0, 0.40))

    # Diagonal tension brace from lower collar up to boom mid-span.
    p_low = Vector((px, py, top_z - 0.44))
    p_mid = Vector((px, py, boom_z - 0.02)) + dir_n * (dist * 0.56)
    c.beam("camp_iron", p_low, p_mid, 0.032, 0.036, rgb=(0.0, 0.0, 0.44))

    # Finial curl/cap at the boom tip so chain cannot slide off.
    tip = Vector((px, py, boom_z + 0.038)) + dir_n * (dist + 0.09)
    c.box("camp_iron", (0.048, 0.066, 0.088), loc=tip, rot=(0.0, 0.0, yaw), rgb=(0.0, 0.0, 0.50))

    # Hanging notched trammel bar + chain links + forged S-hook over the fire.
    hook_xy = Vector((px, py, 0.0)) + dir_n * (dist - 0.02)
    c.cyl("camp_iron", 0.056, 0.056, 0.050, segs=8 if lod == 0 else 6, loc=(hook_xy.x, hook_xy.y, boom_z), rgb=(0.0, 0.0, 0.48))
    if lod == 0:
        _add_chain_link(c, (hook_xy.x, hook_xy.y, boom_z - 0.075), 0.028, 0.042, 0.010, rot_z=yaw, segs=6)
        _add_chain_link(c, (hook_xy.x, hook_xy.y, boom_z - 0.145), 0.028, 0.042, 0.010, rot_z=yaw + math.pi * 0.5, segs=6)
        _add_chain_link(c, (hook_xy.x, hook_xy.y, boom_z - 0.215), 0.028, 0.042, 0.010, rot_z=yaw, segs=6)
        # S-hook silhouette
        c.rod("camp_iron", (hook_xy.x, hook_xy.y, boom_z - 0.245), (hook_xy.x + dir_n.x * 0.035, hook_xy.y + dir_n.y * 0.035, boom_z - 0.295), 0.011, segs=5, rgb=(0.0, 0.0, 0.14))
        c.rod("camp_iron", (hook_xy.x + dir_n.x * 0.035, hook_xy.y + dir_n.y * 0.035, boom_z - 0.295), (hook_xy.x - dir_n.x * 0.025, hook_xy.y - dir_n.y * 0.025, boom_z - 0.345), 0.011, segs=5, rgb=(0.0, 0.0, 0.14))
        c.rod("camp_iron", (hook_xy.x - dir_n.x * 0.025, hook_xy.y - dir_n.y * 0.025, boom_z - 0.345), (hook_xy.x + dir_n.x * 0.030, hook_xy.y + dir_n.y * 0.030, boom_z - 0.365), 0.010, segs=5, rgb=(0.0, 0.0, 0.14))
    else:
        c.rod("camp_iron", (hook_xy.x, hook_xy.y, boom_z - 0.02), (hook_xy.x, hook_xy.y, boom_z - 0.32), 0.016, segs=4, rgb=(0.0, 0.0, 0.42))

    # Notched rivet/pin on top of boom post cap.
    c.cyl("camp_iron", 0.056, 0.032, 0.04, segs=8 if lod == 0 else 5, loc=(px, py, top_z + 0.02), rgb=(0.0, 0.0, 0.28))

    return c, (px, py, 0.0)


def _add_split_log(part, center, length, radius, yaw, pitch, wedge_ang, rng, rgb=(0.35, 0.0, 0.15)):
    """Faceted quarter/third split driftwood log — never a plain smooth cylinder."""
    arc = math.radians(wedge_ang)
    n_arc = 5
    pts = [(0.0, 0.0)]
    for k in range(n_arc + 1):
        a = -arc * 0.5 + arc * (k / n_arc)
        r = radius * (0.90 + rng.uniform(-0.10, 0.12))
        pts.append((math.cos(a) * r, math.sin(a) * r))
    m = common.mtx(center, (pitch, math.pi * 0.5, yaw))
    part.prism("camp_plank", pts, length, matrix=m, rgb=rgb)


def _build_wood_pile(wx, wy, lod, rng):
    """Split driftwood rounds and salvaged plank ends stacked beside the boiler."""
    w = pk.CampPart("wood_pile")
    # Ground-contact bottom layer (slightly sunk so logs sit solidly in dust).
    if lod <= 1:
        logs = [
            ((wx - 0.16, wy - 0.22, 0.07), 0.72, 0.115, 0.32, 0.02, 118.0, (0.78, 0.0, 0.20)),
            ((wx + 0.04, wy - 0.08, 0.08), 0.68, 0.105, 0.18, -0.02, 105.0, (0.72, 0.0, 0.16)),
            ((wx + 0.20, wy + 0.08, 0.075), 0.74, 0.112, 0.42, 0.01, 130.0, (0.76, 0.0, 0.18)),
            ((wx - 0.08, wy + 0.20, 0.075), 0.66, 0.102, 0.25, 0.00, 112.0, (0.70, 0.0, 0.22)),
            # Second layer
            ((wx - 0.06, wy - 0.12, 0.18), 0.64, 0.095, 1.15, 0.05, 108.0, (0.42, 0.0, 0.14)),
            ((wx + 0.12, wy + 0.02, 0.18), 0.60, 0.092, 1.28, -0.04, 120.0, (0.38, 0.0, 0.12)),
            ((wx - 0.04, wy + 0.14, 0.175), 0.56, 0.088, 0.98, 0.06, 100.0, (0.44, 0.0, 0.15)),
            # Leaning split piece
            ((wx - 0.22, wy + 0.04, 0.28), 0.64, 0.095, 0.12, -0.52, 96.0, (0.32, 0.0, 0.18)),
            ((wx + 0.08, wy - 0.18, 0.32), 0.62, 0.092, -0.35, 0.38, 114.0, (0.28, 0.0, 0.14)),
            ((wx - 0.04, wy + 0.18, 0.34), 0.58, 0.088, 0.85, -0.30, 102.0, (0.26, 0.0, 0.16)),
        ]
        if lod == 1:
            logs = logs[:5]
        for loc, length, rad, yaw, pitch, wang, rgb in logs:
            _add_split_log(w, loc, length, rad, yaw, pitch, wang, rng, rgb=rgb)

        # Salvaged rough plank ends mixed into the firewood pile.
        planks = [
            ((wx + 0.06, wy - 0.26, 0.12), (0.64, 0.16, 0.048), (0.14, 0.08, 0.42), (0.48, 0.0, 0.22)),
            ((wx - 0.14, wy - 0.04, 0.32), (0.60, 0.15, 0.044), (-0.12, 0.22, 1.62), (0.28, 0.0, 0.18)),
            ((wx + 0.16, wy + 0.12, 0.38), (0.56, 0.14, 0.042), (0.28, -0.18, 0.85), (0.25, 0.0, 0.15)),
        ]
        for loc, sz, rot, rgb in (planks if lod == 0 else planks[:2]):
            w.box("camp_plank", sz, loc=loc, rot=rot, rgb=rgb, bevel=0.006)
    else:
        # Clean LOD2 silhouette stack.
        w.box("camp_plank", (0.66, 0.56, 0.28), loc=(wx, wy, 0.14), rot=(0.0, 0.0, 0.28), rgb=(0.55, 0.0, 0.20))
        w.box("camp_plank", (0.56, 0.34, 0.14), loc=(wx - 0.02, wy + 0.02, 0.31), rot=(0.05, 0.08, 1.25), rgb=(0.30, 0.0, 0.15))
    return w, (wx, wy, 0.0)


def _boiler_weathering_fn(cx, cy, base_z, r_out, thick):
    def paint(co, n, slot, cur):
        r, g, b = cur
        if slot == "camp_concrete":
            # Dust heavy near ground, soot slightly darkens inner ash bed.
            low = max(0.0, min(1.0, (0.38 - co.z) / 0.38))
            r = max(r, low * 0.88 + max(0.0, n.z) * 0.22)
            return r, g, b
        if slot == "camp_iron":
            rel_y = co.y - cy
            rel_z = co.z - base_z
            rad = math.hypot(rel_y, rel_z)
            # Inside bowl faces inward & below rim: heavy soot.
            in_bowl = (rad < r_out - thick * 0.45) and (co.z < base_z + 0.08) and (abs(co.x - cx) < 0.96)
            if in_bowl:
                b = max(b, 0.90)
                r = min(r, 0.18)
            # Rim lip: heat discoloration / scorch right along top edge.
            if abs(co.z - base_z) < 0.10 and abs(co.x - cx) < 1.02:
                b = max(b, 0.72)
            # Lower 0.40 m gets red canyon dust.
            low = max(0.0, min(1.0, (0.40 - co.z) / 0.40))
            r = max(r, low * 0.78)
            # Rust streak pattern running vertically down the outer belly.
            streak = 0.5 + 0.5 * math.sin(co.x * 11.5)
            if co.z < base_z - 0.08 and not in_bowl:
                b = max(b, 0.30 + 0.35 * streak * (1.0 - max(0.0, n.z)))
            return r, g, b
        return r, g, b
    return paint


def build_fire_boiler(lod=0, seed=505):
    pk.reset_scene()
    rng = random.Random(seed)

    # Dimensions inside 3.0 x 1.3 x 2.2 footprint.
    cx, cy = -0.10, -0.04
    base_z = 0.86
    length = 1.98
    r_out = 0.74
    thick = 0.042

    arc_segs = 18 if lod == 0 else (12 if lod == 1 else 6)
    x_segs = 8 if lod == 0 else (5 if lod == 1 else 2)

    body = pk.CampPart("fire_boiler")
    _add_boiler_body_clean(body, cx, cy, base_z, length, r_out, thick, arc_segs, x_segs, lod, rng)
    _add_cradle_stones(body, cx, cy, base_z, r_out, lod, rng)
    body.paint_fn(_boiler_weathering_fn(cx, cy, base_z, r_out, thick))
    root = body.to_object(origin=(0.0, 0.0, 0.0), parent=None)

    grate_part, grate_origin = _build_grate(cx, cy, base_z, lod)
    grate_part.to_object(origin=grate_origin, parent=root)

    crane_part, crane_origin = _build_crane(-1.24, 0.42, cx - 0.16, cy, 1.28, lod)
    crane_part.paint_fn(_boiler_weathering_fn(cx, cy, base_z, r_out, thick))
    crane_part.to_object(origin=crane_origin, parent=root)

    wood_part, wood_origin = _build_wood_pile(1.14, 0.38, lod, rng)
    wood_part.to_object(origin=wood_origin, parent=root)

    # Empties: rot_x(-pi/2) maps Blender local -Y (glTF local +Z) straight UP (+Y in glTF).
    pk.add_empty("fire", loc=(cx - 0.04, cy, base_z - 0.24), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    pk.add_empty("smoke", loc=(cx - 0.04, cy, base_z + 0.18), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)

    # Simple solid collision hull on LOD0 only (>= 0.35 m thick).
    if lod == 0:
        pk.add_colonly_box("fire_boiler-colonly", (2.18, 1.56, 1.16), loc=(cx, cy, 0.34), parent=root)
    return root


def main():
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    lods = ((0, "fire_boiler.glb"), (1, "fire_boiler_lod1.glb"), (2, "fire_boiler_lod2.glb"))
    for lod, fname in lods:
        root = build_fire_boiler(lod=lod)
        path = os.path.join(out_dir, fname)
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)

    if render_dir:
        pk.render_distances(
            os.path.join(out_dir, "fire_boiler.glb"), render_dir, "fire_boiler",
            target=(-0.05, 0.0, 0.58), size=3.0, distances=(12.0, 4.0, 1.0),
            extra_angle=(2.1, -2.4, 1.45), cam_height_bias=0.72, front_offset=0.82,
        )


if __name__ == "__main__":
    main()
