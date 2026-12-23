"""Crown Warden pieces: crown_spire_left.glb & crown_spire_right.glb (8 x 40 x 15 m each).

The stone and the crack in the shipped models come from tools/far_spire_halves.py, which cuts them anew and keeps the
ladder and the cable made here. The _detail1 bolts are still wholly from this file. After a run of this file, run that one.

Rebuilt Round 3:
  - ZERO embedded textures: exports clean shared slot names (`stone`, `strike_glass`,
    `cast_bronze`). The running game dresses `stone` with the Crown cliff material
    (`HighdraftFinishes.island_material()` / world-space bands), so vertex colours ONLY
    shade (smoothly per vertex: dark in crevices/notches, light on ridges), never painting
    per-quad strata stripes.
  - Outside: one irregular asymmetrical sandstone column when closed, with 2-3 big
    geological notches and a subtle leaning top (no regular symmetric waists). The flat
    -Z road face sits seamlessly inside the rounded rock flanks so it never sticks out
    as a fin when viewed from any angle.
  - Inside (left: +X face, right: -X face): smooth-shaded jagged torn rock displaced up
    to 0.6 m, laced with branching black-glass fulgurite veins (`strike_glass`, separate
    material the game lights) radiating from one trunk.
  - Road face (-Z): flat across the middle 7 m (no lip > 5 cm) with flush iron ladder
    and cable clamps (relief <= 2 cm).

Pivot: centre of box (0, 0, 0), x in [-4, 4], y in [-20, 20], z in [-7.5, 7.5].
Budget: <= 14,000 tris, <= 3 draws per half (+ _detail1).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/crown_spire_halves.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, g, hn, mix3  # noqa: E402
import common  # noqa: E402

W = 8.0
H = 40.0
D = 15.0
HW = W * 0.5
HH = H * 0.5
HD = D * 0.5

C_LADDER_IRON = (0.42, 0.40, 0.37)
C_STRIKE_HEX = "0e0b16"


def _setup_spire_slots():
    w3.setup_w3_slots()
    # Clean unbaked shared slot names — zero packed/extracted PNGs.
    common.SLOTS["stone"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["strike_glass"] = {"color": C_STRIKE_HEX, "emit": 0.55, "rough": 0.09, "metal": 0.18}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.52, "metal": 0.72}


def _smooth_noise3(x, y, z, seed=0):
    """Smooth continuous tri-harmonic noise in [0, 1] for organic vertex shading & rock."""
    v = (
        math.sin(x * 0.31 + y * 0.17 + z * 0.29 + seed * 1.7) * 0.46
        + math.cos(y * 0.43 - z * 0.23 + x * 0.19 + seed * 2.3) * 0.34
        + math.sin(z * 0.67 + y * 0.53 - x * 0.41 + seed * 0.9) * 0.20
    )
    return 0.5 + 0.5 * max(-1.0, min(1.0, v))


def _col_notch_profile(y, theta, inner_sign_x):
    """Irregular column radius modifier with 3 big asymmetrical notches & subtle top lean
    (NO regular sinusoidal waist!). theta in [-pi/2 (-Z road), +pi/2 (+Z back)]."""
    t = (y + HH) / H  # 0 base .. 1 top
    # Broad base taper -> gently irregular rising shaft -> chipped shoulder near top
    base_flare = 0.09 * math.exp(-((t / 0.14) ** 2))
    top_taper = -0.10 * max(0.0, (t - 0.76) / 0.24) ** 1.4

    # Three big asymmetrical geological notches carved at different heights & sides!
    # notch1: deep bite on the LEFT flank (inner_sign_x > 0) low around y = -6 m
    side_l = max(0.0, inner_sign_x)
    side_r = max(0.0, -inner_sign_x)
    n1 = -0.22 * side_l * math.exp(-(((y + 6.5) / 4.2) ** 2)) * (0.45 + 0.55 * math.cos(theta - 0.15) ** 2)
    # notch2: deep shelf carve on the RIGHT flank high around y = +7.5 m
    n2 = -0.24 * side_r * math.exp(-(((y - 7.5) / 4.8) ** 2)) * (0.45 + 0.55 * math.cos(theta + 0.25) ** 2)
    # notch3: broad diagonal undercut near the rear (+Z) upper shoulder around y = +13 m
    back_mask = max(0.0, math.sin(theta)) ** 1.5
    n3 = -0.17 * back_mask * math.exp(-(((y - 13.0) / 3.6) ** 2))

    # Subtle irregular rock undulation + broad vertical fluting (non-repeating)
    broad = 0.055 * math.sin(y * 0.21 + 0.8 + theta * 0.7) + 0.032 * math.cos(y * 0.49 - theta * 1.3)
    flute = -0.038 * (0.5 + 0.5 * math.sin(5.0 * theta + 0.05 * y + 0.9))
    scale = 0.96 + base_flare + top_taper + n1 + n2 + n3 + broad + flute
    return max(0.62, min(1.06, scale)), (n1 + n2 + n3)


def _column_lean_x(y):
    """Gentle natural top lean along the column axis, kept small so halves stay inside +-4 m."""
    t = max(0.0, (y + HH) / H)
    return 0.42 * (t ** 1.8) - 0.14 * math.sin(t * math.pi)


def _torn_inner_x(y, z, inner_sign_x, seed):
    """Smoothly varying jagged fracture depth on the split face (0 .. 0.60 m)."""
    # Fade strictly to 0 near the flat -Z road edge so the road never gets a jagged lip.
    road_taper = max(0.0, min(1.0, (z + HD) / 1.5))
    y_taper = max(0.0, min(1.0, (HH - abs(y)) / 1.8))
    n_lo = _smooth_noise3(inner_sign_x * 2.0, y * 1.15, z * 1.25, seed + 13)
    n_hi = _smooth_noise3(inner_sign_x * 5.0, y * 2.8, z * 3.1, seed + 29)
    n_rib = 0.5 + 0.5 * math.sin(y * 0.92 + z * 0.78 + seed * 1.3)
    depth = (0.12 + 0.48 * (0.48 * n_lo + 0.30 * n_hi + 0.22 * n_rib)) * road_taper * (0.45 + 0.55 * y_taper)
    return inner_sign_x * (HW - depth)


def _road_uv(vx, vy, vz):
    return (vx * 0.09 + vz * 0.05, vy * 0.05)


def _vertex_shade(kind, vx, vy, vz, notch_val, dist_trunk, road_t):
    """Pure smooth luminance shade multiplier (NO hue shifts, NO per-quad steps!).
    Outer rock: ~0.78 in deep notches/crevices up to ~1.00 on exposed ridges.
    Inner torn face: ~0.22 near lightning trunk to ~0.52 on torn high ridges.
    """
    n_micro = _smooth_noise3(vx * 0.9, vy * 0.6, vz * 0.9, 7)
    if kind == "inner":
        base = 0.32 + 0.22 * n_micro
        # Smooth dark scorch halo right along the central lightning trunk
        scorch = max(0.0, 1.0 - dist_trunk / 0.22)
        base *= (1.0 - 0.55 * (scorch ** 1.5))
        s = max(0.18, min(0.56, base))
        # Very faint cool-charcoal cast for torn glass-struck interior, still neutral shade
        return (s * 0.95, s * 0.94, s)
    if kind == "road":
        # Light worn sandstone tone matching the outer rock flanks seamlessly
        s = 0.86 + 0.12 * n_micro - 0.06 * (road_t ** 2)
        s = max(0.76, min(1.00, s))
        return (s, s * 0.99, s * 0.97)
    # Outer rock: smooth ambient darkening inside big notches + gentle vertical grime
    notch_ao = max(0.0, min(1.0, -notch_val * 2.2))
    foot_ao = 0.14 * math.exp(-(((vy + HH) / 6.0) ** 2))
    s = 0.96 + 0.06 * n_micro - 0.24 * notch_ao - foot_ao
    s = max(0.64, min(1.00, s))
    return (s, s * 0.99, s * 0.97)


def _build_spire_shell(part, inner_sign_x, seed):
    """Closed manifold half of an irregular rock column; flat -Z road hides inside the rock flanks."""
    uv_layer = part.bm.loops.layers.uv.verify()
    ny = 44
    n_arc = 22
    n_in = 16
    n_road = 8

    ys = [-HH + H * j / float(ny) for j in range(ny + 1)]
    x_split = inner_sign_x * HW
    out_dir = -inner_sign_x

    rings = []
    ring_meta = []
    ring_shades = []

    for j, y in enumerate(ys):
        lean = _column_lean_x(y)
        pts = []
        shades = []

        # Flat -Z road strip spans the middle 7 m from x_split outward, then rounds cleanly
        # straight into the irregular rock flank — ZERO projecting flat fin!
        prof_front, notch_front = _col_notch_profile(y, -math.pi * 0.5, inner_sign_x)
        # Keep the road corner pulled INSIDE the rock shoulder width at every height
        shoulder_w = min(W * 0.96, max(6.4, W * prof_front))
        road_w = min(7.0, shoulder_w - 0.45)

        for k in range(n_road + 1):
            t = k / float(n_road)
            # First ~90% stays strictly flat at z = -HD; last point t=1 rounds smoothly back
            rx = x_split + out_dir * (t * road_w)
            rz = -HD
            rx = max(-HW, min(HW, rx))
            pts.append((rx, y, rz))
            shades.append(_vertex_shade("road", rx, y, rz, 0.0, 1.0, t))
            if j == 0:
                ring_meta.append(("road", t))

        # Irregular rounded rock flank wrapping seamlessly from the -Z road edge around to the +Z split seam!
        # Start slightly past -pi/2 and curve smoothly backward so the road never pokes out as a fin.
        z_back_cap = HD * min(1.0, 0.96 * max(0.75, prof_front))
        x_corner = pts[-1][0]
        for k in range(1, n_arc + 1):
            u_arc = k / float(n_arc)
            theta = -math.pi * 0.5 + u_arc * math.pi
            prof, nval = _col_notch_profile(y, theta, inner_sign_x)
            rad_x = (W - 0.08) * prof
            rad_z = HD * prof
            # Slight lean applied to outer silhouette ONLY (clamped cleanly inside [-HW, +HW])
            lean_eff = lean * math.sin(max(0.0, u_arc) * math.pi)
            ox = x_split + out_dir * math.cos(theta) * rad_x + lean_eff
            oz = math.sin(theta) * rad_z
            # Smoothly weld u_arc near 0 to the flat road shoulder so there is zero step or fin!
            if u_arc < 0.24:
                b = u_arc / 0.24
                bs = b * b * (3.0 - 2.0 * b)
                # Ensure outer rock curves outward past x_corner immediately, hiding the flat edge
                ox_tgt = x_corner + out_dir * min(0.85, (W - road_w) * 0.85) * math.sin(bs * math.pi * 0.5)
                ox = ox_tgt * (1.0 - bs) + ox * bs
                oz = (-HD) * (1.0 - bs) + oz * bs
            if k == n_arc:
                ox = x_split
                oz = max(-HD + 2.0, min(HD, z_back_cap))
            ox = max(-HW, min(HW, ox))
            oz = max(-HD, min(HD, oz))
            pts.append((ox, y, oz))
            shades.append(_vertex_shade("outer", ox, y, oz, nval, 1.0, 0.0))
            if j == 0:
                ring_meta.append(("outer", theta))

        # Smoothly shaded torn inner split face from back (+Z) forward to front (-Z)
        z_back = pts[-1][2]
        for k in range(1, n_in):
            t = k / float(n_in)
            iz = z_back * (1.0 - t) + (-HD) * t
            ix = _torn_inner_x(y, iz, inner_sign_x, seed)
            pts.append((ix, y, iz))
            shades.append(_vertex_shade("inner", ix, y, iz, 0.0, abs(t - 0.5), 0.0))
            if j == 0:
                ring_meta.append(("inner", t))

        rings.append([part.bm.verts.new(Vector(g(px, py, pz))) for px, py, pz in pts])
        ring_shades.append(shades)

    m = len(rings[0])
    if "stone" not in part.slots:
        part.slots.append("stone")
    stone_idx = part.slots.index("stone")
    col_layer = part.col

    # Side walls: smooth PER-VERTEX shading (NO flat per-face colors, NO square steps!)
    for j in range(ny):
        r0, r1 = rings[j], rings[j + 1]
        s0, s1 = ring_shades[j], ring_shades[j + 1]
        for i in range(m):
            inext = (i + 1) % m
            kind, _ = ring_meta[i]
            if inner_sign_x > 0:
                f = part.bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
                loop_shades = (s0[i], s0[inext], s1[inext], s1[i])
            else:
                f = part.bm.faces.new((r0[inext], r0[i], r1[i], r1[inext]))
                loop_shades = (s0[inext], s0[i], s1[i], s1[inext])
            f.material_index = stone_idx
            f.smooth = True
            for lp, sh in zip(f.loops, loop_shades):
                lp[col_layer] = common.rgba(sh)
                vx, vy, vz = lp.vert.co.x, lp.vert.co.z, -lp.vert.co.y
                if kind == "inner":
                    lp[uv_layer].uv = (vz * 0.08, vy * 0.04)
                else:
                    lp[uv_layer].uv = _road_uv(vx, vy, vz)

    # Bottom (-Y) & Top (+Y) caps triangulated smoothly to inner centroid
    for end_idx, is_top in ((0, False), (ny, True)):
        ring = rings[end_idx]
        shs = ring_shades[end_idx]
        cx = sum(v.co.x for v in ring) / m
        cy = sum(v.co.y for v in ring) / m
        cz = sum(v.co.z for v in ring) / m
        cv = part.bm.verts.new(Vector((cx, cy, cz)))
        cap_sh = (0.94, 0.93, 0.91) if is_top else (0.72, 0.71, 0.69)
        for i in range(m):
            inext = (i + 1) % m
            if (is_top and inner_sign_x > 0) or ((not is_top) and inner_sign_x < 0):
                f = part.bm.faces.new((cv, ring[i], ring[inext]))
                lsh = (cap_sh, shs[i], shs[inext])
            else:
                f = part.bm.faces.new((cv, ring[inext], ring[i]))
                lsh = (cap_sh, shs[inext], shs[i])
            f.material_index = stone_idx
            f.smooth = True
            for lp, sh in zip(f.loops, lsh):
                lp[col_layer] = common.rgba(sh)
                vx, vy, vz = lp.vert.co.x, lp.vert.co.z, -lp.vert.co.y
                lp[uv_layer].uv = (vx * 0.08, vz * 0.08)


def _add_strike_glass_veins(part, inner_sign_x, seed):
    """One thick jagged fulgurite lightning trunk branching across the entire torn inner face."""
    segs = 22
    pts = []
    for s in range(segs + 1):
        t = s / float(segs)
        y = -18.5 + t * 37.0
        z = (hn(seed + 51, s) - 0.5) * 4.8 + math.sin(t * 7.5 + seed) * 1.9
        z = max(-5.0, min(5.4, z))
        x = _torn_inner_x(y, z, inner_sign_x, seed) + inner_sign_x * 0.04
        x = max(-HW + 0.35, min(HW - 0.35, x))
        pts.append((x, y, z))

    def _branch(p0, dir_z, dy_step, depth, w):
        if depth <= 0:
            return
        ny = max(-18.8, min(18.8, p0[1] + dy_step))
        nz = max(-6.2, min(6.2, p0[2] + dir_z * (1.8 + 1.4 * hn(seed + 77, depth, int(ny)))))
        nx = _torn_inner_x(ny, nz, inner_sign_x, seed) + inner_sign_x * 0.04
        nx = max(-HW + 0.35, min(HW - 0.35, nx))
        p1 = (nx, ny, nz)
        gbeam(part, "strike_glass", p0, p1, w, (0.14, 0.11, 0.22), h=0.68)
        _branch(p1, dir_z, dy_step * 0.85, depth - 1, w * 0.68)
        if depth == 2:
            _branch(p1, -dir_z * 0.7, dy_step * 0.75, 1, w * 0.55)

    for i in range(len(pts) - 1):
        w_v = 0.68 if i % 4 == 0 else 0.44
        gbeam(part, "strike_glass", pts[i], pts[i + 1], w_v, (0.12, 0.10, 0.20), h=0.78)
        if i % 3 == 1 and 1 <= i <= len(pts) - 3:
            dir_z = 1.0 if (i + seed) % 2 == 0 else -1.0
            dy_s = 2.6 if (i % 2 == 0) else -2.2
            _branch(pts[i], dir_z, dy_s, 2, 0.30)


def _add_flush_road_ladder(part, inner_sign_x, seed):
    """Iron ladder & cable clamps recessed flush into the middle of the flat -Z road (relief <= 2 cm)."""
    # Offset ladder centre toward the inner side of the flat road strip so it sits dead-centre on the 7 m lane
    cx = inner_sign_x * 0.55
    z_mid = -HD + 0.04
    z_d = 0.12
    for sx in (-0.48, 0.48):
        cbox(part, "cast_bronze", (0.12, 38.6, z_d), (cx + sx, 0.0, z_mid), C_LADDER_IRON, ch=0.01)
    for k in range(23):
        ry = -17.6 + k * 1.6
        cbox(part, "cast_bronze", (1.06, 0.10, z_d - 0.01), (cx, ry, z_mid + 0.005),
             C_LADDER_IRON if k % 2 else w3.C_BRONZE_DK, ch=0.008)
    clamp_x = cx + (1.45 if seed == 1 else -1.45)
    cbox(part, "cast_bronze", (0.18, 38.0, z_d - 0.01), (clamp_x, 0.0, z_mid + 0.005), w3.C_BRONZE_DK, ch=0.01)
    for k in range(10):
        cy = -16.2 + k * 3.6
        cbox(part, "cast_bronze", (0.58, 0.28, z_d), (clamp_x, cy, z_mid), w3.C_BRONZE, ch=0.01)


def build_half(name, inner_sign_x, seed):
    _setup_spire_slots()
    root = common.empty(name)
    body = Part("Spire")
    _build_spire_shell(body, inner_sign_x, seed)
    _add_strike_glass_veins(body, inner_sign_x, seed)
    _add_flush_road_ladder(body, inner_sign_x, seed)

    w3.finish_pivot(body, (0.0, 0.0, 0.0), parent=root, weather=False)
    w3.export_w3(root, name, max_tris=14000, max_draws=3)


def build_detail1(name, inner_sign_x, seed):
    """Close-up cable clamp bolts along the -Z road face."""
    _setup_spire_slots()
    root = common.empty(name + "_detail1")
    det = Part("Detail")
    cx = inner_sign_x * 0.55
    clamp_x = cx + (1.45 if seed == 1 else -1.45)
    for k in range(10):
        cy = -16.2 + k * 3.6
        for sx in (-0.18, 0.18):
            cbox(det, "cast_bronze", (0.09, 0.09, 0.08), (clamp_x + sx, cy, -HD + 0.01), w3.C_BRONZE_LT, ch=0.008)
    w3.finish_pivot(det, (0.0, 0.0, 0.0), parent=root, weather=False)
    w3.export_w3(root, name + "_detail1", max_tris=4000, max_draws=1)


if __name__ == "__main__":
    build_half("crown_spire_left", +1.0, seed=1)
    build_detail1("crown_spire_left", +1.0, seed=1)
    build_half("crown_spire_right", -1.0, seed=2)
    build_detail1("crown_spire_right", -1.0, seed=2)
