"""Camp parts batch C (1 & 2): ball_cradle and table_bench.

Exact Camp coordinates & conventions:
  - Build in Blender Z-up, front along -Y (-> glTF +Z), right along +X.
  - Foot/ground at z = 0, origin centered.
  - Uses only origin/t3/look-camp CampKit slots (camp_iron, camp_plate, camp_worn,
    camp_timber, camp_plank, camp_new_plank, camp_brass).
  - Vertex colour Color (COLOR_0): R = dust, G = wet/oil, B = rust/soot.
  - No lights, no collision nodes.
  - Exports base GLB (~3k-6k tris max) plus _lod1 and _lod2.
"""

import math
import os
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import parts_kit as pk  # noqa: E402


def _add_rail_profile(part, x_c, y0, y1, z_base, segs_y=12):
    """Real Vignoles I-section steel rail along Blender Y from y0 to y1.

    Foot width 0.148 m, total height 0.142 m (crown top at z_base + 0.142).
    Gleaming worn top crown uses camp_worn; web/foot use camp_iron.
    """
    # 12-point symmetric profile (x_off, z_off) CCW in X-Z plane looking along +Y.
    prof = [
        (-0.074, 0.000), ( 0.074, 0.000), ( 0.074, 0.016), ( 0.018, 0.032),
        ( 0.013, 0.094), ( 0.037, 0.108), ( 0.037, 0.128), ( 0.028, 0.142),
        (-0.028, 0.142), (-0.037, 0.128), (-0.037, 0.108), (-0.013, 0.094),
        (-0.018, 0.032), (-0.074, 0.016),
    ]
    n = len(prof)
    rings = []
    for k in range(segs_y + 1):
        t = k / segs_y
        y = y0 + (y1 - y0) * t
        # Tiny vertical dip near mid-span from years of heavy ball loads.
        sag = -0.004 * math.sin(t * math.pi)
        ring = [part.bm.verts.new(Vector((x_c + px, y, z_base + pz + sag))) for px, pz in prof]
        rings.append(ring)
    iron_faces, worn_faces = [], []
    for k in range(segs_y):
        a, b = rings[k], rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            f = part.bm.faces.new((a[i], b[i], b[j], a[j]))
            if i == 7:  # top running crown between (-0.028, 0.142) and (0.028, 0.142)
                worn_faces.append(f)
            else:
                iron_faces.append(f)
    cap0 = part.bm.faces.new(list(reversed(rings[0])))
    cap1 = part.bm.faces.new(rings[-1])
    iron_faces.extend((cap0, cap1))
    part.paint(iron_faces, "camp_iron", (0.28, 0.10, 0.56))
    part.paint(worn_faces, "camp_worn", (0.04, 0.06, 0.08))
    # Brighten lower foot ends with subtle dust.
    for f in iron_faces:
        for loop in f.loops:
            if loop.vert.co.z < z_base + 0.03:
                loop[part.col] = (0.48, 0.18, 0.62, 1.0)


