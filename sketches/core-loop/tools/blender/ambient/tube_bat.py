"""The Dig tube bat (ambient life record, ambient_kinds.gd "tube_bat"; NB3 Tier-1 earth-tone rebuild).

A unified ultra-plump spherical dusty taupe-brown cave furball hanging upside down from ceiling origin (0, 0, 0) into
-Y (about 0.20 m from grip feet to ear tips). Topped at the ceiling grip by chunky feet with warm-cream circular paw
pads, crowned at the hanging head by closely-set cupped teardrop ears with cream inner hollows, a warm-cream face patch
tucked neatly on the front with glossy catchlit espresso eyes and tiny button nose, and folded scalloped parchment-taupe
leathery cape wings sculpted with raised radiating umber wing-bone ribs and a 3-lobe scalloped hem.

Bones: root (grip point), torso (sways & carries wings), body (furball, face, feet; pitches into flight), ear_l, ear_r,
wing_l, wing_r.
Clips: idle (2.8 s), move (1.2 s: flight wingbeats), react (2.0 s: shiver, unfold, drop & hover; hold loop from 0.8 s).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/tube_bat.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Vector
from _life import Critter, _B, args

life = Critter("tube_bat")
CY = -0.102

# Smooth unified spherical dusty taupe-brown furball (zero back VC blotch!)
life.ellipsoid("body", "body", (0, CY, 0.0), (0.066, 0.068, 0.065), subsurf=1, u=12, v=8)

# Warm cream face patch tucked cleanly on front, glossy catchlit espresso eyes & tiny button nose
life.ellipsoid("body", "cream", (0, -0.124, -0.049), (0.033, 0.029, 0.018), rot=(-18, 0, 0), subsurf=0, u=10, v=6)
life.ellipsoid("body", "eye", (0, -0.132, -0.065), (0.0072, 0.0056, 0.0056), subsurf=0, u=6, v=4)
for s in (-1, 1):
    life.ellipsoid("body", "eye", (0.019 * s, -0.115, -0.059), (0.0085, 0.0092, 0.0064), subsurf=0, u=8, v=5)
    life.ellipsoid("body", "cream", (0.022 * s, -0.112, -0.064), (0.0024, 0.0026, 0.0018), subsurf=0, u=5, v=3)

# Two clean smooth rounded hanging grip feet DEEPLY rooted into the top of the furball (zero floating air gap!)
for s in (-1, 1):
    fx = 0.021 * s
    life.ellipsoid("body", "wing_rib", (fx, -0.032, -0.004), (0.015, 0.028, 0.016), subsurf=0, u=10, v=6)
    life.ellipsoid("body", "cream", (fx, -0.022, -0.017), (0.0082, 0.0105, 0.0050), subsurf=0, u=8, v=5)

# Closely-set cupped teardrop ears DEEPLY rooted into the hanging crown (zero floating air gap from any angle!)
for s, bone in ((-1, "ear_l"), (1, "ear_r")):
    life.ellipsoid(bone, "wing_rib", (0.034 * s, -0.156, -0.015), (0.022, 0.035, 0.015), rot=(0, 0, 16 * s), subsurf=0, u=10, v=6)
    life.ellipsoid(bone, "cream", (0.034 * s, -0.160, -0.027), (0.012, 0.020, 0.005), rot=(0, 0, 16 * s), subsurf=0, u=8, v=5)

# Hero hook: continuous watertight scalloped parchment-taupe folded bat-cape wings with flush sculpted umber ribs
# (zero detached rods, zero poking prongs, zero separated slabs!)
NU, NV = 15, 6
RIB_COLS = (0, 5, 10, 15)
for s, bone in ((-1, "wing_l"), (1, "wing_r")):
    wp = life.part(bone)
    with wp.region(bevel=0, subsurf=0, detail=1):
        outer, inner = [], []
        for i in range(NU + 1):
            u = i / NU
            # 3 smooth scalloped hem arches peaking at rib lines i = 0, 5, 10, 15
            seg_u = (i % 5) / 5.0
            scallop = 0.011 * math.sin(math.pi * seg_u) if i < NU else 0.0
            is_rib = min(abs(i - r) for r in RIB_COLS) == 0
            rib_bump = 0.0026 if is_rib else 0.0
            length = (0.094 - 0.024 * u) - scallop
            col_o, col_i = [], []
            for j in range(NV + 1):
                v = j / NV
                y = -0.068 - v * length
                z = -0.010 + u * (0.020 + 0.050 * v)
                # Taper top wing shoulder smoothly into the furball contour (zero flat 90-deg horizontal top shelf!)
                dy = (y - CY) / 0.064
                dz = z / 0.063
                body_x = 0.063 * math.sqrt(max(0.0, 1.0 - dy * dy - dz * dz))
                shoulder_blend = min(1.0, v / 0.28)
                cape_x = (0.066 - 0.014 * u) * (1.0 - 0.14 * (v - 0.35) ** 2)
                xo = body_x * (1.0 - shoulder_blend) + max(body_x + 0.0045, cape_x) * shoulder_blend + rib_bump * (0.25 + 0.75 * v)
                thick = 0.0058 * shoulder_blend * (1.0 - 0.40 * v) + 0.0018
                xi = xo - thick
                col_o.append(wp.bm.verts.new(_B @ Vector((xo * s, y, z))))
                col_i.append(wp.bm.verts.new(_B @ Vector((xi * s, y, z))))
            outer.append(col_o)
            inner.append(col_i)
        rib_faces, wing_faces, all_faces = [], [], []
        for i in range(NU):
            paint_rib = i in (0, 4, 5, 9, 10, 14)
            for j in range(NV):
                fo = wp.bm.faces.new((outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1]))
                fi = wp.bm.faces.new((inner[i][j], inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j]))
                all_faces.extend((fo, fi))
                if paint_rib:
                    rib_faces.append(fo)
                    wing_faces.append(fi)
                else:
                    wing_faces.extend((fo, fi))
        # Close all 4 perimeter edges watertight (top, scalloped hem, leading edge, trailing edge)
        for i in range(NU):
            ft = wp.bm.faces.new((outer[i][0], inner[i][0], inner[i + 1][0], outer[i + 1][0]))
            fb = wp.bm.faces.new((outer[i][NV], outer[i + 1][NV], inner[i + 1][NV], inner[i][NV]))
            all_faces.extend((ft, fb))
            rib_faces.append(fb)
            wing_faces.append(ft)
        for j in range(NV):
            fl = wp.bm.faces.new((outer[0][j], outer[0][j + 1], inner[0][j + 1], inner[0][j]))
            fr = wp.bm.faces.new((outer[NU][j], inner[NU][j], inner[NU][j + 1], outer[NU][j + 1]))
            all_faces.extend((fl, fr))
            rib_faces.extend((fl, fr))
        bmesh.ops.recalc_face_normals(wp.bm, faces=all_faces)
        wp.paint(wing_faces, "critter", life.col("wing"))
        wp.paint(rib_faces, "critter", life.col("wing_rib"))

life.rig([
    ("root", (0, 0, 0), None),
    ("torso", (0, CY, 0), "root"),
    ("body", (0, CY, 0), "torso"),
    ("ear_l", (-0.036, -0.152, -0.016), "body"),
    ("ear_r", (0.036, -0.152, -0.016), "body"),
    ("wing_l", (-0.058, -0.072, 0), "torso"),
    ("wing_r", (0.058, -0.072, 0), "torso"),
])

REST = {}
FLY = (90, 0, 180)


def wings(angle, yaw=0.0, tuck=1.0):
    """wing_l / wing_r keys' poses for a roll of `angle` (right wing +, left mirrored)."""
    return ({"rot": (0, -yaw, -angle), "scale": (1, tuck, 1)}, {"rot": (0, yaw, angle), "scale": (1, tuck, 1)})


