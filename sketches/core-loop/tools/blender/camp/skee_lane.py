"""Camp parts 6, 7, 8: the skee lane (spillway chute, penstock flange rings, trash-rack goal frame).

Spec (camp-parts-list.md):
  6  lane_chute_a, _b, _lip   5.0 x 2.4 x 6.0 each   ~3,000 tris
     Concrete floor in a steel half-pipe with external ribs. Pieces fit end to end along glTF Z (Blender Y).
     Trough inside 4.0 wide and 1.1 deep. _b has broken concrete showing rebar; _lip rises 1.6 m at -Y (glTF +Z) or +Z end.
     Rolled surface smooth to 0.03 m.
  7  lane_ring_s, _m, _l      3.2, 4.4, 6.0 across, 0.5 thick   ~2,200 tris
     Penstock flanges with bolt holes + node `clapper` (hanging bolt swinging from top pin).
  8  lane_frame               9.0 x 9.5 x 2.0        ~4,000 tris
     Trash rack bars and two sluice posts. Empties: ring_s, ring_m, ring_l, bell.
"""

import math
import os
import random
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402


# --- Part 6: lane_chute ---

def _chute_rise(t, is_lip):
    """Smooth ramp curve along chute length t in [0..1] (0 = entry, 1 = far/launch end).
    Fits end-to-end along glTF Z (Blender -Y -> +Z glTF: entry at +Y Blender, launch at -Y Blender)."""
    if not is_lip:
        return 0.0
    # Smooth quadratic kick rising 1.6 m at the launch end, tangent horizontal at t=0.
    return 1.6 * (t ** 1.85)


def _chute_profile_pts(half_w=2.0, depth=1.10, nx=12):
    """Smooth concave U-trough cross section (rolled surface accurate within 0.03 m)."""
    pts = []
    for i in range(nx + 1):
        u = -1.0 + 2.0 * (i / nx)
        x = u * half_w
        # Flat rolling bottom across middle 60%, smooth curving banks up to depth at walls.
        au = abs(u)
        if au <= 0.52:
            z = 0.0
        else:
            s = (au - 0.52) / 0.48
            z = depth * (s ** 1.9)
        pts.append((x, z))
    return pts


