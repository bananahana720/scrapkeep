"""Secret housing #5b (World 2): w2_column_nook.glb + _mid + _far + _solid.

Basalt columns that fell away leaving a hollow, with the fallen hex prisms lying in front:
  - Opening (Godot -Z mouth): 6.3 m wide x 5.2 m high, dead-level floor at y = 0.0.
  - Inner chamber:            9.0 m wide x 6.0 m high x 8.0 m deep (+Z into columns).
  - Fits secret front `caisson_plate` (6.1 x 5.0 x 0.77 m).
  - Foot reaches -2.5 m below floor with stepped column plinths and fallen hex columns
    flanking the front left & right (middle 6 m clear for 30 m/s ball!).
  - Uses `world_rock` cover VC (R=dust on flat broken hex tops, G=wet low seams, B=varnish)
    + `sluice_iron` interior bracket & `w2_timber_beam` miner crate (strictly 3 draws!).
"""
import math
import os
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_DIR = os.path.normpath(os.path.join(HERE, ".."))
W1_DIR = os.path.join(BLENDER_DIR, "world_one")
for _d in (HERE, BLENDER_DIR, W1_DIR):
    if _d not in sys.path:
        sys.path.insert(0, _d)

import _scan_rock as sr  # noqa: E402
from _ph_common import Part, cbox, hn  # noqa: E402
import common  # noqa: E402


def _setup_slots():
    common.reset()
    common.SLOTS["world_rock"] = {"vc": True, "rough": 0.90, "metal": 0.0}
    common.SLOTS["world_rock_loose"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["w2_timber_beam"] = {"vc": True, "rough": 0.88, "metal": 0.0}
    common.SLOTS["sluice_iron"] = {"vc": True, "rough": 0.66, "metal": 0.56}


def _hex_col(part, cx, cy_bot, cy_top, cz, r=0.82, sides=6, rot=(0.0, 0.0, 0.0), slot="world_rock"):
    """Closed manifold fractured basalt column prism (5-, 6-, or 7-sided)."""
    h = max(0.5, cy_top - cy_bot)
    cy = 0.5 * (cy_bot + cy_top)
    m = common.mtx(sr.g(cx, cy, cz), rot)
    ring_b, ring_t = [], []
    for i in range(sides):
        a = i * math.tau / sides + (0.14 if sides == 5 else (0.08 if sides == 7 else 0.0))
        rr = r * (0.90 + 0.18 * hn(i, int(cx * 3), int(cz * 3)))
        ring_b.append(part.bm.verts.new(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, -h * 0.5))))
        top_j = (hn(i + 7, int(cx * 5), int(cz * 5)) - 0.5) * 0.34
        ring_t.append(part.bm.verts.new(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, h * 0.5 + top_j))))
    faces = []
    for i in range(sides):
        inext = (i + 1) % sides
        faces.append(part.bm.faces.new((ring_b[i], ring_b[inext], ring_t[inext], ring_t[i])))
    faces.append(part.bm.faces.new(list(reversed(ring_b))))
    faces.append(part.bm.faces.new(ring_t))
    part.paint(faces, slot, (0.2, 0.1, 0.5))


def _paint_basalt_vc(part):
    col_layer = part.col
    for f in part.bm.faces:
        if part.slots[f.material_index] not in ("world_rock", "world_rock_loose"):
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        ny = f.normal.z
        # R=dust on broken flat hex tops & floor, G=wet near foot & inside, B=dark varnish on steep shafts
        r = max(0.0, min(1.0, (0.72 + 0.18 * hn(int(gx * 2), int(gz * 2))) if ny > 0.52 else (0.10 + 0.16 * hn(int(gy), int(gx * 2)))))
        g_w = max(0.0, min(1.0, (0.58 + 0.22 * hn(int(gx * 3), int(gz * 3))) if (gy < 1.3 and gz > -1.0) else 0.08))
        b = max(0.0, min(1.0, (0.68 + 0.22 * hn(int(gy * 2), int(gz * 2))) if abs(ny) < 0.38 else 0.18))
        out = (r, g_w, b, 1.0)
        for lp in f.loops:
            lp[col_layer] = out


