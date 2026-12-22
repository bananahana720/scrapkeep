"""Camp part 5 (Round 2): fire_boiler — deep riveted drum on CC0 rock scans with split wood & driftwood.

Spec (camp-parts-list.md + Round 2 review):
  Size: ~3.0 x 1.3 x 2.2. Drum belly curves cleanly IN under a wavy torch-cut rim with weld beads.
  Round riveted dished end-cap + bolted flue flange turned toward front (+Z glTF / toward the table).
  Cradle stones: real CC0 Poly Haven scans (namaqualand_boulder_02..06, rock_07, rock_09, stone_01),
                 decimated, slot world_rock_loose, half sunk into soil, blackened toward the fire.
  Wood pile: chunky split logs with bark ridges & uneven end grain + one long driftwood branch (w1_drift_b).
  Materials (3): camp_iron, world_rock_loose, camp_plank.
  Nodes: grate, crane, wood_pile, fire_boiler-colonly.
  Empties: fire, smoke (glTF local +Z points UP).
"""

import math
import os
import random
import sys

from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
SKETCH = os.path.normpath(os.path.join(BLENDER_ROOT, "..", ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import common  # noqa: E402
import parts_kit as pk  # noqa: E402

QUARRY_MODELS = os.path.expanduser("~/scrapkeep-fpa/quarry/raw/model")
DRIFT_GLB_L0 = os.path.join(SKETCH, "assets", "models", "rubble", "w1_drift_b_lod1.glb")
DRIFT_GLB_L1 = os.path.join(SKETCH, "assets", "models", "rubble", "w1_drift_b_lod2.glb")

ROCK_SCANS = [
    ("namaqualand_boulder_02", "namaqualand_boulder_02_2k.gltf"),
    ("namaqualand_boulder_03", "namaqualand_boulder_03_2k.gltf"),
    ("namaqualand_boulder_04", "namaqualand_boulder_04_2k.gltf"),
    ("namaqualand_boulder_05", "namaqualand_boulder_05_2k.gltf"),
    ("namaqualand_boulder_06", "namaqualand_boulder_06_2k.gltf"),
    ("rock_07", "rock_07_2k.gltf"),
    ("rock_09", "rock_09_2k.gltf"),
    ("stone_01", "stone_01_2k.gltf"),
]

# Boiler drum axis runs along Y (front-to-back) so the round riveted dished end faces front (-Y Blender / +Z glTF = toward table)!
DRUM_CX = -0.18
DRUM_CY = -0.02
DRUM_CENTER_Z = 0.84
DRUM_LEN = 1.92
DRUM_R = 0.68
DRUM_THICK = 0.038
# 228-degree arc (156..384° around cylinder axis): curves sharply IN under the cut top rim!
ARC_START_DEG = 148.0
ARC_END_DEG = 392.0


def _drum_arc_pt(a_t, y_t, r_val, inner=False):
    """Point on the deep cylindrical boiler drum running along Y."""
    ang = math.radians(ARC_START_DEG + a_t * (ARC_END_DEG - ARC_START_DEG))
    y = DRUM_CY - DRUM_LEN * 0.5 + y_t * DRUM_LEN
    # Subtle realistic heat warp & dent on lower side belly
    edge_w = max(0.0, 1.0 - min(a_t, 1.0 - a_t) * 6.5)
    warp = 0.008 * math.sin(y_t * math.pi * 2.0 + 0.5)
    # Torch-cut wavy top edge (organic slow wave + 2 irregular notches, never regular sawtooth)
    cut_wave = 0.0
    if edge_w > 0.0:
        side_ph = 0.0 if a_t < 0.5 else 2.1
        cut_wave = edge_w * (
            0.018 * math.sin(y_t * 14.0 + side_ph)
            + 0.010 * math.sin(y_t * 31.0 + side_ph * 1.6)
            - 0.026 * math.exp(-((y_t - (0.36 if a_t < 0.5 else 0.67)) / 0.07) ** 2)
        )
    r = r_val + warp
    x = DRUM_CX + math.cos(ang) * r
    z = DRUM_CENTER_Z + math.sin(ang) * r + cut_wave
    d2 = (y_t - 0.62) ** 2 * 14.0 + (a_t - 0.25) ** 2 * 16.0
    if d2 < 1.0 and not inner:
        dent = (1.0 - d2) ** 2 * 0.024
        x -= math.cos(ang) * dent
        z -= math.sin(ang) * dent
    return Vector((x, y, z))


def _add_drum_strap(part, y_center, width, r_in, r_out, segs, rgb=(0.0, 0.0, 0.44)):
    """Circumferential overlapping riveted strap hugging the curved drum belly."""
    a0 = math.radians(ARC_START_DEG + 2.0)
    a1 = math.radians(ARC_END_DEG - 2.0)
    rows = []
    for k in range(segs + 1):
        a = a0 + (a1 - a0) * k / segs
        ca, sa = math.cos(a), math.sin(a)
        pts = [
            (DRUM_CX + ca * r_in, y_center - width * 0.5, DRUM_CENTER_Z + sa * r_in),
            (DRUM_CX + ca * r_out, y_center - width * 0.5, DRUM_CENTER_Z + sa * r_out),
            (DRUM_CX + ca * r_out, y_center + width * 0.5, DRUM_CENTER_Z + sa * r_out),
            (DRUM_CX + ca * r_in, y_center + width * 0.5, DRUM_CENTER_Z + sa * r_in),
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


def _add_drum_shell_and_caps(part, lod, rng):
    r_out = DRUM_R
    r_in = DRUM_R - DRUM_THICK
    arc_segs = 22 if lod == 0 else (14 if lod == 1 else 8)
    y_segs = 10 if lod == 0 else (6 if lod == 1 else 3)

    grid_o, grid_i = [], []
    for iy in range(y_segs + 1):
        yt = iy / y_segs
        ro, ri = [], []
        for ia in range(arc_segs + 1):
            at = ia / arc_segs
            ro.append(part.bm.verts.new(_drum_arc_pt(at, yt, r_out, False)))
            ri.append(part.bm.verts.new(_drum_arc_pt(at, yt, r_in, True)))
        grid_o.append(ro)
        grid_i.append(ri)

    faces = []
    for iy in range(y_segs):
        for ia in range(arc_segs):
            faces.append(part.bm.faces.new((grid_o[iy][ia], grid_o[iy][ia + 1], grid_o[iy + 1][ia + 1], grid_o[iy + 1][ia])))
            faces.append(part.bm.faces.new((grid_i[iy][ia], grid_i[iy + 1][ia], grid_i[iy + 1][ia + 1], grid_i[iy][ia + 1])))
    # Torch-cut longitudinal lips
    for iy in range(y_segs):
        faces.append(part.bm.faces.new((grid_o[iy][0], grid_o[iy + 1][0], grid_i[iy + 1][0], grid_i[iy][0])))
        faces.append(part.bm.faces.new((grid_o[iy][arc_segs], grid_i[iy][arc_segs], grid_i[iy + 1][arc_segs], grid_o[iy + 1][arc_segs])))
    # End rims
    for ia in range(arc_segs):
        faces.append(part.bm.faces.new((grid_o[0][ia], grid_i[0][ia], grid_i[0][ia + 1], grid_o[0][ia + 1])))
        faces.append(part.bm.faces.new((grid_o[y_segs][ia], grid_o[y_segs][ia + 1], grid_i[y_segs][ia + 1], grid_i[y_segs][ia])))
    part.paint(faces, "camp_iron", (0.0, 0.0, 0.28))

    # Torch-cut slag beads along BOTH upper cut edges (real close-up detail!).
    if lod == 0:
        for ia_side, at in ((0, 0.0), (arc_segs, 1.0)):
            for k in range(18):
                yt = (k + rng.uniform(0.15, 0.85)) / 18.0
                pt = _drum_arc_pt(at, yt, (r_out + r_in) * 0.5, False)
                br = rng.uniform(0.011, 0.022)
                part.box("camp_iron", (br * 1.4, rng.uniform(0.026, 0.055), br * 1.3),
                         loc=pt + Vector((rng.uniform(-0.008, 0.008), 0.0, br * 0.25)),
                         rot=(rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(-0.3, 0.3)),
                         rgb=(0.04, 0.0, 0.78))

    # Round dished riveted end-caps at BOTH front (-Y Blender / +Z glTF toward table!) and back (+Y).
    for side in (-1, 1):
        ey = DRUM_CY + side * (DRUM_LEN * 0.5 - DRUM_THICK * 0.4)
        cap_r = r_out - 0.006
        oa, ia_v = [], []
        for ia in range(arc_segs + 1):
            ang = math.radians(ARC_START_DEG + (ARC_END_DEG - ARC_START_DEG) * (ia / arc_segs))
            x = DRUM_CX + math.cos(ang) * cap_r
            z = DRUM_CENTER_Z + math.sin(ang) * cap_r
            oa.append(part.bm.verts.new(Vector((x, ey + side * DRUM_THICK * 0.5, z))))
            ia_v.append(part.bm.verts.new(Vector((x, ey - side * DRUM_THICK * 0.5, z))))
        mid_z = DRUM_CENTER_Z - 0.04
        dish = side * (0.12 if lod <= 1 else 0.05)
        co = part.bm.verts.new(Vector((DRUM_CX, ey + side * DRUM_THICK * 0.5 + dish, mid_z)))
        ci = part.bm.verts.new(Vector((DRUM_CX, ey - side * DRUM_THICK * 0.5 + dish * 0.85, mid_z)))
        cf = []
        for ia in range(arc_segs):
            if side > 0:
                cf.append(part.bm.faces.new((co, oa[ia + 1], oa[ia])))
                cf.append(part.bm.faces.new((ci, ia_v[ia], ia_v[ia + 1])))
                cf.append(part.bm.faces.new((oa[ia], oa[ia + 1], ia_v[ia + 1], ia_v[ia])))
            else:
                cf.append(part.bm.faces.new((co, oa[ia], oa[ia + 1])))
                cf.append(part.bm.faces.new((ci, ia_v[ia + 1], ia_v[ia])))
                cf.append(part.bm.faces.new((oa[ia], ia_v[ia], ia_v[ia + 1], oa[ia + 1])))
        if side > 0:
            cf.append(part.bm.faces.new((co, oa[0], oa[-1])))
            cf.append(part.bm.faces.new((ci, ia_v[-1], ia_v[0])))
            cf.append(part.bm.faces.new((oa[-1], oa[0], ia_v[0], ia_v[-1])))
        else:
            cf.append(part.bm.faces.new((co, oa[-1], oa[0])))
            cf.append(part.bm.faces.new((ci, ia_v[0], ia_v[-1])))
            cf.append(part.bm.faces.new((oa[-1], ia_v[-1], ia_v[0], oa[0])))
        part.paint(cf, "camp_iron", (0.0, 0.0, 0.30))

        # Rivet ring around both round dished end rims (prominent silhouette facing table!).
        if lod == 0:
            n_end = 18
            for k in range(n_end):
                ang = math.radians(ARC_START_DEG + 6.0 + (ARC_END_DEG - ARC_START_DEG - 12.0) * (k / (n_end - 1)))
                rx = DRUM_CX + math.cos(ang) * (r_out - 0.048)
                rz = DRUM_CENTER_Z + math.sin(ang) * (r_out - 0.048)
                part.rivet("camp_iron", (rx, ey + side * (DRUM_THICK * 0.5 + 0.012), rz),
                           (0.0, side, 0.0), r=0.020, h=0.018, segs=6, rgb=(0.0, 0.0, 0.58))

    # Three circumferential lap straps hugging the rounded cylinder.
    strap_specs = [(DRUM_CY, 0.14), (DRUM_CY - DRUM_LEN * 0.5 + 0.07, 0.09), (DRUM_CY + DRUM_LEN * 0.5 - 0.07, 0.09)]
    if lod == 2:
        strap_specs = [(DRUM_CY, 0.14)]
    for sy, sw in strap_specs:
        _add_drum_strap(part, sy, sw, r_out - 0.008, r_out + 0.018, max(8, arc_segs - 2))

    # Staggered rivets along center strap (LOD 0/1)
    if lod == 0:
        for r_off in (-0.036, 0.036):
            for k in range(15):
                at = (k + (0.5 if r_off > 0 else 0.0)) / 15.0
                ang = math.radians(ARC_START_DEG + 8.0 + at * (ARC_END_DEG - ARC_START_DEG - 16.0))
                ca, sa = math.cos(ang), math.sin(ang)
                part.rivet("camp_iron",
                           (DRUM_CX + ca * (r_out + 0.018), DRUM_CY + r_off, DRUM_CENTER_Z + sa * (r_out + 0.018)),
                           (ca, 0.0, sa), r=0.018, h=0.014, segs=5, rgb=(0.0, 0.0, 0.56))
    elif lod == 1:
        for k in range(9):
            ang = math.radians(ARC_START_DEG + 10.0 + (k / 8.0) * (ARC_END_DEG - ARC_START_DEG - 20.0))
            ca, sa = math.cos(ang), math.sin(ang)
            part.rivet("camp_iron",
                       (DRUM_CX + ca * (r_out + 0.018), DRUM_CY, DRUM_CENTER_Z + sa * (r_out + 0.018)),
                       (ca, 0.0, sa), r=0.020, h=0.015, segs=5, rgb=(0.0, 0.0, 0.54))

    # Prominent round bolted flue collar & blind plate jutting cleanly out of the FRONT round end!
    if lod <= 1:
        fy = DRUM_CY - DRUM_LEN * 0.5 - 0.20
        fz = DRUM_CENTER_Z - 0.08
        part.cyl("camp_iron", 0.175, 0.175, 0.28, segs=14 if lod == 0 else 8,
                 loc=(DRUM_CX + 0.04, fy + 0.04, fz), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.44))
        part.cyl("camp_iron", 0.245, 0.245, 0.038, segs=14 if lod == 0 else 8,
                 loc=(DRUM_CX + 0.04, fy - 0.11, fz), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.52))
        part.cyl("camp_iron", 0.205, 0.205, 0.024, segs=12 if lod == 0 else 8,
                 loc=(DRUM_CX + 0.04, fy - 0.14, fz), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.36))
        if lod == 0:
            for k in range(8):
                a = k * (2.0 * math.pi / 8.0)
                part.hex_bolt("camp_iron",
                              (DRUM_CX + 0.04 + math.cos(a) * 0.19, fy - 0.152, fz + math.sin(a) * 0.19),
                              (0.0, -1.0, 0.0), r=0.017, h=0.016, rgb=(0.0, 0.0, 0.62))

        # Smaller inspection handhole on the back end.
        by = DRUM_CY + DRUM_LEN * 0.5 + 0.09
        part.cyl("camp_iron", 0.13, 0.13, 0.10, segs=10 if lod == 0 else 6,
                 loc=(DRUM_CX - 0.06, by, DRUM_CENTER_Z - 0.12), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.48))

    # Inner ash mound + charred split wood stubs resting solidly inside the bowl.
    part.rock("camp_concrete" if False else "world_rock_loose",
              (DRUM_CX, DRUM_CY + 0.04, DRUM_CENTER_Z - 0.44), (0.48, 0.68, 0.22),
              rng, segs_u=5, flat_top=0.45, rgb=(0.18, 0.0, 0.94))
    if lod <= 1:
        char_logs = [
            ((DRUM_CX - 0.12, DRUM_CY - 0.38, DRUM_CENTER_Z - 0.28), (DRUM_CX + 0.14, DRUM_CY + 0.24, DRUM_CENTER_Z - 0.16), 0.068),
            ((DRUM_CX + 0.18, DRUM_CY - 0.28, DRUM_CENTER_Z - 0.26), (DRUM_CX - 0.16, DRUM_CY + 0.32, DRUM_CENTER_Z - 0.15), 0.062),
            ((DRUM_CX - 0.22, DRUM_CY + 0.02, DRUM_CENTER_Z - 0.28), (DRUM_CX + 0.12, DRUM_CY + 0.52, DRUM_CENTER_Z - 0.20), 0.058),
        ]
        for a, b, rad in char_logs:
            part.rod("camp_plank", a, b, rad, segs=6 if lod == 0 else 5, r2=rad * 0.80, rgb=(0.04, 0.0, 0.96))


