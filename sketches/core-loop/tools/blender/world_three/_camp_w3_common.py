"""Shared helpers for World 3 (Highdraft) enemy camp machines and canvas/rope kit (Blender).

Coordinate convention: author in Godot Y-up axes (+X right, +Y up, +Z front/outward),
mapped via g(x, y, z) = (x, -z, y) so glTF exports upright in Godot with ground at y = 0.

Material slots (mapped in camp_surfaces.gd & highdraft_finishes.gd):
  - canvas      -> nb3_w3_sailcloth_canopy (bleached sailcloth + woven madder stripe)
  - ash_spar    -> w3_ash_spar    (pale silvery ash, upright grain along V)
  - ash_beam    -> w3_ash_beam    (pale silvery ash, level grain along U)
  - ash_planks  -> w3_ash_planks  (weathered pale deck planks along U, tarred seams, pegs)
  - tarred_rope -> w3_tarred_rope (single thick 3-strand laid rope along V, length-aligned UVs)
  - net         -> nb3_w3_braided_net (woven net/basket mesh ONLY)
  - cast_bronze -> w3_cast_bronze (plain cast hammered bronze, subtle verdigris in lows)
  - lamp        -> warm deep amber emissive beacon
  - lightning   -> white core with violet Fresnel rim on hd_needle live state

Recipes may keep passing generic "deck", "rope", "bronze"; finish_pivot()/finish_part_com()
automatically remap bronze -> cast_bronze, rope -> tarred_rope, and classify each connected
wood island into ash_spar (upright), ash_beam (level spar/lever/comb), or ash_planks (wide slab).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
W1_DIR = os.path.join(BLENDER_DIR, "world_one")
for _d in (BLENDER_DIR, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

from _ph_common import Part, cbox, gbox, gcyl, gbeam, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

# World 3 Highdraft palette
C_CANVAS = (0.90, 0.87, 0.79)      # bleached sailcloth
C_CANVAS_DK = (0.74, 0.70, 0.61)   # weathered folded hem / seam shadow
C_STRIPE = (0.72, 0.30, 0.22)      # single woven madder-rust stripe on sails/canopies
C_STRIPE_DK = (0.50, 0.22, 0.16)
C_BLUE_STRIPE = (0.24, 0.40, 0.56) # occasional weaver's thread accent

# Pale silvery ash tint multipliers (textures carry the main grain & plank character)
C_DECK = (0.94, 0.92, 0.88)        # pale ash timber / planks / spars
C_DECK_LT = (1.00, 0.98, 0.94)     # sun-bleached spar faces
C_DECK_DK = (0.76, 0.73, 0.68)     # shaded underside / weathered sill

C_ROPE = (0.92, 0.88, 0.82)        # subtle warm variation over dark tarred_rope texture
C_ROPE_LT = (1.00, 0.95, 0.88)     # dry outer hemp variation
C_ROPE_DK = (0.70, 0.66, 0.62)     # heavy tarred stay variation

C_BRONZE = (0.96, 0.90, 0.80)      # warm bronze over w3_cast_bronze texture
C_BRONZE_LT = (1.00, 0.96, 0.88)   # worn bright rubbing edge / blade edge
C_BRONZE_DK = (0.74, 0.68, 0.60)   # aged darker cast bronze
C_VERDIGRIS = (0.48, 0.66, 0.58)   # subtle salt patina

C_STONE = (0.82, 0.78, 0.71)       # pale cloud stone ballast inside baskets
C_SOOT = (0.14, 0.13, 0.12)        # charred soot at dead lightning needle tip
C_LAMP_HEX = "d98816"              # deep warm amber beacon
C_LIGHTNING_HEX = "eef0ff"         # crisp white-violet lightning needle core

# Weathered rigging palette for rebuilt Highdraft kit (no blue, no red, no candy stripes).
# Lifted so sun-bleached spruce sits at ~0.35-0.45, tarred rope >= 0.10, wrought iron >= 0.12 in shade.
C_HD_WOOD = (0.90, 0.85, 0.76)       # weathered grey-brown spruce/ash
C_HD_WOOD_LT = (0.98, 0.94, 0.86)    # dry sun-bleached / replaced board
C_HD_WOOD_DK = (0.80, 0.74, 0.66)    # damp lower timber / shaded underside
C_HD_WOOD_NEW = (1.00, 0.96, 0.86)   # single newer replacement plank
C_HD_CANVAS = (0.94, 0.89, 0.79)     # unbleached off-white / ochre sailcloth
C_HD_CANVAS_OCHRE = (0.88, 0.76, 0.58)  # aged ochre patch / reinforcement panel
C_HD_CANVAS_DK = (0.72, 0.66, 0.57)  # rain-darkened fold / seam / valance bottom
C_HD_CANVAS_WET = (0.62, 0.59, 0.54) # grey rain-streaked lower cloth
C_HD_ORANGE_SIG = (0.86, 0.50, 0.22) # rare signal tab only
C_HD_ROPE = (1.00, 0.98, 0.92)       # over lifted tarred_rope texture (keeps strands readable)
C_HD_ROPE_DK = (0.96, 0.91, 0.83)    # heavy tarred standing rigging
C_HD_ROPE_LT = (1.00, 0.99, 0.94)    # chafed / dry running rigging & lanyards
C_HD_IRON = (0.92, 0.87, 0.80)       # weathered wrought-iron strap / shoe / chainplate
C_HD_IRON_DK = (0.80, 0.76, 0.70)    # oily / soot-stained iron hardware (never < 0.12)
C_HD_IRON_HI = (1.00, 0.96, 0.90)    # rubbed bolt head / pin / brake rim
C_HD_RUST = (0.80, 0.46, 0.28)       # wet rust streak below iron bolts
C_HD_LEATHER = (0.72, 0.54, 0.36)    # chafing leather / sling pocket / sheave liner
C_HD_COPPER_GRN = (0.60, 0.78, 0.68) # verdigris-aged copper sheathing (hd_needle)
C_HD_COPPER_SCAR = (1.00, 0.80, 0.50)# bright fresh lightning-scarred copper
C_HD_GLASS_BRN = (0.62, 0.46, 0.32)  # ribbed brown glass insulator
C_HD_GREASE = (0.58, 0.55, 0.51)     # dark grease at bearings / axles (readable in shade)
C_HD_STONE_WT = (0.74, 0.71, 0.67)   # loom counterweight stone

WOOD_SLOTS = ("deck", "ash_spar", "ash_beam", "ash_planks")
LEGACY_ALIAS = {
    "bronze": "cast_bronze",
    "rope": "tarred_rope",
}


def setup_w3_slots():
    common.reset()
    common.SLOTS["canvas"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["deck"] = {"vc": True, "rough": 0.82, "metal": 0.02}
    common.SLOTS["ash_spar"] = {"vc": True, "rough": 0.84, "metal": 0.02}
    common.SLOTS["ash_beam"] = {"vc": True, "rough": 0.84, "metal": 0.02}
    common.SLOTS["ash_planks"] = {"vc": True, "rough": 0.80, "metal": 0.02}
    common.SLOTS["rope"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["net"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["bronze"] = {"vc": True, "rough": 0.58, "metal": 0.28}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.58, "metal": 0.28}
    common.SLOTS["worn_iron"] = {"vc": True, "rough": 0.56, "metal": 0.58}
    common.SLOTS["riveted_plate"] = {"vc": True, "rough": 0.54, "metal": 0.52}
    common.SLOTS["weathered_wood"] = {"vc": True, "rough": 0.84, "metal": 0.02}
    common.SLOTS["lamp"] = {"color": C_LAMP_HEX, "emit": 0.90, "rough": 0.22}
    common.SLOTS["lightning"] = {"color": C_LIGHTNING_HEX, "emit": 1.65, "rough": 0.14}
    common.SLOTS["glass"] = {"color": "c9dde8", "rough": 0.12, "metal": 0.05, "alpha": 0.48}
    common.SLOTS["dye"] = {"color": "e6e2da", "rough": 0.18, "metal": 0.04}
    common.SLOTS["scorch"] = {"vc": True, "rough": 0.96, "metal": 0.0}


def g(x, y, z):
    """Godot (X right, Y up, Z front) -> Blender (X right, Y back, Z up)."""
    return (x, -z, y)


def vec_g(v):
    """Blender vector -> Godot tuple."""
    return (v.x, v.z, -v.y)


def empty_g(name, at_g, parent=None):
    return common.empty(name, loc=g(*at_g), parent=parent)


def ring_g(p, slot, r_in, r_out, depth, segs=16, at=(0, 0, 0), rot=(0, 0, 0), color=None, arc=(0.0, 2 * math.pi)):
    return p.ring(slot, r_in, r_out, depth, segs=segs, loc=g(*at), rot=rot, color=color, arc=arc)


def rod_g(p, slot, a_g, b_g, r, segs=8, color=None, r2=None):
    return p.rod(slot, g(*a_g), g(*b_g), r, segs=segs, color=color, r2=r2)


def hex_bolt(p, slot, at_g, normal_g, r=0.045, h=0.032, color=C_BRONZE_DK):
    """Low flat-topped 6-sided cast bronze bolt head."""
    nx, ny, nz = normal_g
    nb = Vector((nx, -nz, ny)).normalized()
    a = Vector(g(*at_g))
    return p.rod(slot, a - nb * h * 0.20, a + nb * h * 0.72, r, segs=6, color=color)


def rope_sag(p, slot, a_g, b_g, sag=0.25, r=0.055, segs=6, steps=8, color=C_ROPE):
    """Closed manifold catenary rope running between two Godot points with length-aligned UVs."""
    ax, ay, az = a_g
    bx, by, bz = b_g
    pts = []
    for i in range(steps + 1):
        t = i / float(steps)
        drop = 4.0 * sag * t * (1.0 - t)
        pts.append(Vector(g(ax + (bx - ax) * t, ay + (by - ay) * t - drop, az + (bz - az) * t)))
    return _tube_b(p, slot, pts, r=r, segs=segs, color=color)


def rope_poly(p, slot, pts_g, r=0.055, segs=6, color=C_ROPE):
    return _tube_b(p, slot, [Vector(g(*pt)) for pt in pts_g], r=r, segs=segs, color=color)


def _tube_b(p, slot, pts, r=0.055, segs=6, color=C_ROPE):
    """Closed manifold tube with seamless UVs (u around circumference, v along rope length)."""
    uv_layer = p.bm.loops.layers.uv.verify()
    rings = []
    arc_len = [0.0]
    for i in range(1, len(pts)):
        arc_len.append(arc_len[-1] + (pts[i] - pts[i - 1]).length)
    v_pitch = max(r * 6.5, 0.36)
    prev_side = None
    for i, pt in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            t0 = (pts[i] - pts[i - 1])
            t1 = (pts[i + 1] - pts[i])
            tan = (t0.normalized() + t1.normalized()) if (t0.length > 1e-6 and t1.length > 1e-6) else (pts[i + 1] - pts[i - 1])
            tan = tan.normalized() if tan.length > 1e-6 else (pts[i + 1] - pts[i - 1]).normalized()
        if prev_side is None:
            up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
            side = tan.cross(up).normalized()
        else:
            side = prev_side - tan * prev_side.dot(tan)
            if side.length < 1e-5:
                up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
                side = tan.cross(up).normalized()
            else:
                side.normalize()
        prev_side = side
        ortho = tan.cross(side).normalized()
        rings.append([p.bm.verts.new(pt + (side * math.cos(k * math.tau / segs) + ortho * math.sin(k * math.tau / segs)) * r) for k in range(segs)])
    cap0 = p.bm.faces.new(list(reversed(rings[0])))
    cap1 = p.bm.faces.new(rings[-1])
    for loop in cap0.loops:
        loop[uv_layer].uv = (0.5, 0.5)
    for loop in cap1.loops:
        loop[uv_layer].uv = (0.5, 0.5)
    faces = [cap0, cap1]
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        va = arc_len[i] / v_pitch
        vb = arc_len[i + 1] / v_pitch
        for k in range(segs):
            kn = (k + 1) % segs
            u0 = k / float(segs)
            u1 = (k + 1) / float(segs)
            f = p.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.loops[0][uv_layer].uv = (u0, va)
            f.loops[1][uv_layer].uv = (u1, va)
            f.loops[2][uv_layer].uv = (u1, vb)
            f.loops[3][uv_layer].uv = (u0, vb)
            faces.append(f)
    return p.paint(faces, slot, color)


def rope_coil(p, slot, at_g, r_major=0.45, r_tube=0.075, turns=4, axis="y", color=C_ROPE):
    """Stacked closed-manifold rope wraps wound on a drum or coiled on a deck."""
    cx, cy, cz = at_g
    pts_b = []
    total_steps = max(12, turns * 10)
    span = turns * r_tube * 1.95
    for i in range(total_steps + 1):
        t = i / float(total_steps)
        ang = t * turns * math.tau
        off = (t - 0.5) * span
        if axis == "x":
            pt = (cx + off, cy + math.cos(ang) * r_major, cz + math.sin(ang) * r_major)
        elif axis == "z":
            pt = (cx + math.cos(ang) * r_major, cy + math.sin(ang) * r_major, cz + off)
        else:
            pt = (cx + math.cos(ang) * r_major, cy + off, cz + math.sin(ang) * r_major)
        pts_b.append(Vector(g(*pt)))
    return _tube_b(p, slot, pts_b, r=r_tube, segs=6, color=color)


def rope_cyl_uv(p, slot, radius, length, segs, at_g, rot=(0, 0, 0), color=C_ROPE):
    """Closed manifold cylinder wrapped in tarred rope with circumference/length UVs (for drum cores)."""
    uv_layer = p.bm.loops.layers.uv.verify()
    m = common.mtx(g(*at_g), rot)
    hr = length * 0.5
    r_bot = [p.bm.verts.new(m @ Vector((math.cos(k * math.tau / segs) * radius, math.sin(k * math.tau / segs) * radius, -hr))) for k in range(segs)]
    r_top = [p.bm.verts.new(m @ Vector((math.cos(k * math.tau / segs) * radius, math.sin(k * math.tau / segs) * radius, hr))) for k in range(segs)]
    cap0 = p.bm.faces.new(list(reversed(r_bot)))
    cap1 = p.bm.faces.new(r_top)
    for lp in cap0.loops:
        lp[uv_layer].uv = (0.5, 0.5)
    for lp in cap1.loops:
        lp[uv_layer].uv = (0.5, 0.5)
    faces = [cap0, cap1]
    v_turns = max(1.0, round(length / max(radius * 0.9, 0.35)))
    for k in range(segs):
        kn = (k + 1) % segs
        u0 = k / float(segs)
        u1 = (k + 1) / float(segs)
        f = p.bm.faces.new((r_bot[k], r_bot[kn], r_top[kn], r_top[k]))
        f.loops[0][uv_layer].uv = (u0, 0.0)
        f.loops[1][uv_layer].uv = (u1, 0.0)
        f.loops[2][uv_layer].uv = (u1, v_turns)
        f.loops[3][uv_layer].uv = (u0, v_turns)
        faces.append(f)
    return p.paint(faces, slot, color)


def shackle(p, at_g, rot=(0, 0, 0), s=1.0, slot="cast_bronze", color=C_BRONZE):
    """Forged cast bronze U-shackle with cross pin."""
    cx, cy, cz = at_g
    ring_g(p, slot, 0.085 * s, 0.14 * s, 0.075 * s, segs=10, at=(cx, cy, cz), rot=rot,
           color=color, arc=(0.0, math.pi * 1.35))
    cbox(p, slot, (0.30 * s, 0.065 * s, 0.095 * s), (cx, cy - 0.07 * s, cz), C_BRONZE_DK, ch=0.008 * s, rot=rot)


def grommet(p, at_g, rot=(math.pi / 2, 0, 0), r_out=0.14, thick=0.065, slot="cast_bronze", color=C_BRONZE):
    """Thick cast bronze lacing eye ring embedded cleanly in a canvas hem."""
    return ring_g(p, slot, r_out * 0.54, r_out, thick, segs=10, at=at_g, rot=rot, color=color)


def canvas_sheet(p, slot, p00, p10, p11, p01, thick=0.09, sag=0.18, nx=6, nz=4,
                 stripe_v=None, stripe_col=C_STRIPE, color=C_CANVAS, sag_dir=(0, -1, 0)):
    """Closed manifold sagging sailcloth panel with real visible thickness & one woven colour stripe."""
    v00, v10, v11, v01 = [Vector(g(*pt)) for pt in (p00, p10, p11, p01)]
    sd = Vector((sag_dir[0], -sag_dir[2], sag_dir[1])).normalized()
    n_base = (v10 - v00).cross(v01 - v00)
    if n_base.length < 1e-6:
        return []
    n_base.normalize()
    ht = thick * 0.5
    top_g = []
    bot_g = []
    for j in range(nz + 1):
        tv = j / float(nz)
        row_t, row_b = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            pt = (v00.lerp(v10, tu)).lerp(v01.lerp(v11, tu), tv)
            bell = math.sin(tu * math.pi) * math.sin(tv * math.pi)
            pt = pt + sd * (sag * bell)
            row_t.append(p.bm.verts.new(pt + n_base * ht))
            row_b.append(p.bm.verts.new(pt - n_base * ht))
        top_g.append(row_t)
        bot_g.append(row_b)
    faces = []
    for j in range(nz):
        is_stripe = stripe_v is not None and j == stripe_v
        col = stripe_col if is_stripe else (C_CANVAS_DK if (j == 0 or j == nz - 1) and color == C_CANVAS else color)
        for i in range(nx):
            ft = p.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = p.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            p.paint([ft, fb], slot, col)
            faces.extend([ft, fb])
    for i in range(nx):
        f0 = p.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i]))
        f1 = p.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i]))
        p.paint([f0, f1], slot, C_CANVAS_DK)
        faces.extend([f0, f1])
    for j in range(nz):
        fl = p.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0]))
        fr = p.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx]))
        p.paint([fl, fr], slot, C_CANVAS_DK)
        faces.extend([fl, fr])
    return faces


def spoked_wheel(p, slot, center_g, axis="x", r_out=1.2, rim_w=0.22, rim_d=0.18, spokes=6, hub_r=0.24,
                 color=C_DECK, rim_col=C_BRONZE, rim_slot=None):
    """Pulley/hoist/capstan wheel with solid hub, thick grooved rim, and spokes."""
    cx, cy, cz = center_g
    if axis == "x":
        rot = (0, math.pi / 2, 0)
    elif axis == "z":
        rot = (math.pi / 2, 0, 0)
    else:
        rot = (0, 0, 0)
    r_slot = rim_slot or slot
    ring_g(p, r_slot, r_out - rim_w, r_out, rim_d, segs=18, at=center_g, rot=rot, color=rim_col)
    gcyl(p, r_slot, hub_r, hub_r, rim_d * 1.45, segs=12, at=center_g, rot=rot, color=C_BRONZE_DK)
    spoke_slot = "deck" if slot in WOOD_SLOTS else slot
    for k in range(spokes):
        a = k * math.tau / spokes
        if axis == "x":
            p0 = (cx, cy + math.cos(a) * (hub_r * 0.7), cz + math.sin(a) * (hub_r * 0.7))
            p1 = (cx, cy + math.cos(a) * (r_out - rim_w * 0.6), cz + math.sin(a) * (r_out - rim_w * 0.6))
        elif axis == "z":
            p0 = (cx + math.cos(a) * (hub_r * 0.7), cy + math.sin(a) * (hub_r * 0.7), cz)
            p1 = (cx + math.cos(a) * (r_out - rim_w * 0.6), cy + math.sin(a) * (r_out - rim_w * 0.6), cz)
        else:
            p0 = (cx + math.cos(a) * (hub_r * 0.7), cy, cz + math.sin(a) * (hub_r * 0.7))
            p1 = (cx + math.cos(a) * (r_out - rim_w * 0.6), cy, cz + math.sin(a) * (r_out - rim_w * 0.6))
        gbeam(p, spoke_slot, p0, p1, rim_w * 0.52, color)


def stone_basket(p, at_g, r_top=0.88, r_bot=0.66, h=1.05, seed=1, slot="ash_spar", hoop_slot="cast_bronze", stone_col=C_STONE):
    """Slatted ash-wood ballast basket bound with cast bronze hoops and filled with pale stone blocks."""
    cx, cy, cz = at_g
    gcyl(p, "ash_planks", r_bot, r_bot * 1.02, 0.14, segs=10, at=(cx, cy + 0.07, cz), color=C_DECK_DK)
    for k in range(10):
        a = k * math.tau / 10
        p0 = (cx + math.cos(a) * (r_bot - 0.04), cy + 0.10, cz + math.sin(a) * (r_bot - 0.04))
        p1 = (cx + math.cos(a) * (r_top - 0.04), cy + h - 0.06, cz + math.sin(a) * (r_top - 0.04))
        gbeam(p, slot, p0, p1, 0.12, C_DECK if k % 2 else C_DECK_LT)
    for frac in (0.18, 0.55, 0.90):
        rr = r_bot + (r_top - r_bot) * frac
        ring_g(p, hoop_slot, rr - 0.05, rr + 0.045, 0.09, segs=12, at=(cx, cy + h * frac, cz), color=C_BRONZE)
    bm_tmp = bmesh.new()
    bmesh.ops.create_icosphere(bm_tmp, subdivisions=1, radius=1.0)
    for v in bm_tmp.verts:
        j = 0.80 + 0.36 * hn(seed, round(v.co.x * 90), round(v.co.y * 90), round(v.co.z * 90))
        v.co = Vector((v.co.x * r_top * 0.78 * j, v.co.z * r_top * 0.78 * j, v.co.y * h * 0.42 * j))
    m = Matrix.Translation(Vector(g(cx, cy + h * 0.44, cz)))
    vmap = {v: p.bm.verts.new(m @ v.co) for v in bm_tmp.verts}
    faces = [p.bm.faces.new([vmap[v] for v in f.verts]) for f in bm_tmp.faces]
    bm_tmp.free()
    p.paint(faces, "canvas", stone_col)


def add_caged_lamp_w3(base, lamp_part, at_g, r=0.22, depth=0.16, facing_z=True, cage_slot="cast_bronze", lamp_slot="lamp"):
    """Thick crowned amber lamp (or white-violet lightning bulb) inside a forged cast bronze bezel & guard bars."""
    cx, cy, cz = at_g
    if facing_z:
        ring_g(base, cage_slot, r * 0.88, r * 1.22, depth + 0.08, segs=12, at=(cx, cy, cz + 0.02),
               rot=(math.pi / 2, 0, 0), color=C_BRONZE_DK)
        zf = cz + depth * 0.5 + 0.055
        gbeam(base, cage_slot, (cx - r, cy, zf), (cx + r, cy, zf), 0.036, C_BRONZE)
        gbeam(base, cage_slot, (cx, cy - r, zf + 0.015), (cx, cy + r, zf + 0.015), 0.036, C_BRONZE)
        lamp_part.cyl(lamp_slot, r, r * 0.94, depth * 0.65, segs=12, loc=g(cx, cy, cz), rot=(math.pi / 2, 0, 0))
        lamp_part.cyl(lamp_slot, r * 0.80, r * 0.48, depth * 0.46, segs=10, loc=g(cx, cy, cz + depth * 0.30), rot=(math.pi / 2, 0, 0))
    else:
        ring_g(base, cage_slot, r * 0.88, r * 1.20, 0.09, segs=12, at=(cx, cy - depth * 0.45, cz), color=C_BRONZE_DK)
        ring_g(base, cage_slot, r * 0.88, r * 1.16, 0.09, segs=12, at=(cx, cy + depth * 0.45, cz), color=C_BRONZE_DK)
        for k in range(4):
            a = k * math.pi * 0.5 + math.pi * 0.25
            ox, oz = math.cos(a) * r * 1.04, math.sin(a) * r * 1.04
            gbeam(base, cage_slot, (cx + ox, cy - depth * 0.45, cz + oz), (cx + ox, cy + depth * 0.45, cz + oz), 0.034, C_BRONZE)
        lamp_part.cyl(lamp_slot, r, r * 0.94, depth * 0.65, segs=12, loc=g(cx, cy, cz))
        lamp_part.cyl(lamp_slot, r * 0.80, r * 0.48, depth * 0.46, segs=10, loc=g(cx, cy + depth * 0.32, cz))


def auto_assign_w3_slots(p):
    """Map legacy slots (bronze->cast_bronze, rope->tarred_rope) and orient wood by longest axis."""
    if not p.bm.faces:
        return
    p.bm.faces.ensure_lookup_table()
    p.bm.faces.index_update()
    # Ensure every target slot exists in p.slots before assigning material_index
    idx_of = {name: i for i, name in enumerate(p.slots)}
    for needed in ("ash_spar", "ash_beam", "ash_planks", "tarred_rope", "cast_bronze"):
        if needed not in idx_of:
            idx_of[needed] = len(p.slots)
            p.slots.append(needed)

    # First remap unambiguous legacy aliases
    for f in p.bm.faces:
        cur = p.slots[f.material_index]
        if cur in LEGACY_ALIAS:
            f.material_index = idx_of[LEGACY_ALIAS[cur]]

    # Flood-fill connected components of wood slots and keep grain orientation matching L36:
    # upright elongated pieces -> ash_spar (vertical grain); horizontal elongated -> ash_beam (horizontal grain).
    fix_slots = {idx_of[s] for s in ("deck", "ash_spar", "ash_beam") if s in idx_of}
    if not fix_slots:
        return
    deck_idx = idx_of.get("deck")
    spar_idx = idx_of["ash_spar"]
    beam_idx = idx_of["ash_beam"]
    visited = set()
    for start in p.bm.faces:
        if start.index in visited or start.material_index not in fix_slots:
            continue
        seed_mat = start.material_index
        comp = []
        stack = [start]
        visited.add(start.index)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf.index not in visited and nf.material_index == seed_mat:
                        visited.add(nf.index)
                        stack.append(nf)
        # Measure component bounds in Godot axes (x_g=x_b, y_g=z_b, z_g=-y_b)
        xs = [v.co.x for f in comp for v in f.verts]
        ys = [v.co.z for f in comp for v in f.verts]
        zs = [-v.co.y for f in comp for v in f.verts]
        sx = max(xs) - min(xs)
        sy = max(ys) - min(ys)
        sz = max(zs) - min(zs)
        h_max = max(sx, sz)
        h_min = min(sx, sz)
        if seed_mat == deck_idx:
            if sy > h_max * 1.15:
                target = "ash_spar"
            elif sy <= 0.56 and h_min >= 0.85:
                target = "ash_planks"
            elif h_max >= sy * 1.55 or h_max / max(h_min, 1e-4) >= 1.8:
                target = "ash_beam"
            elif sy >= h_max:
                target = "ash_spar"
            else:
                target = "ash_planks" if (h_min >= 0.80 and sy <= 0.75) else "ash_beam"
            t_idx = idx_of[target]
            for f in comp:
                f.material_index = t_idx
        else:
            dims = sorted([sx, sy, sz], reverse=True)
            if dims[0] >= 2.2 * max(dims[1], 1e-4):
                upright = sy >= sx and sy >= sz
                want = spar_idx if upright else beam_idx
                if want != seed_mat:
                    for f in comp:
                        f.material_index = want


def paint_w3_weather(p):
    """Subtle Highdraft wind-and-salt weathering; keeps dark faces lifted and preserves per-loop gradients."""
    p.bm.faces.ensure_lookup_table()
    col_layer = p.col
    for f in p.bm.faces:
        slot = p.slots[f.material_index]
        if slot in ("lamp", "lightning", "glass", "dye", "scorch"):
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        n = hn(round(gx * 2.2), round(gy * 2.2), round(gz * 2.2))
        for loop in f.loops:
            lin = loop[col_layer]
            srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
            if slot == "canvas":
                srgb = mix3(srgb, C_CANVAS_DK, 0.12 * n)
                if loop.vert.co.z < 0.5:
                    srgb = mix3(srgb, C_DECK_DK, 0.16 * (1.0 - max(0.0, loop.vert.co.z) / 0.5))
            elif slot in WOOD_SLOTS:
                srgb = mul3(srgb, 0.92 + 0.14 * n)
            elif slot in ("rope", "tarred_rope", "net"):
                srgb = mul3(srgb, 0.90 + 0.18 * n)
            elif slot in ("bronze", "cast_bronze"):
                if n > 0.80:
                    srgb = mix3(srgb, C_VERDIGRIS, (n - 0.80) * 0.85)
            elif slot in ("worn_iron", "riveted_plate"):
                srgb = mul3(srgb, 0.92 + 0.14 * n)
                if n > 0.78:
                    srgb = mix3(srgb, C_HD_RUST, (n - 0.78) * 1.1)
            elif slot == "weathered_wood":
                srgb = mul3(srgb, 0.90 + 0.14 * n)
            if ny > 0.55 and slot not in ("tarred_rope", "rope"):
                srgb = mix3(srgb, (0.98, 0.96, 0.92), 0.12)
            floor_v = 0.44 if slot in ("bronze", "cast_bronze", "worn_iron", "riveted_plate", "tarred_rope", "rope") else 0.38
            srgb = tuple(max(floor_v, min(1.0, c)) for c in srgb)
            loop[col_layer] = common.rgba(srgb)


def center_of_mass_g(p):
    if not p.bm.verts:
        return (0.0, 0.0, 0.0)
    acc = Vector((0.0, 0.0, 0.0))
    for v in p.bm.verts:
        acc += v.co
    return vec_g(acc / float(len(p.bm.verts)))


def _prune_unused_slots(p):
    used = {f.material_index for f in p.bm.faces}
    if len(used) == len(p.slots):
        return
    keep = [i for i in range(len(p.slots)) if i in used]
    remap = {old: new for new, old in enumerate(keep)}
    p.slots = [p.slots[i] for i in keep]
    for f in p.bm.faces:
        f.material_index = remap[f.material_index]


def finish_part_com(p, parent=None, weather=True):
    auto_assign_w3_slots(p)
    _prune_unused_slots(p)
    if weather:
        paint_w3_weather(p)
    com = center_of_mass_g(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*com), parent=parent)


def finish_pivot(p, pivot_g, parent=None, weather=True):
    auto_assign_w3_slots(p)
    _prune_unused_slots(p)
    if weather:
        paint_w3_weather(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*pivot_g), parent=parent)


def export_w3(root, name, is_remains=False, max_tris=None, max_draws=None, out_name=None):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    xs, ys, zs = [], [], []
    mats_used = set()
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for m in o.data.materials:
            if m:
                mats_used.add(m.name)
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            gx, gy, gz = wc.x, wc.z, -wc.y
            xs.append(gx)
            ys.append(gy)
            zs.append(gz)
    sx = max(xs) - min(xs) if xs else 0.0
    sy = max(ys) - min(ys) if ys else 0.0
    sz = max(zs) - min(zs) if zs else 0.0
    lo_y = min(ys) if ys else 0.0
    hi_y = max(ys) if zs else 0.0
    cap_t = max_tris if max_tris is not None else (2500 if is_remains else 16000)
    cap_d = max_draws if max_draws is not None else (8 if is_remains else 28)
    fname = out_name or name
    print(f"W3_BUDGET {fname}: {tris} T / {verts} V / {draws} D / size=({sx:.2f}, {sy:.2f}, {sz:.2f}) y=[{lo_y:.2f}, {hi_y:.2f}] mats={sorted(mats_used)} (cap {cap_t} T / {cap_d} D)")
    if tris > cap_t or draws > cap_d:
        raise SystemExit(f"{fname} exceeded budget: {tris}>{cap_t} or {draws}>{cap_d}")
    dst = os.path.join(common.MODELS, "world_three", fname + ".glb")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    common.export(root, dst)
    return dst


def make_lod1_copy(root, name, ratio=0.45, max_tris=None, max_draws=None, suffix="_lod1"):
    """Duplicate exported hierarchy and collapse meshes for _lod1 / _lod2 distance export."""
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name.startswith("Lamp"):
            continue
        mod = o.modifiers.new("LOD1Dec", "DECIMATE")
        if suffix == "_lod2":
            mod.decimate_type = "DISSOLVE"
            mod.angle_limit = math.radians(28.0)
        else:
            mod.ratio = ratio
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.dissolve_degenerate(bm, dist=1e-4, edges=bm.edges[:])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.normal_update()
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return export_w3(root, name, max_tris=max_tris, max_draws=max_draws, out_name=name + suffix)
