"""World 2 (the Dig) crew machines — drill steel, square timber, chain, carbide lamps,
ore dust, ochre and black grease. No teal, no concrete, no red outside the warning lamp.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4


def _wheel(part, cx, cy, cz, r=0.38, width=0.16, spokes=6, segs=16):
    """Flanged iron mine-rail wheel."""
    segs = 10 if kit.COARSE else segs
    ax = (1, 0, 0)
    part.disc((cx, cy, cz), ax, r, width, segs, "steel", bore=r * 0.72)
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
            b.box((0.24, 0.12, 0.22), (s * 0.78, fy, 0.36), mat="painted", paint="ochre", ch=0.015)
    for y in (-1.18, -0.45, 0.35, 0.98):
        b.beam((-0.82, y, 0.44), (0.82, y, 0.44), 0.14, 0.14, "cast", ch=0.0)
    b.box((1.62, 2.02, 0.20), (0, -0.12, 0.58), mat="cast", ch=0.02)

    # Rear ochre compressed-air tank with riveted straps, cream badge, brass dome, & exhaust stack
    b.lathe([(0.0, 0.0), (0.0, 0.42), (0.14, 0.54), (1.36, 0.54), (1.50, 0.42), (1.50, 0.0)],
            (-0.75, -0.78, 1.18), (0.75, -0.78, 1.18), 12 if kit.COARSE else 20, "painted", "ochre")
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
    b.box((0.76, 0.05, 0.26), (0, -0.22, 1.02), mat="painted", paint="ochre", ch=0.01)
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
        pl.box((1.62, 0.24, 0.24), (0, 0, 0.78), mat="painted", paint="ochre", ch=0.018)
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
    bit.disc((0, 1.18, 1.02), (0, 1, 0), 0.46, 0.16, 12 if kit.COARSE else 16, "painted", "ochre")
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


ALL = {f.__name__: f for f in (drill_crew,)}
