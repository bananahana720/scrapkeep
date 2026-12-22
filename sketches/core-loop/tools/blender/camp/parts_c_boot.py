"""Camp evolving prop 1: boot_crate and boot_a..d (plus _lod1, _lod2).

Conventions:
  - Blender Z-up, front along -Y (-> glTF +Z), origin at bottom center (z=0).
  - boot_crate: 0.70 x 0.50 x 0.35 m slatted crate (separate file).
  - boot_a..d: identical base rubber boot (0.60 m tall, 0.50 m long along front -Y).
  - Separate animated nodes: HenHead (pivot at neck), Chick1..Chick5 (pivot at feet, 0.14 m tall).
  - No lights, no collision.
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

# Matte storytelling slots (force white COLOR_0 unless explicitly masked for Camp).
EXTRA_SLOTS = {
    "prop_rubber":   {"rgb": (0.14, 0.16, 0.13), "rough": 0.48, "metal": 0.00},
    "prop_straw":    {"rgb": (0.76, 0.62, 0.28), "rough": 0.94, "metal": 0.00},
    "prop_hen":      {"rgb": (0.58, 0.30, 0.16), "rough": 0.88, "metal": 0.00},
    "prop_comb":     {"rgb": (0.72, 0.14, 0.12), "rough": 0.65, "metal": 0.00},
    "prop_beak":     {"rgb": (0.86, 0.62, 0.18), "rough": 0.52, "metal": 0.00},
    "prop_chick":    {"rgb": (0.94, 0.78, 0.26), "rough": 0.90, "metal": 0.00},
    "prop_eye":      {"rgb": (0.05, 0.05, 0.05), "rough": 0.20, "metal": 0.00},
}
pk.CAMP_SLOTS.update(EXTRA_SLOTS)

_ORIG_PAINT = pk.CampPart.paint
def _paint_white_prop(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
    if slot.startswith("prop_") and rgb == (0.0, 0.0, 0.0):
        rgb = (1.0, 1.0, 1.0)
    return _ORIG_PAINT(self, faces, slot, rgb)
pk.CampPart.paint = _paint_white_prop


def _ico(part, slot, radius, subdiv=1, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), rgb=(0, 0, 0)):
    m = Matrix.LocRotScale(Vector(loc), Euler(rot).to_quaternion(), Vector(scale))
    res = bmesh.ops.create_icosphere(part.bm, subdivisions=subdiv, radius=radius, matrix=m)
    return part.paint(part._new_faces(res["verts"]), slot, rgb)


def build_boot_crate(detail=2):
    pk.reset_scene()
    p = pk.CampPart("boot_crate")
    w, d, h = 0.70, 0.50, 0.35

    # Corner posts
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            p.box("camp_timber", (0.048, 0.048, h),
                  loc=(sx * (w * 0.5 - 0.026), sy * (d * 0.5 - 0.026), h * 0.5),
                  rgb=(0.34, 0.08, 0.22), bevel=0.006 if detail >= 2 else 0.0)
    # Slatted floor boards + top deck (closed flat top so boot sits solidly!)
    for oy in (-0.16, 0.0, 0.16):
        p.box("camp_plank", (w - 0.01, 0.148, 0.026), loc=(0.0, oy, h - 0.013),
              rgb=(0.18, 0.06, 0.14), bevel=0.005 if detail >= 2 else 0.0)
        p.box("camp_timber", (w - 0.04, 0.135, 0.022), loc=(0.0, oy, 0.011), rgb=(0.45, 0.12, 0.26))
    # Horizontal side slats with real light gaps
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
    # Corner iron brackets & nails
    if detail >= 1:
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                p.box("camp_iron", (0.065, 0.065, 0.032), loc=(sx * (w * 0.5 - 0.022), sy * (d * 0.5 - 0.022), h - 0.028),
                      rgb=(0.14, 0.04, 0.56))
    return p.to_object(origin=(0.0, 0.0, 0.0))


def _add_boot_base(part, detail=2):
    """Single rugged rubber work boot: 0.60 m tall, 0.50 m long along front (-Y)."""
    segs = 18 if detail >= 2 else (12 if detail == 1 else 8)
    # Thick lugged sole + distinct heel (origin at bottom center z=0, toe toward -Y)
    part.box("prop_rubber", (0.20, 0.48, 0.042), loc=(0.0, -0.02, 0.021), bevel=0.012 if detail >= 1 else 0.0)
    # Distinct heel block
    part.box("prop_rubber", (0.195, 0.16, 0.056), loc=(0.0, 0.14, 0.028), bevel=0.008 if detail >= 1 else 0.0)
    # Rounded vamp / toe box sweeping toward -Y (total length ~0.50 m: +0.22 to -0.28)
    _ico(part, "prop_rubber", 0.125, subdiv=2 if detail >= 2 else 1, loc=(0.0, -0.14, 0.088), scale=(0.86, 1.24, 0.64))
    _ico(part, "prop_rubber", 0.118, subdiv=2 if detail >= 2 else 1, loc=(0.0, 0.02, 0.135), scale=(0.88, 1.15, 0.88))

    # Tall leaning hollow-rimmed shaft (tilts slightly forward/right, top at z = 0.60 m)
    rings_spec = [
        (0.00, 0.09, 0.12, 0.105, 0.125),
        (0.01, 0.10, 0.25, 0.112, 0.122),
        (0.02, 0.11, 0.40, 0.120, 0.128),
        (0.03, 0.12, 0.56, 0.132, 0.138),
        (0.03, 0.12, 0.60, 0.142, 0.146),  # rolled collar lip
    ]
    outer_loops, inner_loops = [], []
    for cx, cy, cz, rx, ry in rings_spec:
        o_r, i_r = [], []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            ca, sa = math.cos(a), math.sin(a)
            o_r.append(part.bm.verts.new(Vector((cx + ca * rx, cy + sa * ry, cz))))
            i_r.append(part.bm.verts.new(Vector((cx + ca * (rx - 0.022), cy + sa * (ry - 0.022), max(0.14, cz - 0.012)))))
        outer_loops.append(o_r)
        inner_loops.append(i_r)
    faces = []
    for k in range(len(rings_spec) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            faces.append(part.bm.faces.new((outer_loops[k][i], outer_loops[k][i2], outer_loops[k + 1][i2], outer_loops[k + 1][i])))
            faces.append(part.bm.faces.new((inner_loops[k][i], inner_loops[k + 1][i], inner_loops[k + 1][i2], inner_loops[k][i2])))
    # Close top collar lip & inner bottom floor
    for i in range(segs):
        i2 = (i + 1) % segs
        faces.append(part.bm.faces.new((outer_loops[-1][i], outer_loops[-1][i2], inner_loops[-1][i2], inner_loops[-1][i])))
        faces.append(part.bm.faces.new((outer_loops[0][i], inner_loops[0][i], inner_loops[0][i2], outer_loops[0][i2])))
    faces.append(part.bm.faces.new(list(reversed(inner_loops[0]))))
    part.paint(faces, "prop_rubber")

    # Side buckle strap for classic salvage boot outline
    if detail >= 1:
        part.box("camp_leather", (0.25, 0.036, 0.034), loc=(0.025, 0.115, 0.49), rgb=(0.24, 0.06, 0.0))
        part.box("camp_brass", (0.022, 0.046, 0.046), loc=(0.148, 0.115, 0.49), rgb=(0.02, 0.04, 0.06))


def _add_straw(part, cx, cy, cz, count=14, spread=0.11):
    for i in range(count):
        a = i * (2.0 * math.pi / count) + 0.35
        r0 = spread * (0.2 + 0.5 * ((i * 7) % 5) / 4.0)
        p0 = (cx + math.cos(a) * r0 * 0.5, cy + math.sin(a) * r0 * 0.5, cz - 0.05)
        p1 = (cx + math.cos(a) * (r0 + 0.12), cy + math.sin(a) * (r0 + 0.12), cz + 0.05 + 0.05 * ((i * 3) % 3))
        part.rod("prop_straw", p0, p1, 0.008, r2=0.004, segs=4)


def _build_hen_head(neck_pt, detail=2):
    """Separate node `HenHead` pivoted at neck so Camp can let her peck."""
    h = pk.CampPart("HenHead")
    nx, ny, nz = neck_pt
    sub = 2 if detail >= 2 else 1
    # Neck + rounded head
    h.rod("prop_hen", (nx, ny, nz - 0.02), (nx, ny - 0.04, nz + 0.095), 0.048, r2=0.040, segs=8)
    _ico(h, "prop_hen", 0.058, subdiv=sub, loc=(nx, ny - 0.048, nz + 0.11), scale=(0.92, 1.05, 0.96))
    # Bright red comb + wattle
    for i, oy in enumerate((-0.02, 0.0, 0.022)):
        _ico(h, "prop_comb", 0.022, subdiv=1, loc=(nx, ny - 0.048 + oy, nz + 0.168 - abs(i - 1) * 0.008), scale=(0.45, 0.72, 1.05))
    _ico(h, "prop_comb", 0.016, subdiv=1, loc=(nx, ny - 0.095, nz + 0.072), scale=(0.55, 0.65, 1.1))
    # Pointed beak facing front (-Y)
    h.rod("prop_beak", (nx, ny - 0.088, nz + 0.105), (nx, ny - 0.155, nz + 0.092), 0.022, r2=0.004, segs=5)
    # Eyes
    for sx in (-1.0, 1.0):
        _ico(h, "prop_eye", 0.010, subdiv=1, loc=(nx + sx * 0.042, ny - 0.082, nz + 0.122))
    return h


def _add_hen_body(part, loc, standing=False, detail=2):
    """Hen torso + wings + fan tail; returns neck pivot point for HenHead."""
    cx, cy, cz = loc
    sub = 2 if detail >= 2 else 1
    _ico(part, "prop_hen", 0.128, subdiv=sub, loc=(cx, cy, cz), scale=(0.88, 1.24, 0.88))
    # Folded wings
    for sx in (-1.0, 1.0):
        _ico(part, "prop_hen", 0.095, subdiv=1, loc=(cx + sx * 0.088, cy + 0.02, cz + 0.012), scale=(0.42, 1.12, 0.72), rot=(0.1, 0.0, sx * -0.18))
    # Upright fan tail feathers behind (+Y)
    for ox, tilt in ((-0.032, -0.22), (0.0, 0.0), (0.032, 0.22)):
        part.box("prop_hen", (0.032, 0.14, 0.15), loc=(cx + ox, cy + 0.145, cz + 0.095), rot=(-0.48, tilt, 0.0), bevel=0.008)
    if standing:
        for sx in (-0.048, 0.048):
            part.rod("prop_beak", (cx + sx, cy, cz - 0.09), (cx + sx, cy, cz - 0.185), 0.011, segs=5)
            part.rod("prop_beak", (cx + sx, cy, cz - 0.185), (cx + sx, cy - 0.055, cz - 0.185), 0.009, segs=4)
    return (cx, cy - 0.095, cz + 0.065)


def _build_chick(name, foot_pt, yaw=0.0, detail=2):
    """Separate node `Chick1..5` pivoted at feet (0.14 m tall, large on purpose!)."""
    c = pk.CampPart(name)
    fx, fy, fz = foot_pt
    sub = 2 if detail >= 2 else 1
    def lp(dx, dy, dz):
        ca, sa = math.cos(yaw), math.sin(yaw)
        return (fx + dx * ca - dy * sa, fy + dx * sa + dy * ca, fz + dz)

    # Little legs + feet planted at fz
    for sx in (-0.018, 0.018):
        c.rod("prop_beak", lp(sx, 0.0, 0.0), lp(sx, 0.0, 0.042), 0.006, segs=4)
        c.rod("prop_beak", lp(sx, 0.0, 0.005), lp(sx, -0.026, 0.005), 0.006, segs=4)
    # Plump round fluffy body + head (total height exactly ~0.14 m!)
    _ico(c, "prop_chick", 0.048, subdiv=sub, loc=lp(0.0, 0.008, 0.068), scale=(0.94, 1.08, 0.90))
    _ico(c, "prop_chick", 0.036, subdiv=sub, loc=lp(0.0, -0.022, 0.108))
    # Tiny orange beak & eyes
    c.rod("prop_beak", lp(0.0, -0.052, 0.106), lp(0.0, -0.078, 0.100), 0.011, r2=0.002, segs=4)
    for sx in (-1.0, 1.0):
        _ico(c, "prop_eye", 0.006, subdiv=1, loc=lp(sx * 0.026, -0.046, 0.114))
    return c


def build_boot_state(state, detail=2):
    pk.reset_scene()
    p = pk.CampPart(f"boot_{state}")
    _add_boot_base(p, detail=detail)
    _add_straw(p, 0.03, 0.12, 0.57, count=14 if detail >= 2 else 8)

    neck_pt = None
    chicks = []
    if state in ("b", "c"):
        neck_pt = _add_hen_body(p, (0.03, 0.11, 0.59), standing=False, detail=detail)
        if state == "c":
            chicks = [
                ("Chick1", (-0.09, 0.04, 0.56), 0.35),
                ("Chick2", ( 0.13, 0.06, 0.56), -0.45),
            ]
    elif state == "d":
        # Hen standing proudly on the boot toe!
        neck_pt = _add_hen_body(p, (0.0, -0.14, 0.31), standing=True, detail=detail)
        # 5 chicks on & around the boot and crate floor footprint (y >= 0.0)
        chicks = [
            ("Chick1", (-0.07, 0.09, 0.56), 0.25),
            ("Chick2", ( 0.10, 0.11, 0.56), -0.35),
            ("Chick3", (-0.18, -0.16, 0.0), 0.55),
            ("Chick4", ( 0.20, -0.12, 0.0), -0.40),
            ("Chick5", ( 0.17,  0.12, 0.0), -1.10),
        ]

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    if neck_pt is not None:
        hh = _build_hen_head(neck_pt, detail=detail)
        hh.to_object(origin=neck_pt, parent=root)
    for cname, fpt, yaw in chicks:
        ch = _build_chick(cname, fpt, yaw=yaw, detail=detail)
        ch.to_object(origin=fpt, parent=root)
    return root


def _export_with_lods(name, fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"BOOT_OK {name}{suffix}.glb tris={vis_tris}")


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
