"""Camp parts batch C (3, 4 & 5): table_trestle, lamp_shade, and pole_foot.

Exact Camp dimensions from the Camp worker's brief:
  - table_trestle: 8.27 m long, 1.1 m deep, 1.0 m high (sluice gate deck, ribs down, guide wheel at end).
  - lamp_shade:    0.84 m across, seen from below, chipped enamel rim, socket, wire cage, warm bulb, cable.
  - pole_foot:     0.84 m across, 0.85 m high (riveted drum filled with concrete, rim, dents, wedged stones).

Uses only origin/t3/look-camp CampKit slots. No lights, no collision nodes.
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


# --- 3. table_trestle: 8.27 m x 1.1 m x 1.0 m sluice-gate deck with ribs down & guide wheel ---

def build_table_trestle(detail=2):
    pk.reset_scene()
    p = pk.CampPart("table_trestle")

    length = 8.27
    depth = 1.10
    top_z = 1.00
    deck_t = 0.085
    rib_top = top_z - deck_t

    # Three wide heavy sluice-gate deck planks running full 8.27 m length (front edge faces lens -Y).
    for i, oy in enumerate((-0.365, 0.0, 0.365)):
        p.box("camp_plank", (length, 0.345, deck_t),
              loc=(0.01 * (i - 1), oy, top_z - deck_t * 0.5),
              rot=(0.0, 0.0, 0.0015 * (i - 1)),
              rgb=(0.14, 0.06, 0.14 + i * 0.03), bevel=0.009 if detail >= 1 else 0.0)

    # Full-length riveted steel rim channels along BOTH front (-Y) and back (+Y) edges (facing the lens!).
    for sy in (-0.542, 0.542):
        # C-channel top/bottom flanges + vertical web
        p.box("camp_iron", (length + 0.02, 0.036, 0.165), loc=(0.0, sy, top_z - 0.105), rgb=(0.18, 0.08, 0.48))
        p.box("camp_plate", (length + 0.02, 0.072, 0.026), loc=(0.0, sy - math.copysign(0.018, sy), top_z - 0.185), rgb=(0.24, 0.10, 0.52))
        if detail >= 1:
            n_riv = 18 if detail >= 2 else 9
            for k in range(n_riv):
                rx = -length * 0.47 + k * (length * 0.94 / (n_riv - 1))
                p.rivet("camp_iron", (rx, sy + math.copysign(0.020, sy), top_z - 0.08), (0.0, math.copysign(1.0, sy), 0.0),
                        r=0.015, h=0.010, segs=5, rgb=(0.08, 0.06, 0.56))
                p.rivet("camp_iron", (rx, sy + math.copysign(0.020, sy), top_z - 0.155), (0.0, math.copysign(1.0, sy), 0.0),
                        r=0.015, h=0.010, segs=5, rgb=(0.08, 0.06, 0.56))

    # Hanging sluice-gate vertical steel cross-ribs underneath (ribs down!).
    n_ribs = 11 if detail >= 1 else 7
    for k in range(n_ribs):
        rx = -3.80 + k * (7.60 / (n_ribs - 1))
        p.box("camp_plate", (0.055, depth - 0.08, 0.145), loc=(rx, 0.0, rib_top - 0.075), rgb=(0.24, 0.10, 0.54))
        p.box("camp_iron", (0.095, depth - 0.08, 0.024), loc=(rx, 0.0, rib_top - 0.148), rgb=(0.18, 0.08, 0.50))

    # One spoked cast-iron sluice-gate guide wheel mounted at the right end (+X = +4.135)!
    wx, wy, wz = length * 0.5 + 0.08, 0.36, top_z - 0.17
    p.cyl("camp_iron", 0.052, 0.052, 0.22, segs=10, loc=(length * 0.5 + 0.02, wy, wz), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.14, 0.12, 0.50))
    p.ring("camp_iron", 0.20, 0.255, 0.085, segs=16 if detail >= 2 else 10, loc=(wx, wy, wz), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.16, 0.10, 0.48))
    p.ring("camp_worn", 0.238, 0.258, 0.048, segs=16 if detail >= 2 else 10, loc=(wx, wy, wz), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.04, 0.08, 0.12))
    for s in range(6):
        ang = s * (math.pi / 3.0)
        p.beam("camp_iron", (wx, wy, wz), (wx, wy + math.cos(ang) * 0.21, wz + math.sin(ang) * 0.21), 0.032, 0.040, rgb=(0.20, 0.10, 0.52))
    p.cyl("camp_worn", 0.068, 0.068, 0.105, segs=8, loc=(wx, wy, wz), rot=(0.0, math.pi * 0.5, 0.0), rgb=(0.08, 0.10, 0.22))

    # Four heavy splayed A-frame timber trestles with iron gussets & diagonal sway braces!
    trestle_xs = (-3.28, -1.10, 1.10, 3.28)
    for tx in trestle_xs:
        cap_z = rib_top - 0.16
        # Heavy cross cap beam supporting the steel ribs
        p.box("camp_timber", (0.17, 1.04, 0.13), loc=(tx, 0.0, cap_z - 0.055), rgb=(0.22, 0.06, 0.18), bevel=0.010 if detail >= 1 else 0.0)
        # Four splayed legs per trestle pair
        for sy in (-1.0, 1.0):
            top = (tx, sy * 0.36, cap_z - 0.10)
            bot = (tx + (0.04 if sy < 0 else -0.04), sy * 0.56, 0.0)
            p.beam("camp_timber", bot, top, 0.135, 0.135, rgb=(0.40, 0.10, 0.24), bevel=0.009 if detail >= 2 else 0.0)
            # Bolted iron foot shoe at ground
            p.box("camp_iron", (0.19, 0.19, 0.045), loc=(bot[0], bot[1], 0.022), rgb=(0.50, 0.10, 0.58))
        # Lower horizontal tie rail + steel X-brace
        p.box("camp_timber", (0.085, 1.04, 0.105), loc=(tx, 0.0, 0.24), rgb=(0.42, 0.10, 0.24))
        p.beam("camp_iron", (tx, -0.46, 0.26), (tx, 0.34, cap_z - 0.12), 0.036, 0.036, rgb=(0.28, 0.10, 0.52))
        p.beam("camp_iron", (tx, 0.46, 0.26), (tx, -0.34, cap_z - 0.12), 0.036, 0.036, rgb=(0.28, 0.10, 0.52))
        # Corner gusset plate under cap
        if detail >= 1:
            for sy in (-1.0, 1.0):
                p.box("camp_plate", (0.18, 0.16, 0.14), loc=(tx, sy * 0.36, cap_z - 0.11), rgb=(0.20, 0.10, 0.50))

    # Longitudinal knee braces connecting outer trestles to deck belly so table reads rock-solid!
    for tx, dir_x in ((-3.28, 1.0), (3.28, -1.0)):
        for sy in (-0.36, 0.36):
            p.beam("camp_timber", (tx, sy, 0.40), (tx + dir_x * 0.72, sy, rib_top - 0.15), 0.095, 0.095, rgb=(0.30, 0.08, 0.20))

    return p.to_object(origin=(0.0, 0.0, 0.0))


# --- 4. lamp_shade: 0.84 m across, chipped enamel shade, socket, cage, filament bulb, cable ---

def build_lamp_shade(detail=2):
    pk.reset_scene()
    p = pk.CampPart("lamp_shade")

    # Origin at bottom of wire cage (z = 0.0). Flared shade rim sits at z = 0.22 m, top hub at 0.48 m.
    segs = 22 if detail >= 2 else (14 if detail == 1 else 10)
    r_rim = 0.42  # 0.84 m across!
    z_rim = 0.22
    z_neck = 0.44
    r_neck = 0.088

    # Double-walled flared spun-tin enamel shade (outer dark iron/plate, inner bright worn reflector!).
    profile = [
        (r_rim, z_rim),
        (r_rim * 0.86, z_rim + 0.072),
        (r_rim * 0.62, z_rim + 0.138),
        (r_rim * 0.38, z_rim + 0.188),
        (r_neck + 0.03, z_neck - 0.02),
        (r_neck, z_neck),
    ]
    thick = 0.014
    outer_loops, inner_loops = [], []
    for k, (rad, zz) in enumerate(profile):
        o_row, i_row = [], []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            ca, sa = math.cos(a), math.sin(a)
            o_row.append(p.bm.verts.new(Vector((ca * rad, sa * rad, zz + thick * 0.5))))
            i_row.append(p.bm.verts.new(Vector((ca * (rad - thick * 0.3), sa * (rad - thick * 0.3), zz - thick * 0.5))))
        outer_loops.append(o_row)
        inner_loops.append(i_row)
    out_faces, in_faces, rim_faces = [], [], []
    for k in range(len(profile) - 1):
        for i in range(segs):
            i2 = (i + 1) % segs
            out_faces.append(p.bm.faces.new((outer_loops[k][i], outer_loops[k][i2], outer_loops[k + 1][i2], outer_loops[k + 1][i])))
            in_faces.append(p.bm.faces.new((inner_loops[k][i], inner_loops[k + 1][i], inner_loops[k + 1][i2], inner_loops[k][i2])))
    # Rolled bottom lip closing the shade thickness + subtle enamel chips around the rim!
    for i in range(segs):
        i2 = (i + 1) % segs
        rim_faces.append(p.bm.faces.new((outer_loops[0][i], inner_loops[0][i], inner_loops[0][i2], outer_loops[0][i2])))
        rim_faces.append(p.bm.faces.new((outer_loops[-1][i], outer_loops[-1][i2], inner_loops[-1][i2], inner_loops[-1][i])))
    p.paint(out_faces, "camp_iron", (0.26, 0.08, 0.44))
    p.paint(in_faces, "camp_worn", (0.04, 0.04, 0.06))
    p.paint(rim_faces, "camp_plate", (0.14, 0.06, 0.62))
    # Chipped rust spots scattered along outer rim edge
    for f in out_faces:
        cx = sum(v.co.x for v in f.verts) / 4.0
        cy = sum(v.co.y for v in f.verts) / 4.0
        if math.hypot(cx, cy) > r_rim * 0.80 and (math.sin(math.atan2(cy, cx) * 5.0) > 0.65):
            for loop in f.loops:
                loop[p.col] = (0.30, 0.08, 0.86, 1.0)

    # Flanged brass/iron socket neck + continuous brass socket tying bulb straight into shade hub!
    p.cyl("camp_iron", 0.095, 0.068, 0.10, segs=12, loc=(0.0, 0.0, z_neck + 0.042), rgb=(0.18, 0.06, 0.48))
    p.cyl("camp_brass", 0.056, 0.056, 0.16, segs=12, loc=(0.0, 0.0, z_rim + 0.175), rgb=(0.02, 0.04, 0.06))
    p.cyl("camp_iron", 0.068, 0.068, 0.028, segs=6, loc=(0.0, 0.0, z_neck + 0.105), rgb=(0.14, 0.06, 0.52))

    # Warm glowing pear-shaped industrial bulb inside the shade (no flat disc!).
    bulb_z = z_rim - 0.015
    b_res = bmesh.ops.create_icosphere(
        p.bm, subdivisions=2 if detail >= 2 else 1, radius=0.084,
        matrix=Matrix.LocRotScale(Vector((0.0, 0.0, bulb_z)), Euler((0, 0, 0)).to_quaternion(), Vector((1.0, 1.0, 1.34)))
    )
    p.paint(p._new_faces(b_res["verts"]), "camp_bulb", (0.0, 0.0, 0.0))
    # Brass bulb neck overlapping both bulb top (0.317) and socket body (0.315..0.475)!
    p.cyl("camp_brass", 0.050, 0.058, 0.14, segs=10, loc=(0.0, 0.0, bulb_z + 0.145), rgb=(0.0, 0.0, 0.04))

    # Real industrial wire guard cage welded right up onto the inside enamel reflector!
    cage_z_top = z_rim + 0.168
    cage_r_top = 0.142
    cage_r_mid = 0.152
    cage_z_bot = 0.015
    p.ring("camp_iron", cage_r_top - 0.010, cage_r_top + 0.008, 0.022, segs=segs, loc=(0.0, 0.0, cage_z_top), rgb=(0.12, 0.06, 0.46))
    p.ring("camp_iron", cage_r_mid - 0.008, cage_r_mid + 0.008, 0.016, segs=segs, loc=(0.0, 0.0, bulb_z - 0.03), rgb=(0.12, 0.06, 0.48))
    p.ring("camp_iron", 0.058, 0.072, 0.016, segs=12, loc=(0.0, 0.0, cage_z_bot), rgb=(0.14, 0.06, 0.50))
    ribs = 8 if detail >= 2 else (6 if detail == 1 else 4)
    for i in range(ribs):
        a = i * (2.0 * math.pi / ribs)
        ca, sa = math.cos(a), math.sin(a)
        pts = [
            (ca * cage_r_top, sa * cage_r_top, cage_z_top + 0.035),
            (ca * cage_r_mid, sa * cage_r_mid, bulb_z - 0.03),
            (ca * 0.115, sa * 0.115, 0.068),
            (ca * 0.065, sa * 0.065, cage_z_bot),
        ]
        for k in range(len(pts) - 1):
            p.rod("camp_iron", pts[k], pts[k + 1], 0.007, segs=4, rgb=(0.10, 0.06, 0.46))

    # Hanging braided cable stub rising straight up from the top collar
    p.rod("camp_iron", (0.0, 0.0, z_neck + 0.115), (0.0, 0.0, z_neck + 0.92), 0.014, segs=6, rgb=(0.14, 0.04, 0.62))
    # Strain-relief spring loop near socket top
    p.cyl("camp_brass", 0.024, 0.018, 0.048, segs=8, loc=(0.0, 0.0, z_neck + 0.135), rgb=(0.04, 0.04, 0.08))

    return p.to_object(origin=(0.0, 0.0, 0.0))


# --- 5. pole_foot: 0.84 m across, 0.85 m high riveted concrete-filled drum with dents & stones ---

def build_pole_foot(detail=2):
    pk.reset_scene()
    p = pk.CampPart("pole_foot")

    r = 0.42  # 0.84 m across!
    h = 0.85
    segs = 26 if detail >= 2 else (16 if detail == 1 else 10)
    nz = 8 if detail >= 2 else 5

    # Dented riveted steel drum shell!
    dents = [
        (0.55, 0.42, 0.048, 0.24),
        (2.45, 0.28, 0.042, 0.22),
        (4.20, 0.62, 0.036, 0.20),
    ]
    loops = []
    for iz in range(nz + 1):
        vf = iz / nz
        z = vf * h
        row = []
        for i in range(segs):
            a = i * (2.0 * math.pi / segs)
            rad = r
            # Two rolled circumferential stiffening ribs at 1/3 and 2/3 height!
            for rib_z in (0.30, 0.56):
                d_rib = abs(z - rib_z)
                if d_rib < 0.042:
                    rad += 0.022 * math.cos(d_rib / 0.042 * math.pi * 0.5)
            # Rolled top & bottom chime rims
            if vf < 0.07 or vf > 0.93:
                rad += 0.020
            # Real battered inward dents!
            for da, dz, depth_d, width_d in dents:
                adiff = math.atan2(math.sin(a - da), math.cos(a - da))
                dist = math.hypot(adiff * r, z - dz)
                if dist < width_d:
                    rad -= depth_d * (math.cos(dist / width_d * math.pi * 0.5) ** 2)
            row.append(p.bm.verts.new(Vector((math.cos(a) * rad, math.sin(a) * rad, z))))
        loops.append(row)
    drum_faces = []
    for iz in range(nz):
        for i in range(segs):
            i2 = (i + 1) % segs
            drum_faces.append(p.bm.faces.new((loops[iz][i], loops[iz][i2], loops[iz + 1][i2], loops[iz + 1][i])))
    bot_cap = p.bm.faces.new(list(reversed(loops[0])))
    top_cap = p.bm.faces.new(loops[-1])
    drum_faces.extend((bot_cap, top_cap))
    p.paint(drum_faces, "camp_plate", (0.24, 0.08, 0.52))
    # Dust heavier on lower 0.35 m; rust/oil heavier around top rim & dents!
    for f in drum_faces:
        for loop in f.loops:
            zz = loop.vert.co.z
            dust = max(0.08, min(0.75, 0.72 * (1.0 - zz / 0.45)))
            rust = 0.46 + (0.26 if zz > h - 0.14 else 0.0)
            loop[p.col] = (dust, 0.10, rust, 1.0)

    # Heavy vertical riveted lap seam strip along angle -0.9 (visible from front -Y!)
    sa = -1.15
    ca_s, sa_s = math.cos(sa), math.sin(sa)
    p.box("camp_iron", (0.068, 0.022, h - 0.04),
          loc=(ca_s * (r + 0.008), sa_s * (r + 0.008), h * 0.5),
          rot=(0.0, 0.0, sa + math.pi * 0.5), rgb=(0.24, 0.08, 0.58))
    if detail >= 1:
        n_rv = 9 if detail >= 2 else 5
        for k in range(n_rv):
            rz = 0.08 + k * ((h - 0.16) / (n_rv - 1))
            p.rivet("camp_iron", (ca_s * (r + 0.020), sa_s * (r + 0.020), rz), (ca_s, sa_s, 0.0),
                    r=0.015, h=0.010, segs=5, rgb=(0.08, 0.06, 0.64))
        # Horizontal rivet rings along both rolled chime rims
        ring_rv = 12 if detail >= 2 else 6
        for rz in (0.055, h - 0.055):
            for k in range(ring_rv):
                ra = k * (2.0 * math.pi / ring_rv)
                p.rivet("camp_iron", (math.cos(ra) * (r + 0.022), math.sin(ra) * (r + 0.022), rz),
                        (math.cos(ra), math.sin(ra), 0.0), r=0.014, h=0.009, segs=5, rgb=(0.08, 0.06, 0.62))

    # Poured concrete fill capping the drum with subtle crown & 4 steel anchor bolts!
    p.cyl("camp_concrete", r - 0.028, r - 0.036, 0.085, segs=segs, loc=(0.0, 0.0, h + 0.012), rgb=(0.34, 0.14, 0.28))
    # Subtle poured flange plate + 4 anchor gusset fins waiting for the lamp pole!
    p.cyl("camp_iron", 0.21, 0.21, 0.032, segs=12, loc=(0.0, 0.0, h + 0.062), rgb=(0.20, 0.08, 0.50))
    for k in range(4):
        ga = k * (math.pi * 0.5) + 0.4
        gx, gy = math.cos(ga) * 0.155, math.sin(ga) * 0.155
        p.cyl("camp_worn", 0.018, 0.018, 0.065, segs=6, loc=(gx, gy, h + 0.085), rgb=(0.06, 0.08, 0.22))

    # Five real angular stone wedges tucked firmly underneath the lower chime rim!
    stones = [
        (0.0, -0.43, 0.095, 0.25),
        (0.36, -0.25, 0.088, 1.15),
        (-0.34, -0.28, 0.092, -0.75),
        (0.40, 0.18, 0.082, 2.05),
        (-0.39, 0.22, 0.086, -1.65),
    ]
    for sx, sy, sr, srot in stones:
        s_res = bmesh.ops.create_icosphere(
            p.bm, subdivisions=1, radius=sr,
            matrix=Matrix.LocRotScale(Vector((sx, sy, sr * 0.42)), Euler((0.18, 0.12, srot)).to_quaternion(), Vector((1.35, 0.92, 0.58)))
        )
        p.paint(p._new_faces(s_res["verts"]), "camp_concrete", (0.58, 0.12, 0.36))

    return p.to_object(origin=(0.0, 0.0, 0.0))


def _export_with_lods(name, build_fn, out_dir):
    for suffix, detail in (("", 2), ("_lod1", 1), ("_lod2", 0)):
        root = build_fn(detail=detail)
        path = os.path.join(out_dir, f"{name}{suffix}.glb")
        vis_tris, _ = pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)
        print(f"PARTC_OK {name}{suffix}.glb tris={vis_tris}")


def main():
    out_dir = pk.CAMP_MODELS
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]
        for i in range(len(args) - 1):
            if args[i] == "--out-dir":
                out_dir = args[i + 1]
    os.makedirs(out_dir, exist_ok=True)
    _export_with_lods("table_trestle", build_table_trestle, out_dir)
    _export_with_lods("lamp_shade", build_lamp_shade, out_dir)
    _export_with_lods("pole_foot", build_pole_foot, out_dir)


if __name__ == "__main__":
    main()
