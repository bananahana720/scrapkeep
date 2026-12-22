"""Camp people seats 5-9: Sable, Kest, Tally, Cannon, and Patch.

Every GLB is 300 to 2,000 triangles, grounded to z=0, Y-up glTF (front -Y Blender -> +Z glTF).
"""

import math
import os
import sys

from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


# --- Sable (fox): drop-off edge to jump from, scuffed landing spot, rag ---

def build_seat_sable():
    pk.reset_scene()
    p = pk.CampPart("seat_sable")

    # Raised bolted timber jump-off ledge (left-back, 0.88 m high) with worn steel lip + bevels & rivets!
    px, py, ph = -0.32, 0.24, 0.88
    p.box("camp_timber", (0.86, 0.62, ph), loc=(px, py, ph * 0.5), rgb=(0.30, 0.0, 0.16), bevel=0.025)
    # Two thicker corner framing posts rising slightly flush + corner bolts
    for sx in (-0.38, 0.38):
        p.box("camp_iron", (0.08, 0.66, 0.08), loc=(px + sx, py, ph - 0.04), rgb=(0.12, 0.0, 0.42), bevel=0.008)
        for ry in (-0.22, 0.0, 0.22):
            p.rivet("camp_iron", (px + sx + math.copysign(0.042, sx), py + ry, ph - 0.04), (math.copysign(1.0, sx), 0.0, 0.0), r=0.014, h=0.010, segs=5, rgb=(0.06, 0.0, 0.60))
    # Worn steel jump-off overhang lip facing front (-Y) — rubbed bright from boots/paws!
    p.box("camp_worn", (0.90, 0.18, 0.048), loc=(px, py - 0.30, ph - 0.02), rgb=(0.04, 0.0, 0.08), bevel=0.008)
    for rx in (-0.34, -0.17, 0.0, 0.17, 0.34):
        p.rivet("camp_iron", (px + rx, py - 0.36, ph + 0.006), (0.0, 0.0, 1.0), r=0.012, h=0.008, segs=5, rgb=(0.04, 0.0, 0.42))
    # Short back step cleat so she climbs up fast
    p.box("camp_plank", (0.58, 0.26, 0.052), loc=(px, py + 0.42, 0.44), rgb=(0.24, 0.0, 0.16), bevel=0.008)
    p.box("camp_timber", (0.08, 0.24, 0.44), loc=(px - 0.22, py + 0.42, 0.22), rgb=(0.45, 0.0, 0.20), bevel=0.008)
    p.box("camp_timber", (0.08, 0.24, 0.44), loc=(px + 0.22, py + 0.42, 0.22), rgb=(0.45, 0.0, 0.20), bevel=0.008)

    # Scuffed landing spot pad right in front of the drop-off edge (heavy dust scuffs & scrape ribs!).
    lx, ly = 0.24, -0.32
    p.box("camp_plank", (0.92, 0.68, 0.045), loc=(lx, ly, 0.022), rot=(0.0, 0.0, -0.08), rgb=(0.55, 0.0, 0.22), bevel=0.008)
    # Dark worn skid scuff strips across the plank pad
    for off, yaw in ((-0.14, -0.14), (0.02, -0.04), (0.16, 0.09)):
        p.box("camp_iron", (0.52, 0.042, 0.008), loc=(lx + 0.04, ly + off, 0.046), rot=(0.0, 0.0, yaw), rgb=(0.72, 0.0, 0.42))

    # Crumpled greasy rag draped right off the corner of the jump-off ledge!
    rx, ry = px + 0.34, py - 0.34
    p.box("camp_canvas", (0.22, 0.16, 0.028), loc=(rx, ry + 0.06, ph + 0.015), rot=(0.08, 0.10, 0.28), rgb=(0.0, 0.0, 0.0))
    p.box("camp_canvas", (0.18, 0.032, 0.26), loc=(rx + 0.02, ry - 0.03, ph - 0.11), rot=(0.24, 0.0, 0.18), rgb=(0.0, 0.0, 0.0))
    p.box("camp_canvas", (0.12, 0.028, 0.16), loc=(rx + 0.06, ry - 0.08, ph - 0.28), rot=(0.12, -0.14, 0.32), rgb=(0.0, 0.0, 0.0))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_sable-colonly", (0.88, 0.72, ph), loc=(px, py, ph * 0.5), parent=root)
    return root


