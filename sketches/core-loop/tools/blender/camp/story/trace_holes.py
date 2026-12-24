"""Story Traces #1: Three large-scale clean round holes with light straight through.

Built for fast reading from 2 to 15 m at speed:
  1. `hole_cage_floor.glb` (2.6 x 2.6 m, 0.50 m clean round hole) — plank floor of a mine cage
     with iron angle perimeter, plank seam strips, corner bolted gussets, and clean 0.50 m bore.
  2. `hole_sailcloth.glb` (12.0 x 8.0 m, 1.20 m clean round hole) — sagging sailcloth sheet
     with vertical panel seams, bolt-rope hem, brass cringle rings, and turned hole hem.
  3. `hole_card_wall.glb` (4.0 x 2.5 m, 200 time cards in a rack, one card more hole than card
     with clean light-passing bore straight through the rack backing).

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/trace_holes.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _story_common as sc  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

TEX_OAK = os.path.join(sc.TEX_DIR, "oak_wood.png")
TEX_CANVAS = os.path.join(sc.TEX_DIR, "story_canvas.png")
TEX_CARD = os.path.join(sc.TEX_DIR, "punch_card.png")


def build_cage_floor(out_dir=None):
    sc.reset()
    root = sc.make_root("hole_cage_floor")
    b = sc.Builder("hole_cage_floor_body", (0.0, 0.0, 0.0))

    hx, hy, hr = 0.22, -0.18, 0.25
    b.plate_with_round_hole("wood_board", 2.48, 2.48, 0.085, hole_r=hr, hole_xy=(hx, hy),
                            segs=36, wave_fn=lambda x, y: 0.004 * math.sin(x * 16.0),
                            rim_slot="oak_dark", rings=2, uv_scale=0.65)
    # Dark plank seam battens across Y so it reads unmistakably as heavy mine-cage planks
    for pi in range(-5, 6):
        px = pi * 0.22
        if abs(px - hx) < hr + 0.02:
            # Split seam around the hole bore
            for sy0, sy1 in ((-1.22, hy - math.sqrt(max(0.0, (hr + 0.01) ** 2 - (px - hx) ** 2))),
                             (hy + math.sqrt(max(0.0, (hr + 0.01) ** 2 - (px - hx) ** 2)), 1.22)):
                if sy1 - sy0 > 0.05:
                    b.box("oak_dark", (0.014, sy1 - sy0, 0.092), (px, (sy0 + sy1) * 0.5, 0.0))
        else:
            b.box("oak_dark", (0.014, 2.44, 0.092), (px, 0.0, 0.0))

    # Iron angle perimeter frame surrounding the 2.6 x 2.6 m floor
    hw = 1.26
    for sy in (-hw, hw):
        b.box("cast_iron", (2.60, 0.09, 0.14), (0.0, sy, 0.0), ch=0.008)
    for sx in (-hw, hw):
        b.box("cast_iron", (0.09, 2.52, 0.14), (sx, 0.0, 0.0), ch=0.008)
    # Corner bolted steel gussets + bolt heads
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            b.box("tin_bare", (0.28, 0.28, 0.025), (sx * 1.12, sy * 1.12, 0.052), ch=0.004)
            b.cyl("cast_iron", (sx * 1.06, sy * 1.06, 0.055), (sx * 1.06, sy * 1.06, 0.078), 0.022, 0.022, segs=6)
    # Raised iron wear ring edging the clean 0.50 m round hole
    segs = 32
    pts = [(hx + math.cos(k * math.tau / segs) * (hr + 0.008),
            hy + math.sin(k * math.tau / segs) * (hr + 0.008), 0.044) for k in range(segs)]
    b.swept_tube("tin_bare", pts, radius=0.012, segs=6, closed=True)

    obj = b.to_object(parent=root, image_map={"wood_board": TEX_OAK, "oak_dark": TEX_OAK}, uv_scale=0.65)
    # Lay floor flat horizontally (Godot XZ plane, Y up)
    obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    obj.location = (0.0, 0.0, 0.07)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    print(f"BUDGET hole_cage_floor near={sc.tri_count(root)}")
    if out_dir:
        sc.export_glb(root, os.path.join(out_dir, "hole_cage_floor.glb"))
    return root


def build_sailcloth(out_dir=None):
    sc.reset()
    root = sc.make_root("hole_sailcloth")
    b = sc.Builder("hole_sailcloth_body", (0.0, 0.0, 0.0))

    hx, hy, hr = 0.85, -0.35, 0.60

    def billow(x, y):
        nx, ny = x / 6.0, y / 4.0
        return 0.42 * (1.0 - nx * nx * 0.72) * (1.0 - ny * ny * 0.68)

    b.plate_with_round_hole("canvas_cloth", 12.0, 8.0, 0.045, hole_r=hr, hole_xy=(hx, hy),
                            segs=40, wave_fn=billow, rim_slot="twine_string",
                            rings=3, uv_scale=0.55)

    # Vertical stitched sail-panel seam cords hugging the billowed surface
    for sx in (-4.0, -2.0, 0.0, 2.0, 4.0):
        pts_seg = []
        for k in range(13):
            y = -3.95 + k * (7.90 / 12.0)
            if math.hypot(sx - hx, y - hy) < hr + 0.08:
                if len(pts_seg) >= 2:
                    b.swept_tube("twine_string", pts_seg, radius=0.018, segs=3)
                pts_seg = []
            else:
                pts_seg.append((sx, y, billow(sx, y) + 0.025))
        if len(pts_seg) >= 2:
            b.swept_tube("twine_string", pts_seg, radius=0.018, segs=3)

    # Stitched bolt-rope outer hem around the 12 x 8 m perimeter
    rope_pts = []
    for t in range(9):
        x = -6.0 + t * 1.5
        rope_pts.append((x, 4.0, billow(x, 4.0)))
    for t in range(1, 7):
        y = 4.0 - t * (8.0 / 6.0)
        rope_pts.append((6.0, y, billow(6.0, y)))
    for t in range(1, 9):
        x = 6.0 - t * 1.5
        rope_pts.append((x, -4.0, billow(x, -4.0)))
    for t in range(1, 6):
        y = -4.0 + t * (8.0 / 6.0)
        rope_pts.append((-6.0, y, billow(-6.0, y)))
    b.swept_tube("twine_string", rope_pts, radius=0.055, segs=6, closed=True)

    # Neatly turned double-canvas hem collar around the 1.20 m round hole
    segs = 36
    hem_pts = [(hx + math.cos(k * math.tau / segs) * (hr + 0.018),
                hy + math.sin(k * math.tau / segs) * (hr + 0.018),
                billow(hx + math.cos(k * math.tau / segs) * (hr + 0.018),
                       hy + math.sin(k * math.tau / segs) * (hr + 0.018)))
               for k in range(segs)]
    b.swept_tube("twine_string", hem_pts, radius=0.052, segs=6, closed=True)

    # Four corner brass cringle rings
    for sx in (-5.65, 5.65):
        for sy in (-3.65, 3.65):
            bz = billow(sx, sy)
            b.cyl("brass_aged", (sx, sy, bz - 0.06), (sx, sy, bz + 0.06), 0.16, 0.16, segs=10)

    b.to_object(parent=root, image_map={"canvas_cloth": TEX_CANVAS}, uv_scale=0.55)
    print(f"BUDGET hole_sailcloth near={sc.tri_count(root)}")
    if out_dir:
        sc.export_glb(root, os.path.join(out_dir, "hole_sailcloth.glb"))
    return root


def _add_clipped_card(b, slot, x0, x1, y0, y1, z, thick, hx, hy, hr):
    """One card without its hidden back, cut where the hole (hx, hy, hr) bites it."""
    face = "card_face" if slot == "card_stock" else slot
    zf, zb = z + thick * 0.5, z - thick * 0.5
    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    inside = [math.hypot(cx - hx, cy - hy) < hr for cx, cy in corners]
    if all(inside):
        return
    if any(inside):
        assert sum(inside) == 2, "the hole bites two corners of a card or none"
        # From the last corner it left standing, along its arc, to the first.
        first = next(k for k in range(4) if not inside[k] and inside[k - 1])
        c0, c1 = corners[first], corners[(first + 1) % 4]

        def crossing(corner, other):
            if abs(corner[0] - other[0]) < 1e-9:
                dy = math.sqrt(hr * hr - (corner[0] - hx) ** 2)
                return corner[0], hy + math.copysign(dy, corner[1] - hy)
            dx = math.sqrt(hr * hr - (corner[1] - hy) ** 2)
            return hx + math.copysign(dx, corner[0] - hx), corner[1]

        p1, p0 = crossing(c1, corners[(first + 2) % 4]), crossing(c0, corners[first - 1])
        a1, a0 = (math.atan2(p[1] - hy, p[0] - hx) for p in (p1, p0))
        turn = (a0 - a1 + math.pi) % math.tau - math.pi
        outline = [c0, c1] + [(hx + math.cos(a1 + turn * k / 7) * hr, hy + math.sin(a1 + turn * k / 7) * hr) for k in range(8)]
        edges = range(len(outline))
    else:
        outline = corners
        # Rolling past, only the standing edges show.
        edges = (1, 3)
    front = [b.bm.verts.new(sc.g(x, y, zf)) for x, y in outline]
    f = b.bm.faces.new(front)
    b._paint([f], face, (0.10, 0.0, 0.12))
    for lp, (x, y) in zip(f.loops, outline):
        lp[b.uv].uv = ((x - x0) / (x1 - x0), (y - y0) / (y1 - y0))
    sides = []
    for k in edges:
        (ax, ay), (bx, by) = outline[k], outline[(k + 1) % len(outline)]
        far = [b.bm.verts.new(sc.g(bx, by, zb)), b.bm.verts.new(sc.g(ax, ay, zb))]
        sides.append(b.bm.faces.new((front[(k + 1) % len(outline)], front[k], far[1], far[0])))
    b._paint(sides, slot, (0.10, 0.0, 0.12))


def build_card_wall(out_dir=None):
    sc.reset()
    root = sc.make_root("hole_card_wall")
    b = sc.Builder("hole_card_wall_body", (0.0, 0.0, 0.0))

    W, H = 4.0, 2.5
    cols, rows = 20, 10
    cw, rh = 3.76 / cols, 2.26 / rows
    hx = -1.88 + (12 + 0.5) * cw
    hy = -1.13 + (5 + 0.5) * rh
    hr = 0.175  # EXACT 0.35 m wide round through-hole visible from a rolling ball!
    b.plate_with_round_hole("oak_dark", W, H, 0.06, hole_r=hr, hole_xy=(hx, hy),
                            segs=36, rim_slot="brass_aged", flat_wave_normals=True, uv_scale=0.55)
    # Heavy outer timber frame (non-overlapping corners — zero Z-fighting!)
    for sy in (-H * 0.5, H * 0.5):
        b.box("oak_wood", (W + 0.14, 0.10, 0.16), (0.0, sy, 0.03), ch=0.01)
    for sx in (-W * 0.5, W * 0.5):
        b.box("oak_wood", (0.10, H - 0.10, 0.16), (sx, 0.0, 0.03), ch=0.01)

    # 20 columns x 10 rows = 200 cards; neighbouring cards cut by the EXACT same 0.35 m circle!
    for r in range(rows):
        py = -1.13 + (r + 0.5) * rh
        for c in range(cols):
            px = -1.88 + (c + 0.5) * cw
            w_c, h_c = cw * 0.80, rh * 0.76
            slot = "card_stock" if (sc.hn(31 + r, c) > 0.12) else "butcher_paper"
            _add_clipped_card(b, slot, px - w_c * 0.5, px + w_c * 0.5,
                              py - h_c * 0.5, py + h_c * 0.5, 0.042, 0.009, hx, hy, hr)

    b.to_object(parent=root, image_map={"oak_wood": TEX_OAK, "oak_dark": TEX_OAK, "card_face": TEX_CARD}, uv_scale=0.55)
    print(f"BUDGET hole_card_wall near={sc.tri_count(root)}")
    if out_dir:
        sc.export_glb(root, os.path.join(out_dir, "hole_card_wall.glb"))
    return root


if __name__ == "__main__":
    odir = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else sc.OUT_DIR
    build_cage_floor(odir)
    build_sailcloth(odir)
    build_card_wall(odir)
