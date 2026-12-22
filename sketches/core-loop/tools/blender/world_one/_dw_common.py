"""Shared geometry, material, texture-bake, and export helpers for the Dam Warden kit.

Coordinate convention: author in Godot Y-up axes (+X across dam, +Y up, +Z into dam,
-Z facing player), mapped via g(x, y, z) = (x, -z, y) so glTF exports upright in Godot.

Material names match existing W1_PBR_SETS (`sluice_iron`, `teal_paint`, `timber_beam`,
`signal_orange`) plus dedicated enamel/glass slots that the fight lights or flashes:
  - dw_enamel      (baked worn yellow clock enamel with chipped iron rim & rust drips)
  - dw_eye_glass   (thick lit glass lens for the eye drum)
  - dw_count_glass (thick lit signal lens for the count box)
  - dw_lamp_glass  (thick yellow glass chevron for the flush ground lamp)
"""
import math
import os
import sys
import zlib

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbeam, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

# Palette: weathered yellow enamel, dark riveted iron, Spillway teal, worn brass, rubber.
C_IRON = (0.34, 0.35, 0.34)
C_IRON_DK = (0.20, 0.21, 0.22)
C_IRON_BRIGHT = (0.76, 0.75, 0.72)  # worn/rubbed running steel
C_RUST = (0.50, 0.26, 0.16)
C_RUST_DK = (0.34, 0.17, 0.11)
C_TEAL = (0.25, 0.45, 0.44)
C_TEAL_LT = (0.38, 0.56, 0.54)
C_TEAL_DK = (0.17, 0.30, 0.30)
C_YELLOW = (0.86, 0.68, 0.22)
C_YELLOW_LT = (0.94, 0.79, 0.34)
C_YELLOW_DK = (0.58, 0.42, 0.13)
C_BRASS = (0.78, 0.62, 0.28)
C_BRASS_LT = (0.90, 0.74, 0.38)
C_RUBBER = (0.14, 0.14, 0.15)
C_ORANGE = (0.88, 0.34, 0.12)
C_TIMBER_DRY = (0.98, 0.94, 0.88)
C_TIMBER_MID = (0.86, 0.80, 0.72)
C_TIMBER_WET = (0.64, 0.58, 0.50)
C_MINERAL = (0.80, 0.78, 0.71)

TEX_CACHE = os.path.join(common.SKETCH, "..", "..", "artifacts", "local", "scratch", "dw_tex")


def _hash2(ix, iy, seed):
    n = (ix.astype(np.int64) * 374761393 + iy.astype(np.int64) * 668265263 + int(seed) * 2147483647) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    n = n ^ (n >> 16)
    return n.astype(np.float32) / 4294967296.0


def _tile_noise(u, v, px, py, seed):
    x = u * px
    y = v * py
    ix0 = np.floor(x).astype(np.int64)
    iy0 = np.floor(y).astype(np.int64)
    fx = x - ix0
    fy = y - iy0
    sx = fx * fx * (3.0 - 2.0 * fx)
    sy = fy * fy * (3.0 - 2.0 * fy)
    ix0m = np.mod(ix0, px)
    iy0m = np.mod(iy0, py)
    ix1m = np.mod(ix0 + 1, px)
    iy1m = np.mod(iy0 + 1, py)
    c00 = _hash2(ix0m, iy0m, seed)
    c10 = _hash2(ix1m, iy0m, seed)
    c01 = _hash2(ix0m, iy1m, seed)
    c11 = _hash2(ix1m, iy1m, seed)
    return (c00 * (1.0 - sx) + c10 * sx) * (1.0 - sy) + (c01 * (1.0 - sx) + c11 * sx) * sy


def _tile_fbm(u, v, bx, by, octs, seed, gain=0.5):
    val = np.zeros_like(u, dtype=np.float32)
    amp = 1.0
    norm = 0.0
    px, py = bx, by
    for i in range(octs):
        val += _tile_noise(u, v, px, py, seed + i * 37) * amp
        norm += amp
        amp *= gain
        px *= 2
        py *= 2
    return val / max(norm, 1e-6)


