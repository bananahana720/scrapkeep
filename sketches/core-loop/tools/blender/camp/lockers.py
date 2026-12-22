"""Camp parts 12 & 13: crew lockers under a pipe/corrugated lean-to, and mine-cart turntable.

Spec (camp-parts-list.md):
  12 lockers            7.0 x 4.0 x 1.6   ~7,000 tris
     Six steel crew lockers under a lean-to of salvaged pipe and corrugated iron sheet.
     Nodes: door_01..door_06 (origin on left hinge; doors 2 and 5 dented).
     Inside locker 2: hooks, a glove, a lamp.
     Empties: interact (2.4 m in front, +Z glTF / -Y Blender), lamp, paint_01..paint_06.
  13 lockers_turntable  3.2 x 0.35 x 3.2  ~1,500 tris
     Mine cart turning plate. Node `plate` turns around center.
"""

import math
import os
import sys

from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
for _p in (HERE, BLENDER_ROOT):
    if _p not in sys.path:
        sys.path.insert(0, _p)
import parts_kit as pk  # noqa: E402


def _add_corrugated_roof(part, width, depth, z_front, z_back, waves, thick=0.022, lod=0):
    """Real wavy corrugated tin roof sheet spanning the locker lean-to."""
    nx = waves * (4 if lod == 0 else (2 if lod == 1 else 1))
    ny = 3 if lod <= 1 else 1
    amp = 0.032

    top_g, bot_g = [], []
    for iy in range(ny + 1):
        vf = iy / ny
        y = -depth * 0.5 + vf * depth
        base_z = z_front + (z_back - z_front) * vf
        rt, rb = [], []
        for ix in range(nx + 1):
            uf = ix / nx
            x = -width * 0.5 + uf * width
            wv = math.sin(uf * waves * math.pi * 2.0) * amp
            rt.append(part.bm.verts.new(Vector((x, y, base_z + wv + thick * 0.5))))
            rb.append(part.bm.verts.new(Vector((x, y, base_z + wv - thick * 0.5))))
        top_g.append(rt)
        bot_g.append(rb)

    faces = []
    for iy in range(ny):
        for ix in range(nx):
            faces.append(part.bm.faces.new((top_g[iy][ix], top_g[iy][ix + 1], top_g[iy + 1][ix + 1], top_g[iy + 1][ix])))
            faces.append(part.bm.faces.new((bot_g[iy][ix], bot_g[iy + 1][ix], bot_g[iy + 1][ix + 1], bot_g[iy][ix + 1])))
    for ix in range(nx):
        faces.append(part.bm.faces.new((top_g[0][ix], bot_g[0][ix], bot_g[0][ix + 1], top_g[0][ix + 1])))
        faces.append(part.bm.faces.new((top_g[ny][ix], top_g[ny][ix + 1], bot_g[ny][ix + 1], bot_g[ny][ix])))
    for iy in range(ny):
        faces.append(part.bm.faces.new((top_g[iy][0], top_g[iy + 1][0], bot_g[iy + 1][0], bot_g[iy][0])))
        faces.append(part.bm.faces.new((top_g[iy][nx], bot_g[iy][nx], bot_g[iy + 1][nx], top_g[iy + 1][nx])))
    part.paint(faces, "camp_plate", (0.14, 0.0, 0.44))


