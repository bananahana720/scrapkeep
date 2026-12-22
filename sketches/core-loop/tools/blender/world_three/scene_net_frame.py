"""World 3 scene: w3_net_frame (crossed shears + big soft 5.5 m heap of torn net).

Replaces the goalpost outline with two pairs of thick silver-grey timber
poles crossed like shears carrying a lashed ridge beam. A heavy dark aged
hemp catch net drapes over the beam and pools onto the deck in a wide
soft heap (~5.5 m wide) on the side the ball approaches from (zero
colliders). One large torn hole gapes across the center; a broad strip of
pale raw-linen mending (no red, no mint) stops halfway across the hole
with a 42 cm wooden netting needle hanging there on its thread.
A low stool is pushed back to the side with a cloth cap and pair of gloves
left on it. No lantern (bright day here).

Node contract:
  - Base       (ash_spar, ash_beam, canvas)
  - Hit_frame  (tarred_rope — dark net + pale linen patch + hanging needle, axis X)
  - Hit_floats (ash_beam — five wooden barrel floats by heap edge, axis X)

Outputs:
  assets/models/world_three/w3_net_frame.glb
  assets/models/world_three/w3_net_frame_lod1.glb
  assets/models/world_three/w3_net_frame_lod2.glb
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402

C_OLD_HEMP = (0.34, 0.29, 0.24)      # dark weathered catch net (strong contrast vs linen!)
C_OLD_HEAP = (0.29, 0.25, 0.20)      # shaded folded net heap on deck
C_RAW_LINEN = (0.96, 0.89, 0.76)     # broad pale raw-linen mended strip (no red/mint)
C_NEEDLE = (0.88, 0.81, 0.67)        # 42 cm carved pale ash netting needle
C_CAP = (0.48, 0.44, 0.36)           # weathered wool cap on pushed-back stool
C_GLOVE = (0.58, 0.47, 0.34)         # pair of work gloves on stool
C_FLOAT_A = (0.74, 0.66, 0.54)
C_FLOAT_B = (0.60, 0.53, 0.43)
C_LASH = (0.88, 0.80, 0.63)

FRAME_PIVOT = (0.0, 3.30, -0.30)
FLOATS_PIVOT = (-2.15, 0.14, 1.48)


def _add_crossed_shears(p):
    """Two pairs of thick silver-grey poles crossed like shears supporting a lashed ridge beam."""
    for sx in (-2.25, 2.25):
        # Foot pads seated down to y = -0.18 m
        cbox(p, "ash_beam", (0.48, 0.24, 0.48), (sx, -0.06, 0.62), w3.C_HD_WOOD_DK, ch=0.02)
        cbox(p, "ash_beam", (0.48, 0.24, 0.48), (sx, -0.06, -1.24), w3.C_HD_WOOD_DK, ch=0.02)
        # Thick crossed poles extending past the intersection like real drying shears!
        gbeam(p, "ash_spar", (sx, -0.02, 0.62), (sx, 3.92, -0.58), 0.165, w3.C_HD_WOOD)
        gbeam(p, "ash_spar", (sx, -0.02, -1.24), (sx, 3.92, 0.02), 0.155, w3.C_HD_WOOD_DK)
        # Heavy hemp lashing wrapped right around the shear crossing
        ring_g(p, "canvas", 0.20, 0.27, 0.22, segs=10, at=(sx, 3.22, -0.30),
               rot=(0, math.pi / 2, 0), color=C_LASH)

    # Heavy weathered ridge pole resting squarely in the crossed forks of both shears
    gcyl(p, "ash_beam", 0.135, 0.125, 5.75, segs=10, at=(0.0, 3.32, -0.30),
         rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_LT)


def _add_net_heap_base(p):
    """Wide soft layered heap (~5.5 m wide) of folded catch net + surface rope cords (not rocks!)."""
    def heap_h(x, z):
        # Smooth oval envelope tapering gently to zero at the deck edge
        ex = x / 2.85
        ez = (z - 0.85) / 1.55
        env = max(0.0, 1.0 - (ex * ex * 0.85 + ez * ez))
        if env <= 0.0:
            return -0.12
        fold = (
            0.14 * math.sin(x * 2.1 + z * 1.4)
            + 0.08 * math.cos(x * 3.7 - z * 2.8)
            + 0.05 * math.sin(x * 5.2 + 0.6)
        )
        return max(0.02, (0.44 + fold) * (env ** 0.72))

    # Closed flat-bottomed draped net blanket sheet (18 x 10 grid -> smooth soft folds!)
    nx, nz = 18, 10
    top_g, bot_g = [], []
    for j in range(nz + 1):
        tv = j / float(nz)
        z = -0.68 + 3.08 * tv
        rt, rb = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            x = -2.85 + 5.70 * tu
            hy = heap_h(x, z)
            rt.append(p.bm.verts.new(w3.g(x, hy, z)))
            rb.append(p.bm.verts.new(w3.g(x, -0.18, z)))
        top_g.append(rt)
        bot_g.append(rb)
    for j in range(nz):
        for i in range(nx):
            x_mid = -2.85 + 5.70 * ((i + 0.5) / nx)
            z_mid = -0.68 + 3.08 * ((j + 0.5) / nz)
            # Broad pale linen edge folded loosely across the right front corner!
            if x_mid > 0.55 and x_mid < 2.15 and z_mid > 0.35 and z_mid < 1.55:
                col = C_RAW_LINEN
            else:
                col = C_OLD_HEMP if ((i + j) % 2 == 0) else C_OLD_HEAP
            ft = p.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = p.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            p.paint([ft, fb], "canvas", col)
    for i in range(nx):
        p.paint([
            p.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i])),
            p.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i])),
        ], "canvas", C_OLD_HEAP)
    for j in range(nz):
        p.paint([
            p.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0])),
            p.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx])),
        ], "canvas", C_OLD_HEAP)

    # Draped criss-cross rope cords lying right across the folded heap so it reads 100% as NET!
    for c_idx in range(-4, 5):
        x_base = c_idx * 0.52
        pts_a, pts_b = [], []
        for s in range(9):
            t = s / 8.0
            z = 0.0 + t * 1.95
            xa = x_base + (t - 0.5) * 1.25
            xb = x_base - (t - 0.5) * 1.25
            if -2.55 < xa < 2.55:
                pts_a.append((xa, max(0.04, heap_h(xa, z)) + 0.035, z))
            if -2.55 < xb < 2.55:
                pts_b.append((xb, max(0.04, heap_h(xb, z)) + 0.035, z))
        col_c = C_RAW_LINEN if x_base > 0.6 else C_OLD_HEMP
        if len(pts_a) >= 2:
            w3.rope_poly(p, "canvas", pts_a, r=0.036, segs=4, color=col_c)
        if len(pts_b) >= 2:
            w3.rope_poly(p, "canvas", pts_b, r=0.036, segs=4, color=col_c)


def _add_pushed_back_stool(p):
    """Low 3-legged stool pushed back ~1.3 m to the right with a cap and pair of gloves on it."""
    sx, sz = 2.68, 1.56
    gcyl(p, "ash_beam", 0.24, 0.23, 0.06, segs=10, at=(sx, 0.36, sz), color=w3.C_HD_WOOD_LT)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.35
        gbeam(p, "ash_spar", (sx + math.cos(a) * 0.19, -0.18, sz + math.sin(a) * 0.19),
              (sx + math.cos(a) * 0.12, 0.34, sz + math.sin(a) * 0.12), 0.032, w3.C_HD_WOOD_DK)
    # Soft weathered cap resting slightly crooked on the stool
    gcyl(p, "canvas", 0.145, 0.125, 0.095, segs=10, at=(sx - 0.05, 0.44, sz - 0.03), color=C_CAP)
    cbox(p, "canvas", (0.14, 0.025, 0.11), (sx - 0.02, 0.405, sz + 0.11), C_CAP, ch=0.01, rot=(0.08, 0.0, 0.35))
    # Pair of work gloves tossed beside the cap on the stool top
    cbox(p, "canvas", (0.10, 0.04, 0.19), (sx + 0.11, 0.415, sz + 0.02), C_GLOVE, ch=0.014, rot=(0.0, 0.0, -0.45))
    cbox(p, "canvas", (0.095, 0.04, 0.18), (sx + 0.06, 0.445, sz + 0.06), C_GLOVE, ch=0.014, rot=(0.08, 0.0, 0.28))


def _add_hit_frame(parent, detail=True):
    """Dark torn catch net draped to the heap + broad pale raw-linen strip + 42 cm needle."""
    nf = Part("Hit_frame")

    # Heavy top border rope slung along the ridge pole
    w3.rope_poly(nf, "tarred_rope", [(-2.05, 3.34, -0.26), (0.0, 3.34, -0.26), (2.05, 3.34, -0.26)],
                 r=0.072, segs=6, color=C_OLD_HEMP)

    # Draped vertical & diagonal OLD DARK HEMP meshes falling down to the heap (+Z)
    def drape_z(y):
        t = max(0.0, (3.32 - y) / 2.85)
        return -0.24 + 1.15 * (t ** 1.45)

    # Left and outer-right dark old net framing ONE large gaping center hole!
    old_panels = [
        # Left dark column reaching down into heap
        [(-2.00, 3.30), (-1.18, 3.30), (-1.12, 2.15), (-1.92, 2.15)],
        [(-1.92, 2.15), (-1.12, 2.15), (-1.04, 0.85), (-1.84, 0.85)],
        # Upper arch above the gaping hole
        [(-1.18, 3.30), (-0.18, 3.30), (-0.22, 2.68), (-1.12, 2.15)],
        # Lower edge entering the heap on the left of the hole
        [(-1.12, 2.15), (-0.42, 1.38), (-0.36, 0.72), (-1.04, 0.85)],
        # Torn right border behind/beside the new linen patch
        [(1.26, 3.30), (2.00, 3.30), (1.92, 2.05), (1.18, 2.05)],
        [(1.18, 2.05), (1.92, 2.05), (1.84, 0.82), (1.12, 0.82)],
    ]
    for quad in old_panels:
        pts3 = [(x, y, drape_z(y)) for (x, y) in quad]
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3)):
            w3.rope_poly(nf, "tarred_rope", [pts3[a], pts3[b]], r=0.056, segs=5, color=C_OLD_HEMP)

    # Broad ragged torn cord tails hanging into the open hole
    for tx, ty, drop in ((-0.74, 2.55, 0.58), (-0.22, 2.68, 0.44), (-0.88, 1.65, 0.48)):
        tz = drape_z(ty)
        w3.rope_poly(nf, "tarred_rope", [
            (tx, ty, tz),
            (tx + 0.08, ty - drop * 0.5, tz + 0.14),
            (tx - 0.03, ty - drop, tz + 0.24),
        ], r=0.048, segs=5, color=C_OLD_HEMP)

    # Broad PALE RAW-LINEN mended strip starting from right & stopping HALFWAY across the hole!
    cols = 4
    rows = 5
    for r in range(rows):
        for c in range(cols):
            x0 = 0.02 + c * 0.32
            x1 = x0 + 0.32
            y0 = 3.28 - r * 0.48
            y1 = y0 - 0.48
            # Unfinished ragged stop right inside the middle of the hole!
            if r >= 3 and c == 0:
                continue
            if r == 4 and c == 1:
                continue
            p00 = (x0, y0, drape_z(y0) + 0.03)
            p10 = (x1, y0, drape_z(y0) + 0.03)
            p11 = (x1, y1, drape_z(y1) + 0.03)
            p01 = (x0, y1, drape_z(y1) + 0.03)
            w3.rope_poly(nf, "tarred_rope", [p00, p11], r=0.036, segs=5, color=C_RAW_LINEN)
            w3.rope_poly(nf, "tarred_rope", [p10, p01], r=0.036, segs=5, color=C_RAW_LINEN)
            if r == 0 or c == 0 or c == cols - 1:
                w3.rope_poly(nf, "tarred_rope", [p00, p10], r=0.038, segs=5, color=C_RAW_LINEN)

    if detail:
        # 42 cm wooden netting needle hanging in the middle of the open hole on its linen thread!
        ny = 1.72
        nx = 0.02
        nz = drape_z(ny) + 0.04
        # Hanging thread welded right into the unfinished bottom-left edge of the linen patch
        w3.rope_poly(nf, "tarred_rope", [
            (0.02, 2.32, drape_z(2.32) + 0.03),
            (0.02, 2.02, drape_z(2.02) + 0.04),
            (nx, ny + 0.10, nz),
        ], r=0.026, segs=5, color=C_RAW_LINEN)
        # Prominent 42 cm carved wooden shuttle needle dangling slightly tilted
        gbeam(nf, "tarred_rope", (nx - 0.09, ny - 0.21, nz + 0.04), (nx + 0.11, ny + 0.17, nz - 0.03), 0.040, C_NEEDLE)
        # Wound twine swell around middle of needle
        gbeam(nf, "tarred_rope", (nx - 0.03, ny - 0.08, nz + 0.02), (nx + 0.05, ny + 0.06, nz - 0.01), 0.058, C_RAW_LINEN)

    w3.finish_pivot(nf, FRAME_PIVOT, parent=parent, weather=False)


def _add_hit_floats(parent):
    """Five weathered wooden barrel floats near the front-left heap edge, pivoted on axis X."""
    fl = Part("Hit_floats")
    for i, (fx, fz, yaw) in enumerate((
        (-2.48, 1.38, 0.08),
        (-2.28, 1.56, -0.14),
        (-2.08, 1.36, 0.22),
        (-1.88, 1.54, -0.06),
        (-1.70, 1.38, 0.18),
    )):
        col = C_FLOAT_A if i % 2 == 0 else C_FLOAT_B
        gcyl(fl, "ash_beam", 0.135, 0.135, 0.30, segs=10, at=(fx, -0.01, fz),
             rot=(0, math.pi / 2, yaw), color=col)
    w3.finish_pivot(fl, FLOATS_PIVOT, parent=parent)


def build(detail=True):
    w3.setup_w3_slots()
    root = common.empty("w3_net_frame")
    base = Part("Base")
    _add_crossed_shears(base)
    _add_net_heap_base(base)
    _add_pushed_back_stool(base)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    _add_hit_frame(root, detail=detail)
    _add_hit_floats(root)
    return root


def _export_dec(root, out_name, ratio, max_tris):
    for o in list(common.tree(root)):
        if o.type != "MESH" or o.name != "Base":
            continue
        mod = o.modifiers.new("LODDec", "DECIMATE")
        mod.ratio = ratio
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    return w3.export_w3(root, "w3_net_frame", max_tris=max_tris, max_draws=5, out_name=out_name)


def main():
    near_root = build(detail=True)
    w3.export_w3(near_root, "w3_net_frame", max_tris=12000, max_draws=5)
    _export_dec(near_root, "w3_net_frame_lod1", ratio=0.52, max_tris=7000)
    lod2_root = build(detail=False)
    _export_dec(lod2_root, "w3_net_frame_lod2", ratio=0.40, max_tris=4000)


if __name__ == "__main__":
    main()
