"""Brindle's foundry: fd_bundle.glb (3.6 m across).

A lump of the player's own stolen armour plates chained together round a big,
clean-teal lifting eye. Shapes match src/build/crafted_ball_gear.gd `chunk_mesh`
(`hull_patch`, `press_canister`, `gusset_bracket`, `copper_spool`) scaled up ~4.1x.

Nodes:
  - `Bundle`: stolen armour chunks + forged interlocking iron chain wrap + top shackle
  - `Eye`   : clean standout teal lifting ring (inner radius 1.47 m, outer radius 1.79 m,
              diameter 3.58 m across in the horizontal XZ plane matching crane_load.gd)

Budget: <= 4,000 tris, <= 3 draws total (Bundle: sluice_iron + signal_orange; Eye: teal_paint).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_bundle.py
"""
import math
import os
import sys

from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, g, grot_mat, gtorus, chain_link  # noqa: E402
import common  # noqa: E402


def _add_local_box(p, slot, xf, size_g, color):
    import bmesh
    s = Matrix.Diagonal((size_g[0], size_g[2], size_g[1], 1.0))
    r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=xf @ s)
    return p.paint(p._faces(r["verts"]), slot, color)


def _add_local_cyl(p, slot, xf, r1, r2, depth, segs, color, local_pos=(0, 0, 0), local_rot=(0, 0, 0)):
    import bmesh
    lm = grot_mat(local_pos, local_rot)
    r = bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=segs,
                              radius1=r1, radius2=r2, depth=depth, matrix=xf @ lm)
    return p.paint(p._faces(r["verts"]), slot, color)


def _chunk_hull_patch(p, xf, sc):
    """Exact proportions of crafted_ball_gear.gd `_build_hull_patch`."""
    _add_local_box(p, "sluice_iron", xf @ grot_mat((0.0, 0.012 * sc, 0.0)), (0.32 * sc, 0.12 * sc, 0.36 * sc), fc.C_ARMOUR_CREAM)
    _add_local_box(p, "signal_orange", xf @ grot_mat((0.0, 0.075 * sc, 0.0)), (0.21 * sc, 0.05 * sc, 0.25 * sc), fc.C_ARMOUR_ORANGE)
    _add_local_box(p, "sluice_iron", xf @ grot_mat((0.0, 0.106 * sc, 0.0)), (0.27 * sc, 0.038 * sc, 0.08 * sc), fc.C_IRON_BRIGHT)
    for sx in (-0.11, 0.11):
        for sz in (-0.13, 0.13):
            _add_local_cyl(p, "sluice_iron", xf, 0.022 * sc, 0.026 * sc, 0.038 * sc, 5, fc.C_BRASS,
                           local_pos=(sx * sc, 0.082 * sc, sz * sc))


def _chunk_press_canister(p, xf, sc):
    """Exact proportions of crafted_ball_gear.gd `_build_press_canister`."""
    _add_local_box(p, "sluice_iron", xf @ grot_mat((0.0, -0.005 * sc, 0.0)), (0.30 * sc, 0.08 * sc, 0.20 * sc), fc.C_IRON_DK)
    _add_local_cyl(p, "signal_orange", xf, 0.095 * sc, 0.095 * sc, 0.27 * sc, 8, fc.C_ARMOUR_ORANGE,
                   local_pos=(0.0, 0.085 * sc, 0.0), local_rot=(0.0, 0.0, math.pi * 0.5))
    for sx in (-0.15, 0.15):
        _add_local_cyl(p, "sluice_iron", xf, 0.06 * sc, 0.092 * sc, 0.04 * sc, 8, fc.C_BRASS,
                       local_pos=(sx * sc, 0.085 * sc, 0.0),
                       local_rot=(0.0, 0.0, math.pi * 0.5 if sx < 0 else -math.pi * 0.5))
    for sx in (-0.075, 0.075):
        _add_local_cyl(p, "sluice_iron", xf, 0.106 * sc, 0.106 * sc, 0.038 * sc, 8, fc.C_IRON_DK,
                       local_pos=(sx * sc, 0.085 * sc, 0.0), local_rot=(0.0, 0.0, math.pi * 0.5))
    _add_local_cyl(p, "sluice_iron", xf, 0.028 * sc, 0.036 * sc, 0.048 * sc, 5, fc.C_BRASS,
                   local_pos=(0.0, 0.19 * sc, 0.0))


def _chunk_gusset_bracket(p, xf, sc):
    """Exact proportions of crafted_ball_gear.gd `_build_gusset_bracket`."""
    _add_local_box(p, "sluice_iron", xf @ grot_mat((0.0, 0.004 * sc, 0.0)), (0.32 * sc, 0.092 * sc, 0.34 * sc), fc.C_IRON_MID)
    _add_local_box(p, "sluice_iron", xf @ grot_mat((0.0, 0.098 * sc, -0.108 * sc)), (0.29 * sc, 0.165 * sc, 0.082 * sc), fc.C_ARMOUR_CREAM)
    for sx in (-0.092, 0.0, 0.092):
        _add_local_box(p, "sluice_iron", xf @ grot_mat((sx * sc, 0.074 * sc, 0.008 * sc), (0.58, 0.0, 0.0)),
                       (0.036 * sc, 0.135 * sc, 0.145 * sc), fc.C_IRON_DK)
    for sx in (-0.105, 0.105):
        _add_local_cyl(p, "sluice_iron", xf, 0.024 * sc, 0.028 * sc, 0.034 * sc, 5, fc.C_BRASS,
                       local_pos=(sx * sc, 0.056 * sc, 0.108 * sc))


