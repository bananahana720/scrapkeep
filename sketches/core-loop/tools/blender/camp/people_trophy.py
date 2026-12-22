"""Camp trophy fence pieces: trophy_plates, pen_small, washing_line, gauge_board.

Every GLB is 300 to 2,000 triangles, grounded to z=0, Y-up glTF (front -Y Blender -> +Z glTF).
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


# --- 1. trophy_plates: number plates of machines wired crooked onto a timber rail ---

def build_trophy_plates():
    pk.reset_scene()
    p = pk.CampPart("trophy_plates")

    # Two upright iron-strapped timber posts + horizontal weathered board rail
    for sx in (-1.28, 1.28):
        p.box("camp_timber", (0.14, 0.14, 1.98), loc=(sx, 0.0, 0.96), rgb=(0.35, 0.0, 0.24))
    for rz in (0.78, 1.48):
        p.box("camp_plank", (2.82, 0.065, 0.18), loc=(0.0, -0.08, rz), rgb=(0.14, 0.0, 0.18))

    # Six varied machine number plates wired & bolted crooked onto the rail (no readable text!).
    plates = [
        (-0.92, 1.48, 0.34, 0.24, 0.09, "camp_plate"),
        (-0.34, 1.44, 0.42, 0.22, -0.14, "camp_brass"),
        ( 0.32, 1.50, 0.30, 0.30, 0.06, "camp_iron"),
        ( 0.94, 1.42, 0.38, 0.24, -0.08, "camp_plate"),
        (-0.56, 0.78, 0.44, 0.26, -0.07, "camp_iron"),
        ( 0.42, 0.80, 0.36, 0.22, 0.12, "camp_brass"),
    ]
    for px, pz, pw, ph, rot_y, slot in plates:
        p.box(slot, (pw, 0.022, ph), loc=(px, -0.128, pz), rot=(0.0, rot_y, 0.0), rgb=(0.08, 0.0, 0.32 if slot != "camp_brass" else 0.04))
        # Subtle raised stamped horizontal bars / punch dots standing for machine numbers
        for off in (-0.09, 0.0, 0.09):
            p.box("camp_worn", (0.042, 0.012, 0.095), loc=(px + off, -0.142, pz), rot=(0.0, rot_y, 0.0), rgb=(0.02, 0.0, 0.14))
        # Corner mounting wire / rivets
        for sx in (-1.0, 1.0):
            p.rivet("camp_iron", (px + sx * (pw * 0.38), -0.142, pz + ph * 0.30), (0.0, -1.0, 0.0), r=0.012, h=0.008, segs=5, rgb=(0.05, 0.0, 0.65))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("trophy_plates-colonly", (2.82, 0.28, 1.95), loc=(0.0, 0.0, 0.975), parent=root)
    return root


# --- 2. pen_small: cozy salvage pen for one small beaten machine ---

def build_pen_small():
    pk.reset_scene()
    p = pk.CampPart("pen_small")

    # Small arched corrugated steel shelter hood (like half an overturned mine tub)
    r_out, depth, thick = 0.78, 1.18, 0.045
    segs = 20
    o_f, o_b, i_f, i_b = [], [], [], []
    for k in range(segs + 1):
        a = math.radians(170.0 - k * (160.0 / segs))
        # Subtle corrugation rib wave around the arch!
        rib = 0.014 * math.sin(k * 2.2)
        ca, sa = math.cos(a), math.sin(a)
        o_f.append(p.bm.verts.new(Vector((ca * (r_out + rib), -depth * 0.5, max(0.0, sa * (r_out + rib)) + 0.04))))
        o_b.append(p.bm.verts.new(Vector((ca * (r_out + rib),  depth * 0.5, max(0.0, sa * (r_out + rib)) + 0.04))))
        i_f.append(p.bm.verts.new(Vector((ca * (r_out - thick + rib), -depth * 0.5, max(0.0, sa * (r_out - thick + rib)) + 0.04))))
        i_b.append(p.bm.verts.new(Vector((ca * (r_out - thick + rib),  depth * 0.5, max(0.0, sa * (r_out - thick + rib)) + 0.04))))
    faces = []
    for k in range(segs):
        faces.append(p.bm.faces.new((o_f[k], o_b[k], o_b[k + 1], o_f[k + 1])))
        faces.append(p.bm.faces.new((i_f[k], i_f[k + 1], i_b[k + 1], i_b[k])))
        faces.append(p.bm.faces.new((o_f[k], o_f[k + 1], i_f[k + 1], i_f[k])))
        faces.append(p.bm.faces.new((o_b[k], i_b[k], i_b[k + 1], o_b[k + 1])))
    faces.append(p.bm.faces.new((o_f[0], i_f[0], i_b[0], o_b[0])))
    faces.append(p.bm.faces.new((o_f[segs], o_b[segs], i_b[segs], i_f[segs])))
    p.paint(faces, "camp_plate", (0.28, 0.0, 0.46))

    # Ground timber base frame & low back wall closing the draft
    p.box("camp_plank", (1.62, 1.24, 0.06), loc=(0.0, 0.0, 0.03), rgb=(0.45, 0.0, 0.22))
    p.box("camp_plate", (1.48, 0.05, 0.72), loc=(0.0, depth * 0.5 - 0.04, 0.38), rgb=(0.24, 0.0, 0.48))

    # Low wooden slat pen wings flanking the front opening
    for side in (-1.0, 1.0):
        wx = side * 0.86
        p.box("camp_timber", (0.08, 0.08, 0.62), loc=(wx, -depth * 0.5, 0.31), rgb=(0.35, 0.0, 0.20))
        p.box("camp_timber", (0.08, 0.08, 0.58), loc=(wx, -depth * 0.5 - 0.68, 0.29), rgb=(0.38, 0.0, 0.22))
        for rz in (0.20, 0.44):
            p.box("camp_plank", (0.05, 0.74, 0.11), loc=(wx, -depth * 0.5 - 0.34, rz), rgb=(0.18, 0.0, 0.16))

    # Nest of wire & folded blanket pad inside the pen + tiny bolted spare nuts!
    p.ico("prop_blanket", 0.32, subdiv=2, loc=(-0.06, 0.06, 0.11), scale=(1.25, 1.05, 0.24), rgb=(0.0, 0.0, 0.0))
    p.cyl("camp_brass", 0.048, 0.048, 0.038, segs=6, loc=(0.28, -0.18, 0.08), rgb=(0.0, 0.0, 0.05))
    p.cyl("camp_iron", 0.042, 0.042, 0.032, segs=6, loc=(0.36, -0.06, 0.078), rgb=(0.08, 0.0, 0.45))
    # Small coiled wire ring tucked beside the blanket
    p.ring("camp_iron", 0.14, 0.165, 0.024, segs=12, loc=(-0.38, -0.26, 0.074), rgb=(0.08, 0.0, 0.52))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_empty("nap", loc=(-0.06, 0.06, 0.18), rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_colonly_box("pen_small-colonly", (1.64, 1.24, 0.86), loc=(0.0, 0.0, 0.43), parent=root)
    return root


# --- 3. washing_line: two pipes, sagging cable, blanket, 2 shirts, 1 glove (R = wind) ---

def _add_garment(part, cx, cy, z_top, w, h, slot, is_shirt=True, sway=0.05):
    """Shaped hanging shirt or draped blanket with vertex RED = wind freedom (0 top, 1 bottom)."""
    fg, bg = [], []
    thick = 0.018
    nx, nz = 6, 5
    for iz in range(nz + 1):
        vf = iz / nz  # 0 bottom, 1 top
        free = 1.0 - vf
        z = z_top - free * h
        # Natural drape billow + waist/hem pinch for shirts, gentle fold sag for blankets
        billow = math.sin(free * math.pi * 0.90) * sway
        if is_shirt:
            if vf > 0.78:
                row_w = w * (0.96 + 0.08 * math.sin((vf - 0.78) * 12.0))
            else:
                row_w = w * (0.92 + 0.14 * free)
        else:
            row_w = w * (0.94 + 0.06 * math.sin(free * math.pi))
        rf, rb = [], []
        for ix in range(nx + 1):
            uf = ix / nx
            x = cx - row_w * 0.5 + uf * row_w
            # Vertical fabric creases deepen toward bottom hem
            ripple = (0.032 if not is_shirt else 0.022) * math.sin(uf * math.pi * 3.0) * free
            hem_sag = -0.045 * (1.0 - (2.0 * uf - 1.0) ** 2) * free if not is_shirt else -0.022 * math.sin(uf * math.pi) * free
            # Small neck dip at top center of shirts
            neck_dip = -0.035 * max(0.0, 1.0 - abs(uf - 0.5) * 5.0) * vf if is_shirt else 0.0
            zz = z + hem_sag + neck_dip
            rf.append(part.bm.verts.new(Vector((x, cy + billow + ripple - thick * 0.5, zz))))
            rb.append(part.bm.verts.new(Vector((x, cy + billow + ripple + thick * 0.5, zz))))
        fg.append(rf)
        bg.append(rb)
    faces = []
    for iz in range(nz):
        for ix in range(nx):
            faces.append(part.bm.faces.new((fg[iz][ix], fg[iz][ix + 1], fg[iz + 1][ix + 1], fg[iz + 1][ix])))
            faces.append(part.bm.faces.new((bg[iz][ix], bg[iz + 1][ix], bg[iz + 1][ix + 1], bg[iz][ix + 1])))
    for ix in range(nx):
        faces.append(part.bm.faces.new((fg[0][ix], bg[0][ix], bg[0][ix + 1], fg[0][ix + 1])))
        faces.append(part.bm.faces.new((fg[nz][ix], fg[nz][ix + 1], bg[nz][ix + 1], bg[nz][ix])))
    for iz in range(nz):
        faces.append(part.bm.faces.new((fg[iz][0], fg[iz + 1][0], bg[iz + 1][0], bg[iz][0])))
        faces.append(part.bm.faces.new((fg[iz][nx], bg[iz][nx], bg[iz + 1][nx], fg[iz + 1][nx])))
    part.paint(faces, slot, (0.0, 0.0, 0.0))
    if slot.startswith("camp_"):
        for f in faces:
            for loop in f.loops:
                frac = max(0.0, min(1.0, (z_top - loop.vert.co.z) / max(0.05, h)))
                loop[part.col] = (frac, 0.0, 0.0, 1.0)


def _add_sleeve(part, sx, sy, sz, side, length, slot, z_top, h):
    """Tapered drooping shirt sleeve joined seamlessly to the shoulder."""
    r1, r2 = 0.115, 0.088
    p0 = (sx, sy, sz)
    p1 = (sx + side * length, sy + 0.03, sz - length * 0.68)
    faces = part.rod(slot, p0, p1, r1, r2=r2, segs=6, rgb=(0.0, 0.0, 0.0))
    for f in faces:
        for loop in f.loops:
            frac = max(0.0, min(1.0, (z_top - loop.vert.co.z) / max(0.05, h)))
            loop[part.col] = (frac, 0.0, 0.0, 1.0)


def build_washing_line():
    pk.reset_scene()
    p = pk.CampPart("washing_line")

    span = 5.4
    half = span * 0.5
    h = 2.48
    # Two salvaged steel standpipes buried to -0.18 with flange collars at ground.
    for sx in (-half, half):
        p.cyl("camp_iron", 0.048, 0.044, h + 0.18, segs=8, loc=(sx, 0.0, (h - 0.18) * 0.5), rgb=(0.24, 0.0, 0.52))
        p.cyl("camp_iron", 0.12, 0.10, 0.08, segs=8, loc=(sx, 0.0, 0.02), rgb=(0.72, 0.0, 0.56))

    # Sagging wire cable between the two pipes.
    segs = 10
    def cable_z(t):
        return h - 0.12 - 0.34 * (4.0 * t * (1.0 - t))
    for k in range(segs):
        t0, t1 = k / segs, (k + 1) / segs
        x0, x1 = -half + t0 * span, -half + t1 * span
        p.rod("camp_iron", (x0, 0.0, cable_z(t0)), (x1, 0.0, cable_z(t1)), 0.011, segs=4, rgb=(0.06, 0.0, 0.44))

    # Draped wool blanket (left) with wooden clothespin pegs!
    bx = -1.45
    zb = cable_z((bx + half) / span)
    _add_garment(p, bx, 0.0, zb, 0.96, 1.02, "camp_canvas", is_shirt=False, sway=0.075)
    for px in (bx - 0.38, bx + 0.38):
        p.box("camp_plank", (0.028, 0.048, 0.085), loc=(px, 0.0, zb + 0.012), rgb=(0.12, 0.0, 0.14))

    # Shirt 1 (denim work shirt with drooping tapered sleeves & neck dip!)
    s1x = -0.18
    z1 = cable_z((s1x + half) / span)
    _add_garment(p, s1x, 0.0, z1, 0.54, 0.74, "camp_denim", is_shirt=True, sway=0.055)
    _add_sleeve(p, s1x - 0.23, 0.0, z1 - 0.10, -1.0, 0.34, "camp_denim", z1, 0.74)
    _add_sleeve(p, s1x + 0.23, 0.0, z1 - 0.10, 1.0, 0.34, "camp_denim", z1, 0.74)
    p.box("camp_plank", (0.024, 0.044, 0.075), loc=(s1x - 0.18, 0.0, z1 + 0.012), rgb=(0.12, 0.0, 0.14))
    p.box("camp_plank", (0.024, 0.044, 0.075), loc=(s1x + 0.18, 0.0, z1 + 0.012), rgb=(0.12, 0.0, 0.14))

    # Shirt 2 (canvas shirt)
    s2x = 0.98
    z2 = cable_z((s2x + half) / span)
    _add_garment(p, s2x, 0.0, z2, 0.50, 0.68, "camp_canvas", is_shirt=True, sway=0.068)
    _add_sleeve(p, s2x - 0.21, 0.0, z2 - 0.09, -1.0, 0.31, "camp_canvas", z2, 0.68)
    _add_sleeve(p, s2x + 0.21, 0.0, z2 - 0.09, 1.0, 0.31, "camp_canvas", z2, 0.68)
    p.box("camp_plank", (0.024, 0.044, 0.075), loc=(s2x - 0.16, 0.0, z2 + 0.012), rgb=(0.12, 0.0, 0.14))
    p.box("camp_plank", (0.024, 0.044, 0.075), loc=(s2x + 0.16, 0.0, z2 + 0.012), rgb=(0.12, 0.0, 0.14))

    # One lone cuffed leather work glove pinned near the right end!
    gx = 1.92
    zg = cable_z((gx + half) / span)
    p.box("camp_plank", (0.026, 0.044, 0.072), loc=(gx, 0.0, zg + 0.012), rgb=(0.12, 0.0, 0.14))
    p.box("camp_leather", (0.14, 0.048, 0.105), loc=(gx, 0.0, zg - 0.06), rgb=(0.25, 0.0, 0.0), bevel=0.012)
    p.ico("camp_leather", 0.075, subdiv=1, loc=(gx, 0.0, zg - 0.17), scale=(0.95, 0.42, 1.05), rgb=(0.60, 0.0, 0.0))
    p.rod("camp_leather", (gx - 0.048, 0.0, zg - 0.11), (gx - 0.115, 0.0, zg - 0.17), 0.024, r2=0.019, segs=6, rgb=(0.60, 0.0, 0.0))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    return root


# --- 4. gauge_board: Tally's board of brass tags on nails (who is out, who is back) ---

def build_gauge_board():
    pk.reset_scene()
    p = pk.CampPart("gauge_board")

    # Upright timber board on two bolted steel angle feet (1.4 x 2.0 x 0.3)
    w, h = 1.4, 2.0
    p.box("camp_plank", (w, 0.085, 1.56), loc=(0.0, 0.0, 1.18), rgb=(0.14, 0.0, 0.16))
    for sx in (-0.64, 0.64):
        p.box("camp_timber", (0.11, 0.12, h + 0.04), loc=(sx, 0.0, h * 0.5), rgb=(0.30, 0.0, 0.20))
        p.box("camp_iron", (0.16, 0.36, 0.05), loc=(sx, 0.0, 0.025), rgb=(0.68, 0.0, 0.48))
    # Riveted iron corner straps framing the board
    for sz in (0.42, 1.94):
        p.box("camp_iron", (w + 0.06, 0.11, 0.075), loc=(0.0, 0.0, sz), rgb=(0.14, 0.0, 0.46))

    # Row of 7 nails + hanging brass shift tags (tag_1..tag_7 empties!).
    tag_locs = []
    for i in range(7):
        tx = -0.48 + i * 0.16
        tz = 1.52 if i < 4 else 1.06
        if i >= 4:
            tx = -0.32 + (i - 4) * 0.32
        p.rod("camp_iron", (tx, -0.04, tz + 0.06), (tx, -0.095, tz + 0.06), 0.009, segs=4, rgb=(0.0, 0.0, 0.42))
        # Hang 5 tags straight ("in"), leave 2 slots subtly tilted/empty feel
        tilt = 0.08 * math.sin(i * 2.1)
        p.cyl("camp_brass", 0.052, 0.052, 0.014, segs=10, loc=(tx, -0.082, tz - 0.02),
              rot=(math.pi * 0.5, 0.0, tilt), rgb=(0.0, 0.0, 0.04))
        tag_locs.append((tx, -0.082, tz - 0.02))

    # Three small blank round brass pressure dials across the lower apron
    for dx in (-0.34, 0.0, 0.34):
        p.ring("camp_brass", 0.088, 0.112, 0.036, segs=12, loc=(dx, -0.055, 0.64), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.04))
        p.cyl("prop_paper", 0.086, 0.086, 0.026, segs=10, loc=(dx, -0.052, 0.64), rot=(math.pi * 0.5, 0.0, 0.0), rgb=(0.0, 0.0, 0.0))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    for i, loc in enumerate(tag_locs):
        pk.add_empty(f"tag_{i + 1}", loc=loc, rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_colonly_box("gauge_board-colonly", (w, 0.30, h), loc=(0.0, 0.0, h * 0.5), parent=root)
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
        ("trophy_plates", build_trophy_plates),
        ("pen_small", build_pen_small),
        ("washing_line", build_washing_line),
        ("gauge_board", build_gauge_board),
    ):
        _export(name, fn, out_dir)


if __name__ == "__main__":
    main()
