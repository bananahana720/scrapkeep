"""World 2 (the Dig) crew machines — drill steel, square timber, chain, carbide lamps,
ore dust, ochre and black grease. No teal, no concrete, no red outside the warning lamp.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4


def _wheel(part, cx, cy, cz, r=0.38, width=0.16, spokes=6, segs=16):
    """Flanged oiled-iron mine-rail wheel with weathered-bone outer rim for dark readability."""
    segs = 10 if kit.COARSE else segs
    ax = (1, 0, 0)
    part.disc((cx, cy, cz), ax, r, width, segs, "painted", "cream", bore=r * 0.72)
    flange_x = cx - width * 0.42 if cx > 0 else cx + width * 0.42
    part.disc((flange_x, cy, cz), ax, r + 0.06, 0.04, segs, "cast", bore=r * 0.78)
    part.disc((cx, cy, cz), ax, r * 0.25, width * 1.15, max(8, segs - 4), "cast")
    part.disc((cx + (0.09 if cx > 0 else -0.09), cy, cz), ax, r * 0.11, 0.06, 8, "brass")
    for i in range(spokes):
        a = math.tau * i / spokes
        part.beam((cx, cy, cz), (cx, cy + math.cos(a) * r * 0.78, cz + math.sin(a) * r * 0.78),
                  0.065, 0.075, "cast", ch=0.0)


def _auger(part, origin, r_base=0.58, r_tip=0.09, length=2.95, turns=3.2, flights=2):
    """Solid conical twin-flight steel boring screw pointing along +Y."""
    ox, oy, oz = origin
    part.lathe([(0.0, r_base * 0.38), (length * 0.85, r_tip * 0.95), (length, 0.0)],
               origin, (ox, oy + 1.0, oz), 10 if kit.COARSE else 14, "cast")
    steps = 18 if kit.COARSE else 30
    thick = 0.115
    for f in range(flights):
        off = f * math.tau / flights
        for i in range(steps):
            t0 = i / steps
            t1 = (i + 1) / steps
            a0 = off + t0 * turns * math.tau
            a1 = off + t1 * turns * math.tau
            y0, y1 = oy + t0 * length, oy + t1 * length
            ro0 = r_base * (1.0 - t0) + r_tip * t0
            ro1 = r_base * (1.0 - t1) + r_tip * t1
            ri0 = ro0 * 0.32
            ri1 = ro1 * 0.32
            p0 = Vector((ox + math.cos(a0) * ro0, y0, oz + math.sin(a0) * ro0))
            p1 = Vector((ox + math.cos(a1) * ro1, y1, oz + math.sin(a1) * ro1))
            pi0 = Vector((ox + math.cos(a0) * ri0, y0, oz + math.sin(a0) * ri0))
            pi1 = Vector((ox + math.cos(a1) * ri1, y1, oz + math.sin(a1) * ri1))
            dy = Vector((0.0, thick * 0.5, 0.0))
            # Compute faces with guaranteed outward normals (safe under backface culling)
            def _quad(a, b, c, d, inside_pt, mat, w):
                n = (b - a).cross(c - a)
                if n.dot(((a + b + c + d) * 0.25) - inside_pt) < 0:
                    a, b, c, d = a, d, c, b
                part.face([a, b, c, d], mat, 0, [w] * 4)

            center_pt = (pi0 + p0 + p1 + pi1) * 0.25
            _quad(pi0 + dy, p0 + dy, p1 + dy, pi1 + dy, center_pt, "steel", 0.85)
            _quad(pi1 - dy, p1 - dy, p0 - dy, pi0 - dy, center_pt, "cast", 0.35)
            _quad(p0 + dy, p0 - dy, p1 - dy, p1 + dy, center_pt, "steel", 1.0)
            _quad(pi0 - dy, pi0 + dy, pi1 + dy, pi1 - dy, center_pt, "cast", 0.2)
            if i == 0:
                _quad(pi0 + dy, pi0 - dy, p0 - dy, p0 + dy, center_pt, "cast", 0.3)
            if i == steps - 1:
                _quad(p1 + dy, p1 - dy, pi1 - dy, pi1 + dy, center_pt, "steel", 0.9)


def drill_crew():
    """Rail-mounted mining drill carriage: flanged wheels, rear ochre air tank,
    broad timber-and-iron ore shield, and an oversized conical auger reaching the 3 m strike ring."""
    m = Machine("drill_crew")
    b = m.part("DrillBody", (0, -0.1, 0.45))

    # Heavy cast chassis frame rails + cross beams on skids
    for s in (-1, 1):
        b.beam((s * 0.78, -1.28, 0.44), (s * 0.78, 1.08, 0.44), 0.16, 0.18, "cast", ch=0.0)
        for fy in (-1.30, 1.08):
            b.box((0.24, 0.12, 0.22), (s * 0.78, fy, 0.36), mat="painted", paint="slate", ch=0.015)
    for y in (-1.18, -0.45, 0.35, 0.98):
        b.beam((-0.82, y, 0.44), (0.82, y, 0.44), 0.14, 0.14, "cast", ch=0.0)
    b.box((1.62, 2.02, 0.20), (0, -0.12, 0.58), mat="cast", ch=0.02)

    # Rear oiled-iron compressed-air tank with riveted straps, cream badge, brass dome, & exhaust stack
    b.lathe([(0.0, 0.0), (0.0, 0.42), (0.14, 0.54), (1.36, 0.54), (1.50, 0.42), (1.50, 0.0)],
            (-0.75, -0.78, 1.18), (0.75, -0.78, 1.18), 12 if kit.COARSE else 20, "painted", "slate")
    for sx in (-0.42, 0.42):
        b.disc((sx, -0.78, 1.18), (1, 0, 0), 0.565, 0.08, 12 if kit.COARSE else 18, "cast", bore=0.51)
        b.box((0.18, 0.72, 0.26), (sx, -0.78, 0.72), mat="cast", ch=0.015)
    b.box((0.92, 0.08, 0.32), (0, -1.29, 1.18), mat="painted", paint="cream", ch=0.01)
    b.number((0, -1.332, 1.18), (0, -1, 0), 0.26)
    b.lathe([(0.0, 0.09), (0.18, 0.09), (0.20, 0.14), (0.28, 0.14), (0.30, 0.08)],
            (0.42, -0.78, 1.68), None, 10, "brass")
    b.lathe([(0.0, 0.07), (0.62, 0.07), (0.62, 0.105), (0.74, 0.105), (0.74, 0.055)],
            (-0.48, -0.92, 1.62), None, 10, "rust")
    m.socket("Exhaust", (-0.48, -0.92, 2.38), "DrillBody", (0, 0, 1))
    b.tube([(0.10, -0.35, 1.48), (0.28, -0.05, 1.56), (0.32, 0.32, 1.38)],
           0.055, 8, "rubber", steps=3)

    # Drill drive gearbox & guide rails bridging chassis to shield
    b.box((0.98, 1.12, 0.76), (0, 0.36, 1.02), mat="cast", ch=0.03)
    b.box((0.76, 0.05, 0.26), (0, -0.22, 1.02), mat="painted", paint="slate", ch=0.01)
    for s in (-1, 1):
        b.rod((s * 0.62, 0.50, 1.02), (s * 0.62, 1.98, 1.02), 0.07, 8, "steel")
        b.beam((s * 0.62, 0.90, 0.50), (s * 0.62, 1.32, 1.02), 0.09, 0.09, "cast", ch=0.0)
        b.number((s * 0.86, 0.36, 1.02), (s, 0, 0), 0.28)
    b.grease((0, 0.92, 1.02), 0.65)
    b.grease((0, -0.78, 0.65), 0.55)

    # Four flanged rail wheels (rolling axles)
    w_pos = {
        "WheelFL": (-0.96, 0.68, 0.38),
        "WheelFR": (0.96, 0.68, 0.38),
        "WheelRL": (-0.96, -0.82, 0.38),
        "WheelRR": (0.96, -0.82, 0.38),
    }
    for name, (wx, wy, wz) in w_pos.items():
        wp = m.part(name, (wx, wy, wz), "DrillBody")
        _wheel(wp, wx, wy, wz, r=0.38, width=0.16, spokes=6)
        m.roll(name, 0.38)
        b.rod((-0.94, wy, wz), (0.94, wy, wz), 0.065, 8, "cast")

    # Carbide lamp shoulder post & lamp aimed forward down the auger axis (reads in dark Sinkhole)
    b.beam((0.76, 0.42, 1.32), (0.76, 0.72, 2.48), 0.10, 0.10, "cast", ch=0.0)
    b.beam((0.76, 0.72, 2.48), (0.76, 0.92, 2.58), 0.09, 0.09, "cast", ch=0.0)
    m.lamp("DrillBody", (0.76, 1.02, 2.66), (0, 1, -0.14), 1.15, (0.76, 0.88, 2.54))

    # Removable front ore shield (timber planks strapped with cast iron & ochre brow)
    pl = m.part("DrillPlate", (0, 0.62, 1.32), "DrillBody")
    with pl.on(mat4((0, 0.62, 1.32), (-14, 0, 0))):
        for px in (-0.92, -0.46, 0.0, 0.46, 0.92):
            ph = 1.16 if abs(px) > 0.7 else 1.56
            pl.box((0.43, 0.16, ph), (px, 0, 0.08 if abs(px) <= 0.7 else -0.12), mat="timber", ch=0.018)
        for pz in (-0.42, 0.34):
            pl.box((2.32, 0.22, 0.16), (0, 0, pz), mat="cast", ch=0.012)
        pl.box((1.62, 0.24, 0.24), (0, 0, 0.78), mat="painted", paint="slate", ch=0.018)
        pl.box((1.72, 0.56, 0.14), (0, 0.20, 0.94), (24, 0, 0), "cast", ch=0.014)
        pl.box((0.68, 0.04, 0.34), (0, 0.115, 0.56), mat="painted", paint="cream", ch=0.008)
        pl.number((0, 0.142, 0.56), (0, 1, 0), 0.28)
        if not kit.COARSE:
            for pz in (-0.42, 0.34):
                pl.rivets([(-0.92 + i * 0.46, 0.12, pz) for i in range(5)], (0, 1, 0), 0.032, "steel")
    pl.beam((-0.68, 0.38, 1.02), (-0.68, 0.62, 1.02), 0.12, 0.12, "cast", ch=0.0)
    pl.beam((0.68, 0.38, 1.02), (0.68, 0.62, 1.02), 0.12, 0.12, "cast", ch=0.0)

    # Oversized forward conical spiral auger bit (tip reaches ~y=4.2 -> inside 3 m ground mark on strike)
    bit = m.part("DrillBit", (0, 1.05, 1.02), "DrillBody")
    bit.disc((0, 1.02, 1.02), (0, 1, 0), 0.58, 0.26, 12 if kit.COARSE else 18, "cast")
    bit.disc((0, 1.18, 1.02), (0, 1, 0), 0.46, 0.16, 12 if kit.COARSE else 16, "painted", "slate")
    _auger(bit, (0, 1.24, 1.02), r_base=0.60, r_tip=0.08, length=2.95, turns=3.2, flights=2)
    m.socket("bit_tip", (0, 4.19, 1.02), "DrillBit", (0, 1, 0))
    m.socket("plate_attach", (0, 0.62, 1.32), "DrillPlate", (0, 1, 0))

    m.breaks = [
        ["Part_Tank", "DrillBody", 1.8],
        ["Part_Drill", "DrillBit", 1.2],
        ["Part_Shield", "DrillPlate", 0.9],
        ["Part_WheelL", "WheelFL", 0.35],
        ["Part_WheelR", "WheelRR", 0.35],
    ]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Drill"]

    m.crest("DrillBody", (0, -1.20, 1.74), [w for s in (-1, 1) for w in ([(s * 0.22, -1.00, 1.64), (s * 0.20, -1.02, 1.69)], [(s * 0.22, -1.27, 1.36), (s * 0.20, -1.38, 1.68)])])
    m.pose("rest")
    m.pose("notice", DrillBody=((0, 0, 0.06), (5, 0, 0)), DrillBit=((0, 0.04, 0), (0, 22, 0)))
    # Windup: whole carriage rears back ~22 deg onto rear wheels (z +0.27 keeps rear tread on z=0),
    # auger pulled back and aimed clearly upward (+26 deg total).
    m.pose("windup",
           DrillBody=((0, -0.28, 0.27), (22, 0, 0)),
           DrillBit=((0, -0.45, 0.0), (4, 180, 0)),
           DrillPlate=((0, -0.06, 0.04), (4, 0, 0)))
    # Strike: slams level and thrusts the auger out by ~1.05 m (over a third of its 2.95 m length).
    m.pose("strike",
           DrillBody=((0, 0.45, -0.02), (0, 0, 0)),
           DrillBit=((0, 1.05, 0.0), (0, 620, 0)),
           DrillPlate=((0, 0.08, -0.02), (-3, 0, 0)))
    # Spent (helpless opening): nose dips slightly, auger tip rests cleanly on the ground (-16 deg total,
    # zero floor penetration), and the timber shield swings wide aside to expose the bare carriage.
    m.pose("spent",
           DrillBody=((0, 0.12, 0.0), (-6, 0, 0)),
           DrillBit=((0, 0.10, 0.04), (-10, 700, 0)),
           DrillPlate=((0.62, 0.22, -0.06), (-6, 18, -52)))
    m.pose("work", DrillBit=((0, 0.12, 0), (0, 90, 0)))
    m.pose("off", DrillBody=((0, -0.06, -0.04), (-2, 0, 0)), DrillBit=((0, -0.10, 0), (0, 0, 0)))
    m.pose("crouch", DrillBody=((0, 0, -0.16), (6, 0, 0)))
    m.pose("stumble", DrillBody=((0, -0.14, 0.06), (-12, 8, 6)), DrillPlate=((0, 0.06, 0.04), (10, -10, 0)))
    m.pose("wave", DrillBody=((0, 0, 0.06), (-6, 0, 0)), DrillBit=((0, 0.08, 0), (0, 45, 0)))
    m.pose("brace", DrillBody=((0, -0.12, -0.10), (-6, 0, 0)))
    m.pose("hang", DrillBody=((0, 0, 0.0), (24, 0, 0)), DrillBit=((0, 0, -0.06), (12, 0, 0)))
    m.pose("gather", DrillBody=((0, -0.18, -0.08), (-5, 0, 0)), DrillBit=((0, -0.20, 0), (0, 90, 0)))
    m.pose("release", DrillBody=((0, 0.24, 0.0), (5, 0, 0)), DrillBit=((0, 0.30, 0), (0, 280, 0)))
    m.pose("lean", DrillBody=((0.10, 0, 0), (0, 12, 0)))
    m.pose("hop", DrillBody=((0, 0, 0.20), (-8, 0, 0)))
    m.pose("open", DrillBody=((0, 0.05, 0.02), (-4, 0, 0)), DrillPlate=((0, 0.14, 0.05), (18, 0, 0)))
    m.pose("dragged", DrillBody=((0, -0.12, 0.12), (26, 0, 0)), DrillBit=((0, 0.18, 0), (0, 0, 0)))
    return m


def _carbide_lamp_head(part, pos, aim=(0, 1, -0.2), scale=1.0, shutters=False):
    """Hooded carbide cap-lamp head (non-emissive brass/cast housing + warm glass lens)."""
    px, py, pz = pos
    q = Vector((0, 0, 1)).rotation_difference(Vector(aim).normalized()).to_matrix().to_4x4()
    with part.on(Matrix.Translation((px, py, pz)) @ q):
        part.lathe([(0.0, 0.0), (0.0, 0.16 * scale), (0.14 * scale, 0.21 * scale),
                    (0.28 * scale, 0.24 * scale), (0.44 * scale, 0.36 * scale), (0.46 * scale, 0.32 * scale)],
                   (0, 0, -0.18 * scale), (0, 0, 0.32 * scale), 10 if kit.COARSE else 14, "cast")
        part.disc((0, 0, -0.10 * scale), (0, 0, 1), 0.20 * scale, 0.10 * scale, 10, "brass")
        part.disc((0, 0, 0.13 * scale), (0, 0, 1), 0.22 * scale, 0.08 * scale, 10, "glass", 0)
        part.tube([(0, 0.18 * scale, -0.10 * scale), (0, 0.34 * scale, 0.0 * scale), (0, 0.22 * scale, 0.14 * scale)],
                  0.032 * scale, 6, "brass", steps=2)
        if shutters:
            for s in (-1, 1):
                part.box((0.06 * scale, 0.42 * scale, 0.44 * scale),
                         (s * 0.24 * scale, 0, 0.26 * scale), (0, s * 18, 0), "painted", "ochre", ch=0.01)


def burrower():
    """Vertical Archimedes corkscrew erupting from a heavy bolted iron borehole collar.
    The earth hump is drawn separately while travelling underground so it never flies as a loose part."""
    m = Machine("burrower")
    mk = m.part("BurrowMarker", (0, 0, 0.16))
    segs = 12 if kit.COARSE else 20
    # Solid cast-iron borehole collar seated flush at z=0.0 (no baked earth disc on Part_Collar).
    mk.disc((0, 0, 0.19), (0, 0, 1), 1.40, 0.38, segs, "cast", bore=1.06)
    # Visible cast hinge brackets welded onto the iron collar + hinged steel clamp jaws pivoted EXACTLY at the hinge pin!
    for side, s in (("L", -1), ("R", 1)):
        hx = s * 1.24
        for hy in (-0.40, 0.40):
            mk.box((0.28, 0.28, 0.24), (hx, hy, 0.38), mat="cast", ch=0.02)
            mk.rod((hx, hy - 0.18, 0.42), (hx, hy + 0.18, 0.42), 0.055, 8, "steel")
        jt = m.part(f"BurrowTeeth{side}", (hx, 0.0, 0.42), "BurrowMarker")
        for hy in (-0.40, 0.40):
            jt.disc((hx, hy, 0.42), (0, 1, 0), 0.11, 0.18, 10, "cast")
            jt.beam((hx, hy, 0.42), (s * 1.56, hy, 0.94), 0.22, 0.14, "steel", ch=0.0)
            jt.box((0.26, 0.18, 0.14), (s * 1.56, hy, 0.94), (0, s * 28, 0), "cast", ch=0.02)
    mk.disc((0, 0, 0.38), (0, 0, 1), 1.32, 0.08, segs, "painted", "slate", bore=1.06)
    mk.box((0.36, 0.16, 0.28), (0, -1.35, 0.20), mat="cast", ch=0.01)
    mk.number((0, -1.435, 0.20), (0, -1, 0), 0.24)
    mk.grease((0, 0, 0.44), 0.9)

    # Telescoping steel inner shaft anchored inside the collar (rest low = 0.02 so collider seats flush on z=0).
    shf = m.part("BurrowShaft", (0, 0, 0.45), "BurrowMarker")
    shf.rod((0, 0, 0.02), (0, 0, 0.98), 0.30, 12 if kit.COARSE else 16, "steel")

    hull = m.part("BurrowHull", (0, 0, 0.45), "BurrowMarker")
    # Upper shaft sleeve seated at z=0.02 at rest; pairs with BurrowShaft so strike stays plugged inside collar!
    hull.rod((0, 0, 0.02), (0, 0, 0.65), 0.36, 12 if kit.COARSE else 16, "steel")
    hull.lathe([(0.0, 1.04), (0.58, 0.92), (0.72, 0.74)], (0, 0, 0.36), None, 12 if kit.COARSE else 18, "cast")
    hull.disc((0, 0, 0.72), (0, 0, 1), 0.98, 0.18, 12 if kit.COARSE else 16, "painted", "slate", bore=0.66)
    for s in (-1, 1):
        hull.box((0.62, 0.16, 0.76), (s * 1.08, 0.12, 0.88), (0, s * 22, s * -15), "painted", "slate", ch=0.02)
    # Conical twin-flight vertical Archimedes screw pointing upward (+Z, slight forward lean)
    with hull.on(mat4((0, 0, 0.74), (82, 0, 0))):
        _auger(hull, (0, 0, 0), r_base=0.92, r_tip=0.12, length=2.55, turns=2.8, flights=2)
    # Stiff side bail mast bracketed solidly into BurrowHull + carbide lamp peeking clear of screw
    hull.beam((0.56, 0.42, 0.54), (1.10, 0.56, 0.54), 0.12, 0.12, "cast", ch=0.0)
    hull.rod((1.10, 0.56, 0.46), (1.14, 0.84, 2.02), 0.075, 8, "cast")
    hull.beam((1.14, 0.84, 2.02), (0.86, 1.06, 2.12), 0.09, 0.09, "cast", ch=0.0)
    m.lamp("BurrowHull", (0.86, 1.18, 2.16), (0.15, 1, -0.18), 1.08, (0.86, 1.02, 2.10))
    m.socket("Exhaust", (-0.75, -0.55, 0.92), "BurrowHull", (-0.3, -0.3, 1))
    m.socket("marker_center", (0, 0, 0.0), "BurrowMarker")

    # Biggest piece first for shell_break parts handling (4 named pieces).
    m.breaks = [
        ["Part_Collar", "BurrowMarker", 1.8],
        ["Part_Screw", "BurrowHull", 1.4],
        ["Part_TeethL", "BurrowTeethL", 0.5],
        ["Part_TeethR", "BurrowTeethR", 0.5],
    ]
    m.rolling, m.tools = [], ["Part_Screw"]
    # On the collar, which stays where it is while the screw turns, and so far out in front of it, across from the
    # lamp, that neither the screw nor the head comes through it in any pose or on the way from one to another.
    m.crest("BurrowMarker", (-0.80, 2.30, 0.50), [[(-0.87, 0.96, 0.40), (-1.00, 2.16, 0.44)], [(-0.45, 1.20, 0.40), (-0.60, 2.16, 0.44)],
        [(-0.87, 1.07, 0.12), (-1.00, 2.49, 0.44)], [(-0.45, 1.34, 0.12), (-0.60, 2.49, 0.44)]])
    m.pose("rest")
    m.pose("notice", BurrowHull=((0, 0, 0.20), (0, 0, 32)))
    m.pose("windup",
           BurrowShaft=((0, 0, -0.35), (0, 0, 0)),
           BurrowHull=((0, 0, -0.78), (0, 0, -90)),
           BurrowTeethL=((0, 0, 0), (0, 26, 0)),
           BurrowTeethR=((0, 0, 0), (0, -26, 0)))
    # Strike: erupts way UP on its telescoping steel shaft (zero air gap above collar!)
    m.pose("strike",
           BurrowShaft=((0, 0, 0.28), (0, 0, 0)),
           BurrowHull=((0, 0.18, 0.85), (-14, 0, 210)))
    # Spent (helpless opening): slumped far sideways (-38 deg) stuck crooked in the rim
    m.pose("spent", BurrowHull=((0.42, 0.16, 0.18), (-10, 38, 260)))
    m.pose("work", BurrowHull=((0, 0, 0.10), (0, 0, 120)))
    m.pose("off", BurrowHull=((0, 0, -0.95), (0, 0, 0)))
    m.pose("crouch", BurrowHull=((0, 0, -0.70), (0, 0, 0)))
    m.pose("stumble", BurrowHull=((0.28, 0, 0.35), (14, 24, 40)))
    m.pose("wave", BurrowHull=((0, 0, 0.45), (-8, 0, 90)))
    m.pose("brace", BurrowHull=((0, 0, -0.42), (0, 0, 0)))
    m.pose("hang", BurrowHull=((0, 0, 0.20), (-14, 0, 0)))
    m.pose("gather", BurrowHull=((0, 0, -0.58), (0, 0, -40)))
    m.pose("release", BurrowHull=((0, 0.18, 0.92), (-14, 0, 160)))
    m.pose("lean", BurrowHull=((0.14, 0, 0.10), (0, 18, 0)))
    m.pose("hop", BurrowHull=((0, 0, 0.95), (0, 0, 60)))
    m.pose("open", BurrowHull=((0, 0, 0.50), (12, 0, 0)))
    m.pose("dragged", BurrowHull=((0, -0.15, 0.22), (-36, 0, 0)))
    return m


def lamp_swarm():
    """Tripod carbide gas-generator tank with a crooked 3-arm charging chandelier.
    Three separate hooded carbide lamp heads (`Lamp0..2`) swing wide/scatter cleanly so the bare stand looks foolish."""
    m = Machine("lamp_swarm")
    st = m.part("LampStand", (0, 0, 0.9))
    for i in range(3):
        a = math.tau * i / 3 + math.pi / 6
        fx, fy = math.cos(a) * 0.98, math.sin(a) * 0.98
        st.beam((fx, fy, 0.08), (0, 0, 1.15), 0.11, 0.11, "cast", ch=0.0)
        st.disc((fx, fy, 0.05), (0, 0, 1), 0.20, 0.10, 10, "steel")
    # Central dull rust-brown carbide gas generator tank + brass manifold cap (never competes with orange ball)
    st.lathe([(0, 0), (0, 0.40), (0.08, 0.44), (0.90, 0.44), (0.98, 0.38), (0.98, 0)],
             (0, 0, 0.88), None, 12 if kit.COARSE else 18, "rust")
    st.disc((0, 0, 1.88), (0, 0, 1), 0.48, 0.14, 14, "cast")
    st.number((0, -0.43, 1.32), (0, -1, 0), 0.30)
    st.rod((0, 0, 1.88), (0, 0, 3.42), 0.085, 10, "cast")
    st.disc((0, 0, 3.42), (0, 0, 1), 0.22, 0.24, 12, "brass")
    m.socket("Exhaust", (0, 0, 3.60), "LampStand", (0, 0, 1))
    m.lamp("LampStand", (0, 0.24, 3.56), (0, 1, -0.15), 0.78, (0, 0.0, 3.42))

    # Three pivoted arms hinged at the apex hub — each lamp hangs directly ON its arm hook/chain
    # so zero lamps float in ANY pose (rest, windup, strike, spent)!
    heights = (2.25, 2.55, 2.12)
    for i in range(3):
        a = math.tau * i / 3 + math.radians(20)
        dx, dy = math.cos(a), math.sin(a)
        arm = m.part(f"LampArm{i}", (0, 0, 3.35), "LampStand")
        mid = (dx * 0.72, dy * 0.72, heights[i] + 0.95)
        tip = (dx * 1.32, dy * 1.32, heights[i] + 0.58)
        arm.beam((0, 0, 3.35), mid, 0.08, 0.08, "cast", ch=0.0)
        arm.beam(mid, tip, 0.072, 0.072, "cast", ch=0.0)
        # Solid hanging hook rod dropping straight from tip to lamp top collar
        arm.rod(tip, (tip[0], tip[1], heights[i] + 0.16), 0.04, 6, "rust")
        lp = m.part(f"Lamp{i}", (dx * 1.32, dy * 1.32, heights[i]), f"LampArm{i}")
        _carbide_lamp_head(lp, (dx * 1.32, dy * 1.32, heights[i]), (dx, dy, -0.22), 1.22, shutters=True)
        # Solid top hanger lug directly under arm hook rod so connection holds cleanly at every angle
        lp.rod((dx * 1.32, dy * 1.32, heights[i]), (dx * 1.32, dy * 1.32, heights[i] + 0.24), 0.055, 6, "cast")
        # Flexible dark rubber power/gas hose drooping neatly from central manifold to arm mid-point
        arm.tube([(dx * 0.12, dy * 0.12, 3.22), (dx * 0.55, dy * 0.55, heights[i] + 0.55), (dx * 1.12, dy * 1.12, heights[i] + 0.35)],
                 0.032, 6, "rubber", steps=2)

    m.breaks = [
        ["Part_Stand", "LampStand", 1.5],
        ["Part_Lamp0", "LampArm0", 0.6],
        ["Part_Lamp1", "LampArm1", 0.6],
        ["Part_Lamp2", "LampArm2", 0.6],
    ]
    m.rolling, m.tools = [], ["Part_Lamp0", "Part_Lamp1", "Part_Lamp2"]
    m.crest("LampStand", (0, -0.30, 3.86), [[(0, -0.08, 3.50), (0, -0.20, 3.80)], [(0, -0.12, 3.12), (0, -0.40, 3.45), (0, -0.46, 3.80)]])
    m.pose("rest")
    m.pose("notice", LampStand=((0, 0, 0), (0, 0, 24)))
    # Windup: all three arms swing straight UP high overhead like raised flare lanterns (zero air gap!)
    m.pose("windup",
           LampStand=((0, 0, 0), (0, 0, 90)),
           LampArm0=((0, 0, 0), (0, -48, 0)),
           LampArm1=((0, 0, 0), (42, 26, 0)),
           LampArm2=((0, 0, 0), (-42, 26, 0)),
           Lamp0=((0, 0, 0), (0, 48, 0)),
           Lamp1=((0, 0, 0), (-42, -26, 0)),
           Lamp2=((0, 0, 0), (42, -26, 0)))
    # Strike: arms fling WIDE outward on a horizontal ring (lamps hang on visible arms & hoses!)
    m.pose("strike",
           LampStand=((0, 0, -0.04), (0, 0, 220)),
           LampArm0=((0, 0, 0), (0, -24, 0)),
           LampArm1=((0, 0, 0), (22, 14, 0)),
           LampArm2=((0, 0, 0), (-22, 14, 0)),
           Lamp0=((0, 0, 0), (0, 24, 0)),
           Lamp1=((0, 0, 0), (-22, -14, 0)),
           Lamp2=((0, 0, 0), (22, -14, 0)))
    # Spent (helpless opening): stand slumps crooked (-22 deg), arms droop dead low (cables & hooks stay attached!)
    m.pose("spent",
           LampStand=((0.22, 0, -0.10), (-14, 22, 260)),
           LampArm0=((0, 0, 0), (0, 32, 0)),
           LampArm1=((0, 0, 0), (-28, -16, 0)),
           LampArm2=((0, 0, 0), (28, -16, 0)))
    m.pose("work", LampStand=((0, 0, 0), (0, 0, 60)))
    m.pose("off", LampStand=((0, 0, -0.08), (-12, 14, 0)))
    m.pose("crouch", LampStand=((0, 0, -0.18), (0, 0, 0)))
    m.pose("stumble", LampStand=((0, -0.10, 0.04), (16, 18, 0)))
    m.pose("wave", LampStand=((0, 0, 0.14), (8, 0, 40)))
    m.pose("brace", LampStand=((0, 0, -0.12), (8, 0, 0)))
    m.pose("hang", LampStand=((0, 0, 0), (-18, 0, 0)))
    m.pose("gather", LampStand=((0, 0, -0.12), (0, 0, -30)))
    m.pose("release", LampStand=((0, 0, 0.10), (-8, 0, 80)))
    m.pose("lean", LampStand=((0.10, 0, 0), (0, 14, 0)))
    m.pose("hop", LampStand=((0, 0, 0.28), (8, 0, 0)))
    m.pose("open", LampStand=((0, 0, 0.08), (10, 0, 0)))
    m.pose("dragged", LampStand=((0, -0.12, 0.14), (-28, 0, 0)))
    return m


def prop_crew():
    """Squat threaded mine screw-jack carrying a huge, slightly sagging square-timber roof crib.
    `PropCanopy` is detachable (`load`) so after the drop the jack stands bare with nothing on its head."""
    m = Machine("prop_crew")
    b = m.part("PropBody", (0, 0, 0.4))
    for side, s in (("L", -1), ("R", 1)):
        sk = m.part(f"PropSkid{side}", (s * 1.05, 0, 0.16), "PropBody")
        sk.box((0.36, 2.15, 0.20), (s * 1.05, 0, 0.10), mat="cast", ch=0.03)
        sk.box((0.32, 0.36, 0.12), (s * 1.05, 0.92, 0.22), mat="painted", paint="ochre", ch=0.015)
        b.beam((s * 0.96, 0, 0.40), (s * 0.36, 0, 1.62), 0.18, 0.20, "timber", ch=0.0)
        b.box((0.26, 0.26, 0.14), (s * 0.88, 0, 0.46), mat="cast", ch=0.01)
    b.box((2.04, 1.48, 0.34), (0, 0, 0.36), mat="cast", ch=0.03)
    b.number((0, -0.75, 0.36), (0, -1, 0), 0.30)
    b.number((0, 0.75, 0.36), (0, 1, 0), 0.30)
    b.grease((0, 0, 1.25), 0.65)

    # Central threaded screw-jack prop column (`PropShore` — stands bare after roof drops!)
    sh = m.part("PropShore", (0, 0, 0.52), "PropBody")
    # Bright steel threaded inner screw shaft (starts at z=+0.06 so it never pokes below skids at rest,
    # and stays buried inside PropBody's z=0.58 cast collar at windup z+0.44 -> 0.50!)
    sh.rod((0, 0, 0.06), (0, 0, 1.95), 0.24, 12 if kit.COARSE else 16, "steel")
    for zt in (0.14, 0.26, 0.38, 0.50, 0.62, 0.74):
        sh.disc((0, 0, zt), (0, 0, 1), 0.29, 0.055, 10 if kit.COARSE else 14, "steel", bore=0.22)
    sh.lathe([(0.0, 0.38), (1.35, 0.34), (1.42, 0.46), (1.62, 0.46), (1.68, 0.25), (2.92, 0.25), (3.00, 0.40)],
             (0, 0, 0.52), None, 12 if kit.COARSE else 16, "cast")
    sh.disc((0, 0, 2.02), (0, 0, 1), 0.49, 0.18, 12, "brass", bore=0.25)
    for i in range(4):
        a = math.tau * i / 4 + 0.4
        sh.rod((0, 0, 2.02), (math.cos(a) * 0.90, math.sin(a) * 0.90, 2.02), 0.055, 8, "steel")
    for s in (-1, 1):
        sh.beam((s * 0.28, 0, 1.85), (s * 1.95, 0, 3.25), 0.26, 0.26, "timber", ch=0.0)
        sh.beam((0, s * 0.24, 2.05), (0, s * 1.38, 3.25), 0.24, 0.24, "timber", ch=0.0)
        sh.box((0.32, 0.32, 0.14), (s * 0.36, 0, 1.86), mat="painted", paint="ochre", ch=0.01)
    sh.box((0.92, 0.92, 0.16), (0, 0, 3.46), mat="steel", ch=0.02)
    m.socket("Exhaust", (0, -0.42, 1.95), "PropShore", (0, -1, 0.3))
    # Carbide lamp tucked right under the front eaves (stays on PropShore & turns with head!)
    sh.beam((0.0, 0.26, 3.18), (0.0, 1.38, 3.18), 0.10, 0.10, "cast", ch=0.0)
    m.lamp("PropShore", (0.0, 1.48, 3.12), (0, 1, -0.25), 1.18, (0.0, 0.98, 3.18))

    # Detachable square-timber mine-roof crib (`PropCanopy` — `load`, big 5.4 m span matching ROOF_RADIUS=3.3 feel!)
    can = m.part("PropCanopy", (0, 0, 3.56), "PropShore")
    with can.on(mat4((0, 0, 3.60), (-4, 2, 0))):
        for sy in (-1.65, 0.0, 1.65):
            can.box((5.40, 0.36, 0.34), (0, sy, 0.0), mat="timber", ch=0.025)
            for sx in (-1.65, 1.65):
                can.box((0.12, 0.42, 0.40), (sx, sy, 0.0), mat="cast", ch=0.01)
        for sx in (-2.2, -1.32, -0.44, 0.44, 1.32, 2.2):
            can.box((0.70, 4.55, 0.16), (sx, 0, 0.25), mat="timber", ch=0.018)
        for sy in (-0.95, 0.95):
            can.box((3.7, 0.32, 0.28), (0, sy, 0.47), mat="timber", ch=0.02)
        for sx in (-1.25, 1.25):
            can.box((0.32, 2.7, 0.26), (sx, 0, 0.74), mat="painted", paint="ochre", ch=0.02)
        # Continuous hanging corner chains seated solidly into the cap beam underside
        for sx in (-2.35, 2.35):
            can.rod((sx, 1.72, -0.05), (sx, 1.72, -1.08), 0.035, 6, "rust")
            for z_off in (-0.24, -0.52, -0.80):
                can.box((0.11, 0.11, 0.24), (sx, 1.72, z_off), mat="rust", ch=0.01)
    m.socket("canopy_centre", (0, 0, 3.56), "PropCanopy")

    # Expose PropCanopy in `breaks`/`pieces` under "load" so `machine.shot()` returns the real falling roof crib!
    m.load = "PropCanopy"
    m.look.append(["load", "PropCanopy", 0.8])
    m.breaks = [
        ["Part_Jack", "PropShore", 1.2],
        ["Part_Base", "PropBody", 1.0],
        ["Part_SkidL", "PropSkidL", 0.45],
        ["Part_SkidR", "PropSkidR", 0.45],
    ]
    m.rolling, m.tools = [], ["Part_Jack"]
    # Under the eaves on the jack itself: what it carries on its head is thrown.
    m.crest("PropShore", (0, 1.50, 0.95), [w for s in (-1, 1) for w in ([(s * 0.18, 0.30, 0.90), (s * 0.20, 1.70, 0.89)], [(s * 0.18, 0.28, 1.45), (s * 0.24, 1.24, 0.92)])])
    m.pose("rest")
    m.pose("notice", PropShore=((0, 0, 0.10), (4, 0, 0)))
    # Windup: jacks UP (+0.44 m) showing bright steel screw threads inside the base (zero poke at rest, zero gap at windup!)
    m.pose("windup",
           PropShore=((0, -0.04, 0.44), (10, 0, 0)),
           PropCanopy=((0, 0, 0.04), (12, 0, 0)))
    # Strike: slams down pitching steeply forward
    m.pose("strike",
           PropShore=((0, 0.22, -0.28), (-16, 0, 0)),
           PropCanopy=((0, 0.32, -0.08), (-18, 0, 0)))
    # Spent (helpless opening): roof slides BEHIND the jack onto the ground crooked, leaving head & jack bare toward the ball!
    m.pose("spent",
           PropShore=((0, 0.08, -0.32), (-8, 0, 0)),
           PropCanopy=((0.35, -2.35, -1.75), (32, -16, 10)))
    m.pose("work", PropShore=((0, 0, 0.12), (0, 4, 0)))
    m.pose("off", PropShore=((0, 0, -0.18), (-16, 0, 0)))
    m.pose("crouch", PropBody=((0, 0, -0.14), (0, 0, 0)), PropShore=((0, 0, -0.26), (-4, 0, 0)))
    m.pose("stumble", PropBody=((0, -0.10, 0.04), (10, 10, 6)), PropCanopy=((0, 0, 0.06), (-8, -10, 0)))
    m.pose("wave", PropShore=((0, 0, 0.22), (8, 6, 0)))
    m.pose("brace", PropShore=((0, 0, -0.22), (4, 0, 0)))
    m.pose("hang", PropBody=((0, 0, 0), (-14, 0, 0)), PropCanopy=((0, 0, 0), (12, 0, 0)))
    m.pose("gather", PropShore=((0, 0, 0.22), (6, 0, 0)))
    m.pose("release", PropShore=((0, 0, -0.20), (-10, 0, 0)))
    m.pose("lean", PropShore=((0, 0, 0), (0, 14, 0)))
    m.pose("hop", PropBody=((0, 0, 0.26), (5, 0, 0)))
    m.pose("open", PropShore=((0, 0, 0.28), (12, 0, 0)))
    m.pose("dragged", PropBody=((0, -0.10, 0.14), (-26, 0, 0)))
    return m


def pit_jaw():
    """Flat bear-trap jaw crusher: jaw upper faces lie flush with z=0.0 at rest, tooth tips <=0.25 m,
    and lamp tucked low beside the hinge (rises with windup). Windup lifts both halves to ~36 deg into a
    toothy V. Strike clamps shut so teeth mesh cleanly and leaps up on twin ground-anchored coil springs.
    Spent folds flat shut & crooked with one loose spring. Hang shows the gnarled rusty tooth root."""
    m = Machine("pit_jaw")
    fr = m.part("PitJawFrame", (0, 0, 0.0))
    # Hinge bed & skids sunk so upper faces lie flush at z=0.0
    fr.box((2.92, 0.58, 0.18), (0, 0.0, -0.09), mat="cast", ch=0.02)
    for s in (-1, 1):
        fr.box((0.36, 1.35, 0.16), (s * 1.36, 0.0, -0.08), mat="timber", ch=0.02)
        fr.disc((s * 1.56, 0.0, -0.07), (0, 0, 1), 0.34, 0.14, 12, "cast", bore=0.14)
    fr.rod((-1.62, 0.0, -0.04), (1.62, 0.0, -0.04), 0.08, 10, "steel")
    # Gnarled cast tooth-root anchors below ground line (shows when sprung up & hooked!)
    for sx, sy in ((-0.78, -0.18), (0.78, -0.18), (0.0, 0.20)):
        fr.lathe([(0, 0.22), (0.48, 0.16), (0.82, 0.07)], (sx, sy, -0.04), (sx, sy, -0.80), 8, "rust")
    fr.grease((0, 0.0, -0.01), 0.72)

    # Rear half (`PitJawA`): upper face flush with z=0.0 at rest, tooth tips strictly <=0.22 m!
    ja = m.part("PitJawA", (0, -0.18, 0.0), "PitJawFrame")
    ja.box((2.52, 1.65, 0.14), (0, -1.00, -0.07), mat="cast", ch=0.018)
    ja.box((2.58, 0.22, 0.14), (0, -1.78, -0.07), mat="painted", paint="ochre", ch=0.015)
    for rx in (-0.92, 0.0, 0.92):
        ja.box((0.20, 1.48, 0.10), (rx, -0.96, -0.11), mat="timber", ch=0.012)
    for tx in (-0.96, -0.48, 0.0, 0.48, 0.96):
        ja.lathe([(0.0, 0.12), (0.20, 0.035)], (tx, -1.62, -0.02), (tx, -1.62, 0.18), 6, "steel")

    # Front half (`PitJawB`): upper face flush with z=0.0 at rest; lamp tucked low beside hinge (rises on windup!)
    jb = m.part("PitJawB", (0, 0.18, 0.0), "PitJawFrame")
    jb.box((2.52, 1.65, 0.14), (0, 1.00, -0.07), mat="steel", ch=0.018)
    jb.box((2.58, 0.22, 0.14), (0, 1.78, -0.07), mat="painted", paint="ochre", ch=0.015)
    for ry in (0.62, 1.15):
        jb.box((2.16, 0.14, 0.04), (0, ry, -0.01), mat="cast", ch=0.008)
    for tx in (-0.96, -0.48, 0.0, 0.48, 0.96):
        jb.lathe([(0.0, 0.12), (0.20, 0.035)], (tx, 1.62, -0.02), (tx, 1.62, 0.18), 6, "steel")
    # Hooded carbide lamp tucked flat beside the hinge hollow at rest (<=0.24 m high; rises with PitJawB on windup!)
    m.lamp("PitJawB", (0.0, 0.36, 0.06), (0, 0.96, 0.18), 0.56, (0.0, 0.26, -0.02))

    # Two thick exposed coil springs extending DOWN underground from the frame (zero gap on strike leap!)
    for side, s in (("L", -1), ("R", 1)):
        sp = m.part(f"PitSpring{side}", (s * 1.12, 0.0, 0.0), "PitJawFrame")
        sp.spring((s * 1.12, 0.0, -0.92), (s * 1.12, 0.0, -0.02), 0.22, 0.062, 6, segs=6, per=8, mat="steel")
        sp.disc((s * 1.12, 0.0, -0.02), (0, 0, 1), 0.26, 0.08, 10, "cast")
        sp.disc((s * 1.12, 0.0, -0.92), (0, 0, 1), 0.26, 0.08, 10, "cast")

    m.socket("Exhaust", (0, -0.22, 0.04), "PitJawFrame", (0, 0, 1))
    m.socket("catch_centre", (0, 0.0, 0.06), "PitJawFrame")

    m.breaks = [
        ["Part_Frame", "PitJawFrame", 1.8],
        ["Part_UpperJaw", "PitJawA", 1.2],
        ["Part_LowerJaw", "PitJawB", 1.0],
        ["Part_SpringL", "PitSpringL", 0.5],
        ["Part_SpringR", "PitSpringR", 0.5],
    ]
    m.rolling, m.tools = [], ["Part_UpperJaw", "Part_LowerJaw"]
    m.pose("rest")
    m.pose("notice", PitJawA=((0, 0, 0), (-12, 0, 0)), PitJawB=((0, 0, 0), (12, 0, 0)))
    # Windup: both halves lift to 36 deg forming a toothy V growing out of the ground (lamp rises with it!)
    m.pose("windup",
           PitJawFrame=((0, 0, 0.18), (0, 0, 0)),
           PitJawA=((0, 0, 0), (-36, 0, 0)),
           PitJawB=((0, 0, 0), (36, 0, 0)))
    # Strike: jaws clamp tightly shut (-98/+98 tilts both tips together so teeth mesh with ZERO gap!)
    m.pose("strike",
           PitJawFrame=((0, 0, 0.86), (-4, 0, 0)),
           PitJawA=((0, 0, 0), (-96, 0, 0)),
           PitJawB=((0, 0, 0), (96, 0, 0)))
    # Spent (helpless opening): front jaw folded flat shut onto rear jaw, crooked, one spring sticking loose!
    m.pose("spent",
           PitJawFrame=((0.06, 0, 0.04), (3, 8, -10)),
           PitJawA=((0, 0, 0), (-3, 0, 0)),
           PitJawB=((0, 0, 0), (168, 0, 0)),
           PitSpringR=((0.55, 0.25, 0.14), (72, 38, 12)))
    m.pose("work", PitJawA=((0, 0, 0), (-22, 0, 0)), PitJawB=((0, 0, 0), (22, 0, 0)))
    m.pose("off", PitJawA=((0, 0, 0), (-4, 0, 0)), PitJawB=((0, 0, 0), (4, 0, 0)))
    m.pose("crouch", PitJawFrame=((0, 0, -0.04), (0, 0, 0)))
    m.pose("stumble", PitJawFrame=((0, 0, 0.12), (8, 12, 6)))
    m.pose("wave", PitJawA=((0, 0, 0), (-28, 0, 0)), PitJawB=((0, 0, 0), (28, 0, 0)))
    m.pose("brace", PitJawFrame=((0, 0, -0.04), (0, 0, 0)))
    # Hang: pulled out of the ground like a tooth! Shut jaws + gnarled rusty root hanging down!
    m.pose("hang",
           PitJawFrame=((0, 0, 0.55), (14, 0, 0)),
           PitJawA=((0, 0, 0), (-88, 0, 0)),
           PitJawB=((0, 0, 0), (88, 0, 0)),
           PitSpringR=((0.22, 0.14, 0.0), (18, 22, 0)))
    m.pose("gather", PitJawA=((0, 0, 0), (-22, 0, 0)), PitJawB=((0, 0, 0), (22, 0, 0)))
    m.pose("release", PitJawFrame=((0, 0, 0.55), (-4, 0, 0)), PitJawA=((0, 0, 0), (-86, 0, 0)), PitJawB=((0, 0, 0), (86, 0, 0)))
    m.pose("lean", PitJawFrame=((0.08, 0, 0), (0, 12, 0)))
    m.pose("hop", PitJawFrame=((0, 0, 0.45), (-4, 0, 0)))
    m.pose("open", PitJawA=((0, 0, 0), (6, 0, 0)), PitJawB=((0, 0, 0), (-6, 0, 0)))
    m.pose("dragged", PitJawFrame=((0, -0.10, 0.25), (-22, 0, 0)), PitJawA=((0, 0, 0), (-65, 0, 0)), PitJawB=((0, 0, 0), (65, 0, 0)))
    return m


ALL = {f.__name__: f for f in (drill_crew, burrower, lamp_swarm, prop_crew, pit_jaw)}
