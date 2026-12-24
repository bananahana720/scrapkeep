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
                    b.swept_tube("twine_string", pts_seg, radius=0.018, segs=5)
                pts_seg = []
            else:
                pts_seg.append((sx, y, billow(sx, y) + 0.025))
        if len(pts_seg) >= 2:
            b.swept_tube("twine_string", pts_seg, radius=0.018, segs=5)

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
    b.swept_tube("twine_string", rope_pts, radius=0.055, segs=8, closed=True)

    # Neatly turned double-canvas hem collar around the 1.20 m round hole
    segs = 36
    hem_pts = [(hx + math.cos(k * math.tau / segs) * (hr + 0.018),
                hy + math.sin(k * math.tau / segs) * (hr + 0.018),
                billow(hx + math.cos(k * math.tau / segs) * (hr + 0.018),
                       hy + math.sin(k * math.tau / segs) * (hr + 0.018)))
               for k in range(segs)]
    b.swept_tube("twine_string", hem_pts, radius=0.052, segs=8, closed=True)

    # Four corner brass cringle rings
    for sx in (-5.65, 5.65):
        for sy in (-3.65, 3.65):
            bz = billow(sx, sy)
            b.cyl("brass_aged", (sx, sy, bz - 0.06), (sx, sy, bz + 0.06), 0.16, 0.16, segs=14)

    b.to_object(parent=root, image_map={"canvas_cloth": TEX_CANVAS}, uv_scale=0.55)
    print(f"BUDGET hole_sailcloth near={sc.tri_count(root)}")
    if out_dir:
        sc.export_glb(root, os.path.join(out_dir, "hole_sailcloth.glb"))
    return root


def _add_clipped_card(b, cb, slot, x0, x1, y0, y1, z, thick, hx, hy, hr):
    """Add a card clipped cleanly outside the circle (hx, hy, hr) so light pours clean through!"""
    # Sample a compact 2D polygon by keeping rectangle corners outside the circle and arc pts where edges cross!
    def inside(x, y):
        return (x - hx) ** 2 + (y - hy) ** 2 < (hr - 1e-4) ** 2

    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    n_in = sum(1 for cx, cy in corners if inside(cx, cy))
    if n_in == 4:
        return  # completely removed by hole!
    if n_in == 0:
        # Check if circle center falls inside card edges; if not, full untouched card
        cx_c, cy_c = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        if (abs(hx - cx_c) > (x1 - x0) * 0.5 + hr) or (abs(hy - cy_c) > (y1 - y0) * 0.5 + hr):
            b.box(slot, (x1 - x0, y1 - y0, thick), (cx_c, cy_c, z))
            if slot == "card_stock":
                cb.uv_quad("card_face", (x1 - x0) - 0.004, (y1 - y0) - 0.004, (cx_c, cy_c, z + thick * 0.5 + 0.0008))
            return

    # Clipped card: subdivide into 6x6 mini-grid of quads, keeping cells outside hr and snapping boundary verts onto circle!
    nx, ny = 6, 6
    dx, dy = (x1 - x0) / nx, (y1 - y0) / ny
    ht = thick * 0.5
    verts = {}
    kept = []
    for i in range(nx):
        for j in range(ny):
            mx = x0 + (i + 0.5) * dx
            my = y0 + (j + 0.5) * dy
            if math.hypot(mx - hx, my - hy) >= hr * 0.99:
                kept.append((i, j))
    if not kept:
        return
    kept_set = set(kept)

    def get_v(i, j):
        if (i, j) in verts:
            return verts[(i, j)]
        px, py = x0 + i * dx, y0 + j * dy
        if math.hypot(px - hx, py - hy) < hr * 1.01:
            vx, vy = px - hx, py - hy
            vl = max(1e-6, math.hypot(vx, vy))
            px, py = hx + vx / vl * hr, hy + vy / vl * hr
        vf = b.bm.verts.new(sc.g(px, py, z + ht))
        vb = b.bm.verts.new(sc.g(px, py, z - ht))
        verts[(i, j)] = (vf, vb)
        return (vf, vb)

    f_main = []
    edges = {}
    for i, j in kept:
        vf00, vb00 = get_v(i, j)
        vf10, vb10 = get_v(i + 1, j)
        vf11, vb11 = get_v(i + 1, j + 1)
        vf01, vb01 = get_v(i, j + 1)
        f_main.append(b.bm.faces.new((vf00, vf10, vf11, vf01)))
        f_main.append(b.bm.faces.new((vb01, vb11, vb10, vb00)))
        for ea, eb in (((i, j), (i + 1, j)), ((i + 1, j), (i + 1, j + 1)),
                       ((i + 1, j + 1), (i, j + 1)), ((i, j + 1), (i, j))):
            key = (min(ea, eb), max(ea, eb))
            edges[key] = edges.get(key, []) + [(ea, eb)]
    for key, uses in edges.items():
        if len(uses) != 1:
            continue
        ea, eb = uses[0]
        fa, ba = verts[ea]
        fb, bb = verts[eb]
        f_main.append(b.bm.faces.new((fb, fa, ba, bb)))
    b._paint(f_main, slot, (0.10, 0.0, 0.12))


def build_card_wall(out_dir=None):
    sc.reset()
    root = sc.make_root("hole_card_wall")
    b = sc.Builder("hole_card_wall_body", (0.0, 0.0, 0.0))
    cb = sc.Builder("hole_card_faces", (0.0, 0.0, 0.0))

    W, H = 4.0, 2.5
    cols, rows = 20, 10
    cw, rh = 3.76 / cols, 2.26 / rows
    hx = -1.88 + (12 + 0.5) * cw
    hy = -1.13 + (5 + 0.5) * rh
    hr = 0.175  # EXACT 0.35 m wide round through-hole visible from a rolling ball!
    b.plate_with_round_hole("oak_dark", W, H, 0.06, hole_r=hr, hole_xy=(hx, hy),
                            segs=36, rim_slot="brass_aged", rings=2, uv_scale=0.55)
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
            _add_clipped_card(b, cb, slot, px - w_c * 0.5, px + w_c * 0.5,
                              py - h_c * 0.5, py + h_c * 0.5, 0.042, 0.009, hx, hy, hr)

    b.to_object(parent=root, image_map={"oak_wood": TEX_OAK, "oak_dark": TEX_OAK}, uv_scale=0.55)
    cb.to_object(parent=root, image_map={"card_face": TEX_CARD})
    print(f"BUDGET hole_card_wall near={sc.tri_count(root)}")
    if out_dir:
        sc.export_glb(root, os.path.join(out_dir, "hole_card_wall.glb"))
    return root


if __name__ == "__main__":
    odir = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else sc.OUT_DIR
    build_cage_floor(odir)
    build_sailcloth(odir)
    build_card_wall(odir)
