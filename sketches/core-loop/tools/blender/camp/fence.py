"""Camp parts 9 & 10: wooden flume fence staves, sleeper posts, and flattened iron hoops.

Spec (camp-parts-list.md):
  9  fence_stave_a..e        0.45 x 2.6..3.4 x 0.12   ~250 tris  (LOD1 ~35%, LOD2 ~12%)
     fence_stave_a..e_split  two nodes: low (stays), high (flies)  ~400 tris
     fence_stave_a..e_mended same stave + iron plate & wire wrap   ~400 tris
  10 fence_post              0.35 x 3.6 x 0.35        ~300 tris  (sleeper on end + colonly)
     fence_hoop              6.0 x 0.1 x 0.1          ~200 tris  (beaten flat hoop + lug shoe)

Origin at ground level (z=0 in Blender). Staves and posts bury to z=-0.30.
Vertex colour (single Color layer): R = red dust, G = wet/water-dark (back of stave / creosote), B = rust.
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import common  # noqa: E402
import parts_kit as pk  # noqa: E402

Z_BOT = -0.30
HOOP_ZS = (0.72, 1.92)

STAVE_SPECS = {
    "a": {"total_h": 2.65, "break_z": 1.08, "twist": 0.025, "bow": 0.014, "top": "notch_left",  "seed": 901},
    "b": {"total_h": 2.95, "break_z": 1.24, "twist": -0.032, "bow": -0.018, "top": "diag_right", "seed": 902},
    "c": {"total_h": 3.15, "break_z": 1.18, "twist": 0.018, "bow": 0.012, "top": "step",        "seed": 903},
    "d": {"total_h": 3.35, "break_z": 1.32, "twist": -0.022, "bow": 0.020, "top": "splinter",   "seed": 904},
    "e": {"total_h": 2.80, "break_z": 1.12, "twist": 0.030, "bow": -0.012, "top": "dog_ear",    "seed": 905},
}


def _top_profile(u, style):
    """Return top height offset in metres across stave width u in [-1..1]."""
    if style == "notch_left":
        if u < -0.35:
            return -0.14
        return -0.02 * u + 0.018 * math.sin(u * 4.5)
    if style == "diag_right":
        return -0.095 * u - 0.035 * (u ** 2)
    if style == "step":
        return -0.16 if u > 0.28 else 0.015 * math.cos(u * 5.0)
    if style == "splinter":
        return 0.075 * math.exp(-((u + 0.12) / 0.36) ** 2) - 0.09 * max(0.0, u - 0.15)
    if style == "dog_ear":
        return -0.12 * max(0.0, abs(u) - 0.42) / 0.58 - 0.02
    return 0.0


def _break_profile(u, base_z, seed, jagged=1.0):
    """Diagonal splintered wood break line across stave width u in [-1..1]."""
    s = (seed % 7) * 0.65
    slope = 0.095 * (1.0 if seed % 2 == 0 else -1.0) * u
    zig = (
        0.052 * math.sin(u * 7.2 + s)
        + 0.028 * math.sin(u * 15.5 + s * 1.7)
        + 0.014 * math.cos(u * 27.0 + s * 0.9)
    )
    return base_z + slope + zig * jagged


def _stave_point(u, v_frac, z_lo, z_hi, spec, width=0.45, thick=0.078, camber=0.042, is_back=False,
                 top_fn=None, bot_fn=None):
    """Compute one vertex of a curved flume stave.
    Front (-Y Blender -> +Z glTF) is the convex outside face; back (+Y Blender) is concave water-dark inside.
    """
    z_b = bot_fn(u) if bot_fn is not None else z_lo
    z_t = top_fn(u) if top_fn is not None else z_hi
    z = z_b + (z_t - z_b) * v_frac
    z_norm = (z - Z_BOT) / max(0.1, spec["total_h"])

    # Slight radial narrowing on edges so stave reads like a tongue-and-groove flume plank.
    bevel_edge = 1.0 - 0.16 * (abs(u) ** 6)
    half_t = thick * 0.5 * bevel_edge

    # Hoop groove indentation where iron bands squeezed the wet wood.
    groove = 0.0
    for hz in HOOP_ZS:
        if z < spec["total_h"] + Z_BOT - 0.18:
            d = abs(z - hz)
            if d < 0.075:
                groove = max(groove, 0.011 * (1.0 - d / 0.075))

    # Cross-section curvature (outer front curves toward -Y at center).
    arch = camber * (u ** 2)
    base_y = -camber * 0.5 + arch
    y = base_y + (half_t if is_back else -half_t + groove)

    # Subtle warp twist & bow along height so 60 staves never look ruler-stamped.
    bow_y = spec["bow"] * math.sin(z_norm * math.pi)
    twist_a = spec["twist"] * (z_norm - 0.35)
    x_raw = u * (width * 0.5)
    y_raw = y + bow_y
    x = x_raw * math.cos(twist_a) - y_raw * math.sin(twist_a)
    y_out = x_raw * math.sin(twist_a) + y_raw * math.cos(twist_a)
    return Vector((x, y_out, z))


def _build_stave_mesh(part, spec, z_lo, z_hi, nx, nz, top_fn=None, bot_fn=None,
                      width=0.45, thick=0.078, camber=0.042, slot="camp_plank",
                      split_seam_z=None):
    """Build a closed curved stave prism with optional fracture top/bottom functions."""
    front = []
    back = []
    for iz in range(nz + 1):
        vf = iz / nz
        rf, rb = [], []
        for ix in range(nx + 1):
            u = -1.0 + 2.0 * (ix / nx)
            pf = _stave_point(u, vf, z_lo, z_hi, spec, width, thick, camber, False, top_fn, bot_fn)
            pb = _stave_point(u, vf, z_lo, z_hi, spec, width, thick, camber, True, top_fn, bot_fn)
            rf.append(part.bm.verts.new(pf))
            rb.append(part.bm.verts.new(pb))
        front.append(rf)
        back.append(rb)

    faces = []
    for iz in range(nz):
        for ix in range(nx):
            # Front (-Y facing -> outward normal roughly -Y)
            faces.append(part.bm.faces.new((front[iz][ix], front[iz][ix + 1], front[iz + 1][ix + 1], front[iz + 1][ix])))
            # Back (+Y facing -> outward normal roughly +Y)
            faces.append(part.bm.faces.new((back[iz][ix], back[iz + 1][ix], back[iz + 1][ix + 1], back[iz][ix + 1])))
    # Bottom and top caps
    for ix in range(nx):
        faces.append(part.bm.faces.new((front[0][ix], back[0][ix], back[0][ix + 1], front[0][ix + 1])))
        faces.append(part.bm.faces.new((front[nz][ix], front[nz][ix + 1], back[nz][ix + 1], back[nz][ix])))
    # Left and right radial edges
    for iz in range(nz):
        faces.append(part.bm.faces.new((front[iz][0], front[iz + 1][0], back[iz + 1][0], back[iz][0])))
        faces.append(part.bm.faces.new((front[iz][nx], back[iz][nx], back[iz + 1][nx], front[iz + 1][nx])))

    part.paint(faces, slot, (0.0, 0.0, 0.0))

    def paint_stave(co, n, sname, cur):
        if sname != "camp_plank":
            return cur
        r, g, b = cur
        # Back (+Y Blender -> -Z glTF) is the water-darkened inside of the old flume.
        back_t = max(0.0, min(1.0, (n.y + 0.15) * 1.15))
        g = max(g, back_t * 0.84)
        # Bottom 0.40 m buried/splashed with red canyon dust.
        low_t = max(0.0, min(1.0, (0.42 - co.z) / 0.50))
        r = max(r, low_t * 0.86)
        # Upward top faces pick up a little settled dust.
        if n.z > 0.5:
            r = max(r, 0.28)
        # Hoop iron rust bands bleeding downward 0.20 m below each hoop groove.
        for hz in HOOP_ZS:
            dy = hz - co.z
            if -0.045 <= dy <= 0.22:
                band = math.exp(-((max(0.0, dy)) / 0.095) ** 2)
                streak = 0.72 + 0.28 * math.sin(co.x * 29.0 + spec["seed"])
                b = max(b, 0.90 * band * streak)
        # Slightly darken right along a mended fracture seam.
        if split_seam_z is not None:
            if abs(co.z - split_seam_z) < 0.08:
                b = max(b, 0.55)
        return r, g, b

    part.paint_fn(paint_stave, faces)
    return faces


def _add_mending_plate_and_wire(part, spec, z_break, lod):
    """Rusted iron mending plate bolted across the break + two double-wrapped wire ties.
    Samples exact stave curvature via _stave_point so plates/wires sit cleanly proud of wood."""
    z_top = Z_BOT + spec["total_h"]
    vf = (z_break - Z_BOT) / max(0.1, spec["total_h"])
    pt = 0.016
    ph = 0.36

    # Sample actual curved front (-Y) and back (+Y) points across the stave width.
    pf_l = _stave_point(-0.82, vf, Z_BOT, z_top, spec, is_back=False)
    pf_c = _stave_point(0.0, vf, Z_BOT, z_top, spec, is_back=False)
    pf_r = _stave_point(0.82, vf, Z_BOT, z_top, spec, is_back=False)
    pb_l = _stave_point(-0.82, vf, Z_BOT, z_top, spec, is_back=True)
    pb_r = _stave_point(0.82, vf, Z_BOT, z_top, spec, is_back=True)

    # Two angled mending straps hugging the front convex arc cleanly outside the wood.
    for a, b in ((pf_l, pf_c), (pf_c, pf_r)):
        mid = (a + b) * 0.5
        d = b - a
        seg_len = d.length + 0.015
        ang = math.atan2(d.y, d.x)
        # Normal pointing outward (-Y roughly) perpendicular to strap segment.
        n_out = Vector((d.y, -d.x, 0.0)).normalized()
        if n_out.y > 0:
            n_out = -n_out
        center = mid + n_out * (pt * 0.5 + 0.005)
        part.box("camp_iron", (seg_len, pt, ph), loc=center, rot=(0.0, 0.0, ang), rgb=(0.24, 0.0, 0.55))
        if lod == 0:
            for frac in (0.30, 0.72):
                bp = a.lerp(b, frac) + n_out * (pt + 0.004)
                for dz in (-0.115, 0.115):
                    part.rivet("camp_iron", (bp.x, bp.y, z_break + dz), n_out, r=0.015, h=0.013, segs=5, rgb=(0.08, 0.0, 0.72))

    # Back clamping bar hugging the concave inside surface.
    b_mid = (pb_l + pb_r) * 0.5
    bd = pb_r - pb_l
    b_ang = math.atan2(bd.y, bd.x)
    part.box("camp_iron", (bd.length + 0.01, 0.014, 0.15), loc=(b_mid.x, b_mid.y + 0.012, z_break), rot=(0.0, 0.0, b_ang), rgb=(0.18, 0.0, 0.62))

    # Two wrapped iron wire bands above and below the mending plate, clear of the wood.
    wire_zs = (z_break - 0.24, z_break + 0.24) if lod <= 1 else (z_break,)
    segs = 6 if lod == 0 else 4
    wr = 0.009
    for wz in wire_zs:
        wvf = (wz - Z_BOT) / max(0.1, spec["total_h"])
        fl = _stave_point(-1.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((-0.012, -0.012, 0.0))
        fc = _stave_point(0.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((0.0, -0.014, 0.0))
        fr = _stave_point(1.0, wvf, Z_BOT, z_top, spec, is_back=False) + Vector((0.012, -0.012, 0.0))
        br = _stave_point(1.0, wvf, Z_BOT, z_top, spec, is_back=True) + Vector((0.012, 0.012, 0.0))
        bl = _stave_point(-1.0, wvf, Z_BOT, z_top, spec, is_back=True) + Vector((-0.012, 0.012, 0.0))
        loop_pts = [fl, fc, fr, br, bl]
        for i in range(len(loop_pts)):
            part.rod("camp_iron", loop_pts[i], loop_pts[(i + 1) % len(loop_pts)], wr, segs=segs, rgb=(0.12, 0.0, 0.66))
        if lod == 0:
            # Twisted wire pigtail on the front-right edge.
            part.rod("camp_iron", fr, fr + Vector((0.036, -0.018, 0.044)), wr * 0.95, segs=4, rgb=(0.08, 0.0, 0.58))


def build_stave(key, variant="base", lod=0):
    pk.reset_scene()
    spec = STAVE_SPECS[key]
    z_top = Z_BOT + spec["total_h"]
    top_fn = lambda u: z_top + _top_profile(u, spec["top"])

    if variant == "base":
        nx = 6 if lod == 0 else (4 if lod == 1 else 2)
        nz = 9 if lod == 0 else (4 if lod == 1 else 2)
        p = pk.CampPart(f"fence_stave_{key}")
        _build_stave_mesh(p, spec, Z_BOT, z_top, nx, nz, top_fn=top_fn)
        return p.to_object(origin=(0.0, 0.0, 0.0))

    if variant == "split":
        nx = 6 if lod == 0 else (3 if lod == 1 else 2)
        nz_lo = 5 if lod == 0 else (3 if lod == 1 else 1)
        nz_hi = 5 if lod == 0 else (3 if lod == 1 else 1)
        jag = 1.0 if lod <= 1 else 0.45
        brk_fn = lambda u: _break_profile(u, spec["break_z"], spec["seed"], jagged=jag)
        # Slight gap/offset hidden visually by matching splinter profile.
        root = pk.add_empty(f"fence_stave_{key}_split", loc=(0.0, 0.0, 0.0))
        low_p = pk.CampPart("low")
        _build_stave_mesh(low_p, spec, Z_BOT, spec["break_z"], nx, nz_lo, top_fn=brk_fn, split_seam_z=spec["break_z"])
        low_p.to_object(origin=(0.0, 0.0, 0.0), parent=root)

        high_p = pk.CampPart("high")
        _build_stave_mesh(high_p, spec, spec["break_z"], z_top, nx, nz_hi, top_fn=top_fn, bot_fn=brk_fn, split_seam_z=spec["break_z"])
        hi_origin = (0.0, 0.0, (spec["break_z"] + z_top) * 0.5)
        high_p.to_object(origin=hi_origin, parent=root)
        return root

    if variant == "mended":
        nx = 6 if lod == 0 else (3 if lod == 1 else 2)
        nz = 8 if lod == 0 else (4 if lod == 1 else 2)
        p = pk.CampPart(f"fence_stave_{key}_mended")
        _build_stave_mesh(p, spec, Z_BOT, z_top, nx, nz, top_fn=top_fn, split_seam_z=spec["break_z"])
        _add_mending_plate_and_wire(p, spec, spec["break_z"], lod)
        return p.to_object(origin=(0.0, 0.0, 0.0))

    raise ValueError(variant)


def build_fence_post(lod=0):
    """Part 10: Old creosote railway sleeper stood on end (0.35 x 3.6 x 0.35), buried to -0.30."""
    pk.reset_scene()
    p = pk.CampPart("fence_post")
    z_bot = Z_BOT
    z_top = 3.30
    h = z_top - z_bot
    cz = (z_bot + z_top) * 0.5

    if lod <= 1:
        p.box("camp_timber", (0.34, 0.32, h), loc=(0.0, 0.0, cz), rot=(0.008, -0.012, 0.02),
              rgb=(0.0, 0.25, 0.14), bevel=0.022 if lod == 0 else 0.015)
        # Old weathered rail tie-plate collar band & iron strap near top to prevent checking.
        p.box("camp_iron", (0.358, 0.338, 0.055), loc=(0.0, 0.0, z_top - 0.24), rgb=(0.06, 0.0, 0.62))
        if lod == 0:
            for side in (-1.0, 1.0):
                p.rivet("camp_iron", (side * 0.18, -0.06, z_top - 0.24), (side, 0.0, 0.0), r=0.014, h=0.012, segs=5, rgb=(0.05, 0.0, 0.72))
            # Leftover railway spike / bolt stubs from its sleeper life.
            for tz in (0.72, 1.92):
                p.box("camp_iron", (0.28, 0.026, 0.12), loc=(0.0, -0.166, tz), rgb=(0.15, 0.0, 0.68))
                for sx in (-0.09, 0.09):
                    p.hex_bolt("camp_iron", (sx, -0.180, tz), (0.0, -1.0, 0.0), r=0.019, h=0.016, rgb=(0.08, 0.0, 0.76))
    else:
        p.box("camp_timber", (0.34, 0.32, h), loc=(0.0, 0.0, cz), rgb=(0.0, 0.25, 0.14))

    def paint_post(co, n, sname, cur):
        r, g, b = cur
        low = max(0.0, min(1.0, (0.45 - co.z) / 0.55))
        r = max(r, low * 0.88)
        if sname == "camp_timber":
            # Creosote/oil stain bands running down below tie-plate heights.
            g = max(g, 0.22 + 0.38 * (1.0 - max(0.0, (co.z - 0.2) / 3.0)))
            if n.z > 0.5:
                r = max(r, 0.32)
            for tz in (0.72, 1.92):
                if -0.06 <= tz - co.z <= 0.26:
                    b = max(b, 0.65 * math.exp(-((max(0.0, tz - co.z)) / 0.12) ** 2))
        return r, g, b

    p.paint_fn(paint_post)
    root = p.to_object(origin=(0.0, 0.0, 0.0))
    if lod == 0:
        pk.add_colonly_box("fence_post-colonly", (0.35, 0.35, h), loc=(0.0, 0.0, cz), parent=root)
    return root


def build_fence_hoop(lod=0):
    """Part 10: Flume iron tension hoop beaten flat (6.0 x 0.1 x 0.1) with lug shoe."""
    pk.reset_scene()
    p = pk.CampPart("fence_hoop")
    length = 6.0
    segs = 14 if lod == 0 else (7 if lod == 1 else 3)
    half_len = length * 0.5
    thick = 0.024
    height = 0.088

    # Slightly hammered wavy flat iron strap along X, centered at z = 0.05.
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

    # Flume tension lug shoe + threaded stub rod + hex nut near one end.
    if lod <= 1:
        p.box("camp_iron", (0.20, 0.072, 0.098), loc=(half_len - 0.14, 0.0, 0.05), rgb=(0.12, 0.0, 0.66))
        p.rod("camp_iron", (half_len - 0.24, -0.028, 0.05), (half_len + 0.02, -0.028, 0.05), 0.016, segs=6 if lod == 0 else 4, rgb=(0.08, 0.0, 0.44))
        if lod == 0:
            p.hex_bolt("camp_iron", (half_len - 0.02, -0.028, 0.05), (1.0, 0.0, 0.0), r=0.026, h=0.022, rgb=(0.05, 0.0, 0.34))
            # Evenly spaced old staple/bolt nail marks along the flattened strap.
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
    out_dir, render_dir = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for k in ("a", "b", "c", "d", "e"):
        _export_all_lods(f"fence_stave_{k}", lambda lod, k=k: build_stave(k, "base", lod), out_dir)
        _export_all_lods(f"fence_stave_{k}_split", lambda lod, k=k: build_stave(k, "split", lod), out_dir)
        _export_all_lods(f"fence_stave_{k}_mended", lambda lod, k=k: build_stave(k, "mended", lod), out_dir)
    _export_all_lods("fence_post", build_fence_post, out_dir)
    _export_all_lods("fence_hoop", build_fence_hoop, out_dir)

    if render_dir:
        # Assemble a realistic sample fence section (post + 5 staves + 1 mended + 1 split + 2 hoops)
        # for the 12 m / 4 m / 1 m Camp-light inspection sheet!
        pk.reset_scene()
        import bpy
        placements = [
            ("fence_post.glb", (-1.85, 0.0, 0.0)),
            ("fence_stave_a.glb", (-1.40, 0.0, 0.0)),
            ("fence_stave_b_mended.glb", (-0.90, 0.02, 0.0)),
            ("fence_stave_c.glb", (-0.42, -0.01, 0.0)),
            ("fence_stave_d_split.glb", (0.06, 0.01, 0.0)),
            ("fence_stave_e.glb", (0.54, 0.0, 0.0)),
            ("fence_stave_b.glb", (1.02, -0.02, 0.0)),
            ("fence_stave_a_mended.glb", (1.50, 0.01, 0.0)),
            ("fence_post.glb", (1.98, 0.0, 0.0)),
            ("fence_hoop.glb", (0.06, -0.115, 0.67)),
            ("fence_hoop.glb", (0.06, -0.115, 1.87)),
        ]
        for fname, loc in placements:
            before = set(bpy.data.objects)
            bpy.ops.import_scene.gltf(filepath=os.path.join(out_dir, fname))
            for o in set(bpy.data.objects) - before:
                if "-colonly" in o.name:
                    o.hide_render = True
                if o.parent is None:
                    o.location = Vector(loc)
        pk.enable_preview_materials()
        scene = bpy.context.scene
        scene.render.resolution_x, scene.render.resolution_y = (768, 576)
        cam = pk.setup_camp_light(scene, target=(0.0, 0.0, 1.45), size=4.6)
        t = Vector((0.0, 0.0, 1.45))
        os.makedirs(render_dir, exist_ok=True)
        for d in (12.0, 4.0, 1.0):
            elev = max(0.18, 0.35 * (d / 4.0))
            cam.location = Vector((0.0 if d > 2.0 else -0.90, -0.18 - d, max(0.95, 1.35 + elev * 0.2)))
            look_t = t if d > 2.0 else Vector((-0.90, 0.0, 1.24))
            common._look(cam, look_t)
            scene.render.filepath = os.path.join(render_dir, f"fence_{int(d)}m.png")
            bpy.ops.render.render(write_still=True)
        # Quick back-side check (verifies water-dark inside vertex colour).
        cam.location = Vector((0.0, 4.2, 1.55))
        common._look(cam, t)
        scene.render.filepath = os.path.join(render_dir, "fence_back_4m.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