def _ss(e0, e1, x):
    t = np.clip((x - e0) / np.maximum(e1 - e0, 1e-6), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _height_to_normal(height, strength):
    h = height.astype(np.float32)
    tl = np.roll(np.roll(h, 1, axis=0), 1, axis=1)
    tc = np.roll(h, 1, axis=0)
    tr = np.roll(np.roll(h, 1, axis=0), -1, axis=1)
    ml = np.roll(h, 1, axis=1)
    mr = np.roll(h, -1, axis=1)
    bl = np.roll(np.roll(h, -1, axis=0), 1, axis=1)
    bc = np.roll(h, -1, axis=0)
    br = np.roll(np.roll(h, -1, axis=0), -1, axis=1)
    dx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
    dy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)
    nx = -dx * strength
    ny = -dy * strength
    nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    return np.clip(np.stack([(nx * inv) * 0.5 + 0.5, (ny * inv) * 0.5 + 0.5, (nz * inv) * 0.5 + 0.5], axis=-1), 0.0, 1.0)


def _save_np_png(path, rgb, colorspace="Non-Color"):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w = rgb.shape[:2]
    if rgb.ndim == 2:
        rgb = np.stack([rgb, rgb, rgb], axis=-1)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0.0, 1.0)
    img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def _load_packed_image(path, colorspace="sRGB"):
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = colorspace
    img.pack()
    return img


