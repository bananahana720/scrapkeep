"""The Fleet boiler bolted into the Dam powerhouse (11 m across, 11 m tall), and its wreck.

Local frame: floor at y 0, the firebox faces -z (the player's approach), the relief nozzle
points +x (down the hall). The old floor water pipe (ph_water_pipe.py, straight) runs under it
along x, its axis at floor height 2.6 m in front of the centre; the two front feet are saddles
bolted through the pipe's painted numbers.

  ph_boiler.glb          the whole boiler. FireDoor (hinge origin), FireGlow and
                         ReliefLever are separate nodes; NozzleOut and WhistleOut mark where
                         steam leaves.
  ph_boiler_detail1.glb  second rivet rows, small pipes, brace rods (shown inside 60 m)
  ph_boiler_detail2.glb  washers, drips of scale, wire ties (shown inside 25 m)
  ph_boiler_break.glb    Plate1..Plate5 (each with its fittings, origin at its middle), Firebox
                         (left standing on its feet, door open) and its embers.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph_kit as kit
from ph_kit import Build, V, noise, shade, toward, TAU

PROFILE = [(3.2, 4.0), (3.8, 4.55), (5.2, 4.8), (6.6, 4.8), (7.8, 4.6), (8.7, 3.9), (9.4, 2.8), (9.85, 1.5), (10.0, 0.6)]
YS = [3.2, 3.45, 3.8, 4.5, 5.2, 5.9, 6.6, 7.2, 7.8, 8.25, 8.7, 9.1, 9.4, 9.65, 9.85, 10.0]
YS_BREAK = [3.2, 3.8, 4.5, 5.2, 6.2, 7.0, 7.8, 8.7, 9.4, 10.0]
SEAMS = [3.55, 5.2, 7.8]
# Plate joints, degrees from +x towards +z. The front (270) and the valve (0) sit inside plates.
JOINTS = [36.0, 108.0, 180.0, 252.0, 324.0, 396.0]
PLATE_TONE = [kit.STEEL, "71788f", "b4a294", kit.STEEL_DARK, "a66a4e"]
VALVE_Y = 5.9
PIPE_AT = -2.6
PIPE_R = 2.0
# Degrees from +x of the plate the firebox sits under; it gets a finer skin for the soot to fade over.
FRONT_PLATE = 3
YS_FRONT = sorted(YS + [6.25, 6.9, 7.5, 8.0, 8.45, 8.9])
# Soot is never black: it keeps a little of the plate's brown so the plate still reads under it.
SMUT = "3a2c24"


def radius(y):
    if y <= PROFILE[0][0]:
        return PROFILE[0][1]
    for (y0, r0), (y1, r1) in zip(PROFILE, PROFILE[1:]):
        if y <= y1:
            return r0 + (r1 - r0) * (y - y0) / (y1 - y0)
    return PROFILE[-1][1]


def on_drum(deg, y, out=0.0):
    a = math.radians(deg)
    r = radius(y) + out
    return V(r * math.cos(a), y, r * math.sin(a))


def normal_at(deg, y):
    a = math.radians(deg)
    slope = (radius(y + 0.05) - radius(y - 0.05)) / 0.1
    return V(math.cos(a), -slope, math.sin(a)).normalized()


def angle_of(p):
    return math.degrees(math.atan2(p.z, p.x)) % 360.0


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def plume(pos, deg):
    """How sooted the drum is above the fire door: uneven tongues with soft edges and soft tips."""
    da = (deg - 270.0 + 180.0) % 360.0 - 180.0
    if pos.y < 4.8 or abs(da) > 30.0:
        return 0.0
    i = math.floor(da / 5.5)
    f = smooth(da / 5.5 - i)
    tongue = noise("plume", i) * (1.0 - f) + noise("plume", i + 1) * f
    height = 7.2 + 2.1 * tongue - (da / 24.0) ** 2 * 1.3
    half = 17.0 - 5.0 * smooth((pos.y - 6.0) / 3.0)
    return smooth((height - pos.y) / 1.5) * smooth((half + 9.0 - abs(da)) / 16.0)


def weather(pos, c):
    """Soot where heat escapes, rust bleeding under the seams, temper colours round the fire."""
    deg = angle_of(pos)
    col = int(deg / 7.0)
    # Rust runs under each ring seam.
    for k, seam in enumerate(SEAMS + [8.7]):
        drop = seam - pos.y
        if 0.0 < drop < 1.5:
            c = toward(c, kit.RUST, (1.0 - drop / 1.5) * (noise("rust", k, col) ** 2) * 0.95)
    # Temper colours in a halo round the firebox.
    d = math.hypot((pos.x) / 3.0, (pos.y - 4.4) / 2.6)
    if pos.z < -2.0:
        c = toward(c, "8c6a3a", max(0.0, 1.0 - abs(d - 0.85) / 0.3) * 0.55)
        c = toward(c, "4a4266", max(0.0, 1.0 - abs(d - 0.6) / 0.3) * 0.5)
    # Soot: up the front from the door, round the valve, round the flue.
    c = toward(c, SMUT, plume(pos, deg) * (0.72 + 0.16 * noise("flame", round(deg), round(pos.y * 3))))
    valve = math.dist(pos, (4.8, VALVE_Y + 0.6, 0.0))
    c = toward(c, SMUT, max(0.0, 1.0 - valve / 2.4) * (0.55 + 0.35 * noise("leak", col)))
    flue = math.dist(pos, (0.7, 9.7, 2.0))
    c = toward(c, SMUT, max(0.0, 1.0 - flue / 2.6) * 0.9)
    # Grime splashed up the belly from the floor.
    c = toward(c, "3d342c", max(0.0, 1.0 - (pos.y - 3.2) / 0.9) * 0.55)
    return c


def shell(b, k, ys, cols, jag, closed):
    """Plate k of the drum. jag tears both joints; closed gives it thickness and an inside."""
    a0, a1 = JOINTS[k], JOINTS[k + 1]
    outer, inner = [], []
    for i, y in enumerate(ys):
        tear0 = (noise("tear", k % 5, i) - 0.5) * jag
        tear1 = (noise("tear", (k + 1) % 5, i) - 0.5) * jag
        lo, hi = a0 + tear0, a1 + tear1
        row_o, row_i = [], []
        for j in range(cols + 1):
            deg = hi - (hi - lo) * j / cols
            yy = y
            if jag and i in (0, len(ys) - 1):
                yy = y + (noise("lip", i, round(deg, 1)) - 0.5) * 0.35
            row_o.append(on_drum(deg, yy))
            row_i.append(on_drum(deg, yy, -0.22))
        outer.append(row_o)
        inner.append(row_i)
    faces = b.sheet("hot_steel", outer, inner if closed else None, PLATE_TONE[k], inner_color="6b4f42",
                    edge_color="b9aba0")
    for f in faces:
        c = f.calc_center_median()
        band = sum(1 for s in SEAMS if c.z > s)
        front = f.material_index == b.p.slots.index("hot_steel")
        if front:
            tone = shade(PLATE_TONE[k], 0.86 + 0.3 * noise("panel", k, band))
            if closed and math.hypot(c.x, c.y) < radius(c.z) - 0.1:
                tone = "6b4f42"
            b.p.paint([f], "hot_steel", tone)
    return faces


def ring_seam(b, k, y, segs, out=0.07):
    """The overlap ring at height y over plate k."""
    a0, a1 = math.radians(JOINTS[k]), math.radians(JOINTS[k + 1])
    r = radius(y)
    return b.lathe("hot_steel", (0, 0, 0), [(r - 0.03, y - 0.17), (radius(y - 0.11) + out, y - 0.12),
                   (radius(y + 0.11) + out, y + 0.12), (r - 0.03, y + 0.17)], segs, shade(PLATE_TONE[k], 0.72),
                   arc=(a0, a1), smooth=False)


def butt_strap(b, deg, ys):
    outer, inner = [], []
    for y in ys:
        outer.append([on_drum(deg + 2.6, y, 0.09), on_drum(deg - 2.6, y, 0.09)])
        inner.append([on_drum(deg + 2.6, y, -0.02), on_drum(deg - 2.6, y, -0.02)])
    return b.sheet("hot_steel", outer, inner, kit.STEEL_DARK, smooth=False)


def seam_bolts(b, k, under, spacing=0.52, step=0.5, torn=False):
    """Bolt rows along the ring seams and down the joint, each with its run of rust on the plate.
    under is the plate's faces; a bolt that would miss them is left out."""
    faces = []
    a0, a1 = JOINTS[k], JOINTS[k + 1]
    tone = shade(PLATE_TONE[k], 1.08)
    on = b.skin(under)

    def one(deg, y, r, top, key):
        n = normal_at(deg, y)
        at = on(on_drum(deg, y), n, 0.01)
        if at is None:
            return []
        drop = 0.16 + 0.24 * noise("run", key, round(deg), round(y * 10))
        ends = [on(on_drum(deg, y - d), n, 0.008) for d in (top, top + drop)]
        drip = None if None in ends else [(ends[0], r * 0.5), (ends[1], 0.0)]
        return b.bolt("hot_steel", at, n, r, tone, drip=drip)


    for y in SEAMS:
        n = max(3, int(math.radians(a1 - a0) * radius(y) / spacing))
        for i in range(n):
            faces += one(a0 + (a1 - a0) * (i + 0.5) / n, y, 0.12, 0.17, "seam")
    y = 3.95
    while y < 9.0:
        if all(abs(y - s) > 0.28 for s in SEAMS):
            # One side of each torn joint keeps its bolts, the other its torn holes.
            faces += one(a0 + 1.6, y, 0.11, 0.1, "left")
            if torn:
                n = normal_at(a1 - 3.6, y)
                u = V(0, 1, 0).cross(n).normalized()
                v = n.cross(u)
                at = on(on_drum(a1 - 3.6, y), n, 0.012)
                if at is not None:
                    b.face("hot_steel", [at + (u * math.cos(TAU * i / 6) + v * math.sin(TAU * i / 6)) * 0.11
                                         for i in range(6)], "241c19")
            else:
                faces += one(a0 - 1.6, y, 0.11, 0.1, "right")
        y += step
    return faces


