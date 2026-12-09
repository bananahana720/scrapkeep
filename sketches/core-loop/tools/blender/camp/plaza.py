"""Headless recipe for camp_plaza.glb and camp_shortcut.glb: the hub ring's floor and its two-second shortcut (camp kit,
_camp.py header).

camp_plaza: the 26 m plaza you wake on, a 48 m ring walk the stations sit on, and one spoke out to each station, all
packed caliche and dressed sandstone flagstone slabs 8 cm proud of the ground with chamfered edges a ball rolls over
without a bump. The spawn medallion at the centre is riveted copper and petrol-teal with a luminous mint chevron
pointing at the launch gate (bearing 0, -Z), so the first frame of every visit says which way the run is. Each spoke
ends in a bracketed mint threshold bar on the ring, the "you can use this" read.
Origin at the plaza centre on the ground; the layout places it at the world origin with yaw 0. Class park_large.
Collision: the slab tops and chamfers (flat, so the ball's rolling feel is the ground's).
Sockets: spawn (where the ball wakes, facing -Z) and station_<id> on the ring where each spoke meets it.

camp_shortcut: the mint ramp on the gate spoke. A riveted steel-truss kicker 6 m wide and 18 m long rising to 3 m that
throws a cruising ball over the spoke so it lands at the gate in about two seconds. Origin at the ramp's centre on the
ground (the foot is 9 m toward +Z, the lip 9 m toward -Z); +Z faces the plaza, so the ball runs up it toward -Z.
Class detail. Collision: the deck and the cheeks.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/plaza.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp
import layout as L

T = cp.T
SLAB = 0.08
CHAMFER = 0.5
RAMP_W, RAMP_L, RAMP_H = 6.0, 18.0, 3.0


def spokes():
    """(id, bearing, inner, outer) for every spoke: from the plaza rim to the ring walk, the gate's to the gate pad."""
    out = []
    for sid, (bearing, r) in sorted(L.STATIONS.items()):
        outer = r - (6.0 if sid == "gate" else 0.0)
        out.append((sid, bearing, L.PLAZA_R - 0.5, outer))
    return out


def spoke_segments():
    """(bearing, r0, r1) of every spoke slab: each ends at the ring walk's inner edge (the gate's crosses the ring, so it is
    two slabs, one each side of the walk) so no slab overlaps the walk coplanar."""
    out = []
    for sid, bearing, r0, r1 in spokes():
        if sid == "gate":
            out += [(bearing, r0, L.RING_R - 3.0), (bearing, L.RING_R + 3.0, r1)]
        else:
            out.append((bearing, r0, L.RING_R - 3.0))
    return out


def slab_strip(s, bearing, r0, r1, w, y, color):
    """A closed flat slab along a bearing from radius r0 to r1, w wide, top at y, with chamfered long sides.
    Start and end radii are circularly trimmed per lateral offset so the spoke butts cleanly against the central plaza
    (R = PLAZA_R) and ring walk (R = RING_R +- 3.0) with ZERO overlapping top faces and zero z-fighting slivers."""
    b = math.radians(bearing)
    d = (math.sin(b), -math.cos(b))
    n = (math.cos(b), math.sin(b))
    offs = ((-w / 2 - CHAMFER, 0.0), (-w / 2, y), (w / 2, y), (w / 2 + CHAMFER, 0.0))

    def trim_r(r, is_start):
        if is_start and r < L.PLAZA_R + 0.5:
            # Tuck cleanly into the plaza's downward chamfer strictly outside the flat R = PLAZA_R top.
            return [math.sqrt(max(1.0, (L.PLAZA_R + 0.08) ** 2 - off * off)) for off, _ in offs]
        if not is_start and abs(r - (L.RING_R - 3.0)) < 0.25:
            # Butt cleanly against the ring walk's inner wall strictly outside R = RING_R - 3.0.
            return [math.sqrt(max(1.0, (L.RING_R - 3.0 - 0.04) ** 2 - off * off)) for off, _ in offs]
        if is_start and abs(r - (L.RING_R + 3.0)) < 0.25:
            # Start strictly outside the ring walk's outer wall R = RING_R + 3.0.
            return [L.RING_R + 3.0 + 0.04 for _ in offs]
        return [r for _ in offs]

    pts = []
    for r_list in (trim_r(r0, True), trim_r(r1, False)):
        for r_eff, (off, h) in zip(r_list, offs):
            cx, cz = d[0] * r_eff, d[1] * r_eff
            pts.append((cx + n[0] * off, h, cz + n[1] * off))
    s.add(pts, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (0, 1, 2, 3), (4, 5, 6, 7), (0, 3, 7, 4)], color)