# --- Kest (kestrel): perch with chalk marks, plumb line, stopwatch ---

def build_seat_kest():
    pk.reset_scene()
    p = pk.CampPart("seat_kest")

    # Tall slender riveted iron & timber perch (base buried to -0.04, bar at 1.24 m).
    h = 1.24
    # Weighted concrete/iron base plate
    p.cyl("camp_iron", 0.30, 0.26, 0.08, segs=12, loc=(0.0, 0.0, 0.02), rgb=(0.68, 0.0, 0.48))
    p.box("camp_timber", (0.14, 0.14, h + 0.04), loc=(-0.34, 0.0, h * 0.5), rgb=(0.24, 0.0, 0.18))
    p.box("camp_timber", (0.14, 0.14, h + 0.04), loc=(0.34, 0.0, h * 0.5), rgb=(0.24, 0.0, 0.18))
    # Cross brace + sturdy horizontal foot plate tying legs
    p.box("camp_iron", (0.76, 0.18, 0.06), loc=(0.0, 0.0, 0.03), rgb=(0.62, 0.0, 0.46))
    p.beam("camp_iron", (-0.34, 0.0, 0.28), (0.34, 0.0, 0.78), 0.042, 0.042, rgb=(0.22, 0.0, 0.48))

    # Rounded timber top perch rail wrapped with brass end caps (worn where talons grip).
    p.rod("camp_plank", (-0.52, 0.0, h), (0.52, 0.0, h), 0.056, segs=10, rgb=(0.06, 0.0, 0.12))
    for sx in (-0.52, 0.52):
        p.cyl("camp_brass", 0.060, 0.058, 0.045, segs=10, loc=(sx, 0.0, h), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.0, 0.0, 0.05))

    # Distinct white CHALK tally marks on the perch rail & right post!
    for i, cx in enumerate((-0.24, -0.18, -0.12, -0.06, 0.06, 0.12)):
        tilt = 0.42 if i == 3 else 0.05
        p.box("prop_chalk", (0.014, 0.022, 0.078), loc=(cx, -0.050, h + 0.005), rot=(0.0, tilt, 0.0), rgb=(0.0, 0.0, 0.0))
    # Chalk stick stub sitting on cross ledge
    p.rod("prop_chalk", (0.28, -0.05, 0.80), (0.36, -0.06, 0.81), 0.012, segs=6, rgb=(0.0, 0.0, 0.0))

    # Hanging brass PLUMB LINE suspended cleanly off the front-left of the perch rail!
    pl_x, pl_y = -0.44, -0.07
    p.rod("prop_string", (pl_x, pl_y + 0.04, h), (pl_x, pl_y, 0.42), 0.006, segs=4, rgb=(0.0, 0.0, 0.0))
    # Iconic pointed conical brass plumb bob
    p.cyl("camp_brass", 0.012, 0.046, 0.088, segs=10, loc=(pl_x, pl_y, 0.376), rgb=(0.0, 0.0, 0.02))
    p.cyl("camp_brass", 0.046, 0.018, 0.036, segs=10, loc=(pl_x, pl_y, 0.438), rgb=(0.0, 0.0, 0.02))

    # Pocket STOPWATCH hanging from a small iron nail on the right post!
    sw_x, sw_y, sw_z = 0.34, -0.095, 0.96
    p.rod("camp_iron", (0.34, -0.06, 1.03), (0.34, -0.105, 1.03), 0.009, segs=4, rgb=(0.0, 0.0, 0.40))
    p.ring("camp_brass", 0.022, 0.030, 0.010, segs=8, loc=(sw_x, sw_y, 1.02), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.04))
    p.cyl("camp_brass", 0.068, 0.068, 0.026, segs=12, loc=(sw_x, sw_y, sw_z), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.04))
    p.cyl("prop_paper", 0.054, 0.054, 0.028, segs=12, loc=(sw_x, sw_y - 0.002, sw_z), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.0))
    # Watch hands (no numbers)
    p.box("camp_iron", (0.006, 0.006, 0.042), loc=(sw_x, sw_y - 0.018, sw_z + 0.014), rgb=(0.0, 0.0, 0.25))
    p.box("camp_iron", (0.032, 0.006, 0.006), loc=(sw_x + 0.014, sw_y - 0.018, sw_z), rgb=(0.0, 0.0, 0.25))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_kest-colonly", (0.86, 0.36, h), loc=(0.0, 0.0, h * 0.5), parent=root)
    return root