def _add_rock_scan_cradle(part, lod, rng):
    """Real CC0 Poly Haven boulder scans cradling the rounded boiler belly, half-sunk & blackened toward fire."""
    fire_pos = Vector((DRUM_CX, DRUM_CY, DRUM_CENTER_Z - 0.15))

    def rock_vc(co, n):
        # Blackened toward the fire (blue = soot/dark varnish), red dust on upward faces & near ground.
        dist = (co - fire_pos).length
        fire_soot = max(0.0, min(1.0, 1.0 - (dist - 0.55) / 0.85))
        up = max(0.0, n.z)
        low = max(0.0, min(1.0, (0.28 - co.z) / 0.30))
        dust = max(low * 0.82, (up ** 1.8) * 0.45) * (1.0 - fire_soot * 0.45)
        return (dust, 0.0, max(0.18, fire_soot * 0.92))

    # Placement ring visibly cradling the raised drum belly (half sunk below z=0, tops peaking 0.28..0.44 m!).
    placements = [
        (0, (-0.72, -0.72, 0.14), 0.78, (0.0, 0.0, 0.4)),
        (1, (-0.84,  0.02, 0.12), 0.76, (0.0, 0.0, 1.5)),
        (2, (-0.72,  0.72, 0.14), 0.80, (0.0, 0.0, 2.7)),
        (3, ( 0.36, -0.72, 0.14), 0.76, (0.0, 0.0, 0.9)),
        (4, ( 0.48,  0.04, 0.12), 0.78, (0.0, 0.0, 3.8)),
        (5, ( 0.36,  0.74, 0.14), 0.74, (0.0, 0.0, 5.1)),
        (6, (-0.18, -0.92, 0.08), 0.72, (0.0, 0.0, 2.1)),
        (7, (-0.18,  0.94, 0.08), 0.72, (0.0, 0.0, 4.4)),
    ]
    if lod == 2:
        placements = placements[:6]
    tris_per_rock = 110 if lod == 0 else (56 if lod == 1 else 28)

    for scan_i, loc, sz, rot in placements:
        folder, fname = ROCK_SCANS[scan_i % len(ROCK_SCANS)]
        gltf = os.path.join(QUARRY_MODELS, folder, fname)
        part.import_scan(
            "world_rock_loose", gltf, center=loc, target_size=sz, rot=rot,
            target_tris=tris_per_rock, rgb_fn=rock_vc, sink_z=-0.29,
            scale_xyz=(1.0, 1.0, 2.05),
        )