def _chunk_copper_spool(p, xf, sc):
    """Exact proportions of crafted_ball_gear.gd `_build_copper_spool`."""
    _add_local_cyl(p, "sluice_iron", xf, 0.165 * sc, 0.175 * sc, 0.072 * sc, 8, fc.C_IRON_DK,
                   local_pos=(0.0, 0.002 * sc, 0.0))
    _add_local_cyl(p, "signal_orange", xf, 0.115 * sc, 0.115 * sc, 0.10 * sc, 8, fc.C_COPPER,
                   local_pos=(0.0, 0.072 * sc, 0.0))
    for dy in (0.048, 0.096):
        _add_local_cyl(p, "sluice_iron", xf, 0.13 * sc, 0.13 * sc, 0.02 * sc, 8, fc.C_BRASS,
                       local_pos=(0.0, dy * sc, 0.0))
    _add_local_cyl(p, "sluice_iron", xf, 0.155 * sc, 0.165 * sc, 0.046 * sc, 8, fc.C_IRON_MID,
                   local_pos=(0.0, 0.14 * sc, 0.0))
    _add_local_cyl(p, "sluice_iron", xf, 0.044 * sc, 0.056 * sc, 0.042 * sc, 5, fc.C_BRASS,
                   local_pos=(0.0, 0.18 * sc, 0.0))


def _add_bundle(root):
    p = Part("Bundle")
    # Solid inner salvaged armour core sphere/octagonal block so zero gaps show between chunks
    _add_local_cyl(p, "sluice_iron", grot_mat((0, 0, 0)), 0.96, 0.96, 1.48, 12, fc.C_IRON_DK)
    _add_local_cyl(p, "sluice_iron", grot_mat((0, 0.86, 0)), 0.96, 0.56, 0.28, 12, fc.C_IRON_DK)
    _add_local_cyl(p, "sluice_iron", grot_mat((0, -0.86, 0)), 0.56, 0.96, 0.28, 12, fc.C_IRON_DK)

    # 12 stolen player-armour chunks packed around the core in two staggered rows (matching crane_load.gd!)
    builders = [_chunk_hull_patch, _chunk_press_canister, _chunk_gusset_bracket, _chunk_copper_spool]
    sc = 4.0
    for i in range(12):
        row = 1.0 if i < 6 else -1.0
        yaw = (i % 6) * math.tau / 6.0 + (0.26 if row > 0 else -0.26)
        pitch = 1.57 - row * 0.42
        # Build rotation pointing chunk +Y outward radially from origin
        rot_m = grot_mat((0, 0, 0), (0, yaw, 0)) @ grot_mat((0, 0, 0), (pitch, 0, 0))
        out_dir = (rot_m.to_3x3() @ Vector(g(0, 1, 0))).normalized()
        pos_b = out_dir * 0.94 + Vector(g(0, row * 0.22, 0))
        rot_m.translation = pos_b
        builders[i % 4](p, rot_m, sc)

    # Forged iron chain bands cinching the stolen chunks together in two crossed vertical loops!
    for band_yaw in (0.0, math.pi * 0.5):
        n_links = 10
        r_chain = 1.38
        for k in range(n_links):
            ang = math.tau * k / n_links
            px = math.cos(band_yaw) * (r_chain * math.cos(ang))
            pz = math.sin(band_yaw) * (r_chain * math.cos(ang))
            py = r_chain * 0.88 * math.sin(ang)
            twist = (math.pi * 0.5) if (k % 2 == 0) else 0.0
            # Tangent around loop
            chain_link(p, "sluice_iron", (px, py, pz), (twist, -band_yaw, ang + math.pi * 0.5),
                       length=0.58, width=0.32, wire_r=0.058, segs_bend=3, segs_tube=4,
                       color=fc.C_IRON_MID if k % 3 == 0 else fc.C_IRON_DK)

    # Horizontal waist chain + forged radial gusset lugs gripping the outer teal lifting eye cleanly
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        # Stout welded bridge bar connecting core armor pack straight into the teal Eye (R=1.47)
        p.beam("sluice_iron",
               g(math.cos(a) * 0.85, 0.0, math.sin(a) * 0.85),
               g(math.cos(a) * 1.56, 0.0, math.sin(a) * 1.56),
               0.24, 0.16, color=fc.C_IRON_DK)
        _add_local_cyl(p, "sluice_iron", grot_mat((math.cos(a) * 1.48, 0.0, math.sin(a) * 1.48)),
                       0.20, 0.20, 0.36, 8, fc.C_BRASS_DK)

    # Top forged lifting shackle pin (where the magnet cable grabs the bundle)
    gtorus(p, "sluice_iron", 0.34, 0.075, segs_major=12, segs_minor=6,
           loc_g=(0.0, 1.32, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_BRIGHT)
    _add_local_box(p, "sluice_iron", grot_mat((0.0, 1.02, 0.0)), (0.48, 0.32, 0.34), fc.C_IRON_DK)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.14)


def _add_eye(root):
    """Exact inner radius 1.47, outer radius 1.79 lifting ring in clean standout teal."""
    p = Part("Eye")
    major = 0.5 * (1.47 + 1.79)   # 1.63 m
    minor = 0.5 * (1.79 - 1.47)   # 0.16 m
    gtorus(p, "teal_paint", major, minor, segs_major=28, segs_minor=8,
           loc_g=(0.0, 0.0, 0.0), color=fc.C_TEAL_EYE)
    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, weather=False)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_bundle")
    _add_bundle(root)
    _add_eye(root)
    fc.export_foundry(root, "fd_bundle", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build()
