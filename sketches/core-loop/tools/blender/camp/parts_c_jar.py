"""Camp evolving prop 3: jar_a..d (preserving jar that turns cloudy, plus _lod1, _lod2).

Conventions:
  - 0.45 m tall, 0.28 m across, origin at bottom center (z=0).
  - Separate meshes named `Glass` and `Brew`!
  - `Brew` is opaque and vertex-coloured bottom-to-top per state (clear -> milky bottom -> cloudy -> opaque).
  - Tied cloth over lid domes up in `c` and pushes right up in `d` with dried dribble + wood ring.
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
    "prop_jar_glass": {"rgb": (0.86, 0.94, 0.90), "rough": 0.08, "metal": 0.00},
    "prop_brew":      {"rgb": (1.00, 1.00, 1.00), "rough": 0.24, "metal": 0.00},
    "prop_cucumber":  {"rgb": (0.28, 0.48, 0.20), "rough": 0.56, "metal": 0.00},
    "prop_cloth_lid": {"rgb": (0.82, 0.75, 0.60), "rough": 0.92, "metal": 0.00},
    "prop_string":    {"rgb": (0.64, 0.52, 0.34), "rough": 0.95, "metal": 0.00},
    "prop_bubble":    {"rgb": (0.94, 0.92, 0.84), "rough": 0.14, "metal": 0.00},
    "prop_dribble":   {"rgb": (0.84, 0.80, 0.68), "rough": 0.42, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _lathe(part, profile, segs, slot, rgb=(1.0, 1.0, 1.0)):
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
    return part.paint(faces, slot, rgb)


def _brew_color_for(state, t_height):
    """Per-vertex bottom-to-top RGB gradient (t=0 bottom, t=1 top surface)."""
    if state == "a":
        # Clear pale green-gold brine
        return (0.42 + 0.10 * t_height, 0.62 + 0.08 * t_height, 0.34 + 0.06 * t_height)
    if state == "b":
        # Milky sediment below, clearer green-gold above!
        mix = max(0.0, min(1.0, (t_height - 0.18) / 0.40))
        r = 0.86 * (1.0 - mix) + 0.44 * mix
        g = 0.84 * (1.0 - mix) + 0.62 * mix
        b = 0.72 * (1.0 - mix) + 0.36 * mix
        return (r, g, b)
    if state == "c":
        # Cloudy throughout
        return (0.82 - 0.12 * t_height, 0.80 - 0.08 * t_height, 0.66 - 0.10 * t_height)
    # state == "d": nearly opaque creamy pale yellow-grey!
    return (0.88 - 0.06 * t_height, 0.84 - 0.06 * t_height, 0.70 - 0.06 * t_height)


def build_jar_state(state, detail=2):
    pk.reset_scene()
    segs = 20 if detail >= 2 else (14 if detail == 1 else 10)

    # 1. Root hardware & tied cloth & cucumbers & dribble ring
    p = pk.CampPart(f"jar_{state}")
    # Wire bail clip around jar neck (z = 0.34..0.41)
    p.ring("camp_worn", 0.098, 0.110, 0.014, segs=segs, loc=(0.0, 0.0, 0.355), rgb=(0.04, 0.04, 0.14))
    for sx in (-1.0, 1.0):
        p.rod("camp_worn", (sx * 0.108, 0.0, 0.355), (sx * 0.114, 0.0, 0.425), 0.006, segs=4, rgb=(0.04, 0.04, 0.14))
    # Front lever bail handle loop
    p.rod("camp_worn", (-0.112, -0.01, 0.355), (-0.075, -0.148, 0.285), 0.006, segs=4, rgb=(0.04, 0.04, 0.14))
    p.rod("camp_worn", ( 0.112, -0.01, 0.355), ( 0.075, -0.148, 0.285), 0.006, segs=4, rgb=(0.04, 0.04, 0.14))
    p.rod("camp_worn", (-0.075, -0.148, 0.285), (0.075, -0.148, 0.285), 0.006, segs=4, rgb=(0.04, 0.04, 0.14))

    # Tied cloth over the lid: flat in a/b, domed in c, pushed right up in d!
    dome_h = 0.012 if state in ("a", "b") else (0.048 if state == "c" else 0.092)
    cloth_prof = [
        (0.112, 0.375),
        (0.122, 0.405),
        (0.108, 0.428),
        (0.068, 0.435 + dome_h * 0.72),
        (0.022, 0.438 + dome_h),
    ]
    _lathe(p, cloth_prof, segs, "prop_cloth_lid")
    # String tied tightly around cloth skirt
    p.ring("prop_string", 0.108, 0.120, 0.016, segs=segs, loc=(0.0, 0.0, 0.398))
    p.rod("prop_string", (0.02, -0.118, 0.398), (0.055, -0.155, 0.352), 0.005, segs=4)
    p.rod("prop_string", (-0.02, -0.118, 0.398), (-0.052, -0.148, 0.348), 0.005, segs=4)

    # Ribbed cucumbers tucked inside near front wall (clearly visible in jar_a, peeking in b!)
    if state in ("a", "b"):
        cukes = [
            (-0.052, -0.062, 0.18, 0.08, 0.12),
            ( 0.048, -0.058, 0.19, -0.10, -0.08),
            ( 0.002,  0.045, 0.17, 0.05, 0.06),
            (-0.068,  0.032, 0.16, -0.08, 0.10),
        ]
        for cx, cy, cz, rx, ry in cukes:
            p.cyl("prop_cucumber", 0.032, 0.028, 0.24, segs=8, loc=(cx, cy, cz), rot=(rx, ry, 0.0))

    # Two fermentation bubbles pressed right against front glass in jar_c!
    if state == "c":
        for bx, by, bz, br in ((-0.045, -0.124, 0.24, 0.022), (0.038, -0.122, 0.16, 0.018)):
            res = bmesh.ops.create_icosphere(p.bm, subdivisions=1, radius=br, loc=(bx, by, bz)) if False else \
                bmesh.ops.create_icosphere(p.bm, subdivisions=1, radius=br, matrix=Matrix.Translation((bx, by, bz)))
            p.paint(p._new_faces(res["verts"]), "prop_bubble")

    # Dried dribble on front glass + pale ring on the wood in jar_d!
    if state == "d":
        p.rod("prop_dribble", (0.035, -0.108, 0.40), (0.042, -0.140, 0.24), 0.012, r2=0.009, segs=5)
        p.rod("prop_dribble", (0.042, -0.140, 0.24), (0.038, -0.140, 0.06), 0.009, r2=0.013, segs=5)
        p.rod("prop_dribble", (-0.028, -0.112, 0.39), (-0.032, -0.140, 0.28), 0.009, r2=0.006, segs=5)
        # Pale dried foam ring on the wood table around base (z = 0.004)
        p.ring("prop_dribble", 0.132, 0.168, 0.008, segs=segs, loc=(0.0, 0.0, 0.004))

    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # 2. Separate mesh `Glass` (0.28 m across, 0.45 m tall envelope)
    g = pk.CampPart("Glass")
    glass_prof = [
        (0.115, 0.000),
        (0.138, 0.028),
        (0.140, 0.245),  # 0.28 m across!
        (0.128, 0.305),
        (0.098, 0.345),
        (0.098, 0.415),
        (0.106, 0.432),
    ]
    _lathe(g, glass_prof, segs, "prop_jar_glass")
    g.to_object(origin=(0.0, 0.0, 0.0), parent=root)

    # 3. Separate mesh `Brew` (opaque, per-vertex coloured bottom-to-top!)
    b = pk.CampPart("Brew")
    b_prof = [
        (0.105, 0.018),
        (0.126, 0.042),
        (0.128, 0.140),
        (0.128, 0.240),
        (0.114, 0.295),
        (0.092, 0.325),
    ]
    b_faces = _lathe(b, b_prof, segs, "prop_brew", rgb=(1.0, 1.0, 1.0))
    z_min, z_max = 0.018, 0.325
    for f in b_faces:
        for loop in f.loops:
            t = max(0.0, min(1.0, (loop.vert.co.z - z_min) / (z_max - z_min)))
            r, gr, bl = _brew_color_for(state, t)
            loop[b.col] = (r, gr, bl, 1.0)
    b.to_object(origin=(0.0, 0.0, 0.0), parent=root)

    return root


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"JAR_OK {name}{suffix}.glb tris={vis_tris}")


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