def _build_chute(variant, lod):
    pk.reset_scene()
    is_lip = variant == "lip"
    is_broken = variant == "b"
    length = 6.0
    half_len = length * 0.5
    inner_half_w = 2.0
    outer_half_w = 2.5
    depth = 1.10
    conc_thick = 0.24
    steel_thick = 0.055
    base_z = 0.28

    ny = 12 if lod == 0 else (6 if lod == 1 else 3)
    nx = 12 if lod == 0 else (8 if lod == 1 else 4)
    if is_lip and lod == 2:
        ny = 5

    p = pk.CampPart(f"lane_chute_{variant}")
    prof = _chute_profile_pts(inner_half_w, depth, nx)

    # 1. Smooth concrete trough floor (closed solid slab following rise curve).
    top_grid, bot_grid = [], []
    rng = random.Random(601 if variant == "a" else (602 if is_broken else 603))
    for iy in range(ny + 1):
        t = iy / ny
        # t=0 at +Y (entry from player), t=1 at -Y (toward rings? Wait: front +Z glTF = -Y Blender).
        # Keep pieces symmetric in flat variants; for lip, rises toward -Y (glTF +Z) or +Y (glTF -Z).
        # Player rolls forward along -Z glTF (+Y Blender) toward the target frame!
        y = -half_len + t * length
        rise = _chute_rise(t, is_lip)
        rt, rb = [], []
        for ix, (px, pz) in enumerate(prof):
            # Subtle broken corner spall on variant _b (kept off center rolling strip!).
            spall = 0.0
            if is_broken and (0.28 <= t <= 0.68) and px > 1.25:
                spall = -0.11 * math.sin((t - 0.28) / 0.40 * math.pi) * min(1.0, (px - 1.25) / 0.55)
            z_top = base_z + pz + rise + spall
            z_bot = z_top - conc_thick - (0.06 if abs(px) < 1.0 else 0.0)
            rt.append(p.bm.verts.new(Vector((px, y, z_top))))
            rb.append(p.bm.verts.new(Vector((px, y, z_bot))))
        top_grid.append(rt)
        bot_grid.append(rb)

    cf = []
    for iy in range(ny):
        for ix in range(nx):
            cf.append(p.bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix])))
            cf.append(p.bm.faces.new((bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1], bot_grid[iy][ix + 1])))
    for ix in range(nx):
        cf.append(p.bm.faces.new((top_grid[0][ix], bot_grid[0][ix], bot_grid[0][ix + 1], top_grid[0][ix + 1])))
        cf.append(p.bm.faces.new((top_grid[ny][ix], top_grid[ny][ix + 1], bot_grid[ny][ix + 1], bot_grid[ny][ix])))
    for iy in range(ny):
        cf.append(p.bm.faces.new((top_grid[iy][0], top_grid[iy + 1][0], bot_grid[iy + 1][0], bot_grid[iy][0])))
        cf.append(p.bm.faces.new((top_grid[iy][nx], bot_grid[iy][nx], bot_grid[iy + 1][nx], top_grid[iy + 1][nx])))
    p.paint(cf, "camp_concrete", (0.28, 0.0, 0.16))

    # 2. Steel outer half-pipe cradle hugging outside the concrete trough.
    s_in_grid, s_out_grid = [], []
    for iy in range(ny + 1):
        t = iy / ny
        y = -half_len + t * length
        rise = _chute_rise(t, is_lip)
        rsi, rso = [], []
        for ix, (px, pz) in enumerate(prof):
            u = -1.0 + 2.0 * (ix / nx)
            ox = px * (outer_half_w / inner_half_w) * (0.95 if abs(u) < 0.55 else 0.99)
            if abs(u) > 0.85:
                ox = math.copysign(inner_half_w + 0.16, px)
            oz = base_z + pz + rise - conc_thick * 0.98
            rsi.append(p.bm.verts.new(Vector((px * 1.01, y, oz + 0.02))))
            rso.append(p.bm.verts.new(Vector((ox, y, oz - steel_thick))))
        s_in_grid.append(rsi)
        s_out_grid.append(rso)

    sf = []
    for iy in range(ny):
        for ix in range(nx):
            sf.append(p.bm.faces.new((s_in_grid[iy][ix], s_in_grid[iy][ix + 1], s_in_grid[iy + 1][ix + 1], s_in_grid[iy + 1][ix])))
            sf.append(p.bm.faces.new((s_out_grid[iy][ix], s_out_grid[iy + 1][ix], s_out_grid[iy + 1][ix + 1], s_out_grid[iy][ix + 1])))
    for ix in range(nx):
        sf.append(p.bm.faces.new((s_in_grid[0][ix], s_out_grid[0][ix], s_out_grid[0][ix + 1], s_in_grid[0][ix + 1])))
        sf.append(p.bm.faces.new((s_in_grid[ny][ix], s_in_grid[ny][ix + 1], s_out_grid[ny][ix + 1], s_out_grid[ny][ix])))
    for iy in range(ny):
        sf.append(p.bm.faces.new((s_in_grid[iy][0], s_in_grid[iy + 1][0], s_out_grid[iy + 1][0], s_out_grid[iy][0])))
        sf.append(p.bm.faces.new((s_in_grid[iy][nx], s_out_grid[iy][nx], s_out_grid[iy + 1][nx], s_in_grid[iy + 1][nx])))
    p.paint(sf, "camp_plate", (0.24, 0.0, 0.42))

    # 3. Heavy external steel side flange coping + stiffening ribs resting firmly on ground (z <= -0.30).
    rib_ts = (0.08, 0.36, 0.64, 0.92) if lod == 0 else ((0.12, 0.50, 0.88) if lod == 1 else (0.15, 0.85))
    for rt in rib_ts:
        ry = -half_len + rt * length
        rise = _chute_rise(rt, is_lip)
        for side in (-1.0, 1.0):
            # Vertical side gusset leg buried to z = -0.30
            top_leg = base_z + depth + rise + 0.02
            h_leg = top_leg + 0.30
            p.box("camp_iron", (0.14, 0.14, h_leg),
                  loc=(side * (outer_half_w - 0.18), ry, -0.30 + h_leg * 0.5),
                  rgb=(0.35, 0.0, 0.48))
            # Diagonal steel cradle web bracing the side wall down to the ground sill
            p.beam("camp_iron", (side * (outer_half_w - 0.22), ry, top_leg - 0.12),
                   (side * (inner_half_w - 0.55), ry, -0.05), 0.11, 0.12, rgb=(0.28, 0.0, 0.52))
            if lod == 0:
                p.rivet("camp_iron", (side * (outer_half_w - 0.11), ry, top_leg - 0.16), (side, 0.0, 0.0), r=0.024, h=0.018, segs=5, rgb=(0.12, 0.0, 0.64))
                p.rivet("camp_iron", (side * (outer_half_w - 0.11), ry, top_leg - 0.52), (side, 0.0, 0.0), r=0.024, h=0.018, segs=5, rgb=(0.12, 0.0, 0.64))
        # Bottom transverse sill beam under concrete floor
        p.box("camp_iron", (outer_half_w * 2.0 - 0.24, 0.16, 0.18),
              loc=(0.0, ry, max(-0.08, base_z + rise - conc_thick - 0.12)), rgb=(0.42, 0.0, 0.50))

    # Longitudinal top side coping rails (rolled metal lips on both sides of the chute)
    if lod <= 1:
        rail_segs = 8 if (is_lip and lod == 0) else (4 if is_lip else 1)
        for side in (-1.0, 1.0):
            for k in range(rail_segs):
                t0, t1 = k / rail_segs, (k + 1) / rail_segs
                y0, y1 = -half_len + t0 * length, -half_len + t1 * length
                z0 = base_z + depth + _chute_rise(t0, is_lip) + 0.03
                z1 = base_z + depth + _chute_rise(t1, is_lip) + 0.03
                p.beam("camp_iron", (side * (inner_half_w + 0.12), y0, z0),
                       (side * (inner_half_w + 0.12), y1, z1), 0.24, 0.08, rgb=(0.20, 0.0, 0.44))

    # Exposed rusted rebar rods inside the spalled bank of variant _b!
    if is_broken and lod <= 1:
        for rz_off, rx_pos in ((0.02, 1.48), (0.06, 1.66), (0.12, 1.82)):
            z_b = base_z + depth * (((rx_pos / inner_half_w) - 0.52) / 0.48) ** 1.9 + rz_off
            p.rod("camp_iron", (rx_pos, -1.25, z_b - 0.06), (rx_pos + 0.03, 1.15, z_b - 0.04),
                  0.016, segs=5, rgb=(0.08, 0.0, 0.78))
        p.rod("camp_iron", (1.36, -0.55, base_z + 0.48), (1.92, -0.50, base_z + 0.92), 0.014, segs=5, rgb=(0.08, 0.0, 0.76))
        p.rod("camp_iron", (1.36, 0.18, base_z + 0.48), (1.92, 0.24, base_z + 0.92), 0.014, segs=5, rgb=(0.08, 0.0, 0.76))

    # Vertex colour storytelling: bright worn track down center, dust on banks and base.
    def paint_chute(co, n, slot, cur):
        r, g, b = cur
        low = max(0.0, min(1.0, (0.40 - co.z) / 0.45))
        r = max(r, low * 0.78)
        if slot == "camp_concrete":
            # Ball rolling groove darkened slightly / dust swept away in center.
            if abs(co.x) < 1.05 and n.z > 0.7:
                r = min(r, 0.12)
                g = max(g, 0.15)
        return r, g, b

    p.paint_fn(paint_chute)
    root = p.to_object(origin=(0.0, 0.0, 0.0))

    if lod == 0:
        # Solid trough collision slab + two side curbs (>= 0.28 m thick each).
        if not is_lip:
            pk.add_colonly_box("lane_chute_floor-colonly", (4.4, length, 0.34), loc=(0.0, 0.0, base_z - 0.17), parent=root)
            for side in (-1.0, 1.0):
                pk.add_colonly_box(f"lane_chute_wall_{'l' if side < 0 else 'r'}-colonly", (0.44, length, depth + 0.24),
                                   loc=(side * (inner_half_w + 0.18), 0.0, base_z + depth * 0.5), parent=root)
        else:
            pk.add_colonly_box("lane_chute_lip-colonly", (4.4, length, 0.40), loc=(0.0, 0.0, base_z + 0.55), rot=(0.26, 0.0, 0.0), parent=root)
    return root