def _build_grate(lod):
    """Welded rebar grate resting cleanly across the rear 60% of the curved mouth."""
    g = pk.CampPart("grate")
    rim_half_x = DRUM_R * abs(math.cos(math.radians(ARC_START_DEG)))
    gw = rim_half_x * 2.0 + 0.04
    gd = 1.06
    gy = DRUM_CY + 0.16
    gz = DRUM_CENTER_Z + DRUM_R * math.sin(math.radians(ARC_START_DEG)) + 0.015
    bar_r = 0.013

    for sy in (-1.0, 1.0):
        g.box("camp_iron", (gw, 0.036, 0.040), loc=(DRUM_CX, gy + sy * (gd * 0.5 - 0.02), gz), rgb=(0.0, 0.0, 0.72))
    for sx in (-1.0, 1.0):
        g.box("camp_iron", (0.036, gd, 0.040), loc=(DRUM_CX + sx * (gw * 0.5), gy, gz), rgb=(0.0, 0.0, 0.72))
    if lod <= 1:
        for sy in (-0.34, 0.34):
            for sx in (-1.0, 1.0):
                tx = DRUM_CX + sx * (gw * 0.5 + 0.032)
                dx = DRUM_CX + sx * (gw * 0.5 + 0.068)
                g.box("camp_iron", (0.088, 0.048, 0.022), loc=(tx, gy + sy, gz + 0.022), rgb=(0.0, 0.0, 0.64))
                g.box("camp_iron", (0.024, 0.048, 0.095), loc=(dx, gy + sy, gz - 0.018), rgb=(0.0, 0.0, 0.64))

    n_bars = 8 if lod == 0 else (5 if lod == 1 else 3)
    for i in range(n_bars):
        t = (i + 0.5) / n_bars
        by = gy - gd * 0.45 + t * gd * 0.90
        sag = 0.018 * math.sin(t * math.pi)
        p0 = (DRUM_CX - gw * 0.48, by, gz + 0.004)
        pm = (DRUM_CX, by, gz + 0.004 - sag)
        p1 = (DRUM_CX + gw * 0.48, by, gz + 0.004)
        if lod == 0:
            g.rod("camp_iron", p0, pm, bar_r, segs=5, rgb=(0.0, 0.0, 0.80))
            g.rod("camp_iron", pm, p1, bar_r, segs=5, rgb=(0.0, 0.0, 0.80))
        else:
            g.rod("camp_iron", p0, p1, bar_r * 1.1, segs=4, rgb=(0.0, 0.0, 0.80))

    if lod <= 1:
        for tx in (-0.24, 0.24):
            g.box("camp_iron", (0.028, gd - 0.04, 0.018), loc=(DRUM_CX + tx, gy, gz - 0.022), rgb=(0.0, 0.0, 0.86))
    return g, (DRUM_CX, gy, gz)