def bake_clock_dial_textures(size=1024):
    """Bake the Dam Warden eye-clock enamel dial (albedo, normal, roughness) into scratch and return paths."""
    os.makedirs(TEX_CACHE, exist_ok=True)
    alb_p = os.path.join(TEX_CACHE, "dw_dial_albedo.png")
    nrm_p = os.path.join(TEX_CACHE, "dw_dial_normal.png")
    rgh_p = os.path.join(TEX_CACHE, "dw_dial_roughness.png")

    yy, xx = np.mgrid[0:size, 0:size]
    u = (xx.astype(np.float32) + 0.5) / size
    v = (yy.astype(np.float32) + 0.5) / size
    px = (u - 0.5) * 2.0
    py = (v - 0.5) * 2.0
    r = np.sqrt(px * px + py * py)
    ang = np.arctan2(py, px)  # -pi..pi, +pi/2 is 12 o'clock (row index increases upward in Blender)

    # Organic weathering noise (deterministic)
    n_broad = _tile_fbm(u, v, 6, 6, 4, 1701)
    n_med = _tile_fbm(u, v, 18, 18, 4, 1747)
    n_chip = _tile_fbm(u, v, 24, 24, 4, 1801)
    n_drip = _tile_fbm(u, v, 28, 3, 4, 1861)
    n_craze = _tile_fbm(u, v, 42, 42, 3, 1907)

    # Warm rich yellow enamelled dial face (reads unmistakably against bright noon concrete!)
    c_enamel_lt = np.array([0.96, 0.78, 0.24], dtype=np.float32)
    c_enamel_md = np.array([0.84, 0.58, 0.16], dtype=np.float32)
    c_enamel_rim = np.array([0.56, 0.36, 0.10], dtype=np.float32)
    c_iron = np.array([0.13, 0.14, 0.14], dtype=np.float32)
    c_rust = np.array([0.46, 0.19, 0.09], dtype=np.float32)
    c_teal = np.array([0.16, 0.38, 0.36], dtype=np.float32)
    c_brass = np.array([0.82, 0.64, 0.24], dtype=np.float32)
    c_mineral = np.array([0.78, 0.76, 0.68], dtype=np.float32)

    radial_shade = _ss(0.32, 0.96, r)
    alb = c_enamel_lt * (1.0 - n_broad[..., None] * 0.45) + c_enamel_md * (n_broad[..., None] * 0.45)
    alb = alb * (1.0 - radial_shade[..., None] * 0.48) + c_enamel_rim * (radial_shade[..., None] * 0.48)

    # Concentric dark track rings (minute track & inner brass winding ring)
    ring_outer = (1.0 - _ss(0.012, 0.020, np.abs(r - 0.90)))
    ring_mid = (1.0 - _ss(0.008, 0.014, np.abs(r - 0.74)))
    ring_teal = _ss(0.68, 0.695, r) * (1.0 - _ss(0.735, 0.748, r))
    ring_brass = _ss(0.41, 0.425, r) * (1.0 - _ss(0.475, 0.490, r))
    ring_iris = _ss(0.35, 0.365, r) * (1.0 - _ss(0.415, 0.428, r))

    alb = alb * (1.0 - ring_teal[..., None] * 0.78) + c_teal * (ring_teal[..., None] * 0.78)
    alb = alb * (1.0 - ring_brass[..., None] * 0.92) + c_brass * (ring_brass[..., None] * 0.92)
    alb = alb * (1.0 - ring_iris[..., None] * 0.90) + c_iron * (ring_iris[..., None] * 0.90)
    alb = alb * (1.0 - ring_outer[..., None] * 0.90) + c_iron * (ring_outer[..., None] * 0.90)
    alb = alb * (1.0 - ring_mid[..., None] * 0.80) + c_iron * (ring_mid[..., None] * 0.80)

    # 12 bold hour ticks (cardinals extra heavy + double bar at 12 o'clock) + 60 minute ticks
    ang_pos = np.mod(ang - math.pi * 0.5 + math.tau, math.tau)
    hour_pos = ang_pos / (math.tau / 12.0)
    hour_frac = np.abs(hour_pos - np.round(hour_pos))
    hour_idx = np.round(hour_pos).astype(np.int64) % 12
    is_cardinal = (hour_idx % 3 == 0).astype(np.float32)
    is_twelve = (hour_idx == 0).astype(np.float32)
    bar_half_w = np.where(is_cardinal > 0.5, 0.088, 0.052)
    tick_r_in = np.where(is_cardinal > 0.5, 0.54, 0.62)
    tick_r_out = 0.885
    in_r = _ss(tick_r_in - 0.012, tick_r_in + 0.012, r) * (1.0 - _ss(tick_r_out - 0.012, tick_r_out + 0.012, r))
    # Double bar notch at 12 o'clock so orientation reads instantly from 150 m!
    single_bar = 1.0 - _ss(bar_half_w - 0.012, bar_half_w + 0.012, hour_frac)
    twin_l = 1.0 - _ss(0.025, 0.042, np.abs(hour_frac - 0.068))
    twin_r = 1.0 - _ss(0.025, 0.042, np.abs(hour_frac + 0.068))
    hour_mask = in_r * np.where(is_twelve > 0.5, np.maximum(twin_l, twin_r), single_bar)

    min_pos = ang_pos / (math.tau / 60.0)
    min_frac = np.abs(min_pos - np.round(min_pos))
    min_r = _ss(0.82, 0.835, r) * (1.0 - _ss(0.885, 0.898, r))
    min_mask = min_r * (1.0 - _ss(0.075, 0.125, min_frac))

    # Crisp dark iron hour & minute marks (high contrast from 150 m & 30 m!)
    ink_mask = np.clip(np.maximum(hour_mask, min_mask * 0.82), 0.0, 1.0)
    alb = alb * (1.0 - ink_mask[..., None] * 0.94) + c_iron * (ink_mask[..., None] * 0.94)

    # Dark inner ring shadow right under the protruding central eye lens
    lens_ao = 1.0 - _ss(0.32, 0.44, r)
    alb *= (1.0 - lens_ao[..., None] * 0.42)

    # Chipped enamel down to dark iron at the outer rim & scattered stone-hit chips
    rim_wear = _ss(0.86, 0.985, r + (n_chip - 0.5) * 0.11)
    chip_spots = _ss(0.73, 0.78, n_chip * 0.7 + n_med * 0.3 + _ss(0.70, 0.98, r) * 0.25)
    chip_mask = np.clip(np.maximum(rim_wear, chip_spots * 0.85), 0.0, 1.0)
    primer_ring = np.clip(_ss(0.18, 0.45, chip_mask) - _ss(0.45, 0.82, chip_mask), 0.0, 1.0)
    alb = alb * (1.0 - primer_ring[..., None] * 0.65) + c_rust * (primer_ring[..., None] * 0.65)
    alb = alb * (1.0 - chip_mask[..., None] * 0.92) + c_iron * (chip_mask[..., None] * 0.92)

    # Rust and mineral drip streaks running STRAIGHT DOWN (-Y in v!) from 12 rim bolt positions
    drip_mask = np.zeros_like(r)
    for k in range(12):
        ba = k * math.tau / 12.0 + math.tau / 24.0
        bx = math.cos(ba) * 0.92
        by = math.sin(ba) * 0.92
        below = np.maximum(0.0, by - py)
        horiz = np.abs(px - bx)
        stain = _ss(0.0, 0.04, below) * (1.0 - _ss(0.04, 0.38, below)) * (1.0 - _ss(0.008, 0.036, horiz))
        drip_mask = np.maximum(drip_mask, stain * _ss(0.35, 0.75, n_drip))
    # Pale mineral lime streaks mixed with oxide rust
    min_streak = drip_mask * _ss(0.50, 0.80, n_med)
    alb = alb * (1.0 - drip_mask[..., None] * 0.58) + c_rust * (drip_mask[..., None] * 0.58)
    alb = alb * (1.0 - min_streak[..., None] * 0.38) + c_mineral * (min_streak[..., None] * 0.38)

    # Fine enamel crazing hairlines visible from 3 m!
    craze_line = (1.0 - _ss(0.003, 0.014, np.abs(n_craze - 0.5))) * (1.0 - chip_mask) * 0.22
    alb *= (1.0 - craze_line[..., None])

    # Slightly darker grime near bottom 6 o'clock where spray pools
    pool = _ss(0.10, 0.85, -py) * _ss(0.50, 0.96, r) * 0.26
    alb *= (1.0 - pool[..., None])

    # Height for crisp normal map: raised hour bars, brass winding ring, deep chipped rim, glaze crazing
    height = (
        0.50
        + ink_mask * 0.14
        + ring_brass * 0.18
        + ring_iris * 0.14
        - chip_mask * 0.34
        - craze_line * 0.18
        + (n_broad - 0.5) * 0.06
    )
    normal = _height_to_normal(height, strength=3.4)

    # Roughness: glossy glazed enamel (0.28..0.42), matte chalky rust (0.88), satin brass (0.36), raw iron (0.72)
    rough = (
        0.34
        + n_broad * 0.10
        + ink_mask * 0.26
        - ring_brass * 0.04
        + drip_mask * 0.44
        + chip_mask * 0.38
        + craze_line * 0.30
    )
    rough = np.clip(rough, 0.22, 0.96)

    # Note:Blender glTF exporter reads raw Base Color texture directly; avoid double-darkening via linear->srgb twice
    _save_np_png(alb_p, alb, colorspace="Non-Color")
    _save_np_png(nrm_p, normal, colorspace="Non-Color")
    _save_np_png(rgh_p, rough, colorspace="Non-Color")
    return alb_p, nrm_p, rgh_p


