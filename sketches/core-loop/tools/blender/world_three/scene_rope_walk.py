"""World 3 scene: w3_rope_walk (24 m long x 3.2 m wide open ropewalk shed).

Long open timber shed beside the Tram Halt main line in the Islands.
A tall 7 m hemp-drying frame rises at the wheel end (the end the ball meets
first) so pale raw hemp hanks catch the light from across the deck.
A dark iron spoked jack wheel turns on the X axis facing the line; three
separated blond hemp strands converge at a grooved wooden laying top roughly
one third down the shed into a finished three-strand laid rope stretching
two thirds to a stone-weighted sledge on wooden guide rails.

Budgets (near / lod1 / lod2):
  <= 16,000 tris near, 5 draw calls total (ash_spar, ash_beam, canvas,
  cast_bronze/iron, tarred_rope/hemp) so vertical and horizontal wood grain
  match L36 cleanly.

Node contract:
  - Base         (ash_spar, ash_beam, canvas) -> 3 draws
  - Hit_spool    (cast_bronze, iron-tinted)   -> 1 draw, pivot (-0.54, 1.38, -11.20), axis X
  - Hit_strands  (tarred_rope, blond hemp)    -> 1 draw, pivot (0.0, 1.05, -10.85), axis X

Outputs:
  assets/models/world_three/w3_rope_walk.glb
  assets/models/world_three/w3_rope_walk_lod1.glb
  assets/models/world_three/w3_rope_walk_lod2.glb
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, g  # noqa: E402
import common  # noqa: E402

C_HEMP_BLOND = (0.96, 0.84, 0.68)     # warm pale straw (no lemon-green cast)
C_HEMP_LT = (0.99, 0.90, 0.77)        # sunlit pale oat-straw
C_HEMP_DK = (0.82, 0.69, 0.54)        # warm dry wheat cord/shadow
C_JACKET = (0.52, 0.44, 0.34)         # weathered work coat on last post
C_JACKET_DK = (0.39, 0.33, 0.25)      # collar / fold
C_MITTEN = (0.82, 0.76, 0.64)         # canvas work mitten by the jack
C_TIN = (0.76, 0.79, 0.80)            # enamel/tin cup at real 0.09 m scale
C_IRON_DARK = (0.20, 0.21, 0.22)      # forged dark iron (no copper)
C_IRON_MID = (0.30, 0.31, 0.33)       # weathered iron spokes / rim web
C_IRON_WORN = (0.68, 0.69, 0.70)      # worn bright steel rim / crank grip
C_STONE_BALLAST = (0.72, 0.71, 0.68)

WHEEL_HUB = (-0.54, 1.38, -11.20)
HOOK_ORIGIN = (0.0, 1.05, -10.85)
TOP_Z = -2.20
SLEDGE_Z = 10.20


def _wood_slot(a, b):
    """Pick ash_spar for upright members and ash_beam for horizontal/low members (L36)."""
    dx = abs(b[0] - a[0])
    dy = abs(b[1] - a[1])
    dz = abs(b[2] - a[2])
    return "ash_spar" if dy >= max(dx, dz) else "ash_beam"


def _timber_beam(p, a, b, thick, color, slot=None):
    return gbeam(p, slot or _wood_slot(a, b), a, b, thick, color)


def _add_flake(p, cx, cz, length, width, yaw, color):
    """Thin flat organic fiber flake lying flush on the floor (skirted to y=-0.12 for L35)."""
    ca, sa = math.cos(yaw), math.sin(yaw)
    pts_local = [
        (-length * 0.52, -width * 0.14),
        (-length * 0.18, -width * 0.48),
        (length * 0.24, -width * 0.36),
        (length * 0.54, 0.02),
        (length * 0.28, width * 0.42),
        (-length * 0.16, width * 0.46),
        (-length * 0.46, width * 0.22),
    ]
    bot = []
    top = []
    for lx, lz in pts_local:
        wx = cx + lx * ca - lz * sa
        wz = cz + lx * sa + lz * ca
        bot.append(p.bm.verts.new(g(wx, -0.12, wz)))
        top.append(p.bm.verts.new(g(wx * 0.99 + cx * 0.01, 0.016, wz * 0.99 + cz * 0.01)))
    faces = [p.bm.faces.new(list(reversed(bot))), p.bm.faces.new(top)]
    n = len(pts_local)
    for i in range(n):
        j = (i + 1) % n
        faces.append(p.bm.faces.new((bot[i], bot[j], top[j], top[i])))
    p.paint(faces, "canvas", color)


def _add_hemp_hank(p, cx, top_y, cz, length, radius, sway_x, color, seed=0):
    """Horse-tail hemp hank: tight cord tie near top, soft bulge, tapering into uneven loose locks."""
    def _taper_tube(start_x, start_y, start_z, seg_len, r0, r_peak, r_end, sw_x, sw_z, segs=8, rings=6, col=color, s=seed):
        ring_verts = []
        for ri in range(rings):
            t = ri / float(rings - 1)
            y = start_y - seg_len * t
            # Tight cinched neck at t=0, soft swell at t~0.28, smooth taper down to fine tip
            if t < 0.28:
                u = t / 0.28
                rr = r0 + (r_peak - r0) * math.sin(u * math.pi * 0.5)
            else:
                u = (t - 0.28) / 0.72
                rr = r_peak * (1.0 - u * 0.92) + r_end * (u * 0.92)
            ox = start_x + sw_x * (t ** 1.45) + math.sin(t * 4.8 + s * 1.9) * 0.035 * t
            oz = start_z + sw_z * (t ** 1.35) + math.cos(t * 3.7 + s * 2.3) * 0.025 * t
            row = []
            for si in range(segs):
                a = si * math.tau / segs
                row.append(p.bm.verts.new(g(ox + math.cos(a) * rr, y, oz + math.sin(a) * rr)))
            ring_verts.append(row)
        faces = [
            p.bm.faces.new(list(reversed(ring_verts[0]))),
            p.bm.faces.new(ring_verts[-1]),
        ]
        for ri in range(rings - 1):
            ra, rb = ring_verts[ri], ring_verts[ri + 1]
            for si in range(segs):
                sn = (si + 1) % segs
                faces.append(p.bm.faces.new((ra[si], ra[sn], rb[sn], rb[si])))
        p.paint(faces, "canvas", col)

    # Main round bundle wrapped snugly from the bar through the mid-swell
    _taper_tube(cx, top_y + 0.02, cz, length * 0.68, radius * 0.50, radius * 1.16, radius * 0.42,
                sway_x * 0.52, 0.03, segs=8, rings=6, col=color, s=seed)
    # Tight cord tie cinching the neck snugly right under the crossbar
    ring_g(p, "canvas", radius * 0.42, radius * 0.58, 0.045, segs=8,
           at=(cx + sway_x * 0.015, top_y - 0.14, cz), color=C_HEMP_DK)
    # Four soft tapering locks emerging from inside the swell (zero seam/step!)
    for li in range(4):
        ang = li * math.tau / 4.0 + seed * 0.7
        off_x = math.cos(ang) * radius * 0.30 + sway_x * 0.18
        off_z = math.sin(ang) * radius * 0.24
        lock_len = length * (0.58 + 0.22 * ((li * 3 + seed) % 4) / 3.0)
        lock_col = C_HEMP_LT if li % 2 == 0 else (color if li == 1 else C_HEMP_DK)
        _taper_tube(cx + off_x, top_y - length * 0.26, cz + off_z, lock_len,
                    radius * 0.48, radius * 0.42, radius * 0.07,
                    sway_x * 0.68 + math.cos(ang) * 0.08, math.sin(ang) * 0.06,
                    segs=6, rings=5, col=lock_col, s=seed * 5 + li)


def _add_draped_hank(p, cx, bar_y, bar_z, color):
    """One loose hank half-taken down, slung unevenly across the drying bar."""
    pts_front = [
        (cx - 0.04, bar_y - 0.62, bar_z + 0.26),
        (cx - 0.02, bar_y - 0.22, bar_z + 0.14),
        (cx, bar_y + 0.05, bar_z + 0.05),
        (cx + 0.02, bar_y + 0.05, bar_z - 0.05),
        (cx + 0.06, bar_y - 0.36, bar_z - 0.16),
        (cx + 0.14, bar_y - 1.18, bar_z - 0.26),
        (cx + 0.24, bar_y - 1.85, bar_z - 0.32),
    ]
    w3.rope_poly(p, "canvas", pts_front, r=0.068, segs=7, color=color)
    # Loose trailing wispy end on the longer side
    w3.rope_poly(p, "canvas", [
        (cx + 0.18, bar_y - 1.48, bar_z - 0.29),
        (cx + 0.30, bar_y - 2.02, bar_z - 0.34),
        (cx + 0.38, bar_y - 2.30, bar_z - 0.36),
    ], r=0.030, segs=5, color=C_HEMP_LT)


def _add_trestle(p, z_pos, with_top=False):
    """A-frame trestle horse straddling the guide rails."""
    for sx in (-1.0, 1.0):
        px = sx * 0.54
        cbox(p, "ash_beam", (0.14, 0.24, 0.52), (px, 0.00, z_pos), w3.C_HD_WOOD_DK, ch=0.015)
        _timber_beam(p, (px, 0.08, z_pos - 0.18), (sx * 0.34, 1.02, z_pos), 0.065, w3.C_HD_WOOD)
        _timber_beam(p, (px, 0.08, z_pos + 0.18), (sx * 0.34, 1.02, z_pos), 0.065, w3.C_HD_WOOD)
        _timber_beam(p, (sx * 0.46, 0.44, z_pos - 0.11), (sx * 0.46, 0.44, z_pos + 0.11), 0.045, w3.C_HD_WOOD_DK)
    cbox(p, "ash_beam", (0.98, 0.11, 0.14), (0.0, 1.00, z_pos), w3.C_HD_WOOD_LT, ch=0.015)
    if z_pos < TOP_Z:
        for px in (-0.36, -0.14, 0.14, 0.36):
            cbox(p, "ash_spar", (0.055, 0.15, 0.07), (px, 1.11, z_pos), w3.C_HD_WOOD_NEW, ch=0.008)
    elif with_top:
        gcyl(p, "ash_beam", 0.19, 0.095, 0.38, segs=10, at=(0.0, 1.05, z_pos),
             rot=(math.pi / 2, 0, 0), color=w3.C_HD_WOOD_NEW)
        _timber_beam(p, (-0.28, 1.05, z_pos), (0.28, 1.05, z_pos), 0.036, w3.C_HD_WOOD_DK)
    else:
        for px in (-0.16, 0.16):
            cbox(p, "ash_spar", (0.06, 0.14, 0.08), (px, 1.10, z_pos), w3.C_HD_WOOD_NEW, ch=0.008)


def _add_jack_frame(p):
    """Upright timber jack frame holding the side iron flywheel and three hook spindles."""
    jz = -11.20
    cbox(p, "ash_beam", (1.28, 0.36, 1.10), (0.0, 0.06, jz), w3.C_HD_WOOD_DK, ch=0.025)
    for sx in (-0.38, 0.38):
        _timber_beam(p, (sx, 0.12, jz - 0.36), (sx, 1.78, jz - 0.08), 0.095, w3.C_HD_WOOD)
        _timber_beam(p, (sx, 0.12, jz + 0.32), (sx, 1.78, jz + 0.08), 0.095, w3.C_HD_WOOD)
    cbox(p, "ash_beam", (0.98, 0.52, 0.34), (0.0, 1.10, jz), w3.C_HD_WOOD_LT, ch=0.02)
    cbox(p, "ash_beam", (0.94, 0.16, 0.28), (0.0, 1.74, jz), w3.C_HD_WOOD_DK, ch=0.015)
    # Axle sleeve projecting out to -X for Hit_spool
    gcyl(p, "ash_beam", 0.085, 0.085, 0.28, segs=8, at=(-0.44, 1.38, jz),
         rot=(0, math.pi / 2, 0), color=C_IRON_DARK)
    # Three short iron hook spindles facing +Z at HOOK_ORIGIN offsets
    for ox, oy in ((-0.28, 0.08), (0.28, 0.08), (0.0, -0.16)):
        hy = 1.05 + oy
        gcyl(p, "ash_beam", 0.036, 0.036, 0.30, segs=6, at=(ox, hy, jz + 0.24),
             rot=(math.pi / 2, 0, 0), color=C_IRON_DARK)
        ring_g(p, "canvas", 0.03, 0.062, 0.03, segs=8, at=(ox, hy, jz + 0.37),
               rot=(0, math.pi / 2, 0), color=C_IRON_WORN, arc=(0.0, math.pi * 1.45))


def _add_weighted_sledge(p):
    """Heavy timber sledge on runners with stacked granite ballast blocks."""
    sz = SLEDGE_Z
    for sx in (-0.42, 0.42):
        cbox(p, "ash_beam", (0.18, 0.16, 1.85), (sx, 0.14, sz + 0.15), w3.C_HD_WOOD_DK, ch=0.02)
        _timber_beam(p, (sx, 0.16, sz - 0.72), (sx, 0.34, sz - 1.02), 0.065, w3.C_HD_WOOD_DK, slot="ash_beam")
    cbox(p, "ash_beam", (1.28, 0.12, 1.72), (0.0, 0.26, sz + 0.18), w3.C_HD_WOOD_LT, ch=0.02)
    for sx in (-0.34, 0.34):
        _timber_beam(p, (sx, 0.30, sz - 0.36), (sx * 0.62, 1.12, sz - 0.30), 0.075, w3.C_HD_WOOD)
        _timber_beam(p, (sx, 0.30, sz + 0.22), (sx * 0.62, 1.12, sz - 0.30), 0.06, w3.C_HD_WOOD)
    cbox(p, "ash_beam", (0.64, 0.24, 0.18), (0.0, 1.06, sz - 0.30), w3.C_HD_WOOD_LT, ch=0.015)
    gcyl(p, "ash_beam", 0.045, 0.045, 0.26, segs=6, at=(0.0, 1.05, sz - 0.40),
         rot=(math.pi / 2, 0, 0), color=C_IRON_DARK)
    for bx, bz, sx_b, sy_b, sz_b, rot_z in (
        (-0.26, sz + 0.22, 0.46, 0.32, 0.42, 0.08),
        (0.24, sz + 0.20, 0.48, 0.36, 0.44, -0.06),
        (-0.04, sz + 0.52, 0.44, 0.28, 0.40, 0.14),
        (0.06, sz + 0.68, 0.38, 0.26, 0.34, -0.11),
    ):
        cbox(p, "canvas", (sx_b, sy_b, sz_b), (bx, 0.32 + sy_b * 0.5, bz),
             C_STONE_BALLAST, ch=0.035, rot=(0, 0, rot_z))


def _add_shed_frame(p):
    """24 m long x 2.36 m wide open shed with 7 m drying rack at the wheel end."""
    half_w = 1.18
    eave_y = 2.28
    ridge_y = 2.98
    post_zs = [-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0]

    for sx in (-0.42, 0.42):
        cbox(p, "ash_beam", (0.16, 0.22, 24.4), (sx, -0.01, 0.0), w3.C_HD_WOOD_DK, ch=0.015)

    for sx in (-1.0, 1.0):
        px = sx * half_w
        cbox(p, "ash_beam", (0.18, 0.24, 24.4), (px, 0.00, 0.0), w3.C_HD_WOOD_DK, ch=0.018)
        cbox(p, "ash_beam", (0.14, 0.14, 24.8), (px, eave_y, 0.0), w3.C_HD_WOOD, ch=0.015)
        if sx > 0:
            cbox(p, "ash_beam", (0.09, 0.10, 24.2), (px, 1.24, 0.0), w3.C_HD_WOOD_LT, ch=0.01)

    cbox(p, "ash_beam", (0.13, 0.15, 25.0), (0.0, ridge_y, 0.0), w3.C_HD_WOOD_DK, ch=0.015)

    for pz in post_zs:
        for sx in (-1.0, 1.0):
            px = sx * half_w
            if pz == -12.0:
                # Tall 7.0 m slender poles at the wheel end carrying pale hemp hanks
                cbox(p, "ash_spar", (0.17, 7.12, 0.17), (px, 3.44, pz), w3.C_HD_WOOD, ch=0.018)
            else:
                cbox(p, "ash_spar", (0.16, 2.48, 0.16), (px, 1.12, pz), w3.C_HD_WOOD, ch=0.018)
            _timber_beam(p, (px, 1.72, pz), (px - sx * 0.50, eave_y - 0.04, pz), 0.06, w3.C_HD_WOOD_DK, slot="ash_beam")
        cbox(p, "ash_beam", (half_w * 2.0 + 0.18, 0.12, 0.12), (0.0, eave_y, pz), w3.C_HD_WOOD_DK, ch=0.012)

    # Tall drying rack crossbars and diagonal wind braces at z = -12.0 (7 m high silhouette!)
    cbox(p, "ash_beam", (half_w * 2.0 + 0.62, 0.12, 0.12), (0.0, 6.58, -12.0), w3.C_HD_WOOD_LT, ch=0.014)
    cbox(p, "ash_beam", (half_w * 2.0 + 0.44, 0.10, 0.10), (0.0, 4.92, -12.0), w3.C_HD_WOOD_DK, ch=0.012)
    for sx in (-1.0, 1.0):
        px = sx * half_w
        _timber_beam(p, (px, 5.78, -12.0), (px - sx * 0.62, 6.54, -12.0), 0.048, w3.C_HD_WOOD_DK, slot="ash_beam")
        _timber_beam(p, (px, 4.18, -12.0), (px - sx * 0.52, 4.88, -12.0), 0.048, w3.C_HD_WOOD_DK, slot="ash_beam")
        # Thin longitudinal brace down from drying pole to next eave bay so it reads braced, never flimsy
        _timber_beam(p, (px, 4.65, -12.0), (px, 2.28, -9.85), 0.052, w3.C_HD_WOOD_DK, slot="ash_spar")

    # Four varied horse-tail hemp hanks plus one half-taken down draped over the crossbar
    for idx, (hx, top_y, length, rad, sway, col) in enumerate((
        (-0.84, 6.56, 2.20, 0.105, 0.34, C_HEMP_LT),
        (-0.28, 6.56, 2.95, 0.125, 0.44, C_HEMP_BLOND),
        (0.76, 6.56, 2.50, 0.115, 0.38, C_HEMP_LT),
        (-0.56, 4.90, 1.48, 0.090, 0.28, C_HEMP_BLOND),
    )):
        _add_hemp_hank(p, hx, top_y, -11.96, length, rad, sway_x=sway, color=col, seed=idx)
    _add_draped_hank(p, 0.28, 6.58, -12.0, C_HEMP_LT)

    # Open rafters every 2.0 m + sparse purlins
    for ri in range(13):
        rz = -12.0 + ri * 2.0
        for sx in (-1.0, 1.0):
            _timber_beam(p, (sx * (half_w + 0.24), eave_y - 0.08, rz), (0.0, ridge_y + 0.02, rz), 0.052, w3.C_HD_WOOD_LT, slot="ash_beam")
    for frac in (0.32, 0.68):
        px = (half_w + 0.14) * frac
        py = ridge_y + (eave_y - ridge_y) * frac + 0.06
        for sx in (-1.0, 1.0):
            cbox(p, "ash_beam", (0.08, 0.05, 24.8), (sx * px, py, 0.0), w3.C_HD_WOOD_NEW, ch=0.006)

    # Weathered canvas roof awnings sagging visibly between posts (raw linen/ochre, no stripes!)
    for z0, z1, col, sag_amt in (
        (-11.95, -8.02, w3.C_HD_CANVAS, 0.16),
        (-7.98, -4.02, w3.C_HD_CANVAS_OCHRE, 0.19),
        (0.02, 3.98, w3.C_HD_CANVAS, 0.18),
        (8.02, 12.05, w3.C_HD_CANVAS_OCHRE, 0.17),
    ):
        for sx in (-1.0, 1.0):
            x_e = sx * (half_w + 0.28)
            y_e = eave_y + 0.02
            if sx < 0:
                p00, p10, p11, p01 = (x_e, y_e, z0), (0.0, ridge_y + 0.12, z0), (0.0, ridge_y + 0.12, z1), (x_e, y_e, z1)
            else:
                p00, p10, p11, p01 = (0.0, ridge_y + 0.12, z0), (x_e, y_e, z0), (x_e, y_e, z1), (0.0, ridge_y + 0.12, z1)
            w3.canvas_sheet(p, "canvas", p00, p10, p11, p01, thick=0.042, sag=sag_amt, nx=4, nz=4,
                            stripe_v=None, color=col, sag_dir=(0, -1, 0))


def _add_human_signs(p, detail=True):
    """Jacket on the last post, mitten by the jack, stool, real-scale tin cup, coils, soft fluff."""
    jx, jy, jz = -1.18, 1.38, 12.0
    _timber_beam(p, (jx - 0.02, jy + 0.22, jz), (jx - 0.24, jy + 0.28, jz), 0.032, w3.C_HD_WOOD_NEW, slot="ash_beam")
    cbox(p, "canvas", (0.13, 0.54, 0.40), (jx - 0.16, jy - 0.03, jz), C_JACKET, ch=0.035, rot=(0.06, 0.0, 0.12))
    cbox(p, "canvas", (0.10, 0.11, 0.24), (jx - 0.15, jy + 0.22, jz), C_JACKET_DK, ch=0.02)
    gbeam(p, "canvas", (jx - 0.16, jy + 0.16, jz - 0.18), (jx - 0.21, jy - 0.28, jz - 0.24), 0.058, C_JACKET)
    gbeam(p, "canvas", (jx - 0.16, jy + 0.16, jz + 0.18), (jx - 0.22, jy - 0.26, jz + 0.25), 0.058, C_JACKET)

    if detail:
        # Weathered work mitten hung on a small peg at the jack post (real ropewalk detail)
        mx, my, mz = -1.18, 1.56, -11.96
        _timber_beam(p, (mx - 0.02, my, mz), (mx - 0.16, my + 0.04, mz), 0.022, w3.C_HD_WOOD_NEW, slot="ash_beam")
        cbox(p, "canvas", (0.07, 0.26, 0.15), (mx - 0.13, my - 0.11, mz), C_MITTEN, ch=0.024, rot=(0.08, 0.0, 0.05))
        cbox(p, "canvas", (0.05, 0.10, 0.07), (mx - 0.13, my - 0.08, mz + 0.08), C_MITTEN, ch=0.015, rot=(0.35, 0.0, 0.0))

        # Low wooden mender's stool (0.38 m high — real size!) beside the last post
        sx, sz = -1.52, 10.65
        gcyl(p, "ash_beam", 0.22, 0.21, 0.06, segs=10, at=(sx, 0.36, sz), color=w3.C_HD_WOOD_LT)
        for k in range(3):
            a = k * math.tau / 3.0 + 0.35
            _timber_beam(p, (sx + math.cos(a) * 0.18, -0.12, sz + math.sin(a) * 0.18),
                         (sx + math.cos(a) * 0.12, 0.34, sz + math.sin(a) * 0.12), 0.032, w3.C_HD_WOOD_DK, slot="ash_spar")

        # Real-size tin cup (0.09 m tall) resting right on the stool top
        gcyl(p, "canvas", 0.042, 0.044, 0.09, segs=10, at=(sx + 0.05, 0.435, sz - 0.04), color=C_TIN)

        # Sparse soft flat hemp fluff flakes on the floor under the jack and top (no boxes!)
        for fx, fz, fl, fw, yaw in (
            (-0.26, -10.35, 0.26, 0.14, 0.4),
            (-0.10, -10.18, 0.22, 0.11, -0.8),
            (0.24, -10.02, 0.20, 0.10, 1.1),
            (-0.18, -2.50, 0.24, 0.12, 0.2),
            (0.16, -2.18, 0.19, 0.10, -0.5),
            (-0.56, 6.20, 0.18, 0.09, 0.9),
        ):
            _add_flake(p, fx, fz, fl, fw, yaw, C_HEMP_LT)

    # Spare hemp coils hung cleanly on the back (+X) waist rail
    w3.rope_coil(p, "canvas", (1.06, 1.00, -5.6), r_major=0.20, r_tube=0.04, turns=3, axis="x", color=C_HEMP_BLOND)
    w3.rope_coil(p, "canvas", (1.06, 1.00, -1.6), r_major=0.22, r_tube=0.045, turns=3, axis="x", color=C_HEMP_DK)


def _add_hit_wheel(parent):
    """Dark weathered iron flywheel with worn bright steel rim and crank grip, pivoted on X."""
    wh = Part("Hit_spool")
    cx, cy, cz = WHEEL_HUB
    r_out = 0.78
    # Dark forged rim web
    ring_g(wh, "cast_bronze", r_out - 0.10, r_out - 0.005, 0.11, segs=18, at=(cx, cy, cz),
           rot=(0, math.pi / 2, 0), color=C_IRON_DARK)
    # Worn bright steel outer tyre where hands and belt rub
    ring_g(wh, "cast_bronze", r_out - 0.008, r_out + 0.022, 0.118, segs=18, at=(cx, cy, cz),
           rot=(0, math.pi / 2, 0), color=C_IRON_WORN)
    # Dark iron hub
    gcyl(wh, "cast_bronze", 0.145, 0.145, 0.19, segs=10, at=(cx, cy, cz),
         rot=(0, math.pi / 2, 0), color=C_IRON_DARK)
    # Six dark iron spokes
    for k in range(6):
        a = k * math.tau / 6.0
        p0 = (cx, cy + math.cos(a) * 0.11, cz + math.sin(a) * 0.11)
        p1 = (cx, cy + math.cos(a) * (r_out - 0.07), cz + math.sin(a) * (r_out - 0.07))
        gbeam(wh, "cast_bronze", p0, p1, 0.046, C_IRON_MID)
    # Hand-crank pin anchored deeply through the spoke, bright worn grip on the outside
    gbeam(wh, "cast_bronze", (cx + 0.04, cy + 0.56, cz), (cx - 0.12, cy + 0.56, cz), 0.048, C_IRON_DARK)
    gbeam(wh, "cast_bronze", (cx - 0.10, cy + 0.56, cz), (cx - 0.34, cy + 0.56, cz), 0.052, C_IRON_WORN)
    w3.finish_pivot(wh, WHEEL_HUB, parent=parent, weather=False)


def _add_hit_strands(parent, n_seg_a=18, n_seg_b=54, tube_segs_a=6, tube_segs_b=5):
    """Three pale blond hemp strands twisting into one laid 3-helix rope (two thirds laid)."""
    st = Part("Hit_strands")
    hx, hy, hz = HOOK_ORIGIN

    offsets = [
        (-0.28, 0.08, C_HEMP_LT),
        (0.28, 0.08, C_HEMP_BLOND),
        (0.0, -0.16, C_HEMP_DK),
    ]
    for idx, (ox, oy, col) in enumerate(offsets):
        pts = []
        for i in range(n_seg_a + 1):
            t = i / float(n_seg_a)
            z = hz + (TOP_Z - hz) * t
            spread = 1.0 - 0.72 * (t ** 1.4)
            ang = t * math.pi * 0.75 + idx * math.tau / 3.0
            rad_base = math.hypot(ox, oy) * spread
            sag = 0.045 * math.sin(t * math.pi * 2.0) ** 2
            x = math.cos(ang) * rad_base if t > 0.15 else ox * spread
            y = hy + (math.sin(ang) * rad_base * 0.65 if t > 0.15 else oy * spread) - sag
            pts.append((x, y, z))
        w3.rope_poly(st, "tarred_rope", pts, r=0.044, segs=tube_segs_a, color=col)

    z_end = SLEDGE_Z - 0.36
    for idx in range(3):
        col = offsets[idx][2]
        pts = []
        phase0 = idx * math.tau / 3.0
        for i in range(n_seg_b + 1):
            t = i / float(n_seg_b)
            z = TOP_Z + (z_end - TOP_Z) * t
            turns = 3.5 + 9.0 * (t ** 1.25)
            ang = phase0 + turns * math.tau
            r_h = 0.056 - 0.008 * t
            pts.append((math.cos(ang) * r_h, hy + math.sin(ang) * r_h, z))
        w3.rope_poly(st, "tarred_rope", pts, r=0.046, segs=tube_segs_b, color=col)

    w3.finish_pivot(st, HOOK_ORIGIN, parent=parent, weather=False)


def build(detail=True, strand_a=18, strand_b=54, tube_a=6, tube_b=5):
    w3.setup_w3_slots()
    root = common.empty("w3_rope_walk")
    base = Part("Base")
    _add_shed_frame(base)
    _add_jack_frame(base)
    for tz in (-6.80, 1.80, 5.40, 8.20):
        _add_trestle(base, tz, with_top=False)
    _add_trestle(base, TOP_Z, with_top=True)
    _add_weighted_sledge(base)
    _add_human_signs(base, detail=detail)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    _add_hit_wheel(root)
    _add_hit_strands(root, n_seg_a=strand_a, n_seg_b=strand_b, tube_segs_a=tube_a, tube_segs_b=tube_b)
    return root


def _export_lod1(root):
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name == "Hit_spool":
            continue
        mod = o.modifiers.new("LODDec", "DECIMATE")
        mod.ratio = 0.50
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return w3.export_w3(root, "w3_rope_walk", max_tris=9000, max_draws=5, out_name="w3_rope_walk_lod1")


def _export_lod2(root):
    # Collapse only redundant bevels on Base while keeping Hit_spool and Hit_strands clean.
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name != "Base":
            continue
        mod = o.modifiers.new("LODDec", "DECIMATE")
        mod.ratio = 0.42
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return w3.export_w3(root, "w3_rope_walk", max_tris=6500, max_draws=5, out_name="w3_rope_walk_lod2")


def main():
    near_root = build(detail=True, strand_a=18, strand_b=54, tube_a=6, tube_b=5)
    w3.export_w3(near_root, "w3_rope_walk", max_tris=16000, max_draws=5)
    _export_lod1(near_root)
    lod2_root = build(detail=False, strand_a=8, strand_b=18, tube_a=4, tube_b=4)
    _export_lod2(lod2_root)


if __name__ == "__main__":
    main()