def _add_chain_link(part, center, rx, rz, thick, rot_z=0.0, segs=6, rgb=(0.0, 0.0, 0.48)):
    c = Vector(center)
    m = Matrix.Translation(c) @ Euler((0.0, 0.0, rot_z)).to_matrix().to_4x4()
    pts = [m @ Vector((math.cos(k * 2.0 * math.pi / segs) * rx, 0.0, math.sin(k * 2.0 * math.pi / segs) * rz)) for k in range(segs)]
    for k in range(segs):
        part.rod("camp_iron", pts[k], pts[(k + 1) % segs], thick, segs=5, rgb=rgb)


def _build_crane(lod):
    px, py = -1.12, 0.36
    top_z = 1.48
    c = pk.CampPart("crane")
    # Real rock collar buried under post footing!
    c.cyl("camp_iron", 0.14, 0.11, 0.36, segs=8 if lod <= 1 else 5, loc=(px, py, -0.10), rgb=(0.75, 0.0, 0.55))
    c.cyl("camp_iron", 0.046, 0.043, top_z + 0.30, segs=8 if lod == 0 else (6 if lod == 1 else 5),
          loc=(px, py, (top_z - 0.30) * 0.5), rgb=(0.0, 0.0, 0.38))
    c.cyl("camp_iron", 0.072, 0.072, 0.072, segs=8 if lod == 0 else 6, loc=(px, py, top_z - 0.06), rgb=(0.0, 0.0, 0.48))
    c.cyl("camp_iron", 0.072, 0.072, 0.072, segs=8 if lod == 0 else 6, loc=(px, py, top_z - 0.44), rgb=(0.0, 0.0, 0.48))

    fire_xy = Vector((DRUM_CX - 0.04, DRUM_CY + 0.06, 0.0))
    dir_v = fire_xy - Vector((px, py, 0.0))
    dist = dir_v.length
    dir_n = dir_v.normalized()
    yaw = math.atan2(dir_n.y, dir_n.x)
    boom_z = top_z - 0.06
    p_end = Vector((px, py, boom_z)) + dir_n * (dist + 0.08)
    c.beam("camp_iron", (px, py, boom_z), p_end, 0.042, 0.058, rgb=(0.0, 0.0, 0.42))
    c.beam("camp_iron", (px, py, top_z - 0.44), Vector((px, py, boom_z - 0.02)) + dir_n * (dist * 0.56), 0.030, 0.034, rgb=(0.0, 0.0, 0.45))
    c.box("camp_iron", (0.048, 0.064, 0.084), loc=Vector((px, py, boom_z + 0.036)) + dir_n * (dist + 0.07), rot=(0.0, 0.0, yaw), rgb=(0.0, 0.0, 0.50))

    hook_xy = Vector((px, py, 0.0)) + dir_n * (dist - 0.02)
    if lod == 0:
        _add_chain_link(c, (hook_xy.x, hook_xy.y, boom_z - 0.075), 0.028, 0.042, 0.010, rot_z=yaw, segs=6)
        _add_chain_link(c, (hook_xy.x, hook_xy.y, boom_z - 0.145), 0.028, 0.042, 0.010, rot_z=yaw + math.pi * 0.5, segs=6)
        c.rod("camp_iron", (hook_xy.x, hook_xy.y, boom_z - 0.18), (hook_xy.x + dir_n.x * 0.035, hook_xy.y + dir_n.y * 0.035, boom_z - 0.24), 0.011, segs=5, rgb=(0.0, 0.0, 0.14))
        c.rod("camp_iron", (hook_xy.x + dir_n.x * 0.035, hook_xy.y + dir_n.y * 0.035, boom_z - 0.24), (hook_xy.x - dir_n.x * 0.025, hook_xy.y - dir_n.y * 0.025, boom_z - 0.30), 0.011, segs=5, rgb=(0.0, 0.0, 0.14))
    else:
        c.rod("camp_iron", (hook_xy.x, hook_xy.y, boom_z - 0.02), (hook_xy.x, hook_xy.y, boom_z - 0.28), 0.015, segs=4, rgb=(0.0, 0.0, 0.42))
    return c, (px, py, 0.0)


