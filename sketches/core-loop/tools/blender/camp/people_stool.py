"""Camp people piece 4: low_stool.glb — the runner's low, wide stool nobody sits on yet.

Spec:
  Worn smooth, wide as a tortoise (~0.72 m W x 0.56 m D), EXACTLY 0.30 m high.
  Standalone GLB so Camp can stand it somewhere different each time.
Target: 300 to 2,000 triangles.
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


def build_low_stool():
    pk.reset_scene()
    p = pk.CampPart("low_stool")

    # Thick oval slab top worn smooth and gently dished from decades of sitting!
    top_z = 0.30
    slab_t = 0.075
    rx, ry = 0.36, 0.28
    segs = 20
    rings = 3

    top_rings, bot_rings = [], []
    for ir in range(rings + 1):
        rt = ir / rings
        # Gentle worn concave hollow in center (~1.6 cm deep) and softly rounded rim.
        dish = -0.016 * (1.0 - rt ** 2)
        lip = -0.012 * (max(0.0, rt - 0.80) / 0.20) ** 2
        row_t, row_b = [], []
        for k in range(segs):
            a = k * (2.0 * math.pi / segs)
            x = math.cos(a) * rx * rt
            y = math.sin(a) * ry * rt
            row_t.append(p.bm.verts.new(Vector((x, y, top_z + dish + lip))))
            row_b.append(p.bm.verts.new(Vector((x, y, top_z - slab_t - lip * 0.5))))
        top_rings.append(row_t)
        bot_rings.append(row_b)

    faces = []
    for ir in range(rings):
        for k in range(segs):
            kn = (k + 1) % segs
            faces.append(p.bm.faces.new((top_rings[ir][k], top_rings[ir + 1][k], top_rings[ir + 1][kn], top_rings[ir][kn])))
            faces.append(p.bm.faces.new((bot_rings[ir][k], bot_rings[ir][kn], bot_rings[ir + 1][kn], bot_rings[ir + 1][k])))
    for k in range(segs):
        kn = (k + 1) % segs
        faces.append(p.bm.faces.new((top_rings[rings][k], bot_rings[rings][k], bot_rings[rings][kn], top_rings[rings][kn])))
    p.paint(faces, "camp_timber", (0.04, 0.08, 0.12))

    # Four very short stubby flared pegged legs (reaching cleanly to z=0.0, -0.02 buried).
    for lx in (-0.21, 0.21):
        for ly in (-0.15, 0.15):
            top = (lx, ly, top_z - slab_t + 0.01)
            bot = (lx * 1.18, ly * 1.18, -0.02)
            p.rod("camp_timber", bot, top, 0.046, r2=0.056, segs=8, rgb=(0.45, 0.0, 0.20))
            # Through-tenon peg cap visible on the worn top surface!
            p.cyl("camp_brass", 0.018, 0.018, 0.012, segs=6, loc=(lx, ly, top_z - 0.008), rgb=(0.0, 0.0, 0.04))
            # Subtle brass foot ferrule worn bright from dusty ground.
            p.cyl("camp_brass", 0.049, 0.047, 0.032, segs=8, loc=(lx * 1.16, ly * 1.16, 0.012), rgb=(0.12, 0.0, 0.05))

    # Slight dusty gradient on lowest 0.10 m, clean smooth seat center.
    def paint_stool(co, n, slot, cur):
        r, g, b = cur
        if slot == "camp_timber":
            low = max(0.0, min(1.0, (0.12 - co.z) / 0.14))
            r = max(r, low * 0.65)
            # Gloss/oil sheen rubbed smooth in center of seat!
            if co.z > 0.26 and math.hypot(co.x / rx, co.y / ry) < 0.72:
                g = max(g, 0.32)
        return r, g, b

    p.paint_fn(paint_stool)
    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("low_stool-colonly", (0.72, 0.56, 0.30), loc=(0.0, 0.0, 0.15), parent=root)
    return root


def main():
    out_dir = pk.out_dir_from_argv(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    root = build_low_stool()
    path = os.path.join(out_dir, "low_stool.glb")
    vis_tris, _ = pk.export_camp_glb(root, path)
    pk.check_glb_color_attrs(path)
    pk.assert_tri_band(path, vis_tris, 300, 2000)


if __name__ == "__main__":
    main()