# --- Tally (pack rat): little switchboard with 12 lamps, ONE dark and polished ---

def build_seat_tally():
    pk.reset_scene()
    p = pk.CampPart("seat_tally")

    # Small wooden dispatch stool (left) + angled upright switchboard console box (right).
    p.box("camp_timber", (0.44, 0.38, 0.48), loc=(-0.48, 0.06, 0.24), rgb=(0.28, 0.0, 0.16))
    p.box("camp_plank", (0.48, 0.42, 0.048), loc=(-0.48, 0.06, 0.49), rgb=(0.10, 0.0, 0.12))

    # Compact tilted steel & timber switchboard box raised cleanly so all 12 lamps clear the base!
    bx, by, bz = 0.26, 0.0, 0.82
    p.box("camp_timber", (0.82, 0.46, 0.42), loc=(bx, by, 0.21), rgb=(0.36, 0.0, 0.18))
    # Tilted riveted switchboard face plate angled slightly upward toward the viewer (-Y)
    p.box("camp_iron", (0.78, 0.18, 0.68), loc=(bx, by + 0.04, bz), rot=(0.20, 0.0, 0.0), rgb=(0.12, 0.0, 0.46))
    p.box("camp_plate", (0.82, 0.22, 0.045), loc=(bx, by + 0.02, bz + 0.34), rot=(0.20, 0.0, 0.0), rgb=(0.18, 0.0, 0.52))

    # Twelve brass-rimmed indicator lamps (4 x 3 grid): ELEVEN glowing warm, ONE dark & polished!
    dark_idx = 9  # bottom-second-from-left memorable spot
    for r in range(3):
        for c in range(4):
            idx = r * 4 + c
            lx = bx - 0.24 + c * 0.16
            lz = bz + 0.18 - r * 0.14
            # Shift Y along the 0.20 rad tilted plate face
            ly = by - 0.055 + (lz - bz) * math.sin(0.20)
            p.ring("camp_brass", 0.028, 0.038, 0.022, segs=10, loc=(lx, ly, lz), rot=(math.pi * 0.5 + 0.20, 0.0, 0.0), rgb=(0.0, 0.0, 0.03))
            if idx == dark_idx:
                # The ONE dark and carefully polished lamp!
                p.ico("prop_lamp_dark", 0.028, subdiv=1, loc=(lx, ly - 0.012, lz), rgb=(1.0, 1.0, 1.0))
            else:
                p.ico("camp_lamp", 0.025, subdiv=1, loc=(lx, ly - 0.010, lz), rgb=(0.0, 0.0, 0.0))

    # Brass jack plugs + hanging coiled wire cord beneath the lamp grid!
    for j in range(4):
        jx = bx - 0.24 + j * 0.16
        p.cyl("camp_brass", 0.014, 0.014, 0.042, segs=6, loc=(jx, by - 0.10, bz - 0.25), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.05))
    # One curved patch cord looped between jack 0 and jack 2
    cord = [
        (bx - 0.24, by - 0.13, bz - 0.25),
        (bx - 0.16, by - 0.18, bz - 0.36),
        (bx + 0.00, by - 0.18, bz - 0.36),
        (bx + 0.08, by - 0.13, bz - 0.25),
    ]
    for i in range(len(cord) - 1):
        p.rod("camp_iron", cord[i], cord[i + 1], 0.009, segs=4, rgb=(0.06, 0.0, 0.42))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_tally-colonly", (1.36, 0.52, 0.98), loc=(-0.05, 0.02, 0.49), parent=root)
    return root


# --- Cannon (old machine): mat with "please" stitched on it, scarf on a hook ---

