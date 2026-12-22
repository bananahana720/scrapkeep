"""Camp evolving prop 2 (Round 2): bean_a..d (plus _lod1, _lod2).

Major upgrades:
  - Smooth 32-segment weathered upside-down hard hat with real front visor brim, raised center ribs,
    faded red-white reflective safety stripe, and scratches (`helmet_albedo.png`).
  - Thinner organic twining vine stem (r=0.008-0.011 m).
  - Varied two-tone veined heart-shaped bean leaves (`bean_leaf.png`, varied size, twist, and droop).
  - Exact climbing dimensions kept: a=0.12 m, b=0.70 m on stick (4 leaves), c=2.0 m up string,
    d=2.6 m up + 1.6 m left (-X) over door frame with varied hanging curved green pods.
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
import parts_c_texkit as tk  # noqa: E402

EXTRA_SLOTS = {
    "prop_helmet_tex": {"rgb": (0.82, 0.62, 0.16), "rough": 0.42, "metal": 0.00},
    "prop_brick":      {"rgb": (0.50, 0.24, 0.16), "rough": 0.92, "metal": 0.00},
    "prop_soil":       {"rgb": (0.20, 0.13, 0.09), "rough": 0.96, "metal": 0.00},
    "prop_stem":       {"rgb": (0.22, 0.42, 0.15), "rough": 0.78, "metal": 0.00},
    "prop_leaf_tex":   {"rgb": (0.24, 0.52, 0.16), "rough": 0.64, "metal": 0.00},
    "prop_pod":        {"rgb": (0.34, 0.56, 0.18), "rough": 0.58, "metal": 0.00},
    "prop_string":     {"rgb": (0.72, 0.62, 0.44), "rough": 0.94, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _add_helmet_pot(part, detail=2):
    """Brick + smooth weathered upside-down hard hat (0.50 m across, 0.30 m high, visor brim + ribs!)."""
    part.box("prop_brick", (0.26, 0.16, 0.075), loc=(0.0, 0.0, 0.0375), rot=(0.0, 0.0, 0.14), bevel=0.008 if detail >= 1 else 0.0)

    segs = 32 if detail >= 2 else (20 if detail == 1 else 12)
    prof = [
        (0.055, 0.072), (0.142, 0.095), (0.194, 0.152),
        (0.214, 0.228), (0.224, 0.278), (0.252, 0.292),
    ]
    thick = 0.016
    out_l, in_l = [], []
    for rad, zz in prof:
        o_r, i_r = [], []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            ca, sa = math.cos(a), math.sin(a)
            # Subtle iconic hard-hat oval + extended front visor brim facing player (-Y)!
            visor = 0.058 * max(0.0, -sa) ** 3 if zz > 0.27 else 0.0
            rx = rad * 0.94
            ry = rad * 1.06 + visor
            # Subtle raised crown reinforcing rib along Y axis (underneath inverted hat!)
            rib = -0.012 * (max(0.0, 1.0 - abs(ca) * 5.0) ** 2) if zz < 0.22 else 0.0
            o_r.append(part.bm.verts.new(Vector((ca * rx, sa * ry, zz + rib))))
            i_r.append(part.bm.verts.new(Vector((ca * (rx - thick), sa * (ry - thick), zz + 0.008))))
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
    tk.smooth_faces(faces)
    tk.uv_cyl_height(part.bm, faces, 0.072, 0.295, v_flip=False)
    part.paint(faces, "prop_helmet_tex")

    # Dark bumpy potting soil mound inside the hard hat!
    m = Matrix.LocRotScale(Vector((0.0, 0.0, 0.270)), Euler((0, 0, 0)).to_quaternion(), Vector((0.92, 1.02, 0.22)))
    res = bmesh.ops.create_icosphere(part.bm, subdivisions=2 if detail >= 2 else 1, radius=0.205, matrix=m)
    sf = part._new_faces(res["verts"])
    tk.smooth_faces(sf)
    part.paint(sf, "prop_soil")


def _add_veined_leaf(part, base_pt, dir_vec, length=0.22, width=0.17, droop=0.05, twist=0.0):
    """Smooth heart-shaped veined bean leaf with UV mapping onto bean_leaf.png."""
    fwd = Vector(dir_vec).normalized()
    up = Vector((0.0, 0.0, 1.0))
    if abs(fwd.dot(up)) > 0.9:
        up = Vector((0.0, -1.0, 0.0))
    side = fwd.cross(up).normalized()
    nrm = side.cross(fwd).normalized()
    # Organic leaf twist roll
    ct, st = math.cos(twist), math.sin(twist)
    side_t = side * ct + nrm * st
    nrm_t = -side * st + nrm * ct

    b = Vector(base_pt)
    thick = 0.008
    uv = tk.ensure_uv(part.bm)
    stations = [
        (0.00, 0.08, 0.00),
        (0.22, 0.48, 0.018),
        (0.52, 0.46, 0.008),
        (0.80, 0.26, -droop * 0.55),
        (1.00, 0.03, -droop),
    ]
    top_l, bot_l, uvs_l = [], [], []
    for t, wf, dz in stations:
        c = b + fwd * (t * length) + nrm_t * dz
        hw = width * wf
        if t in (0.0, 1.0):
            pts = [c]
            uvs = [(0.5, t)]
        else:
            pts = [c - side_t * hw, c + nrm_t * 0.010, c + side_t * hw]
            uvs = [(0.5 - wf, t), (0.5, t), (0.5 + wf, t)]
        top_l.append([part.bm.verts.new(p + nrm_t * (thick * 0.5)) for p in pts])
        bot_l.append([part.bm.verts.new(p - nrm_t * (thick * 0.5)) for p in pts])
        uvs_l.append(uvs)

    faces = []
    def add_f(vs, uvs_f):
        f = part.bm.faces.new(vs)
        for l, uv_pt in zip(f.loops, uvs_f):
            l[uv].uv = uv_pt
        faces.append(f)

    # Base fan (1 -> 3)
    for j in range(2):
        add_f((top_l[0][0], top_l[1][j + 1], top_l[1][j]), (uvs_l[0][0], uvs_l[1][j + 1], uvs_l[1][j]))
        add_f((bot_l[0][0], bot_l[1][j], bot_l[1][j + 1]), (uvs_l[0][0], uvs_l[1][j], uvs_l[1][j + 1]))
    # Mid quads (3 -> 3)
    for r in (1, 2):
        for j in range(2):
            add_f((top_l[r][j], top_l[r][j + 1], top_l[r + 1][j + 1], top_l[r + 1][j]),
                  (uvs_l[r][j], uvs_l[r][j + 1], uvs_l[r + 1][j + 1], uvs_l[r + 1][j]))
            add_f((bot_l[r][j], bot_l[r + 1][j], bot_l[r + 1][j + 1], bot_l[r][j + 1]),
                  (uvs_l[r][j], uvs_l[r + 1][j], uvs_l[r + 1][j + 1], uvs_l[r][j + 1]))
    # Tip fan (3 -> 1)
    for j in range(2):
        add_f((top_l[3][j], top_l[3][j + 1], top_l[4][0]), (uvs_l[3][j], uvs_l[3][j + 1], uvs_l[4][0]))
        add_f((bot_l[3][j], bot_l[4][0], bot_l[3][j + 1]), (uvs_l[3][j], uvs_l[4][0], uvs_l[3][j + 1]))
    # Close thin perimeter rim
    rim = [
        (top_l[0][0], top_l[1][0], bot_l[1][0], bot_l[0][0]),
        (top_l[1][0], top_l[2][0], bot_l[2][0], bot_l[1][0]),
        (top_l[2][0], top_l[3][0], bot_l[3][0], bot_l[2][0]),
        (top_l[3][0], top_l[4][0], bot_l[4][0], bot_l[3][0]),
        (top_l[4][0], top_l[3][2], bot_l[3][2], bot_l[4][0]),
        (top_l[3][2], top_l[2][2], bot_l[2][2], bot_l[3][2]),
        (top_l[2][2], top_l[1][2], bot_l[1][2], bot_l[2][2]),
        (top_l[1][2], top_l[0][0], bot_l[0][0], bot_l[1][2]),
    ]
    for q in rim:
        add_f(q, ((0.5, 0.5), (0.5, 0.5), (0.5, 0.5), (0.5, 0.5)))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    tk.smooth_faces(faces)
    part.paint(faces, "prop_leaf_tex")


def _add_leaf_card(part, base_pt, dir_vec, length=0.15, width=0.11, droop=0.04, twist=0.0):
    """Lightweight curved leaf card (10 tris, double-sided thin offset, UV-mapped to bean_leaf.png)."""
    fwd = Vector(dir_vec).normalized()
    up = Vector((0.0, 0.0, 1.0))
    if abs(fwd.dot(up)) > 0.9:
        up = Vector((0.0, -1.0, 0.0))
    side = fwd.cross(up).normalized()
    nrm = side.cross(fwd).normalized()
    ct, st = math.cos(twist), math.sin(twist)
    side_t = side * ct + nrm * st
    nrm_t = -side * st + nrm * ct
    b = Vector(base_pt)
    uv = tk.ensure_uv(part.bm)
    # 5-point curved heart-shaped leaf card (front & back offset 2 mm so never culled in Godot).
    off = nrm_t * 0.0025
    pts_uv = [
        (b, (0.5, 0.0)),
        (b + fwd * (0.35 * length) - side_t * (0.52 * width) + nrm_t * 0.012, (0.05, 0.35)),
        (b + fwd * (0.35 * length) + side_t * (0.52 * width) + nrm_t * 0.012, (0.95, 0.35)),
        (b + fwd * (0.72 * length) - side_t * (0.32 * width) - nrm_t * (droop * 0.45), (0.18, 0.72)),
        (b + fwd * (0.72 * length) + side_t * (0.32 * width) - nrm_t * (droop * 0.45), (0.82, 0.72)),
        (b + fwd * length - nrm_t * droop, (0.5, 1.0)),
    ]
    tf = [part.bm.verts.new(p + off) for p, _ in pts_uv]
    bf = [part.bm.verts.new(p - off) for p, _ in pts_uv]
    uvs = [u for _, u in pts_uv]
    faces = []
    def tri(vs, us):
        f = part.bm.faces.new(vs)
        for l, u in zip(f.loops, us):
            l[uv].uv = u
        faces.append(f)
    # Front faces
    tri((tf[0], tf[2], tf[1]), (uvs[0], uvs[2], uvs[1]))
    tri((tf[1], tf[2], tf[4]), (uvs[1], uvs[2], uvs[4]))
    tri((tf[1], tf[4], tf[3]), (uvs[1], uvs[4], uvs[3]))
    tri((tf[3], tf[4], tf[5]), (uvs[3], uvs[4], uvs[5]))
    # Back faces (flipped winding)
    tri((bf[0], bf[1], bf[2]), (uvs[0], uvs[1], uvs[2]))
    tri((bf[1], bf[4], bf[2]), (uvs[1], uvs[4], uvs[2]))
    tri((bf[1], bf[3], bf[4]), (uvs[1], uvs[3], uvs[4]))
    tri((bf[3], bf[5], bf[4]), (uvs[3], uvs[5], uvs[4]))
    tk.smooth_faces(faces)
    part.paint(faces, "prop_leaf_tex")


def _add_leaf_cluster(part, anchor, base_dir, idx, is_top=False):
    """Natural group of 2-3 smaller overlapping bean leaves, including one curling across the stem."""
    bx, by, bz = anchor
    d0 = Vector(base_dir).normalized()
    # Pair 1: main outward leaf
    sc1 = 0.85 + 0.25 * ((idx * 3) % 4) / 3.0
    _add_leaf_card(part, (bx, by, bz), d0, length=0.145 * sc1, width=0.11 * sc1, droop=0.04, twist=0.28 * (1 if idx % 2 else -1))
    # Pair 2: companion smaller leaf tilted & overlapping stem
    d1 = (d0 * 0.45 + Vector((-d0.y * 0.7, d0.x * 0.7 - 0.5, 0.35 if idx % 2 == 0 else -0.25))).normalized()
    _add_leaf_card(part, (bx, by - 0.012, bz + 0.025), d1, length=0.125 * sc1, width=0.095 * sc1, droop=0.035, twist=-0.35)
    # Every other node gets a third leaf hugging/crossing right in front of the stem!
    if idx % 2 == 0 or is_top:
        d2 = (Vector((-d0.x * 0.35, -0.88, 0.28 if is_top else -0.18))).normalized()
        _add_leaf_card(part, (bx + 0.01 * math.sin(idx), by - 0.018, bz - 0.015), d2,
                       length=0.115 * sc1, width=0.09 * sc1, droop=0.03, twist=0.18)


def _add_pod(part, anchor_pt, length=0.18, yaw=0.0):
    ax, ay, az = anchor_pt
    dx, dy = math.sin(yaw) * 0.032, -math.cos(yaw) * 0.024
    f1 = part.rod("prop_pod", (ax, ay, az), (ax + dx * 0.4, ay + dy * 0.4, az - length * 0.48), 0.011, r2=0.019, segs=8)
    f2 = part.rod("prop_pod", (ax + dx * 0.4, ay + dy * 0.4, az - length * 0.48), (ax + dx, ay + dy, az - length), 0.019, r2=0.006, segs=8)
    tk.smooth_faces(f1 + f2)


def _add_stem_path(part, pts, r=0.0095, segs=6):
    for i in range(len(pts) - 1):
        f = part.rod("prop_stem", pts[i], pts[i + 1], r, r2=max(0.005, r * 0.90), segs=segs)
        tk.smooth_faces(f)


def build_bean_state(state, detail=2):
    pk.reset_scene()
    p = pk.CampPart(f"bean_{state}")
    _add_helmet_pot(p, detail=detail)
    soil_z = 0.285

    if state == "a":
        _add_stem_path(p, [(0.0, 0.0, soil_z), (0.01, -0.02, soil_z + 0.065),
                           (-0.02, -0.055, soil_z + 0.118), (-0.035, -0.075, soil_z + 0.095)], r=0.009)
        _add_veined_leaf(p, (-0.03, -0.065, soil_z + 0.10), (-0.6, -0.7, 0.3), length=0.10, width=0.08, droop=0.02, twist=0.2)

    elif state == "b":
        p.rod("camp_timber", (0.03, 0.02, soil_z - 0.02), (0.04, 0.04, 0.74), 0.011, segs=6, rgb=(0.12, 0.04, 0.16))
        pts = [(0.0, 0.0, soil_z), (0.04, 0.01, 0.42), (0.01, 0.04, 0.56), (0.04, 0.00, 0.69), (0.02, 0.02, 0.70)]
        _add_stem_path(p, pts, r=0.0095)
        leaves = [
            (pts[1], ( 0.85, -0.45, 0.22), 0.19, 0.15,  0.22),
            (pts[2], (-0.82, -0.42, 0.28), 0.24, 0.18, -0.18),
            (pts[3], ( 0.62, -0.72, 0.18), 0.21, 0.16,  0.30),
            (pts[4], (-0.48, -0.78, 0.36), 0.18, 0.14, -0.26),
        ]
        for bpt, dvec, ll, ww, tw in leaves:
            _add_veined_leaf(p, bpt, dvec, length=ll, width=ww, droop=0.055, twist=tw)

    elif state in ("c", "d"):
        max_h = 2.0 if state == "c" else 2.60
        p.rod("prop_string", (0.0, 0.04, soil_z), (0.0, 0.21, max_h), 0.005, segs=5)
        n_steps = 12 if state == "c" else 16
        pts = []
        for i in range(n_steps + 1):
            t = i / n_steps
            z = soil_z + t * (max_h - soil_z)
            cy = 0.04 + t * 0.17
            a = t * math.pi * (4.0 if state == "c" else 5.2)
            pts.append((math.sin(a) * 0.042, cy + math.cos(a) * 0.028, z))
        _add_stem_path(p, pts, r=0.010, segs=6 if detail >= 2 else 4)
        # Twice as many smaller leaves in natural overlapping clusters along the climbing vine!
        step_v = 1 if detail >= 1 else 2
        for i in range(1, len(pts), step_v):
            sx = 1.0 if i % 2 == 0 else -1.0
            _add_leaf_cluster(p, pts[i], (sx * 0.80, -0.52, 0.15 + 0.16 * math.sin(i)), i, is_top=False)

        if state == "d":
            p.rod("prop_string", (0.0, 0.21, 2.60), (-1.62, 0.21, 2.58), 0.005, segs=5)
            h_pts = []
            for k in range(10):
                t = k / 9.0
                hx = -t * 1.62
                hz = 2.60 - 0.08 * math.sin(t * math.pi) + 0.04 * math.sin(t * math.pi * 4.0)
                hy = 0.21 - 0.03 * math.cos(t * math.pi * 4.0)
                h_pts.append((hx, hy, hz))
            _add_stem_path(p, h_pts, r=0.0095, segs=5)
            for k in range(1, len(h_pts)):
                if detail == 0 and k % 2 == 0:
                    continue
                up_down = 0.24 if k % 2 == 0 else -0.20
                _add_leaf_cluster(p, h_pts[k], (-0.28 + 0.18 * math.sin(k), -0.86, up_down), k + 20, is_top=True)
                if k in (2, 3, 5, 6, 7, 8, 9):
                    _add_pod(p, h_pts[k], length=0.17 + 0.05 * (k % 3), yaw=k * 0.65)

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    tk.bind_obj_material(root, "prop_helmet_tex", lambda: tk.make_textured_material("prop_helmet_tex", "helmet_albedo.png", rough=0.40))
    tk.bind_obj_material(root, "prop_leaf_tex", lambda: tk.make_textured_material("prop_leaf_tex", "bean_leaf.png", rough=0.64))
    tk.bind_obj_material(root, "prop_brick", lambda: tk.make_textured_material("prop_brick", None, rgb=(0.50, 0.24, 0.16), rough=0.92))
    tk.bind_obj_material(root, "prop_soil", lambda: tk.make_textured_material("prop_soil", None, rgb=(0.20, 0.13, 0.09), rough=0.96))
    tk.bind_obj_material(root, "prop_stem", lambda: tk.make_textured_material("prop_stem", None, rgb=(0.22, 0.42, 0.15), rough=0.78))
    tk.bind_obj_material(root, "prop_pod", lambda: tk.make_textured_material("prop_pod", None, rgb=(0.34, 0.56, 0.18), rough=0.58))
    tk.bind_obj_material(root, "prop_string", lambda: tk.make_textured_material("prop_string", None, rgb=(0.72, 0.62, 0.44), rough=0.94))
    return root


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"BEAN2_OK {name}{suffix}.glb tris={vis_tris}")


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