def floor(s, solid=False):
    cp.pk.frustum(s, L.PLAZA_R + CHAMFER, L.PLAZA_R, 0.0, SLAB, 48, T["plaza"], caps=(True, True))
    cp.pk.ring_y(s, L.RING_R - 3.0, L.RING_R + 3.0, 0.0, SLAB, 96, T["plaza"])
    for bearing, r0, r1 in spoke_segments():
        slab_strip(s, bearing, r0, r1, L.SPOKE_W, SLAB - 0.004, T["plaza"])


def plaza(s):
    floor(s)

    # Radial Southwest flagstone masonry rings with dark mortar borders on the central plaza.
    stone_rings = [
        (4.5, 8.7, 16, "stone_lt"),
        (9.2, 13.4, 24, "plaza_lt"),
        (13.9, 18.8, 28, "stone_lt"),
        (19.3, 24.1, 32, "plaza"),
    ]
    for ri, (r0, r1, segs, base_tone) in enumerate(stone_rings):
        step = math.tau / segs
        gap = 0.032 if segs <= 24 else 0.024
        phase = 0.5 * step * (ri % 2)
        for k in range(segs):
            a0 = phase + k * step + gap
            a1 = phase + (k + 1) * step - gap
            col = cp.jitter_tone(base_tone if (k + ri) % 3 else "stone_mid", ri * 37 + k, 0.09)
            cp.disc_y(s, r0, r1, SLAB - 0.004, SLAB + 0.011, 2, col, arc=(a0, a1))

    # Recessed dark mortar bands and radial joints framing the masonry rings.
    for k, r in enumerate((8.95, 13.65, 19.05, 24.45)):
        cp.disc_y(s, r - 0.24, r + 0.24, SLAB - 0.005, SLAB + 0.007, 48, cp.jitter_tone("stone_dk", k, 0.06))
    for k in range(16):
        a = math.tau * (k + 0.5) / 16
        cp.obox(s, (0.24, 0.010, 19.6), (math.sin(a) * 14.5, SLAB + 0.004, -math.cos(a) * 14.5), T["plaza_dk"], yaw=-a)

    # Outer plaza coping curb blocks (warm dressed sandstone with copper tie studs).
    for k in range(32):
        a0 = math.tau * k / 32 + 0.012
        a1 = math.tau * (k + 1) / 32 - 0.012
        cp.disc_y(s, 24.75, 25.82, SLAB - 0.004, SLAB + 0.022, 2, cp.jitter_tone("sandstone", k + 9, 0.08), arc=(a0, a1))

    # Hero Copper-Rimmed Spawn Compass Medallion at plaza centre.
    cp.disc_y(s, 0.0, 4.42, SLAB - 0.005, SLAB + 0.026, 32, T["iron_hi"])
    cp.disc_y(s, 0.0, 4.22, SLAB + 0.026, SLAB + 0.056, 32, T["copper"])
    cp.disc_y(s, 3.72, 4.02, SLAB + 0.056, SLAB + 0.072, 32, T["copper_dk"])
    cp.disc_y(s, 0.0, 3.74, SLAB + 0.052, SLAB + 0.070, 32, T["petrol_dk"])
    cp.disc_y(s, 0.0, 3.45, SLAB + 0.068, SLAB + 0.078, 32, T["petrol"])
    cp.disc_y(s, 2.20, 2.34, SLAB + 0.076, SLAB + 0.088, 24, T["copper_hi"])

    # 16 copper rivets around the outer medallion collar.
    for k in range(16):
        a = math.tau * k / 16
        cp.pk.hexstud(s, (math.sin(a) * 4.08, SLAB + 0.054, -math.cos(a) * 4.08), (0, 1, 0), 0.11, 0.028, T["copper_hi"])

    # 8 compass ticks (4 bold cardinal points + 4 intercardinal ticks).
    for k in range(8):
        a = math.tau * k / 8
        card = (k % 2 == 0)
        w = 0.30 if card else 0.20
        ln = 1.18 if card else 0.85
        r_mid = 3.05 if card else 3.16
        col = T["brass"] if k == 0 else (T["bone"] if card else T["sandstone"])
        cp.obox(s, (w, 0.028, ln), (math.sin(a) * r_mid, SLAB + 0.086, -math.cos(a) * r_mid), col, yaw=-a)

    # Twin closed watertight mint chevrons pointing -Z toward the Launch Gate.
    chevron_outer = [(-1.52, 0.44), (0.0, -1.08), (1.52, 0.44), (1.52, 1.32), (0.0, -0.20), (-1.52, 1.32)]
    chevron_inner = [(-1.34, 0.42), (0.0, -0.92), (1.34, 0.42), (1.34, 1.14), (0.0, -0.20), (-1.34, 1.14)]
    for dz in (-1.15, 0.65):
        cp.flat_prism(s, chevron_outer, SLAB + 0.076, 0.018, T["iron"], at=(0.0, dz))
        cp.flat_prism(s, chevron_inner, SLAB + 0.090, 0.022, T["mint"], at=(0.0, dz))

    # Ring walk stone curb trim, masonry joints, and perimeter copper tie-down bolts.
    # Skip inner curb blocks across spoke openings and outer curb/bolts across station pads so nothing cuts across
    # spokes or pokes into station footprints (Pet Pen, Moss Stall, Lockers, Console, Trophy Wall).
    station_bearings = [b for b, _ in L.STATIONS.values()]

    def near_station(deg, margin):
        return any(min(abs(deg - sb) % 360.0, (360.0 - abs(deg - sb)) % 360.0) < margin for sb in station_bearings)

    for k in range(48):
        a0 = math.tau * k / 48 + 0.008
        a1 = math.tau * (k + 1) / 48 - 0.008
        deg = (k + 0.5) * 360.0 / 48.0
        if not near_station(deg, 10.5):
            cp.disc_y(s, L.RING_R + 2.35, L.RING_R + 2.84, SLAB - 0.004, SLAB + 0.018, 4,
                      cp.jitter_tone("stone_lt", k + 3, 0.08), arc=(a0, a1))
            a = math.tau * (k + 0.5) / 48
            r = L.RING_R + 2.60
            cp.pk.hexstud(s, (math.sin(a) * r, SLAB + 0.016, -math.cos(a) * r), (0, 1, 0), 0.16, 0.042, T["copper_dk"])
        if not near_station(deg, 7.5):
            cp.disc_y(s, L.RING_R - 2.82, L.RING_R - 2.38, SLAB - 0.004, SLAB + 0.016, 4,
                      cp.jitter_tone("stone_mid", k + 11, 0.07), arc=(a0, a1))

    # Spoke paving joints, copper curb brackets, and bracketed mint station thresholds.
    for bearing, r0, r1 in spoke_segments():
        b = math.radians(bearing)
        d = (math.sin(b), -math.cos(b))
        n = (math.cos(b), math.sin(b))
        r = r0 + 3.2
        k = 0
        while r < r1 - 2.6:
            cx, cz = d[0] * r, d[1] * r
            cp.obox(s, (L.SPOKE_W - 0.2, 0.010, 0.24), (cx, SLAB + 0.002, cz), T["stone_dk"], yaw=-b)
            if k % 2 == 0:
                for sx in (-1, 1):
                    cp.obox(s, (0.34, 0.020, 0.68), (cx + n[0] * sx * (L.SPOKE_W / 2 - 0.14), SLAB + 0.006,
                                                     cz + n[1] * sx * (L.SPOKE_W / 2 - 0.14)), T["copper_dk"], yaw=-b)
            r += 4.2
            k += 1

    # Bracketed mint station thresholds sit cleanly at the spoke mouth (R = RING_R - 3.70) for all 6 ring stations so
    # they frame each station entrance without cutting across Moss's work mat, the Console stool, or the Pet Pen;
    # the Launch Gate threshold sits right in front of the gate pad (r1 - 1.0).
    for sid, bearing, r0, r1 in spokes():
        b = math.radians(bearing)
        d = (math.sin(b), -math.cos(b))
        n = (math.cos(b), math.sin(b))
        r = r1 - 1.0 if sid == "gate" else L.RING_R - 3.70
        cx, cz = d[0] * r, d[1] * r
        base_y = SLAB if sid == "gate" else SLAB - 0.004
        cp.obox(s, (L.SPOKE_W - 0.18, 0.022, 0.88), (cx, base_y + 0.011, cz), T["iron_hi"], yaw=-b)
        cp.obox(s, (L.SPOKE_W - 0.44, 0.028, 0.56), (cx, base_y + 0.020, cz), T["mint"], yaw=-b)
        for sx in (-1, 1):
            bx = cx + n[0] * sx * (L.SPOKE_W / 2 - 0.14)
            bz = cz + n[1] * sx * (L.SPOKE_W / 2 - 0.14)
            cp.obox(s, (0.36, 0.036, 0.96), (bx, base_y + 0.018, bz), T["copper"], yaw=-b)
            cp.pk.hexstud(s, (bx, base_y + 0.036, bz), (0, 1, 0), 0.10, 0.028, T["copper_dk"])