def make_dial_material():
    """Create the `dw_enamel` Principled BSDF material with packed baked clock-dial textures."""
    existing = bpy.data.materials.get("dw_enamel")
    if existing is not None:
        return existing
    alb_p, nrm_p, rgh_p = bake_clock_dial_textures(1024)
    mat = bpy.data.materials.new("dw_enamel")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = 0.06
    bsdf.inputs["Coat Weight"].default_value = 0.35
    bsdf.inputs["Coat Roughness"].default_value = 0.24

    tex_alb = nt.nodes.new("ShaderNodeTexImage")
    tex_alb.image = _load_packed_image(alb_p, "sRGB")
    nt.links.new(tex_alb.outputs["Color"], bsdf.inputs["Base Color"])

    tex_rgh = nt.nodes.new("ShaderNodeTexImage")
    tex_rgh.image = _load_packed_image(rgh_p, "Non-Color")
    nt.links.new(tex_rgh.outputs["Color"], bsdf.inputs["Roughness"])

    tex_nrm = nt.nodes.new("ShaderNodeTexImage")
    tex_nrm.image = _load_packed_image(nrm_p, "Non-Color")
    nrm_node = nt.nodes.new("ShaderNodeNormalMap")
    nrm_node.inputs["Strength"].default_value = 0.9
    nt.links.new(tex_nrm.outputs["Color"], nrm_node.inputs["Color"])
    nt.links.new(nrm_node.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def setup_dw_slots():
    common.reset()
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.68, "metal": 0.56}
    common.SLOTS["teal_paint"] = {"vc": True, "rough": 0.58, "metal": 0.26}
    common.SLOTS["signal_orange"] = {"vc": True, "rough": 0.52, "metal": 0.08}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.86, "metal": 0.0}
    # Separate lit glass & enamel materials (game lights glass and flashes enamel)
    common.SLOTS["dw_enamel"] = {"vc": True, "rough": 0.36, "metal": 0.08}
    common.SLOTS["dw_eye_glass"] = {"color": "fff2b8", "emit": 2.4, "rough": 0.14, "metal": 0.04}
    common.SLOTS["dw_count_glass"] = {"color": "ffd666", "emit": 2.2, "rough": 0.16, "metal": 0.04}
    common.SLOTS["dw_lamp_glass"] = {"color": "f5bf38", "emit": 1.8, "rough": 0.18, "metal": 0.04}


