"""Headless recipe for camp_trophy_wall.glb and camp_settings_console.glb: the Achievements and Settings stations
(camp kit, _camp.py header, PR-10 NB3 overhaul).

camp_trophy_wall: the Achievements station. A 12 m wide, 6 m tall riveted copper-framed trophy board (y 1.0 to 6.0)
between heavy bolted I-beam iron legs on stepped chamfered sandstone/concrete footings, a petrol-dark header band under
a ribbed canvas awning, a sculpted cog-and-laurel crest on top (no text) and two caged gooseneck workshop lamps.
Holds 61 dim plaque tiles (11x6, 6 on last row) + two bracketed timber shelves displaying sculpted chalices, banded
salvage balls, and barbed harpoons. Origin on ground at footprint centre, +Z faces plaza. Class gate.
Sockets: plaque_00..plaque_60, board, interact, light_0, light_1.

camp_settings_console: the Settings station, a chunky dieselpunk field radio switchboard. Riveted iron & petrol cabinet
(4 m wide) with sloped analog dial deck, one large knurled mint tuning wheel (the player verb), front slider faders,
toggle bank, copper-plated patch bay with braided cables, louvered speaker grille, side telegraph keyer shelf, guyed
lattice-collared antenna mast with parabolic dish and caged tip beacon, and riveted workshop stool.
Origin on ground at cabinet centre, +Z faces plaza. Class detail. Sockets: interact, light_0.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/stations.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk
ROWS = 61
COLS = 11
PITCH_X, PITCH_Y = 1.02, 0.56
PLAQUE = (0.88, 0.44, 0.07)
ROW_Y = [4.88, 4.32, 3.76, 2.67, 2.11, 1.55]
FACE_Z = 0.22
LEG_X = 6.35


def lh(s, x0, x1, y0, y1, z0, z1, color):
    s.box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color)


def lathe(s, prof, n, color, at=(0.0, 0.0)):
    """A closed welded solid of revolution about +Y: prof is a list of (radius, y); radius 0 closes ends."""
    verts, rings = [], []
    for r, y in prof:
        if r <= 0.0:
            rings.append([len(verts)] * n)
            verts.append((at[0], y, at[1]))
        else:
            rings.append([len(verts) + k for k in range(n)])
            verts += [(at[0] + r * math.sin(a), y, at[1] + r * math.cos(a)) for a in pk.around(n, math.pi / n)]
    faces = []
    for ra, rb in zip(rings, rings[1:]):
        for k in range(n):
            q = [ra[k], ra[(k + 1) % n], rb[(k + 1) % n], rb[k]]
            q = [v for m, v in enumerate(q) if v != q[m - 1]]
            if len(set(q)) >= 3:
                faces.append(tuple(q))
    s.add(verts, faces, color)


def cup(s, x, y, z, color="copper", k2=1.0):
    cp.chamfer_box(s, (0.30, 0.065, 0.24), (x, y + 0.032, z), T["iron_hi"], bevel=0.015)
    lathe(s, [(0.0, y + 0.06), (0.09, y + 0.06), (0.04, y + 0.14 * k2), (0.045, y + 0.22 * k2),
              (0.15, y + 0.34 * k2), (0.17, y + 0.48 * k2), (0.12, y + 0.48 * k2), (0.0, y + 0.46 * k2)],
          8, T[color], at=(x, z))
    for sx in (-1, 1):
        lh(s, x + sx * 0.15 - 0.025, x + sx * 0.15 + 0.025, y + 0.30 * k2, y + 0.44 * k2, z - 0.025, z + 0.025, "brass")


def ball(s, x, y, z):
    cp.chamfer_box(s, (0.30, 0.065, 0.26), (x, y + 0.032, z), T["iron_hi"], bevel=0.015)
    lathe(s, [(0.0, y + 0.06), (0.10, y + 0.06), (0.18, y + 0.16), (0.18, y + 0.28), (0.10, y + 0.38), (0.0, y + 0.38)],
          8, T["concrete_lt"], at=(x, z))
    pk.frustum(s, 0.19, 0.19, y + 0.20, y + 0.24, 8, T["copper"], caps=(True, True), at=(x, z))


def harpoon(s, x, y, z):
    cp.chamfer_box(s, (0.30, 0.065, 0.24), (x, y + 0.032, z), T["iron_hi"], bevel=0.015)
    pk.tube(s, (x, y + 0.06, z), (x, y + 0.32, z), 0.032, 0.032, 6, T["timber_lt"], caps=(True, True))
    pk.frustum(s, 0.055, 0.055, y + 0.27, y + 0.33, 6, T["copper"], caps=(True, True), at=(x, z))
    lathe(s, [(0.0, y + 0.32), (0.11, y + 0.32), (0.0, y + 0.56)], 6, T["iron_hi"], at=(x, z))
    for sx in (-1, 1):
        cp.obox(s, (0.038, 0.15, 0.038), (x + sx * 0.085, y + 0.27, z), T["copper"], roll=sx * 0.5)


def laurel(s, cx, cy, z):
    """A sculpted 10-tooth copper cog medallion ringed by a layered bronze & sage laurel wreath; faces +Z."""
    pk.disc_z(s, 0.0, 0.38, z, z + 0.14, 12, T["copper"], at=(cx, cy))
    pk.disc_z(s, 0.0, 0.24, z + 0.13, z + 0.18, 10, T["petrol_dk"], at=(cx, cy))
    pk.disc_z(s, 0.0, 0.11, z + 0.17, z + 0.22, 8, T["brass"], at=(cx, cy))
    for i in range(10):
        a = math.tau * i / 10
        cp.obox(s, (0.11, 0.14, 0.11), (cx + 0.44 * math.sin(a), cy + 0.44 * math.cos(a), z + 0.07), T["copper_hi"], roll=-a)
    for sx in (-1, 1):
        for i in range(5):
            a = math.radians(196 + i * 27) * sx
            r = 0.78
            cp.obox(s, (0.14, 0.30, 0.055), (cx + r * math.sin(a), cy + r * math.cos(a), z + 0.05),
                    T["felt_lt"] if i % 2 else T["copper"], roll=-a - sx * 0.52)
    cp.obox(s, (0.34, 0.16, 0.07), (cx, cy - 0.76, z + 0.07), T["brass"])


def gooseneck(s, x):
    cp.pipe_run(s, [(x, 6.00, 0.0), (x, 6.96, 0.0), (x, 7.22, 0.52), (x, 7.12, 1.50), (x, 6.96, 1.50)],
                r=0.048, segs=6, color="iron_hi", flange_color="copper_dk")
    cp.chamfer_box(s, (0.40, 0.10, 0.40), (x, 6.03, 0.0), T["iron"], bevel=0.02)
    pk.frustum(s, 0.36, 0.12, 6.80, 7.04, 10, T["copper"], caps=(True, True), at=(x, 1.50))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        cp.obox(s, (0.03, 0.26, 0.03), (x + 0.20 * math.cos(a), 6.74, 1.50 + 0.20 * math.sin(a)), T["iron_hi"], yaw=-a)
    cp.lamp(s, x, 6.76, 1.50, 0.14, "glass_warm")


def trophy_wall(s):
    # Stepped chamfered concrete footings + heavy bolted steel I-beam legs + rear A-frame buttresses.
    for sx in (-1, 1):
        lx = sx * LEG_X
        cp.chamfer_box(s, (1.56, 0.36, 1.96), (lx, 0.18, 0.0), T["stone_mid"], bevel=0.07)
        cp.chamfer_box(s, (1.20, 0.22, 1.48), (lx, 0.44, 0.0), T["concrete_dk"], bevel=0.05)
        for ax in (-0.42, 0.42):
            for az in (-0.54, 0.54):
                pk.hexstud(s, (lx + ax, 0.55, az), (0, 1, 0), 0.055, 0.045, T["copper_dk"])
        # I-beam upright: central web + front/back flanges + hammered-copper tie collars.
        lh(s, lx - 0.14, lx + 0.14, 0.52, 6.55, -0.34, 0.34, "iron")
        for sz in (-1, 1):
            lh(s, lx - 0.32, lx + 0.32, 0.52, 6.55, sz * 0.36 - 0.07, sz * 0.36 + 0.07, "iron_hi")
        for cy, col in ((0.95, "copper_dk"), (3.45, "copper_dk"), (6.58, "copper")):
            lh(s, lx - 0.38, lx + 0.38, cy - 0.07, cy + 0.07, -0.47, 0.47, col)
        # Front knee-brace + rear concrete-footed buttress strut.
        pk.strut(s, (lx, 0.65, 0.44), (sx * 4.85, 1.05, 0.12), 0.20, 0.20, T["iron_hi"])
        pk.strut(s, (lx, 4.70, -0.42), (lx, 0.34, -2.05), 0.26, 0.26, T["iron_hi"])
        cp.chamfer_box(s, (0.72, 0.36, 0.72), (lx, 0.18, -2.05), T["stone_dk"], bevel=0.05)

    # Main petrol-dark trophy board framed in heavy beveled hammered copper with brass rivets.
    lh(s, -6.0, 6.0, 1.0, 6.0, -0.26, 0.15, "petrol_dk")
    for y0, y1 in ((0.96, 1.18), (5.20, 5.30), (5.88, 6.04)):
        lh(s, -6.08, 6.08, y0, y1, -0.28, 0.28, "copper")
    for sx in (-1, 1):
        cx = sx * 6.02
        lh(s, cx - 0.09, cx + 0.09, 1.18, 5.88, -0.28, 0.28, "copper")
    # Header plaque band with brass rivet row.
    lh(s, -5.90, 5.90, 5.30, 5.88, 0.14, 0.21, "petrol")
    for i in range(9):
        pk.hexstud(s, (-5.2 + i * 1.30, 5.59, 0.22), (0, 0, 1), 0.065, 0.05, T["brass"])

    # 61 achievement plaque tiles (exact socket alignment) + subtle brass row guide strips.
    for ry in (4.59, 4.03, 2.38, 1.82):
        lh(s, -5.75, 5.75, ry - 0.018, ry + 0.018, 0.15, 0.185, "copper_dk")
    for k in range(ROWS):
        r, c = divmod(k, COLS)
        x = (c - 5) * PITCH_X
        y = ROW_Y[r]
        s.box(PLAQUE, (x, y, 0.15 + PLAQUE[2] / 2), cp.jitter_tone("b3a98f", k, 0.09))

    # Bracketed weathered timber trophy shelves with hammered-copper lip trim & scrolled wall brackets.
    lh(s, -5.90, 5.90, 2.84, 2.95, 0.15, 0.56, "timber_lt")
    lh(s, -5.92, 5.92, 2.84, 2.93, 0.56, 0.62, "copper")
    for bx in (-4.8, -1.6, 1.6, 4.8):
        pk.strut(s, (bx, 2.52, 0.16), (bx, 2.84, 0.50), 0.09, 0.09, T["iron_hi"])
    lh(s, 0.40, 5.90, 1.20, 1.30, 0.15, 0.56, "timber_lt")
    lh(s, 0.38, 5.92, 1.20, 1.28, 0.56, 0.62, "copper")
    for bx in (1.2, 3.6, 5.4):
        pk.strut(s, (bx, 0.96, 0.16), (bx, 1.20, 0.50), 0.08, 0.08, T["iron_hi"])

    # Sculpted trophy collection across both shelves.
    cup(s, -5.3, 2.95, 0.36, "brass", 1.05)
    ball(s, -4.0, 2.95, 0.36)
    harpoon(s, -2.7, 2.95, 0.36)
    cup(s, -1.3, 2.95, 0.36, "copper_dk", 0.92)
    cup(s, 0.3, 2.95, 0.36, "copper", 1.12)
    harpoon(s, 1.8, 2.95, 0.36)
    ball(s, 3.2, 2.95, 0.36)
    cup(s, 4.6, 2.95, 0.36, "brass", 0.96)
    cup(s, 1.1, 1.30, 0.36, "copper", 0.95)
    ball(s, 2.3, 1.30, 0.36)
    harpoon(s, 3.5, 1.30, 0.36)
    cup(s, 4.7, 1.30, 0.36, "copper_dk", 0.92)

    # Ribbed striped overhanging canvas awning with iron rafters & valance trim.
    pitch = math.atan2(0.43, 1.1)
    for i in range(8):
        cx = -6.2 + 1.55 * (i + 0.5)
        col = T["canvas_lt"] if i % 2 == 0 else T["canvas_dk"]
        cp.obox(s, (1.50, 0.06, 1.22), (cx, 5.83, 0.82), col, pitch=pitch)
        cp.obox(s, (1.50, 0.22, 0.06), (cx, 5.60, 1.40), col)
    for rx in (-6.12, -2.04, 2.04, 6.12):
        pk.strut(s, (rx, 5.95, 0.22), (rx, 5.55, 1.40), 0.10, 0.10, T["iron_hi"])

    # Hero Cog-and-Laurel Roof Medallion & twin caged gooseneck workshop lamps.
    pk.disc_z(s, 0.0, 0.96, -0.16, -0.02, 12, T["petrol_dk"], at=(0.0, 6.92))
    pk.disc_z(s, 0.88, 0.99, -0.17, 0.01, 12, T["copper_dk"], at=(0.0, 6.92))
    lh(s, -0.34, 0.34, 6.02, 6.32, -0.16, 0.02, "iron_hi")
    laurel(s, 0.0, 6.92, -0.03)
    gooseneck(s, -3.9)
    gooseneck(s, 3.9)


def wall_sockets():
    out = {}
    for k in range(ROWS):
        r, c = divmod(k, COLS)
        out["plaque_%02d" % k] = ((c - 5) * PITCH_X, ROW_Y[r], FACE_Z)
    out["board"] = (0.0, 3.5, FACE_Z)
    out["interact"] = (0.0, 1.0, 3.0)
    out["light_0"] = (-3.9, 6.76, 1.5)
    out["light_1"] = (3.9, 6.76, 1.5)
    return out


def wall_col(s):
    for sx in (-1, 1):
        lh(s, sx * LEG_X - 0.3, sx * LEG_X + 0.3, 0.0, 6.6, -0.4, 0.4, "iron")
    lh(s, -6.0, 6.0, 1.0, 6.0, -0.25, 0.3, "iron")


def check_wall(s):
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 1e-6 and 7.0 < hi[1] < 8.0, ("wall height", lo, hi)
    assert hi[0] - lo[0] > 12.0, ("wall width", lo, hi)


DECK_FRONT_Y, DECK_BACK_Y = 1.9, 2.6
CAB_X, CAB_Z = 2.0, 0.7


def deck_y(z):
    return DECK_FRONT_Y + (CAB_Z - z) * (DECK_BACK_Y - DECK_FRONT_Y) / (2 * CAB_Z)


NORMAL = (0.0, 0.894, 0.447)


def on_deck(x, z, off=0.0):
    return (x, deck_y(z) + off * NORMAL[1], z + off * NORMAL[2])


def knob(s, x, z, r, h, color, n=8, off=0.0):
    a = on_deck(x, z, off - 0.02)
    b = tuple(on_deck(x, z, off)[i] + NORMAL[i] * h for i in range(3))
    pk.tube(s, a, b, r, r * 0.92, n, T[color], caps=(True, True))


def dial(s, x, z, k):
    knob(s, x, z, 0.22, 0.06, "copper", 10)
    knob(s, x, z, 0.16, 0.095, "parchment", 10)
    a = on_deck(x, z, 0.10)
    ang = (-0.9 + 0.55 * k)
    p = (a[0] + math.sin(ang) * 0.055, a[1] + 0.025, a[2] - math.cos(ang) * 0.055 * 0.45)
    cp.obox(s, (0.032, 0.032, 0.13), p, T["iron"], yaw=ang)


def console(s):
    # Bolted heavy cast-iron shock feet + riveted steel/petrol switchboard cabinet.
    for sx in (-1, 1):
        for sz in (-1, 1):
            cp.chamfer_box(s, (0.48, 0.28, 0.46), (sx * 1.74, 0.14, sz * 0.48), T["iron_hi"], bevel=0.04)
            pk.hexstud(s, (sx * 1.74, 0.28, sz * 0.62), (0, 0, sz), 0.04, 0.03, T["copper_dk"])
    lh(s, -CAB_X, CAB_X, 0.26, DECK_FRONT_Y, -CAB_Z, CAB_Z, "iron")
    # Sloped petrol-teal upper deck hood (closed solid prism with tiny 0.02 overlap into base so watertight).
    pts = [(-CAB_X, DECK_FRONT_Y - 0.02, -CAB_Z), (CAB_X, DECK_FRONT_Y - 0.02, -CAB_Z),
           (CAB_X, DECK_FRONT_Y - 0.02, CAB_Z), (-CAB_X, DECK_FRONT_Y - 0.02, CAB_Z),
           (-CAB_X, DECK_BACK_Y, -CAB_Z), (CAB_X, DECK_BACK_Y, -CAB_Z),
           (CAB_X, DECK_FRONT_Y + 0.02, CAB_Z), (-CAB_X, DECK_FRONT_Y + 0.02, CAB_Z)]
    s.add(pts, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], T["petrol"])
    # Heavy hammered-copper corner angle-iron bumpers & waist moldings.
    lh(s, -CAB_X - 0.05, CAB_X + 0.05, 0.26, 0.42, -CAB_Z - 0.05, CAB_Z + 0.05, "copper_dk")
    lh(s, -CAB_X - 0.05, CAB_X + 0.05, DECK_FRONT_Y - 0.11, DECK_FRONT_Y + 0.01, CAB_Z - 0.02, CAB_Z + 0.07, "copper")
    for sx in (-1, 1):
        lh(s, sx * CAB_X - 0.07, sx * CAB_X + 0.07, 0.42, DECK_FRONT_Y - 0.11, CAB_Z - 0.07, CAB_Z + 0.07, "iron_hi")
        for ry in (0.65, 1.15, 1.65):
            pk.hexstud(s, (sx * CAB_X, ry, CAB_Z + 0.07), (0, 0, 1), 0.036, 0.028, T["brass"])

    # Recessed louvered speaker grille framed in copper.
    lh(s, -1.88, -0.94, 0.54, 1.74, CAB_Z, CAB_Z + 0.06, "copper_dk")
    lh(s, -1.82, -1.00, 0.60, 1.68, CAB_Z + 0.05, CAB_Z + 0.08, "iron")
    for i in range(6):
        cp.obox(s, (0.76, 0.085, 0.055), (-1.41, 0.69 + i * 0.175, CAB_Z + 0.095), T["charcoal"], pitch=0.32)

    # Copper-plated patch bay with flanged jacks, brass plugs, and sagging braided patch cables.
    lh(s, -0.82, 0.48, 1.04, 1.76, CAB_Z, CAB_Z + 0.05, "copper")
    jacks = []
    for r in range(2):
        for c in range(5):
            x, y = -0.62 + c * 0.24, 1.60 - r * 0.30
            jacks.append((x, y))
            pk.tube(s, (x, y, CAB_Z + 0.03), (x, y, CAB_Z + 0.11), 0.072, 0.068, 6, T["iron"], caps=(True, True))
    for idx, ((x0, y0), (x1, y1), col, sag, out_z) in enumerate((
        (jacks[0], jacks[8], "oxide", 0.22, 0.29),
        (jacks[2], jacks[5], "canvas_dk", 0.30, 0.34),
        (jacks[4], jacks[7], "petrol_lt", 0.24, 0.32),
        (jacks[1], jacks[9], "copper_dk", 0.36, 0.39),
    )):
        pk.tube(s, (x0, y0, CAB_Z + 0.09), (x0, y0, CAB_Z + 0.23), 0.048, 0.048, 6, T["brass"], caps=(True, True))
        pk.tube(s, (x1, y1, CAB_Z + 0.09), (x1, y1, CAB_Z + 0.23), 0.048, 0.048, 6, T["brass"], caps=(True, True))
        mid = ((x0 + x1) / 2 + 0.04 * (idx - 1), min(y0, y1) - sag, CAB_Z + out_z)
        cp.pipe_run(s, [(x0, y0, CAB_Z + 0.21), mid, (x1, y1, CAB_Z + 0.21)], r=0.036, segs=6, color=col, flange_color="iron_hi")

    # Toggle switch bank + precision sliding fader panel.
    lh(s, -0.82, 0.48, 0.50, 0.94, CAB_Z, CAB_Z + 0.05, "iron_hi")
    for c in range(5):
        x = -0.66 + c * 0.28
        up = 1 if c in (0, 2, 3) else -1
        pk.tube(s, (x, 0.72, CAB_Z + 0.03), (x, 0.72 + up * 0.13, CAB_Z + 0.19), 0.036, 0.048, 6,
                T["brass"] if up > 0 else T["concrete_lt"], caps=(True, True))
    lh(s, 0.72, 1.88, 0.54, 1.76, CAB_Z, CAB_Z + 0.04, "iron_hi")
    for i, h in enumerate((0.28, 0.76, 0.48, 0.88)):
        x = 0.92 + i * 0.28
        lh(s, x - 0.04, x + 0.04, 0.68, 1.62, CAB_Z + 0.03, CAB_Z + 0.06, "charcoal")
        lh(s, x - 0.11, x + 0.11, 0.68 + h * 0.82 - 0.065, 0.68 + h * 0.82 + 0.065, CAB_Z + 0.05, CAB_Z + 0.13,
           "copper" if i != 1 else "brass")

    # Sloped analog instrument deck: 4 deep copper-bezeled VU & frequency gauges.
    for i, x in enumerate((-1.55, -0.85)):
        dial(s, x, 0.18, i)
    for i, x in enumerate((-1.55, -0.85)):
        kz = -0.34
        knob(s, x, kz, 0.28, 0.065, "iron_hi", 10)
        knob(s, x, kz, 0.21, 0.095, "ledger", 10)
        ang = 0.55 - i * 0.75
        c = on_deck(x, kz, 0.10)
        cp.obox(s, (0.034, 0.034, 0.20), (c[0] + math.sin(ang) * 0.075, c[1] + 0.02, c[2] - 0.04), T["iron"], yaw=ang)

    # Hero luminous mint hemispherical tuning dome (matches camp_stations_ref.png — smooth dome, zero clipping/holes).
    bx, bz = 0.92, 0.0
    knob(s, bx, bz, 0.62, 0.065, "iron_hi", 14)
    knob(s, bx, bz, 0.51, 0.095, "copper_dk", 14)
    for i in range(9):
        a = math.radians(-128 + i * 32)
        c = on_deck(bx + 0.56 * math.sin(a), bz - 0.56 * math.cos(a) * 0.894, 0.072)
        cp.obox(s, (0.044, 0.028, 0.095), c, T["brass"] if i == 4 else T["bone"], yaw=a, pitch=math.atan2(0.45, 0.9))
    # Smooth watertight 14-sided hemispherical luminous mint glass dome aligned strictly to the sloped deck normal.
    # Single closed multi-ring mesh (base cap + 5 latitude rings + pole apex) -> smooth silhouette, 1.0000 manifold.
    dome_r = 0.43
    n_seg = 14
    lat_rings = [(0.08, 1.00), (0.14, 0.98), (0.22, 0.90), (0.30, 0.74), (0.37, 0.49), (0.425, 0.20)]
    u_vec = (1.0, 0.0, 0.0)
    v_vec = (0.0, -0.447214, 0.894427)
    d_verts = [on_deck(bx, bz, 0.08)]
    for h, f in lat_rings:
        c = on_deck(bx, bz, h)
        r_ring = dome_r * f
        for i in range(n_seg):
            ang = math.tau * i / n_seg
            ca, sa = math.cos(ang), math.sin(ang)
            d_verts.append((c[0] + r_ring * ca * u_vec[0] + r_ring * sa * v_vec[0],
                            c[1] + r_ring * ca * u_vec[1] + r_ring * sa * v_vec[1],
                            c[2] + r_ring * ca * u_vec[2] + r_ring * sa * v_vec[2]))
    d_verts.append(on_deck(bx, bz, 0.448))
    apex = len(d_verts) - 1
    d_faces = []
    # Bottom cap (outward normal pointing down into deck)
    for i in range(n_seg):
        d_faces.append((0, 1 + (i + 1) % n_seg, 1 + i))
    # Latitude quad bands
    for ri in range(len(lat_rings) - 1):
        b0 = 1 + ri * n_seg
        b1 = 1 + (ri + 1) * n_seg
        for i in range(n_seg):
            j = (i + 1) % n_seg
            d_faces.append((b0 + i, b0 + j, b1 + j, b1 + i))
    # Top cap into apex
    top_b = 1 + (len(lat_rings) - 1) * n_seg
    for i in range(n_seg):
        d_faces.append((top_b + i, top_b + (i + 1) % n_seg, apex))
    s.add(d_verts, d_faces, T["mint"])
    # Clean flush-seated brass index collar pip riding along the copper bezel rim (never burying into the dome).
    p_pip0 = on_deck(bx, bz + 0.48 * 0.894, 0.08)
    p_pip1 = on_deck(bx, bz + 0.48 * 0.894, 0.145)
    pk.tube(s, p_pip0, p_pip1, 0.055, 0.036, 6, T["brass"], caps=(True, True))

    # Side telegraph dispatch shelf with iron brackets, brass Morse keyer & coiled copper headset.
    lh(s, 2.02, 3.12, 1.05, 1.16, -0.46, 0.56, "timber_lt")
    for z in (-0.36, 0.46):
        pk.strut(s, (2.02, 0.48, z), (2.96, 1.05, z), 0.09, 0.09, T["iron_hi"])
    cp.chamfer_box(s, (0.64, 0.08, 0.52), (2.52, 1.20, 0.14), T["iron"], bevel=0.02)
    pk.strut(s, (2.52, 1.32, 0.34), (2.52, 1.40, -0.06), 0.075, 0.045, T["copper"])
    pk.tube(s, (2.52, 1.36, 0.34), (2.52, 1.52, 0.34), 0.105, 0.095, 8, T["brass"], caps=(True, True))
    lh(s, 2.46, 2.58, 1.22, 1.32, -0.08, 0.02, "iron_hi")

    # Guyed radio mast on chamfered stone footing with copper collars, dipole bars, parabolic dish, and caged beacon.
    mx, mz = -2.6, -0.8
    cp.chamfer_box(s, (0.88, 0.26, 0.88), (mx, 0.13, mz), T["stone_mid"], bevel=0.06)
    pk.tube(s, (mx, 0.24, mz), (mx, 8.02, mz), 0.14, 0.082, 8, T["iron_hi"], caps=(True, True))
    for y in (1.4, 2.8, 4.4, 6.9):
        pk.frustum(s, 0.155, 0.155, y - 0.06, y + 0.06, 8, T["copper_dk"], caps=(True, True), at=(mx, mz))
    for y in (2.5, 5.0):
        lh(s, mx - 0.62, mx + 0.62, y, y + 0.075, mz - 0.035, mz + 0.035, "copper")
    for ax, az in ((-2.2, -2.2), (0.6, -2.4), (-3.4, 1.4)):
        pk.strut(s, (mx, 5.0, mz), (mx + ax, 0.12, mz + az), 0.042, 0.042, T["iron"])
        cp.chamfer_box(s, (0.24, 0.16, 0.24), (mx + ax, 0.08, mz + az), T["stone_dk"], bevel=0.03)
    # Parabolic salvage dish aimed toward plaza + tripod feedhorn.
    dy = (mx, 6.2, mz + 0.12)
    d = (0.0, 0.34, 0.94)
    rim = tuple(dy[i] + d[i] * 0.30 for i in range(3))
    pk.tube(s, dy, rim, 0.08, 0.64, 10, T["copper_dk"], caps=(True, True))
    face = tuple(rim[i] + d[i] * 0.02 for i in range(3))
    pk.tube(s, face, tuple(face[i] + d[i] * 0.04 for i in range(3)), 0.54, 0.54, 10, T["concrete_lt"], caps=(True, True))
    horn = tuple(rim[i] + d[i] * 0.38 for i in range(3))
    pk.tube(s, rim, horn, 0.038, 0.075, 6, T["iron"], caps=(True, True))
    # Caged glowing antenna tip beacon right at light_0 = (-2.6, 8.2, -0.8).
    pk.frustum(s, 0.12, 0.15, 7.98, 8.10, 8, T["copper"], caps=(True, True), at=(mx, mz))
    cp.lamp(s, mx, 8.20, mz, 0.16, "glass_warm")
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        cp.obox(s, (0.026, 0.28, 0.026), (mx + 0.18 * math.cos(a), 8.22, mz + 0.18 * math.sin(a)), T["iron_hi"], yaw=-a)
    pk.frustum(s, 0.16, 0.06, 8.34, 8.44, 8, T["copper_dk"], caps=(True, True), at=(mx, mz))

    # Riveted salvage crate stool in front of the radio deck.
    sx, sz = 0.1, 2.0
    lh(s, sx - 0.44, sx + 0.44, 0.0, 0.80, sz - 0.38, sz + 0.38, "timber")
    for ox in (-0.43, 0.43):
        for oz in (-0.37, 0.37):
            lh(s, sx + ox - 0.06, sx + ox + 0.06, 0.0, 0.80, sz + oz - 0.06, sz + oz + 0.06, "iron_hi")
    cp.chamfer_box(s, (1.04, 0.10, 0.94), (sx, 0.85, sz), T["timber_lt"], bevel=0.025)
    lh(s, sx - 0.30, sx + 0.30, 0.32, 0.50, sz + 0.38, sz + 0.42, "copper_dk")


def console_col(s):
    lh(s, -CAB_X, CAB_X, 0.0, DECK_BACK_Y, -CAB_Z, CAB_Z, "iron")


def check_console(s):
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 1e-6 and 8.0 < hi[1] < 8.6, ("console height", lo, hi)


def main():
    args = cp.options()
    cp.export("camp_trophy_wall", trophy_wall, "gate", args, col=wall_col, sockets=wall_sockets(), check=check_wall)
    cp.export("camp_settings_console", console, "detail", args, col=console_col,
              sockets={"interact": (0.0, 1.0, 3.2), "light_0": (-2.6, 8.2, -0.8)}, check=check_console)


if __name__ == "__main__":
    main()
