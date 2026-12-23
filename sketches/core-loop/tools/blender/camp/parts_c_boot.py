"""Camp evolving prop 1 (Round 2): boot_crate and boot_a..d (plus _lod1, _lod2).

Major upgrades:
  - Boot turned so its iconic SIDE profile faces the player (+Z glTF / -Y Blender; toe toward +X!).
  - Smooth lofted boot silhouette (24-28 segs, zero facets at 3 m): lugged sole with clear heel gap,
    longer foot (0.54 m), slouched leaning shaft with 3 ankle crease folds, rolled collar, pull-strap
    loop, side buckle, and embedded olive-rubber + dried red mud texture up to the ankle!
  - Straw spills generously out over the rolled rim.
  - Broad, low brooding hen sitting deep in the rim with ragged layered feather tufts + organic barred
    plumage texture (HenHead node pivoted at neck).
  - Five varied fluffy chicks (Chick1..5, feet pivot, different sizes, poses, tones, and fluffy down).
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
    "prop_boot_tex": {"rgb": (0.34, 0.36, 0.26), "rough": 0.62, "metal": 0.00},
    "prop_sole":     {"rgb": (0.18, 0.14, 0.11), "rough": 0.88, "metal": 0.00},
    "prop_straw":    {"rgb": (0.80, 0.64, 0.28), "rough": 0.94, "metal": 0.00},
    "prop_hen_tex":  {"rgb": (0.56, 0.38, 0.24), "rough": 0.86, "metal": 0.00},
    "prop_comb":     {"rgb": (0.72, 0.14, 0.12), "rough": 0.58, "metal": 0.00},
    "prop_beak":     {"rgb": (0.88, 0.64, 0.18), "rough": 0.48, "metal": 0.00},
    "prop_chick_tex":{"rgb": (0.94, 0.78, 0.26), "rough": 0.90, "metal": 0.00},
    "prop_eye":      {"rgb": (0.04, 0.04, 0.04), "rough": 0.16, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _bind_boot_mats(root):
    tk.bind_obj_material(root, "prop_boot_tex", lambda: tk.make_textured_material("prop_boot_tex", "boot_albedo.png", rough=0.62))
    tk.bind_obj_material(root, "prop_hen_tex", lambda: tk.make_textured_material("prop_hen_tex", "hen_feathers.png", rough=0.86))
    tk.bind_obj_material(root, "prop_chick_tex", lambda: tk.make_textured_material("prop_chick_tex", "chick_down.png", rough=0.90))
    tk.bind_obj_material(root, "prop_sole", lambda: tk.make_textured_material("prop_sole", None, rgb=(0.14, 0.10, 0.08), rough=0.90))
    tk.bind_obj_material(root, "prop_straw", lambda: tk.make_textured_material("prop_straw", None, rgb=(0.76, 0.58, 0.22), rough=0.92))
    tk.bind_obj_material(root, "prop_comb", lambda: tk.make_textured_material("prop_comb", None, rgb=(0.68, 0.12, 0.10), rough=0.58))
    tk.bind_obj_material(root, "prop_beak", lambda: tk.make_textured_material("prop_beak", None, rgb=(0.86, 0.62, 0.18), rough=0.48))
    tk.bind_obj_material(root, "prop_eye", lambda: tk.make_textured_material("prop_eye", None, rgb=(0.03, 0.03, 0.03), rough=0.14))


def _ico_smooth(part, slot, radius, subdiv=2, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), rgb=(0, 0, 0), tex_sphere=False):
    m = Matrix.LocRotScale(Vector(loc), Euler(rot).to_quaternion(), Vector(scale))
    res = bmesh.ops.create_icosphere(part.bm, subdivisions=subdiv, radius=radius, matrix=m)
    faces = part._new_faces(res["verts"])
    tk.smooth_faces(faces)
    if tex_sphere:
        tk.uv_sphere(part.bm, faces, center=loc)
    return part.paint(faces, slot, rgb)


def build_boot_crate(detail=2):
    pk.reset_scene()
    p = pk.CampPart("boot_crate")
    w, d, h = 0.70, 0.50, 0.35
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            p.box("camp_timber", (0.048, 0.048, h),
                  loc=(sx * (w * 0.5 - 0.026), sy * (d * 0.5 - 0.026), h * 0.5),
                  rgb=(0.34, 0.08, 0.22), bevel=0.006 if detail >= 2 else 0.0)
    for oy in (-0.16, 0.0, 0.16):
        p.box("camp_plank", (w - 0.01, 0.148, 0.026), loc=(0.0, oy, h - 0.013),
              rgb=(0.18, 0.06, 0.14), bevel=0.005 if detail >= 2 else 0.0)
        p.box("camp_timber", (w - 0.04, 0.135, 0.022), loc=(0.0, oy, 0.011), rgb=(0.45, 0.12, 0.26))
    slats = 3 if detail >= 1 else 2
    slat_h = (h - 0.05) / slats * 0.74
    for i in range(slats):
        sz = 0.028 + (i + 0.5) * ((h - 0.05) / slats)
        for sy in (-1.0, 1.0):
            p.box("camp_new_plank", (w, 0.022, slat_h), loc=(0.0, sy * (d * 0.5 - 0.011), sz),
                  rgb=(0.24 + (0.18 if i == 0 else 0.0), 0.06, 0.16))
        for sx in (-1.0, 1.0):
            p.box("camp_new_plank", (0.022, d - 0.04, slat_h), loc=(sx * (w * 0.5 - 0.011), 0.0, sz),
                  rgb=(0.24 + (0.18 if i == 0 else 0.0), 0.06, 0.16))
    if detail >= 1:
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                p.box("camp_iron", (0.065, 0.065, 0.032),
                      loc=(sx * (w * 0.5 - 0.022), sy * (d * 0.5 - 0.022), h - 0.028), rgb=(0.14, 0.04, 0.56))
    return p.to_object(origin=(0.0, 0.0, 0.0))


def _add_boot_side_profile(part, detail=2):
    """Rugged worn rubber/leather work boot oriented SIDEWAYS facing player (-Y Blender -> +Z glTF).

    Toe points toward +X (0.54 m long total from heel x=-0.24 to toe x=+0.30).
    Shaft leans slightly backward/outward with 3 ankle crease folds, rolled rim at z=0.60 m,
    rear pull-strap loop, side buckle strap, lugged sole with clear heel gap, and dried mud texture!
    """
    segs = 28 if detail >= 2 else (18 if detail == 1 else 12)
    # 1. Lugged sole + distinct raised heel block (clear arch step gap!)
    part.box("prop_sole", (0.20, 0.21, 0.048), loc=(-0.13, 0.0, 0.024), bevel=0.010 if detail >= 1 else 0.0)
    part.box("prop_sole", (0.31, 0.20, 0.034), loc=( 0.13, 0.0, 0.017), bevel=0.010 if detail >= 1 else 0.0)
    # Little sole tread lugs visible along the bottom edge
    if detail >= 1:
        for lx in (-0.20, -0.14, -0.08, 0.02, 0.08, 0.14, 0.20, 0.25):
            part.box("prop_sole", (0.028, 0.195, 0.012), loc=(lx, 0.0, 0.006))

    # 2. Lofted smooth foot / vamp / toe box sweeping toward +X!
    foot_sections = [
        # (cx, cz, rx_half_x, ry_half_y, rz_half_z) — profile along X
        (-0.22, 0.105, 0.055, 0.088, 0.068),
        (-0.14, 0.118, 0.078, 0.102, 0.085),
        (-0.04, 0.125, 0.092, 0.108, 0.094),
        ( 0.08, 0.108, 0.086, 0.104, 0.078),
        ( 0.19, 0.088, 0.072, 0.094, 0.058),
        ( 0.27, 0.068, 0.042, 0.072, 0.038),
    ]
    foot_rings = []
    for cx, cz, _, ry, rz in foot_sections:
        row = []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            y = math.cos(a) * ry
            z = max(0.026, cz + math.sin(a) * rz)
            # Flatten sole bottom cleanly
            if math.sin(a) < -0.55:
                z = 0.034 if cx > -0.02 else 0.046
            row.append(part.bm.verts.new(Vector((cx, y, z))))
        foot_rings.append(row)
    foot_faces = []
    for k in range(len(foot_rings) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            foot_faces.append(part.bm.faces.new((foot_rings[k][i], foot_rings[k + 1][i], foot_rings[k + 1][i2], foot_rings[k][i2])))
    foot_faces.append(part.bm.faces.new(list(reversed(foot_rings[0]))))
    foot_faces.append(part.bm.faces.new(foot_rings[-1]))
    tk.smooth_faces(foot_faces)
    tk.uv_cyl_height(part.bm, foot_faces, 0.0, 0.60, center=(-0.08, 0.0))
    part.paint(foot_faces, "prop_boot_tex")

    # 3. Tall slouched shaft with 3 organic ankle crease folds & rolled top collar (top z = 0.60 m!)
    shaft_rings_spec = [
        (-0.11, 0.00, 0.115, 0.112, 0.102),
        (-0.11, 0.00, 0.175, 0.108, 0.098),
        (-0.10, 0.00, 0.215, 0.120, 0.108),  # ankle crease bulge 1
        (-0.12, 0.01, 0.255, 0.104, 0.096),  # crease fold inward
        (-0.11, 0.01, 0.295, 0.118, 0.106),  # ankle crease bulge 2
        (-0.13, 0.01, 0.340, 0.108, 0.099),  # crease fold inward
        (-0.13, 0.02, 0.430, 0.116, 0.108),
        (-0.14, 0.02, 0.545, 0.125, 0.118),
        (-0.14, 0.02, 0.592, 0.138, 0.128),  # rolled thick collar rim!
    ]
    out_l, in_l = [], []
    for cx, cy, cz, rx, ry in shaft_rings_spec:
        o_r, i_r = [], []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            ca, sa = math.cos(a), math.sin(a)
            o_r.append(part.bm.verts.new(Vector((cx + ca * rx, cy + sa * ry, cz))))
            i_r.append(part.bm.verts.new(Vector((cx + ca * (rx - 0.020), cy + sa * (ry - 0.020), max(0.14, cz - 0.010)))))
        out_l.append(o_r)
        in_l.append(i_r)
    shaft_faces = []
    for k in range(len(shaft_rings_spec) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            shaft_faces.append(part.bm.faces.new((out_l[k][i], out_l[k][i2], out_l[k + 1][i2], out_l[k + 1][i])))
            shaft_faces.append(part.bm.faces.new((in_l[k][i], in_l[k + 1][i], in_l[k + 1][i2], in_l[k][i2])))
    for i in range(segs):
        i2 = (i + 1) % segs
        shaft_faces.append(part.bm.faces.new((out_l[-1][i], out_l[-1][i2], in_l[-1][i2], in_l[-1][i])))
        shaft_faces.append(part.bm.faces.new((out_l[0][i], in_l[0][i], in_l[0][i2], out_l[0][i2])))
    shaft_faces.append(part.bm.faces.new(list(reversed(in_l[0]))))
    tk.smooth_faces(shaft_faces)
    tk.uv_cyl_height(part.bm, shaft_faces, 0.0, 0.60, center=(-0.12, 0.0))
    part.paint(shaft_faces, "prop_boot_tex")

    # 4. Rear leather pull-strap loop on back (-X) edge + side buckle strap!
    if detail >= 1:
        part.rod("camp_leather", (-0.275, -0.022, 0.56), (-0.315, -0.022, 0.625), 0.011, segs=5, rgb=(0.24, 0.06, 0.0))
        part.rod("camp_leather", (-0.315, -0.022, 0.625), (-0.315,  0.022, 0.625), 0.011, segs=5, rgb=(0.24, 0.06, 0.0))
        part.rod("camp_leather", (-0.315,  0.022, 0.625), (-0.275,  0.022, 0.56), 0.011, segs=5, rgb=(0.24, 0.06, 0.0))
        # Side brass buckle strap facing the camera (-Y)
        part.box("camp_leather", (0.24, 0.026, 0.036), loc=(-0.13, -0.118, 0.49), rgb=(0.24, 0.06, 0.0))
        part.box("camp_brass", (0.044, 0.036, 0.048), loc=(-0.03, -0.122, 0.49), rgb=(0.02, 0.04, 0.06))


def _add_spilling_straw(part, cx, cy, cz, count=26):
    """Golden straw stalks drooping and spilling outward over the rolled boot collar."""
    for i in range(count):
        a = i * (2.0 * math.pi / count) + 0.25 * math.sin(i * 1.7)
        r0 = 0.06 + 0.04 * (i % 3) / 2.0
        r1 = 0.16 + 0.09 * ((i * 5) % 4) / 3.0
        p0 = (cx + math.cos(a) * r0, cy + math.sin(a) * r0, cz - 0.03)
        p1 = (cx + math.cos(a) * r1, cy + math.sin(a) * r1, cz + 0.04 + 0.03 * (i % 3))
        p2 = (cx + math.cos(a) * (r1 + 0.08), cy + math.sin(a) * (r1 + 0.08), cz - 0.05 - 0.04 * ((i * 3) % 3))
        part.rod("prop_straw", p0, p1, 0.007, r2=0.005, segs=4)
        if i % 2 == 0:
            part.rod("prop_straw", p1, p2, 0.005, r2=0.003, segs=4)


def _add_broody_hen_body(part, loc, standing=False, detail=2):
    """Broad, low brooding hen with ragged layered feather tufts (matches hen.jpg silhouette!).

    Faces +X (side-3/4 slightly toward player -Y so the hen reads clearly!).
    """
    cx, cy, cz = loc
    sub = 3 if detail >= 2 else 2
    # Broad plump flattened torso
    _ico_smooth(part, "prop_hen_tex", 0.145, subdiv=sub, loc=(cx, cy, cz),
                scale=(1.28, 1.15, 0.72), tex_sphere=True)
    # Ragged overlapping wing feather cards tucked along flanks (with UVs for barred plumage!)
    uv_layer = tk.ensure_uv(part.bm)
    def uv_box_feather(size, loc, rot):
        f_list = part.box("prop_hen_tex", size, loc=loc, rot=rot, bevel=0.005)
        for f in f_list:
            for i_l, loop in enumerate(f.loops):
                p = loop.vert.co
                loop[uv_layer].uv = (((p.x + p.y) * 3.5) % 1.0, ((p.z + p.y * 0.5) * 3.5) % 1.0)

    for sy in (-1.0, 1.0):
        _ico_smooth(part, "prop_hen_tex", 0.115, subdiv=2, loc=(cx - 0.015, cy + sy * 0.112, cz + 0.012),
                    scale=(1.15, 0.42, 0.68), rot=(0.0, 0.12, sy * 0.15), tex_sphere=True)
        for k in range(4 if detail >= 1 else 2):
            fx = cx - 0.08 - k * 0.025
            fz = cz + 0.02 - k * 0.018
            uv_box_feather((0.095, 0.020, 0.042), (fx, cy + sy * 0.135, fz), (sy * 0.20, 0.28, -sy * 0.18))
    # Ragged fanned tail feathers rising at rear (-X), UV-mapped!
    tail_n = 7 if detail >= 2 else 5
    for i in range(tail_n):
        frac = (i / (tail_n - 1)) - 0.5
        uv_box_feather((0.14, 0.024, 0.056),
                       (cx - 0.165, cy + frac * 0.13, cz + 0.085 + (0.5 - abs(frac)) * 0.05),
                       (0.0, -0.58 - abs(frac) * 0.25, frac * 0.48))
    if standing:
        for sy in (-0.045, 0.045):
            part.rod("prop_beak", (cx + 0.01, cy + sy, cz - 0.08), (cx + 0.01, cy + sy, cz - 0.19), 0.011, segs=6)
            part.rod("prop_beak", (cx + 0.01, cy + sy, cz - 0.19), (cx + 0.06, cy + sy, cz - 0.19), 0.008, segs=5)
    return (cx + 0.105, cy - 0.025, cz + 0.065)


def _build_hen_head(neck_pt, detail=2):
    """Separate node `HenHead` pivoted at neck, looking slightly toward the camera (+X/-Y)."""
    h = pk.CampPart("HenHead")
    nx, ny, nz = neck_pt
    sub = 2 if detail >= 2 else 1
    # Plump feathered ruff neck + smooth head
    _ico_smooth(h, "prop_hen_tex", 0.068, subdiv=sub, loc=(nx, ny, nz + 0.025), scale=(1.02, 1.05, 1.15), tex_sphere=True)
    _ico_smooth(h, "prop_hen_tex", 0.056, subdiv=sub, loc=(nx + 0.036, ny - 0.016, nz + 0.095), scale=(1.12, 0.96, 0.98), tex_sphere=True)
    # Floppy serrated red comb + wattle
    for i, ox in enumerate((-0.018, 0.006, 0.032)):
        _ico_smooth(h, "prop_comb", 0.020, subdiv=1, loc=(nx + 0.036 + ox, ny - 0.018, nz + 0.148 - abs(i - 1) * 0.006), scale=(0.82, 0.42, 1.05))
    _ico_smooth(h, "prop_comb", 0.016, subdiv=1, loc=(nx + 0.072, ny - 0.028, nz + 0.062), scale=(0.62, 0.55, 1.12))
    # Slightly curved horn beak facing +X/-Y
    h.rod("prop_beak", (nx + 0.078, ny - 0.032, nz + 0.092), (nx + 0.142, ny - 0.052, nz + 0.080), 0.020, r2=0.004, segs=6)
    # Eyes
    for side in (-1.0, 1.0):
        _ico_smooth(h, "prop_eye", 0.010, subdiv=1, loc=(nx + 0.066, ny - 0.018 + side * 0.042, nz + 0.106))
    return h


def _build_chick(name, foot_pt, yaw=0.0, scale=1.0, head_tilt=0.0, detail=2):
    """Separate node `Chick1..5` pivoted at feet (~0.14 m tall, unique pose & size!)."""
    c = pk.CampPart(name)
    fx, fy, fz = foot_pt
    sub = 2 if detail >= 2 else 1
    ca, sa = math.cos(yaw), math.sin(yaw)
    def lp(dx, dy, dz):
        return (fx + (dx * ca - dy * sa) * scale, fy + (dx * sa + dy * ca) * scale, fz + dz * scale)

    for sy in (-0.018, 0.018):
        c.rod("prop_beak", lp(0.0, sy, 0.0), lp(0.0, sy, 0.040), 0.006 * scale, segs=5)
        c.rod("prop_beak", lp(0.0, sy, 0.005), lp(0.026, sy, 0.005), 0.006 * scale, segs=4)
    # Smooth fluffy round down body + slightly turned head
    _ico_smooth(c, "prop_chick_tex", 0.050 * scale, subdiv=sub, loc=lp(-0.006, 0.0, 0.066),
                scale=(1.10, 0.96, 0.92), tex_sphere=True)
    # Tiny stubby wing tufts
    for sy in (-1.0, 1.0):
        _ico_smooth(c, "prop_chick_tex", 0.026 * scale, subdiv=1, loc=lp(-0.008, sy * 0.042, 0.068),
                    scale=(1.1, 0.42, 0.72), tex_sphere=True)
    hx, hy, hz = lp(0.022, 0.0, 0.106 + head_tilt * 0.01)
    _ico_smooth(c, "prop_chick_tex", 0.036 * scale, subdiv=sub, loc=(hx, hy, hz), tex_sphere=True)
    # Pointed little orange beak facing +X
    c.rod("prop_beak", lp(0.050, 0.0, 0.104 + head_tilt * 0.01), lp(0.078, 0.0, 0.098 + head_tilt * 0.01),
          0.011 * scale, r2=0.002 * scale, segs=5)
    for sy in (-1.0, 1.0):
        _ico_smooth(c, "prop_eye", 0.006 * scale, subdiv=1, loc=lp(0.044, sy * 0.025, 0.114 + head_tilt * 0.01))
    return c


def build_boot_state(state, detail=2):
    pk.reset_scene()
    p = pk.CampPart(f"boot_{state}")
    _add_boot_side_profile(p, detail=detail)
    _add_spilling_straw(p, -0.14, 0.02, 0.56, count=26 if detail >= 2 else 14)

    neck_pt = None
    chicks = []
    if state in ("b", "c"):
        neck_pt = _add_broody_hen_body(p, (-0.13, 0.02, 0.585), standing=False, detail=detail)
        if state == "c":
            chicks = [
                ("Chick1", (-0.06, -0.09, 0.56), -1.15, 0.94, 0.4),
                ("Chick2", (-0.21, -0.08, 0.56), -1.65, 1.06, -0.3),
            ]
    elif state == "d":
        # Hen standing proudly on the boot toe (+X)!
        neck_pt = _add_broody_hen_body(p, (0.14, 0.0, 0.305), standing=True, detail=detail)
        # Five varied fluffy chicks in different poses & sizes!
        chicks = [
            ("Chick1", (-0.09, -0.08, 0.56), -1.05, 0.92,  0.5),
            ("Chick2", (-0.20,  0.07, 0.56), -1.75, 1.08, -0.4),
            ("Chick3", (-0.26, -0.14, 0.00), -0.85, 1.12,  0.2),
            ("Chick4", ( 0.02, -0.18, 0.00), -1.35, 0.88, -0.6),
            ("Chick5", ( 0.28, -0.16, 0.00), -2.05, 1.02,  0.3),
        ]

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    if neck_pt is not None:
        hh = _build_hen_head(neck_pt, detail=detail)
        hh.to_object(origin=neck_pt, parent=root)
    for cname, fpt, yaw, sc, tilt in chicks:
        ch = _build_chick(cname, fpt, yaw=yaw, scale=sc, head_tilt=tilt, detail=detail)
        ch.to_object(origin=fpt, parent=root)
    _bind_boot_mats(root)
    return root


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"BOOT2_OK {name}{suffix}.glb tris={vis_tris}")


def main():
    out_dir = pk.CAMP_MODELS
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                out_dir = args[i + 1]
    os.makedirs(out_dir, exist_ok=True)
    _export_with_lods("boot_crate", build_boot_crate, out_dir)
    for st in ("a", "b", "c", "d"):
        _export_with_lods(f"boot_{st}", lambda detail, s=st: build_boot_state(s, detail=detail), out_dir)


if __name__ == "__main__":
    main()