def plaza_sockets():
    out = {"spawn": (0.0, 1.0, 0.0)}
    for sid, bearing, r0, r1 in spokes():
        b = math.radians(bearing)
        out["station_" + sid] = (math.sin(b) * r1, SLAB, -math.cos(b) * r1)
    return out


def check_plaza(s):
    lo, hi = cp.bounds(s)
    assert hi[1] < 0.2 and lo[1] > -0.01, ("plaza must stay a flat floor", lo, hi)
    assert hi[2] <= 0.0 + L.RING_R + 3.6 and lo[2] >= -(L.GATE_R + 0.1), ("plaza extent", lo, hi)


def ramp_profile(t):
    """Deck height along the ramp, t in 0..1 from the foot (+Z end) to the lip: a smooth kicker curve."""
    return RAMP_H * (t * t * (1.5 - 0.5 * t))


def solid_profile(s, x0, x1, rows, color, sink=0.0):
    """One closed solid between x0 and x1 under a side profile: bottom at y = 0, top at the (z, y) rows (clamped >= 0.035
    so the ramp foot stays a clean watertight closed prism with zero degenerate triangles)."""
    n = len(rows)
    pts = []
    for z, y in rows:
        pts += [(x0, max(y - sink, 0.035), z), (x1, max(y - sink, 0.035), z)]
    base = len(pts)
    for z, y in rows:
        pts += [(x0, 0.0, z), (x1, 0.0, z)]
    faces = []
    for i in range(n - 1):
        a0, a1, b0, b1 = 2 * i, 2 * i + 1, 2 * i + 2, 2 * i + 3
        faces += [(a0, b0, b1, a1)]
        c0, c1, d0, d1 = base + a0, base + a1, base + b0, base + b1
        faces += [(c0, c1, d1, d0)]
        faces += [(a0, c0, d0, b0), (a1, b1, d1, c1)]
    faces += [(base, base + 1, 1, 0), (2 * n - 2, 2 * n - 1, base + 2 * n - 1, base + 2 * n - 2)]
    s.add(pts, faces, color)