life.cycle("idle", 2.8, {
    "torso": [(0, REST), (0.7, {"rot": (0, 0, 2.5), "loc": (0, 0.002, 0)}), (1.4, REST),
              (2.1, {"rot": (0, 0, -2.5), "loc": (0, 0.002, 0)})],
    "body": [(0, REST), (0.7, {"scale": (1.035, 1.045, 1.035), "rot": (3, 0, 0)}), (1.4, REST),
             (2.1, {"scale": (1.035, 1.045, 1.035), "rot": (-3, 0, 0)})],
    "wing_l": [(0, REST), (0.7, {"rot": (0, 0, -2.5), "scale": (1.03, 1.0, 1.03)}), (1.4, REST),
               (2.1, {"rot": (0, 0, -1.0), "scale": (1.03, 1.0, 1.03)})],
    "wing_r": [(0, REST), (0.7, {"rot": (0, 0, 2.5), "scale": (1.03, 1.0, 1.03)}), (1.4, REST),
               (2.1, {"rot": (0, 0, 1.0), "scale": (1.03, 1.0, 1.03)})],
    "ear_l": [(0, REST), (1.7, REST), (1.85, {"rot": (0, 0, 14)}), (2.0, {"rot": (0, 0, -6)}), (2.2, REST)],
    "ear_r": [(0, REST), (0.4, {"rot": (0, 0, 4)}), (0.9, REST)],
})

