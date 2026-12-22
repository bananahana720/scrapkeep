"""The Waking boss — dedicated Eye Housing & Pincers: waking_eye_head.glb.

The mine's 100-year-old ore sorter head (+Z toward the ball, ~11 m across, front eye at z=+6.6 m).
World 2 surfaces ONLY:
  - `steel` (nb3_w2_quarry_iron with vertex-colored worn mint-green paint, rust, oil, and bare polished steel)
  - `lamp`  (bright warm lamp-glass eye lens & amber warning strips, preserving stand-in visibility)

Nodes & pivots (matching arena_waking_machine.gd):
  - HeadBody : origin (0, 0, 0) — cast bell housing, riveted brow, deep socket, 12-leaf steel iris, lamp eye
  - Jaw_L    : origin (-4.2, -0.3, 2.9), pivot axis +Z — 5 m curved sorting pincer
  - Jaw_R    : origin (+4.2, -0.3, 2.9), pivot axis +Z — 5 m curved sorting pincer
  - Rotor    : origin (0.0, -1.1, 0.0), pivot axis +Y — underside sorting vane ring

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_eye_head.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
W2_DIR = os.path.normpath(os.path.join(HERE, "..", "world_two"))
for _d in (W2_DIR, os.path.dirname(HERE)):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, hn, mix3, g  # noqa: E402
import common  # noqa: E402


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    # Godot (rx, ry, rz) -> Blender (rx, -rz, ry)
    b_rot = (g_rot[0], -g_rot[2], g_rot[1])
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=b_rot, color=color)

# Sorter machine vertex-color palette (multiplied over nb3_w2_quarry_iron!)
C_MINT = (0.50, 0.72, 0.65)        # worn mint-green factory paint on sheltered panels
C_MINT_DK = (0.34, 0.50, 0.45)
C_CAST = (0.48, 0.49, 0.50)        # cast-iron housing grey
C_OIL = (0.24, 0.22, 0.20)         # oiled dark iron at joints & sockets
C_BARE = (0.86, 0.88, 0.90)        # polished bare steel where ore runs & bolts
C_RUST = (0.58, 0.30, 0.18)        # rust under paint edges
C_BRASS_WARM = (0.78, 0.58, 0.34)  # aged brass bezel/brow trim matching stand-in identity


def setup_waking_slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.56}
    common.SLOTS["lamp"] = {"color": "ffbe4d", "emit": 2.4, "rough": 0.18}


def _add_hex_ring_bolts(part, cx, cy, cz, r, count, normal_axis="z", bolt_r=0.11, bolt_h=0.12, color=C_BARE):
    for i in range(count):
        a = math.tau * i / count
        if normal_axis == "z":
            w2.hex_bolt(part, "steel", (cx + math.cos(a) * r, cy + math.sin(a) * r, cz), (0, 0, 1), r=bolt_r, h=bolt_h, color=color)
        else:
            w2.hex_bolt(part, "steel", (cx + math.cos(a) * r, cy, cz + math.sin(a) * r), (0, 1, 0), r=bolt_r, h=bolt_h, color=color)


def _add_iris_leaf(part, center_z, inner_r, outer_r, angle, thick=0.16):
    """Single overlapping beveled steel aperture blade around the lamp-glass eye."""
    a0 = angle - 0.18
    a1 = angle + 0.42
    p0 = (math.cos(a0) * inner_r, math.sin(a0) * inner_r, center_z + 0.02)
    p1 = (math.cos(a1) * (inner_r + 0.36), math.sin(a1) * (inner_r + 0.36), center_z - 0.04)
    p2 = (math.cos(a1) * outer_r, math.sin(a1) * outer_r, center_z + 0.04)
    p3 = (math.cos(a0) * (outer_r - 0.12), math.sin(a0) * (outer_r - 0.12), center_z + 0.09)
    col = C_OIL if int(round(angle * 3.0)) % 2 == 0 else C_CAST
    w2.slab_quad(part, "steel", p0, p1, p2, p3, thick, color=col)
    # Bright polished bare-steel inner leading edge catching eye glow!
    e0 = (math.cos(a0) * inner_r, math.sin(a0) * inner_r, center_z + 0.07)
    e1 = (math.cos(a1) * (inner_r + 0.32), math.sin(a1) * (inner_r + 0.32), center_z + 0.02)
    gbeam(part, "steel", e0, e1, 0.075, C_BARE)


def _build_head_body(root):
    p = Part("HeadBody")
    lamp = Part("HeadLamp")

    # 1. Main cast-iron bell housing (~10.8 m across at equator, stepped profile, zero blob sphere!)
    # Lower skirt -> waist -> flanged belly -> shoulder -> upper dome -> top mounting collar
    mcyl(p, "steel", 4.65, 5.25, 1.80, 16, (0.0, -1.05, 0.0), color=C_CAST)
    mcyl(p, "steel", 5.25, 5.38, 1.50, 16, (0.0, 0.55, 0.0), color=C_MINT)
    mcyl(p, "steel", 5.38, 4.72, 1.35, 16, (0.0, 1.92, 0.0), color=C_MINT_DK)
    mcyl(p, "steel", 4.72, 3.65, 0.95, 16, (0.0, 3.02, 0.0), color=C_RUST)
    mcyl(p, "steel", 3.65, 2.95, 0.65, 16, (0.0, 3.72, 0.0), color=C_OIL)
    # Heavy bolted equatorial belly flange ring
    w2.ring_g(p, "steel", 4.85, 5.62, 0.54, segs=20, at=(0.0, 0.10, 0.0), color=C_BRASS_WARM)
    _add_hex_ring_bolts(p, 0.0, 0.38, 0.0, 5.32, 16, normal_axis="y", bolt_r=0.14, bolt_h=0.14, color=C_BARE)
    # Recessed dark iron upper collar band (removed protruding glowing hoop ears)
    w2.ring_g(p, "steel", 4.65, 5.02, 0.24, segs=24, at=(0.0, 1.98, 0.0), color=C_OIL)

    # 8 radial vertical cast stiffening ribs around the bell back & flanks
    for i in range(8):
        a = math.tau * i / 8.0 + math.pi / 8.0
        if math.cos(a) > 0.62:  # leave front open for the eye housing!
            continue
        sx, sz = math.sin(a), math.cos(a)
        gbeam(p, "steel", (sx * 4.95, -1.65, sz * 4.95), (sx * 4.55, 2.85, sz * 4.55), 0.52, C_RUST if i % 2 else C_CAST)

    # Rear counterweight / maintenance hatch on -Z back face (detail from behind!)
    cbox(p, "steel", (4.6, 3.2, 1.25), (0.0, 0.35, -4.95), C_MINT_DK, ch=0.06)
    cbox(p, "steel", (3.8, 2.4, 0.36), (0.0, 0.35, -5.58), C_OIL, ch=0.04)
    for bx in (-1.55, 0.0, 1.55):
        for by in (-0.65, 1.35):
            w2.hex_bolt(p, "steel", (bx, by, -5.75), (0, 0, -1), r=0.13, h=0.12, color=C_BARE)

    # 2. Shoulder cheeks joining hinge bosses at (+-4.2, -0.3, 2.9) solidly into bell housing!
    for sx in (-1.0, 1.0):
        gbeam(p, "steel", (sx * 3.1, 0.0, 1.4), (sx * 4.2, -0.3, 2.9), 1.45, C_CAST)
        mcyl(p, "steel", 1.18, 1.18, 1.35, 14, (sx * 4.2, -0.3, 2.9), rot=(math.pi / 2, 0, 0), color=C_OIL)
        w2.ring_g(p, "steel", 0.96, 1.42, 0.42, segs=14, at=(sx * 4.2, -0.3, 2.9), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)

    # 3. Forward cast-iron eye turret & deep socket extending toward +Z (front of eye z=+6.6 m!)
    cbox(p, "steel", (6.2, 4.9, 2.6), (0.0, 0.05, 3.65), C_MINT, ch=0.08)
    # Break up big flat turret flanks with a bent riveted cover plate, repair iron patch, and curved hoses!
    for sx in (-1.0, 1.0):
        # Bent riveted cover plate sitting on side cheek
        mbox(p, "steel", (0.28, 2.35, 1.75), (sx * 3.16, 0.52, 3.55), (0.0, 0.0, sx * 0.08), color=C_CAST)
        for rz in (2.92, 4.18):
            for ry in (-0.32, 1.32):
                w2.hex_bolt(p, "steel", (sx * 3.30, ry, rz), (sx, 0, 0), r=0.08, h=0.14, color=C_BARE)
        # Bolted repair patch sheet overlapping lower side seam
        cbox(p, "steel", (0.22, 1.12, 1.48), (sx * 3.14, -1.25, 3.65), C_RUST if sx < 0 else C_OIL, ch=0.025)
        for rz in (3.10, 4.20):
            w2.hex_bolt(p, "steel", (sx * 3.24, -1.25, rz), (sx, 0, 0), r=0.07, h=0.12, color=C_BARE)
        # Thick curved hydraulic hoses bridging bell housing cheek -> jaw hinge boss!
        w2.cable_tube(p, "steel", [
            (sx * 3.10, 1.85, 2.40),
            (sx * 4.15, 1.70, 2.55),
            (sx * 4.70, 0.85, 2.75),
            (sx * 4.55, 0.15, 2.85),
        ], r=0.16, segs=8, color=C_OIL)
        w2.cable_tube(p, "steel", [
            (sx * 3.10, 1.35, 2.00),
            (sx * 4.35, 1.15, 2.15),
            (sx * 4.95, 0.45, 2.45),
            (sx * 4.60, -0.15, 2.75),
        ], r=0.11, segs=6, color=C_RUST)
    mcyl(p, "steel", 2.95, 2.65, 1.95, 20, (0.0, 0.0, 4.85), rot=(math.pi / 2, 0, 0), color=C_CAST)
    mcyl(p, "steel", 2.55, 2.38, 0.90, 20, (0.0, 0.0, 5.55), rot=(math.pi / 2, 0, 0), color=C_OIL)
    # Heavy outer aged-brass / warm-iron socket bezel collar + 16 bare-steel bolts
    w2.ring_g(p, "steel", 2.02, 2.74, 0.62, segs=24, at=(0.0, 0.0, 5.72), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)
    _add_hex_ring_bolts(p, 0.0, 0.0, 6.02, 2.42, 16, normal_axis="z", bolt_r=0.11, bolt_h=0.12, color=C_BARE)

    # Inner recessed glowing amber guide ring matching stand-in (_hoop r=1.54 at z=5.65)
    w2.ring_g(lamp, "lamp", 1.56, 1.80, 0.22, segs=24, at=(0.0, 0.0, 5.82), rot=(math.pi / 2, 0, 0))

    # 4. REAL IRIS OF 12 OVERLAPPING STEEL LEAVES around the bright lamp-glass eye!
    for i in range(12):
        ang = math.tau * i / 12.0
        _add_iris_leaf(p, center_z=5.94, inner_r=1.18, outer_r=2.14, angle=ang, thick=0.14)

    # 5. Bright convex lamp-glass eye lens (keeps stand-in's luminous gaze at z=+5.7..6.55!)
    lamp.cyl("lamp", 1.62, 1.48, 0.62, segs=20, loc=g(0.0, 0.0, 5.86), rot=(math.pi / 2, 0, 0))
    lamp.cyl("lamp", 1.42, 1.05, 0.42, segs=20, loc=g(0.0, 0.0, 6.26), rot=(math.pi / 2, 0, 0))
    # Crisp oiled dark-iron pupil shutter disc at front z=+6.60 m + tiny bright catchlight glint
    mcyl(p, "steel", 0.54, 0.48, 0.34, 16, (0.0, 0.0, 6.46), rot=(math.pi / 2, 0, 0), color=C_OIL)
    w2.ring_g(p, "steel", 0.42, 0.58, 0.14, segs=16, at=(0.0, 0.0, 6.56), rot=(math.pi / 2, 0, 0), color=C_BARE)
    cbox(lamp, "lamp", (0.34, 0.34, 0.14), (0.30, 0.30, 6.64), (1.0, 0.96, 0.78), ch=0.02)

    # 6. Heavy sloping riveted brow visor plates (iconic edge-on silhouette!)
    for sx in (-1.0, 1.0):
        # Main brow plate
        mbox(p, "steel", (4.7, 0.86, 1.75), (sx * 2.15, 2.38, 4.55), (0.08, 0.0, -sx * 0.14), color=C_BRASS_WARM)
        mbox(p, "steel", (4.2, 0.28, 1.35), (sx * 2.10, 2.86, 4.42), (0.08, 0.0, -sx * 0.14), color=C_MINT)
        for bx in (0.6, 1.9, 3.2):
            by = 2.38 - (bx - 2.15) * 0.14
            w2.hex_bolt(p, "steel", (sx * bx, by, 5.42), (0, 0, 1), r=0.10, h=0.22, color=C_BARE)

    # Vertical oil-drip rust streaks under socket rim
    for ox in (-1.2, -0.45, 0.55, 1.35):
        cbox(p, "steel", (0.28, 0.52, 0.16), (ox, -2.18, 5.38), C_OIL, ch=0.01)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(0.0, 0.0, 0.0), parent=root)


def _build_jaw(root, side, name):
    """5 m hinged sorting pincer jaw pivoted at (side*4.2, -0.3, 2.9), axis +Z."""
    px, py, pz = side * 4.2, -0.3, 2.9
    p = Part(name)
    lamp = Part(name + "Lamp")

    # Cast hinge boss & bolted pivot cap
    mcyl(p, "steel", 1.30, 1.30, 1.60, 16, (px, py, pz), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)
    mcyl(p, "steel", 0.84, 0.84, 1.88, 12, (px, py, pz), rot=(math.pi / 2, 0, 0), color=C_OIL)
    w2.hex_bolt(p, "steel", (px, py, pz + 0.94), (0, 0, 1), r=0.34, h=0.20, color=C_BARE)
    w2.hex_bolt(p, "steel", (px, py, pz - 0.94), (0, 0, -1), r=0.34, h=0.20, color=C_BARE)

    # Heavy curved arm sweeping 5 m down from hinge to tip
    gbeam(p, "steel", (px, py - 0.65, pz), (px + side * 0.12, py - 2.95, pz), 1.28, C_MINT_DK)
    gbeam(p, "steel", (px + side * 0.12, py - 2.85, pz), (px - side * 0.72, py - 4.72, pz), 1.12, C_CAST)
    # Tapered inward-turned sorting scoop blade (polished bare steel inner face where ore rubs!)
    mbox(p, "steel", (2.60, 0.82, 1.72), (px - side * 0.82, py - 4.78, pz), (0.0, 0.0, side * 0.44), color=C_BRASS_WARM)
    mbox(p, "steel", (2.25, 0.34, 1.48), (px - side * 0.92, py - 4.38, pz), (0.0, 0.0, side * 0.44), color=C_BARE)
    # Outer worn rivets along jaw shoulder
    for ry in (-1.55, -2.45):
        w2.hex_bolt(p, "steel", (px + side * 0.62, py + ry, pz + 0.35), (side, 0, 0), r=0.11, h=0.14, color=C_BARE)
    # Recessed iron bulkhead cage + cross-bars over dirty-amber glass leg lamp (NOT a white box!)
    cbox(p, "steel", (0.58, 2.38, 0.24), (px, py - 2.75, pz + 0.62), C_OIL, ch=0.02)
    cbox(lamp, "lamp", (0.34, 2.06, 0.18), (px, py - 2.75, pz + 0.72), (0.72, 0.46, 0.18), ch=0.015)
    # Protective cast cage rails across dirty amber glass
    for by in (-1.82, -2.28, -2.75, -3.22, -3.68):
        cbox(p, "steel", (0.56, 0.09, 0.12), (px, py + by, pz + 0.82), C_OIL, ch=0.01)
    for ox in (-0.22, 0.22):
        cbox(p, "steel", (0.09, 2.26, 0.12), (px + ox, py - 2.75, pz + 0.81), C_RUST, ch=0.01)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    jaw_obj = p.to_object(origin=g(px, py, pz), parent=root)
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(px, py, pz), parent=jaw_obj)


def _build_rotor(root):
    """Underside sorting vane rotor ring at (0, -1.1, 0), spins around +Y."""
    p = Part("Rotor")
    w2.ring_g(p, "steel", 2.85, 3.68, 0.62, segs=18, at=(0.0, -1.1, 0.0), color=C_OIL)
    w2.ring_g(p, "steel", 2.55, 3.05, 0.34, segs=18, at=(0.0, -1.35, 0.0), color=C_BARE)
    for i in range(8):
        a = math.tau * i / 8.0
        sx, sz = math.sin(a), math.cos(a)
        gbeam(p, "steel", (sx * 2.2, -1.15, sz * 2.2), (sx * 4.35, -1.45, sz * 4.35), 0.38, C_BARE if i % 2 else C_CAST)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, -1.1, 0.0), parent=root)


def main():
    setup_waking_slots()
    root = common.empty("WakingEyeHead")
    _build_head_body(root)
    _build_jaw(root, -1.0, "Jaw_L")
    _build_jaw(root, 1.0, "Jaw_R")
    _build_rotor(root)

    dst = os.path.join(common.MODELS, "bosses", "waking_eye_head.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_eye_head: {common.tri_total(root)} tris")


if __name__ == "__main__":
    main()
