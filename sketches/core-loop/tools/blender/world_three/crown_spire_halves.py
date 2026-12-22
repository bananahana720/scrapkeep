"""Crown Warden pieces: crown_spire_left.glb & crown_spire_right.glb (8 x 40 x 15 m each).

Rebuilt to match the real eroded sandstone spire column in `tools/blender/park/landmarks.py`
and `src/presentation/highdraft_finishes.gd` (`nb3_w3_cloud_stone_albedo.png`,
`nb3_sandstone_strata_normal.png`, `nb3_w3_cloud_stone_roughness.png`):

  - Outside: rounded, fluted, eroded sandstone column profile cut in half lengthwise, with
    soft horizontal strata ledges, bands that bulge and dip organically, and a sculpted waist.
    Both halves placed closed together match the real column silhouette & rock look.
  - Inside (left: +X face, right: -X face): dense torn dark sandstone displaced unevenly up
    to 0.6 m, laced with branching black-glass fulgurite veins (`strike_glass`, separate
    material the game lights) radiating from one jagged trunk like lightning.
  - Road face (-Z): flat across the middle 7 m (no lip > 5 cm) with flush iron ladder and
    cable clamps (relief <= 2 cm). Outer edges flare into eroded sandstone ledges so the road
    never looks sawn.

Pivot: centre of box (0, 0, 0), x in [-4, 4], y in [-20, 20], z in [-7.5, 7.5].
Budget: <= 14,000 tris, <= 3 draws per half (+ _detail1).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/crown_spire_halves.py
"""
import math
import os
import sys

import bpy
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

# Exact palette from tools/blender/park/landmarks.py STRATA_SPIRE
_COL = {
    "slick_red": (0.663, 0.333, 0.227),   # #a9553a
    "cream":     (0.890, 0.827, 0.678),   # #e3d3ad
    "oxide":     (0.608, 0.318, 0.227),   # #9b513a
    "sandstone": (0.776, 0.635, 0.455),   # #c6a274
    "deep_red":  (0.490, 0.227, 0.165),   # #7d3a2a
    "varnish":   (0.227, 0.180, 0.161),   # #3a2e29
}
STRATA_SPIRE = [
    ("slick_red", 5.4), ("cream", 2.6), ("oxide", 6.2), ("sandstone", 3.6),
    ("deep_red", 4.4), ("cream", 1.9), ("slick_red", 7.0), ("varnish", 1.6),
    ("sandstone", 3.4), ("oxide", 3.9),
]
C_TORN_STONE = (0.28, 0.21, 0.19)
C_TORN_DEEP = (0.14, 0.11, 0.12)
C_LADDER_IRON = (0.36, 0.34, 0.32)
C_STRIKE_HEX = "0e0b16"

PBR_DIR = os.path.join(common.SKETCH, "assets", "textures", "pbr")