def _add_stitched_word_please(part, cx, cy, z_top):
    """Simple crisp raised wool stitch strokes spelling 'please' on the woven mat (no font texture)."""
    # Each letter defined as tiny line segments in local (x, y) in [0..1] x [0..1].
    glyphs = {
        "p": [((0, 0), (0, 1)), ((0, 1), (0.6, 1)), ((0.6, 1), (0.6, 0.55)), ((0.6, 0.55), (0, 0.55))],
        "l": [((0.2, 0), (0.2, 1))],
        "e": [((0, 0), (0, 0.72)), ((0, 0.72), (0.55, 0.72)), ((0, 0.36), (0.48, 0.36)), ((0, 0), (0.55, 0))],
        "a": [((0, 0), (0, 0.72)), ((0, 0.72), (0.55, 0.72)), ((0.55, 0.72), (0.55, 0)), ((0, 0.34), (0.55, 0.34))],
        "s": [((0.55, 0.72), (0, 0.72)), ((0, 0.72), (0, 0.38)), ((0, 0.38), (0.55, 0.38)), ((0.55, 0.38), (0.55, 0)), ((0.55, 0), (0, 0))],
    }
    word = "please"
    scale_x, scale_y = 0.095, 0.14
    step_x = 0.118
    x0 = cx - (len(word) - 1) * step_x * 0.5 - 0.025
    for idx, ch in enumerate(word):
        gx = x0 + idx * step_x
        for (ax, ay), (bx, by) in glyphs[ch]:
            p0 = (gx + ax * scale_x, cy - 0.07 + ay * scale_y, z_top + 0.008)
            p1 = (gx + bx * scale_x, cy - 0.07 + by * scale_y, z_top + 0.008)
            part.rod("prop_paper", p0, p1, 0.0065, segs=4, rgb=(0.0, 0.0, 0.0))


def build_seat_cannon():
    pk.reset_scene()
    p = pk.CampPart("seat_cannon")

    # Heavy bolted steel seat block (Cannon is a heavy old machine!)
    p.box("camp_iron", (0.72, 0.62, 0.44), loc=(-0.10, 0.14, 0.22), rgb=(0.24, 0.0, 0.52))
    p.box("camp_plate", (0.78, 0.68, 0.065), loc=(-0.10, 0.14, 0.46), rgb=(0.14, 0.0, 0.46))

    # Woven front doormat laid flat on the ground directly in front of the seat (+Z glTF / -Y Blender)
    mx, my = -0.10, -0.52
    p.box("prop_mat_woven", (0.98, 0.52, 0.026), loc=(mx, my, 0.013), rgb=(0.0, 0.0, 0.0))
    _add_stitched_word_please(p, mx, my, 0.026)

    # Tall iron hook-post standing right beside the seat holding Moss's knitted wool scarf!
    hx, hy = 0.48, 0.22
    p.box("camp_iron", (0.28, 0.28, 0.06), loc=(hx, hy, 0.03), rgb=(0.68, 0.0, 0.52))
    p.cyl("camp_iron", 0.036, 0.032, 1.38, segs=8, loc=(hx, hy, 0.69), rgb=(0.20, 0.0, 0.48))
    # Forged curved hook jutting forward (-Y)
    p.rod("camp_iron", (hx, hy, 1.24), (hx, hy - 0.16, 1.24), 0.016, segs=5, rgb=(0.06, 0.0, 0.42))
    p.rod("camp_iron", (hx, hy - 0.16, 1.24), (hx, hy - 0.18, 1.32), 0.014, segs=5, rgb=(0.06, 0.0, 0.36))

    # Knitted red-rust wool scarf draped naturally in two uneven hanging tails off the hook!
    sx, sy = hx, hy - 0.14
    p.ico("prop_scarf", 0.075, subdiv=1, loc=(sx, sy, 1.24), scale=(1.1, 0.9, 0.65), rgb=(0.0, 0.0, 0.0))
    p.box("prop_scarf", (0.14, 0.038, 0.54), loc=(sx - 0.045, sy - 0.018, 0.96), rot=(0.08, 0.06, 0.12), rgb=(0.0, 0.0, 0.0))
    p.box("prop_scarf", (0.13, 0.036, 0.42), loc=(sx + 0.052, sy + 0.012, 1.02), rot=(-0.05, -0.08, -0.14), rgb=(0.0, 0.0, 0.0))
    # Small fringe tassels at the bottom of the longer tail
    for tx in (-0.09, -0.045, 0.0):
        p.rod("prop_scarf", (sx + tx, sy - 0.038, 0.69), (sx + tx, sy - 0.046, 0.61), 0.009, segs=4, rgb=(0.0, 0.0, 0.0))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_cannon-colonly", (0.82, 0.72, 0.52), loc=(-0.10, 0.14, 0.26), parent=root)
    return root


# --- Patch (possum): dented kettle + blanket nest tucked under a low table end ---

