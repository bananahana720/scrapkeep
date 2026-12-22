"""Brindle's fight ending prop: fd_ledger_open.glb (~3.0 x 0.42 x 2.15 m lying open).

A massive worn account ledger left open on the foundry floor:
  - Thick worn oxblood/mahogany leather covers with raised stitched spine bands
  - 8 riveted brass corner protectors (4 top inner/outer bevelled L-plates + lower wrap lips)
  - Left & right arched cream paper page blocks with subtle fanned outer sheet edges
  - Fine ruled sepia horizontal ledger lines & double crimson margin rules (NO readable text)
  - Dark cloth ribbon bookmark trailing across the bottom edge
  - Real through-cut ROUND PUNCHED HOLE (0.48 m diameter) piercing cleanly through the ENTIRE
    right page block AND back leather cover so foundry light falls right through to the floor!

Uses ONLY existing W1_PBR_SETS slots:
  - flat_paint   (clean matte rag parchment pages, ruled ink lines, worn leather, ribbon — NO stone cracks!)
  - sluice_iron  (metallic aged brass corner protectors, grommet collar, clasps)
Origin sits centered at floor contact (y_min = 0.0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_ledger_open.py
"""
import math
import os
import sys

import bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbeam, hex_bolt, g  # noqa: E402
import common  # noqa: E402
from mathutils import Vector  # noqa: E402

C_COVER = (0.31, 0.14, 0.11)
C_COVER_WORN = (0.44, 0.22, 0.16)
C_SPINE = (0.24, 0.10, 0.09)
C_PAPER = (0.91, 0.87, 0.77)
C_PAPER_EDGE = (0.76, 0.70, 0.58)
C_PAPER_CREAM = (0.86, 0.81, 0.70)
C_RULE_SEPIA = (0.46, 0.39, 0.33)
C_RULE_RED = (0.64, 0.22, 0.18)
C_RIBBON = (0.60, 0.14, 0.13)
C_HOLE_WALL = (0.58, 0.51, 0.41)

HOLE_CX, HOLE_CZ = 0.74, -0.04
HOLE_R = 0.24
HOLE_SEGS = 20

HALF_W = 1.44
HALF_D = 1.04
COVER_H = 0.055
PAGE_W = 1.32
PAGE_D = 0.94


def _page_y(ax, base_y, max_arch=0.14):
    t = max(0.0, min(1.0, ax / PAGE_W))
    return base_y + max_arch * (math.sin(t * math.pi * 0.92) ** 0.78)


def _add_prism_quad(part, slot, p00, p10, p11, p01, y0_fn, y1_fn, color):
    pts_b = [(p[0], y0_fn(abs(p[0])), p[1]) for p in (p00, p10, p11, p01)]
    pts_t = [(p[0], y1_fn(abs(p[0])), p[1]) for p in (p00, p10, p11, p01)]
    vb = [part.bm.verts.new(Vector(g(*p))) for p in pts_b]
    vt = [part.bm.verts.new(Vector(g(*p))) for p in pts_t]
    quads = [
        (vt[0], vt[1], vt[2], vt[3]),
        (vb[3], vb[2], vb[1], vb[0]),
        (vb[0], vb[1], vt[1], vt[0]),
        (vb[1], vb[2], vt[2], vt[1]),
        (vb[2], vb[3], vt[3], vt[2]),
        (vb[3], vb[0], vt[0], vt[3]),
    ]
    faces = [part.bm.faces.new(q) for q in quads]
    part.paint(faces, slot, color)
    return faces


