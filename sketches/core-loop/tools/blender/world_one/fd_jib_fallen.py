"""Brindle's foundry: fd_jib_fallen.glb (1.6 x 1.8 x 8.0 m).

The magnet crane arm after it was torn off in phase 2:
  - Pivot at the near torn end (z=0), extending forward along -Z to z=-8.0 m
    (matching brindle_works.gd `jib.to_global(Vector3.FORWARD * n)`).
  - Jagged torn mounting ears and sheared bolts at z=0 (no clean cut!).
  - Riveted 4-chord steel lattice boom straight from z=0 to -4.6 m, then visibly
    BUCKLED & BENT downward/sideways at the kink (-4.6..-7.8 m) with snapped diagonals.
  - Short slack chain holding a chunky round scrap electromagnet (copper coil band,
    iron pole shoes, lifting shackle) hanging tilted from the bent end!

Budget: <= 4,000 tris, <= 3 draws (sluice_iron + signal_orange -> 2 draws!).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_jib_fallen.py
"""
import math
import os
import sys
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gtorus, chain_link, hex_bolt  # noqa: E402
import common  # noqa: E402


def _corner(station_z, sx, sy):
    """4 lattice corner points along boom with a dramatic plastic bend past z=-4.5 m."""
    if station_z >= -4.5:
        bend_x = 0.0
        bend_y = 0.0
        taper = 1.0 - 0.14 * (-station_z / 4.5)
    else:
        u = (-station_z - 4.5) / 3.5
        bend_x = -0.22 * u * u
        bend_y = -0.34 * u * u
        taper = 0.86 - 0.22 * u
    hw = 0.54 * taper
    hh = 0.42 * taper
    return (bend_x + sx * hw, 0.34 + bend_y + sy * hh, station_z)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_jib_fallen")
    p = Part("FallenJib")

    stations = [0.0, -1.15, -2.30, -3.45, -4.50, -5.45, -6.40, -7.25]
    # 4 continuous buckled steel angle chords (alternate slight width so adjoining faces never share identical coords!)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            for i in range(len(stations) - 1):
                a = _corner(stations[i], sx, sy)
                b = _corner(stations[i + 1], sx, sy)
                col = fc.C_RUST if i == 4 else (fc.C_IRON_DK if sy < 0 else fc.C_IRON)
                gbeam(p, "sluice_iron", a, b, 0.105 if i % 2 == 0 else 0.096, col)

    # Torn jagged mounting ears & sheared rivets at the near end (z = 0)!
    for sx in (-1.0, 1.0):
        gbox_rot(p, "sluice_iron", (0.14, 0.82, 0.64), (sx * 0.58, 0.32, -0.18), (0.12 * sx, 0.08, -0.10 * sx), fc.C_IRON_DK)
        gcyl_rot(p, "sluice_iron", 0.16, 0.14, 0.20, (sx * 0.66, 0.32, -0.02), (0, 0, math.pi * 0.5), fc.C_IRON_BRIGHT, segs=8)
    # Bent torn stub bar hanging loose off the mouth
    gbeam(p, "sluice_iron", (-0.52, 0.18, -0.04), (-0.18, 0.42, 0.24), 0.11, fc.C_RUST)
    gbeam(p, "sluice_iron", (0.50, 0.56, -0.04), (0.28, 0.36, 0.18), 0.09, fc.C_IRON_DK)

    # Transverse rings & Warren diagonal struts (intentionally skip/snap 2 bars at the buckle!)
    for i in range(len(stations)):
        z = stations[i]
        c_bl = _corner(z, -1, -1)
        c_br = _corner(z, 1, -1)
        c_tr = _corner(z, 1, 1)
        c_tl = _corner(z, -1, 1)
        ring_col = fc.C_IRON_DK
        gbeam(p, "sluice_iron", c_bl, c_br, 0.08, ring_col)
        gbeam(p, "sluice_iron", c_br, c_tr, 0.08, ring_col)
        gbeam(p, "sluice_iron", c_tr, c_tl, 0.08, ring_col)
        gbeam(p, "sluice_iron", c_tl, c_bl, 0.08, ring_col)
        if i < len(stations) - 1:
            z2 = stations[i + 1]
            # Snap one diagonal outward right at the kink (i == 4)!
            if i == 4:
                gbeam(p, "sluice_iron", c_tr, (-0.15, 0.96, -5.05), 0.07, fc.C_RUST)
                gbeam(p, "sluice_iron", c_bl, (-0.68, -0.18, -5.12), 0.07, fc.C_IRON_MID)
            else:
                # Side X-braces
                for sx in (-1.0, 1.0):
                    gbeam(p, "sluice_iron", _corner(z, sx, -1 if i % 2 == 0 else 1),
                          _corner(z2, sx, 1 if i % 2 == 0 else -1), 0.068, fc.C_IRON_MID)
                # Top & bottom cross diagonals
                gbeam(p, "sluice_iron", _corner(z, -1, 1), _corner(z2, 1, 1), 0.06, fc.C_IRON_DK)
                gbeam(p, "sluice_iron", _corner(z, 1, -1), _corner(z2, -1, -1), 0.06, fc.C_IRON_DK)

    # Stolen yellow hazard warning band clamped onto boom section before the bend
    for i, z in enumerate((-2.30, -3.45)):
        cbox(p, "signal_orange", (1.06, 0.14, 0.42), (0.0, 0.72 - i * 0.03, z), fc.C_SIGN_YELLOW, ch=0.015)

    # Bent tip sheave head reaching z≈-7.65 m
    tip = (-0.22, -0.02, -7.25)
    cbox(p, "sluice_iron", (0.78, 0.52, 0.64), (tip[0], tip[1], tip[2] - 0.18), fc.C_IRON_DK, ch=0.03)
    gcyl_rot(p, "sluice_iron", 0.28, 0.28, 0.22, (tip[0], tip[1] - 0.12, tip[2] - 0.26), (0, 0, math.pi * 0.5), fc.C_BRASS, segs=10)

    # Short slack iron chain dropping from tip sheave to the fallen round magnet!
    mag_c = (-0.18, -0.44, -7.02)
    for k in range(4):
        t = k / 3.0
        cx = tip[0]
        cy = -0.18 - t * 0.22
        cz = -7.36 + t * 0.30
        chain_link(p, "sluice_iron", (cx, cy, cz),
                   (math.pi * 0.5 if k % 2 == 0 else 0.0, 0.0, 0.25),
                   length=0.28, width=0.17, wire_r=0.036, segs_bend=3, segs_tube=4, color=fc.C_IRON_BRIGHT)

    # Chunky ROUND SCRAP ELECTROMAGNET resting tilted beneath the bent tip (diameter 1.44 m, total W<=1.6!)
    m_rot = (0.34, 0.12, 0.20)
    gcyl_rot(p, "sluice_iron", 0.72, 0.68, 0.34, mag_c, m_rot, fc.C_IRON_DK, segs=16)
    gcyl_rot(p, "signal_orange", 0.62, 0.62, 0.14, (mag_c[0], mag_c[1] + 0.15, mag_c[2]), m_rot, fc.C_COPPER, segs=16)
    gcyl_rot(p, "sluice_iron", 0.48, 0.40, 0.20, (mag_c[0], mag_c[1] + 0.25, mag_c[2]), m_rot, fc.C_IRON_MID, segs=12)
    gtorus(p, "sluice_iron", 0.18, 0.044, segs_major=10, segs_minor=5,
           loc_g=(mag_c[0] - 0.05, mag_c[1] + 0.35, mag_c[2] - 0.04), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_BRIGHT)
    # 6 perimeter rivets seated cleanly inside the tilted magnet rim via local-to-world transform
    m_xf = fc.grot_mat((mag_c[0], mag_c[1], mag_c[2]), m_rot)
    for k in range(6):
        a = math.tau * k / 6.0
        pt_b = m_xf @ Vector(g(math.cos(a) * 0.62, 0.12, math.sin(a) * 0.62))
        pt_g = (pt_b.x, pt_b.z, -pt_b.y)
        hex_bolt(p, "sluice_iron", pt_g, (0, 1, 0), r=0.045, h=0.08, color=fc.C_BRASS)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.22)
    fc.export_foundry(root, "fd_jib_fallen", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build()
