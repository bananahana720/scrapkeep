"""Dam Warden pieces #10 & #11: dw_timber.glb & dw_timber_broken.glb (15 x 1.8 x 1.8 m).

Round 3:
  - Uses the shared `canal_timber` slot (`t3/secret-spots` W1_PBR_SETS["canal_timber"],
    dressed by `SpillwayScenery.dress_w1_slots(root)`, NO world-height `low_wet` darkening).
  - Same weathered wood tone across all three thirds (no dark charcoal `Third_2`).
  - Fresh broken interior is honey brown around (0.62, 0.45, 0.27) with fibre lines along
    the grain — never white!
  - 12 thick-rooted splinters per broken end (4x3 wood-fiber grid = 12 per end, within the
    8-12 target), snapped at widely varied lengths, with a few outer splinters retaining a
    strip of weathered bark on their outward face.

Pivot:
  dw_timber: centre (0, 0, 0). Budget: <= 800 tris, <= 2 draws.
  dw_timber_broken: nodes Third_1 (-5,0,0), Third_2 (0,0,0), Third_3 (+5,0,0).
  Budget: <= 2,400 tris (800 x 3), <= 6 draws (5 draws used).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_timber.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, g, gbeam, hn  # noqa: E402
import common  # noqa: E402

# Outer weathered bark shade multipliers for `canal_timber` (same tone on all 3 thirds!)
C_OUT_TOP = (0.96, 0.94, 0.88)     # lightly sun-bleached weathered wood top
C_OUT_SIDE = (0.86, 0.83, 0.78)    # weathered canal wood side
C_OUT_UNDER = (0.68, 0.65, 0.60)   # soft underside shadow

# Fresh torn wood: honey brown ~ (0.62, 0.45, 0.27) with grain-aligned fibre variation
C_HONEY_LT = (0.68, 0.50, 0.30)
C_HONEY_MD = (0.62, 0.45, 0.27)
C_HONEY_DK = (0.50, 0.35, 0.20)


def _setup_timber_slots():
    dw.setup_dw_slots()
    # Match t3/secret-spots W1_PBR_SETS["canal_timber"] (kind_id 16, no world-height low_wet crush)
    common.SLOTS["canal_timber"] = {"vc": True, "rough": 0.86, "metal": 0.0}


def _add_intact_dog(part, cx, color=dw.C_IRON_DK):
    cbox(part, "sluice_iron", (0.44, 1.74, 1.74), (cx, 0.0, 0.0), color, ch=0.025)
    cbox(part, "sluice_iron", (0.30, 0.16, 0.50), (cx, 0.82, 0.0), dw.C_IRON_BRIGHT, ch=0.015)


def _add_bent_dog(part, cx):
    cbox(part, "sluice_iron", (0.44, 0.22, 1.72), (cx, -0.78, 0.0), dw.C_IRON_DK, ch=0.02)
    cbox(part, "sluice_iron", (0.44, 1.66, 0.22), (cx, 0.0, 0.78), dw.C_IRON_DK, ch=0.02)
    gbeam(part, "sluice_iron", (cx, -0.76, -0.78), (cx, 0.86, -1.28), 0.42, dw.C_IRON, h=0.18)
    gbeam(part, "sluice_iron", (cx, 0.78, 0.76), (cx + 0.16, 1.24, -0.22), 0.40, dw.C_RUST, h=0.18)
    cbox(part, "sluice_iron", (0.28, 0.22, 0.46), (cx + 0.16, 1.20, -0.02),
         dw.C_IRON_BRIGHT, ch=0.015, rot=(0.35, 0.0, 0.28))


def _outer_face_color(ny):
    if ny > 0.45:
        return C_OUT_TOP
    if ny < -0.45:
        return C_OUT_UNDER
    return C_OUT_SIDE


def _section_uv_coords(ny_cells=3, nz_cells=4, half_s=0.80, chamfer=0.055):
    """(ny_cells+1) x (nz_cells+1) cross-section grid (3 x 4 = 12 thick splinters per break)."""
    pts = []
    for iy in range(ny_cells + 1):
        ty = (iy / float(ny_cells)) * 2.0 - 1.0
        row = []
        for iz in range(nz_cells + 1):
            tz = (iz / float(nz_cells)) * 2.0 - 1.0
            y = ty * half_s
            z = tz * half_s
            if abs(ty) > 0.99 and abs(tz) > 0.99:
                y *= (half_s - chamfer) / half_s
                z *= (half_s - chamfer) / half_s
            row.append((y, z))
        pts.append(row)
    return pts


def _perimeter_indices(ny_c, nz_c):
    ring = []
    for iz in range(nz_c):
        ring.append((0, iz))
    for iy in range(ny_c):
        ring.append((iy, nz_c))
    for iz in range(nz_c, 0, -1):
        ring.append((ny_c, iz))
    for iy in range(ny_c, 0, -1):
        ring.append((iy, 0))
    return ring


def _build_torn_segment(part, x_min, x_max, torn_min, torn_max, seed):
    """Closed manifold timber segment using `canal_timber`.
    Each torn end has 12 (3x4) thick-rooted splinters at varied lengths, honey-brown
    wood fibres inside, and outer splinters carrying strips of weathered bark."""
    bm = part.bm
    ny_c, nz_c = 3, 4
    sec = _section_uv_coords(ny_cells=ny_c, nz_cells=nz_c, half_s=0.80, chamfer=0.055)
    ring_idx = _perimeter_indices(ny_c, nz_c)
    m_ring = len(ring_idx)

    if torn_min and torn_max:
        mid_lo = max(x_min + 0.15, -0.55)
        mid_hi = min(x_max - 0.15, +0.55)
        stations = [x_min, mid_lo, mid_hi, x_max]
    elif torn_max:
        stations = [x_min, x_max - 0.72, x_max]
    elif torn_min:
        stations = [x_min, x_min + 0.72, x_max]
    else:
        stations = [x_min, x_max]

    def _rim_tear_x(iy, iz, sign_x, st_seed):
        h1 = hn(st_seed, iy * 3 + 1, iz * 5 + 2)
        h2 = hn(st_seed + 19, iz * 7 + 3, iy * 2 + 5)
        return sign_x * (-0.52 + 0.90 * (0.62 * h1 + 0.38 * h2))

    grids = []
    for s_idx, sx in enumerate(stations):
        is_lo_end = (s_idx == 0)
        is_hi_end = (s_idx == len(stations) - 1)
        g_verts = [[None] * (nz_c + 1) for _ in range(ny_c + 1)]
        for iy in range(ny_c + 1):
            for iz in range(nz_c + 1):
                on_edge = (iy == 0 or iy == ny_c or iz == 0 or iz == nz_c)
                if not on_edge and not (is_lo_end or is_hi_end):
                    continue
                y, z = sec[iy][iz]
                x = sx
                if is_lo_end and torn_min:
                    x += _rim_tear_x(iy, iz, -1.0, seed + 101) if on_edge else -(-0.36 + 0.56 * hn(seed + 131, iy, iz))
                elif is_hi_end and torn_max:
                    x += _rim_tear_x(iy, iz, +1.0, seed + 202) if on_edge else (-0.36 + 0.56 * hn(seed + 233, iy, iz))
                g_verts[iy][iz] = bm.verts.new(Vector(g(x, y, z)))
        grids.append(g_verts)

    outer_faces = []
    for s_idx in range(len(stations) - 1):
        g0, g1 = grids[s_idx], grids[s_idx + 1]
        for k in range(m_ring):
            kn = (k + 1) % m_ring
            a = g0[ring_idx[k][0]][ring_idx[k][1]]
            b = g0[ring_idx[kn][0]][ring_idx[kn][1]]
            c = g1[ring_idx[kn][0]][ring_idx[kn][1]]
            d = g1[ring_idx[k][0]][ring_idx[k][1]]
            outer_faces.append(bm.faces.new((a, b, c, d)))

    part.paint(outer_faces, "canal_timber", C_OUT_SIDE)
    for f in outer_faces:
        col = _outer_face_color(f.normal.z)
        out = common.rgba(col)
        for lp in f.loops:
            lp[part.col] = out

    def _finish_end(g_end, sign_x, is_torn, end_seed):
        base_faces = []
        for iy in range(ny_c):
            for iz in range(nz_c):
                v00 = g_end[iy][iz]
                v10 = g_end[iy + 1][iz]
                v11 = g_end[iy + 1][iz + 1]
                v01 = g_end[iy][iz + 1]
                f = bm.faces.new((v00, v10, v11, v01) if sign_x > 0 else (v00, v01, v11, v10))
                base_faces.append((iy, iz, f))

        if not is_torn:
            part.paint([f for _, _, f in base_faces], "canal_timber", C_OUT_SIDE)
            return

        # Exactly 12 thick-rooted splinters per end (within 8-12 target), varied break lengths!
        for iy, iz, f in base_faces:
            h_len = hn(end_seed, iy * 5 + 3, iz * 7 + 1)
            h_mode = hn(end_seed + 41, iy * 3 + 2, iz * 9 + 4)
            is_outer = (iy == 0 or iy == ny_c - 1 or iz == 0 or iz == nz_c - 1)
            # Mix short thick stumps (0.14..0.52 m) with long heavy torn tongues (0.68..1.66 m)
            if h_mode > 0.30:
                ln = 0.68 + 0.98 * (h_len ** 0.85)
            else:
                ln = 0.14 + 0.38 * h_len

            # Step 1: thick mid-root (0.65..0.82 width) so splinters look heavy, not paper thin!
            res1 = bmesh.ops.extrude_discrete_faces(bm, faces=[f])
            mid_face = res1["faces"][0]
            mid_vset = set(mid_face.verts)
            root_sides = [
                lf for e in mid_face.edges for lf in e.link_faces
                if lf is not mid_face and len(set(lf.verts) & mid_vset) == 2
            ]
            ctr1 = mid_face.calc_center_median()
            taper1 = 0.68 + 0.18 * hn(end_seed + 61, iy, iz)
            skew_y = (hn(end_seed + 83, iy, iz) - 0.5) * 0.08 * min(1.0, ln)
            skew_z = (hn(end_seed + 89, iy, iz) - 0.5) * 0.08 * min(1.0, ln)
            for v in mid_face.verts:
                off = v.co - ctr1
                v.co.x = ctr1.x + sign_x * (ln * 0.50)
                v.co.y = ctr1.y + off.y * taper1 + skew_z * 0.45
                v.co.z = ctr1.z + off.z * taper1 + skew_y * 0.45

            # Step 2: jagged tapered tip (0.28..0.46 width, broken off sharply at different angles)
            res2 = bmesh.ops.extrude_discrete_faces(bm, faces=[mid_face])
            tip_face = res2["faces"][0]
            tip_vset = set(tip_face.verts)
            tip_sides = [
                lf for e in tip_face.edges for lf in e.link_faces
                if lf is not tip_face and len(set(lf.verts) & tip_vset) == 2
            ]
            ctr2 = tip_face.calc_center_median()
            taper2 = 0.28 + 0.22 * hn(end_seed + 73, iy, iz)
            for v in tip_face.verts:
                off = v.co - ctr2
                v.co.x = ctr2.x + sign_x * (ln * 0.50) + (hn(end_seed + 97, int(v.co.y * 20), int(v.co.z * 20)) - 0.5) * 0.12
                v.co.y = ctr2.y + off.y * taper2 + skew_z * 0.55
                v.co.z = ctr2.z + off.z * taper2 + skew_y * 0.55

            # Paint honey-brown interior with grain fibre variation; keep outer bark strip on ~half of outer splinters!
            hold_bark = is_outer and ((iy + iz + end_seed) % 2 == 0)
            for si, sf in enumerate(root_sides + tip_sides):
                # Outward-facing wall on selected outer splinters retains a weathered bark strip
                nx, ny_n, nz_n = sf.normal.x, sf.normal.z, -sf.normal.y
                is_bark_side = hold_bark and (
                    (iy == 0 and ny_n < -0.5) or (iy == ny_c - 1 and ny_n > 0.5)
                    or (iz == 0 and nz_n < -0.5) or (iz == nz_c - 1 and nz_n > 0.5)
                )
                if is_bark_side:
                    col = _outer_face_color(ny_n)
                else:
                    # Distinct wood-fibre stripes along adjacent faces of each splinter
                    g_pick = (iy * 3 + iz * 5 + si) % 3
                    col = C_HONEY_LT if g_pick == 0 else (C_HONEY_MD if g_pick == 1 else C_HONEY_DK)
                part.paint([sf], "canal_timber", col)
            part.paint([tip_face], "canal_timber", C_HONEY_MD if (iy + iz) % 2 == 0 else C_HONEY_DK)

    _finish_end(grids[0], -1.0, torn_min, seed + 503)
    _finish_end(grids[-1], +1.0, torn_max, seed + 709)


def build_whole():
    _setup_timber_slots()
    root = common.empty("dw_timber")
    p = Part("Timber")

    cbox(p, "canal_timber", (15.0, 1.60, 1.60), (0.0, 0.0, 0.0), C_OUT_SIDE, ch=0.05)
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.28, 1.68, 1.68), (sx * 7.36, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    for dx in (-5.4, 5.4):
        _add_intact_dog(p, dx)

    for f in p.bm.faces:
        if p.slots[f.material_index] == "canal_timber":
            out = common.rgba(_outer_face_color(f.normal.z))
            for lp in f.loops:
                lp[p.col] = out
    dw.finish_dw(p, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.export_dw(root, "dw_timber", max_tris=800, max_draws=2)


def build_broken():
    _setup_timber_slots()
    root = common.empty("dw_timber_broken")

    t1 = Part("Third_1")
    _build_torn_segment(t1, -7.50, -3.75, torn_min=False, torn_max=True, seed=11)
    cbox(t1, "sluice_iron", (0.26, 1.68, 1.68), (-7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    _add_intact_dog(t1, -5.4)

    t2 = Part("Third_2")
    _build_torn_segment(t2, -1.25, +1.25, torn_min=True, torn_max=True, seed=29)

    t3 = Part("Third_3")
    _build_torn_segment(t3, +3.75, +7.50, torn_min=True, torn_max=False, seed=47)
    cbox(t3, "sluice_iron", (0.26, 1.68, 1.68), (+7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    _add_bent_dog(t3, 5.4)

    dw.finish_dw(t1, (-5.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(t2, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(t3, (5.0, 0.0, 0.0), parent=root, weather=False)
    dw.export_dw(root, "dw_timber_broken", max_tris=2400, max_draws=6)


if __name__ == "__main__":
    build_whole()
    build_broken()