# --- Part 7: lane_ring_s, _m, _l ---

def _build_ring(tag, diameter, lod):
    pk.reset_scene()
    r_out = diameter * 0.5
    thick = 0.50
    flange_w = max(0.32, diameter * 0.095)
    r_in = r_out - flange_w
    segs = 28 if lod == 0 else (16 if lod == 1 else 10)

    p = pk.CampPart(f"lane_ring_{tag}")
    # Main thick riveted penstock flange barrel (axis along Y Blender -> Z glTF so ring faces player!)
    p.ring("camp_iron", r_in, r_out - 0.05, thick, segs=segs,
           loc=(0.0, 0.0, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.14, 0.0, 0.42))
    # Front and back wide stepped flange rims
    for sy in (-1.0, 1.0):
        p.ring("camp_plate", r_in - 0.02, r_out + 0.04, 0.085, segs=segs,
               loc=(0.0, sy * (thick * 0.5 - 0.042), 0.0), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.18, 0.0, 0.48))

    # Bolt ring studs around the penstock flange face!
    if lod <= 1:
        n_bolts = 16 if (lod == 0 and diameter > 4.0) else (12 if lod == 0 else 8)
        for k in range(n_bolts):
            a = k * (2.0 * math.pi / n_bolts)
            bx = math.cos(a) * (r_out - flange_w * 0.32)
            bz = math.sin(a) * (r_out - flange_w * 0.32)
            for sy in (-1.0, 1.0):
                p.hex_bolt("camp_iron", (bx, sy * (thick * 0.5 + 0.002), bz), (0.0, sy, 0.0),
                           r=0.042, h=0.036, rgb=(0.08, 0.0, 0.62))

    # Two forged hanging shackle ears on top rim to mount inside lane_frame (seated deep into rim).
    for sx in (-0.34, 0.34):
        p.box("camp_iron", (0.14, 0.22, 0.34), loc=(sx, 0.0, r_out - 0.03), rgb=(0.12, 0.0, 0.50))

    # Rubbed bright worn steel inner bevel ring where the ball kisses the flange!
    p.ring("camp_worn", r_in - 0.025, r_in + 0.02, thick * 0.42, segs=segs,
           loc=(0.0, 0.0, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.04, 0.0, 0.08))

    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # Child node `clapper`: hanging bolt pivoted at the top inside edge that swings when hit!
    clap_pivot = (0.0, 0.0, r_in - 0.03)
    clap = pk.CampPart("clapper")
    clap_len = min(0.95, r_in * 0.62)
    clap.cyl("camp_iron", 0.075, 0.075, 0.14, segs=8 if lod == 0 else 5, loc=clap_pivot, rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.08, 0.0, 0.46))
    clap.rod("camp_iron", clap_pivot, (0.0, 0.0, clap_pivot[2] - clap_len), 0.042, segs=6 if lod == 0 else 4, rgb=(0.06, 0.0, 0.38))
    clap.cyl("camp_worn", 0.115, 0.095, 0.22, segs=8 if lod == 0 else 5,
             loc=(0.0, 0.0, clap_pivot[2] - clap_len - 0.08), rgb=(0.02, 0.0, 0.12))
    clap.to_object(origin=clap_pivot, parent=root)
    return root