# (degrees, height, half width m, half height m, roll, colour): plates cut from whatever was lying
# about, bolted over splits.
PATCHES = [
    (232.0, 5.95, 0.95, 0.75, 11.0, kit.PRIMER),
    (311.0, 4.45, 0.8, 0.6, -14.0, "7d8579"),
    (58.0, 6.3, 1.15, 0.9, 7.0, kit.RUST),
    (146.0, 4.6, 0.9, 1.0, -6.0, "8d7a55"),
    (205.0, 8.15, 0.75, 0.5, -19.0, "6f7d86"),
]


def patch(b, deg, y, hw, hh, roll, color, bolts=True, steps=4, corners=False):
    cr, sr = math.cos(math.radians(roll)), math.sin(math.radians(roll))

    def at(u, v, out):
        du, dv = u * cr - v * sr, u * sr + v * cr
        yy = y + dv
        return on_drum(deg - math.degrees(du / radius(yy)), yy, out)

    outer = [[at(-hw + 2 * hw * j / steps, -hh + 2 * hh * i / steps, 0.12) for j in range(steps + 1)]
             for i in range(steps + 1)]
    inner = [[at(-hw + 2 * hw * j / steps, -hh + 2 * hh * i / steps, -0.02) for j in range(steps + 1)]
             for i in range(steps + 1)]
    faces = b.sheet("hot_steel", outer, inner, color, edge_color=shade(color, 0.55), smooth=False)
    if bolts:
        on = b.skin(faces)
        n = normal_at(deg, y)
        for u, v in ((-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)):
            if corners and 0 in (u, v):
                continue
            bu, bv = u * (hw - 0.14), v * (hh - 0.14)
            low = max(-hh, bv - 0.4)
            head = on(at(bu, bv, 0.12), n, 0.012)
            if head is None:
                continue
            ends = [on(at(bu, v_, 0.12), n, 0.008) for v_ in (bv - 0.09, low)] if low < bv - 0.12 else [None]
            drip = None if None in ends else [(ends[0], 0.055), (ends[1], 0.0)]
            faces += b.bolt("hot_steel", head, n, 0.11, shade(color, 1.1), drip=drip)
    return faces, at