def _export_lod(tag, max_tris, detail=True, far_mode=False):
    root = common.empty(tag)
    p = Part("Columns")

    # Flush dead-level floor at y = 0.0 (buried to y = -2.5 m)
    cbox(p, "world_rock", (14.5, 2.50, 12.0), (0.0, -1.25, 3.8), (0.82, 0.18, 0.10), ch=0.0)

    # Irregular staggered basalt columns (diameters 0.6..1.4 m, varied heights 3..13.5 m,
    # broken Z offsets!) so there are ZERO dead-straight vertical seams left or right of the opening!
    jamb_specs_l = [
        (-3.65, 6.2, -0.15, 0.42, 6, (0.04, 0.0, 0.05)),
        (-4.15, 8.9, -0.78, 0.62, 5, (-0.03, 0.0, -0.04)),
        (-4.65, 11.4, 0.35, 0.68, 6, (0.02, 0.0, 0.03)),
        (-5.55, 7.6, -0.42, 0.52, 7, (-0.04, 0.0, 0.06)),
        (-6.20, 12.1, 0.55, 0.66, 6, (0.03, 0.0, -0.02)),
        (-7.15, 5.4, -0.18, 0.48, 5, (0.05, 0.0, -0.06)),
        (-7.95, 3.8, 0.40, 0.34, 6, (-0.02, 0.0, 0.04)),
    ]
    jamb_specs_r = [
        (3.55, 5.6, 0.25, 0.36, 5, (-0.04, 0.0, -0.05)),
        (4.10, 9.8, -0.68, 0.66, 6, (0.03, 0.0, 0.04)),
        (4.95, 7.2, 0.45, 0.50, 7, (-0.02, 0.0, -0.03)),
        (5.75, 12.6, -0.35, 0.70, 6, (0.04, 0.0, 0.05)),
        (6.60, 8.1, 0.62, 0.58, 5, (-0.03, 0.0, -0.04)),
        (7.45, 4.7, -0.25, 0.42, 6, (0.02, 0.0, 0.06)),
        (8.15, 3.3, 0.32, 0.32, 5, (-0.05, 0.0, -0.02)),
    ]
    step_j = 1 if detail else (1 if not far_mode else 2)
    for specs in (jamb_specs_l, jamb_specs_r):
        for i, (cx, h_top, cz, rr, sides, tilt) in enumerate(specs):
            if far_mode and i % 2 == 1 and i != len(specs) - 1:
                continue
            r_use = rr * (1.25 if far_mode else 1.0)
            _hex_col(p, cx, -2.5, h_top, cz, r=r_use, sides=sides, rot=tilt)
    # Extra inner cheek corner columns to stagger the interior transition
    for sx in (-1.0, 1.0):
        _hex_col(p, sx * 4.55, -2.5, 6.8 + (1.2 if sx > 0 else 0.0), 1.35, r=0.68 if not far_mode else 1.1, sides=6)
        _hex_col(p, sx * 5.20, -2.5, 10.6 - (0.8 if sx > 0 else 0.0), 2.55, r=0.72 if not far_mode else 1.2, sides=5)

    col_step = 1.35 if detail else (2.1 if not far_mode else 2.8)
    for sx in (-1.0, 1.0):
        z = 3.2
        k = 0
        while z <= 8.8:
            cx = sx * (5.25 + 0.65 * hn(17 + k, int(sx + 2)))
            h_top = 7.4 + 5.6 * hn(23 + k, int(sx + 2))
            rr = (0.42 + 0.30 * hn(31 + k, int(sx + 2))) * (1.65 if far_mode else 1.35)
            _hex_col(p, cx, -2.5, h_top, z, r=rr, sides=(5, 6, 7)[k % 3])
            z += col_step
            k += 1

    # Thick back column wall strictly behind gz = +8.0 m
    x = -5.6
    k = 0
    while x <= 5.6:
        h_top = 8.4 + 4.4 * hn(41, k)
        _hex_col(p, x, -2.5, h_top, 8.95 + 0.55 * hn(43, k), r=1.05 if not far_mode else 1.35, sides=6 if k % 2 else 5)
        x += col_step
        k += 1

    # Stepped overhanging lintel columns forming the natural cave roof above y = 5.6 m (opening clear to 5.2 m!)
    for i in range(6 if not far_mode else 4):
        rx = -4.2 + i * (8.4 / max(1, (5 if not far_mode else 3)))
        _hex_col(p, rx, 5.75, 9.8 + 2.6 * hn(61, i), 1.4, r=1.58 if far_mode else 1.05, sides=6)
        _hex_col(p, rx, 6.20, 10.6 + 2.2 * hn(67, i), 4.8, r=1.62 if far_mode else 1.25, sides=6)
        _hex_col(p, rx, 6.10, 10.0 + 2.4 * hn(71, i), 7.2, r=1.62 if far_mode else 1.20, sides=6)
    # Two bridging shoulder columns locking roof lintels directly into left & right walls in all LODs
    if far_mode:
        for sx in (-1.0, 1.0):
            _hex_col(p, sx * 4.95, 5.60, 10.2, 4.6, r=1.55, sides=6)
            _hex_col(p, sx * 4.95, 5.60, 10.0, 1.8, r=1.55, sides=6)

    # Physical 40 m hint: snapped fallen basalt columns resting solidly on forward flank rock skirts
    # Tagged `world_rock_loose` so the shared rock shader gives them tilted beds!
    for sx in (-1.0, 1.0):
        cbox(p, "world_rock", (4.2, 2.50, 5.6), (sx * 5.8, -1.25, -3.5), (0.82, 0.18, 0.10), ch=0.0)
    fallen = [
        (-5.2, 0.42, -3.4, 3.8, 0.62, (1.52, 0.08, 0.45)),
        (-6.4, 0.38, -4.8, 2.9, 0.48, (1.48, -0.05, 0.92)),
        (5.4, 0.44, -3.8, 4.1, 0.68, (1.54, 0.06, -0.52)),
        (6.6, 0.38, -2.6, 2.6, 0.42, (1.44, -0.10, -1.15)),
    ]
    for fx, fy, fz, fl, fr, frot in fallen[: (4 if not far_mode else 2)]:
        _hex_col(p, fx, fy - fl * 0.5, fy + fl * 0.5, fz, r=fr, sides=6, rot=frot, slot="world_rock_loose")

    # Story inside (tucked left, middle 6 m clear): timber crate & iron wall cleat on corner timber post
    cbox(p, "w2_timber_beam", (0.95, 0.85, 0.95), (-3.55, 0.42, 5.2), (0.62, 0.48, 0.34), ch=0.0 if far_mode else 0.02)
    cbox(p, "w2_timber_beam", (0.28, 2.70, 0.28), (-3.80, 1.25, 3.6), (0.50, 0.38, 0.28), ch=0.0 if far_mode else 0.015)
    cbox(p, "sluice_iron", (0.32, 0.38, 0.32), (-3.72, 2.4, 3.6), (0.48, 0.28, 0.18), ch=0.0 if far_mode else 0.02)

    _paint_basalt_vc(p)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    obj = p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.keep_single_color_attr(obj, "Color")
    sr.print_stats(root, tag, max_tris=max_tris)
    common.export(root, os.path.join(common.MODELS, "world_two", f"{tag}.glb"))


def _export_solid():
    root = common.empty("w2_column_nook_solid")
    p = Part("Solid")
    cbox(p, "world_rock", (14.5, 2.5, 12.0), (0.0, -1.25, 3.8), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (4.0, 10.5, 10.5), (-5.2, 5.25, 4.0), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (4.0, 10.5, 10.5), (5.2, 5.25, 4.0), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (13.0, 4.2, 9.5), (0.0, 7.6, 4.2), (0.5, 0.0, 0.0), ch=0.0)
    cbox(p, "world_rock", (14.0, 10.5, 2.8), (0.0, 5.25, 9.4), (0.5, 0.0, 0.0), ch=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=(0.0, 0.0, 0.0), parent=root)
    sr.print_stats(root, "w2_column_nook_solid", max_tris=600)
    common.export(root, os.path.join(common.MODELS, "world_two", "w2_column_nook_solid.glb"))


def build_all():
    _setup_slots()
    _export_lod("w2_column_nook", max_tris=14000, detail=True, far_mode=False)
    _export_lod("w2_column_nook_mid", max_tris=4000, detail=False, far_mode=False)
    _export_lod("w2_column_nook_far", max_tris=1000, detail=False, far_mode=True)
    _export_solid()


if __name__ == "__main__":
    build_all()