def ring_z(p, slot, r_in, r_out, depth, segs=24, at_g=(0, 0, 0), color=None, arc=(0.0, math.tau), taper=0.0):
    """Closed manifold annulus or arc whose axis is Godot Z (faces -Z / +Z)."""
    return p.ring(slot, r_in, r_out, depth, segs=segs, loc=g(*at_g), rot=(math.pi * 0.5, 0.0, 0.0),
                  color=color, arc=arc, taper=taper)


def cyl_z(p, slot, r1, r2, depth, segs=24, at_g=(0, 0, 0), color=None):
    """Closed manifold cylinder whose axis is Godot Z."""
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at_g), rot=(math.pi * 0.5, 0.0, 0.0), color=color)


def cyl_x(p, slot, r1, r2, depth, segs=16, at_g=(0, 0, 0), color=None):
    """Closed manifold cylinder whose axis is Godot X."""
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at_g), rot=(0.0, math.pi * 0.5, 0.0), color=color)


def domed_lens_z(p, slot, r_max, z_base, z_apex, segs=28, rings=4, sign_z=-1.0, color=None):
    """Closed manifold convex domed Fresnel lens facing sign_z * Z, sealed flat at z_base."""
    bm = p.bm
    ring_verts = []
    # Base ring (back cap sealed inside collar!)
    dome_h = abs(z_apex - z_base)
    for k in range(rings + 1):
        t = k / float(rings)  # 0 at rim, 1 at near-apex
        ang = t * math.pi * 0.46
        rr = r_max * math.cos(ang)
        zz = z_base + sign_z * dome_h * math.sin(ang)
        ring = []
        for i in range(segs):
            a = i * math.tau / segs
            ring.append(bm.verts.new(Vector(g(math.cos(a) * rr, math.sin(a) * rr, zz))))
        ring_verts.append(ring)
    apex_v = bm.verts.new(Vector(g(0.0, 0.0, z_base + sign_z * dome_h)))
    faces = []
    for k in range(rings):
        r0, r1 = ring_verts[k], ring_verts[k + 1]
        for i in range(segs):
            jn = (i + 1) % segs
            faces.append(bm.faces.new((r0[i], r0[jn], r1[jn], r1[i])))
    top_r = ring_verts[-1]
    for i in range(segs):
        jn = (i + 1) % segs
        faces.append(bm.faces.new((top_r[i], top_r[jn], apex_v)))
    # Flat back cap sealing rim cleanly
    faces.append(bm.faces.new(list(reversed(ring_verts[0]))))
    return p.paint(faces, slot, color)