def beside_nozzle(b):
    """The relief valve: flange, bulb, sprung bonnet and a flared mouth aimed down the hall."""
    y = VALVE_Y
    b.cyl("hot_steel", (4.55, y, 0), (4.95, y, 0), 0.82, 14, kit.STEEL_DARK, smooth=False)
    for k in range(8):
        a = TAU * k / 8
        b.nut("hot_steel", (4.95, y + 0.66 * math.sin(a), 0.66 * math.cos(a)), (1, 0, 0), 0.09, kit.STEEL)
    b.cyl("hot_steel", (4.9, y, 0), (5.2, y, 0), 0.42, 12, kit.STEEL)
    b.lathe("hot_steel", (5.2, y - 0.55, 0), [(0.05, 0.0), (0.42, 0.08), (0.55, 0.5), (0.45, 0.95), (0.26, 1.1)], 12,
            kit.RUST)
    b.cyl("hot_steel", (5.2, y + 0.5, 0), (5.2, y + 1.45, 0), 0.19, 8, kit.STEEL_DARK)
    for k in range(5):
        h = y + 0.62 + 0.15 * k
        b.lathe("hot_steel", (5.2, h, 0), [(0.19, -0.05), (0.34, 0.0), (0.19, 0.05)], 10, kit.STEEL_PALE)
    b.cyl("hot_steel", (5.2, y + 1.42, 0), (5.2, y + 1.6, 0), 0.3, 8, kit.BRASS, smooth=False)
    b.cyl("hot_steel", (5.4, y, 0), (5.7, y, 0), 0.34, 12, kit.STEEL, caps=False)
    b.lathe("hot_steel", (5.7, y, 0), [(0.34, 0.0), (0.42, -0.14), (0.68, -0.4)], 14, kit.HAZARD,
            rot=(0, 0, 90), smooth=False)
    b.lathe("soot", (5.7, y, 0), [(0.62, -0.4), (0.36, -0.12), (0.22, 0.0)], 14, "100d0c", rot=(0, 0, 90),
            smooth=False)
    b.lathe("hot_steel", (6.05, y, 0), [(0.62, -0.02), (0.72, -0.02), (0.72, 0.08), (0.62, 0.08)], 14, kit.HAZARD,
            rot=(0, 0, -90), smooth=False)
    # A stay and a crooked feed pipe from the dome.
    b.beam("hot_steel", (4.55, 4.3, 0.35), (5.15, y - 0.5, 0.1), 0.16, color=kit.STEEL_DARK)
    b.tube("hot_steel", [(2.9, 9.25, -0.3), (4.1, 9.0, -0.3), (5.05, 8.2, -0.25), (5.2, 7.55, 0.0)], 0.2, 8,
           kit.COPPER)


def chimney(b):
    base, top = V(0.7, 9.4, 1.9), V(0.98, 10.65, 2.18)
    mid = base.lerp(top, 0.5) + V(0.06, 0, -0.02)
    b.tube("hot_steel", [base, mid, top], [0.62, 0.56, 0.54], 12, kit.STEEL_DARK, caps=False)
    b.tube("soot", [mid, top + V(0.02, 0.01, 0)], 0.46, 10, "0e0c0c", caps=False)
    b.tube("hot_steel", [base + V(0.02, 0.18, 0), base.lerp(mid, 0.6)], 0.7, 12, kit.CLOTH_BURNT, smooth=False)
    for p in (mid, top):
        b.lathe("hot_steel", p, [(0.54, -0.1), (0.68, -0.06), (0.68, 0.06), (0.54, 0.1)], 12, kit.RUST, smooth=False)
    for k in range(3):
        a = TAU * k / 3 + 0.4
        b.beam("hot_steel", top + V(0.5 * math.cos(a), 0, 0.5 * math.sin(a)),
               top + V(0.45 * math.cos(a), 0.3, 0.45 * math.sin(a)), 0.07, color=kit.STEEL_DARK)
    b.lathe("hot_steel", top + V(0, 0.28, 0), [(0.85, 0.0), (0.5, 0.18), (0.06, 0.3)], 12, kit.RUST, smooth=False)
    b.lathe("soot", top + V(0, 0.27, 0), [(0.06, 0.1), (0.83, 0.0)], 12, "151110")


def whistle_stub(b):
    foot = on_drum(226.0, 9.35)
    b.tube("hot_steel", [foot + V(0, -0.2, 0), V(foot.x, 9.95, foot.z)], 0.16, 8, kit.COPPER)
    b.cyl("hot_steel", (foot.x, 9.9, foot.z), (foot.x, 10.02, foot.z), 0.28, 8, kit.STEEL_DARK, smooth=False)
    return V(foot.x, 10.0, foot.z)


def whistle(b, at):
    b.lathe("hot_steel", at, [(0.14, 0.0), (0.36, 0.1), (0.3, 0.2), (0.12, 0.22)], 12, kit.BRASS)
    b.lathe("hot_steel", at, [(0.12, 0.22), (0.13, 0.34)], 10, "2a2018")
    b.lathe("hot_steel", at, [(0.1, 0.32), (0.34, 0.34), (0.34, 0.78), (0.24, 0.9), (0.08, 0.94)], 12, kit.BRASS)
    b.lathe("hot_steel", at, [(0.08, 0.94), (0.13, 1.02), (0.03, 1.12)], 8, kit.COPPER)
    b.beam("hot_steel", at + V(0.05, 0.14, 0), at + V(-0.75, 0.1, -0.2), 0.07, color=kit.STEEL_PALE)
    b.tube("hot_steel", [at + V(-0.75, 0.1, -0.2), at + V(-0.9, -1.0, -0.45), at + V(-0.85, -2.2, -0.7)], 0.035, 5,
           kit.STEEL_DARK)


