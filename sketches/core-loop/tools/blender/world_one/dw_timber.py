"""Dam Warden pieces #10 & #11: dw_timber.glb & dw_timber_broken.glb (15 x 1.8 x 1.8 m).

dw_timber: weathered grey-brown dam stop-log beam (lighter bleached grey-brown on top,
wet and darker underneath) with two iron lifting dogs at x = -5.4 and +5.4 m.
Pivot: centre (0, 0, 0). Budget: <= 800 tris, <= 2 draws.

dw_timber_broken: same log split into three 5 m nodes (`Third_1`, `Third_2`, `Third_3`),
each with its own centre pivot (-5, 0, +5). Every broken end is a continuous torn 5x5
wood-fiber fracture face (never cut square!) with jagged uneven splinters 0.6 to 1.8 m
long extruded directly from the end face itself, bright fresh pale heartwood inside
every break, and one iron dog bent open on Third_3.
Budget: <= 2,400 tris (800 x 3), <= 6 draws (3 timber nodes + 2 sluice_iron dogs = 5 D).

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

# Strong value separation: weathered grey-brown outer log vs pale fresh torn heartwood inside.
C_OUT_TOP = (0.76, 0.72, 0.64)     # sun-bleached grey-brown top
C_OUT_SIDE = (0.58, 0.52, 0.44)    # weathered grey-brown side
C_OUT_WET = (0.36, 0.31, 0.27)     # darker wet underside
C_HEART_LT = (1.00, 0.94, 0.76)    # bright fresh torn pine/redwood heartwood
C_HEART_MD = (0.92, 0.80, 0.56)    # slightly deeper torn grain step
C_HEART_EDGE = (0.82, 0.68, 0.45)  # splinter shadow crease


def _add_intact_dog(part, cx, color=dw.C_IRON_DK):
    """Heavy iron binding strap collar + top lifting dog ear wrapped around the beam at x=cx."""
    cbox(part, "sluice_iron", (0.44, 1.74, 1.74), (cx, 0.0, 0.0), color, ch=0.025)
    cbox(part, "sluice_iron", (0.30, 0.16, 0.50), (cx, 0.82, 0.0), dw.C_IRON_BRIGHT, ch=0.015)


def _add_bent_dog(part, cx):
    """Iron dog sprung & peeled open outward from the violent snap of the beam."""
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
        return C_OUT_WET
    return C_OUT_SIDE


def _section_uv_coords(grid_n=5, half_s=0.80, chamfer=0.06):
    """Return (grid_n+1)x(grid_n+1) (y, z) cross-section points with softened chamfered corners."""
    pts = []
    for iy in range(grid_n + 1):
        ty = (iy / float(grid_n)) * 2.0 - 1.0
        row = []
        for iz in range(grid_n + 1):
            tz = (iz / float(grid_n)) * 2.0 - 1.0
            y = ty * half_s
            z = tz * half_s
            # Gently clip the four outer corners so the beam looks hand-hewn / weathered
            if abs(ty) > 0.99 and abs(tz) > 0.99:
                y *= (half_s - chamfer) / half_s
                z *= (half_s - chamfer) / half_s
            row.append((y, z))
        pts.append(row)
    return pts


def _perimeter_indices(n):
    """Walk the outer boundary of an (n+1)x(n+1) grid in consistent CCW order (looking down +X)."""
    ring = []
    for iz in range(n):
        ring.append((0, iz))
    for iy in range(n):
        ring.append((iy, n))
    for iz in range(n, 0, -1):
        ring.append((n, iz))
    for iy in range(n, 0, -1):
        ring.append((iy, 0))
    return ring


def _build_torn_segment(part, x_min, x_max, torn_min, torn_max, seed, wet_bias=False):
    """Build one closed manifold heavy timber segment whose torn end(s) are genuinely
    ripped 5x5 wood-fiber fracture faces with ragged bark rims and extruded splinters
    0.55..1.75 m long growing directly from the end faces (never cut square!)."""
    bm = part.bm
    n = 5
    sec = _section_uv_coords(grid_n=n, half_s=0.80, chamfer=0.055)
    ring_idx = _perimeter_indices(n)
    m_ring = len(ring_idx)

    # Interior shaft stations near intact/torn transitions so outer bark tears unevenly back
    # instead of snapping on a clean straight vertical line.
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
        """Ragged setback/projection along the outer perimeter so the bark never ends square."""
        h1 = hn(st_seed, iy * 3 + 1, iz * 5 + 2)
        h2 = hn(st_seed + 19, iz * 7 + 3, iy * 2 + 5)
        # Varies from -0.58 m notch back into the log up to +0.42 m forward bark lip
        return sign_x * (-0.58 + 1.00 * (0.62 * h1 + 0.38 * h2))

    # Build grid vertices at each station
    grids = []
    for s_idx, sx in enumerate(stations):
        is_lo_end = (s_idx == 0)
        is_hi_end = (s_idx == len(stations) - 1)
        g_verts = [[None] * (n + 1) for _ in range(n + 1)]
        for iy in range(n + 1):
            for iz in range(n + 1):
                on_edge = (iy == 0 or iy == n or iz == 0 or iz == n)
                # Only allocate interior verts at end stations (clean watertight cap/fracture)
                if not on_edge and not (is_lo_end or is_hi_end):
                    continue
                y, z = sec[iy][iz]
                x = sx
                if is_lo_end and torn_min:
                    if on_edge:
                        x += _rim_tear_x(iy, iz, -1.0, seed + 101)
                    else:
                        h_in = hn(seed + 131, iy, iz)
                        x += -(-0.42 + 0.65 * h_in)
                elif is_hi_end and torn_max:
                    if on_edge:
                        x += _rim_tear_x(iy, iz, +1.0, seed + 202)
                    else:
                        h_in = hn(seed + 233, iy, iz)
                        x += (-0.42 + 0.65 * h_in)
                # Slight organic weathering wobble on outer edges away from flat dog/cap ends
                if on_edge and ((is_lo_end and torn_min) or (is_hi_end and torn_max)):
                    y += (hn(seed + 307, iy, iz) - 0.5) * 0.05
                    z += (hn(seed + 317, iy, iz) - 0.5) * 0.05
                g_verts[iy][iz] = bm.verts.new(Vector(g(x, y, z)))
        grids.append(g_verts)

    # Side bark skin quads bridging adjacent stations
    outer_faces = []
    for s_idx in range(len(stations) - 1):
        g0 = grids[s_idx]
        g1 = grids[s_idx + 1]
        for k in range(m_ring):
            kn = (k + 1) % m_ring
            a = g0[ring_idx[k][0]][ring_idx[k][1]]
            b = g0[ring_idx[kn][0]][ring_idx[kn][1]]
            c = g1[ring_idx[kn][0]][ring_idx[kn][1]]
            d = g1[ring_idx[k][0]][ring_idx[k][1]]
            outer_faces.append(bm.faces.new((a, b, c, d)))

    # Paint outer weathered bark (darker wet underside, sun-bleached grey-brown top)
    part.paint(outer_faces, "timber_beam", C_OUT_WET if wet_bias else C_OUT_SIDE)
    for f in outer_faces:
        ny = f.normal.z  # Blender +Z = Godot +Y up
        col = C_OUT_WET if (wet_bias and ny <= 0.45) else _outer_face_color(ny)
        out = common.rgba(col)
        for lp in f.loops:
            lp[part.col] = out

    def _finish_end(g_end, sign_x, is_torn, end_seed):
        """Either cap flat (intact iron end) or extrude 25 jagged torn wood-fiber splinters!"""
        base_faces = []
        for iy in range(n):
            for iz in range(n):
                v00 = g_end[iy][iz]
                v10 = g_end[iy + 1][iz]
                v11 = g_end[iy + 1][iz + 1]
                v01 = g_end[iy][iz + 1]
                if sign_x > 0:
                    f = bm.faces.new((v00, v10, v11, v01))
                else:
                    f = bm.faces.new((v00, v01, v11, v10))
                base_faces.append((iy, iz, f))

        if not is_torn:
            part.paint([f for _, _, f in base_faces], "timber_beam", C_OUT_SIDE)
            return

        # Extrude EVERY individual wood-fiber cell of the torn end into jagged splinters
        # of wildly varying lengths (short recessed snaps .. long 1.75 m sharp blades!).
        for iy, iz, f in base_faces:
            h_len = hn(end_seed, iy * 5 + 3, iz * 7 + 1)
            h_mode = hn(end_seed + 41, iy * 3 + 2, iz * 9 + 4)
            # Mix: ~35% short snapped recesses (0.08..0.45 m), ~65% jagged long splinters (0.55..1.72 m)
            is_outer = (iy == 0 or iy == n - 1 or iz == 0 or iz == n - 1)
            if h_mode > 0.34:
                ln = 0.58 + 1.14 * (h_len ** 0.85)
                if not is_outer:
                    ln *= 1.06
                ln = min(1.76, ln)
            else:
                ln = 0.08 + 0.42 * h_len

            res = bmesh.ops.extrude_discrete_faces(bm, faces=[f])
            tip_face = res["faces"][0]
            # Find the 4 side walls linking the base loop to tip_face
            tip_vset = set(tip_face.verts)
            side_faces = []
            for e in tip_face.edges:
                for lf in e.link_faces:
                    if lf is not tip_face and len(set(lf.verts) & tip_vset) == 2:
                        side_faces.append(lf)

            # Taper tip sharply along wood grain & push outward by ln
            ctr = tip_face.calc_center_median()
            taper = 0.16 + 0.24 * hn(end_seed + 73, iy, iz) if ln > 0.55 else 0.42 + 0.25 * hn(end_seed + 79, iy, iz)
            skew_y = (hn(end_seed + 83, iy, iz) - 0.5) * 0.10 * min(1.0, ln)
            skew_z = (hn(end_seed + 89, iy, iz) - 0.5) * 0.10 * min(1.0, ln)
            # Slight directional spread around beam axis (Godot +X -> Blender +X; Godot +Y -> Blender +Z; Godot +Z -> Blender -Y)
            for v in tip_face.verts:
                off = v.co - ctr
                v.co.x = ctr.x + sign_x * ln + (hn(end_seed + 97, int(v.co.y * 20), int(v.co.z * 20)) - 0.5) * 0.10
                v.co.y = ctr.y + off.y * taper + skew_z
                v.co.z = ctr.z + off.z * taper + skew_y

            # Bright fresh torn pale heartwood on the splinter blades & fracture steps!
            if ln > 1.0:
                blade_col = C_HEART_LT
            elif ln > 0.55:
                blade_col = C_HEART_MD if ((iy + iz) % 2 == 0) else C_HEART_LT
            else:
                blade_col = C_HEART_EDGE
            part.paint(side_faces, "timber_beam", blade_col)
            part.paint([tip_face], "timber_beam", C_HEART_LT if ln > 0.5 else C_HEART_MD)

    _finish_end(grids[0], -1.0, torn_min, seed + 503)
    _finish_end(grids[-1], +1.0, torn_max, seed + 709)


def build_whole():
    dw.setup_dw_slots()
    root = common.empty("dw_timber")
    p = Part("Timber")

    cbox(p, "timber_beam", (15.0, 1.60, 1.60), (0.0, 0.0, 0.0), C_OUT_SIDE, ch=0.05)
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.28, 1.68, 1.68), (sx * 7.36, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    for dx in (-5.4, 5.4):
        _add_intact_dog(p, dx)

    for f in p.bm.faces:
        if p.slots[f.material_index] == "timber_beam":
            col = _outer_face_color(f.normal.z)
            out = common.rgba(col)
            for lp in f.loops:
                lp[p.col] = out
    dw.finish_dw(p, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.export_dw(root, "dw_timber", max_tris=800, max_draws=2)


def build_broken():
    dw.setup_dw_slots()
    root = common.empty("dw_timber_broken")

    # Third_1: left chunk (pivot (-5, 0, 0)), intact iron cap & dog at -5.4, torn jagged +X face
    t1 = Part("Third_1")
    _build_torn_segment(t1, -7.50, -3.75, torn_min=False, torn_max=True, seed=11)
    cbox(t1, "sluice_iron", (0.26, 1.68, 1.68), (-7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    _add_intact_dog(t1, -5.4)

    # Third_2: centre chunk (pivot (0, 0, 0)), torn jagged wood-fiber faces at BOTH ends
    t2 = Part("Third_2")
    _build_torn_segment(t2, -1.25, +1.25, torn_min=True, torn_max=True, seed=29, wet_bias=True)

    # Third_3: right chunk (pivot (+5, 0, 0)), torn jagged -X face, iron dog BENT OPEN at +5.4
    t3 = Part("Third_3")
    _build_torn_segment(t3, +3.75, +7.50, torn_min=True, torn_max=False, seed=47)
    cbox(t3, "sluice_iron", (0.26, 1.68, 1.68), (+7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    _add_bent_dog(t3, 5.4)

    dw.finish_dw(t1, (-5.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(t2, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(t3, (5.0, 0.0, 0.0), parent=root, weather=False)
    # 3 nodes, timber_beam + sluice_iron on Third_1 & Third_3 = 5 draws (budget 800*3=2400 T, 2*3=6 D)
    dw.export_dw(root, "dw_timber_broken", max_tris=2400, max_draws=6)


if __name__ == "__main__":
    build_whole()
    build_broken()
