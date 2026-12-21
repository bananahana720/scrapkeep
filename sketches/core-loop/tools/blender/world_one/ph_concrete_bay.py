"""Powerhouse concrete structural bay (8 x 20 x 1.2 m) + detail1 & detail2 shells.

World 1 reusable poured-concrete bay:
- Two chamfered columns (outer span 8.0 m, depth 1.2 m, height 20.0 m) with flared plinths
  and crane-rail corbels at y = 13.5 m.
- Deep spandrel header beam (y = 17.6..20.0 m) with angled haunches bearing onto both columns.
- Real horizontal shutter-board lift seams every 1.2 m vertically so grazing dawn light catches them.
- Cast-in steel bearing plates, gusset webs, and anchor bolts right where the beam meets each column.
- One realistic vertical runoff stain starting under the right-hand beam drip shelf & steel bearing plate,
  plus the powerhouse's shared brown flood tide line at y = 3.85 m.

Outputs:
  assets/models/world_one/ph_concrete_bay.glb          (park_large, 2 draws: concrete + steel)
  assets/models/world_one/ph_concrete_bay_detail1.glb  (detail, 2 draws: concrete + steel)
  assets/models/world_one/ph_concrete_bay_detail2.glb  (detail, 2 draws: concrete + steel)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_concrete_bay.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbolt, gbeam, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

W = 8.0
H = 20.0
D = 1.2
COL_W = 1.2
COL_X = W * 0.5 - COL_W * 0.5  # +-3.4 m -> outer faces exact +-4.0 m
BEAM_BOT = 17.6
BEAM_H = H - BEAM_BOT  # 2.4 m


def bay_stain(col, gx, gy, gz, nx, ny, nz):
    """One clear mineral runoff stain starting directly beneath the right bearing plate & beam drip shelf."""
    # Slight formwork lift variation by height
    lift = int(gy // 1.2)
    col = mul3(col, 0.96 + 0.08 * hn("lift", lift))
    # One prominent stain on the +X column starting exactly under the beam drip edge (y = 17.6) & steel plate (y = 17.2)
    if gx > 2.2 and gy < 17.75:
        fade_y = min(1.0, max(0.0, (17.75 - gy) / 1.2))
        fade_bot = 0.65 + 0.35 * min(1.0, max(0.0, gy / 10.0))
        dx = abs(gx - 3.12)
        if dx < 0.58:
            streak = max(0.0, 1.0 - (dx / 0.58) ** 1.6)
            amt = streak * fade_y * fade_bot * 0.58
            col = mix3(col, ph.C_CONCRETE_STAIN, amt)
    # Subtle dark rust bleed directly below cast-in steel plates (both columns, short tails)
    if gy > 15.0 and gy < 17.3 and abs(abs(gx) - 3.05) < 0.38:
        t = (gy - 15.0) / 2.3
        col = mix3(col, ph.C_RUST_DK, 0.24 * t * t)
    # Beam soffit shadow darkening
    if abs(gy - BEAM_BOT) < 0.15 and ny < -0.5:
        col = mul3(col, 0.78)
    return col


def build_base():
    ph.setup_slots()
    root = common.empty("ConcreteBay")
    conc = Part("BayConcrete")
    steel = Part("BaySteel")

    for side in (-1.0, 1.0):
        cx = side * COL_X
        # Heavy chamfered plinth foot (y = 0.0..1.05 m)
        cbox(conc, "concrete", (COL_W + 0.18, 0.65, D + 0.18), (cx, 0.325, 0.0), ph.C_CONCRETE_DK, ch=0.05)
        cbox(conc, "concrete", (COL_W + 0.10, 0.40, D + 0.10), (cx, 0.85, 0.0), ph.C_CONCRETE_DK, ch=0.04)

        # Stacked shutter-board pours with real shallow horizontal lift seams every 1.2 m!
        y = 1.05
        while y < BEAM_BOT - 0.01:
            y_hi = min(BEAM_BOT, y + 1.2)
            seg_h = y_hi - y
            # Inset band of 0.04 m depth creates real grazing-light formwork lift reveal
            cbox(conc, "concrete", (COL_W, seg_h - 0.02, D), (cx, y + seg_h * 0.5, 0.0), ph.C_CONCRETE, ch=0.055)
            # Recessed dark mortar/board joint collar
            gbox(conc, "concrete", (COL_W - 0.045, 0.04, D - 0.045), (cx, y_hi - 0.01, 0.0), ph.C_CONCRETE_DK)
            y = y_hi

        # Concrete haunch / corbel bracket where header beam bears onto the column (y = 16.4..17.6 m)
        inward = -side
        hx = cx + inward * (COL_W * 0.5)
        haunch_pts = [(0.0, 0.0), (inward * 0.95, 1.2), (0.0, 1.2)]
        conc.prism(
            "concrete",
            haunch_pts,
            D - 0.08,
            matrix=common.mtx(ph.g(hx, BEAM_BOT - 1.2, 0.0), (math.pi / 2, 0, 0)),
            color=ph.C_CONCRETE_DK,
        )

        # Mid-height crane-rail corbel (y = 13.0..14.0 m) — reads immediately as a heavy hydro turbine bay!
        cbox(conc, "concrete", (0.52, 0.85, D - 0.16), (cx + inward * (COL_W * 0.5 + 0.24), 13.5, 0.0), ph.C_CONCRETE_DK, ch=0.045)
        # Beveled underside knee of crane corbel
        conc.prism(
            "concrete",
            [(0.0, 0.0), (inward * 0.48, 0.55), (0.0, 0.55)],
            D - 0.20,
            matrix=common.mtx(ph.g(hx, 12.55, 0.0), (math.pi / 2, 0, 0)),
            color=ph.C_CONCRETE_DK,
        )
        # Cast-in steel crane rail shoe atop corbel
        cbox(steel, "steel", (0.46, 0.10, D - 0.12), (cx + inward * (COL_W * 0.5 + 0.22), 13.97, 0.0), ph.C_STEEL_DK, ch=0.015)

        # Cast-in steel bearing plate & gussets where beam meets column (front + back faces!)
        for fz in (-1.0, 1.0):
            pz = fz * (D * 0.5 + 0.03)
            # Wide bearing plate straddling column-to-beam joint
            cbox(steel, "steel", (0.98, 0.92, 0.06), (cx + inward * 0.24, BEAM_BOT - 0.05, pz), ph.C_STEEL, ch=0.012)
            # Lower seat angle flange sticking out slightly (where runoff gathers!)
            cbox(steel, "steel", (1.02, 0.08, 0.14), (cx + inward * 0.24, BEAM_BOT - 0.48, pz + fz * 0.04), ph.C_RUST, ch=0.01)
            # Two triangular stiffener gussets
            for gx_off in (-0.28, 0.28):
                cbox(steel, "steel", (0.06, 0.34, 0.11), (cx + inward * 0.24 + gx_off, BEAM_BOT - 0.28, pz + fz * 0.03), ph.C_STEEL_DK, ch=0.008)
            # 6 anchor bolt heads on the bearing plate
            for bx_off in (-0.34, 0.0, 0.34):
                for by_off in (-0.32, 0.28):
                    gbolt(steel, "steel", (cx + inward * 0.24 + bx_off, BEAM_BOT - 0.05 + by_off, pz + fz * 0.03), (0, 0, fz), r=0.042, h=0.045)

    # Top spandrel/header beam (full 8.0 m wide, y = 17.6..20.0 m, chamfered + drip ledge)
    cbox(conc, "concrete", (W, BEAM_H - 0.24, D), (0.0, BEAM_BOT + (BEAM_H - 0.24) * 0.5, 0.0), ph.C_CONCRETE, ch=0.06)
    # Slightly projecting top cornice / roof seating cap
    cbox(conc, "concrete", (W + 0.06, 0.24, D + 0.10), (0.0, H - 0.12, 0.0), ph.C_CONCRETE_LT, ch=0.04)
    # Underside horizontal drip groove strip
    for fz in (-1.0, 1.0):
        cbox(conc, "concrete", (W - 2 * COL_W, 0.14, 0.08), (0.0, BEAM_BOT + 0.08, fz * (D * 0.5 + 0.01)), ph.C_CONCRETE_DK, ch=0.015)

    ph.paint_height_weather(conc, tide=1.0, stain_fn=bay_stain)

    # One subtle mineral runoff stain starting directly beneath the +X steel bearing plate seat angle (y = 17.1 -> 4.2 m),
    # kept as low-contrast warm grey-brown concrete patina so it reads as water runoff, never a painted stripe.
    for fz in (-1.0, 1.0):
        for seg_y0, seg_y1, sw, col in (
            (15.6, 17.14, 0.56, mix3(ph.C_CONCRETE_STAIN, ph.C_RUST_DK, 0.22)),
            (13.2, 15.6, 0.44, mix3(ph.C_CONCRETE_STAIN, ph.C_CONCRETE, 0.16)),
            (9.8, 13.2, 0.36, mix3(ph.C_CONCRETE_STAIN, ph.C_CONCRETE, 0.32)),
            (6.2, 9.8, 0.30, mix3(ph.C_CONCRETE_STAIN, ph.C_CONCRETE, 0.48)),
            (4.0, 6.2, 0.26, mix3(ph.C_CONCRETE_STAIN, ph.C_CONCRETE, 0.62)),
        ):
            gbox(conc, "concrete", (sw, seg_y1 - seg_y0, 0.010), (COL_X - 0.24, 0.5 * (seg_y0 + seg_y1), fz * (D * 0.5 + 0.006)), col)

    ph.paint_height_weather(steel, tide=0.0)
    ph.finish_part(conc, parent=root)
    ph.finish_part(steel, parent=root)
    ph.check_and_export(root, "ph_concrete_bay", max_tris=16000, max_draws=3)


def build_detail1():
    ph.setup_slots()
    root = common.empty("ConcreteBayDetail1")
    conc = Part("BayDetail1Conc")
    steel = Part("BayDetail1Steel")

    for side in (-1.0, 1.0):
        cx = side * COL_X
        # Vertical shutter-board batten marks on front/back faces (every 0.30 m across column)
        for bx_off in (-0.30, 0.30):
            for fz in (-1.0, 1.0):
                for lift_y in range(1, 14):
                    ly = 1.05 + lift_y * 1.2 + 0.6
                    if ly < BEAM_BOT - 0.4:
                        gbox(conc, "concrete", (0.028, 1.12, 0.022), (cx + bx_off, ly, fz * (D * 0.5 + 0.008)), ph.C_CONCRETE_DK)
        # Recessed tie-rod cone holes (2 per formwork lift, clean low-poly squares)
        for fz in (-1.0, 1.0):
            for lift_y in range(14):
                ty = 1.65 + lift_y * 1.2
                if ty < BEAM_BOT - 0.3:
                    for bx_off in (-0.32, 0.32):
                        gbox(conc, "concrete", (0.075, 0.075, 0.028), (cx + bx_off, ty, fz * (D * 0.5 + 0.006)), ph.C_CONCRETE_STAIN)
        # Exposed base steel grout shoe + corner anchor plates
        for fz in (-1.0, 1.0):
            cbox(steel, "steel", (0.34, 0.14, 0.06), (cx, 0.07, fz * (D * 0.5 + 0.09)), ph.C_RUST_DK, ch=0.01)

    # Center beam cast-in steel splice plate (front + back) with 4 bolts
    for fz in (-1.0, 1.0):
        pz = fz * (D * 0.5 + 0.025)
        cbox(steel, "steel", (0.72, 1.48, 0.05), (0.0, BEAM_BOT + 1.12, pz), ph.C_STEEL_DK, ch=0.01)
        for bx in (-0.22, 0.22):
            for by in (-0.52, -0.18, 0.18, 0.52):
                gbolt(steel, "steel", (bx, BEAM_BOT + 1.12 + by, pz + fz * 0.025), (0, 0, fz), r=0.032, h=0.03)

    # Conduit/pipe hanger cleats bolted beneath beam
    for hx in (-1.8, 1.8):
        cbox(steel, "steel", (0.16, 0.24, 0.36), (hx, BEAM_BOT - 0.12, 0.0), ph.C_STEEL_DK, ch=0.015)

    ph.paint_height_weather(conc, tide=1.0, stain_fn=bay_stain)
    ph.paint_height_weather(steel, tide=0.2)
    ph.finish_part(conc, parent=root)
    ph.finish_part(steel, parent=root)
    ph.check_and_export(root, "ph_concrete_bay_detail1", max_tris=4000, max_draws=2)


def build_detail2():
    ph.setup_slots()
    root = common.empty("ConcreteBayDetail2")
    conc = Part("BayDetail2Conc")
    steel = Part("BayDetail2Steel")

    for side in (-1.0, 1.0):
        cx = side * COL_X
        # Corner concrete edge spalls / small chipped mortar patches near wheel/ball height (y = 0.8..3.2 m)
        for cy, cz, sw, sh in ((1.15, 0.58, 0.14, 0.22), (2.40, -0.58, 0.18, 0.16), (3.55, 0.58, 0.12, 0.20)):
            cbox(conc, "concrete", (0.14, sh, 0.08), (cx - side * 0.56, cy, cz), ph.C_CONCRETE_LT, ch=0.015)
        # Weep-hole stub pipes right above the plinth ledge (y = 1.08 m)
        for fz in (-1.0, 1.0):
            gcyl(steel, "steel", 0.055, 0.055, 0.12, (cx, 1.12, fz * (D * 0.5 + 0.04)), ph.C_RUST, segs=8, rot=(math.pi / 2, 0, 0))
            # Rust drip plate stain under weep hole
            gbox(conc, "concrete", (0.11, 0.38, 0.018), (cx, 0.88, fz * (D * 0.5 + 0.055)), ph.C_RUST_DK)
        # Plinth anchor bolts + washers (2 each front & back)
        for fz in (-1.0, 1.0):
            for bx_off in (-0.34, 0.34):
                gbolt(steel, "steel", (cx + bx_off, 0.65, fz * (D * 0.5 + 0.06)), (0, 1, 0), r=0.036, h=0.06)

    # Beam shutter-board seam tie lugs every 1.6 m
    for bx in (-2.4, -0.8, 0.8, 2.4):
        for fz in (-1.0, 1.0):
            gcyl(steel, "steel", 0.03, 0.03, 0.04, (bx, BEAM_BOT + 0.72, fz * (D * 0.5 + 0.015)), ph.C_RUST_DK, segs=6, rot=(math.pi / 2, 0, 0))
            gcyl(steel, "steel", 0.03, 0.03, 0.04, (bx, BEAM_BOT + 1.52, fz * (D * 0.5 + 0.015)), ph.C_RUST_DK, segs=6, rot=(math.pi / 2, 0, 0))

    ph.paint_height_weather(conc, tide=1.0, stain_fn=bay_stain)
    ph.paint_height_weather(steel, tide=0.2)
    ph.finish_part(conc, parent=root)
    ph.finish_part(steel, parent=root)
    ph.check_and_export(root, "ph_concrete_bay_detail2", max_tris=4000, max_draws=2)


if __name__ == "__main__":
    build_base()
    build_detail1()
    build_detail2()
