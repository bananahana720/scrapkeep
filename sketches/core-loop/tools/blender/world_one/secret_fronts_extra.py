"""Three new breakable secret fronts (matching ph_steel_shutter.glb conventions):
  - barred_window  (6.0 x 6.0 x 0.4 m): barred_window.glb, _broken.glb, _loose.glb (world_one)
  - vault_shutter  (5.6 x 6.0 x 0.5 m): vault_shutter.glb, _broken.glb, _loose.glb (world_one)
  - iron_hatch     (5.6 x 5.6 x 0.5 m): iron_hatch.glb, _broken.glb (hinged open 78 deg, world_three)

Pivot: bottom centre (0, 0, 0), front face facing -Z (Godot).
Budget: <= 2,000 tris, <= 2 draws each.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/secret_fronts_extra.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
for _d in (HERE, BLENDER_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

from _ph_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402

C_IRON = (0.34, 0.35, 0.36)
C_IRON_DK = (0.20, 0.21, 0.22)
C_IRON_RUST = (0.50, 0.28, 0.16)
C_IRON_BRIGHT = (0.70, 0.69, 0.66)
C_BRONZE = (0.76, 0.62, 0.38)
C_BRONZE_DK = (0.48, 0.38, 0.24)
C_TEAL = (0.26, 0.44, 0.44)
C_ORANGE = (0.86, 0.36, 0.14)


def _setup_slots():
    common.reset()
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.66, "metal": 0.58}
    common.SLOTS["teal_paint"] = {"vc": True, "rough": 0.58, "metal": 0.26}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.48, "metal": 0.72}


def _export(root, world_dir, name, max_tris=2000):
    bmesh.ops.recalc_face_normals
    dst = os.path.join(common.MODELS, world_dir, f"{name}.glb")
    tris = common.tri_total(root)
    print(f"FRONT_BUDGET {name}: {tris} T (cap {max_tris} T)")
    if tris > max_tris:
        raise SystemExit(f"{name} exceeded budget: {tris}>{max_tris}")
    common.export(root, dst)


def _add_frame(p, w, h, d, t, mat_col, slot="sluice_iron", bottom=True):
    hw = w * 0.5
    cbox(p, slot, (t, h, d), (-hw + t * 0.5, h * 0.5, 0.0), mat_col, ch=0.025)
    cbox(p, slot, (t, h, d), (hw - t * 0.5, h * 0.5, 0.0), mat_col, ch=0.025)
    # Slightly narrower depth & inner span so top/bottom rails NEVER share coplanar faces with jambs!
    cbox(p, slot, (w - 2.0 * t - 0.02, t, d - 0.04), (0.0, h - t * 0.5, 0.0), mat_col, ch=0.025)
    if bottom:
        cbox(p, slot, (w - 2.0 * t - 0.02, t, d - 0.04), (0.0, t * 0.5, 0.0), mat_col, ch=0.025)


def build_barred_window():
    """6.0 x 6.0 x 0.4 m heavy riveted iron bar grate (whole, bent-out broken, loose bars)."""
    # Whole
    _setup_slots()
    r = common.empty("barred_window")
    p = Part("Window")
    _add_frame(p, 6.0, 6.0, 0.40, 0.34, C_IRON_DK)
    # 7 vertical heavy wrought-iron bars + 2 horizontal strap tie-bars
    for i in range(7):
        bx = -2.16 + i * 0.72
        cbox(p, "sluice_iron", (0.14, 5.30, 0.18), (bx, 3.0, 0.0), C_IRON if i % 2 else C_IRON_RUST, ch=0.015)
    for hy in (1.9, 4.1):
        cbox(p, "sluice_iron", (5.28, 0.22, 0.26), (0.0, hy, 0.0), C_IRON_DK, ch=0.015)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "barred_window")

    # Broken: outer frame + bent stumps + two outer bars left standing!
    _setup_slots()
    r = common.empty("barred_window_broken")
    p = Part("WindowBroken")
    _add_frame(p, 6.0, 6.0, 0.40, 0.34, C_IRON_DK)
    for bx in (-2.16, 2.16):
        cbox(p, "sluice_iron", (0.14, 5.30, 0.18), (bx, 3.0, 0.0), C_IRON, ch=0.015)
    for i, bx in enumerate((-1.44, -0.72, 0.0, 0.72, 1.44)):
        gbeam(p, "sluice_iron", (bx, 0.20, 0.0), (bx + (0.18 if i % 2 else -0.18), 1.05 + 0.18 * (i % 3), 0.35), 0.14, C_IRON_RUST)
        gbeam(p, "sluice_iron", (bx, 5.75, 0.0), (bx - (0.14 if i % 2 else -0.14), 4.95 - 0.15 * (i % 2), 0.28), 0.14, C_IRON_BRIGHT)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "barred_window_broken")

    # Loose bar chunk
    _setup_slots()
    r = common.empty("barred_window_loose")
    p = Part("BarLoose")
    cbox(p, "sluice_iron", (0.14, 2.8, 0.18), (0.0, 0.0, 0.0), C_IRON_RUST, ch=0.015, rot=(0.0, 0.0, 1.57))
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "barred_window_loose", max_tris=400)


def build_vault_shutter():
    """5.6 x 6.0 x 0.5 m ribbed industrial vault shutter (whole, twisted broken, loose slat)."""
    # Whole
    _setup_slots()
    r = common.empty("vault_shutter")
    p = Part("Shutter")
    _add_frame(p, 5.6, 6.0, 0.50, 0.36, C_IRON_DK)
    # 8 overlapping steel slats with subtle weathered teal paint in the middle band
    for i in range(8):
        sy = 0.62 + i * 0.68
        slot = "teal_paint" if 2 <= i <= 4 else "sluice_iron"
        col = C_TEAL if slot == "teal_paint" else (C_IRON if i % 2 else C_IRON_RUST)
        cbox(p, slot, (4.84, 0.70, 0.22), (0.0, sy, -0.02 if i % 2 else 0.02), col, ch=0.02)
    # Central lock bar & hand wheel bar
    cbox(p, "sluice_iron", (4.76, 0.24, 0.14), (0.0, 2.30, -0.20), C_IRON_BRIGHT, ch=0.015)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "vault_shutter")

    # Broken: outer guide rails + bent folded slats rolled up at the top
    _setup_slots()
    r = common.empty("vault_shutter_broken")
    p = Part("ShutterBroken")
    _add_frame(p, 5.6, 6.0, 0.50, 0.36, C_IRON_DK, bottom=False)
    cbox(p, "teal_paint", (4.96, 0.70, 0.24), (0.0, 5.20, 0.18), C_TEAL, ch=0.02, rot=(0.45, 0.0, 0.08))
    cbox(p, "sluice_iron", (4.96, 0.68, 0.22), (0.0, 4.65, 0.42), C_IRON_RUST, ch=0.02, rot=(0.82, 0.0, -0.06))
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "vault_shutter_broken")

    # Loose slat
    _setup_slots()
    r = common.empty("vault_shutter_loose")
    p = Part("SlatLoose")
    cbox(p, "teal_paint", (2.4, 0.68, 0.18), (0.0, 0.0, 0.0), C_TEAL, ch=0.02)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
    _export(r, "world_one", "vault_shutter_loose", max_tris=400)


def build_iron_hatch():
    """5.6 x 5.6 x 0.5 m hinged cast-bronze/iron circular-rib hatch (whole closed + broken swung open 78 deg!)."""
    def _add_hatch_frame(p):
        _add_frame(p, 5.6, 5.6, 0.50, 0.38, C_IRON_DK)
        for hy in (1.3, 4.3):
            cbox(p, "cast_bronze", (0.28, 0.62, 0.54), (-2.42, hy, -0.06), C_BRONZE, ch=0.02)

    def _add_door(p, open_deg=0.0):
        # Hinge line along left edge x = -2.42, z = -0.10 (Godot) -> Blender (-2.42, +0.10, z)
        sub = Part("DoorTmp")
        cbox(sub, "sluice_iron", (4.84, 4.84, 0.28), (2.42, 2.80, 0.0), C_IRON, ch=0.03)
        cbox(sub, "cast_bronze", (4.30, 0.28, 0.12), (2.42, 1.40, -0.18), C_BRONZE_DK, ch=0.015)
        cbox(sub, "cast_bronze", (4.30, 0.28, 0.12), (2.42, 4.20, -0.18), C_BRONZE_DK, ch=0.015)
        cbox(sub, "cast_bronze", (0.95, 0.95, 0.16), (2.42, 2.80, -0.20), C_BRONZE, ch=0.03)
        cbox(sub, "sluice_iron", (0.18, 0.92, 0.18), (4.20, 2.80, -0.22), C_IRON_BRIGHT, ch=0.02)
        rot = Matrix.Rotation(math.radians(-open_deg), 4, "Z")
        pivot_b = Vector(g(-2.42, 0.0, -0.10))
        vmap = {}
        for v in sub.bm.verts:
            vmap[v] = p.bm.verts.new(pivot_b + (rot @ v.co))
        for f in sub.bm.faces:
            nf = p.bm.faces.new([vmap[v] for v in f.verts])
            slot = sub.slots[f.material_index]
            p.paint([nf], slot, None)
            for lp, olp in zip(nf.loops, f.loops):
                lp[p.col] = olp[sub.col]
        sub.bm.free()

    for tag, open_deg in (("iron_hatch", 0.0), ("iron_hatch_broken", 78.0)):
        _setup_slots()
        r = common.empty(tag)
        p = Part("Hatch")
        _add_hatch_frame(p)
        _add_door(p, open_deg=open_deg)
        bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
        p.to_object(origin=(0.0, 0.0, 0.0), parent=r)
        _export(r, "world_three", tag)


if __name__ == "__main__":
    build_barred_window()
    build_vault_shutter()
    build_iron_hatch()