def build_seat_patch():
    pk.reset_scene()
    p = pk.CampPart("seat_patch")

    # Simple timber table-end overhang sheltering the blanket nest!
    tw, td, th = 1.18, 0.88, 0.74
    for lx in (-0.52, 0.52):
        for ly in (-0.36, 0.36):
            p.box("camp_timber", (0.09, 0.09, th), loc=(lx, ly, th * 0.5), rgb=(0.35, 0.0, 0.18))
    p.box("camp_plank", (tw, td, 0.062), loc=(0.0, 0.0, th), rgb=(0.14, 0.0, 0.14))

    # Rumpled cozy blanket nest curled right underneath the table frame!
    nx, ny = -0.10, 0.04
    # Outer ring of folded wool rolls forming a possum-sized nest
    for i in range(7):
        a = i * (2.0 * math.pi / 7.0)
        p.ico("prop_blanket", 0.17, subdiv=1, loc=(nx + math.cos(a) * 0.26, ny + math.sin(a) * 0.22, 0.10),
              scale=(1.25, 0.95, 0.58), rot=(0.0, 0.0, a + 1.5), rgb=(0.0, 0.0, 0.0))
    # Soft inner nest cushion
    p.ico("camp_canvas", 0.22, subdiv=1, loc=(nx, ny, 0.065), scale=(1.15, 0.96, 0.34), rgb=(0.0, 0.0, 0.0))

    # Dented salvaged kettle sitting right beside the nest opening (warm copper/iron + bail handle)!
    kx, ky, kz = 0.36, -0.26, 0.0
    p.cyl("camp_iron", 0.135, 0.155, 0.09, segs=12, loc=(kx, ky, kz + 0.045), rgb=(0.08, 0.0, 0.38))
    p.cyl("camp_iron", 0.155, 0.105, 0.11, segs=12, loc=(kx, ky, kz + 0.145), rgb=(0.06, 0.0, 0.42))
    # Lid & brass knob
    p.cyl("camp_plate", 0.098, 0.072, 0.032, segs=10, loc=(kx, ky, kz + 0.212), rgb=(0.04, 0.0, 0.44))
    p.ico("camp_brass", 0.022, subdiv=1, loc=(kx, ky, kz + 0.238), rgb=(0.0, 0.0, 0.04))
    # Noticeable side dent patch (dented inward facet)
    p.box("camp_worn", (0.065, 0.032, 0.072), loc=(kx - 0.115, ky - 0.082, kz + 0.12), rot=(0.0, 0.22, 0.65), rgb=(0.02, 0.0, 0.18))
    # Spout pointing toward +X
    p.rod("camp_iron", (kx + 0.12, ky, kz + 0.095), (kx + 0.22, ky, kz + 0.195), 0.026, r2=0.017, segs=6, rgb=(0.06, 0.0, 0.36))
    # Curved wire bail handle tipped back resting across the kettle
    p.rod("camp_worn", (kx, ky - 0.11, kz + 0.19), (kx, ky - 0.06, kz + 0.31), 0.010, segs=4, rgb=(0.02, 0.0, 0.12))
    p.rod("camp_worn", (kx, ky - 0.06, kz + 0.31), (kx, ky + 0.06, kz + 0.31), 0.014, segs=5, rgb=(0.02, 0.0, 0.08))
    p.rod("camp_worn", (kx, ky + 0.06, kz + 0.31), (kx, ky + 0.11, kz + 0.19), 0.010, segs=4, rgb=(0.02, 0.0, 0.12))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_empty("steam", loc=(kx + 0.23, ky, kz + 0.22), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    pk.add_colonly_box("seat_patch-colonly", (tw, td, th + 0.06), loc=(0.0, 0.0, (th + 0.06) * 0.5), parent=root)
    return root


def _export(name, fn, out_dir):
    root = fn()
    path = os.path.join(out_dir, f"{name}.glb")
    vis_tris, _ = pk.export_camp_glb(root, path)
    pk.check_glb_color_attrs(path)
    pk.assert_tri_band(path, vis_tris, 300, 2000)


def main():
    out_dir = pk.out_dir_from_argv(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    for name, fn in (
        ("seat_sable", build_seat_sable),
        ("seat_kest", build_seat_kest),
        ("seat_tally", build_seat_tally),
        ("seat_cannon", build_seat_cannon),
        ("seat_patch", build_seat_patch),
    ):
        _export(name, fn, out_dir)


if __name__ == "__main__":
    main()