def gauge(b):
    deg, y = 294.0, 6.75
    n = normal_at(deg, y)
    c = on_drum(deg, y, 0.12)
    u = n.cross(V(0, 1, 0)).normalized()
    v = u.cross(n).normalized()
    b.cyl("hot_steel", c - n * 0.2, c + n * 0.12, 0.5, 14, kit.BRASS, smooth=False)
    b.cyl("hot_steel", c + n * 0.12, c + n * 0.14, 0.4, 14, kit.ENAMEL, smooth=False)
    for k in range(7):
        a = math.radians(-40 + 40 * k)
        d = u * math.cos(a) + v * math.sin(a)
        b.beam("hot_steel", c + n * 0.15 + d * 0.28, c + n * 0.15 + d * 0.37, 0.035,
               color=kit.HAZARD if k < 2 else "222020")
    tip = (u * math.cos(math.radians(-10)) + v * math.sin(math.radians(-10))) * 0.33
    b.beam("hot_steel", c + n * 0.17 - tip * 0.3, c + n * 0.17 + tip, 0.045, color=kit.HAZARD)
    b.tube("hot_steel", [c + v * -0.5, on_drum(deg, 5.9, 0.18), on_drum(deg + 4, 5.3, 0.1)], 0.07, 6, kit.COPPER)


def hatch(b):
    deg, y = 332.0, 7.1
    n = normal_at(deg, y)
    c = on_drum(deg, y, 0.02)
    b.cyl("hot_steel", c - n * 0.1, c + n * 0.16, 0.72, 14, kit.STEEL_DARK, smooth=False)
    b.cyl("hot_steel", c + n * 0.16, c + n * 0.24, 0.55, 14, "7a706a", smooth=False)
    u = n.cross(V(0, 1, 0)).normalized()
    v = u.cross(n).normalized()
    for k in range(10):
        a = TAU * k / 10
        b.nut("hot_steel", c + n * 0.16 + (u * math.cos(a) + v * math.sin(a)) * 0.63, n, 0.06, "827670")
    b.beam("hot_steel", c + n * 0.3 - u * 0.4, c + n * 0.3 + u * 0.4, 0.12, color=kit.RUST_DARK)


def saddle(b, x):
    """A foot forced down over the old water pipe and bolted through it."""
    def on_pipe(a, xx, out):
        return V(xx, (PIPE_R + out) * math.cos(a), PIPE_AT - (PIPE_R + out) * math.sin(a))

    steps = 7
    a0, a1 = math.radians(-32), math.radians(36)
    # Columns run from the far shoulder to the near one, so the outer face looks away from the pipe.
    outer = [[on_pipe(a1 - (a1 - a0) * j / steps, x - 0.62 + 1.24 * i, 0.2) for j in range(steps + 1)]
             for i in range(2)]
    inner = [[on_pipe(a1 - (a1 - a0) * j / steps, x - 0.62 + 1.24 * i, 0.02) for j in range(steps + 1)]
             for i in range(2)]
    faces = b.sheet("hot_steel", outer, inner, kit.STEEL_DARK, edge_color=kit.RUST, smooth=False)
    for a in (-22.0, 4.0, 28.0):
        for dx in (-0.42, 0.42):
            n = on_pipe(math.radians(a), 0, 0) - V(0, 0, PIPE_AT)
            b.nut("hot_steel", on_pipe(math.radians(a), x + dx, 0.2), n, 0.15, "857468", washer_color=kit.RUST)
    return faces


def legs(b, lean=True):
    faces = []
    for side in (-1, 1):
        # Front pair: stubby, onto the pipe. Cut to different lengths and made up with packing.
        x = side * 3.25
        saddle(b, x)
        top = V(side * 2.75, 3.75, -2.5)
        foot = V(x, PIPE_R + 0.12, PIPE_AT)
        faces += b.beam("hot_steel", foot, top, 0.62, color=kit.STEEL)
        b.box("hot_steel", (1.0, 0.16, 1.0), (x, PIPE_R + 0.28, PIPE_AT), kit.RUST)
        for dz in (-0.42, 0.42):
            b.beam("hot_steel", (x, PIPE_R + 0.3, PIPE_AT + dz), top + V(0, -0.5, dz * 0.5), 0.14, color=kit.STEEL_DARK)
        # Back pair: long, to the floor, one standing on timber.
        fx, fz = side * 3.6, 3.15
        lift = 0.42 if side < 0 else 0.16
        foot = V(fx, lift, fz)
        top = V(side * 2.85, 4.05, 2.6)
        faces += b.beam("hot_steel", foot, top, 0.58, color=kit.STEEL)
        b.box("hot_steel", (1.35, 0.16, 1.35), (fx, lift - 0.04, fz), kit.RUST_DARK)
        for dx in (-0.48, 0.48):
            for dz in (-0.48, 0.48):
                b.nut("hot_steel", (fx + dx, lift + 0.04, fz + dz), (0, 1, 0), 0.12, "827268", washer_color=kit.RUST)
        if side < 0:
            for k in range(2):
                b.box("hot_steel", (1.7 - 0.2 * k, 0.16, 1.5), (fx + 0.06 * k, 0.08 + 0.16 * k, fz), kit.WOOD,
                      rot=(0, 7 * k - 3, 0))
    # Cross braces between the back legs, one of them a different section from the other.
    b.beam("hot_steel", (-3.45, 0.9, 3.05), (2.95, 3.55, 2.65), 0.16, color=kit.RUST)
    b.tube("hot_steel", [(3.45, 0.7, 3.2), (-2.9, 3.6, 2.8)], 0.1, 6, kit.STEEL_PALE)
    return faces


