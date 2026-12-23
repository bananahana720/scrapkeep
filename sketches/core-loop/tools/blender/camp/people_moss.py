"""Camp people piece 1: moss_place.glb — Moss's stove & prep bench (left a second ago).

Contains:
  - Cast-iron wood stove with stovepipe stub, firebox glow crack, and separate hinged node `Door`
    (left hinge pivot, slightly ajar as if still swinging).
  - Salvaged timber prep bench right beside the stove, with two clear spots marked by the empties `tin_a`
    and `tin_b`. What else lies on it is stove_things.glb (stove_things.py), in the same metres.
Target: 300 to 4,000 triangles.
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
            part.beam("camp_iron", bot_pt, top_pt, 0.068, 0.068, rgb=(0.45, 0.0, 0.52), bevel=0.014)

    # Firebox shell (left/right/back/bottom/top walls leaving an open front mouth for the swinging Door!).
    wall_t = 0.055
    # Bottom hearth plate with slight front ash lip
    part.box("camp_iron", (w + 0.06, d + 0.14, 0.065), loc=(sx, sy - 0.04, z_bot + 0.03), rgb=(0.24, 0.0, 0.68), bevel=0.014)
    # Back, left, right walls
    part.box("camp_iron", (w - wall_t * 2.0, wall_t, h), loc=(sx, sy + d * 0.5 - wall_t * 0.5, z_bot + h * 0.5), rgb=(0.12, 0.0, 0.72), bevel=0.014)
    for side in (-1.0, 1.0):
        part.box("camp_iron", (wall_t, d, h), loc=(sx + side * (w * 0.5 - wall_t * 0.5), sy, z_bot + h * 0.5), rgb=(0.14, 0.0, 0.66), bevel=0.014)
    # Front lintel above door opening
    part.box("camp_iron", (w - wall_t * 2.0, wall_t, 0.14), loc=(sx, sy - d * 0.5 + wall_t * 0.5, z_top - 0.07), rgb=(0.12, 0.0, 0.70), bevel=0.014)
    # Warm ember bed glowing low on the hearth behind full-height iron grate bars!
    part.box("camp_iron", (w - 0.18, d - 0.24, 0.03), loc=(sx, sy + 0.08, z_bot + 0.075), rgb=(0.05, 0.0, 0.70))
    # Coals, some gone dark, under two burning logs.
    for k in range(26):
        cx = sx - 0.25 + 0.50 * ((k * 0.618) % 1.0)
        cy = sy - 0.10 + 0.34 * ((k * 0.382 + 0.2) % 1.0)
        part.ico("camp_iron" if k % 3 == 1 else "camp_ember", 0.036 + 0.010 * (k % 4), subdiv=1, loc=(cx, cy, z_bot + 0.105 + 0.014 * (k % 3)),
                 scale=(1.2, 1.0, 0.8), rot=(k * 0.7, k * 1.1, k * 0.4), rgb=(0.10, 0.0, 0.85))
    part.rod("camp_timber", (sx - 0.27, sy + 0.02, z_bot + 0.17), (sx + 0.24, sy + 0.12, z_bot + 0.19), 0.048, segs=9, rgb=(0.0, 0.0, 0.95))
    part.rod("camp_timber", (sx - 0.20, sy + 0.18, z_bot + 0.18), (sx + 0.27, sy + 0.00, z_bot + 0.26), 0.040, segs=9, rgb=(0.0, 0.0, 0.95))
    for i in range(4):
        gx = sx - 0.21 + i * 0.14
        part.rod("camp_iron", (gx, sy - d * 0.5 + 0.05, z_bot + 0.05), (gx, sy - d * 0.5 + 0.05, z_bot + 0.44), 0.015, segs=10, rgb=(0.08, 0.0, 0.80))
    part.rod("camp_iron", (sx - 0.26, sy - d * 0.5 + 0.05, z_bot + 0.24), (sx + 0.26, sy - d * 0.5 + 0.05, z_bot + 0.24), 0.013, segs=10, rgb=(0.08, 0.0, 0.80))

    # Heavy overhanging cast-iron cooktop with worn steel rim highlight & two burner lids.
    part.box("camp_iron", (w + 0.10, d + 0.10, 0.06), loc=(sx, sy, z_top + 0.03), rgb=(0.24, 0.0, 0.28), bevel=0.014)
    part.box("camp_worn", (w + 0.11, 0.022, 0.024), loc=(sx, sy - d * 0.5 - 0.045, z_top + 0.050), rgb=(0.06, 0.0, 0.04), bevel=0.006)
    for bx in (-0.18, 0.18):
        part.cyl("camp_iron", 0.125, 0.125, 0.025, segs=22, loc=(sx + bx, sy - 0.09, z_top + 0.068), rgb=(0.08, 0.0, 0.84))

        for ring_r in (0.118, 0.066):
            part.ring("camp_iron", ring_r - 0.010, ring_r, 0.012, segs=22, loc=(sx + bx, sy - 0.09, z_top + 0.084), rgb=(0.20, 0.0, 0.40))
    # Rising stovepipe collar + elbow section at back-right.
    part.cyl("camp_iron", 0.105, 0.105, 0.82, segs=22, loc=(sx + 0.18, sy + 0.18, z_top + 0.44), rgb=(0.08, 0.0, 0.80))
    part.cyl("camp_iron", 0.13, 0.13, 0.06, segs=22, loc=(sx + 0.18, sy + 0.18, z_top + 0.07), rgb=(0.10, 0.0, 0.76))

    # A joint in the pipe, and the damper's key.
    part.cyl("camp_iron", 0.114, 0.114, 0.035, segs=22, loc=(sx + 0.18, sy + 0.18, z_top + 0.52), rgb=(0.16, 0.0, 0.55))
    part.rod("camp_worn", (sx + 0.18, sy + 0.02, z_top + 0.34), (sx + 0.18, sy + 0.08, z_top + 0.34), 0.010, segs=8, rgb=(0.04, 0.0, 0.10))
    part.rod("camp_worn", (sx + 0.145, sy + 0.02, z_top + 0.34), (sx + 0.215, sy + 0.02, z_top + 0.34), 0.009, segs=8, rgb=(0.04, 0.0, 0.10))

    # Return hinge pivot point for the separate `Door` node (front-left edge of opening).
    return (sx - w * 0.5 + wall_t, sy - d * 0.5 + 0.01, z_bot + 0.07 + (h - 0.20) * 0.5), w - wall_t * 2.0, h - 0.20


def _build_stove_door(hinge_pt, door_w, door_h):
    """Separate node `Door` hinged at left edge, rotated slightly open as if still swinging."""
    d = pk.CampPart("Door")
    hx, hy, hz = hinge_pt
    cx = hx + door_w * 0.5
    d.box("camp_iron", (door_w, 0.042, door_h), loc=(cx, hy, hz), rgb=(0.12, 0.0, 0.68), bevel=0.007)
    # Raised outer cast panel border
    d.box("camp_iron", (door_w * 0.78, 0.022, door_h * 0.70), loc=(cx, hy - 0.024, hz), rgb=(0.10, 0.0, 0.72), bevel=0.007)
    # Small draft damper wheel knob
    d.cyl("camp_iron", 0.065, 0.065, 0.024, segs=18, loc=(cx - 0.05, hy - 0.036, hz - 0.06), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.06, 0.0, 0.55))
    # Wire coil handle on the right edge (rubbed brighter)
    d.rod("camp_worn", (hx + door_w - 0.05, hy - 0.02, hz), (hx + door_w - 0.05, hy - 0.095, hz), 0.014, segs=10, rgb=(0.02, 0.0, 0.12))
    d.rod("camp_worn", (hx + door_w - 0.05, hy - 0.095, hz - 0.06), (hx + door_w - 0.05, hy - 0.095, hz + 0.06), 0.018, segs=10, rgb=(0.02, 0.0, 0.10))
    # Two hinge knuckles at left edge
    for kz in (hz - door_h * 0.30, hz + door_h * 0.30):
        d.cyl("camp_iron", 0.026, 0.026, 0.085, segs=12, loc=(hx, hy - 0.015, kz), rgb=(0.08, 0.0, 0.60))
    return d


def _add_prep_bench(part, bx, by):
    """Weathered plank prep bench beside the stove."""
    bw, bd, bh = 1.48, 0.74, 0.90
    top_z = bh

    # Four sturdy square timber legs + lower stretcher rail (lifted dust/worn tops for dusk legibility)
    for lx in (-1.0, 1.0):
        for ly in (-1.0, 1.0):
            part.box("camp_timber", (0.095, 0.095, bh - 0.01),
                     loc=(bx + lx * (bw * 0.43), by + ly * (bd * 0.39), (bh - 0.09) * 0.5),
                     rgb=(0.56, 0.0, 0.04), bevel=0.010)
        part.box("camp_timber", (0.075, bd * 0.74, 0.075), loc=(bx + lx * (bw * 0.43), by, 0.28), rgb=(0.56, 0.0, 0.04), bevel=0.010)
    part.box("camp_timber", (bw * 0.84, 0.075, 0.075), loc=(bx, by + 0.08, 0.28), rgb=(0.56, 0.0, 0.04), bevel=0.010)

    # Three-plank tabletop (brighter worn new-plank tops + rubbed steel front edge catching dusk sky!)
    for i, oy in enumerate((-0.24, 0.0, 0.24)):
        part.box("camp_new_plank", (bw, 0.225, 0.055), loc=(bx, by + oy, top_z - 0.028), rgb=(0.24, 0.0, 0.0 + i * 0.02), bevel=0.010)
    part.box("camp_worn", (bw + 0.01, 0.020, 0.024), loc=(bx, by - 0.356, top_z - 0.014), rgb=(0.06, 0.0, 0.04), bevel=0.006)

    # Where the two tins stand.
    return (bx + 0.08, by + 0.08, top_z + 0.01), (bx + 0.30, by + 0.06, top_z + 0.01)


def _round(obj):
    """Round things look round, edges stay edges."""
    obj.data.polygons.foreach_set("use_smooth", [True] * len(obj.data.polygons))
    obj.data.set_sharp_from_angle(angle=math.radians(38))
    return obj


def build_moss_place():
    pk.reset_scene()
    p = pk.CampPart("moss_place")
    hinge_pt, door_w, door_h = _add_stove(p, -0.78, 0.04)
    tin_a, tin_b = _add_prep_bench(p, 0.44, 0.02)
    root = _round(p.to_object(origin=(0.0, 0.0, 0.0)))

    # Hinged swinging stove door node (`Door`, slightly open!).
    door = _build_stove_door(hinge_pt, door_w, door_h)
    door_obj = _round(door.to_object(origin=hinge_pt, parent=root))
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
    pk.assert_tri_band(path, vis_tris, 300, 4000)


if __name__ == "__main__":
    main()