def _add_curved_saddle(part, rail_x, rail_y, z_rail_top, side_sign, is_front, detail=2):
    """Curved boiler-ring / heavy-tyre saddle shoe bolted to a rail at (rail_x, rail_y).

    Sits cleanly over the rail head; inner curved steel face sweeps inward toward
    the R = 1.0 m ball centered at (0, 0, 0.98) while keeping the front +Z exit
    corridor between |x| < 0.86 clear below 0.20 m.
    """
    arc_segs = 10 if detail >= 2 else (7 if detail == 1 else 5)
    # Rail top at z = 0.302. Arc curves from outer bolt flange down/over rail then up inside.
    shoe_w = 0.28 if not is_front else 0.24
    # Center of curvature roughly matches ball side profile at this Y slice.
    inner_reach = 0.82 if not is_front else 0.89
    outer_x = rail_x + side_sign * 0.16
    top_z = z_rail_top + (0.34 if not is_front else 0.25)

    # Heavy riveted base shoe clamping over the rail head.
    part.box("camp_iron", (0.24, shoe_w + 0.06, 0.048),
             loc=(rail_x, rail_y, z_rail_top + 0.018), rgb=(0.18, 0.08, 0.50), bevel=0.006 if detail >= 1 else 0.0)
    # Side clamp jaws gripping rail head flange
    for s in (-1.0, 1.0):
        part.box("camp_iron", (0.042, shoe_w + 0.02, 0.095),
                 loc=(rail_x + s * 0.068, rail_y, z_rail_top - 0.026), rgb=(0.24, 0.12, 0.56))

    # Curved cut boiler-ring / tyre arch plate sweeping inward to cradle the ball flank.
    # Parametric arc in X-Z from inner high lip down/out onto rail shoe.
    thick = 0.038
    pts_xz = []
    for k in range(arc_segs + 1):
        t = k / arc_segs
        cx = side_sign * (inner_reach + (abs(rail_x) - inner_reach) * (t ** 1.15))
        cz = top_z - (top_z - (z_rail_top + 0.035)) * (t ** (1.35 if not is_front else 1.25))
        pts_xz.append((cx, cz))
    in_rows_f, in_rows_b, out_rows_f, out_rows_b = [], [], [], []
    y0, y1 = rail_y - shoe_w * 0.5, rail_y + shoe_w * 0.5
    for k, (cx, cz) in enumerate(pts_xz):
        p_prev = pts_xz[max(0, k - 1)]
        p_next = pts_xz[min(arc_segs, k + 1)]
        tx, tz = p_next[0] - p_prev[0], p_next[1] - p_prev[1]
        # True outward normal pointing away from the ball center at (0, 0, 0.98).
        out_dir_x = cx
        out_dir_z = cz - 0.98
        nx, nz = tz, -tx
        if nx * out_dir_x + nz * out_dir_z < 0.0:
            nx, nz = -nx, -nz
        nlen = max(1e-6, math.hypot(nx, nz))
        nx, nz = nx / nlen, nz / nlen
        in_rows_f.append(part.bm.verts.new(Vector((cx, y0, cz))))
        in_rows_b.append(part.bm.verts.new(Vector((cx, y1, cz))))
        out_rows_f.append(part.bm.verts.new(Vector((cx + nx * thick, y0, cz + nz * thick))))
        out_rows_b.append(part.bm.verts.new(Vector((cx + nx * thick, y1, cz + nz * thick))))

    plate_faces, worn_faces = [], []
    for k in range(arc_segs):
        f_in = part.bm.faces.new((in_rows_f[k], in_rows_b[k], in_rows_b[k + 1], in_rows_f[k + 1]))
        worn_faces.append(f_in)
        plate_faces.append(part.bm.faces.new((out_rows_f[k], out_rows_f[k + 1], out_rows_b[k + 1], out_rows_b[k])))
        plate_faces.append(part.bm.faces.new((in_rows_f[k], in_rows_f[k + 1], out_rows_f[k + 1], out_rows_f[k])))
        plate_faces.append(part.bm.faces.new((in_rows_b[k], out_rows_b[k], out_rows_b[k + 1], in_rows_b[k + 1])))
    plate_faces.append(part.bm.faces.new((in_rows_f[0], out_rows_f[0], out_rows_b[0], in_rows_b[0])))
    plate_faces.append(part.bm.faces.new((in_rows_f[-1], in_rows_b[-1], out_rows_b[-1], out_rows_f[-1])))
    part.paint(plate_faces, "camp_plate", (0.18, 0.08, 0.44))
    part.paint(worn_faces, "camp_worn", (0.04, 0.14, 0.10))
    all_sf = plate_faces + worn_faces
    bmesh.ops.recalc_face_normals(part.bm, faces=all_sf)
    pts_all = [v.co for f in all_sf for v in f.verts]
    cen = sum(pts_all, Vector()) / max(1, len(pts_all))
    vol = 0.0
    for f in all_sf:
        if len(f.verts) >= 3:
            v0 = f.verts[0].co - cen
            for i in range(1, len(f.verts) - 1):
                vol += v0.dot((f.verts[i].co - cen).cross(f.verts[i + 1].co - cen))
    if vol < 0.0:
        bmesh.ops.reverse_faces(part.bm, faces=all_sf)

    # Two triangular steel gusset ribs bracing the curved boiler plate onto the rail shoe.
    for gy in (rail_y - shoe_w * 0.34, rail_y + shoe_w * 0.34):
        pts = [
            (side_sign * (inner_reach + 0.04), z_rail_top + 0.025),
            (rail_x + side_sign * 0.09, z_rail_top + 0.025),
            (side_sign * (inner_reach + 0.06), top_z - 0.05),
        ]
        # Extrude thick gusset in Y via prism rotated into X-Z plane.
        m = Matrix.Translation((0.0, gy, 0.0)) @ Euler((math.pi * 0.5, 0.0, 0.0)).to_matrix().to_4x4()
        # Euler(+pi/2, 0, 0): local (x, y, z) -> (x, -z, y), so pass (x, z_off) cleanly.
        gf = part.prism("camp_iron", [(px, pz) for px, pz in pts], 0.024, matrix=m, rgb=(0.24, 0.10, 0.56))
        bmesh.ops.recalc_face_normals(part.bm, faces=gf)

    # Hardened rubber/tyre liner pad strip along inner face edge + forged rivets.
    if detail >= 1:
        for k in (0.25, 0.55, 0.85):
            rx = side_sign * (inner_reach + (abs(rail_x) - inner_reach) * k)
            rz = top_z - (top_z - (z_rail_top + 0.035)) * (k ** 1.3)
            for ry in (rail_y - shoe_w * 0.32, rail_y + shoe_w * 0.32):
                part.rivet("camp_iron", (rx, ry, rz + 0.008), (-side_sign * 0.7, 0.0, 0.7),
                           r=0.015, h=0.011, segs=6 if detail >= 2 else 5, rgb=(0.06, 0.06, 0.62))

    # Driven timber chock wedge behind the outer shoulder of each saddle.
    wx = outer_x + side_sign * 0.06
    w_pts = [(-0.08, 0.0), (0.09, 0.0), (-0.08, 0.11)] if side_sign > 0 else [(0.08, 0.0), (-0.09, 0.0), (0.08, 0.11)]
    wm = Matrix.Translation((wx - side_sign * 0.03, rail_y, z_rail_top + 0.002)) @ Euler((math.pi * 0.5, 0.0, 0.0)).to_matrix().to_4x4()
    part.prism("camp_new_plank", w_pts, 0.14, matrix=wm, rgb=(0.22, 0.06, 0.16))