# --- Part 8: lane_frame ---

def _build_frame(lod):
    pk.reset_scene()
    p = pk.CampPart("lane_frame")
    w = 9.0
    h = 9.5
    half_w = w * 0.5
    z_bot = -0.30

    # Two massive riveted sluice posts (H-beam feel built from real flanges + web), buried to -0.30.
    for side in (-1.0, 1.0):
        px = side * (half_w - 0.38)
        # Concrete footing collar buried in canyon floor.
        p.box("camp_concrete", (1.28, 1.48, 0.88), loc=(px, 0.0, 0.14), rgb=(0.76, 0.0, 0.18), bevel=0.04 if lod == 0 else 0.0)
        # Vertical H-section post
        post_h = h - z_bot
        cz = z_bot + post_h * 0.5
        p.box("camp_iron", (0.14, 0.62, post_h), loc=(px, 0.0, cz), rgb=(0.24, 0.0, 0.44))
        for fy in (-0.34, 0.34):
            p.box("camp_iron", (0.48, 0.09, post_h), loc=(px, fy, cz), rgb=(0.24, 0.0, 0.48))
        # Diagonal back knee brace anchored to ground behind the post.
        p.beam("camp_iron", (px, 0.28, 5.2), (px, 1.85, -0.25), 0.22, 0.22, rgb=(0.30, 0.0, 0.52))
        p.box("camp_concrete", (0.68, 0.68, 0.52), loc=(px, 1.88, -0.04), rgb=(0.82, 0.0, 0.16), bevel=0.03 if lod == 0 else 0.0)

        if lod == 0:
            for k in range(10):
                rz = 0.8 + k * 0.86
                p.rivet("camp_iron", (px + side * 0.16, -0.39, rz), (0.0, -1.0, 0.0), r=0.024, h=0.018, segs=5, rgb=(0.08, 0.0, 0.62))
                p.rivet("camp_iron", (px - side * 0.16, -0.39, rz), (0.0, -1.0, 0.0), r=0.024, h=0.018, segs=5, rgb=(0.08, 0.0, 0.62))

    # Top heavy truss header beam & mid cross-girder carrying the three penstock rings.
    p.box("camp_iron", (w, 0.68, 0.46), loc=(0.0, 0.0, h - 0.23), rgb=(0.14, 0.0, 0.46))
    p.box("camp_iron", (w - 0.4, 0.36, 0.26), loc=(0.0, 0.0, 6.25), rgb=(0.16, 0.0, 0.48))
    p.box("camp_iron", (w - 0.4, 0.36, 0.26), loc=(0.0, 0.0, 0.22), rgb=(0.55, 0.0, 0.52))

    # Diagonal truss lacing across top header bay.
    if lod <= 1:
        n_bay = 6 if lod == 0 else 4
        span = w - 1.0
        for i in range(n_bay):
            x0 = -span * 0.5 + i * (span / n_bay)
            x1 = x0 + (span / n_bay)
            p.beam("camp_iron", (x0, 0.0, h - 0.42), (x1, 0.0, h - 1.25), 0.10, 0.10, rgb=(0.14, 0.0, 0.50))
            p.beam("camp_iron", (x1, 0.0, h - 0.42), (x0, 0.0, h - 1.25), 0.10, 0.10, rgb=(0.14, 0.0, 0.50))
        p.box("camp_iron", (w - 0.4, 0.28, 0.18), loc=(0.0, 0.0, h - 1.25), rgb=(0.14, 0.0, 0.48))

    # Trash-rack vertical grate bars welded straight into the frame cross-girders (y=0.0).
    n_bars = 14 if lod == 0 else (8 if lod == 1 else 4)
    for i in range(n_bars):
        bx = -3.75 + i * (7.50 / max(1, n_bars - 1))
        if abs(bx) > 3.15:
            p.box("camp_plate", (0.065, 0.12, 6.2), loc=(bx, 0.0, 3.2), rgb=(0.24, 0.0, 0.56))
        else:
            p.box("camp_plate", (0.055, 0.10, 2.2), loc=(bx, 0.0, 7.28), rgb=(0.18, 0.0, 0.54))

    # Forged crown bell bracket mounted at top center.
    p.beam("camp_iron", (0.0, 0.0, h), (0.0, -0.58, h + 0.18), 0.12, 0.12, rgb=(0.12, 0.0, 0.46))

    p.paint_fn(lambda co, n, slot, cur: (
        max(cur[0], max(0.0, min(1.0, (0.45 - co.z) / 0.50)) * 0.80),
        cur[1],
        cur[2],
    ))
    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # Required empties (glTF local +Z points front/toward player).
    pk.add_empty("ring_l", loc=(0.0, 0.0, 3.22), rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("ring_m", loc=(-2.35, 0.0, 5.20), rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("ring_s", loc=(2.35, 0.0, 6.65), rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("bell", loc=(0.0, -0.60, h - 0.05), rot=(0.0, 0.0, 0.0), parent=root)

    if lod == 0:
        for side in (-1.0, 1.0):
            pk.add_colonly_box(f"lane_frame_post_{'l' if side < 0 else 'r'}-colonly",
                               (0.75, 0.90, h), loc=(side * (half_w - 0.38), 0.0, h * 0.5), parent=root)
        pk.add_colonly_box("lane_frame_top-colonly", (w, 0.80, 0.65), loc=(0.0, 0.0, h - 0.30), parent=root)
    return root


def _export_lods(name, fn, out_dir):
    for lod, suf in ((0, ""), (1, "_lod1"), (2, "_lod2")):
        root = fn(lod)
        path = os.path.join(out_dir, f"{name}{suf}.glb")
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)


def main():
    out_dir, _ = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for var in ("a", "b", "lip"):
        _export_lods(f"lane_chute_{var}", lambda lod, v=var: _build_chute(v, lod), out_dir)
    for tag, diam in (("s", 3.2), ("m", 4.4), ("l", 6.0)):
        _export_lods(f"lane_ring_{tag}", lambda lod, t=tag, d=diam: _build_ring(t, d, lod), out_dir)
    _export_lods("lane_frame", _build_frame, out_dir)


if __name__ == "__main__":
    main()
