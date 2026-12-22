"""Camp evolving prop 2: bean_a..d (helmet planter climbing over a door, plus _lod1, _lod2).

Conventions:
  - Blender Z-up, front along -Y (-> glTF +Z), origin at bottom center (z=0).
  - Hard hat upside down as pot: 0.50 m across, 0.30 m high, sitting on a brick.
  - Wagon wall lies 0.25 m behind pot middle (Blender +Y = +0.25, glTF -Z = -0.25).
  - States:
    bean_a: earth + one bent shoot 0.12 m.
    bean_b: 0.70 m on a stick, 4 large leaves (0.18-0.25 m).
    bean_c: up a string along the door post, 2.0 m.
    bean_d: 2.6 m up, then 1.6 m sideways to the left (-X) over the door frame, with pods.
"""

import math
import os
import sys

import bmesh
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import parts_kit as pk  # noqa: E402

EXTRA_SLOTS = {
    "prop_helmet": {"rgb": (0.82, 0.62, 0.16), "rough": 0.38, "metal": 0.00},
    "prop_brick":  {"rgb": (0.50, 0.24, 0.16), "rough": 0.92, "metal": 0.00},
    "prop_soil":   {"rgb": (0.20, 0.13, 0.09), "rough": 0.96, "metal": 0.00},
    "prop_stem":   {"rgb": (0.24, 0.44, 0.16), "rough": 0.78, "metal": 0.00},
    "prop_leaf":   {"rgb": (0.20, 0.48, 0.15), "rough": 0.68, "metal": 0.00},
    "prop_pod":    {"rgb": (0.34, 0.56, 0.18), "rough": 0.62, "metal": 0.00},
    "prop_string": {"rgb": (0.72, 0.62, 0.44), "rough": 0.94, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _add_helmet_pot(part, detail=2):
    """Brick + upside-down hard hat pot (0.50 m wide across rim, top at z = 0.30 m)."""
    # Supporting red brick laid flat at z=0..0.075
    part.box("prop_brick", (0.26, 0.16, 0.075), loc=(0.0, 0.0, 0.0375), rot=(0.0, 0.0, 0.14), bevel=0.006 if detail >= 1 else 0.0)

    segs = 20 if detail >= 2 else (12 if detail == 1 else 8)
    # Inverted dome profile: rounded bottom resting on brick (z=0.072) flaring to rolled brim (z=0.30, r=0.25)
    prof = [
        (0.06, 0.072), (0.14, 0.092), (0.19, 0.148),
        (0.21, 0.225), (0.22, 0.278), (0.25, 0.292),  # flared rim brim (0.50 m across!)
    ]
    thick = 0.018
    out_l, in_l = [], []
    for rad, zz in prof:
        o_r, i_r = [], []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            # Subtle elongated helmet oval along Y
            rx, ry = rad * 0.94, rad * 1.06
            o_r.append(part.bm.verts.new(Vector((math.cos(a) * rx, math.sin(a) * ry, zz))))
            i_r.append(part.bm.verts.new(Vector((math.cos(a) * (rx - thick), math.sin(a) * (ry - thick), zz + 0.008))))
        out_l.append(o_r)
        in_l.append(i_r)
    faces = []
    for k in range(len(prof) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            faces.append(part.bm.faces.new((out_l[k][i], out_l[k][i2], out_l[k + 1][i2], out_l[k + 1][i])))
            faces.append(part.bm.faces.new((in_l[k][i], in_l[k + 1][i], in_l[k + 1][i2], in_l[k][i2])))
    for i in range(segs):
        i2 = (i + 1) % segs
        faces.append(part.bm.faces.new((out_l[-1][i], out_l[-1][i2], in_l[-1][i2], in_l[-1][i])))
        faces.append(part.bm.faces.new((out_l[0][i], in_l[0][i], in_l[0][i2], out_l[0][i2])))
    faces.append(part.bm.faces.new(list(reversed(out_l[0]))))
    faces.append(part.bm.faces.new(in_l[0]))
    part.paint(faces, "prop_helmet")

    # Dark potting soil mound inside the hard hat!
    m = Matrix.LocRotScale(Vector((0.0, 0.0, 0.270)), Euler((0, 0, 0)).to_quaternion(), Vector((0.92, 1.02, 0.22)))
    res = bmesh.ops.create_icosphere(part.bm, subdivisions=2 if detail >= 2 else 1, radius=0.205, matrix=m)
    part.paint(part._new_faces(res["verts"]), "prop_soil")


def _add_leaf(part, base_pt, dir_vec, length=0.22, width=0.17, droop=0.05):
    """Big bold curved bean leaf (0.18-0.25 m) clearly readable from 40 m!"""
    fwd = Vector(dir_vec).normalized()
    up = Vector((0.0, 0.0, 1.0))
    if abs(fwd.dot(up)) > 0.9:
        up = Vector((0.0, -1.0, 0.0))
    side = fwd.cross(up).normalized()
    nrm = side.cross(fwd).normalized()
    b = Vector(base_pt)
    thick = 0.010

    stations = [
        (0.00, 0.08, 0.0),
        (0.32, 0.50, 0.02),
        (0.70, 0.36, -droop * 0.4),
        (1.00, 0.04, -droop),
    ]
    top_l, bot_l = [], []
    for t, wf, dz in stations:
        c = b + fwd * (t * length) + nrm * dz
        hw = width * wf
        if t in (0.0, 1.0):
            pts = [c]
        else:
            pts = [c - side * hw, c + nrm * 0.012, c + side * hw]
        top_l.append([part.bm.verts.new(p + nrm * (thick * 0.5)) for p in pts])
        bot_l.append([part.bm.verts.new(p - nrm * (thick * 0.5)) for p in pts])

    faces = []
    # Base fan (1 -> 3)
    for j in range(2):
        faces.append(part.bm.faces.new((top_l[0][0], top_l[1][j + 1], top_l[1][j])))
        faces.append(part.bm.faces.new((bot_l[0][0], bot_l[1][j], bot_l[1][j + 1])))
    # Mid quads (3 -> 3)
    for j in range(2):
        faces.append(part.bm.faces.new((top_l[1][j], top_l[1][j + 1], top_l[2][j + 1], top_l[2][j])))
        faces.append(part.bm.faces.new((bot_l[1][j], bot_l[2][j], bot_l[2][j + 1], bot_l[1][j + 1])))
    # Tip fan (3 -> 1)
    for j in range(2):
        faces.append(part.bm.faces.new((top_l[2][j], top_l[2][j + 1], top_l[3][0])))
        faces.append(part.bm.faces.new((bot_l[2][j], bot_l[3][0], bot_l[2][j + 1])))
    # Close thin perimeter rim so leaf is watertight!
    rim_pairs = [
        (top_l[0][0], top_l[1][0], bot_l[1][0], bot_l[0][0]),
        (top_l[1][0], top_l[2][0], bot_l[2][0], bot_l[1][0]),
        (top_l[2][0], top_l[3][0], bot_l[3][0], bot_l[2][0]),
        (top_l[3][0], top_l[2][2], bot_l[2][2], bot_l[3][0]),
        (top_l[2][2], top_l[1][2], bot_l[1][2], bot_l[2][2]),
        (top_l[1][2], top_l[0][0], bot_l[0][0], bot_l[1][2]),
    ]
    for a, b0, c0, d0 in rim_pairs:
        faces.append(part.bm.faces.new((a, b0, c0, d0)))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    part.paint(faces, "prop_leaf")


def _add_pod(part, anchor_pt, length=0.18, yaw=0.0):
    ax, ay, az = anchor_pt
    dx, dy = math.sin(yaw) * 0.025, -math.cos(yaw) * 0.025
    part.rod("prop_pod", (ax, ay, az), (ax + dx * 0.4, ay + dy * 0.4, az - length * 0.48), 0.013, r2=0.022, segs=6)
    part.rod("prop_pod", (ax + dx * 0.4, ay + dy * 0.4, az - length * 0.48), (ax + dx, ay + dy, az - length), 0.022, r2=0.008, segs=6)


def _add_stem_path(part, pts, r=0.014, segs=6):
    for i in range(len(pts) - 1):
        part.rod("prop_stem", pts[i], pts[i + 1], r, r2=max(0.007, r * 0.92), segs=segs)


def build_bean_state(state, detail=2):
    pk.reset_scene()
    p = pk.CampPart(f"bean_{state}")
    _add_helmet_pot(p, detail=detail)
    soil_z = 0.285

    if state == "a":
        # One tiny bent green shoot 0.12 m tall!
        _add_stem_path(p, [(0.0, 0.0, soil_z), (0.01, -0.02, soil_z + 0.065), (-0.02, -0.055, soil_z + 0.118), (-0.035, -0.075, soil_z + 0.095)], r=0.012, segs=6)
        _add_leaf(p, (-0.03, -0.065, soil_z + 0.10), (-0.6, -0.7, 0.3), length=0.09, width=0.07, droop=0.02)

    elif state == "b":
        # 0.70 m tall on a wooden stick, 4 large leaves!
        p.rod("camp_timber", (0.03, 0.02, soil_z - 0.02), (0.04, 0.04, 0.74), 0.013, segs=6, rgb=(0.12, 0.04, 0.16))
        pts = [(0.0, 0.0, soil_z), (0.05, 0.01, 0.42), (0.01, 0.05, 0.56), (0.04, 0.00, 0.69), (0.02, 0.03, 0.70)]
        _add_stem_path(p, pts, r=0.013, segs=6)
        leaves = [
            (pts[1], ( 0.85, -0.5, 0.25), 0.20, 0.16),
            (pts[2], (-0.85, -0.4, 0.30), 0.22, 0.17),
            (pts[3], ( 0.65, -0.7, 0.22), 0.21, 0.16),
            (pts[4], (-0.50, -0.8, 0.38), 0.19, 0.15),
        ]
        for bpt, dvec, ll, ww in leaves:
            _add_leaf(p, bpt, dvec, length=ll, width=ww, droop=0.05)

    elif state in ("c", "d"):
        # Taut climbing string anchored against wagon door post (wall at +Y = +0.25)
        max_h = 2.0 if state == "c" else 2.60
        p.rod("prop_string", (0.0, 0.04, soil_z), (0.0, 0.21, max_h), 0.006, segs=4)
        # Twining green vine spiralling up the string to max_h!
        n_steps = 12 if state == "c" else 16
        pts = []
        for i in range(n_steps + 1):
            t = i / n_steps
            z = soil_z + t * (max_h - soil_z)
            cy = 0.04 + t * 0.17
            a = t * math.pi * (4.0 if state == "c" else 5.2)
            pts.append((math.sin(a) * 0.042, cy + math.cos(a) * 0.030, z))
        _add_stem_path(p, pts, r=0.015, segs=6 if detail >= 2 else 4)

        # Big leaves climbing up the post (0.18-0.25 m each, bold against wall!)
        for i in range(2, len(pts), 2 if detail >= 1 else 3):
            sx = 1.0 if (i // 2) % 2 == 0 else -1.0
            _add_leaf(p, pts[i], (sx * 0.86, -0.45, 0.22), length=0.23, width=0.18, droop=0.06)

        if state == "d":
            # Climbs 1.6 m sideways to the LEFT (-X) across the wagon door header at z = 2.60!
            p.rod("prop_string", (0.0, 0.21, 2.60), (-1.62, 0.21, 2.58), 0.006, segs=4)
            h_pts = []
            for k in range(10):
                t = k / 9.0
                hx = -t * 1.62
                hz = 2.60 - 0.08 * math.sin(t * math.pi) + 0.04 * math.sin(t * math.pi * 4.0)
                hy = 0.21 - 0.03 * math.cos(t * math.pi * 4.0)
                h_pts.append((hx, hy, hz))
            _add_stem_path(p, h_pts, r=0.014, segs=5)
            for k in range(1, len(h_pts)):
                if detail == 0 and k % 2 == 0:
                    continue
                up_down = 0.28 if k % 2 == 0 else -0.18
                _add_leaf(p, h_pts[k], (-0.25, -0.88, up_down), length=0.24, width=0.19, droop=0.07)
                if k in (2, 3, 5, 6, 7, 8, 9):
                    _add_pod(p, h_pts[k], length=0.19 + 0.03 * (k % 2), yaw=k * 0.4)

    return p.to_object(origin=(0.0, 0.0, 0.0))


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"BEAN_OK {name}{suffix}.glb tris={vis_tris}")


def main():
    out_dir = pk.CAMP_MODELS
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                out_dir = args[i + 1]
    os.makedirs(out_dir, exist_ok=True)
    for st in ("a", "b", "c", "d"):
        _export_with_lods(f"bean_{st}", lambda detail, s=st: build_bean_state(s, detail=detail), out_dir)


if __name__ == "__main__":
    main()