def dish(b):
    faces = b.lathe("hot_steel", (0, 0, 0), [(0.06, 2.55), (2.2, 2.68), (3.45, 2.95), (4.02, 3.25)], 30,
                    kit.STEEL_DARK)
    b.cyl("hot_steel", (1.2, 2.66, -0.6), (1.2, 1.95, -0.6), 0.16, 8, kit.COPPER)
    b.cyl("hot_steel", (1.2, 2.0, -0.6), (1.75, 1.95, -0.6), 0.12, 8, kit.COPPER)
    return faces


DOOR_W, DOOR_Y0, DOOR_SPRING, DOOR_TOP = 1.08, 3.28, 4.7, 5.42
FACE_Z = -5.5
# The door's pin, which its hinge knuckles are drawn round.
HINGE = V(1.13, 4.2, FACE_Z - 0.1)


def arch(half, y0, spring, top, steps=8):
    """The door outline, counter-clockwise seen from -z (so +x runs to the viewer's left)."""
    pts = [V(half, y0, 0), V(-half, y0, 0)]
    for i in range(steps + 1):
        a = math.pi * (1.0 - i / steps)
        pts.append(V(half * math.cos(a), spring + (top - spring) * math.sin(a), 0))
    return pts


def firebox(b, inside_visible):
    """The brick-throated mouth: jambs, sill and arched lintel round a real opening."""
    mat, c = "hot_steel", "7a675c"
    zf, zb = FACE_Z, -3.9
    depth, zc = zb - zf, (zf + zb) / 2
    for s in (-1, 1):
        b.box(mat, (0.75, 3.1, depth), (s * 1.5, 4.45, zc), c)
    b.box(mat, (2.3, 0.42, depth), (0, 3.07, zc), c)
    top = arch(DOOR_W + 0.06, DOOR_Y0, DOOR_SPRING, DOOR_TOP + 0.06)[2:]
    lintel = [V(1.16, 6.0, zf), V(-1.16, 6.0, zf)]
    lintel = [V(-1.16, 6.0, zf)] + [V(p.x, p.y, zf) for p in top] + [V(1.16, 6.0, zf)]
    lintel.reverse()
    smoked = b.poly_solid(mat, lintel, [V(p.x, p.y, zf + 0.5) for p in lintel], c)
    b.tint(smoked, lambda p, cur: toward(cur, SMUT, 0.75 * smooth((5.95 - p.y) / 0.6) * smooth((1.25 - abs(p.x)) / 0.9)))
    b.box(mat, (3.75, 0.3, depth + 0.1), (0, 6.1, zc - 0.03), "8c776a", rot=(4, 0, 0))
    # Firebrick throat.
    for i in range(9):
        a = math.pi * i / 8
        at = V(1.24 * math.cos(a), DOOR_SPRING + 0.9 * math.sin(a), zf - 0.04)
        b.box(mat, (0.3, 0.36, 0.14), at, shade(kit.PRIMER, 0.8 + 0.3 * noise("brick", i)),
              rot=(0, 0, math.degrees(a) - 90))
    for s in (-1, 1):
        for k in range(3):
            b.box(mat, (0.3, 0.42, 0.14), (s * 1.25, 3.45 + 0.46 * k, zf - 0.04),
                  shade(kit.PRIMER, 0.8 + 0.3 * noise("jamb", s, k)))
    b.box(mat, (2.9, 0.2, 0.5), (0, 3.0, zf - 0.22), "6a5a50")
    # Lintel bolts with their rust down the arch, and a row along the lip of the sill.
    for x in (-1.6, -0.55, 0.55, 1.6):
        b.nut(mat, (x, 6.05, zf - 0.08), (0, 0, -1), 0.1, "8a786c")
        if abs(x) < 1.1:
            b.drip(mat, [(V(x, 5.93, zf - 0.006), 0.05), (V(x, 5.71, zf - 0.006), 0.0)], (0, 0, -1), kit.RUST_DARK)
    for x in (-1.3, -0.5, 0.5, 1.3):
        b.nut(mat, (x, 3.02, zf - 0.47), (0, 0, -1), 0.07, "8a786c")
    # Ash and clinker spilled out of the mouth onto the sill.
    for k in range(9 if kit.LOD >= 1.0 else 4):
        size = 0.2 + 0.18 * noise("ashr", k)
        b.lump("soot", (-1.0 + 2.0 * noise("ash", k), 3.13, zf - 0.15 - 0.25 * noise("ashz", k)),
               (size, size * 0.6, size), "ash%d" % k, "6a625a")
    if inside_visible:
        # The throat, shut all round: a back that reads as brick from behind, a ceiling, and sooted
        # linings warmed from below by the bed.
        b.box(mat, (3.75, 3.3, 0.3), (0, 4.5, zb + 0.13), "6a5248")
        b.box("soot", (2.3, 0.26, depth), (0, 5.86, zc), "241a15")

        def lining(quad):
            f = b.face("soot", quad, "2a1d17")
            b.tint([f], lambda p, cur: toward(cur, "7a2c10", 0.8 * smooth((4.7 - p.y) / 1.3)))

        lining([V(1.15, 3.28, zb - 0.03), V(-1.15, 3.28, zb - 0.03), V(-1.15, 5.74, zb - 0.03),
                V(1.15, 5.74, zb - 0.03)])
        for s in (-1, 1):
            x = s * 1.12
            quad = [V(x, 3.28, zf), V(x, 3.28, zb), V(x, 5.74, zb), V(x, 5.74, zf)]
            lining(quad if s > 0 else list(reversed(quad)))
        b.face("soot", [V(-1.12, 3.29, zf), V(-1.12, 3.29, zb), V(1.12, 3.29, zb), V(1.12, 3.29, zf)], "1c1310")
        # A fire bar across the lip holds the bed in.
        b.beam("hot_steel", (-1.13, 3.4, zf + 0.2), (1.13, 3.4, zf + 0.2), 0.1, color="4a3a32")