def _build_locker_door(name, cx, cy, z_bot, door_w, door_h, dented, lod):
    """Individual hinged steel locker door (origin at left hinge x=cx - door_w*0.5)."""
    hinge_x = cx - door_w * 0.5
    hinge_origin = (hinge_x, cy, z_bot + door_h * 0.5)
    d = pk.CampPart(name)

    if lod == 0:
        # Subdivided front door slab so dents on doors 2 & 5 read cleanly!
        nx, nz = 4, 7
        thick = 0.036
        fg, bg = [], []
        for iz in range(nz + 1):
            vf = iz / nz
            z = z_bot + vf * door_h
            rf, rb = [], []
            for ix in range(nx + 1):
                uf = ix / nx
                x = hinge_x + uf * door_w
                dent = 0.0
                if dented:
                    d2 = ((uf - 0.54) / 0.34) ** 2 + ((vf - 0.42) / 0.24) ** 2
                    if d2 < 1.0:
                        dent = 0.052 * ((1.0 - d2) ** 1.6)
                rf.append(d.bm.verts.new(Vector((x, cy - thick * 0.5 + dent, z))))
                rb.append(d.bm.verts.new(Vector((x, cy + thick * 0.5 + dent * 0.4, z))))
            fg.append(rf)
            bg.append(rb)
        faces = []
        for iz in range(nz):
            for ix in range(nx):
                faces.append(d.bm.faces.new((fg[iz][ix], fg[iz][ix + 1], fg[iz + 1][ix + 1], fg[iz + 1][ix])))
                faces.append(d.bm.faces.new((bg[iz][ix], bg[iz + 1][ix], bg[iz + 1][ix + 1], bg[iz][ix + 1])))
        for ix in range(nx):
            faces.append(d.bm.faces.new((fg[0][ix], bg[0][ix], bg[0][ix + 1], fg[0][ix + 1])))
            faces.append(d.bm.faces.new((fg[nz][ix], fg[nz][ix + 1], bg[nz][ix + 1], bg[nz][ix])))
        for iz in range(nz):
            faces.append(d.bm.faces.new((fg[iz][0], fg[iz + 1][0], bg[iz + 1][0], bg[iz][0])))
            faces.append(d.bm.faces.new((fg[iz][nx], bg[iz][nx], bg[iz + 1][nx], fg[iz + 1][nx])))
        d.paint(faces, "camp_plate", (0.12, 0.0, 0.36 if not dented else 0.54))

        # Stamped louver ventilation slats near top and bottom of door!
        for vz_base in (z_bot + door_h - 0.30, z_bot + 0.24):
            for k in range(4):
                d.box("camp_iron", (door_w * 0.56, 0.022, 0.028),
                      loc=(cx, cy - 0.024, vz_base - k * 0.068), rot=(0.28, 0.0, 0.0), rgb=(0.08, 0.0, 0.48))

        # Padlock hasp / grab handle on right edge (worn bright where hands pull).
        hx = cx + door_w * 0.36
        hz = z_bot + door_h * 0.52
        d.box("camp_iron", (0.065, 0.028, 0.22), loc=(hx, cy - 0.026, hz), rgb=(0.04, 0.0, 0.22))
        d.rod("camp_iron", (hx, cy - 0.062, hz - 0.07), (hx, cy - 0.062, hz + 0.07), 0.014, segs=5, rgb=(0.02, 0.0, 0.12))
        d.rod("camp_iron", (hx, cy - 0.028, hz - 0.07), (hx, cy - 0.062, hz - 0.07), 0.014, segs=5, rgb=(0.02, 0.0, 0.16))
        d.rod("camp_iron", (hx, cy - 0.028, hz + 0.07), (hx, cy - 0.062, hz + 0.07), 0.014, segs=5, rgb=(0.02, 0.0, 0.16))
        # Two hinge knuckles on left edge
        for kz in (z_bot + 0.42, z_bot + door_h - 0.42):
            d.cyl("camp_iron", 0.026, 0.026, 0.12, segs=6, loc=(hinge_x, cy - 0.022, kz), rgb=(0.06, 0.0, 0.58))
    else:
        d.box("camp_plate", (door_w - 0.02, 0.04, door_h - 0.02), loc=(cx, cy, z_bot + door_h * 0.5),
              rgb=(0.12, 0.0, 0.36 if not dented else 0.54))
    return d, hinge_origin


