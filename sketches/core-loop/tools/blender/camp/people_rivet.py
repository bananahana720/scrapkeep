"""Camp people piece 2: seat_rivet.glb — Rivet's corner (mole: sound, cage door bench, bearings).

Contains:
  - Salvaged bent iron cage door laid flat on two dark timber chocks as a low bench.
  - Brass acoustic listening rod (flared ear cup + tapered rod + iron probe tip) leaning across it.
  - Five steel ball bearings lined up in exact order of size on a shallow iron tray ledge.
Target: 300 to 2,000 triangles.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


def build_seat_rivet():
    pk.reset_scene()
    p = pk.CampPart("seat_rivet")

    bench_w, bench_d = 1.66, 0.68
    top_z = 0.56

    # Two thick timber sleeper chocks supporting the laid-flat cage door (lifted worn edges for dusk legibility).
    for sx in (-0.62, 0.62):
        p.box("camp_timber", (0.24, 0.72, top_z + 0.02), loc=(sx, 0.0, (top_z - 0.06) * 0.5),
              rot=(0.0, 0.0, 0.04 if sx < 0 else -0.03), rgb=(0.58, 0.0, 0.04), bevel=0.014)

    # Welded steel cage door frame laid horizontally across the chocks!
    frame_z = top_z + 0.028
    # Outer angle frame rails (front & top edges worn bright so silhouette reads at 3-8 m!)
    for sy in (-1.0, 1.0):
        p.box("camp_iron", (bench_w, 0.065, 0.058), loc=(0.0, sy * (bench_d * 0.5 - 0.03), frame_z), rgb=(0.24, 0.0, 0.24))
    p.box("camp_worn", (bench_w + 0.01, 0.024, 0.020), loc=(0.0, -(bench_d * 0.5 - 0.008), frame_z + 0.022), rgb=(0.06, 0.0, 0.04))
    for sx in (-1.0, 1.0):
        p.box("camp_iron", (0.065, bench_d, 0.058), loc=(sx * (bench_w * 0.5 - 0.03), 0.0, frame_z), rgb=(0.14, 0.0, 0.52))
    # Two rusty hinge ears still attached to the left short edge & broken latch bar on the right!
    for hy in (-0.18, 0.18):
        p.cyl("camp_iron", 0.032, 0.032, 0.10, segs=6, loc=(-bench_w * 0.5 - 0.03, hy, frame_z), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.08, 0.0, 0.66))
    p.box("camp_iron", (0.14, 0.08, 0.026), loc=(bench_w * 0.5 + 0.04, 0.04, frame_z + 0.015), rot=(0.0, -0.18, 0.0), rgb=(0.08, 0.0, 0.58))

    # Seven barred steel cage rods running across the door opening (one slightly bent from breaking out!).
    for i in range(7):
        ry = -0.22 + i * (0.44 / 6.0)
        bend = 0.032 if i == 3 else (0.012 if i == 2 else 0.0)
        if bend > 0.0:
            p.rod("camp_iron", (-bench_w * 0.48, ry, frame_z), (0.05, ry + bend * 0.5, frame_z + bend), 0.015, segs=5, rgb=(0.06, 0.0, 0.56))
            p.rod("camp_iron", (0.05, ry + bend * 0.5, frame_z + bend), (bench_w * 0.48, ry, frame_z), 0.015, segs=5, rgb=(0.06, 0.0, 0.56))
        else:
            p.rod("camp_iron", (-bench_w * 0.48, ry, frame_z), (bench_w * 0.48, ry, frame_z), 0.015, segs=5, rgb=(0.08, 0.0, 0.58))

    # Lighter worn plank pad laid across the left two-thirds for sitting.
    p.box("camp_new_plank", (0.96, 0.56, 0.046), loc=(-0.26, 0.0, frame_z + 0.046), rot=(0.0, 0.0, -0.025), rgb=(0.22, 0.0, 0.0), bevel=0.008)

    # Shallow grooved steel bearing tray mounted on the right third of the cage bench!
    tx, ty = 0.50, -0.04
    tz = frame_z + 0.038
    p.box("camp_iron", (0.50, 0.24, 0.026), loc=(tx, ty, tz), rgb=(0.04, 0.0, 0.42))
    for sy in (-1.0, 1.0):
        p.box("camp_iron", (0.50, 0.022, 0.052), loc=(tx, ty + sy * 0.11, tz + 0.018), rgb=(0.04, 0.0, 0.44))

    # Five steel ball bearings lined up in EXACT order of size (smallest -> largest)!
    cur_x = tx - 0.18
    for r in (0.024, 0.032, 0.042, 0.054, 0.068):
        p.ico("camp_worn", r, subdiv=1, loc=(cur_x, ty, tz + 0.013 + r), rgb=(0.0, 0.0, 0.05))
        cur_x += r * 1.15 + 0.044

    # Brass acoustic listening rod (mechanic's stethoscope!) resting cleanly diagonally across the cage bench.
    rod_a = (-0.64, -0.26, frame_z + 0.095)
    rod_b = (0.42, 0.24, frame_z + 0.095)
    p.rod("camp_brass", rod_a, rod_b, 0.016, r2=0.010, segs=6, rgb=(0.0, 0.0, 0.04))
    # Flared brass acoustic ear-bell at rod_a
    p.rod("camp_brass", (-0.64, -0.26, frame_z + 0.095), (-0.76, -0.32, frame_z + 0.095), 0.018, r2=0.058, segs=8, rgb=(0.0, 0.0, 0.02))
    # Hardened steel probe tip at rod_b
    p.rod("camp_worn", rod_b, (0.54, 0.30, frame_z + 0.095), 0.010, r2=0.003, segs=5, rgb=(0.0, 0.0, 0.04))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_rivet-colonly", (bench_w, bench_d, top_z + 0.10), loc=(0.0, 0.0, (top_z + 0.10) * 0.5), parent=root)
    return root


def main():
    out_dir = pk.out_dir_from_argv(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    root = build_seat_rivet()
    path = os.path.join(out_dir, "seat_rivet.glb")
    vis_tris, _ = pk.export_camp_glb(root, path)
    pk.check_glb_color_attrs(path)
    pk.assert_tri_band(path, vis_tris, 300, 2000)


if __name__ == "__main__":
    main()
