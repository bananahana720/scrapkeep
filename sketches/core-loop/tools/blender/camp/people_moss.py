"""Camp people piece 1: moss_place.glb — Moss's stove & prep bench (left a second ago).

Contains:
  - Cast-iron wood stove with stovepipe stub, firebox glow crack, and separate hinged node `Door`
    (left hinge pivot, slightly ajar as if still swinging).
  - Salvaged timber prep bench right beside the stove holding:
    - Wrapping paper sheet + ball of packing string with trailing tail
    - Two clear spots marked by empties `tin_a`, `tin_b` (for the two lunch tins from t3/story-things)
    - Round crusty loaf of bread with a steel kitchen knife stuck into it
    - Stubby sharpened wooden pencil resting on the paper
    - Wire-rimmed spectacles left half-open beside the loaf
    - Half-peeled red apple with a curling peel ribbon falling right next to it
Target: 300 to 2,000 triangles.
"""

import math
import os
import sys

from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


def _add_stove(part, sx, sy):
    """Squat cast-iron wood stove with 4 bowed legs, firebox cavity, cook top, and stovepipe stub."""
    w, d, h = 0.78, 0.64, 0.62
    leg_h = 0.30
    z_bot = leg_h
    z_top = z_bot + h

    # 4 splayed cast legs buried slightly to -0.04 for uneven ground.
    for lx in (-1.0, 1.0):
        for ly in (-1.0, 1.0):
            top_pt = (sx + lx * (w * 0.42), sy + ly * (d * 0.40), z_bot + 0.02)
            bot_pt = (sx + lx * (w * 0.50), sy + ly * (d * 0.48), -0.04)
            part.beam("camp_iron", bot_pt, top_pt, 0.068, 0.068, rgb=(0.45, 0.0, 0.52))

    # Firebox shell (left/right/back/bottom/top walls leaving an open front mouth for the swinging Door!).
    wall_t = 0.055
    # Bottom hearth plate with slight front ash lip
    part.box("camp_iron", (w + 0.06, d + 0.14, 0.065), loc=(sx, sy - 0.04, z_bot + 0.03), rgb=(0.24, 0.0, 0.68))
    # Back, left, right walls
    part.box("camp_iron", (w, wall_t, h), loc=(sx, sy + d * 0.5 - wall_t * 0.5, z_bot + h * 0.5), rgb=(0.12, 0.0, 0.72))
    for side in (-1.0, 1.0):
        part.box("camp_iron", (wall_t, d, h), loc=(sx + side * (w * 0.5 - wall_t * 0.5), sy, z_bot + h * 0.5), rgb=(0.14, 0.0, 0.66))
    # Front lintel above door opening
    part.box("camp_iron", (w, wall_t, 0.14), loc=(sx, sy - d * 0.5 + wall_t * 0.5, z_top - 0.07), rgb=(0.12, 0.0, 0.70))
    # Warm ember bed glowing low on the hearth behind full-height iron grate bars!
    part.box("camp_ember", (w - 0.18, d - 0.24, 0.09), loc=(sx, sy + 0.08, z_bot + 0.10), rgb=(0.0, 0.0, 0.0))
    for i in range(4):
        gx = sx - 0.21 + i * 0.14
        part.rod("camp_iron", (gx, sy - d * 0.5 + 0.05, z_bot + 0.05), (gx, sy - d * 0.5 + 0.05, z_bot + 0.44), 0.015, segs=5, rgb=(0.08, 0.0, 0.80))
    part.rod("camp_iron", (sx - 0.26, sy - d * 0.5 + 0.05, z_bot + 0.24), (sx + 0.26, sy - d * 0.5 + 0.05, z_bot + 0.24), 0.013, segs=5, rgb=(0.08, 0.0, 0.80))

    # Heavy overhanging cast-iron cooktop with worn steel rim highlight & two burner lids.
    part.box("camp_iron", (w + 0.10, d + 0.10, 0.06), loc=(sx, sy, z_top + 0.03), rgb=(0.24, 0.0, 0.28))
    part.box("camp_worn", (w + 0.11, 0.022, 0.024), loc=(sx, sy - d * 0.5 - 0.045, z_top + 0.050), rgb=(0.06, 0.0, 0.04))
    for bx in (-0.18, 0.18):
        part.cyl("camp_iron", 0.15, 0.15, 0.025, segs=10, loc=(sx + bx, sy - 0.04, z_top + 0.068), rgb=(0.08, 0.0, 0.84))

    # Rising stovepipe collar + elbow section at back-right.
    part.cyl("camp_iron", 0.105, 0.105, 0.82, segs=10, loc=(sx + 0.18, sy + 0.18, z_top + 0.44), rgb=(0.08, 0.0, 0.80))
    part.cyl("camp_iron", 0.13, 0.13, 0.06, segs=10, loc=(sx + 0.18, sy + 0.18, z_top + 0.07), rgb=(0.10, 0.0, 0.76))

    # Return hinge pivot point for the separate `Door` node (front-left edge of opening).
    return (sx - w * 0.5 + wall_t, sy - d * 0.5 + 0.01, z_bot + 0.07 + (h - 0.20) * 0.5), w - wall_t * 2.0, h - 0.20