def build_lockers(lod=0):
    pk.reset_scene()
    p = pk.CampPart("lockers")
    total_w = 7.0
    bay_w = 0.96
    bank_w = bay_w * 6.0  # 5.76 m for six crew lockers centered inside 7.0 m lean-to
    lock_d = 0.94
    lock_h = 2.95
    base_z = 0.20
    front_y = -0.34
    back_y = front_y + lock_d

    # Concrete plinth footing buried to z = -0.30 so unit never floats on sloped soil.
    p.box("camp_iron", (bank_w + 0.36, lock_d + 0.26, 0.50), loc=(0.0, (front_y + back_y) * 0.5, -0.05),
          rgb=(0.76, 0.0, 0.42))

    # Locker cabinet shell: back wall, top lid, bottom floor, outer ends, and 5 inner dividers.
    cy_mid = (front_y + back_y) * 0.5
    p.box("camp_plate", (bank_w, 0.06, lock_h), loc=(0.0, back_y - 0.03, base_z + lock_h * 0.5), rgb=(0.12, 0.0, 0.48))
    p.box("camp_plate", (bank_w + 0.04, lock_d, 0.06), loc=(0.0, cy_mid, base_z + lock_h), rgb=(0.28, 0.0, 0.44))
    p.box("camp_plate", (bank_w + 0.04, lock_d, 0.06), loc=(0.0, cy_mid, base_z), rgb=(0.48, 0.0, 0.52))
    for i in range(7):
        dx = -bank_w * 0.5 + i * bay_w
        thick = 0.06 if i in (0, 6) else 0.042
        p.box("camp_plate", (thick, lock_d, lock_h), loc=(dx, cy_mid, base_z + lock_h * 0.5), rgb=(0.18, 0.0, 0.48))
    # Front base kickplate
    p.box("camp_iron", (bank_w + 0.06, 0.06, 0.14), loc=(0.0, front_y + 0.03, base_z + 0.07), rgb=(0.68, 0.0, 0.56))

    # Interior details of Locker 2 (index 1: hooks, a glove, a lamp!).
    l2_cx = -bank_w * 0.5 + 1.5 * bay_w
    if lod <= 1:
        # Shelf near top
        p.box("camp_iron", (bay_w - 0.08, lock_d - 0.12, 0.036), loc=(l2_cx, cy_mid + 0.02, base_z + lock_h - 0.56), rgb=(0.12, 0.0, 0.42))
        # Three bent coat hooks on back wall
        for hx in (-0.24, 0.0, 0.24):
            p.rod("camp_iron", (l2_cx + hx, back_y - 0.06, base_z + lock_h - 0.92),
                  (l2_cx + hx, back_y - 0.18, base_z + lock_h - 0.88), 0.013, segs=5, rgb=(0.04, 0.0, 0.25))
            p.rod("camp_iron", (l2_cx + hx, back_y - 0.18, base_z + lock_h - 0.88),
                  (l2_cx + hx, back_y - 0.20, base_z + lock_h - 0.81), 0.013, segs=5, rgb=(0.04, 0.0, 0.22))
        # Work glove hanging off the left hook (palm + thumb silhouette in camp_iron/plate).
        p.box("camp_plate", (0.14, 0.055, 0.22), loc=(l2_cx - 0.24, back_y - 0.18, base_z + lock_h - 1.04),
              rot=(0.12, 0.0, 0.18), rgb=(0.15, 0.0, 0.35), bevel=0.012 if lod == 0 else 0.0)
        p.box("camp_plate", (0.055, 0.05, 0.11), loc=(l2_cx - 0.15, back_y - 0.18, base_z + lock_h - 1.02),
              rot=(0.12, 0.0, -0.55), rgb=(0.15, 0.0, 0.35))
        # Hanging cage work lamp inside locker 2 with solid suspension rod from locker ceiling!
        p.rod("camp_iron", (l2_cx, cy_mid - 0.05, base_z + lock_h), (l2_cx, cy_mid - 0.05, base_z + lock_h - 0.14), 0.016, segs=6, rgb=(0.04, 0.0, 0.42))
        p.cyl("camp_iron", 0.095, 0.065, 0.09, segs=8 if lod == 0 else 6, loc=(l2_cx, cy_mid - 0.05, base_z + lock_h - 0.14), rgb=(0.04, 0.0, 0.42))
        p.cyl("camp_lamp", 0.058, 0.048, 0.12, segs=8 if lod == 0 else 6, loc=(l2_cx, cy_mid - 0.05, base_z + lock_h - 0.22), rgb=(0.0, 0.0, 0.0))

    # Pipe lean-to shelter frame (4 steel pipe posts buried to -0.30, purlins, diagonal braces).
    roof_w = 7.0
    roof_d = 1.68
    z_rf = 3.85
    z_rb = 3.36
    post_xs = (-3.28, 3.28)
    for px in post_xs:
        for py, top_z in ((-0.74, z_rf), (0.68, z_rb)):
            h_p = top_z + 0.30
            p.cyl("camp_iron", 0.062, 0.062, h_p, segs=8 if lod == 0 else 6,
                  loc=(px, py, -0.30 + h_p * 0.5), rgb=(0.24, 0.0, 0.48))
        # Side roof rafter
        p.beam("camp_iron", (px, -0.78, z_rf - 0.04), (px, 0.72, z_rb - 0.04), 0.085, 0.085, rgb=(0.18, 0.0, 0.46))
        # Diagonal knee brace
        p.beam("camp_iron", (px, -0.74, z_rf - 0.65), (px, -0.22, z_rf - 0.16), 0.055, 0.055, rgb=(0.14, 0.0, 0.48))
    # Front and back horizontal roof purlins
    p.beam("camp_iron", (-3.42, -0.68, z_rf - 0.04), (3.42, -0.68, z_rf - 0.04), 0.075, 0.075, rgb=(0.16, 0.0, 0.48))
    p.beam("camp_iron", (-3.42, 0.62, z_rb - 0.04), (3.42, 0.62, z_rb - 0.04), 0.075, 0.075, rgb=(0.16, 0.0, 0.48))

    # Sloped corrugated tin roof sheet!
    _add_corrugated_roof(p, roof_w, roof_d, z_rf + 0.03, z_rb + 0.03, waves=22 if lod == 0 else 12, lod=lod)

    p.paint_fn(lambda co, n, slot, cur: (
        max(cur[0], max(0.0, min(1.0, (0.42 - co.z) / 0.45)) * 0.80),
        cur[1],
        cur[2],
    ))
    root = p.to_object(origin=(0.0, 0.0, 0.0))

    # Six hinged door nodes (doors 2 and 5 are dented; door 2 stands slightly ajar to invite look!).
    for idx in range(6):
        cx = -bank_w * 0.5 + (idx + 0.5) * bay_w
        dented = idx in (1, 4)
        dp, h_orig = _build_locker_door(f"door_{idx + 1:02d}", cx, front_y - 0.018, base_z + 0.14, bay_w - 0.04, lock_h - 0.18, dented, lod)
        d_obj = dp.to_object(origin=h_orig, parent=root)
        if idx == 1:
            # Slightly cracked open so player spots glove & lamp inside locker 2.
            d_obj.rotation_euler = (0.0, 0.0, -0.52)

    # Required empties
    pk.add_empty("interact", loc=(0.0, front_y - 2.40, 1.35), rot=(0.0, 0.0, 0.0), parent=root)
    pk.add_empty("lamp", loc=(l2_cx, cy_mid - 0.05, base_z + lock_h - 0.25), rot=(-math.pi * 0.5, 0.0, 0.0), parent=root)
    for idx in range(6):
        cx = -bank_w * 0.5 + (idx + 0.5) * bay_w
        pk.add_empty(f"paint_{idx + 1:02d}", loc=(cx, front_y - 0.06, base_z + 1.85), rot=(0.0, 0.0, 0.0), parent=root)

    if lod == 0:
        pk.add_colonly_box("lockers-colonly", (bank_w + 0.2, lock_d + 0.2, lock_h + 0.2),
                           loc=(0.0, cy_mid, base_z + lock_h * 0.5), parent=root)
    return root