def coal_bed(b):
    """A banked fire: black lumps heaped over the glow, which comes up between them, brightest in the
    middle and dying towards the walls."""
    z0, z1 = FACE_Z + 0.27, -3.96

    def surface(x, z):
        back = (z - z0) / (z1 - z0)
        return 3.32 + (0.22 + 0.72 * smooth(back)) * (1.0 - 0.62 * (x / 1.12) ** 2)

    def heat(x, z):
        return math.hypot(x / 0.98, (z - (z0 + z1) / 2 - 0.12) / 0.78)

    nx, nz = 8, 6
    grid = [[V(x, surface(x, z), z) for x, z in (
        (-1.11 + 2.22 * i / nx + ((noise("bx", i, j) - 0.5) * 0.14 if 0 < i < nx else 0.0),
         z0 + (z1 - z0) * j / nz + ((noise("bz", i, j) - 0.5) * 0.12 if 0 < j < nz else 0.0)) for i in range(nx + 1))]
        for j in range(nz + 1)]
    for j in range(nz):
        for i in range(nx):
            quad = [grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]]
            for tri, key in (([quad[0], quad[2], quad[1]], "a"), ([quad[0], quad[3], quad[2]], "b")):
                mid = (tri[0] + tri[1] + tri[2]) / 3.0
                r = heat(mid.x, mid.z) + 0.34 * (noise("heat", i, j, key) - 0.5)
                if r < 0.34:
                    b.face("fire_glow", tri, None)
                elif r < 0.74:
                    b.face("ember", tri, None)
                elif r < 1.12:
                    b.face("ember_dim", tri, None)
                else:
                    b.face("soot", tri, "24150f")
    # Coal packed over the glow: it shows in the cracks and on the lumps' undersides, small and
    # open in the heart of the fire, big and black out at the walls.
    for j in range(6):
        for i in range(7):
            x = -0.95 + 1.9 * i / 6 + (noise("lx", i, j) - 0.5) * 0.16 + (0.11 if j % 2 else -0.05)
            z = z0 + 0.1 + (z1 - z0 - 0.2) * j / 5 + (noise("lz", i, j) - 0.5) * 0.1
            r = min(1.2, heat(x, z))
            size = (0.29 + 0.12 * r) * (0.78 + 0.46 * noise("ls", i, j))
            under = "ember" if r < 0.55 else "ember_dim" if r < 0.98 else None
            tone = "5a2416" if r < 0.45 else "2e221c" if noise("lc", i, j) > 0.4 else "1a1310"
            b.lump("soot", (x, surface(x, z) + size * 0.2, z), (size, size * 0.72, size * 0.9), "c%d_%d" % (i, j),
                   tone, under=under)
    # A few knobs riding on top of the heap.
    for k, (x, z) in enumerate(((-0.55, -4.25), (0.2, -4.14), (0.68, -4.42), (-0.14, -4.66))):
        b.lump("soot", (x, surface(x, z) + 0.2, z), (0.34, 0.28, 0.3), "top%d" % k, "241a15",
               under="ember_dim")


def door(b, swing=0.0):
    """The door leaf, hinged on its left (+x is to the viewer's left from the front)."""
    hinge = HINGE
    turn = kit.basis((0, -swing, 0))

    def at(p):
        return hinge + turn @ (V(p) - hinge)

    outline = arch(DOOR_W - 0.02, DOOR_Y0 + 0.06, DOOR_SPRING, DOOR_TOP - 0.02)
    b.poly_solid("hot_steel", [at((p.x, p.y, FACE_Z - 0.14)) for p in outline],
                 [at((p.x, p.y, FACE_Z + 0.02)) for p in outline], "8a7062")
    for y in (3.55, 4.62):
        b.poly_solid("hot_steel",
                     [at(q) for q in ((1.16, y - 0.11, FACE_Z - 0.2), (-0.85, y - 0.07, FACE_Z - 0.2),
                                      (-0.85, y + 0.07, FACE_Z - 0.2), (1.16, y + 0.11, FACE_Z - 0.2))],
                     [at(q) for q in ((1.16, y - 0.11, FACE_Z - 0.12), (-0.85, y - 0.07, FACE_Z - 0.12),
                                      (-0.85, y + 0.07, FACE_Z - 0.12), (1.16, y + 0.11, FACE_Z - 0.12))], "2a2321")
        for x in (0.75, 0.2, -0.35, -0.75):
            drip = [(at((x, y - 0.14, FACE_Z - 0.146)), 0.03), (at((x, y - 0.36, FACE_Z - 0.146)), 0.0)]
            b.bolt("hot_steel", at((x, y, FACE_Z - 0.2)), turn @ V(0, 0, -1), 0.075, "54463e",
                   drip=drip if y < 4.0 else None)
        b.cyl("hot_steel", at((HINGE.x, y - 0.18, HINGE.z)), at((HINGE.x, y + 0.18, HINGE.z)), 0.09, 8, "3a302c")
    # Draught slits with the fire behind them.
    for i, x in enumerate((-0.42, 0.0, 0.42)):
        for y in (4.02, 4.2):
            b.poly_solid("fire_glow",
                         [at((x + 0.14, y, FACE_Z - 0.155)), at((x - 0.14, y, FACE_Z - 0.155)),
                          at((x - 0.14, y + 0.07, FACE_Z - 0.155)), at((x + 0.14, y + 0.07, FACE_Z - 0.155))],
                         [at((x + 0.14, y, FACE_Z - 0.1)), at((x - 0.14, y, FACE_Z - 0.1)),
                          at((x - 0.14, y + 0.07, FACE_Z - 0.1)), at((x + 0.14, y + 0.07, FACE_Z - 0.1))], None)
    b.cyl("hot_steel", at((-0.7, 4.35, FACE_Z - 0.14)), at((-0.7, 4.35, FACE_Z - 0.34)), 0.07, 6, "b09a86")
    b.beam("hot_steel", at((-0.92, 4.25, FACE_Z - 0.32)), at((-0.45, 4.48, FACE_Z - 0.32)), 0.1, color=kit.BRASS)
    return hinge