def _build_stove_door(hinge_pt, door_w, door_h):
    """Separate node `Door` hinged at left edge, rotated slightly open as if still swinging."""
    d = pk.CampPart("Door")
    hx, hy, hz = hinge_pt
    cx = hx + door_w * 0.5
    d.box("camp_iron", (door_w, 0.042, door_h), loc=(cx, hy, hz), rgb=(0.12, 0.0, 0.68))
    # Raised outer cast panel border
    d.box("camp_iron", (door_w * 0.78, 0.022, door_h * 0.70), loc=(cx, hy - 0.024, hz), rgb=(0.10, 0.0, 0.72))
    # Small draft damper wheel knob
    d.cyl("camp_iron", 0.065, 0.065, 0.024, segs=8, loc=(cx - 0.05, hy - 0.036, hz - 0.06), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.06, 0.0, 0.55))
    # Wire coil handle on the right edge (rubbed brighter)
    d.rod("camp_worn", (hx + door_w - 0.05, hy - 0.02, hz), (hx + door_w - 0.05, hy - 0.095, hz), 0.014, segs=5, rgb=(0.02, 0.0, 0.12))
    d.rod("camp_worn", (hx + door_w - 0.05, hy - 0.095, hz - 0.06), (hx + door_w - 0.05, hy - 0.095, hz + 0.06), 0.018, segs=5, rgb=(0.02, 0.0, 0.10))
    # Two hinge knuckles at left edge
    for kz in (hz - door_h * 0.30, hz + door_h * 0.30):
        d.cyl("camp_iron", 0.026, 0.026, 0.085, segs=6, loc=(hx, hy - 0.015, kz), rgb=(0.08, 0.0, 0.60))
    return d