def build_lockers_turntable(lod=0):
    """Part 13: Mine cart turning plate (3.2 x 0.35 x 3.2), node `plate` turns."""
    pk.reset_scene()
    base = pk.CampPart("lockers_turntable")
    segs = 28 if lod == 0 else (16 if lod == 1 else 10)
    # Recessed concrete curb ring buried to -0.25 m.
    base.ring("camp_concrete", 1.38, 1.62, 0.42, segs=segs, loc=(0.0, 0.0, 0.01), rgb=(0.76, 0.0, 0.16))
    base.cyl("camp_iron", 1.40, 1.40, 0.26, segs=segs, loc=(0.0, 0.0, 0.05), rgb=(0.65, 0.0, 0.48))
    # Fixed indexing lock dog & pin housing on front curb
    base.box("camp_iron", (0.28, 0.22, 0.16), loc=(0.0, -1.52, 0.22), rgb=(0.35, 0.0, 0.52))
    root = base.to_object(origin=(0.0, 0.0, 0.0))

    # Turning steel plate node (`plate`), origin at center so rotation.y spins cleanly! (3 mats: concrete, iron, worn)
    pl = pk.CampPart("plate")
    pl.cyl("camp_iron", 1.34, 1.34, 0.14, segs=segs, loc=(0.0, 0.0, 0.24), rgb=(0.18, 0.0, 0.36))
    # Outer bright steel rolling lip
    pl.ring("camp_worn", 1.24, 1.35, 0.05, segs=segs, loc=(0.0, 0.0, 0.32), rgb=(0.05, 0.0, 0.10))
    # Recessed crossed mine-cart rail guides bolted flat across the turntable top.
    for rot_z in (0.0, math.pi * 0.5):
        for off in (-0.54, 0.54):
            cx = -math.sin(rot_z) * off
            cy = math.cos(rot_z) * off
            pl.box("camp_worn", (2.48, 0.11, 0.048), loc=(cx, cy, 0.326), rot=(0.0, 0.0, rot_z), rgb=(0.04, 0.0, 0.12))
    # Center bearing pivot cap
    pl.cyl("camp_iron", 0.18, 0.16, 0.05, segs=12 if lod == 0 else 6, loc=(0.0, 0.0, 0.33), rgb=(0.08, 0.0, 0.42))
    if lod == 0:
        for k in range(12):
            a = k * (2.0 * math.pi / 12.0)
            pl.rivet("camp_iron", (math.cos(a) * 1.15, math.sin(a) * 1.15, 0.315), (0.0, 0.0, 1.0), r=0.022, h=0.014, segs=5, rgb=(0.10, 0.0, 0.55))
    pl.to_object(origin=(0.0, 0.0, 0.0), parent=root)

    if lod == 0:
        pk.add_colonly_cyl("lockers_turntable-colonly", 1.60, 0.35, loc=(0.0, 0.0, 0.175), segs=12, parent=root)
    return root


def _export_lods(name, fn, out_dir):
    for lod, suf in ((0, ""), (1, "_lod1"), (2, "_lod2")):
        root = fn(lod)
        path = os.path.join(out_dir, f"{name}{suf}.glb")
        pk.export_camp_glb(root, path)
        pk.check_glb_color_attrs(path)


def main():
    out_dir, _ = pk.parse_out_dir(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    _export_lods("lockers", build_lockers, out_dir)
    _export_lods("lockers_turntable", build_lockers_turntable, out_dir)


if __name__ == "__main__":
    main()
