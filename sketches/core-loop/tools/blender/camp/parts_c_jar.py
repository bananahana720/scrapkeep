"""Camp evolving prop 3 (Round 2): jar_a..d (plus _lod1, _lod2).

Major upgrades:
  - 32-segment smooth lathe (zero facets at 3 m!).
  - Clear slightly green-tinted glass shell (`Glass`, alphaMode BLEND, thick bottom rim!).
  - Opaque `Brew` mesh carries crisp embedded 512x512 cucumber + dill + garlic + peppercorn texture
    (so cucumbers and dill are unmistakably visible from 4 m EVEN without custom glass shader!).
  - Physical 3D cucumbers (`a/b`), fermentation bubbles pressed on glass (`c`), woven cream linen
    cloth (`jar_cloth.png`) doming (`c`) and pushed taut (`d`), dried crusted dribble & wood ring (`d`).
"""

import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import parts_kit as pk  # noqa: E402
import parts_c_texkit as tk  # noqa: E402

EXTRA_SLOTS = {
    "prop_jar_glass": {"rgb": (0.86, 0.90, 0.68), "rough": 0.06, "metal": 0.00},
    "prop_brew_tex":  {"rgb": (1.00, 1.00, 1.00), "rough": 0.16, "metal": 0.00},
    "prop_cucumber":  {"rgb": (0.24, 0.44, 0.14), "rough": 0.44, "metal": 0.00},
    "prop_dill":      {"rgb": (0.44, 0.60, 0.18), "rough": 0.68, "metal": 0.00},
    "prop_cloth_tex": {"rgb": (0.84, 0.76, 0.62), "rough": 0.92, "metal": 0.00},
    "prop_string":    {"rgb": (0.64, 0.50, 0.30), "rough": 0.94, "metal": 0.00},
    "prop_bubble":    {"rgb": (0.96, 0.94, 0.82), "rough": 0.12, "metal": 0.00},
    "prop_dribble":   {"rgb": (0.86, 0.80, 0.62), "rough": 0.46, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _lathe_smooth(part, profile, segs, slot, rgb=(1.0, 1.0, 1.0), uv_z=None):
    loops = []
    for rad, zz in profile:
        row = [part.bm.verts.new(Vector((math.cos(i * 2.0 * math.pi / segs) * rad,
                                         math.sin(i * 2.0 * math.pi / segs) * rad, zz)))
               for i in range(segs)]
        loops.append(row)
    faces = []
    for k in range(len(profile) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            faces.append(part.bm.faces.new((loops[k][i], loops[k][i2], loops[k + 1][i2], loops[k + 1][i])))
    faces.append(part.bm.faces.new(list(reversed(loops[0]))))
    faces.append(part.bm.faces.new(loops[-1]))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    tk.smooth_faces(faces)
    if uv_z is not None:
        tk.uv_cyl_height(part.bm, faces, uv_z[0], uv_z[1], rot_offset=math.pi * 0.5)
    return part.paint(faces, slot, rgb)


def build_jar_state(state, detail=2):
    pk.reset_scene()
    segs = 32 if detail >= 2 else (20 if detail == 1 else 14)

    # 1. Root hardware: wire bail clip, woven tied linen cloth, bubbles, dribble ring
    p = pk.CampPart(f"jar_{state}")
    p.ring("camp_worn", 0.098, 0.110, 0.014, segs=segs, loc=(0.0, 0.0, 0.355), rgb=(0.04, 0.04, 0.14))
    for sx in (-1.0, 1.0):
        p.rod("camp_worn", (sx * 0.108, 0.0, 0.355), (sx * 0.114, 0.0, 0.425), 0.006, segs=5, rgb=(0.04, 0.04, 0.14))
    p.rod("camp_worn", (-0.112, -0.01, 0.355), (-0.075, -0.148, 0.285), 0.006, segs=5, rgb=(0.04, 0.04, 0.14))
    p.rod("camp_worn", ( 0.112, -0.01, 0.355), ( 0.075, -0.148, 0.285), 0.006, segs=5, rgb=(0.04, 0.04, 0.14))
    p.rod("camp_worn", (-0.075, -0.148, 0.285), (0.075, -0.148, 0.285), 0.006, segs=5, rgb=(0.04, 0.04, 0.14))

    # Gathered cream linen cloth over the lid: flat in a/b, domed in c, pushed taut up in d!
    dome_h = 0.014 if state in ("a", "b") else (0.052 if state == "c" else 0.096)
    cloth_prof = [
        (0.116, 0.370),
        (0.124, 0.402),
        (0.110, 0.426),
        (0.076, 0.435 + dome_h * 0.68),
        (0.032, 0.438 + dome_h * 0.96),
        (0.006, 0.440 + dome_h),
    ]
    _lathe_smooth(p, cloth_prof, segs, "prop_cloth_tex", uv_z=(0.37, 0.44 + dome_h))
    p.ring("prop_string", 0.109, 0.121, 0.016, segs=segs, loc=(0.0, 0.0, 0.398))
    p.rod("prop_string", (0.02, -0.118, 0.398), (0.055, -0.155, 0.352), 0.005, segs=4)
    p.rod("prop_string", (-0.02, -0.118, 0.398), (-0.052, -0.148, 0.348), 0.005, segs=4)

    # Thick molded warm olive-green glass bottom base puck (visible as real heavy jar foot!)
    p.cyl("prop_jar_glass", 0.128, 0.138, 0.026, segs=segs, loc=(0.0, 0.0, 0.013))

    # FOUR REAL 3D BUMPY CUCUMBERS standing upright right inside the glass wall (visible at 1 m & 4 m!)
    cukes = [
        (-0.072, -0.056, 0.175, 0.036, 0.032, 0.255, (0.06,  0.09, 0.1)),
        ( 0.006, -0.088, 0.180, 0.035, 0.033, 0.265, (0.05, -0.04, 0.0)),
        ( 0.078, -0.048, 0.168, 0.034, 0.031, 0.242, (-0.05, -0.10, 0.2)),
        (-0.018,  0.078, 0.172, 0.036, 0.033, 0.250, (-0.06,  0.06, 0.0)),
    ]
    c_segs = 12 if detail >= 2 else 8
    for cx, cy, cz, r1, r2, ch, crot in cukes:
        f_c = p.cyl("prop_cucumber", r1, r2, ch, segs=c_segs, loc=(cx, cy, cz), rot=crot)
        tk.smooth_faces(f_c)
        tk.uv_cyl_height(p.bm, f_c, cz - ch * 0.5, cz + ch * 0.5, center=(cx, cy))
        # Rounded top & bottom cucumber ends
        for end_s in (-1.0, 1.0):
            r_end = r1 if end_s < 0 else r2
            res = bmesh.ops.create_icosphere(
                p.bm, subdivisions=1, radius=r_end * 0.96,
                matrix=Matrix.Translation((cx, cy, cz + end_s * ch * 0.48))
            )
            f_e = p._new_faces(res["verts"])
            tk.smooth_faces(f_e)
            tk.uv_sphere(p.bm, f_e, center=(cx, cy, cz + end_s * ch * 0.48))
            p.paint(f_e, "prop_cucumber")
    # Two leafy dill sprigs pressed right against the front inner glass between cucumbers!
    for dx, dy in ((-0.038, -0.105), (0.048, -0.098)):
        p.rod("prop_dill", (dx, dy, 0.08), (dx + 0.012, dy, 0.30), 0.0045, segs=4)
        for kz in (0.14, 0.19, 0.24, 0.28):
            for s in (-1.0, 1.0):
                p.rod("prop_dill", (dx + 0.004, dy, kz), (dx + s * 0.028, dy - 0.004, kz + 0.022), 0.003, segs=3)

    # Physical fermentation bubbles pressed right against inner front glass in jar_c!
    if state == "c":
        for bx, by, bz, br in ((-0.048, -0.128, 0.25, 0.022), (0.038, -0.126, 0.16, 0.018), (0.012, -0.129, 0.29, 0.014)):
            res = bmesh.ops.create_icosphere(p.bm, subdivisions=2, radius=br, matrix=Matrix.Translation((bx, by, bz)))
            f_b = p._new_faces(res["verts"])
            tk.smooth_faces(f_b)
            p.paint(f_b, "prop_bubble")

    # Dried foaming dribble running down front glass + pale crusted ring on the wood in jar_d!
    if state == "d":
        p.rod("prop_dribble", (0.032, -0.108, 0.40), (0.042, -0.143, 0.25), 0.014, r2=0.010, segs=6)
        p.rod("prop_dribble", (0.042, -0.143, 0.25), (0.036, -0.143, 0.055), 0.010, r2=0.016, segs=6)
        p.rod("prop_dribble", (-0.032, -0.112, 0.39), (-0.034, -0.143, 0.26), 0.011, r2=0.007, segs=6)
        p.ring("prop_dribble", 0.132, 0.172, 0.008, segs=segs, loc=(0.0, 0.0, 0.004))

    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # 2. Separate transparent green-tinted mesh `Glass` (alphaMode BLEND, thick neck & rim!)
    g = pk.CampPart("Glass")
    glass_prof = [
        (0.118, 0.000),
        (0.139, 0.030),
        (0.140, 0.255),  # 0.28 m across!
        (0.128, 0.312),
        (0.098, 0.348),
        (0.098, 0.415),
        (0.108, 0.432),
    ]
    _lathe_smooth(g, glass_prof, segs, "prop_jar_glass", rgb=(1.0, 1.0, 1.0), uv_z=(0.0, 0.432))
    g.to_object(origin=(0.0, 0.0, 0.0), parent=root)

    # 3. Separate opaque mesh `Brew` with wrapped 512x512 cucumber & dill brine texture!
    b = pk.CampPart("Brew")
    b_prof = [
        (0.112, 0.024),
        (0.131, 0.046),
        (0.132, 0.150),
        (0.132, 0.252),
        (0.118, 0.305),
        (0.093, 0.342),
    ]
    _lathe_smooth(b, b_prof, segs, "prop_brew_tex", rgb=(1.0, 1.0, 1.0), uv_z=(0.024, 0.342))
    b.to_object(origin=(0.0, 0.0, 0.0), parent=root)

    # Bind warm brine (alpha progresses clear -> milky -> cloudy -> opaque so 3D cucumbers shine through!),
    # bumpy cucumber skin, dill sprigs, cream linen cloth, and very clear warm-tinted glass!
    brew_alpha = {"a": 0.36, "b": 0.56, "c": 0.78, "d": 0.94}[state]
    tk.bind_obj_material(root, "prop_brew_tex", lambda: tk.make_textured_material(f"prop_brew_{state}", f"jar_brew_{state}.png", rough=0.16, alpha=brew_alpha))
    tk.bind_obj_material(root, "prop_cucumber", lambda: tk.make_textured_material("prop_cucumber", "cucumber_skin.png", rough=0.44))
    tk.bind_obj_material(root, "prop_dill", lambda: tk.make_textured_material("prop_dill", None, rgb=(0.44, 0.62, 0.16), rough=0.68))
    tk.bind_obj_material(root, "prop_cloth_tex", lambda: tk.make_textured_material("prop_cloth_tex", "jar_cloth.png", rough=0.92))
    tk.bind_obj_material(root, "prop_jar_glass", lambda: tk.make_textured_material("prop_jar_glass", None, rgb=(0.86, 0.90, 0.66), rough=0.06, alpha=0.14))
    tk.bind_obj_material(root, "prop_string", lambda: tk.make_textured_material("prop_string", None, rgb=(0.64, 0.50, 0.30), rough=0.94))
    tk.bind_obj_material(root, "prop_bubble", lambda: tk.make_textured_material("prop_bubble", None, rgb=(0.96, 0.94, 0.82), rough=0.12))
    tk.bind_obj_material(root, "prop_dribble", lambda: tk.make_textured_material("prop_dribble", None, rgb=(0.86, 0.80, 0.62), rough=0.46))

    return root


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"JAR2_OK {name}{suffix}.glb tris={vis_tris}")


def main():
    out_dir = pk.CAMP_MODELS
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                out_dir = args[i + 1]
    os.makedirs(out_dir, exist_ok=True)
    for st in ("a", "b", "c", "d"):
        _export_with_lods(f"jar_{st}", lambda detail, s=st: build_jar_state(s, detail=detail), out_dir)


if __name__ == "__main__":
    main()