def _add_prep_bench_and_props(part, bx, by):
    """Weathered plank prep bench beside the stove with every single 'left a second ago' clue."""
    bw, bd, bh = 1.48, 0.74, 0.90
    top_z = bh

    # Four sturdy square timber legs + lower stretcher rail (lifted dust/worn tops for dusk legibility)
    for lx in (-1.0, 1.0):
        for ly in (-1.0, 1.0):
            part.box("camp_timber", (0.095, 0.095, bh + 0.03),
                     loc=(bx + lx * (bw * 0.43), by + ly * (bd * 0.39), (bh - 0.03) * 0.5),
                     rgb=(0.56, 0.0, 0.04))
        part.box("camp_timber", (0.075, bd * 0.74, 0.075), loc=(bx + lx * (bw * 0.43), by, 0.28), rgb=(0.56, 0.0, 0.04))
    part.box("camp_timber", (bw * 0.84, 0.075, 0.075), loc=(bx, by + 0.08, 0.28), rgb=(0.56, 0.0, 0.04))

    # Three-plank tabletop (brighter worn new-plank tops + rubbed steel front edge catching dusk sky!)
    for i, oy in enumerate((-0.24, 0.0, 0.24)):
        part.box("camp_new_plank", (bw, 0.225, 0.055), loc=(bx, by + oy, top_z - 0.028), rgb=(0.24, 0.0, 0.0 + i * 0.02))
    part.box("camp_worn", (bw + 0.01, 0.020, 0.024), loc=(bx, by - 0.356, top_z - 0.014), rgb=(0.06, 0.0, 0.04))

    # 1. Wrapping paper sheet laid across the right half (under tin spots + loaf + apple)
    part.box("prop_paper", (0.76, 0.54, 0.008), loc=(bx + 0.18, by - 0.02, top_z + 0.004), rot=(0.0, 0.0, 0.06), rgb=(0.0, 0.0, 0.0))

    # 2. Ball of packing string + loose tail running toward the two tin spots!
    sp_x, sp_y = bx + 0.56, by + 0.16
    part.ico("prop_string", 0.068, subdiv=1, loc=(sp_x, sp_y, top_z + 0.062), scale=(1.0, 1.0, 0.90), rgb=(0.0, 0.0, 0.0))
    part.rod("prop_string", (sp_x - 0.04, sp_y - 0.04, top_z + 0.015), (bx + 0.24, by - 0.14, top_z + 0.012), 0.008, segs=4, rgb=(0.0, 0.0, 0.0))
    part.rod("prop_string", (bx + 0.24, by - 0.14, top_z + 0.012), (bx + 0.04, by - 0.22, top_z + 0.012), 0.008, segs=4, rgb=(0.0, 0.0, 0.0))

    # 3. Round crusty loaf of bread with a steel kitchen knife stuck cleanly into it!
    lx, ly = bx - 0.34, by + 0.08
    part.ico("prop_bread", 0.148, subdiv=2, loc=(lx, ly, top_z + 0.062), scale=(1.28, 0.96, 0.56), rot=(0.0, 0.0, -0.22), rgb=(0.0, 0.0, 0.0))
    # Kitchen knife blade angled down into the loaf + wooden handle rising above
    part.box("camp_worn", (0.010, 0.036, 0.21), loc=(lx + 0.02, ly - 0.01, top_z + 0.14), rot=(0.18, -0.44, 0.18), rgb=(0.0, 0.0, 0.04))
    part.box("camp_timber", (0.026, 0.032, 0.12), loc=(lx + 0.085, ly - 0.035, top_z + 0.26), rot=(0.18, -0.44, 0.18), rgb=(0.0, 0.0, 0.06))

    # 4. Stubby sharpened wooden pencil lying beside the paper.
    part.rod("prop_pencil", (bx - 0.06, by - 0.26, top_z + 0.012), (bx + 0.12, by - 0.20, top_z + 0.012), 0.009, segs=6, rgb=(0.0, 0.0, 0.0))
    part.rod("camp_iron", (bx + 0.12, by - 0.20, top_z + 0.012), (bx + 0.15, by - 0.19, top_z + 0.012), 0.009, r2=0.002, segs=5, rgb=(0.0, 0.0, 0.0))

    # 5. Round wire-rimmed spectacles left half-open beside the loaf!
    gx, gy = bx - 0.48, by - 0.20
    gz = top_z + 0.018
    for off in (-0.048, 0.048):
        part.ring("camp_brass", 0.030, 0.038, 0.010, segs=8, loc=(gx + off, gy, gz), rot=(0.0, 0.0, 0.0), rgb=(0.0, 0.0, 0.0))
        part.cyl("prop_lens_dark", 0.028, 0.028, 0.005, segs=8, loc=(gx + off, gy, gz), rgb=(0.0, 0.0, 0.0))
    # Bridge & two folded-back arms
    part.rod("camp_brass", (gx - 0.016, gy - 0.004, gz), (gx + 0.016, gy - 0.004, gz), 0.005, segs=4, rgb=(0.0, 0.0, 0.0))
    part.rod("camp_brass", (gx - 0.084, gy, gz), (gx - 0.068, gy + 0.125, gz + 0.018), 0.005, segs=4, rgb=(0.0, 0.0, 0.0))
    part.rod("camp_brass", (gx + 0.084, gy, gz), (gx + 0.060, gy + 0.120, gz + 0.006), 0.005, segs=4, rgb=(0.0, 0.0, 0.0))

    # 6. Half-peeled red apple with pale exposed flesh + curling peel ribbon!
    ax, ay = bx + 0.44, by - 0.16
    part.ico("prop_apple_red", 0.064, subdiv=2, loc=(ax, ay, top_z + 0.058), scale=(1.0, 1.0, 0.90), rgb=(0.0, 0.0, 0.0))
    # Pale peeled top-front cap showing freshly cut flesh
    part.ico("prop_apple_flesh", 0.055, subdiv=1, loc=(ax - 0.010, ay - 0.012, top_z + 0.066), scale=(0.86, 0.86, 0.64), rgb=(0.0, 0.0, 0.0))
    # Stem
    part.rod("camp_timber", (ax, ay, top_z + 0.105), (ax + 0.012, ay + 0.008, top_z + 0.145), 0.006, segs=4, rgb=(0.0, 0.0, 0.0))
    # Curling red peel ribbon resting beside the apple
    peel_pts = [
        (ax - 0.04, ay - 0.04, top_z + 0.025),
        (ax - 0.09, ay - 0.07, top_z + 0.014),
        (ax - 0.14, ay - 0.03, top_z + 0.016),
        (ax - 0.17, ay - 0.08, top_z + 0.010),
    ]
    for i in range(len(peel_pts) - 1):
        part.rod("prop_apple_red", peel_pts[i], peel_pts[i + 1], 0.009, segs=4, rgb=(0.0, 0.0, 0.0))

    # Return tin placement empties on the wrapping paper.
    return (bx + 0.08, by + 0.08, top_z + 0.01), (bx + 0.30, by + 0.06, top_z + 0.01)


def build_moss_place():
    pk.reset_scene()
    p = pk.CampPart("moss_place")
    hinge_pt, door_w, door_h = _add_stove(p, -0.78, 0.04)
    tin_a, tin_b = _add_prep_bench_and_props(p, 0.44, 0.02)
    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # Hinged swinging stove door node (`Door`, slightly open!).
    door = _build_stove_door(hinge_pt, door_w, door_h)
    door_obj = door.to_object(origin=hinge_pt, parent=root)
    door_obj.rotation_euler = (0.0, 0.0, -0.62)

    # Empties for the two lunch tins from t3/story-things + stove smoke.
    pk.add_empty("tin_a", loc=tin_a, rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("tin_b", loc=tin_b, rot=(0.0, 0.0, 0.25), parent=root)
    pk.add_empty("smoke", loc=(-0.60, 0.22, 1.82), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    pk.add_colonly_box("moss_place-colonly", (2.40, 0.88, 1.15), loc=(0.02, 0.02, 0.52), parent=root)
    return root


def main():
    out_dir = pk.out_dir_from_argv(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    root = build_moss_place()
    path = os.path.join(out_dir, "moss_place.glb")
    vis_tris, _ = pk.export_camp_glb(root, path)
    pk.check_glb_color_attrs(path)
    pk.assert_tri_band(path, vis_tris, 300, 2000)


if __name__ == "__main__":
    main()
