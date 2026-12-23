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

    # Open-framed bolted timber jump-off platform (left-back, 0.88 m high) — no solid box!
    px, py, ph = -0.32, 0.24, 0.88
    pw, pd = 0.86, 0.62
    for lx in (-0.36, 0.36):
        for ly in (-0.24, 0.24):
            p.box("camp_timber", (0.09, 0.09, ph - 0.04), loc=(px + lx, py + ly, (ph - 0.04) * 0.5), rgb=(0.30, 0.0, 0.16), bevel=0.008)
        # Side stretcher rails + diagonal sway brace
        p.box("camp_timber", (0.06, 0.44, 0.07), loc=(px + lx, py, 0.24), rgb=(0.38, 0.0, 0.18))
    # Front/back lower stretchers & X-brace
    for ly in (-0.24, 0.24):
        p.box("camp_timber", (0.68, 0.06, 0.07), loc=(px, py + ly, 0.22), rgb=(0.40, 0.0, 0.18))
    p.beam("camp_timber", (px - 0.34, py - 0.24, 0.22), (px + 0.34, py - 0.24, ph - 0.10), 0.052, 0.052, rgb=(0.34, 0.0, 0.17))
    # Plank deck top (3 distinct boards with slight gaps)
    for oy in (-0.20, 0.0, 0.20):
        p.box("camp_plank", (pw, 0.185, 0.055), loc=(px, py + oy, ph - 0.03), rgb=(0.14, 0.0, 0.12), bevel=0.006)
    # Corner iron straps & rivets along platform rim
    for sx in (-0.38, 0.38):
        p.box("camp_iron", (0.07, 0.64, 0.068), loc=(px + sx, py, ph - 0.038), rgb=(0.12, 0.0, 0.42), bevel=0.006)
        for ry in (-0.20, 0.0, 0.20):
            p.rivet("camp_iron", (px + sx + math.copysign(0.038, sx), py + ry, ph - 0.038), (math.copysign(1.0, sx), 0.0, 0.0), r=0.013, h=0.009, segs=5, rgb=(0.06, 0.0, 0.60))
    # Worn steel jump-off overhang lip facing front (-Y) — rubbed bright from boots/paws!
    p.box("camp_worn", (0.90, 0.18, 0.044), loc=(px, py - 0.30, ph - 0.018), rgb=(0.04, 0.0, 0.08), bevel=0.007)
    for rx in (-0.34, -0.17, 0.0, 0.17, 0.34):
        p.rivet("camp_iron", (px + rx, py - 0.36, ph + 0.006), (0.0, 0.0, 1.0), r=0.012, h=0.008, segs=5, rgb=(0.04, 0.0, 0.42))
    # Short back step cleat so she climbs up fast
    p.box("camp_plank", (0.58, 0.26, 0.052), loc=(px, py + 0.42, 0.44), rgb=(0.24, 0.0, 0.16), bevel=0.008)
    p.box("camp_timber", (0.08, 0.24, 0.44), loc=(px - 0.22, py + 0.42, 0.22), rgb=(0.45, 0.0, 0.20), bevel=0.008)
    p.box("camp_timber", (0.08, 0.24, 0.44), loc=(px + 0.22, py + 0.42, 0.22), rgb=(0.45, 0.0, 0.20), bevel=0.008)

    # Scuffed landing spot pad right in front of the drop-off edge (heavy dust scuffs & scrape ribs!).
    lx, ly = 0.24, -0.32
    p.box("camp_plank", (0.92, 0.68, 0.045), loc=(lx, ly, 0.022), rot=(0.0, 0.0, -0.08), rgb=(0.55, 0.0, 0.22), bevel=0.008)
    for off, yaw in ((-0.14, -0.14), (0.02, -0.04), (0.16, 0.09)):
        p.box("camp_iron", (0.52, 0.042, 0.008), loc=(lx + 0.04, ly + off, 0.046), rot=(0.0, 0.0, yaw), rgb=(0.72, 0.0, 0.42))

    # Draped greasy rag curled softly over the front-right lip (smooth curved strip, no floating rectangles!)
    rx, ry = px + 0.34, py - 0.32
    pts = [
        (rx, ry + 0.12, ph + 0.012, 0.08),
        (rx + 0.01, ry + 0.02, ph + 0.018, 0.09),
        (rx + 0.02, ry - 0.08, ph - 0.02, 0.085),
        (rx + 0.03, ry - 0.10, ph - 0.16, 0.072),
        (rx + 0.05, ry - 0.08, ph - 0.30, 0.055),
    ]
    rows_f, rows_b = [], []
    for k, (cx, cy, cz, hw) in enumerate(pts):
        rf, rb = [], []
        for s in (-1.0, 0.0, 1.0):
            wave = 0.016 * (1.0 - abs(s)) * (1 if k % 2 == 0 else -1)
            off = Vector((0.0, -0.008, 0.006)) if k < 2 else Vector((0.0, -0.010, 0.0))
            v = Vector((cx + s * hw, cy + wave, cz))
            rf.append(p.bm.verts.new(v + off))
            rb.append(p.bm.verts.new(v - off))
        rows_f.append(rf)
        rows_b.append(rb)
    rag_faces = []
    for k in range(len(pts) - 1):
        for j in range(2):
            rag_faces.append(p.bm.faces.new((rows_f[k][j], rows_f[k][j + 1], rows_f[k + 1][j + 1], rows_f[k + 1][j])))
            rag_faces.append(p.bm.faces.new((rows_b[k][j], rows_b[k + 1][j], rows_b[k + 1][j + 1], rows_b[k][j + 1])))
        rag_faces.append(p.bm.faces.new((rows_f[k][0], rows_f[k + 1][0], rows_b[k + 1][0], rows_b[k][0])))
        rag_faces.append(p.bm.faces.new((rows_f[k][2], rows_b[k][2], rows_b[k + 1][2], rows_f[k + 1][2])))
    for j in range(2):
        rag_faces.append(p.bm.faces.new((rows_f[0][j], rows_b[0][j], rows_b[0][j + 1], rows_f[0][j + 1])))
        rag_faces.append(p.bm.faces.new((rows_f[-1][j], rows_f[-1][j + 1], rows_b[-1][j + 1], rows_b[-1][j])))
    p.paint(rag_faces, "camp_canvas", (0.0, 0.0, 0.0))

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

    # Open-legged wooden dispatch stool (left) + switchboard stand on stubby legs (right).
    for lx in (-0.64, -0.32):
        for ly in (-0.10, 0.22):
            p.box("camp_timber", (0.065, 0.065, 0.47), loc=(lx, ly, 0.235), rgb=(0.30, 0.0, 0.16))
        p.box("camp_timber", (0.045, 0.30, 0.052), loc=(lx, 0.06, 0.16), rgb=(0.36, 0.0, 0.18))
    p.box("camp_timber", (0.30, 0.045, 0.052), loc=(-0.48, 0.20, 0.16), rgb=(0.36, 0.0, 0.18))
    p.box("camp_plank", (0.48, 0.42, 0.048), loc=(-0.48, 0.06, 0.49), rgb=(0.10, 0.0, 0.12), bevel=0.008)

    # Compact tilted steel & timber switchboard console raised cleanly on 4 short timber posts!
    bx, by, bz = 0.26, 0.0, 0.82
    tilt = -0.20  # Tilts top back toward +Y so the face angles slightly UP toward the viewer (-Y)
    ct, st = math.cos(tilt), math.sin(tilt)
    def face_pt(dx, dy, dz):
        return (bx + dx, by + 0.04 + dy * ct - dz * st, bz + dy * st + dz * ct)

    for lx in (-0.34, 0.34):
        for ly in (-0.18, 0.18):
            p.box("camp_timber", (0.08, 0.08, 0.46), loc=(bx + lx, by + ly, 0.23), rgb=(0.36, 0.0, 0.18))
    p.box("camp_timber", (0.82, 0.46, 0.12), loc=(bx, by, 0.42), rgb=(0.30, 0.0, 0.16), bevel=0.008)
    p.box("camp_timber", (0.76, 0.38, 0.055), loc=(bx, by, 0.14), rgb=(0.40, 0.0, 0.20))
    p.box("camp_iron", (0.78, 0.18, 0.68), loc=(bx, by + 0.04, bz), rot=(tilt, 0.0, 0.0), rgb=(0.12, 0.0, 0.46))
    p.box("camp_plate", (0.82, 0.22, 0.045), loc=face_pt(0.0, 0.0, 0.34), rot=(tilt, 0.0, 0.0), rgb=(0.18, 0.0, 0.52))

    # Twelve brass-rimmed indicator lamps (4 x 3 grid): ELEVEN glowing warm, ONE dark & polished!
    dark_idx = 9  # bottom-second-from-left memorable spot
    for r in range(3):
        for c in range(4):
            idx = r * 4 + c
            dx = -0.24 + c * 0.16
            dz = 0.18 - r * 0.14
            ring_pos = face_pt(dx, -0.098, dz)
            bulb_pos = face_pt(dx, -0.108, dz)
            p.ring("camp_brass", 0.028, 0.038, 0.022, segs=10, loc=ring_pos, rot=(math.pi * 0.5 + tilt, 0.0, 0.0), rgb=(0.0, 0.0, 0.03))
            if idx == dark_idx:
                # The ONE dark and carefully polished lamp!
                p.ico("prop_lamp_dark", 0.028, subdiv=1, loc=bulb_pos, rgb=(1.0, 1.0, 1.0))
            else:
                p.ico("camp_lamp", 0.025, subdiv=1, loc=bulb_pos, rgb=(0.0, 0.0, 0.0))

    # Brass jack plugs + hanging coiled wire cord beneath the lamp grid!
    for j in range(4):
        jx = -0.24 + j * 0.16
        p.cyl("camp_brass", 0.014, 0.014, 0.042, segs=6, loc=face_pt(jx, -0.105, -0.24), rot=(math.pi * 0.5 + tilt, 0.0, 0.0), rgb=(0.0, 0.0, 0.05))
    # One curved patch cord looped between jack 0 and jack 2
    j0 = face_pt(-0.24, -0.125, -0.24)
    j2 = face_pt(0.08, -0.125, -0.24)
    cord = [
        j0,
        (j0[0] + 0.08, j0[1] - 0.05, j0[2] - 0.11),
        (j2[0] - 0.08, j2[1] - 0.05, j2[2] - 0.11),
        j2,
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
            part.rod("prop_paper", p0, p1, 0.0085, segs=4, rgb=(0.0, 0.0, 0.0))


def build_seat_cannon():
    pk.reset_scene()
    p = pk.CampPart("seat_cannon")

    # Heavy bolted steel seat bench on flanged I-beam legs (lifted worn edges for dusk visibility!)
    p.box("camp_plate", (0.80, 0.68, 0.072), loc=(-0.10, 0.14, 0.455), rgb=(0.30, 0.0, 0.14), bevel=0.010)
    p.box("camp_worn", (0.82, 0.028, 0.026), loc=(-0.10, -0.20, 0.480), rgb=(0.06, 0.0, 0.04))
    p.box("camp_worn", (0.82, 0.70, 0.016), loc=(-0.10, 0.14, 0.492), rgb=(0.12, 0.0, 0.06))
    # Recessed under-frame box + 4 heavy angle-iron feet
    p.box("camp_iron", (0.64, 0.52, 0.22), loc=(-0.10, 0.14, 0.31), rgb=(0.32, 0.0, 0.18), bevel=0.008)
    for lx in (-0.32, 0.12):
        for ly in (-0.12, 0.40):
            p.box("camp_iron", (0.11, 0.11, 0.28), loc=(lx, ly, 0.14), rgb=(0.45, 0.0, 0.14))
            p.box("camp_iron", (0.16, 0.16, 0.036), loc=(lx, ly, 0.018), rgb=(0.55, 0.0, 0.16))

    # Woven front doormat raised slightly above uneven camp gravel (+Z glTF / -Y Blender)
    mx, my = -0.10, -0.46
    p.box("prop_mat_woven", (0.98, 0.52, 0.044), loc=(mx, my, 0.022), rgb=(0.0, 0.0, 0.0))
    _add_stitched_word_please(p, mx, my, 0.044)

    # Tall rubbed-steel hook-post standing right beside the seat holding the knitted wool scarf!
    hx, hy = 0.48, 0.22
    p.box("camp_worn", (0.28, 0.28, 0.06), loc=(hx, hy, 0.03), rgb=(0.22, 0.0, 0.10))
    p.cyl("camp_worn", 0.038, 0.034, 1.38, segs=8, loc=(hx, hy, 0.69), rgb=(0.12, 0.0, 0.08))
    # Forged curved hook jutting forward (-Y), worn bright by daily use!
    p.rod("camp_worn", (hx, hy, 1.24), (hx, hy - 0.16, 1.24), 0.018, segs=5, rgb=(0.04, 0.0, 0.04))
    p.rod("camp_worn", (hx, hy - 0.16, 1.24), (hx, hy - 0.18, 1.34), 0.016, segs=5, rgb=(0.04, 0.0, 0.04))

    # Knitted red-rust wool scarf draped naturally in gentle curved segments off the hook!
    sx, sy = hx, hy - 0.14
    p.ico("prop_scarf", 0.072, subdiv=2, loc=(sx, sy, 1.24), scale=(1.15, 0.90, 0.62), rgb=(0.0, 0.0, 0.0))
    # Longer left tail (two gentle hanging bends)
    p.box("prop_scarf", (0.125, 0.034, 0.29), loc=(sx - 0.042, sy - 0.018, 1.09), rot=(0.10, 0.12, 0.12), rgb=(0.0, 0.0, 0.0), bevel=0.008)
    p.box("prop_scarf", (0.130, 0.032, 0.27), loc=(sx - 0.068, sy - 0.038, 0.83), rot=(0.04, 0.05, 0.16), rgb=(0.0, 0.0, 0.0), bevel=0.008)
    # Shorter right tail
    p.box("prop_scarf", (0.118, 0.032, 0.22), loc=(sx + 0.048, sy + 0.012, 1.12), rot=(-0.06, -0.14, -0.14), rgb=(0.0, 0.0, 0.0), bevel=0.008)
    p.box("prop_scarf", (0.122, 0.030, 0.21), loc=(sx + 0.072, sy + 0.022, 0.92), rot=(-0.02, -0.05, -0.18), rgb=(0.0, 0.0, 0.0), bevel=0.008)
    # Small fringe tassels at the bottom of the longer tail
    for tx in (-0.11, -0.068, -0.025):
        p.rod("prop_scarf", (sx + tx, sy - 0.042, 0.70), (sx + tx - 0.006, sy - 0.050, 0.62), 0.008, segs=4, rgb=(0.0, 0.0, 0.0))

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

    # Rumpled cozy blanket nest curled right underneath the table frame (smooth torus-like roll)!
    nx, ny = -0.10, 0.04
    major_n, minor_n = 16, 8
    rings = []
    for i in range(major_n):
        a = i * (2.0 * math.pi / major_n)
        # Gentle organic bunching around the blanket nest rim
        rx = 0.28 + 0.032 * math.sin(a * 3.0)
        ry = 0.24 + 0.025 * math.cos(a * 2.0 + 0.7)
        cx, cy = nx + math.cos(a) * rx, ny + math.sin(a) * ry
        mr = 0.092 + 0.016 * math.sin(a * 4.0 + 0.4)
        cz = 0.072 + 0.014 * math.cos(a * 3.0)
        rad_out = Vector((math.cos(a), math.sin(a), 0.0))
        ring_v = []
        for j in range(minor_n):
            b = j * (2.0 * math.pi / minor_n)
            pt = Vector((cx, cy, cz)) + rad_out * (math.cos(b) * mr * 1.15) + Vector((0.0, 0.0, math.sin(b) * mr * 0.78))
            pt.z = max(0.0, pt.z)
            ring_v.append(p.bm.verts.new(pt))
        rings.append(ring_v)
    roll_faces = []
    for i in range(major_n):
        i2 = (i + 1) % major_n
        for j in range(minor_n):
            j2 = (j + 1) % minor_n
            roll_faces.append(p.bm.faces.new((rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2])))
    p.paint(roll_faces, "prop_blanket", (0.0, 0.0, 0.0))
    # Soft inner nest cushion
    p.ico("camp_canvas", 0.23, subdiv=2, loc=(nx, ny, 0.052), scale=(1.12, 0.96, 0.24), rgb=(0.0, 0.0, 0.0))

    # Dented salvaged kettle sitting right beside the nest opening (rounded body + smooth dent + bail handle)!
    kx, ky, kz = 0.36, -0.26, 0.0
    p.cyl("camp_iron", 0.135, 0.155, 0.09, segs=14, loc=(kx, ky, kz + 0.045), rgb=(0.08, 0.0, 0.38))
    p.cyl("camp_iron", 0.155, 0.105, 0.11, segs=14, loc=(kx, ky, kz + 0.145), rgb=(0.06, 0.0, 0.42))
    # Lid & brass knob
    p.cyl("camp_plate", 0.098, 0.072, 0.032, segs=12, loc=(kx, ky, kz + 0.212), rgb=(0.04, 0.0, 0.44))
    p.ico("camp_brass", 0.022, subdiv=1, loc=(kx, ky, kz + 0.238), rgb=(0.0, 0.0, 0.04))
    # Subtle flattened iron dent patch flush against the left belly (no bright protruding slab)
    p.cyl("camp_iron", 0.048, 0.042, 0.018, segs=10, loc=(kx - 0.102, ky - 0.072, kz + 0.118), rot=(math.pi * 0.5, 0.0, 0.65), rgb=(0.35, 0.0, 0.62))
    # Curved spout pointing toward +X
    p.rod("camp_iron", (kx + 0.12, ky, kz + 0.090), (kx + 0.19, ky, kz + 0.155), 0.024, r2=0.018, segs=8, rgb=(0.06, 0.0, 0.36))
    p.rod("camp_iron", (kx + 0.19, ky, kz + 0.155), (kx + 0.24, ky, kz + 0.195), 0.018, r2=0.014, segs=8, rgb=(0.06, 0.0, 0.36))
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