up_l, up_r = wings(125, 8)
dn_l, dn_r = wings(55, -8)
flap = {"wing_l": [], "wing_r": [], "torso": [], "ear_l": [], "ear_r": []}
for i in range(6):
    t = round(i * 0.2, 4)
    a_l, a_r = (up_l, up_r) if i % 2 == 0 else (dn_l, dn_r)
    flap["wing_l"].append((t, a_l))
    flap["wing_r"].append((t, a_r))
    flap["torso"].append((t, {"loc": (0, -0.012 if i % 2 == 0 else 0.012, 0.0), "rot": (-6 if i % 2 == 0 else 6, 0, 0)}))
    flap["ear_l"].append((t, {"rot": (0, 0, 10 if i % 2 else -6)}))
    flap["ear_r"].append((t, {"rot": (0, 0, -10 if i % 2 else 6)}))
flap["body"] = [(0, {"rot": FLY}), (0.6, {"rot": (86, 0, 180)})]
life.cycle("move", 1.2, flap)

hu_l, hu_r = wings(115, 6)
hd_l, hd_r = wings(65, -6)
react = {
    "torso": [(0, REST), (0.06, {"rot": (0, 0, 4)}), (0.12, {"rot": (0, 0, -4)}), (0.18, {"rot": (0, 0, 3)}),
              (0.24, {"rot": (0, 0, -3)}), (0.3, REST), (0.5, {"loc": (0, -0.03, 0)}),
              (0.8, {"loc": (0, -0.012, 0), "rot": (-4, 0, 0)}), (1.1, {"loc": (0, 0.01, 0), "rot": (4, 0, 0)}),
              (1.4, {"loc": (0, -0.012, 0), "rot": (-4, 0, 0)}), (1.7, {"loc": (0, 0.01, 0), "rot": (4, 0, 0)}),
              (2.0, {"loc": (0, -0.012, 0), "rot": (-4, 0, 0)})],
    "body": [(0, REST), (0.12, {"scale": (1.07, 1.07, 1.07)}), (0.3, REST), (0.5, {"rot": (45, 0, 90)}),
             (0.8, {"rot": FLY}), (2.0, {"rot": FLY})],
    "wing_l": [(0, REST), (0.3, {"rot": (0, 0, -6)}), (0.5, wings(95, 0)[0]), (0.8, hu_l), (1.1, hd_l), (1.4, hu_l),
               (1.7, hd_l), (2.0, hu_l)],
    "wing_r": [(0, REST), (0.3, {"rot": (0, 0, 6)}), (0.5, wings(95, 0)[1]), (0.8, hu_r), (1.1, hd_r), (1.4, hu_r),
               (1.7, hd_r), (2.0, hu_r)],
    "ear_l": [(0, REST), (0.12, {"rot": (0, 0, 16)}), (0.5, {"rot": (0, 0, -10)}), (0.8, {"rot": (0, 0, 8)}),
              (1.4, {"rot": (0, 0, -6)}), (2.0, {"rot": (0, 0, 8)})],
    "ear_r": [(0, REST), (0.12, {"rot": (0, 0, -16)}), (0.5, {"rot": (0, 0, 10)}), (0.8, {"rot": (0, 0, -8)}),
              (1.4, {"rot": (0, 0, 6)}), (2.0, {"rot": (0, 0, -8)})],
}
life.oneshot("react", 2.0, react, loop_from=0.8)

want_stills = args()["stills"]
if want_stills:
    i = sys.argv.index("--stills")
    del sys.argv[i:i + 2]
life.finish()
if want_stills:
    life.root.location.z += life.row["height_m"]
    life.stills(want_stills)