def _add_chunky_split_log(part, center, length, radius, yaw, pitch, wedge_deg, rng, dust_r=0.55):
    """Chunky quarter/half split firewood log with rough bark ridges & uneven sawn end grain."""
    arc = math.radians(wedge_deg)
    n_arc = 7
    pts = [(0.0, 0.0)]
    for k in range(n_arc + 1):
        a = -arc * 0.5 + arc * (k / n_arc)
        # Rough bark ridge bumps on curved outer edge
        bark = 1.0 + 0.12 * math.sin(k * 2.1 + rng.uniform(0.0, 0.8)) + rng.uniform(-0.07, 0.09)
        r = radius * bark
        pts.append((math.cos(a) * r, math.sin(a) * r))
    m = common.mtx(center, (pitch, math.pi * 0.5, yaw))
    faces = part.prism("camp_plank", pts, length, matrix=m, rgb=(dust_r, 0.0, 0.22))
    # Paint split flat inner faces brighter/cleaner, bark faces darker with blue rust/char.
    def paint_log(co, n, slot, cur):
        r, g, b = cur
        if abs(co.z - center[2]) > radius * 0.35 and n.z > 0.45:
            return r, g, max(b, 0.48)
        return r, g, b
    part.paint_fn(paint_log, faces)


def _build_wood_pile(lod, rng):
    """Chunky split logs with bark & end grain plus one real long driftwood branch (w1_drift_b)."""
    wx, wy = 0.96, 0.22
    w = pk.CampPart("wood_pile")

    # Make sure ground-contact logs extend down to touch soil solidly (prevents L35 float warnings).
    logs = [
        ((wx - 0.12, wy - 0.28, 0.04), 0.72, 0.16, 0.32, 0.02, 138.0, 0.72),
        ((wx + 0.14, wy - 0.04, 0.05), 0.76, 0.17, 0.18, -0.02, 152.0, 0.68),
        ((wx + 0.02, wy + 0.22, 0.04), 0.70, 0.15, 0.42, 0.01, 128.0, 0.70),
        ((wx + 0.04, wy - 0.14, 0.18), 0.68, 0.14, 1.18, 0.05, 118.0, 0.42),
        ((wx + 0.16, wy + 0.08, 0.19), 0.64, 0.14, 1.32, -0.05, 140.0, 0.38),
        ((wx - 0.08, wy + 0.12, 0.29), 0.62, 0.13, 0.64, -0.24, 112.0, 0.28),
    ]
    if lod == 1:
        logs = logs[:4]
    elif lod == 2:
        logs = logs[:3]
    for loc, length, rad, yaw, pitch, wang, dr in logs:
        _add_chunky_split_log(w, loc, length, rad, yaw, pitch, wang, rng, dust_r=dr)

    # One long gnarled driftwood branch imported from w1_drift_b (resting on logs & soil).
    drift_src = DRIFT_GLB_L0 if lod == 0 else DRIFT_GLB_L1
    if os.path.isfile(drift_src):
        w.import_scan(
            "camp_plank", drift_src,
            center=(wx + 0.06, wy - 0.22, 0.12),
            target_size=1.45,
            rot=(0.12, 0.08, 1.24),
            target_tris=320 if lod == 0 else (140 if lod == 1 else 60),
            rgb_fn=lambda co, n: (max(0.25, (0.35 - co.z) * 1.8), 0.0, 0.18),
            sink_z=-0.08,
        )
    return w, (wx, wy, 0.0)