def _add_chain_link(part, loc, rot, length=0.115, width=0.068, tube=0.015, segs=10):
    """Single elongated forged oval chain link."""
    m = Matrix.LocRotScale(Vector(loc), Euler(rot).to_quaternion(), Vector((1, 1, 1)))
    ring_n = 5
    loops = []
    for i in range(segs):
        a = i * (2.0 * math.pi / segs)
        cx = math.cos(a) * (length * 0.5)
        cy = math.sin(a) * (width * 0.5)
        tx, ty = -math.sin(a) * (length * 0.5), math.cos(a) * (width * 0.5)
        tl = math.hypot(tx, ty)
        nx, ny = ty / tl, -tx / tl
        row = []
        for j in range(ring_n):
            b = j * (2.0 * math.pi / ring_n)
            pt = Vector((cx + nx * math.cos(b) * tube, cy + ny * math.cos(b) * tube, math.sin(b) * tube))
            row.append(part.bm.verts.new(m @ pt))
        loops.append(row)
    faces = []
    for i in range(segs):
        i2 = (i + 1) % segs
        for j in range(ring_n):
            j2 = (j + 1) % ring_n
            faces.append(part.bm.faces.new((loops[i][j], loops[i2][j], loops[i2][j2], loops[i][j2])))
    part.paint(faces, "camp_iron", (0.28, 0.06, 0.58))