def seam_glow(b):
    """Firelight leaking round the closed door."""
    inner = arch(DOOR_W - 0.06, DOOR_Y0 + 0.1, DOOR_SPRING, DOOR_TOP - 0.06)
    outer = arch(DOOR_W + 0.08, DOOR_Y0 - 0.02, DOOR_SPRING, DOOR_TOP + 0.09)
    z = FACE_Z - 0.035
    for i in range(len(inner)):
        j = (i + 1) % len(inner)
        b.face("fire_glow", [V(outer[i].x, outer[i].y, z), V(outer[j].x, outer[j].y, z), V(inner[j].x, inner[j].y, z),
                             V(inner[i].x, inner[i].y, z)], None)


def drum_extras(b):
    """Everything bolted on in a hurry."""
    for p in PATCHES:
        patch(b, *p)
    gauge(b)
    hatch(b)
    # Weld beads run on where nobody dressed them.
    for deg, y0, y1, key in ((180.0, 4.0, 7.4, "w1"), (342.0, 5.3, 7.6, "w2"), (121.0, 3.6, 5.1, "w3")):
        path = [on_drum(deg + (noise(key, i) - 0.5) * 3.5, y0 + (y1 - y0) * i / 9.0, 0.13) for i in range(10)]
        b.tube("hot_steel", path, [0.05 + 0.045 * noise(key, "r", i) for i in range(10)], 5, "b7a79a")
    # A baulk of timber wedged against the belly.
    b.beam("hot_steel", (-5.2, 0.05, -0.6), (-4.6, 4.9, -0.45), 0.42, 0.42, color=kit.WOOD_DARK)
    b.box("hot_steel", (0.9, 0.16, 0.7), (-5.18, 0.08, -0.6), kit.WOOD)
    b.box("hot_steel", (0.18, 0.7, 0.7), (-4.66, 4.9, -0.45), kit.WOOD, rot=(0, 0, -16))


def whole():
    root = kit.node("BoilerModel")
    b = Build("Shell")
    faces, plates = [], []
    for k in range(5):
        front = k == FRONT_PLATE
        plate = shell(b, k, YS_FRONT if front else YS, 24 if front else 8, 0.0, False)
        for y in SEAMS:
            plate += ring_seam(b, k, y, 8)
        plates.append(plate)
        faces += plate
    straps = []
    for k in range(5):
        straps += butt_strap(b, JOINTS[k], [3.3, 3.8, 4.5, 5.2, 5.9, 6.6, 7.2, 7.8, 8.25, 8.7, 9.1])
    faces += straps
    for k in range(5):
        faces += seam_bolts(b, k, plates[k] + straps)
    b.lathe("hot_steel", (0, 0, 0), [(0.6, 10.0), (0.05, 10.06)], 40, kit.STEEL_DARK)
    drum_extras(b)
    hot = b.p.slots.index("hot_steel")
    b.tint([f for f in b.all_faces() if f.material_index == hot], weather)
    beside_nozzle(b)
    dish(b)
    legs(b)
    chimney(b)
    firebox(b, False)
    whistle_at = whistle_stub(b)
    whistle(b, whistle_at)
    b.done(parent=root)

    b = Build("FireDoor")
    hinge = door(b)
    b.done(origin=hinge, parent=kit.node("FireDoor_hinge", hinge, root))
    b = Build("FireGlow")
    seam_glow(b)
    b.done(origin=(0, 4.2, FACE_Z), parent=root)
    b = Build("ReliefLever")
    pivot = V(5.2, VALVE_Y + 1.64, 0.0)
    b.cyl("hot_steel", pivot + V(-0.16, 0, 0), pivot + V(0.16, 0, 0), 0.09, 8, kit.STEEL_DARK)
    b.beam("hot_steel", pivot + V(0, 0.02, 0.35), pivot + V(0, 0.18, -1.5), 0.13, color=kit.HAZARD)
    b.lathe("hot_steel", pivot + V(0, 0.18, -1.55), [(0.05, -0.2), (0.2, -0.1), (0.2, 0.1), (0.05, 0.2)], 8,
            kit.HAZARD, rot=(-90, 0, 0))
    b.box("hot_steel", (0.34, 0.34, 0.34), pivot + V(0, 0, 0.45), kit.STEEL_DARK)
    b.done(origin=pivot, parent=root)
    kit.node("NozzleOut", (6.14, VALVE_Y, 0.0), root)
    kit.node("WhistleOut", whistle_at + V(0, 0.3, 0), root)
    kit.finish(root, "ph_boiler.glb", 24000, 6)


def detail1():
    root = kit.node("BoilerDetail1Model")
    b = Build("Detail")
    # A second rivet row either side of every ring seam and round the dome.
    for y in (3.82, 4.93, 5.47, 7.53, 8.07, 9.1):
        r = radius(y)
        n = int(TAU * r / 0.98)
        for i in range(n):
            deg = 360.0 * (i + 0.5) / n
            if 252.0 < deg < 288.0 and y < 6.4:
                continue
            drip = [(on_drum(deg, y - 0.06, 0.012), 0.035),
                    (on_drum(deg, y - 0.18 - 0.14 * noise("small", i, int(y * 10)), 0.012), 0.0)]
            b.bolt("hot_steel", on_drum(deg, y, 0.0), normal_at(deg, y), 0.075, "8f827a", drip=drip)
    b.tint(b.all_faces(), weather)
    # Small-bore pipes clipped across the plates.
    runs = [[(206, 3.6), (213, 4.9), (214, 5.6), (222, 7.0), (240, 8.4)],
            [(318, 3.7), (320, 5.4), (312, 5.9), (306, 7.6), (288, 8.5)],
            [(20, 3.7), (24, 4.6), (38, 5.0), (44, 7.0), (40, 8.6)],
            [(96, 3.6), (94, 5.7), (84, 7.4), (86, 9.0)]]
    for k, run in enumerate(runs):
        path = [on_drum(d, y, 0.26) for d, y in run]
        b.tube("hot_steel", path, 0.09, 6, kit.COPPER if k % 2 else "a0958c")
        for d, y in run[1:-1]:
            b.beam("hot_steel", on_drum(d, y, 0.0), on_drum(d, y, 0.3), 0.14, color=kit.STEEL_DARK)
            b.lathe("hot_steel", on_drum(d, y, 0.26), [(0.09, -0.07), (0.14, 0.0), (0.09, 0.07)], 6, kit.STEEL_DARK)
    for k, (deg, y) in enumerate(((196, 6.3), (342, 4.2), (128, 7.0), (262, 8.3))):
        c = on_drum(deg, y, 0.24)
        n = normal_at(deg, y)
        u = n.cross(V(0, 1, 0)).normalized()
        v = u.cross(n).normalized()
        b.cyl("hot_steel", on_drum(deg, y), c, 0.07, 6, kit.STEEL_DARK)
        ring = [c + (u * math.cos(TAU * i / 10) + v * math.sin(TAU * i / 10)) * 0.3 for i in range(11)]
        b.tube("hot_steel", ring, 0.045, 5, kit.HAZARD, caps=False)
        for i in range(3):
            a = TAU * i / 3
            b.beam("hot_steel", c, c + (u * math.cos(a) + v * math.sin(a)) * 0.29, 0.05, color=kit.RUST_DARK)
    b.done(parent=root)
    kit.finish(root, "ph_boiler_detail1.glb", 4000, 1)


