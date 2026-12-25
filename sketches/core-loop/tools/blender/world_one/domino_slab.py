"""World 1 Flume concrete domino slabs, number decals 1..9, fallen slab, and wedge.

Pieces:
  - domino_slab.glb        : 12 x 50 x 4 m upright poured-lift concrete pier (5 seams), iron straps,
                             rusted service ladder on +X edge, beam seat notch at top, undercut/wedged foot.
                             Origin at tipping foot edge (0, 0, 0); stands in z in [0, 4], y in [0, 50].
                             Rotating -90 deg around +X tips the top straight toward -Z!
  - domino_num_{1..9}.glb  : Painted number plates (1..9), flat on both faces below the break
                             so one slab serves all nine! (Tiny <= 260 tris, 1 draw `warning_paint`).
                             Place at (0, 0, 0) matching parent domino_slab (face sits flush at z = 4.04).
  - domino_slab_fallen.glb : Same origin & axis, already tipped onto its side (y in [0, 4], z in [0, -34])
                             with its top ~12 m third broken off ahead (z in [-35.2, -47.2]), bent rebar
                             emerging from the break, and flat driveable concrete road on y = 4.0.
  - domino_wedge.glb       : 3 x 4 x 4 m oak & iron wedge with bright warning flag (origin on ground y=0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/domino_slab.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbox, gcyl, gbeam, hn  # noqa: E402
import common  # noqa: E402


# Bold geometric 5-segment grid glyph strokes in normalized (u, v) in [-1, 1] x [-1, 1]
# Each stroke is (x0, y0, x1, y1) mapped onto a huge legible stencil face (6.4 m wide x 9.6 m tall!)
_GLYPHS = {
    1: [(-0.08, -0.92, -0.08, 0.92), (-0.42, 0.56, -0.04, 0.92), (-0.50, -0.92, 0.42, -0.92)],
    2: [(-0.62, 0.88, 0.62, 0.88), (0.62, 0.92, 0.62, 0.05), (-0.62, 0.05, 0.62, 0.05), (-0.62, 0.08, -0.62, -0.92), (-0.62, -0.88, 0.66, -0.88)],
    3: [(-0.62, 0.88, 0.62, 0.88), (0.62, 0.92, 0.62, -0.92), (-0.48, 0.02, 0.62, 0.02), (-0.62, -0.88, 0.62, -0.88)],
    4: [(-0.62, 0.92, -0.62, -0.04), (-0.66, -0.02, 0.68, -0.02), (0.34, 0.92, 0.34, -0.92)],
    5: [(0.62, 0.88, -0.62, 0.88), (-0.62, 0.92, -0.62, 0.04), (-0.62, 0.04, 0.62, 0.04), (0.62, 0.08, 0.62, -0.92), (-0.62, -0.88, 0.62, -0.88)],
    6: [(0.58, 0.88, -0.62, 0.88), (-0.62, 0.92, -0.62, -0.92), (-0.62, -0.88, 0.62, -0.88), (0.62, -0.92, 0.62, 0.02), (-0.62, 0.02, 0.62, 0.02)],
    7: [(-0.66, 0.88, 0.66, 0.88), (0.62, 0.92, -0.22, -0.92)],
    8: [(-0.62, 0.88, 0.62, 0.88), (-0.62, 0.92, -0.62, -0.92), (0.62, 0.92, 0.62, -0.92), (-0.62, 0.02, 0.62, 0.02), (-0.62, -0.88, 0.62, -0.88)],
    9: [(-0.62, 0.88, 0.62, 0.88), (-0.62, 0.92, -0.62, 0.02), (0.62, 0.92, 0.62, -0.92), (-0.62, 0.02, 0.62, 0.02), (-0.62, -0.88, 0.58, -0.88)],
}


def build_domino_slab():
    fl.setup_flume_slots()
    root = common.empty("DominoSlab")
    conc = Part("SlabConcrete")
    iron = Part("SlabIron")

    # Five poured concrete lifts stacked y=0..50 m (origin at front tipping edge (0,0,0), slab in z=[0, 4])
    # Slight recessed step chamfer at each horizontal lift seam so light rakes cleanly across all 5 bands
    lifts = [
        (0.0, 10.0, 11.4, 3.35),   # slightly undercut foot at bottom!
        (10.0, 20.0, 12.0, 4.00),
        (20.0, 30.0, 12.0, 4.00),
        (30.0, 40.0, 12.0, 4.00),
        (40.0, 48.2, 12.0, 4.00),
    ]
    for idx, (y0, y1, w, d) in enumerate(lifts):
        h = y1 - y0
        cz = 2.0
        col = fl.C_CONC_WET if idx == 0 else (fl.C_CONC_DK if idx % 2 == 1 else fl.C_CONC)
        # Main lift pour
        cbox(conc, "concrete", (w, h - 0.18, d), (0.0, y0 + (h - 0.18) * 0.5 + 0.09, cz), col, ch=0.08)
        # Recessed dark lift seam lip between pours
        if idx > 0:
            cbox(conc, "concrete", (w - 0.24, 0.28, d - 0.22), (0.0, y0, cz), fl.C_CONC_WET, ch=0.02)

    # Sloped undercut wedge pocket on the -Z front falling foot face (shows why a wedge holds it up)
    cbox(conc, "concrete", (11.2, 1.85, 3.60), (0.0, 1.05, 1.90), fl.C_CONC_DK, ch=0.05)

    # Top beam seat shoulders (twin concrete cheek corbels cradling the old trough beam seat at y=48..50 m)
    for sx in (-1.0, 1.0):
        cbox(conc, "concrete", (2.6, 1.95, 4.02), (sx * 4.70, 49.02, 2.0), fl.C_CONC, ch=0.08)
    # Recessed saddle bed in the middle
    cbox(conc, "concrete", (7.0, 0.90, 4.02), (0.0, 48.50, 2.0), fl.C_CONC_DK, ch=0.05)

    # Heavy bolted iron waist straps wrapping around lift seams at y = 10, 20, 30, 40 m
    for ly in (10.0, 20.0, 30.0, 40.0):
        cbox(iron, "sluice_iron", (12.26, 0.62, 4.26), (0.0, ly, 2.0), fl.C_IRON_DK if ly in (10.0, 30.0) else fl.C_RUST, ch=0.03)
    # Iron corner shoe plates at the tipping foot edge
    for sx in (-1.0, 1.0):
        cbox(iron, "sluice_iron", (1.85, 1.40, 0.85), (sx * 5.0, 0.70, 0.35), fl.C_IRON_DK, ch=0.03)

    # Rusted inspection ladder running up the +X outer edge (from y=3.0 to y=47.5 m)
    lx = 6.32
    for dz in (-0.34, 0.34):
        cbox(iron, "sluice_iron", (0.12, 44.5, 0.12), (lx, 25.25, 2.0 + dz), fl.C_RUST, ch=0.015)
    # Standoff wall brackets tying ladder rails solidly into concrete wall
    for by in (4.0, 10.0, 16.0, 22.0, 28.0, 34.0, 40.0, 46.0):
        for dz in (-0.34, 0.34):
            cbox(iron, "sluice_iron", (0.58, 0.14, 0.14), (6.08, by, 2.0 + dz), fl.C_IRON_DK, ch=0.012)
    # Ladder rungs every 1.4 m (clean, readable silhouette from 30 m)
    ry = 3.6
    while ry < 47.0:
        cbox(iron, "sluice_iron", (0.10, 0.10, 0.74), (lx + 0.04, ry, 2.0), fl.C_IRON_DK if int(ry) % 2 == 0 else fl.C_RUST, ch=0.01)
        ry += 1.4

    fl.finish_flume(conc, (0.0, 0.0, 0.0), parent=root, wet_y=8.0, crust=0.18)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=6.0, crust=0.0)
    fl.export_flume(root, "domino_slab", max_tris=5000, max_draws=2)


def build_domino_numbers():
    """Nine painted number plates (1..9), flat on the slab's two faces. A plate sits on the unbroken part, between
    the straps at 20 and 30 m, so it lies on stone when the slab is down; nothing of it is 0.2 m off the face."""
    for num in range(1, 10):
        fl.setup_flume_slots()
        root = common.empty(f"DominoNum{num}")
        paint = Part("NumberDecal")
        cy = 25.0
        half_w = 2.2
        half_h = 3.5
        for sz_face, fz in ((1.0, 4.08), (-1.0, -0.08)):
            # Dark frame plate for a crisp number against pale stone
            cbox(paint, "warning_paint", (6.4, 9.0, 0.16), (0.0, cy, fz - sz_face * 0.06), (0.16, 0.15, 0.14), ch=0.02)
            # Cream stencil strokes, squashed flat against the plate
            first = len(paint.bm.verts)
            for (x0, y0, x1, y1) in _GLYPHS[num]:
                ax = x0 * half_w * sz_face
                bx = x1 * half_w * sz_face
                ay = cy + y0 * half_h
                by = cy + y1 * half_h
                gbeam(paint, "warning_paint", (ax, ay, fz + sz_face * 0.04), (bx, by, fz + sz_face * 0.04), 0.85, fl.C_NUM_PAINT)
            paint.bm.verts.ensure_lookup_table()
            middle = -(fz + sz_face * 0.04)  # Godot z is Blender -y
            for v in list(paint.bm.verts)[first:]:
                v.co.y = middle + (v.co.y - middle) * 0.1
        fl.finish_flume(paint, (0.0, 0.0, 0.0), parent=root, weather=False)
        fl.export_flume(root, f"domino_num_{num}", max_tris=400, max_draws=1)


def build_domino_slab_fallen():
    """Same slab lying toward -Z (y in [0, 4]), top ~12 m third broken off ahead, flat road on y=4.0."""
    fl.setup_flume_slots()
    root = common.empty("DominoSlabFallen")
    conc = Part("FallenConcrete")
    iron = Part("FallenIron")

    # Main intact body: 34 m long lying from z=0 to z=-34, bottom at y=0.0, flat road top at y=4.0
    # Slight overlap in Z at internal lift seams keeps top road 100% flat & zero coincident manifold edges!
    lifts_z = [(0.0, -10.0), (-10.0, -20.0), (-20.0, -30.0), (-30.0, -34.0)]
    for idx, (z0, z1) in enumerate(lifts_z):
        lz = abs(z1 - z0) - (0.04 if idx > 0 else 0.0)
        cz = (z0 + z1) * 0.5 - (0.02 if idx > 0 else 0.0)
        col = fl.C_CONC_WET if idx == 0 else (fl.C_CONC_DK if idx % 2 == 1 else fl.C_CONC)
        cbox(conc, "concrete", (12.0, 4.0, lz), (0.0, 2.0, cz), col, ch=0.06)
        if idx > 0:
            # Side seam strap bands flush below top face (never bump ball rolling along y=4!)
            cbox(iron, "sluice_iron", (12.24, 3.86, 0.60), (0.0, 1.93, z0), fl.C_IRON_DK if idx == 1 else fl.C_RUST, ch=0.025)

    # Jagged concrete break lip at z=-34 (stays <= 4.0 y so ball drops smoothly onto broken fragment)
    for sx in (-4.2, -1.4, 1.4, 4.2):
        ext = 0.45 + 0.75 * hn(int(sx * 3), 2, 19)
        cbox(conc, "concrete", (2.65, 3.80, ext), (sx, 1.90, -34.0 - ext * 0.45), fl.C_CONC_DK, ch=0.05)

    # Broken top third chunk (12 m long) lying ahead at z in [-35.6, -47.6], seated solidly on y>=0.0
    # Slightly ramped downward from y=3.6 down to y=3.3 at far end so ball rolls cleanly off!
    cbox(conc, "concrete", (11.9, 3.45, 11.4), (0.35, 1.90, -41.6), fl.C_CONC, rot=(0.03, 0.0, 0.04), ch=0.06)
    # Top beam seat cheek blocks at far end (z = -47.2, flanking sides outside center rolling path!)
    for sx in (-1.0, 1.0):
        cbox(conc, "concrete", (2.5, 1.60, 1.65), (0.35 + sx * 4.65, 3.90, -46.8), fl.C_CONC_DK, ch=0.05)
    # Crumble filler blocks at ground y=0 bridging the crack gap visually (so rebar + chunk look grounded)
    for bx in (-4.4, -1.8, 1.0, 3.8):
        cbox(conc, "concrete", (2.2, 1.85, 2.2), (bx, 0.925, -35.2), fl.C_CONC_WET, ch=0.06)

    # Twisted reinforcing steel rebar rods sticking across the fracture (seated below y=3.55 road plane!)
    for i in range(8):
        rx = -4.9 + i * 1.4
        ry = 0.85 + (i % 3) * 0.85
        bend_x = (hn(i, 5, 29) - 0.5) * 0.65
        bend_y = (hn(i, 9, 37) - 0.5) * 0.35
        gbeam(iron, "sluice_iron", (rx, ry, -33.7), (rx + bend_x, ry + bend_y, -35.9), 0.11, fl.C_RUST)

    # Flattened rusted ladder lying along +X outer side edge of main fallen body
    for dy in (1.65, 2.35):
        cbox(iron, "sluice_iron", (0.12, 0.12, 31.5), (6.30, dy, -18.0), fl.C_RUST, ch=0.015)
    for bz in (-4.0, -10.0, -16.0, -22.0, -28.0):
        for dy in (1.65, 2.35):
            cbox(iron, "sluice_iron", (0.52, 0.12, 0.12), (6.08, dy, bz), fl.C_IRON_DK, ch=0.01)

    fl.finish_flume(conc, (0.0, 0.0, 0.0), parent=root, wet_y=1.2, crust=0.14)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=1.0, crust=0.0)
    fl.export_flume(root, "domino_slab_fallen", max_tris=5000, max_draws=2)


def build_domino_wedge():
    """3 x 4 x 4 m oak & iron wedge keeping slab 1 up, with bold warning flag to smash."""
    fl.setup_flume_slots()
    root = common.empty("DominoWedge")
    wood = Part("WedgeWood")
    iron = Part("WedgeIron")
    flag = Part("WedgeFlag")

    # Explicit Godot coords: X in [-1.45, +1.45], Y=height, Z=length in [-2.0, +2.0]
    w2 = 1.45
    pts = [
        (-w2, 0.0, -2.0), (w2, 0.0, -2.0), (w2, 0.0, 2.0), (-w2, 0.0, 2.0),
        (-w2, 0.34, -2.0), (w2, 0.34, -2.0), (w2, 2.85, 2.0), (-w2, 2.85, 2.0),
    ]
    vs = [wood.bm.verts.new(fl.Vector(fl.g(*p))) for p in pts]
    quads = (
        (0, 3, 2, 1),  # bottom resting flush on y=0
        (4, 5, 6, 7),  # crisp sloped top wedge face
        (0, 1, 5, 4),  # thin striking nose (-Z)
        (2, 3, 7, 6),  # tall flat back heel (+Z)
        (1, 2, 6, 5),  # +X side
        (3, 0, 4, 7),  # -X side
    )
    fs = [wood.bm.faces.new(tuple(vs[i] for i in q)) for q in quads]
    wood.paint(fs, "timber", fl.C_TIMBER_DRY)

    # Heavy forged iron nose bumper cap + side strapping bands inviting a high-speed ram!
    cbox(iron, "sluice_iron", (3.08, 0.56, 0.62), (0.0, 0.28, -1.78), fl.C_IRON_BRIGHT, ch=0.03)
    cbox(iron, "sluice_iron", (3.10, 0.34, 4.10), (0.0, 0.52, 0.0), fl.C_IRON_DK, ch=0.025)
    cbox(iron, "sluice_iron", (3.12, 0.32, 2.80), (0.0, 1.30, 0.62), fl.C_OLD_PAINT, ch=0.02)
    # Tall iron flag mast bolted solidly into rear heel (pops above 4 m so seen first at 60 m!)
    gcyl(iron, "sluice_iron", 0.10, 0.10, 3.60, (0.0, 3.60, 1.55), fl.C_IRON_DK, segs=8)

    # Painted signal-orange flag + nose strike stripe + side chevrons on `signal_orange` (NO timber texture!)
    cbox(flag, "signal_orange", (2.15, 1.24, 0.14), (0.98, 4.68, 1.55), (1.0, 1.0, 1.0), ch=0.015)
    cbox(flag, "signal_orange", (1.60, 0.24, 0.18), (0.98, 4.68, 1.55), (0.98, 0.94, 0.86), ch=0.01)
    cbox(flag, "signal_orange", (2.68, 0.42, 0.16), (0.0, 0.32, -2.08), (1.0, 1.0, 1.0), ch=0.01)
    for sx in (-1.0, 1.0):
        cbox(flag, "signal_orange", (0.14, 0.44, 3.10), (sx * 1.48, 0.92, 0.15), (1.0, 1.0, 1.0), ch=0.01)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=0.4, crust=0.04)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.5, crust=0.0)
    fl.finish_flume(flag, (0.0, 0.0, 0.0), parent=root, weather=False)
    fl.export_flume(root, "domino_wedge", max_tris=900, max_draws=3)


if __name__ == "__main__":
    build_domino_slab()
    build_domino_numbers()
    build_domino_slab_fallen()
    build_domino_wedge()