def build_ball_cradle(detail=2):
    pk.reset_scene()
    p = pk.CampPart("ball_cradle")

    # Three split weathered timber sleepers: 2.9 m across X, 0.24 m deep, 0.16 m tall.
    sleeper_ys = (-1.05, 0.0, 1.05)
    z_sleep_top = 0.16
    for idx, sy in enumerate(sleeper_ys):
        yaw = 0.012 * (idx - 1)
        p.box("camp_timber", (2.90, 0.24, z_sleep_top + 0.02),
              loc=(0.0, sy, (z_sleep_top - 0.02) * 0.5), rot=(0.0, 0.0, yaw),
              rgb=(0.36, 0.08, 0.28), bevel=0.016 if detail >= 1 else 0.0)
        # Anti-split iron S-plates hammered on both cut ends.
        for ex in (-1.452, 1.452):
            p.box("camp_iron", (0.014, 0.14, 0.042), loc=(ex, sy, 0.075), rot=(0.28, 0.0, 0.0), rgb=(0.18, 0.04, 0.62))
        # Forged tie plates + 4 square spikes holding each rail foot!
        for rx in (-1.12, 1.12):
            p.box("camp_plate", (0.26, 0.22, 0.018), loc=(rx, sy, z_sleep_top + 0.008), rgb=(0.28, 0.12, 0.56))
            if detail >= 1:
                for ox in (-0.095, 0.095):
                    for oy in (-0.065, 0.065):
                        p.box("camp_iron", (0.026, 0.026, 0.032),
                              loc=(rx + ox, sy + oy, z_sleep_top + 0.024), rgb=(0.14, 0.06, 0.64))

    # Two Vignoles steel rails: 3.0 m long along Y (-1.5..+1.5), 2.24 m center-to-center.
    z_rail_base = z_sleep_top + 0.016
    z_rail_top = z_rail_base + 0.142
    ry_segs = 12 if detail >= 2 else (8 if detail == 1 else 4)
    _add_rail_profile(p, -1.12, -1.50, 1.50, z_rail_base, segs_y=ry_segs)
    _add_rail_profile(p,  1.12, -1.50, 1.50, z_rail_base, segs_y=ry_segs)

    # Low cross tie-bar bolted between the two rails near the rear (+Y Blender / -Z glTF) — stays under 0.19 m!
    p.rod("camp_iron", (-1.10, 1.28, 0.13), (1.10, 1.28, 0.13), 0.022, segs=6, rgb=(0.30, 0.12, 0.58))

    # Two pairs of curved saddles 1.24 m apart (y = -0.62 front, +0.62 rear).
    for sy, is_front in ((-0.62, True), (0.62, False)):
        _add_curved_saddle(p, -1.12, sy, z_rail_top, -1.0, is_front, detail=detail)
        _add_curved_saddle(p,  1.12, sy, z_rail_top,  1.0, is_front, detail=detail)

    # Heavy forged mooring eye-bolt + draped iron chain on the left rear sleeper!
    ex, ey, ez = -1.28, 1.05, z_sleep_top + 0.01
    p.ring("camp_iron", 0.042, 0.068, 0.028, segs=10 if detail >= 1 else 6,
           loc=(ex, ey, ez + 0.055), rot=(math.pi * 0.5, 0.0, 0.3), rgb=(0.14, 0.08, 0.58))
    p.cyl("camp_iron", 0.036, 0.036, 0.042, segs=8, loc=(ex, ey, ez + 0.015), rgb=(0.20, 0.08, 0.56))
    if detail >= 1:
        chain_pts = [
            (-1.29, 1.01, 0.215, (0.25, 0.45, 0.15)),
            (-1.33, 0.93, 0.165, (1.28, 0.25, 0.45)),
            (-1.36, 0.85, 0.112, (0.18, 0.45, 0.72)),
            (-1.39, 0.77, 0.060, (1.35, 0.12, 1.02)),
            (-1.36, 0.68, 0.025, (0.06, 0.02, 1.28)),
            (-1.31, 0.59, 0.022, (1.52, 0.0, 1.15)),
            (-1.26, 0.50, 0.022, (0.05, 0.0, 0.94)),
            (-1.24, 0.41, 0.022, (1.52, 0.0, 0.62)),
        ]
        # Keep links contiguous so no link ever floats without a neighbour.
        for lx, ly, lz, lrot in (chain_pts if detail >= 2 else chain_pts[:6]):
            _add_chain_link(p, (lx, ly, lz), lrot, length=0.125, segs=10 if detail >= 2 else 6)
    else:
        p.rod("camp_iron", (-1.30, 1.00, 0.18), (-1.25, 0.30, 0.03), 0.026, segs=5, rgb=(0.26, 0.06, 0.58))

    return p.to_object(origin=(0.0, 0.0, 0.0))


# --- 2. table_bench: 4.0 m long, 0.76 m high, planks on axle stands, beer crates, cut sleeper ---