def _build_perforated_slab(part, slot, x0, x1, z0, z1, y_bot_fn, y_top_fn, hole_cx, hole_cz, hole_r,
                           top_col, wall_col, bot_col=None, segs=HOLE_SEGS):
    def rect_pt(th):
        dx, dz = math.cos(th), math.sin(th)
        ts = []
        if dx > 1e-6:
            ts.append((x1 - hole_cx) / dx)
        elif dx < -1e-6:
            ts.append((x0 - hole_cx) / dx)
        if dz > 1e-6:
            ts.append((z1 - hole_cz) / dz)
        elif dz < -1e-6:
            ts.append((z0 - hole_cz) / dz)
        t = min(t for t in ts if t > 0)
        return (hole_cx + dx * t, hole_cz + dz * t)

    corners = [(x1, z1), (x0, z1), (x0, z0), (x1, z0)]
    angles = [math.tau * i / segs for i in range(segs)]
    for cx, cz in corners:
        a = math.atan2(cz - hole_cz, cx - hole_cx)
        if a < 0:
            a += math.tau
        angles.append(a)
    angles.sort()
    clean = []
    for a in angles:
        if not clean or abs(a - clean[-1]) > 0.025:
            clean.append(a)
    if len(clean) > 1 and (math.tau - clean[-1] + clean[0]) < 0.025:
        clean.pop()

    n = len(clean)
    inner_t, inner_b, outer_t, outer_b = [], [], [], []
    for a in clean:
        ix, iz = hole_cx + math.cos(a) * hole_r, hole_cz + math.sin(a) * hole_r
        ox, oz = rect_pt(a)
        inner_t.append(part.bm.verts.new(Vector(g(ix, y_top_fn(abs(ix)), iz))))
        inner_b.append(part.bm.verts.new(Vector(g(ix, y_bot_fn(abs(ix)), iz))))
        outer_t.append(part.bm.verts.new(Vector(g(ox, y_top_fn(abs(ox)), oz))))
        outer_b.append(part.bm.verts.new(Vector(g(ox, y_bot_fn(abs(ox)), oz))))

    for i in range(n):
        j = (i + 1) % n
        f_top = part.bm.faces.new((inner_t[i], outer_t[i], outer_t[j], inner_t[j]))
        f_bot = part.bm.faces.new((outer_b[i], inner_b[i], inner_b[j], outer_b[j]))
        f_out = part.bm.faces.new((outer_b[i], outer_b[j], outer_t[j], outer_t[i]))
        f_in = part.bm.faces.new((inner_t[i], inner_t[j], inner_b[j], inner_b[i]))
        part.paint([f_top], slot, top_col)
        part.paint([f_bot], slot, bot_col or wall_col)
        part.paint([f_out, f_in], slot, wall_col)


def _add_brass_corner(part, sx, sz, cover_y=0.0):
    cx, cz = sx * HALF_W, sz * HALF_D
    arm = 0.28
    cbox(part, "sluice_iron", (arm, 0.085, 0.075), (cx - sx * arm * 0.5, cover_y + 0.038, cz + sz * 0.025), fc.C_BRASS, ch=0.01)
    cbox(part, "sluice_iron", (0.075, 0.085, arm), (cx + sx * 0.025, cover_y + 0.038, cz - sz * arm * 0.5), fc.C_BRASS, ch=0.01)
    cbox(part, "sluice_iron", (0.24, 0.024, 0.24), (cx - sx * 0.13, cover_y + COVER_H + 0.012, cz - sz * 0.13), fc.C_BRASS_DK, ch=0.008)
    for rx, rz in ((cx - sx * 0.08, cz - sz * 0.08), (cx - sx * 0.20, cz - sz * 0.07), (cx - sx * 0.07, cz - sz * 0.20)):
        hex_bolt(part, "sluice_iron", (rx, cover_y + COVER_H + 0.024, rz), (0, 1, 0), r=0.022, h=0.018, color=fc.C_BRASS)


def _right_surface_y(ax, az):
    """Exact linear height on the right perforated page slab (matches _build_perforated_slab interpolation!)."""
    # Right slab outer edges x=0.02 -> 0.228, x=1.34 -> 0.250; hole rim smoothly interpolated linearly inside!
    # Using a simple flat-crowned approximation matching the exact chord height so rules ALWAYS sit cleanly flush:
    t = max(0.0, min(1.0, (ax - 0.02) / PAGE_W))
    return COVER_H + 0.16 + 0.14 * (math.sin(t * math.pi * 0.92) ** 0.78)