def _drum_weathering(co, n, slot, cur):
    r, g, b = cur
    if slot != "camp_iron":
        return r, g, b
    rel_x = co.x - DRUM_CX
    rel_z = co.z - DRUM_CENTER_Z
    rad = math.hypot(rel_x, rel_z)
    in_bowl = rad < DRUM_R - DRUM_THICK * 0.45 and abs(co.y - DRUM_CY) < DRUM_LEN * 0.5
    if in_bowl:
        b = max(b, 0.90)
        r = min(r, 0.20)
    low = max(0.0, min(1.0, (0.40 - co.z) / 0.40))
    r = max(r, low * 0.78)
    streak = 0.5 + 0.5 * math.sin(co.y * 12.5)
    if co.z < DRUM_CENTER_Z and not in_bowl:
        b = max(b, 0.32 + 0.30 * streak * (1.0 - max(0.0, n.z)))
    return r, g, b


def build_fire_boiler(lod=0, seed=520):
    pk.reset_scene()
    rng = random.Random(seed)

    body = pk.CampPart("fire_boiler")
    _add_drum_shell_and_caps(body, lod, rng)
    _add_rock_scan_cradle(body, lod, rng)
    body.paint_fn(_drum_weathering)
    root = body.to_object(origin=(0.0, 0.0, 0.0))

    grate_p, grate_o = _build_grate(lod)
    grate_p.to_object(origin=grate_o, parent=root)

    crane_p, crane_o = _build_crane(lod)
    crane_p.to_object(origin=crane_o, parent=root)

    wood_p, wood_o = _build_wood_pile(lod, rng)
    wood_p.to_object(origin=wood_o, parent=root)

    pk.add_empty("fire", loc=(DRUM_CX, DRUM_CY, DRUM_CENTER_Z - 0.16), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    pk.add_empty("smoke", loc=(DRUM_CX, DRUM_CY, DRUM_CENTER_Z + 0.52), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    if lod == 0:
        pk.add_colonly_box("fire_boiler-colonly", (1.62, 2.24, 1.18), loc=(DRUM_CX, DRUM_CY, 0.44), parent=root)
    return root


def main():
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for lod, fname in ((0, "fire_boiler.glb"), (1, "fire_boiler_lod1.glb"), (2, "fire_boiler_lod2.glb")):
        root = build_fire_boiler(lod=lod)
        path = os.path.join(out_dir, fname)
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)


if __name__ == "__main__":
    main()