def _add_axle_stand(part, cx, cy, z_top, detail=2):
    """Welded 4-leg pyramidal steel axle stand with notched rack post & locking pin."""
    leg_top_z = z_top - 0.18
    # Four splayed angle-iron legs with square steel foot pads on the ground
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            bot = (cx + sx * 0.20, cy + sy * 0.19, 0.015)
            top = (cx + sx * 0.06, cy + sy * 0.06, leg_top_z)
            part.beam("camp_iron", bot, top, 0.036, 0.036, rgb=(0.26, 0.10, 0.48))
            part.box("camp_iron", (0.085, 0.085, 0.022), loc=(bot[0], bot[1], 0.011), rgb=(0.48, 0.10, 0.56))
    # Welded pyramidal collar sleeve & horizontal braces
    part.box("camp_plate", (0.17, 0.17, 0.075), loc=(cx, cy, leg_top_z), rgb=(0.18, 0.14, 0.44))
    for sz in (0.18, 0.36):
        f = 1.0 - (sz / leg_top_z) * 0.65
        for side in (-1.0, 1.0):
            part.box("camp_iron", (0.36 * f, 0.028, 0.032), loc=(cx, cy + side * 0.175 * f, sz), rgb=(0.30, 0.08, 0.50))
            part.box("camp_iron", (0.028, 0.34 * f, 0.032), loc=(cx + side * 0.185 * f, cy, sz), rgb=(0.30, 0.08, 0.50))
    # Rising forged rack post + locking pin + U-shaped saddle cradling the bench batten!
    part.box("camp_worn", (0.056, 0.056, 0.24), loc=(cx, cy, z_top - 0.14), rgb=(0.06, 0.10, 0.14))
    if detail >= 1:
        part.rod("camp_iron", (cx - 0.08, cy, leg_top_z + 0.01), (cx + 0.08, cy, leg_top_z + 0.01), 0.011, segs=5, rgb=(0.06, 0.08, 0.42))
    part.box("camp_plate", (0.14, 0.40, 0.026), loc=(cx, cy, z_top - 0.015), rgb=(0.12, 0.08, 0.44))
    for sy in (-0.19, 0.19):
        part.box("camp_plate", (0.14, 0.024, 0.058), loc=(cx, cy + sy, z_top + 0.014), rgb=(0.10, 0.08, 0.42))


def _add_beer_crate(part, cx, cy, z_bot, w, d, h, yaw=0.0, slot="camp_new_plank", detail=2):
    """Authentic slatted wooden crate with corner posts & hand-hold gaps."""
    m = Matrix.Translation((cx, cy, z_bot)) @ Euler((0.0, 0.0, yaw)).to_matrix().to_4x4()
    def local_box(b_slot, size, loc, rgb=(0.24, 0.06, 0.18)):
        before = set(part.bm.faces)
        res = bmesh.ops.create_cube(part.bm, size=1.0, matrix=m @ Matrix.Translation(loc) @ Matrix.Diagonal((*size, 1.0)))
        part.paint([f for f in part.bm.faces if f not in before], b_slot, rgb)

    # 4 inner corner cleats
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            local_box("camp_timber", (0.042, 0.042, h), (sx * (w * 0.5 - 0.028), sy * (d * 0.5 - 0.028), h * 0.5), (0.36, 0.08, 0.22))
    # Bottom floor boards
    local_box("camp_timber", (w - 0.03, d - 0.03, 0.024), (0.0, 0.0, 0.012), (0.42, 0.12, 0.26))
    # Horizontal side slats with real light gaps!
    slats = 3 if detail >= 1 else 2
    slat_h = (h - 0.04) / slats * 0.78
    for i in range(slats):
        sz = 0.035 + (i + 0.5) * ((h - 0.04) / slats)
        for sy in (-1.0, 1.0):
            local_box(slot, (w, 0.020, slat_h), (0.0, sy * (d * 0.5 - 0.010), sz), (0.20 + (0.14 if i == 0 else 0.0), 0.06, 0.16))
        for sx in (-1.0, 1.0):
            # Middle slat gets a tiny side gap hint for hand grips
            local_box(slot, (0.020, d - 0.04, slat_h), (sx * (w * 0.5 - 0.010), 0.0, sz), (0.20, 0.06, 0.16))
    # Iron corner strapping on top rim
    if detail >= 2:
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                local_box("camp_iron", (0.056, 0.056, 0.028), (sx * (w * 0.5 - 0.016), sy * (d * 0.5 - 0.016), h - 0.022), (0.14, 0.04, 0.56))