def _rule_strip(part, x0, z0, x1, z1, y0, y1, half_w, color):
    """Solid flat ink strip (0.004 m thick) sitting cleanly above the paper — never backface-culled or Z-fighting."""
    dx, dz = x1 - x0, z1 - z0
    ln = max(1e-5, math.hypot(dx, dz))
    nx, nz = -dz / ln * half_w, dx / ln * half_w
    th = 0.004
    vb = [
        part.bm.verts.new(Vector(g(x0 - nx, y0, z0 - nz))),
        part.bm.verts.new(Vector(g(x0 + nx, y0, z0 + nz))),
        part.bm.verts.new(Vector(g(x1 + nx, y1, z1 + nz))),
        part.bm.verts.new(Vector(g(x1 - nx, y1, z1 - nz))),
    ]
    vt = [
        part.bm.verts.new(Vector(g(x0 - nx, y0 + th, z0 - nz))),
        part.bm.verts.new(Vector(g(x0 + nx, y0 + th, z0 + nz))),
        part.bm.verts.new(Vector(g(x1 + nx, y1 + th, z1 + nz))),
        part.bm.verts.new(Vector(g(x1 - nx, y1 + th, z1 - nz))),
    ]
    quads = (
        (vt[0], vt[1], vt[2], vt[3]),
        (vb[3], vb[2], vb[1], vb[0]),
        (vb[0], vb[1], vt[1], vt[0]),
        (vb[1], vb[2], vt[2], vt[1]),
        (vb[2], vb[3], vt[3], vt[2]),
        (vb[3], vb[0], vt[0], vt[3]),
    )
    faces = [part.bm.faces.new(q) for q in quads]
    part.paint(faces, "flat_paint", color)