def _load_packed(filename, colorspace):
    path = os.path.join(PBR_DIR, filename)
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def _make_spire_stone_material():
    """Create `stone` material backed by the exact Highdraft sandstone PBR maps + vertex colors."""
    existing = bpy.data.materials.get("stone")
    if existing is not None:
        return existing
    mat = bpy.data.materials.new("stone")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Specular IOR Level"].default_value = 0.22

    alb_tex = nt.nodes.new("ShaderNodeTexImage")
    alb_tex.image = _load_packed("nb3_w3_cloud_stone_albedo.png", "sRGB")
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Color"
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.85
    nt.links.new(vc.outputs["Color"], mix.inputs["A"])
    nt.links.new(alb_tex.outputs["Color"], mix.inputs["B"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    rgh_tex = nt.nodes.new("ShaderNodeTexImage")
    rgh_tex.image = _load_packed("nb3_w3_cloud_stone_roughness.png", "Non-Color")
    nt.links.new(rgh_tex.outputs["Color"], bsdf.inputs["Roughness"])

    nrm_tex = nt.nodes.new("ShaderNodeTexImage")
    nrm_tex.image = _load_packed("nb3_sandstone_strata_normal.png", "Non-Color")
    nrm_map = nt.nodes.new("ShaderNodeNormalMap")
    nrm_map.inputs["Strength"].default_value = 1.15
    nt.links.new(nrm_tex.outputs["Color"], nrm_map.inputs["Color"])
    nt.links.new(nrm_map.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def _setup_spire_slots():
    w3.setup_w3_slots()
    common.SLOTS["stone"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    # Glossy black fulgurite glass with subtle lightning sheen so it reads & the game lights it cleanly
    common.SLOTS["strike_glass"] = {"color": C_STRIKE_HEX, "emit": 0.55, "rough": 0.09, "metal": 0.18}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.52, "metal": 0.72}


def _spire_profile_scale(y):
    """Smooth eroded column silhouette: flared base skirt, carved waist, bulging upper beds."""
    t = (y + HH) / H  # 0 bottom .. 1 top
    # Base flare -> waist pinch around t=0.35 -> strong sandstone bulge at t=0.68 -> soft taper at crown
    base_flare = 0.075 * math.exp(-((t / 0.13) ** 2))
    waist_pinch = -0.095 * math.exp(-(((t - 0.34) / 0.18) ** 2))
    upper_bulge = 0.068 * math.exp(-(((t - 0.68) / 0.16) ** 2))
    top_taper = -0.085 * max(0.0, (t - 0.80) / 0.20) ** 1.6
    # Sedimentary strata shelf ripples (soft protruding hard beds & recessed soft beds)
    ledges = (
        0.042 * math.sin(y * 0.42 + 0.4)
        + 0.024 * math.sin(y * 1.18 + 1.1)
        + 0.014 * math.cos(y * 2.15 - 0.3)
    )
    return 0.94 + base_flare + waist_pinch + upper_bulge + top_taper + ledges


def _strata_color(y, ang, seed):
    """Dipping organic sandstone strata from landmarks.py STRATA_SPIRE + subtle desert varnish."""
    total = sum(th for _, th in STRATA_SPIRE)
    # Strata wave gently with azimuth angle (same 1.2 m dip harmonic as landmarks.py)
    d = (y + HH + 1.15 * math.sin(ang + 0.6) + 0.45 * math.cos(ang * 2.0 - 0.4)) % total
    acc = 0.0
    col = _COL["slick_red"]
    for name, th in STRATA_SPIRE:
        acc += th
        if d < acc:
            col = _COL[name]
            break
    # Soft vertical desert varnish weathering streaks
    v_n = hn(seed, int((ang + math.pi) * 6.0), 0)
    if v_n > 0.72:
        col = mix3(col, _COL["varnish"], (v_n - 0.72) * 1.15)
    # Subtle micro tonal break between strata levels
    j = 0.94 + 0.12 * hn(seed + 3, int(y * 0.5), int((ang + math.pi) * 4.0))
    return tuple(max(0.10, min(0.98, c * j)) for c in col)


def _road_uv(gx, gy, gz):
    return (gx * 0.114 + gz * 0.04, gy * 0.026)


def _outer_pos(u_arc, y, inner_sign_x):
    """Map arc parameter u_arc in [0, 1] around the rounded outer perimeter of one spire half.
    u_arc = 0 is the flat -Z road edge; u_arc = 1 is the back +Z split seam.
    Combined with its mirror half, both halves form one round eroded fluted sandstone column!
    """
    # Angle theta from -pi/2 (-Z front road edge) around outer side to +pi/2 (+Z back seam)
    theta = -math.pi * 0.5 + u_arc * math.pi
    prof = _spire_profile_scale(y)
    # Fluting harmonics matching landmarks.py `spire_flute`
    flute = 1.0 - (
        0.045 * (0.5 + 0.5 * math.sin(7.0 * theta + 0.07 * y))
        + 0.028 * (0.5 + 0.5 * math.sin(13.0 * theta + 1.3 + 0.14 * y))
    )
    # Elliptical half-column spanning full box: width 8.0 m (outer edge reaches x = -inner_sign_x * 4.0!), depth 15.0 m
    rad_x = W * 0.96 * prof * flute
    rad_z = HD * prof * flute
    # x_split is the inner cut plane: +4.0 for left half, -4.0 for right half
    x_split = inner_sign_x * HW
    out_dir = -inner_sign_x
    x = x_split + out_dir * math.cos(theta) * rad_x
    # Clamp strictly inside [-HW, +HW] so box dimensions stay 8.0 m per half!
    if out_dir > 0:
        x = min(HW, max(-HW, x))
    else:
        x = max(-HW, min(HW, x))
    z = math.sin(theta) * rad_z
    z = max(-HD, min(HD, z))
    return x, y, z, theta


def _torn_inner_x(y, z, inner_sign_x, seed):
    """Multi-octave jagged fracture displacement on the split face (0 to 0.60 m deep!)."""
    # Taper strictly to 0 along the flat -Z road edge so the road never has a chipped lip!
    road_taper = max(0.0, min(1.0, (z + HD) / 1.4))
    y_taper = max(0.0, min(1.0, (HH - abs(y)) / 1.5))
    # Multi-scale jagged fracture bands
    n1 = hn(seed + 11, int((y + 25.0) * 0.9), int((z + 10.0) * 0.9))
    n2 = math.sin(y * 0.85 + z * 0.62 + seed * 1.4) * 0.5 + 0.5
    n3 = math.cos(y * 2.1 - z * 1.7 + seed * 0.8) * 0.5 + 0.5
    depth = (0.14 + 0.46 * (0.45 * n1 + 0.35 * n2 + 0.20 * n3)) * road_taper * (0.45 + 0.55 * y_taper)
    return inner_sign_x * (HW - depth)


def _build_spire_shell(part, inner_sign_x, seed):
    """Closed manifold eroded half-column with flat -Z road and deeply torn inner split face."""
    uv_layer = part.bm.loops.layers.uv.verify()
    ny = 40          # high vertical resolution for soft sandstone ledges & dipping strata!
    n_arc = 18       # rounded fluted half-column arc
    n_in = 14        # dense torn inner face grid for jagged up-to-0.6 m displacement!
    n_road = 8       # flat road strips across the 8 m width

    ys = [-HH + H * j / float(ny) for j in range(ny + 1)]
    x_split = inner_sign_x * HW
    out_dir = -inner_sign_x

    # Build closed cross-section vertex rings at each height y[j]:
    # Perimeter order: flat -Z road (from x_split out to outer corner) -> rounded outer arc -> torn inner face (+Z back to -Z)
    rings = []
    ring_meta = []  # store (kind, param) per segment for crisp UV + strata coloring
    for j, y in enumerate(ys):
        prof = _spire_profile_scale(y)
        pts = []
        # 1) Flat -Z road edge: middle 7 m strictly flat at z = -HD; outer 0.5 m edge blends into rock ledge!
        for k in range(n_road + 1):
            t = k / float(n_road)
            rx = x_split + out_dir * (t * W * min(1.0, 0.96 + 0.04 * prof))
            # Soft eroded ledge bulge ONLY past 7.0 m road width (t > 0.875)
            edge_flare = max(0.0, (t - 0.86) / 0.14)
            rz = -HD + edge_flare * edge_flare * 0.28 * (0.5 + 0.5 * math.sin(y * 0.65 + seed))
            rx = max(-HW, min(HW, rx))
            pts.append((rx, y, rz, "road", t))
        # 2) Rounded eroded outer half-column arc (skip t=0 already placed)
        for k in range(1, n_arc + 1):
            u_arc = k / float(n_arc)
            # u_arc=0 -> -Z edge; u_arc=1 -> +Z split seam at x_split!
            ox, oy, oz, theta = _outer_pos(u_arc, y, inner_sign_x)
            # Smoothly pull the last arc points right onto the outer corner & +Z split seam
            if k == n_arc:
                ox = x_split
                oz = min(HD, oz)
            # Slight ledge relief on the outer -Z corner so road doesn't look sawn
            pts.append((ox, oy, oz, "outer", theta))
        # 3) Torn jagged inner split face walking from back (+Z) forward to front (-Z)
        z_back = pts[-1][2]
        for k in range(1, n_in):
            t = k / float(n_in)
            iz = z_back * (1.0 - t) + (-HD) * t
            ix = _torn_inner_x(y, iz, inner_sign_x, seed)
            pts.append((ix, y, iz, "inner", t))
        if j == 0:
            ring_meta = [(kind, param) for _, _, _, kind, param in pts]
        rings.append([part.bm.verts.new(Vector(g(px, py, pz))) for px, py, pz, _, _ in pts])

    m = len(rings[0])
    # Side walls (pure quads -> manifold, continuous UV & strata colors)
    for j in range(ny):
        ym = 0.5 * (ys[j] + ys[j + 1])
        r0, r1 = rings[j], rings[j + 1]
        for i in range(m):
            inext = (i + 1) % m
            kind, param = ring_meta[i]
            # Check orientation: keep outward normals pointing out of the half-column
            if inner_sign_x > 0:
                f = part.bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
            else:
                f = part.bm.faces.new((r0[inext], r0[i], r1[i], r1[inext]))
            if kind == "inner":
                n_t = hn(seed + 41, j, i)
                col = mix3(C_TORN_STONE, C_TORN_DEEP, 0.35 + 0.65 * n_t)
                # Subtle scorch darkening right around the center lightning trunk line!
                dist_trunk = abs(param - 0.5)
                if dist_trunk < 0.16:
                    col = mix3(col, (0.09, 0.08, 0.10), (1.0 - dist_trunk / 0.16) * 0.72)
            elif kind == "road":
                # Lighter weathered sandstone dust across flat road while preserving strata stripes!
                col = mix3(_strata_color(ym, 0.0, seed), _COL["cream"], 0.24)
            else:
                col = _strata_color(ym, param, seed)
            for lp in f.loops:
                vx, vy, vz = lp.vert.co.x, lp.vert.co.z, -lp.vert.co.y
                if kind == "inner":
                    lp[uv_layer].uv = (vz * 0.08, vy * 0.03)
                else:
                    lp[uv_layer].uv = _road_uv(vx, vy, vz)
            part.paint([f], "stone", col)

    # Bottom (-Y) & Top (+Y) caps triangulated cleanly to inner centroid vertex (no n-gons!)
    for end_idx, is_top in ((0, False), (ny, True)):
        ring = rings[end_idx]
        cx = sum(v.co.x for v in ring) / m
        cy = sum(v.co.y for v in ring) / m
        cz = sum(v.co.z for v in ring) / m
        cv = part.bm.verts.new(Vector((cx, cy, cz)))
        cap_col = _COL["deep_red"] if not is_top else _COL["sandstone"]
        for i in range(m):
            inext = (i + 1) % m
            if (is_top and inner_sign_x > 0) or ((not is_top) and inner_sign_x < 0):
                f = part.bm.faces.new((cv, ring[i], ring[inext]))
            else:
                f = part.bm.faces.new((cv, ring[inext], ring[i]))
            for lp in f.loops:
                vx, vy, vz = lp.vert.co.x, lp.vert.co.z, -lp.vert.co.y
                lp[uv_layer].uv = (vx * 0.08, vz * 0.08)
            part.paint([f], "stone", cap_col)


def _add_strike_glass_veins(part, inner_sign_x, seed):
    """One thick jagged fulgurite lightning trunk branching across the entire torn inner face."""
    segs = 22
    pts = []
    for s in range(segs + 1):
        t = s / float(segs)
        y = -18.5 + t * 37.0
        z = (hn(seed + 51, s) - 0.5) * 4.8 + math.sin(t * 7.5 + seed) * 1.9
        z = max(-5.0, min(5.4, z))
        # Keep glass vein strictly inside [-HW, +HW] including beam thickness (w_v <= 0.68 -> hw <= 0.34)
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


def _add_flush_road_ladder(part, seed):
    """Iron ladder & cable clamps recessed flush into the middle of the flat -Z road (relief <= 2 cm!)."""
    z_mid = -HD + 0.04
    z_d = 0.12  # protrudes only 0.02 m (2 cm) past z = -7.50 -> well under 5 cm lip limit!
    for sx in (-0.48, 0.48):
        cbox(part, "cast_bronze", (0.12, 38.6, z_d), (sx, 0.0, z_mid), C_LADDER_IRON, ch=0.01)
    for k in range(23):
        ry = -17.6 + k * 1.6
        cbox(part, "cast_bronze", (1.06, 0.10, z_d - 0.01), (0.0, ry, z_mid + 0.005),
             C_LADDER_IRON if k % 2 else w3.C_BRONZE_DK, ch=0.008)
    clamp_x = 1.45 if seed == 1 else -1.45
    cbox(part, "cast_bronze", (0.18, 38.0, z_d - 0.01), (clamp_x, 0.0, z_mid + 0.005), w3.C_BRONZE_DK, ch=0.01)
    for k in range(10):
        cy = -16.2 + k * 3.6
        cbox(part, "cast_bronze", (0.58, 0.28, z_d), (clamp_x, cy, z_mid), w3.C_BRONZE, ch=0.01)


def build_half(name, inner_sign_x, seed):
    _setup_spire_slots()
    _make_spire_stone_material()
    root = common.empty(name)
    body = Part("Spire")
    _build_spire_shell(body, inner_sign_x, seed)
    _add_strike_glass_veins(body, inner_sign_x, seed)
    _add_flush_road_ladder(body, seed)

    obj = w3.finish_pivot(body, (0.0, 0.0, 0.0), parent=root, weather=False)
    stone_mat = bpy.data.materials.get("stone")
    if stone_mat is not None and "stone" in body.slots:
        obj.data.materials[body.slots.index("stone")] = stone_mat
    w3.export_w3(root, name, max_tris=14000, max_draws=3)


def build_detail1(name, inner_sign_x, seed):
    """Close-up cable clamp bolts along the -Z road face."""
    _setup_spire_slots()
    root = common.empty(name + "_detail1")
    det = Part("Detail")
    clamp_x = 1.45 if seed == 1 else -1.45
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