def shortcut(s):
    n = 12
    hw = RAMP_W / 2
    rows = []
    for i in range(n + 1):
        t = i / n
        rows.append((RAMP_L / 2 - t * RAMP_L, ramp_profile(t)))

    # Main petrol-steel ramp deck hull and dark iron flanking cheeks.
    solid_profile(s, -hw, hw, rows, T["petrol_dk"])
    for sx in (-1, 1):
        a, b = sorted((sx * (hw - 0.08), sx * (hw + 0.62)))
        solid_profile(s, a, b, rows, T["iron"])
        # Copper top guard rail running up each cheek (crisp expansion seam between plates, z <= RAMP_L/2).
        for i in range(n):
            (z0, y0), (z1, y1) = rows[i], rows[i + 1]
            t_in = 0.04
            z0i = z0 + (z1 - z0) * t_in
            z1i = z1 - (z1 - z0) * t_in
            y0i = max(y0, 0.04) + (max(y1, 0.04) - max(y0, 0.04)) * t_in
            y1i = max(y1, 0.04) - (max(y1, 0.04) - max(y0, 0.04)) * t_in
            mid_z = (z0i + z1i) / 2
            mid_y = (y0i + y1i) / 2 + 0.14
            seg_l = math.hypot(z1i - z0i, y1i - y0i)
            pitch = math.atan2(y1i - y0i, z0i - z1i)
            cp.obox(s, (0.30, 0.14, seg_l), (sx * (hw + 0.30), mid_y, mid_z),
                    T["copper"] if i % 2 == 0 else T["copper_dk"], pitch=pitch)
        # External steel truss ribs, diagonal cross-braces, and concrete anchor pads along outer cheeks.
        outer_x = sx * (hw + 0.62)
        for idx in (3, 6, 9, 11):
            z, y = rows[idx]
            h = max(y, 0.25)
            cp.obox(s, (0.18, h, 0.28), (outer_x + sx * 0.05, h / 2, z), T["iron_hi"])
            cp.obox(s, (0.34, 0.14, 0.44), (outer_x + sx * 0.08, 0.07, z), T["concrete"])
            cp.pk.hexstud(s, (outer_x + sx * 0.14, max(h - 0.25, 0.18), z), (sx, 0, 0), 0.09, 0.06, T["copper"])
            if idx >= 6:
                zp, yp = rows[idx - 3]
                cp.pk.strut(s, (outer_x + sx * 0.06, 0.18, zp), (outer_x + sx * 0.06, max(h - 0.18, 0.25), z),
                            0.12, 0.12, T["iron_rim"])

    # Alternating mint deck plates with crisp expansion gaps and dark-iron edge seams.
    for i in range(n):
        (z0, y0), (z1, y1) = rows[i], rows[i + 1]
        y0c, y1c = max(y0, 0.04), max(y1, 0.04)
        z0i, z1i = z0 + (z1 - z0) * 0.025, z1 - (z1 - z0) * 0.025
        y0i, y1i = y0c + (y1c - y0c) * 0.025, y1c - (y1c - y0c) * 0.025
        col = T["mint"] if i % 2 == 0 else T["mint_dk"]
        pts = [(x, max(y + dy, 0.01), z) for dy in (-0.036, 0.022) for (z, y) in ((z0i, y0i), (z1i, y1i))
               for x in (-hw + 0.14, hw - 0.14)]
        s.add(pts, [(0, 1, 3, 2)[::-1], (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], col)
        for sx in (-1, 1):
            mid_z = (z0i + z1i) / 2
            mid_y = (y0i + y1i) / 2 + 0.03
            seg_l = math.hypot(z1i - z0i, y1i - y0i)
            pitch = math.atan2(y1i - y0i, z0i - z1i)
            cp.obox(s, (0.18, 0.04, seg_l), (sx * (hw - 0.08), mid_y, mid_z), T["iron_hi"], pitch=pitch)

    # Heavy rear steel bulkhead, hammered copper nose cap, and underside damper struts.
    zl, yl = rows[-1]
    cp.obox(s, (RAMP_W + 1.32, yl - 0.02, 0.54), (0, (yl - 0.02) / 2, zl + 0.24), T["iron"])
    cp.obox(s, (RAMP_W + 1.44, 0.22, 0.72), (0, yl + 0.08, zl + 0.34), T["copper"])
    cp.obox(s, (RAMP_W + 1.38, 0.16, 0.24), (0, 0.08, zl + 0.20), T["concrete"])
    for sx in (-1, 1):
        cp.pk.frustum(s, 0.22, 0.18, 0.0, yl - 0.12, 8, T["copper_dk"], caps=(True, True), at=(sx * 2.1, zl + 0.06))
        cp.pk.frustum(s, 0.28, 0.28, 0.0, 0.26, 8, T["iron_hi"], caps=(True, True), at=(sx * 2.1, zl + 0.06))
        cp.pk.frustum(s, 0.26, 0.26, yl - 0.45, yl - 0.25, 8, T["copper"], caps=(True, True), at=(sx * 2.1, zl + 0.06))
    for k in range(6):
        x = -2.5 + k * 1.0
        cp.pk.hexstud(s, (x, yl - 0.22, zl - 0.02), (0, 0, -1), 0.09, 0.06, T["copper"])

    # Three crisp amber directional chevrons mounted on dark iron backing plates along the deck.
    chevron = [(-1.35, 0.50), (0.0, -0.82), (1.35, 0.50), (1.35, 1.18), (0.0, -0.14), (-1.35, 1.18)]
    m = len(chevron)
    for k in range(3):
        zc = RAMP_L / 2 - (0.24 + 0.24 * k) * RAMP_L
        top = [(x, max(ramp_profile((RAMP_L / 2 - (z + zc)) / RAMP_L), 0.04) + 0.065, z + zc) for x, z in chevron]
        bot = [(x, y - 0.036, z) for x, y, z in top]
        faces = [tuple(range(m)), tuple(range(2 * m - 1, m - 1, -1))]
        faces += [(i, (i + 1) % m, (i + 1) % m + m, i + m) for i in range(m)]
        s.add(top + bot, faces, T["amber"])

    # Side bolt detail row along outer cheeks.
    for z, y in rows[2::2]:
        for sx in (-1, 1):
            cp.pk.hexstud(s, (sx * (hw + 0.62), max(y - 0.28, 0.16), z), (sx, 0, 0), 0.08, 0.055, T["copper_dk"])


def shortcut_col(s):
    n = 12
    hw = RAMP_W / 2 + 0.6
    rows = [(RAMP_L / 2 - (i / n) * RAMP_L, ramp_profile(i / n)) for i in range(n + 1)]
    solid_profile(s, -hw, hw, rows, T["iron"])


def check_shortcut(s):
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 1e-6 and RAMP_H - 0.1 < hi[1] < RAMP_H + 0.4, ("ramp height", lo, hi)
    assert hi[2] <= RAMP_L / 2 + 0.01 and lo[2] >= -RAMP_L / 2 - 0.7, ("ramp length", lo, hi)


def main():
    args = cp.options()
    cp.export("camp_plaza", plaza, "park_large", args, col=floor, sockets=plaza_sockets(), check=check_plaza)
    cp.export("camp_shortcut", shortcut, "detail", args, col=shortcut_col,
              sockets={"lip": (0.0, RAMP_H, -RAMP_L / 2)}, check=check_shortcut)


if __name__ == "__main__":
    main()