def hex_bolt_g(p, slot, at_g, normal_g, r=0.09, h=0.09, color=C_IRON_DK):
    """Flat-topped 6-sided bolt embedded deeply into its backing plate (zero floating gap)."""
    nx, ny, nz = normal_g
    nb = Vector((nx, -nz, ny)).normalized()
    a = Vector(g(*at_g))
    return p.rod(slot, a - nb * (h * 0.55), a + nb * (h * 0.45), r, segs=6, color=color)


def weather_iron(p, top_fade=0.14, rust_strength=0.22, stain_below_y=None):
    """Per-face vertex color weathering: mineral rust below bolts, soot/grime on undersides, subtle sun lift."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    for f in p.bm.faces:
        slot = p.slots[f.material_index]
        if slot in ("dw_enamel", "dw_eye_glass", "dw_count_glass", "dw_lamp_glass"):
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        n = hn(round(gx * 2.2), round(gy * 2.2), round(gz * 2.2))
        if slot == "sluice_iron":
            if n > 0.72 and rust_strength > 0.0:
                srgb = mix3(srgb, C_RUST, (n - 0.72) * 2.4 * rust_strength)
            elif n < 0.22:
                srgb = mul3(srgb, 0.86)
            if stain_below_y is not None and gy < stain_below_y:
                t = max(0.0, min(1.0, (stain_below_y - gy) / max(0.8, stain_below_y)))
                srgb = mix3(srgb, C_RUST_DK, 0.24 * t)
        elif slot == "timber_beam":
            if ny > 0.45:
                srgb = mix3(srgb, C_TIMBER_DRY, 0.25)
            elif ny < -0.45:
                srgb = mix3(srgb, C_TIMBER_WET, 0.35)
            if n > 0.76:
                srgb = mix3(srgb, C_MINERAL, (n - 0.76) * 0.9)
        if ny > 0.55 and top_fade > 0.0:
            srgb = mix3(srgb, (0.95, 0.93, 0.88), top_fade)
        elif ny < -0.55:
            srgb = mul3(srgb, 0.78)
        srgb = tuple(max(0.10, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def finish_dw(p, pivot_g=(0.0, 0.0, 0.0), parent=None, weather=True, rust_strength=0.22, stain_below_y=None):
    if weather:
        weather_iron(p, rust_strength=rust_strength, stain_below_y=stain_below_y)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    obj = p.to_object(origin=g(*pivot_g), parent=parent)
    # Swap placeholder dw_enamel material with our baked UV-mapped clock-dial material
    dial_mat = bpy.data.materials.get("dw_enamel")
    # Ensure glTF exporter does NOT leave vertex color fighting with the dial's packed albedo texture
    if obj.data.materials and "dw_enamel" in p.slots:
        idx = p.slots.index("dw_enamel")
        if idx < len(obj.data.materials):
            obj.data.materials[idx] = dial_mat
    return obj


def export_dw(root, name, max_tris, max_draws):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    xs, ys, zs = [], [], []
    mats = set()
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for m in o.data.materials:
            if m:
                mats.add(m.name)
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            xs.append(wc.x)
            ys.append(wc.z)
            zs.append(-wc.y)
    sx = max(xs) - min(xs) if xs else 0.0
    sy = max(ys) - min(ys) if ys else 0.0
    sz = max(zs) - min(zs) if zs else 0.0
    print(
        f"DW_BUDGET {name}: {tris} T / {verts} V / {draws} D / "
        f"size=({sx:.2f}, {sy:.2f}, {sz:.2f}) x=[{min(xs):.2f},{max(xs):.2f}] "
        f"y=[{min(ys):.2f},{max(ys):.2f}] z=[{min(zs):.2f},{max(zs):.2f}] "
        f"mats={sorted(mats)} (cap {max_tris} T / {max_draws} D)"
    )
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded tri budget: {tris}>{max_tris}")
    if draws > max_draws:
        print(f"WARN_BUDGET {name}: draws={draws} > target={max_draws}")
    dst = os.path.join(common.MODELS, "world_one", name + ".glb")
    common.export(root, dst)
    return dst