def detail2():
    root = kit.node("BoilerDetail2Model")
    b = Build("Detail")
    # Wire ties on the lagging, scale weeping from rivets, spare bolts left on the sill.
    for k in range(70):
        deg = 360.0 * noise("weep", k)
        y = SEAMS[k % 3] - 0.14
        if 250 < deg < 290 and y < 6.4:
            continue
        top = on_drum(deg, y - 0.03, 0.02)
        drop = 0.16 + 0.55 * noise("drop", k)
        w = 0.035 + 0.04 * noise("w", k)
        a = math.radians(deg)
        side = V(math.sin(a), 0, -math.cos(a)) * w
        low = on_drum(deg, y - drop, 0.02)
        b.face("hot_steel", [top - side, top + side, low], kit.RUST if k % 3 else "cfc3b0")
    for p in PATCHES:
        _faces, at = patch(Build("scratch"), *p, bolts=False, steps=1)
        deg, y, hw, hh = p[0], p[1], p[2], p[3]
        for u in (-0.55, 0.55):
            for v in (-1.0, 1.0):
                b.nut("hot_steel", at(u * (hw - 0.14), v * (hh - 0.14), 0.12), normal_at(deg, y), 0.06,
                      shade(p[5], 0.95))
    for k in range(10):
        x = -1.3 + 2.6 * noise("bolt", k)
        b.cyl("hot_steel", (x, 3.14, FACE_Z - 0.3), (x + 0.12, 3.14, FACE_Z - 0.2 - 0.2 * noise("bz", k)), 0.035, 6,
              "b0a296")
    b.done(parent=root)
    kit.finish(root, "ph_boiler_detail2.glb", 4000, 1)


def plate_extras(b, k):
    a0, a1 = JOINTS[k], JOINTS[k + 1]
    for p in PATCHES:
        deg = p[0] if p[0] >= a0 else p[0] + 360.0
        if a0 <= deg < a1:
            patch(b, *p, steps=1, corners=True)
    whistle_at = None
    if a0 <= 270.0 < a1:
        gauge(b)
    if a0 <= 332.0 < a1:
        hatch(b)
    if a0 <= 360.0 < a1:
        beside_nozzle(b)
    if a0 <= 72.0 + 360.0 * (a0 > 72.0) < a1:
        chimney(b)
    if a0 <= 226.0 < a1:
        whistle_at = whistle_stub(b)
        whistle(b, whistle_at)


def wreck():
    kit.LOD = 0.42
    root = kit.node("BoilerWreckModel")
    for k in range(5):
        b = Build("Plate%d" % (k + 1))
        plate = shell(b, k, YS_BREAK, 9 if k == FRONT_PLATE else 6, 6.0, True)
        for y in SEAMS:
            plate += ring_seam(b, k, y, 5)
        seam_bolts(b, k, plate, spacing=2.0, step=1.0, torn=True)
        plate_extras(b, k)
        hot = b.p.slots.index("hot_steel")
        b.tint([f for f in b.all_faces() if f.material_index == hot and abs(math.hypot(
            f.calc_center_median().x, f.calc_center_median().y) - radius(f.calc_center_median().z)) < 0.1], weather)
        mid = on_drum((JOINTS[k] + JOINTS[k + 1]) / 2.0, 6.4, -0.1)
        b.done(origin=mid, parent=root)
    b = Build("Firebox")
    firebox(b, True)
    door(b, swing=115.0)
    dish(b)
    legs(b)
    # The torn skirt of the drum still on its feet.
    for k in range(5):
        a0, a1 = JOINTS[k], JOINTS[k + 1]
        cols = 5
        outer, inner = [], []
        for i in range(3):
            row_o, row_i = [], []
            for j in range(cols + 1):
                deg = a1 - (a1 - a0) * j / cols
                front = abs((deg - 270.0 + 180.0) % 360.0 - 180.0) < 24.0
                top = 3.3 if front else 3.55 + 1.15 * noise("skirt", k if j else (k - 1) % 5, j % cols)
                y = 3.2 + (top - 3.2) * i / 2.0
                row_o.append(on_drum(deg, y))
                row_i.append(on_drum(deg, y, -0.18))
            outer.append(row_o)
            inner.append(row_i)
        faces = b.sheet("hot_steel", outer, inner, kit.STEEL_DARK, inner_color="241a17", edge_color="c2b2a6",
                        smooth=False)
        b.tint(faces, weather)
    b.done(origin=(0, 0, 0), parent=root)
    b = Build("FireGlow")
    coal_bed(b)
    b.done(origin=(0, 3.5, -4.5), parent=root)
    kit.finish(root, "ph_boiler_break.glb", 7000, 23)


whole()
detail1()
detail2()
wreck()
