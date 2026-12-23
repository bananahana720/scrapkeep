"""Shared Blender helpers for Camp people's places (assets/models/camp/people/).

Reuses parts_kit.py's clean Camp material slots, linear single-COLOR_0 mask,
watertight manifold normal check, and canonical glTF export.
Target triangle band: 300 to 2,000 triangles per GLB.
"""

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
SKETCH = os.path.normpath(os.path.join(BLENDER_ROOT, "..", ".."))
PEOPLE_MODELS = os.path.join(SKETCH, "assets", "models", "camp", "people")

for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402

# Small matte storytelling detail colours (left untouched by CampKit's camp_* slot dresser).
DETAIL_SLOTS = {
    "prop_bread":       {"rgb": (0.64, 0.42, 0.21), "rough": 0.92, "metal": 0.00},
    "prop_apple_red":   {"rgb": (0.62, 0.16, 0.12), "rough": 0.48, "metal": 0.00},
    "prop_apple_flesh": {"rgb": (0.86, 0.80, 0.58), "rough": 0.65, "metal": 0.00},
    "prop_ceramic":     {"rgb": (0.80, 0.76, 0.68), "rough": 0.28, "metal": 0.00},
    "prop_tea":         {"rgb": (0.14, 0.07, 0.03), "rough": 0.12, "metal": 0.00},
    "prop_paper":       {"rgb": (0.80, 0.68, 0.48), "rough": 0.92, "metal": 0.00},
    "prop_string":      {"rgb": (0.60, 0.50, 0.34), "rough": 0.95, "metal": 0.00},
    "prop_pencil":      {"rgb": (0.74, 0.56, 0.18), "rough": 0.68, "metal": 0.00},
    "prop_chalk":       {"rgb": (0.88, 0.86, 0.80), "rough": 0.98, "metal": 0.00},
    "prop_scarf":       {"rgb": (0.68, 0.30, 0.18), "rough": 0.94, "metal": 0.00},
    "prop_lens_dark":   {"rgb": (0.08, 0.09, 0.11), "rough": 0.18, "metal": 0.20},
    "prop_lamp_dark":   {"rgb": (0.10, 0.09, 0.09), "rough": 0.10, "metal": 0.15},
    "prop_mat_woven":   {"rgb": (0.42, 0.34, 0.24), "rough": 0.96, "metal": 0.00},
    "prop_blanket":     {"rgb": (0.48, 0.34, 0.24), "rough": 0.95, "metal": 0.00},
}
pk.CAMP_SLOTS.update(DETAIL_SLOTS)

import bmesh
from mathutils import Euler, Matrix, Vector

# Add icosphere helper and force white COLOR_0 on prop_* slots (Godot multiplies
# StandardMaterial3D albedo by COLOR_0 when COLOR_0 is present in glTF!).
_ORIG_PAINT = pk.CampPart.paint
def _paint_people(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_people

if not hasattr(pk.CampPart, "ico"):
    def _ico(self, slot, radius, subdiv=1, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), rgb=(0, 0, 0)):
        m = Matrix.LocRotScale(Vector(loc), Euler(rot).to_quaternion(), Vector(scale))
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius, matrix=m)
        return self.paint(self._new_faces(res["verts"]), slot, rgb)
    pk.CampPart.ico = _ico

# Re-export convenience aliases so every people recipe stays crisp and compact.
CampPart = pk.CampPart
reset_scene = pk.reset_scene
add_empty = pk.add_empty
add_colonly_box = pk.add_colonly_box
export_camp_glb = pk.export_camp_glb
check_glb_color_attrs = pk.check_glb_color_attrs


def out_dir_from_argv(argv):
    if "--" in argv:
        args = argv[argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                return args[i + 1]
    return PEOPLE_MODELS


def assert_tri_band(path, vis_tris, lo=300, hi=2000):
    if not (lo <= vis_tris <= hi):
        raise RuntimeError(f"{os.path.basename(path)}: {vis_tris} tris outside [{lo}, {hi}]")
    print(f"PEOPLE_OK {os.path.basename(path)} tris={vis_tris}")