def _add_cut_sleeper_support(part, cx, cy, z_top, detail=2):
    """Upright cut railway sleeper stub with bolted angle-iron foot brackets."""
    part.box("camp_timber", (0.26, 0.42, z_top + 0.02),
             loc=(cx, cy, (z_top - 0.02) * 0.5),
             rgb=(0.36, 0.08, 0.28), bevel=0.016 if detail >= 1 else 0.0)
    # Bolted iron base shoe brackets anchoring sleeper to ground
    for sx in (-0.14, 0.14):
        part.box("camp_iron", (0.08, 0.44, 0.022), loc=(cx + sx, cy, 0.011), rgb=(0.48, 0.10, 0.58))
        part.box("camp_iron", (0.022, 0.44, 0.14), loc=(cx + math.copysign(0.132, sx), cy, 0.075), rgb=(0.34, 0.10, 0.56))
    # Iron anti-split hoop around upper waist
    part.box("camp_iron", (0.28, 0.44, 0.036), loc=(cx, cy, z_top - 0.11), rgb=(0.18, 0.06, 0.54))


def build_table_bench(detail=2):
    pk.reset_scene()
    p = pk.CampPart("table_bench")

    # Exact brief size: 4.0 m long along X, 0.76 m high top surface.
    length = 4.0
    top_z = 0.76
    plank_t = 0.065
    under_z = top_z - plank_t

    # Three distinct real salvage supports reaching up to under_z (0.695 m):
    # 1. Left: welded steel axle stand
    _add_axle_stand(p, -1.46, 0.0, under_z, detail=detail)
    # 2. Middle: cut railway sleeper stub with bolted angle-iron feet
    _add_cut_sleeper_support(p, 0.0, 0.0, under_z, detail=detail)
    # 3. Right: two stacked slatted wooden beer crates (slightly twisted!)
    _add_beer_crate(p, 1.46, 0.0, 0.0, 0.54, 0.46, 0.35, yaw=0.05, slot="camp_plank", detail=detail)
    _add_beer_crate(p, 1.45, 0.01, 0.35, 0.52, 0.44, under_z - 0.35, yaw=-0.04, slot="camp_new_plank", detail=detail)

    # Under-plank cross battens tying the two bench boards squarely over each support.
    for bx in (-1.46, 0.0, 1.46):
        p.box("camp_timber", (0.095, 0.42, 0.042), loc=(bx, 0.0, under_z - 0.018), rgb=(0.24, 0.08, 0.18))

    # Two thick weathered seat planks (4.0 m x 0.21 m each, real 2.5 cm gap between them).
    for i, oy in enumerate((-0.118, 0.118)):
        p.box("camp_plank", (length, 0.212, plank_t),
              loc=(0.015 * (i * 2 - 1), oy, top_z - plank_t * 0.5),
              rot=(0.0, 0.0, 0.004 * (i * 2 - 1)),
              rgb=(0.14, 0.04, 0.12 + i * 0.04), bevel=0.008 if detail >= 1 else 0.0)
    # Iron end-cleat bands keeping plank ends from splitting + domed carriage bolts!
    for ex in (-1.94, 1.94):
        p.box("camp_iron", (0.048, 0.46, 0.022), loc=(ex, 0.0, top_z - plank_t - 0.010), rgb=(0.22, 0.06, 0.52))
        if detail >= 1:
            for oy in (-0.118, 0.118):
                p.rivet("camp_worn", (ex, oy, top_z + 0.002), (0.0, 0.0, 1.0), r=0.012, h=0.007, segs=5, rgb=(0.04, 0.06, 0.18))
    if detail >= 2:
        for bx in (-1.46, 0.0, 1.46):
            for oy in (-0.15, -0.08, 0.08, 0.15):
                p.rivet("camp_worn", (bx, oy, top_z + 0.002), (0.0, 0.0, 1.0), r=0.011, h=0.006, segs=5, rgb=(0.04, 0.06, 0.18))

    return p.to_object(origin=(0.0, 0.0, 0.0))


def _export_with_lods(name, build_fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = build_fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"PARTC_OK {name}{suffix}.glb tris={vis_tris}")


def main():
    out_dir = pk.CAMP_MODELS
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                out_dir = args[i + 1]
    os.makedirs(out_dir, exist_ok=True)
    _export_with_lods("ball_cradle", build_ball_cradle, out_dir)
    _export_with_lods("table_bench", build_table_bench, out_dir)


if __name__ == "__main__":
    main()
