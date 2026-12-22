"""Camp part 11: board_frame — slate-black control-house steel door hung from two rails.

Spec (camp-parts-list.md):
  Size: 4.6 x 4.4 x 1.2   ~3,500 tris
  Empties: paper_01..paper_06, lamp.
  Node: paper (one sheet with a bent corner, ~40 triangles). No readable words.
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402


def _build_paper_sheet(name, origin, lod):
    """One pinned order sheet with a softly bent lower-right corner (~40 tris)."""
    sh = pk.CampPart(name)
    w, h = 0.56, 0.72
    nx, nz = (3, 3) if lod == 0 else ((2, 2) if lod == 1 else (1, 1))
    thick = 0.008
    fg, bg = [], []
    ox, oy, oz = origin
    for iz in range(nz + 1):
        vf = iz / nz
        z = oz - h * 0.5 + vf * h
        rf, rb = [], []
        for ix in range(nx + 1):
            uf = ix / nx
            x = ox - w * 0.5 + uf * w
            # Soft outward curl on the bottom-right corner (uf -> 1, vf -> 0).
            curl = -0.055 * (max(0.0, uf - 0.35) / 0.65) ** 1.6 * (max(0.0, 0.65 - vf) / 0.65) ** 1.6
            rf.append(sh.bm.verts.new(Vector((x, oy + curl - thick * 0.5, z))))
            rb.append(sh.bm.verts.new(Vector((x, oy + curl + thick * 0.5, z))))
        fg.append(rf)
        bg.append(rb)
    faces = []
    for iz in range(nz):
        for ix in range(nx):
            faces.append(sh.bm.faces.new((fg[iz][ix], fg[iz][ix + 1], fg[iz + 1][ix + 1], fg[iz + 1][ix])))
            faces.append(sh.bm.faces.new((bg[iz][ix], bg[iz + 1][ix], bg[iz + 1][ix + 1], bg[iz][ix + 1])))
    for ix in range(nx):
        faces.append(sh.bm.faces.new((fg[0][ix], bg[0][ix], bg[0][ix + 1], fg[0][ix + 1])))
        faces.append(sh.bm.faces.new((fg[nz][ix], fg[nz][ix + 1], bg[nz][ix + 1], bg[nz][ix])))
    for iz in range(nz):
        faces.append(sh.bm.faces.new((fg[iz][0], fg[iz + 1][0], bg[iz + 1][0], bg[iz][0])))
        faces.append(sh.bm.faces.new((fg[iz][nx], bg[iz][nx], bg[iz + 1][nx], fg[iz + 1][nx])))
    sh.paint(faces, "camp_canvas", (0.14, 0.0, 0.06))
    return sh


def build_board_frame(lod=0):
    pk.reset_scene()
    p = pk.CampPart("board_frame")
    w = 4.6
    h = 4.4
    z_bot = -0.30

    # Two heavy steel H-section side posts buried to z = -0.30 with small concrete footing pads.
    for side in (-1.0, 1.0):
        px = side * (w * 0.5 - 0.24)
        p.box("camp_concrete", (0.64, 0.84, 0.62), loc=(px, 0.0, 0.01), rgb=(0.78, 0.0, 0.16), bevel=0.03 if lod == 0 else 0.0)
        post_h = h - z_bot
        p.box("camp_iron", (0.18, 0.24, post_h), loc=(px, 0.0, z_bot + post_h * 0.5), rgb=(0.24, 0.0, 0.44))
        # Diagonal back knee braces stabilizing tall board frame against wind.
        p.beam("camp_iron", (px, 0.10, 2.25), (px, 0.96, -0.25), 0.10, 0.10, rgb=(0.28, 0.0, 0.50))
        p.box("camp_concrete", (0.42, 0.42, 0.36), loc=(px, 0.96, -0.12), rgb=(0.82, 0.0, 0.15))

    # Top and bottom sliding barn-door tracks (real steel channel rails!).
    p.box("camp_iron", (w, 0.22, 0.16), loc=(0.0, -0.16, 3.82), rgb=(0.14, 0.0, 0.42))
    p.box("camp_iron", (w, 0.22, 0.16), loc=(0.0, 0.0, 0.72), rgb=(0.32, 0.0, 0.48))
    p.box("camp_iron", (w - 0.12, 0.14, 0.12), loc=(0.0, 0.0, h - 0.12), rgb=(0.16, 0.0, 0.46))

    # Salvaged control-house steel door slab (slate-black dark iron, heavy riveted frame).
    door_w, door_h = 3.86, 2.86
    door_cz = 2.28
    door_y = -0.02
    p.box("camp_iron", (door_w, 0.095, door_h), loc=(0.0, door_y, door_cz), rgb=(0.08, 0.0, 0.62))
    # Border flange frame around all 4 edges of the control-house door (3 mats: iron, concrete, canvas).
    for sy in (-1.0, 1.0):
        p.box("camp_iron", (door_w + 0.06, 0.13, 0.12), loc=(0.0, door_y, door_cz + sy * (door_h * 0.5)), rgb=(0.16, 0.0, 0.48))
    for sx in (-1.0, 1.0):
        p.box("camp_iron", (0.12, 0.13, door_h + 0.06), loc=(sx * (door_w * 0.5), door_y, door_cz), rgb=(0.16, 0.0, 0.48))
    # Old vertical center stiffener strip + leftover handle bar with welded standoffs!
    p.box("camp_iron", (0.09, 0.12, door_h - 0.12), loc=(0.0, door_y, door_cz), rgb=(0.12, 0.0, 0.52))
    p.rod("camp_iron", (door_w * 0.42, door_y - 0.10, door_cz - 0.25), (door_w * 0.42, door_y - 0.10, door_cz + 0.25), 0.018, segs=6 if lod == 0 else 4, rgb=(0.02, 0.0, 0.14))
    p.rod("camp_iron", (door_w * 0.42, door_y - 0.03, door_cz - 0.22), (door_w * 0.42, door_y - 0.10, door_cz - 0.22), 0.016, segs=5, rgb=(0.04, 0.0, 0.22))
    p.rod("camp_iron", (door_w * 0.42, door_y - 0.03, door_cz + 0.22), (door_w * 0.42, door_y - 0.10, door_cz + 0.22), 0.016, segs=5, rgb=(0.04, 0.0, 0.22))

    # Two wheeled hanger trolley straps suspending the door from the top rail!
    for hx in (-1.38, 1.38):
        p.box("camp_iron", (0.18, 0.08, 0.36), loc=(hx, -0.14, 3.68), rgb=(0.12, 0.0, 0.48))
        p.cyl("camp_iron", 0.11, 0.11, 0.08, segs=12 if lod == 0 else 6, loc=(hx, -0.16, 3.88), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.08, 0.0, 0.44))
        p.cyl("camp_iron", 0.032, 0.032, 0.14, segs=6, loc=(hx, -0.16, 3.88), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.04, 0.0, 0.18))

    # Small angled rain hood above the board + gooseneck work lamp bracket.
    p.box("camp_iron", (w - 0.16, 0.72, 0.06), loc=(0.0, -0.34, 4.18), rot=(0.24, 0.0, 0.0), rgb=(0.18, 0.0, 0.46))
    p.rod("camp_iron", (0.0, -0.08, 4.22), (0.0, -0.78, 4.16), 0.024, segs=6 if lod == 0 else 4, rgb=(0.10, 0.0, 0.42))
    p.cyl("camp_iron", 0.18, 0.08, 0.16, segs=10 if lod == 0 else 6, loc=(0.0, -0.78, 4.06), rgb=(0.06, 0.0, 0.46))

    if lod == 0:
        for rx_i in range(10):
            rx = -1.78 + rx_i * (3.56 / 9.0)
            p.rivet("camp_iron", (rx, door_y - 0.068, door_cz + door_h * 0.5), (0.0, -1.0, 0.0), r=0.018, h=0.013, segs=5, rgb=(0.08, 0.0, 0.62))
            p.rivet("camp_iron", (rx, door_y - 0.068, door_cz - door_h * 0.5), (0.0, -1.0, 0.0), r=0.018, h=0.013, segs=5, rgb=(0.08, 0.0, 0.62))

    p.paint_fn(lambda co, n, slot, cur: (
        max(cur[0], max(0.0, min(1.0, (0.42 - co.z) / 0.45)) * 0.78),
        cur[1],
        cur[2],
    ))
    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # Required node: `paper` (one pinned order sheet with bent corner, positioned at paper_01).
    paper_locs = [
        (-1.18, door_y - 0.062, 2.86),
        ( 0.00, door_y - 0.062, 2.86),
        ( 1.18, door_y - 0.062, 2.86),
        (-1.18, door_y - 0.062, 1.76),
        ( 0.00, door_y - 0.062, 1.76),
        ( 1.18, door_y - 0.062, 1.76),
    ]
    sh = _build_paper_sheet("paper", paper_locs[0], lod)
    sh.to_object(origin=paper_locs[0], parent=root)

    for i, loc in enumerate(paper_locs):
        pk.add_empty(f"paper_{i + 1:02d}", loc=loc, rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("lamp", loc=(0.0, -0.78, 3.94), rot=(math.pi * 0.35, 0.0, 0.0), parent=root)

    if lod == 0:
        pk.add_colonly_box("board_frame-colonly", (w, 0.60, h), loc=(0.0, 0.0, h * 0.5), parent=root)
    return root


def main():
    out_dir, _ = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for lod, suf in ((0, ""), (1, "_lod1"), (2, "_lod2")):
        root = build_board_frame(lod)
        path = os.path.join(out_dir, f"board_frame{suf}.glb")
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)


if __name__ == "__main__":
    main()
