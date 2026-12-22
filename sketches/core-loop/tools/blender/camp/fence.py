"""Camp parts 9 & 10 (Round 2): splintered flume fence staves (14-26 cm), smooth curved mending plates, dark tarred cracked sleeper posts, and flattened iron hoops.

Round 2 fixes:
  - Stave widths varied 0.16..0.26 m (14 to 26 cm) so daylight gaps sit naturally between boards.
  - Long grey grain-split splinters and rotted round crowns replace scissor-cut diagonals.
  - Two in five/ten variants lean subtly (b and d lean 3.2-3.8 deg).
  - Mending plate is ONE smooth curved strip hammered round the stave arc (no center ridge!),
    4 uneven nails, and one upper-right corner lifted outward.
  - Posts are dark tarred creosote railway sleepers (zero orange) with carved vertical top check cracks.
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402

Z_BOT = -0.30
HOOP_ZS = (0.72, 1.92)

STAVE_SPECS = {
    "a": {"width": 0.22, "total_h": 2.68, "break_z": 1.08, "twist": 0.025, "bow": 0.014, "lean": 0.00,  "top": "feathered",  "seed": 901},
    "b": {"width": 0.16, "total_h": 2.95, "break_z": 1.24, "twist": -0.032, "bow": -0.018, "lean": 0.062, "top": "rot_round",  "seed": 902},
    "c": {"width": 0.25, "total_h": 3.16, "break_z": 1.18, "twist": 0.018, "bow": 0.012, "lean": 0.00,  "top": "two_spikes", "seed": 903},
    "d": {"width": 0.19, "total_h": 3.36, "break_z": 1.32, "twist": -0.022, "bow": 0.020, "lean": -0.054, "top": "splinters",  "seed": 904},
    "e": {"width": 0.26, "total_h": 2.82, "break_z": 1.12, "twist": 0.030, "bow": -0.012, "lean": 0.00,  "top": "rot_saddle", "seed": 905},
}


def _top_profile(u, style):
    """Natural wood-grain fracture and rot profiles across u in [-1..1]."""
    if style == "feathered":
        # Long thin splinter fibers following vertical grain
        return (
            0.13 * math.exp(-((u + 0.55) / 0.16) ** 2)
            + 0.22 * math.exp(-((u + 0.08) / 0.14) ** 2)
            + 0.08 * math.exp(-((u - 0.58) / 0.18) ** 2)
            - 0.12 * math.exp(-((u - 0.28) / 0.16) ** 2)
            - 0.06 * (u ** 2)
        )
    if style == "rot_round":
        # Soft weathered rotted dome
        return -0.24 * (u ** 2) + 0.025 * math.sin(u * 5.4) - 0.02 * u
    if style == "two_spikes":
        # Board split straight down the grain leaving two tall ragged teeth
        return (
            0.21 * math.exp(-((u + 0.62) / 0.20) ** 2)
            + 0.15 * math.exp(-((u - 0.52) / 0.22) ** 2)
            - 0.18 * math.exp(-((u - 0.02) / 0.26) ** 2)
            + 0.025 * math.sin(u * 13.0)
        )
    if style == "splinters":
        # Tallest stave: uneven feathered shards along the grain
        return (
            0.26 * math.exp(-((u - 0.12) / 0.14) ** 2)
            + 0.14 * math.exp(-((u + 0.42) / 0.16) ** 2)
            - 0.16 * max(0.0, u - 0.30)
            - 0.10 * max(0.0, -u - 0.55)
            + 0.03 * math.cos(u * 17.0)
        )
    if style == "rot_saddle":
        # Rotted center saddle scooped out between weathered corners
        return -0.18 * math.exp(-((u - 0.08) / 0.42) ** 2) - 0.08 * (u ** 4) + 0.03 * math.sin(u * 9.0)
    return 0.0


def _break_profile(u, base_z, seed, jagged=1.0):
    s = (seed % 7) * 0.72
    slope = 0.075 * (1.0 if seed % 2 == 0 else -1.0) * u
    zig = (
        0.068 * math.sin(u * 8.4 + s)
        + 0.036 * math.sin(u * 17.2 + s * 1.5)
        + 0.018 * math.cos(u * 29.0 + s * 0.8)
    )
    return base_z + slope + zig * jagged


def _stave_point(u, v_frac, z_lo, z_hi, spec, thick=0.068, camber=0.028, is_back=False,
                 top_fn=None, bot_fn=None):
    width = spec["width"]
    z_b = bot_fn(u) if bot_fn is not None else z_lo
    z_t = top_fn(u) if top_fn is not None else z_hi
    z = z_b + (z_t - z_b) * v_frac
    z_norm = max(0.0, (z - Z_BOT) / max(0.1, spec["total_h"]))

    # Feathered tip tapers thinner near the splintered upper edge!
    tip_taper = 1.0 - (0.55 * max(0.0, (z_norm - 0.82) / 0.18) if top_fn is not None else 0.0)
    bevel_edge = 1.0 - 0.18 * (abs(u) ** 5)
    half_t = thick * 0.5 * bevel_edge * max(0.28, tip_taper)

    groove = 0.0
    for hz in HOOP_ZS:
        if z < spec["total_h"] + Z_BOT - 0.22:
            d = abs(z - hz)
            if d < 0.070:
                groove = max(groove, 0.009 * (1.0 - d / 0.070))

    arch = camber * (u ** 2)
    base_y = -camber * 0.5 + arch
    y = base_y + (half_t if is_back else -half_t + groove)

    bow_y = spec["bow"] * math.sin(z_norm * math.pi)
    twist_a = spec["twist"] * (z_norm - 0.35)
    x_lean = spec["lean"] * max(0.0, z)
    x_raw = u * (width * 0.5)
    y_raw = y + bow_y
    x = x_raw * math.cos(twist_a) - y_raw * math.sin(twist_a) + x_lean
    y_out = x_raw * math.sin(twist_a) + y_raw * math.cos(twist_a)
    return Vector((x, y_out, z))


def _build_stave_mesh(part, spec, z_lo, z_hi, nx, nz, top_fn=None, bot_fn=None,
                      slot="camp_plank", split_seam_z=None):
    front, back = [], []
    for iz in range(nz + 1):
        vf = iz / nz
        rf, rb = [], []
        for ix in range(nx + 1):
            u = -1.0 + 2.0 * (ix / nx)
            rf.append(part.bm.verts.new(_stave_point(u, vf, z_lo, z_hi, spec, is_back=False, top_fn=top_fn, bot_fn=bot_fn)))
            rb.append(part.bm.verts.new(_stave_point(u, vf, z_lo, z_hi, spec, is_back=True, top_fn=top_fn, bot_fn=bot_fn)))
        front.append(rf)
        back.append(rb)

    faces = []
    for iz in range(nz):
        for ix in range(nx):
            faces.append(part.bm.faces.new((front[iz][ix], front[iz][ix + 1], front[iz + 1][ix + 1], front[iz + 1][ix])))
            faces.append(part.bm.faces.new((back[iz][ix], back[iz + 1][ix], back[iz + 1][ix + 1], back[iz][ix + 1])))
    for ix in range(nx):
        faces.append(part.bm.faces.new((front[0][ix], back[0][ix], back[0][ix + 1], front[0][ix + 1])))
        faces.append(part.bm.faces.new((front[nz][ix], front[nz][ix + 1], back[nz][ix + 1], back[nz][ix])))
    for iz in range(nz):
        faces.append(part.bm.faces.new((front[iz][0], front[iz + 1][0], back[iz + 1][0], back[iz][0])))
        faces.append(part.bm.faces.new((front[iz][nx], back[iz][nx], back[iz + 1][nx], front[iz + 1][nx])))
    part.paint(faces, slot, (0.0, 0.0, 0.0))

    def paint_stave(co, n, sname, cur):
        if sname != "camp_plank":
            return cur
        r, g, b = cur
        # Concave back (+Y Blender) is water-darkened inside, softer so wood grain still reads.
        back_t = max(0.0, min(1.0, (n.y + 0.15) * 1.15))
        g = max(g, back_t * 0.52)
        # Red canyon dust fades up from ground.
        low_t = max(0.0, min(1.0, (0.42 - co.z) / 0.50))
        r = max(r, low_t * 0.85)
        # Bleached grey upper splinter edge
        if co.z > spec["total_h"] + Z_BOT - 0.35:
            r = max(r, 0.14)
        for hz in HOOP_ZS:
            dy = hz - co.z
            if -0.045 <= dy <= 0.22:
                band = math.exp(-((max(0.0, dy)) / 0.095) ** 2)
                streak = 0.72 + 0.28 * math.sin(co.x * 34.0 + spec["seed"])
                b = max(b, 0.85 * band * streak)
        if split_seam_z is not None and abs(co.z - split_seam_z) < 0.07:
            b = max(b, 0.50)
        return r, g, b

    part.paint_fn(paint_stave, faces)
    return faces


def _add_curved_mending_plate(part, spec, z_break, lod):
    """ONE smooth curved iron mending plate hammered round the stave arc (zero ridge!),
    4 uneven nails, and one upper-right corner subtly lifted outward."""
    z_top = Z_BOT + spec["total_h"]
    pt = 0.012
    ph = 0.32
    nu = 8 if lod == 0 else (5 if lod == 1 else 3)
    nz = 4 if lod == 0 else 2

    in_grid, out_grid = [], []
    for iz in range(nz + 1):
        zf = iz / nz
        wz = z_break - ph * 0.5 + zf * ph
        vf = (wz - Z_BOT) / max(0.1, spec["total_h"])
        ri, ro = [], []
        for iu in range(nu + 1):
            u = -0.92 + 1.84 * (iu / nu)
            # Sample exact front surface of curved stave so plate wraps cleanly around it.
            surf = _stave_point(u, vf, Z_BOT, z_top, spec, is_back=False)
            # Upper-right corner (u -> +0.92, zf -> 1.0) lifts outward by ~2.4 cm!
            lift = 0.024 * max(0.0, (u - 0.15) / 0.77) ** 1.4 * max(0.0, (zf - 0.35) / 0.65) ** 1.4
            p_in = surf + Vector((0.0, -0.003 - lift, 0.0))
            p_out = p_in + Vector((0.0, -pt, 0.0))
            ri.append(part.bm.verts.new(p_in))
            ro.append(part.bm.verts.new(p_out))
        in_grid.append(ri)
        out_grid.append(ro)

    faces = []
    for iz in range(nz):
        for iu in range(nu):
            faces.append(part.bm.faces.new((out_grid[iz][iu], out_grid[iz][iu + 1], out_grid[iz + 1][iu + 1], out_grid[iz + 1][iu])))
            faces.append(part.bm.faces.new((in_grid[iz][iu], in_grid[iz + 1][iu], in_grid[iz + 1][iu + 1], in_grid[iz][iu + 1])))
    for iu in range(nu):
        faces.append(part.bm.faces.new((out_grid[0][iu], in_grid[0][iu], in_grid[0][iu + 1], out_grid[0][iu + 1])))
        faces.append(part.bm.faces.new((out_grid[nz][iu], out_grid[nz][iu + 1], in_grid[nz][iu + 1], in_grid[nz][iu])))
    for iz in range(nz):
        faces.append(part.bm.faces.new((out_grid[iz][0], out_grid[iz + 1][0], in_grid[iz + 1][0], in_grid[iz][0])))
        faces.append(part.bm.faces.new((out_grid[iz][nu], in_grid[iz][nu], in_grid[iz + 1][nu], out_grid[iz + 1][nu])))
    part.paint(faces, "camp_iron", (0.20, 0.0, 0.56))

    # 4 uneven bent/offset forged nails (NOT a sterile grid)
    if lod == 0:
        nails = [(-0.56, -0.095), (-0.42, 0.11), (0.48, -0.105), (0.34, 0.085)]
        for nu_p, dz in nails:
            wz = z_break + dz
            vf = (wz - Z_BOT) / max(0.1, spec["total_h"])
            p = _stave_point(nu_p, vf, Z_BOT, z_top, spec, is_back=False) + Vector((0.0, -pt - 0.004, 0.0))
            part.rivet("camp_iron", p, (0.0, -1.0, 0.0), r=0.013, h=0.010, segs=5, rgb=(0.06, 0.0, 0.72))

    # Two wrapped iron wire bands above and below the mending plate.
    wire_zs = (z_break - 0.21, z_break + 0.21) if lod <= 1 else (z_break,)
    segs = 6 if lod == 0 else 4
    wr = 0.0085
    for wz in wire_zs:
        wvf = (wz - Z_BOT) / max(0.1, spec["total_h"])
        fl = _stave_point(-1.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((-0.010, -0.011, 0.0))
        fc = _stave_point(0.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((0.0, -0.013, 0.0))
        fr = _stave_point(1.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((0.010, -0.011, 0.0))
        br = _stave_point(1.0, wvf, Z_BOT, z_top, spec, is_back=True) + Vector((0.010, 0.011, 0.0))
        bl = _stave_point(-1.0, wvf, Z_BOT, z_top, spec, is_back=True) + Vector((-0.010, 0.011, 0.0))
        pts = [fl, fc, fr, br, bl]
        for i in range(len(pts)):
            part.rod("camp_iron", pts[i], pts[(i + 1) % len(pts)], wr, segs=segs, rgb=(0.12, 0.0, 0.66))
        if lod == 0:
            part.rod("camp_iron", fr, fr + Vector((0.030, -0.016, 0.038)), wr * 0.95, segs=4, rgb=(0.08, 0.0, 0.58))


def build_stave(key, variant="base", lod=0):
    pk.reset_scene()
    spec = STAVE_SPECS[key]
    z_top = Z_BOT + spec["total_h"]
    top_fn = lambda u: z_top + _top_profile(u, spec["top"])

    if variant == "base":
        nx = 10 if lod == 0 else (5 if lod == 1 else 2)
        nz = 8 if lod == 0 else (4 if lod == 1 else 2)
        p = pk.CampPart(f"fence_stave_{key}")
        _build_stave_mesh(p, spec, Z_BOT, z_top, nx, nz, top_fn=top_fn)
        return p.to_object(origin=(0.0, 0.0, 0.0))

    if variant == "split":
        nx = 8 if lod == 0 else (4 if lod == 1 else 2)
        nz_lo = 5 if lod == 0 else (2 if lod == 1 else 1)
        nz_hi = 5 if lod == 0 else (2 if lod == 1 else 1)
        jag = 1.0 if lod <= 1 else 0.45
        brk_fn = lambda u: _break_profile(u, spec["break_z"], spec["seed"], jagged=jag)
        root = pk.add_empty(f"fence_stave_{key}_split", loc=(0.0, 0.0, 0.0))
        low_p = pk.CampPart("low")
        _build_stave_mesh(low_p, spec, Z_BOT, spec["break_z"], nx, nz_lo, top_fn=brk_fn, split_seam_z=spec["break_z"])
        low_p.to_object(origin=(0.0, 0.0, 0.0), parent=root)

        high_p = pk.CampPart("high")
        _build_stave_mesh(high_p, spec, spec["break_z"], z_top, nx, nz_hi, top_fn=top_fn, bot_fn=brk_fn, split_seam_z=spec["break_z"])
        high_p.to_object(origin=(0.0, 0.0, (spec["break_z"] + z_top) * 0.5), parent=root)
        return root

    if variant == "mended":
        nx = 8 if lod == 0 else (4 if lod == 1 else 2)
        nz = 7 if lod == 0 else (4 if lod == 1 else 2)
        p = pk.CampPart(f"fence_stave_{key}_mended")
        _build_stave_mesh(p, spec, Z_BOT, z_top, nx, nz, top_fn=top_fn, split_seam_z=spec["break_z"])
        _add_curved_mending_plate(p, spec, spec["break_z"], lod)
        return p.to_object(origin=(0.0, 0.0, 0.0))

    raise ValueError(variant)


def build_fence_post(lod=0):
    """Dark tarred creosote railway sleeper stood on end, deeply cracked at top end."""
    pk.reset_scene()
    p = pk.CampPart("fence_post")
    z_bot = Z_BOT
    z_top = 3.30
    main_h = (z_top - 0.34) - z_bot

    if lod <= 1:
        # Solid lower tarred body up to z_top - 0.34
        p.box("camp_iron" if False else "camp_timber", (0.34, 0.32, main_h),
              loc=(0.0, 0.0, z_bot + main_h * 0.5), rot=(0.008, -0.010, 0.02),
              rgb=(0.0, 0.88, 0.72), bevel=0.020 if lod == 0 else 0.012)
        # Split top quarters leaving real dark vertical check-cracks into the sleeper end!
        crack_h = 0.36
        cz = z_top - crack_h * 0.5
        quarters = [
            (-0.088, -0.082, 0.155, 0.145, 0.00),
            ( 0.090, -0.080, 0.150, 0.148, -0.03),
            (-0.084,  0.084, 0.158, 0.142, -0.05),
            ( 0.086,  0.082, 0.152, 0.146, -0.02),
        ]
        for qx, qy, qw, qd, dz in quarters:
            p.box("camp_timber", (qw, qd, crack_h + dz), loc=(qx, qy, cz + dz * 0.5),
                  rot=(0.01, -0.01, 0.02), rgb=(0.04, 0.90, 0.78), bevel=0.012 if lod == 0 else 0.0)
        # Rusted iron anti-split end band collar holding the cracked top together.
        p.box("camp_iron", (0.358, 0.338, 0.055), loc=(0.0, 0.0, z_top - 0.28), rgb=(0.05, 0.0, 0.72))
        if lod == 0:
            for side in (-1.0, 1.0):
                p.rivet("camp_iron", (side * 0.18, -0.06, z_top - 0.28), (side, 0.0, 0.0), r=0.014, h=0.012, segs=5, rgb=(0.04, 0.0, 0.78))
            for tz in (0.72, 1.92):
                p.box("camp_iron", (0.28, 0.026, 0.12), loc=(0.0, -0.166, tz), rgb=(0.12, 0.0, 0.72))
                for sx in (-0.09, 0.09):
                    p.hex_bolt("camp_iron", (sx, -0.180, tz), (0.0, -1.0, 0.0), r=0.019, h=0.016, rgb=(0.06, 0.0, 0.80))
    else:
        p.box("camp_timber", (0.34, 0.32, z_top - z_bot), loc=(0.0, 0.0, (z_bot + z_top) * 0.5), rgb=(0.0, 0.88, 0.72))

    # Keep tar/creosote dark (NO orange!) — only slight grey dust at bottom 0.35 m.
    def paint_post(co, n, sname, cur):
        r, g, b = cur
        if sname == "camp_timber":
            low = max(0.0, min(1.0, (0.35 - co.z) / 0.45))
            r = min(0.32, max(r, low * 0.30))
            g = max(g, 0.85)
            b = max(b, 0.70)
        return r, g, b

    p.paint_fn(paint_post)
    root = p.to_object(origin=(0.0, 0.0, 0.0))
    if lod == 0:
        pk.add_colonly_box("fence_post-colonly", (0.35, 0.35, z_top - z_bot), loc=(0.0, 0.0, (z_bot + z_top) * 0.5), parent=root)
    return root


def build_fence_hoop(lod=0):
    """Flume iron tension hoop beaten flat (6.0 x 0.1 x 0.1) with lug shoe (accepted in round 1)."""
    pk.reset_scene()
    p = pk.CampPart("fence_hoop")
    length = 6.0
    segs = 14 if lod == 0 else (7 if lod == 1 else 3)
    half_len = length * 0.5
    thick = 0.024
    height = 0.088

    rows = []
    for k in range(segs + 1):
        t = k / segs
        x = -half_len + t * length
        wave_y = 0.014 * math.sin(t * math.pi * 3.0 + 0.4) + 0.008 * math.sin(t * math.pi * 7.0)
        wave_z = 0.006 * math.cos(t * math.pi * 4.0)
        pts = [
            (x, wave_y - thick * 0.5, 0.05 + wave_z - height * 0.5),
            (x, wave_y + thick * 0.5, 0.05 + wave_z - height * 0.5),
            (x, wave_y + thick * 0.5, 0.05 + wave_z + height * 0.5),
            (x, wave_y - thick * 0.5, 0.05 + wave_z + height * 0.5),
        ]
        rows.append([p.bm.verts.new(Vector(pt)) for pt in pts])
    faces = []
    for k in range(segs):
        r0, r1 = rows[k], rows[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(p.bm.faces.new((r0[i], r1[i], r1[j], r0[j])))
    faces.append(p.bm.faces.new(list(reversed(rows[0]))))
    faces.append(p.bm.faces.new(rows[-1]))
    p.paint(faces, "camp_iron", (0.16, 0.0, 0.56))

    if lod <= 1:
        p.box("camp_iron", (0.20, 0.072, 0.098), loc=(half_len - 0.14, 0.0, 0.05), rgb=(0.12, 0.0, 0.66))
        p.rod("camp_iron", (half_len - 0.24, -0.028, 0.05), (half_len + 0.02, -0.028, 0.05), 0.016, segs=6 if lod == 0 else 4, rgb=(0.08, 0.0, 0.44))
        if lod == 0:
            p.hex_bolt("camp_iron", (half_len - 0.02, -0.028, 0.05), (1.0, 0.0, 0.0), r=0.026, h=0.022, rgb=(0.05, 0.0, 0.34))
            for k in range(5):
                rx = -2.2 + k * 1.1
                p.rivet("camp_iron", (rx, -0.014, 0.05), (0.0, -1.0, 0.0), r=0.013, h=0.010, segs=5, rgb=(0.08, 0.0, 0.68))

    return p.to_object(origin=(0.0, 0.0, 0.0))


def _export_all_lods(name, build_fn, out_dir):
    for lod, suffix in ((0, ""), (1, "_lod1"), (2, "_lod2")):
        root = build_fn(lod)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)


def main():
    out_dir, _ = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for k in ("a", "b", "c", "d", "e"):
        _export_all_lods(f"fence_stave_{k}", lambda lod, k=k: build_stave(k, "base", lod), out_dir)
        _export_all_lods(f"fence_stave_{k}_split", lambda lod, k=k: build_stave(k, "split", lod), out_dir)
        _export_all_lods(f"fence_stave_{k}_mended", lambda lod, k=k: build_stave(k, "mended", lod), out_dir)
    _export_all_lods("fence_post", build_fence_post, out_dir)
    _export_all_lods("fence_hoop", build_fence_hoop, out_dir)


if __name__ == "__main__":
    main()