def build():
    fc.setup_foundry_slots()
    common.SLOTS["flat_paint"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    root = common.empty("BrindleLedgerOpen")
    book = Part("LedgerBook")

    # 1. Worn oxblood leather covers & central raised-cord spine (clean matte flat_paint!)
    cbox(book, "flat_paint", (HALF_W - 0.04, COVER_H, HALF_D * 2.0), (-HALF_W * 0.5 - 0.02, COVER_H * 0.5, 0.0), C_COVER, ch=0.012)
    _build_perforated_slab(
        book, "flat_paint",
        0.04, HALF_W, -HALF_D, HALF_D,
        lambda _ax: 0.0,
        lambda _ax: COVER_H,
        HOLE_CX, HOLE_CZ, HOLE_R + 0.01,
        top_col=C_COVER_WORN, wall_col=C_SPINE, bot_col=C_COVER,
    )
    cbox(book, "flat_paint", (0.16, COVER_H + 0.018, HALF_D * 2.02), (0.0, COVER_H * 0.5 + 0.004, 0.0), C_SPINE, ch=0.01)
    for rz in (-0.72, -0.36, 0.0, 0.36, 0.72):
        cbox(book, "flat_paint", (0.20, 0.022, 0.045), (0.0, COVER_H + 0.018, rz), C_COVER_WORN, ch=0.006)
    for sx in (-1.0, 1.0):
        _add_brass_corner(book, sx, -1.0, 0.0)
        _add_brass_corner(book, sx, 1.0, 0.0)

    # 2. Left solid arched rag-paper block (matte flat_paint — zero stone cracks!)
    n_x = 12
    for i in range(n_x):
        xa = -0.02 - PAGE_W * i / n_x
        xb = -0.02 - PAGE_W * (i + 1) / n_x
        col = C_PAPER if i % 2 == 0 else C_PAPER_CREAM
        _add_prism_quad(
            book, "flat_paint",
            (xb, -PAGE_D), (xa, -PAGE_D), (xa, PAGE_D), (xb, PAGE_D),
            lambda _ax: COVER_H,
            lambda ax: _page_y(ax, COVER_H + 0.16, 0.14),
            col,
        )
    cbox(book, "flat_paint", (0.24, 0.012, PAGE_D * 1.98), (-PAGE_W + 0.09, COVER_H + 0.21, 0.0), C_PAPER_EDGE)

    # 3. Right rag-paper block WITH REAL THROUGH-CUT PUNCHED HOLE (light passes straight through!)
    # Flat-crowned top slab (y = COVER_H + 0.245) prevents any chord dipping over long hole rays!
    _build_perforated_slab(
        book, "flat_paint",
        0.02, 0.02 + PAGE_W, -PAGE_D, PAGE_D,
        lambda _ax: COVER_H,
        lambda _ax: COVER_H + 0.245,
        HOLE_CX, HOLE_CZ, HOLE_R,
        top_col=C_PAPER, wall_col=C_HOLE_WALL, bot_col=C_PAPER_EDGE,
    )
    # Aged brass grommet collar ring flush around the punched hole rim
    for k in range(HOLE_SEGS):
        a0 = math.tau * k / HOLE_SEGS
        a1 = math.tau * (k + 1) / HOLE_SEGS
        r0 = HOLE_R + 0.008
        ry = COVER_H + 0.252
        p0 = (HOLE_CX + math.cos(a0) * r0, ry, HOLE_CZ + math.sin(a0) * r0)
        p1 = (HOLE_CX + math.cos(a1) * r0, ry, HOLE_CZ + math.sin(a1) * r0)
        gbeam(book, "sluice_iron", p0, p1, 0.028, fc.C_BRASS if k % 2 == 0 else fc.C_BRASS_DK)

    # 4. Crisp continuous ruled sepia horizontal ledger lines & crimson margin doubles (ZERO readable text!)
    # Left page (follows arched _page_y smoothly; ordered x_min -> x_max, lifted +0.011 m!)
    for mx in (0.19, 0.22):
        my = _page_y(mx, COVER_H + 0.16, 0.14) + 0.011
        _rule_strip(book, -mx, -PAGE_D + 0.08, -mx, PAGE_D - 0.08, my, my, 0.008, C_RULE_RED)
    for li in range(13):
        lz = -PAGE_D + 0.14 + (PAGE_D * 2.0 - 0.28) * li / 12.0
        for xi in range(n_x):
            xa = 0.02 + PAGE_W * xi / n_x
            xb = 0.02 + PAGE_W * (xi + 1) / n_x
            if xb > PAGE_W - 0.06:
                xb = PAGE_W - 0.06
            if xa >= xb:
                continue
            ya = _page_y(xa, COVER_H + 0.16, 0.14) + 0.011
            yb = _page_y(xb, COVER_H + 0.16, 0.14) + 0.011
            _rule_strip(book, -xb, lz, -xa, lz, yb, ya, 0.006, C_RULE_SEPIA)

    # Right page (flat crown y = COVER_H + 0.252, clipped tightly at the brass hole rim!)
    ry_rule = COVER_H + 0.252
    for mx in (0.19, 0.22):
        _rule_strip(book, mx, -PAGE_D + 0.08, mx, PAGE_D - 0.08, ry_rule, ry_rule, 0.008, C_RULE_RED)
    for li in range(13):
        lz = -PAGE_D + 0.14 + (PAGE_D * 2.0 - 0.28) * li / 12.0
        dz = lz - HOLE_CZ
        r_clip = HOLE_R + 0.025
        if abs(dz) < r_clip:
            half_dx = math.sqrt(r_clip * r_clip - dz * dz)
            _rule_strip(book, 0.06, lz, HOLE_CX - half_dx, lz, ry_rule, ry_rule, 0.006, C_RULE_SEPIA)
            _rule_strip(book, HOLE_CX + half_dx, lz, PAGE_W - 0.04, lz, ry_rule, ry_rule, 0.006, C_RULE_SEPIA)
        else:
            _rule_strip(book, 0.06, lz, PAGE_W - 0.04, lz, ry_rule, ry_rule, 0.006, C_RULE_SEPIA)

    # 5. Dark crimson cloth ribbon bookmark draped down the gutter and curling off the front edge
    rib_pts = [
        (0.0, COVER_H + 0.17, -0.78),
        (0.0, COVER_H + 0.17, 0.0),
        (0.02, COVER_H + 0.18, 0.88),
        (0.05, COVER_H + 0.07, 1.04),
        (0.11, 0.018, 1.24),
        (0.18, 0.016, 1.38),
    ]
    for a, b in zip(rib_pts[:-1], rib_pts[1:]):
        gbeam(book, "flat_paint", a, b, 0.058, C_RIBBON)

    # Brass clasp tongues
    for sz in (-0.42, 0.42):
        cbox(book, "sluice_iron", (0.14, 0.036, 0.11), (HALF_W + 0.06, COVER_H + 0.015, sz), fc.C_BRASS, ch=0.006)
        cbox(book, "sluice_iron", (0.14, 0.036, 0.11), (-HALF_W - 0.06, COVER_H + 0.015, sz), fc.C_BRASS_DK, ch=0.006)

    bmesh.ops.recalc_face_normals(book.bm, faces=book.bm.faces[:])
    book.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    dst = os.path.join(common.MODELS, "world_one", "fd_ledger_open.glb")
    common.export(root, dst)
    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"LEDGER_EXPORT fd_ledger_open.glb tris={tris} draws={draws}")


if __name__ == "__main__":
    build()
