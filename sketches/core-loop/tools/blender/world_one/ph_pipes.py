"""The powerhouse's two pipe sets: the old river main the station was built with, and the steam
main the Fleet hung in after it. One was painted, numbered and looked after; the other was lagged in
rags and slung from the roof with whatever was in the yard.

Every run starts at the origin and heads +z with its axis at y 0. A `End` marker sits on the far
face, turned the way the run leaves.

  ph_water_pipe_straight.glb  4 m across, 10 m. The station numbers are on the +x shoulder, 1.75 m
                              from each end, where the boiler's front saddles land on them.
  ph_water_pipe_elbow.glb     45 degrees towards +x
  ph_water_pipe_collar.glb    a bolted coupling, centred on the origin
  ph_water_pipe_split.glb     HalfA and HalfB, the straight split lengthwise, and the Stumps left
  ph_steam_main_straight.glb  1.6 m across, 8 m; hangers reach 5.5 m up
  ph_steam_main_elbow.glb     90 degrees towards +x
  ph_steam_main_valve.glb     2.6 m; `Wheel` turns on its stem
  ph_steam_main_split.glb     SideA and SideB: the straight torn apart at its middle flange
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph_kit as kit
from ph_kit import Build, V, noise, mix, shade, toward, TAU

WR = 2.0
SR = 0.8
HANG = 5.5
TEAL_IN = (0.24, 0.28, 0.27)


def frame(axis):
    a = V(axis).normalized()
    u = V(0, 1, 0).cross(a)
    u = u.normalized() if u.length > 1e-6 else V(1, 0, 0)
    return a, u, a.cross(u).normalized()


def flange(b, mat, at, axis, r_in, r_out, thick, color, segs, bolts=0, bolt_r=0.1, bolt_color=None, bolt_mat=None,
           drip_mat=None, drip_color=None):
    """A bolted rim round a pipe end."""
    a, u, v = frame(axis)
    at = V(at)

    def ring(r, s):
        return [at + a * s + (u * math.cos(TAU * k / segs) + v * math.sin(TAU * k / segs)) * r for k in range(segs)]

    loops = [ring(r_in, -thick / 2), ring(r_out, -thick / 2), ring(r_out, thick / 2), ring(r_in, thick / 2)]
    verts = [[b.bm.verts.new(kit.g(q)) for q in loop] for loop in loops]
    faces = []
    for i in range(4):
        for k in range(segs):
            j = (k + 1) % segs
            faces.append(b.bm.faces.new((verts[i][k], verts[i][j], verts[(i + 1) % 4][j], verts[(i + 1) % 4][k])))
    b.p.paint(faces, mat, color)
    down = V(0, -1, 0) + a * a.y
    down = down.normalized() if down.length > 0.2 else None

    def on_rim(q):
        return r_in + 0.01 <= (q - at - a * (q - at).dot(a)).length <= r_out - 0.005

    for k in range(bolts):
        t = TAU * (k + 0.5) / bolts
        p = at + (u * math.cos(t) + v * math.sin(t)) * ((r_in + r_out) / 2 + (r_out - r_in) * 0.08)
        for s in (-1, 1):
            face = p + a * (s * thick / 2)
            drip = None
            if down is not None:
                run = bolt_r * (2.6 + 1.6 * noise("run", k, s, int(at.z * 10)))
                while run > bolt_r * 1.4 and not on_rim(face + down * run):
                    run -= bolt_r * 0.3
                if on_rim(face + down * run):
                    top = face + a * (s * 0.006)
                    drip = [(top + down * bolt_r * 0.8, bolt_r * 0.55), (top + down * run, 0.0)]
            b.bolt(bolt_mat or mat, face, a * s, bolt_r, bolt_color or color, drip=drip, drip_color=drip_color,
                   drip_mat=drip_mat)
    return faces


def arc(cx, cy, rx, ry, a0, a1, steps=6):
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / steps)),
             cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / steps))) for i in range(steps + 1)]


# Brush paths through a 1 x 2 cell, broken where a cut stencil needs its bridges.
DIGITS = {
    "1": [[(0.18, 1.48), (0.3, 1.68), (0.46, 1.8)], [(0.67, 1.86), (0.67, 0.06)]],
    "4": [[(0.56, 1.88), (0.14, 0.98), (0.09, 0.8), (0.14, 0.66), (0.28, 0.61), (0.5, 0.61)],
          [(0.76, 1.92), (0.76, 0.06)], [(0.98, 0.61), (1.08, 0.61)]],
    "7": [[(0.06, 1.84), (0.64, 1.84), (0.8, 1.81), (0.9, 1.71), (0.9, 1.56), (0.74, 1.22)],
          [(0.62, 0.96), (0.3, 0.08)]],
    "8": [arc(0.5, 1.48, 0.33, 0.37, 112, 248), arc(0.5, 1.48, 0.33, 0.37, -68, 68),
          arc(0.5, 0.56, 0.39, 0.41, 112, 248), arc(0.5, 0.56, 0.39, 0.41, -68, 68)],
}


def stencil(b, text, z_mid, angle, height=1.3, color=None, r=WR):
    """Paints a number round the shoulder of a pipe running along z, read from +x. angle is the
    centre of the digits, degrees down from the crown towards +x."""
    cell = height / 2.0
    width, gap = cell, cell * 0.55
    total = len(text) * width + (len(text) - 1) * gap
    half = 0.14
    enamel = color or kit.ENAMEL

    def on(left, q, out):
        a = math.radians(angle) + (height / 2 - q[1] * cell) / r
        return V((r + out) * math.sin(a), (r + out) * math.cos(a), left - q[0] * cell)

    def along(path):
        fine = [path[0]]
        for p, q in zip(path, path[1:]):
            n = max(1, int(math.ceil(math.dist(p, q) / 0.4)))
            fine += [(p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n) for i in range(1, n + 1)]
        return fine

    for i, ch in enumerate(text):
        # Reading left to right from +x runs towards -z.
        left = z_mid + total / 2 - i * (width + gap)
        for s, path in enumerate(DIGITS[ch]):
            pts = along(path)
            dirs = []
            for p, q in zip(pts, pts[1:]):
                d = math.dist(p, q)
                dirs.append(((q[0] - p[0]) / d, (q[1] - p[1]) / d))
            rims = []
            for k, p in enumerate(pts):
                t0, t1 = dirs[max(k - 1, 0)], dirs[min(k, len(dirs) - 1)]
                tx, ty = t0[0] + t1[0], t0[1] + t1[1]
                d = math.hypot(tx, ty)
                nx, ny = -ty / d, tx / d
                w = half / max(0.6, nx * -t0[1] + ny * t0[0])
                rims.append(((p[0] - nx * w, p[1] - ny * w), (p[0] + nx * w, p[1] + ny * w)))
            tone = mix(enamel, "7f9a8e", 0.4 * noise("wear", ch, int(z_mid), i, s))
            for k in range(len(pts) - 1):
                (lo0, hi0), (lo1, hi1) = rims[k], rims[k + 1]
                b.face("flat_paint", [on(left, q, 0.012) for q in (lo0, lo1, hi1, hi0)], tone)
            # Rounded ends.
            for end, sign, t in ((0, -1.0, dirs[0]), (len(pts) - 1, 1.0, dirs[-1])):
                p, (lo, hi) = pts[end], rims[end]
                tx, ty = t[0] * sign, t[1] * sign
                nose = [(p[0] + tx * half * 0.8 + (q[0] - p[0]) * 0.55, p[1] + ty * half * 0.8 + (q[1] - p[1]) * 0.55)
                        for q in (lo, hi)]
                fan = [lo, nose[0], nose[1], hi] if sign > 0 else [hi, nose[1], nose[0], lo]
                b.face("flat_paint", [on(left, q, 0.012) for q in fan], tone)
            # Flaked paint: the pipe's own teal showing through.
            if noise("chip", ch, int(z_mid), i, s) > 0.45:
                k = int(noise("where", ch, i, s) * (len(pts) - 1))
                cx = pts[k][0] + (noise("cx", ch, i, s) - 0.5) * half
                cy = pts[k][1] + (noise("cy", ch, i, s) - 0.5) * half
                flake = [(cx + 0.09 * math.cos(TAU * j / 5) * (0.4 + noise("f", ch, i, s, j)),
                          cy + 0.09 * math.sin(TAU * j / 5) * (0.4 + noise("g", ch, i, s, j))) for j in range(5)]
                b.face("teal_paint", [on(left, q, 0.017) for q in flake], kit.TEAL)


def water_paint(pos, c):
    """Kept paint: dust settled on the crown, a slightly tired underside, nothing running."""
    c = toward(c, (1.0, 1.0, 0.96), max(0.0, pos.y / WR - 0.55))
    return toward(c, kit.TEAL_DARK, max(0.0, -pos.y / WR - 0.35) * 1.2)


def water_body(b, path, segs=24):
    b.tube("teal_paint", path, WR, segs, kit.TEAL, caps=False)
    b.tube("teal_paint", path, WR - 0.18, 16, TEAL_IN, caps=False, inward=True)


def water_flange(b, at, axis, segs=24, bolts=14):
    flange(b, "teal_paint", at, axis, WR - 0.18, WR + 0.3, 0.3, kit.TEAL_DARK, segs, bolts, 0.12,
           shade(kit.TEAL_DARK, 1.12), drip_mat="flat_paint", drip_color="7d5a40")


def water_straight():
    root = kit.node("WaterPipeStraightModel")
    b = Build("Pipe")
    water_body(b, [V(0, 0, 0), V(0, 0, 3.3), V(0, 0, 6.7), V(0, 0, 10.0)])
    water_flange(b, (0, 0, 0.15), (0, 0, 1))
    water_flange(b, (0, 0, 9.85), (0, 0, 1))
    b.tint(b.all_faces(), water_paint)
    stencil(b, "147", 8.25, 46.0, 1.2)
    stencil(b, "148", 1.75, 46.0, 1.2)
    # A white datum band either side of the middle, and the maker's brass plate between them.
    for z in (4.0, 6.0):
        b.lathe("flat_paint", (0, 0, z), [(WR + 0.008, -0.09), (WR + 0.008, 0.09)], 24, kit.ENAMEL, rot=(90, 0, 0))

    def shoulder(z, a, out=0.02):
        return V((WR + out) * math.sin(math.radians(a)), (WR + out) * math.cos(math.radians(a)), z)

    b.face("flat_paint", [shoulder(5.45, 62), shoulder(4.55, 62), shoulder(4.55, 48), shoulder(5.45, 48)], kit.BRASS)
    for k in range(3):
        b.face("flat_paint", [shoulder(5.3, 59 - 4 * k, 0.03), shoulder(4.7 + 0.15 * k, 59 - 4 * k, 0.03),
                         shoulder(4.7 + 0.15 * k, 57.6 - 4 * k, 0.03), shoulder(5.3, 57.6 - 4 * k, 0.03)], "6b5322")
    for z, a in ((4.62, 63.5), (5.38, 63.5), (4.62, 46.5), (5.38, 46.5)):
        b.bolt("flat_paint", shoulder(z, a), shoulder(0, a, 0), 0.05, "b08a40")
    kit.node("End", (0, 0, 10.0), root)
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_straight.glb", 2000, 2)


def arc_path(radius, degrees, steps, start=0.0, end=None):
    """An elbow from the origin, heading +z and turning towards +x."""
    end = degrees if end is None else end
    out = []
    for i in range(steps + 1):
        a = math.radians(start + (end - start) * i / steps)
        out.append(V(radius * (1 - math.cos(a)), 0, radius * math.sin(a)))
    return out


def arc_dir(degrees):
    a = math.radians(degrees)
    return V(math.sin(a), 0, math.cos(a))


def water_elbow():
    root = kit.node("WaterPipeElbowModel")
    b = Build("Pipe")
    water_body(b, arc_path(7.0, 45.0, 6))
    water_flange(b, (0, 0, 0.15), (0, 0, 1))
    end = arc_path(7.0, 45.0, 1)[-1]
    water_flange(b, end - arc_dir(45) * 0.15, arc_dir(45))
    b.tint(b.all_faces(), water_paint)
    mid = arc_path(7.0, 45.0, 2)[1]
    a, u, v = frame(arc_dir(22.5))
    b.lathe("flat_paint", mid, [(WR + 0.008, -0.09), (WR + 0.008, 0.09)], 24, kit.ENAMEL, rot=(90, 22.5, 0))
    kit.node("End", end, root).rotation_euler = (0, 0, math.radians(45))
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_elbow.glb", 2000, 2)


def water_collar():
    root = kit.node("WaterPipeCollarModel")
    b = Build("Collar")
    b.tube("teal_paint", [V(0, 0, -0.45), V(0, 0, 0.45)], WR + 0.14, 24, kit.TEAL_DARK, caps=False)
    for z in (-0.5, 0.5):
        flange(b, "teal_paint", (0, 0, z), (0, 0, 1), WR - 0.02, WR + 0.34, 0.2, kit.TEAL_DARK, 24, 16, 0.1,
               shade(kit.TEAL_DARK, 1.12), drip_mat="flat_paint", drip_color="7d5a40")
    for k in range(6):
        t = TAU * k / 6 + 0.25
        d = V(math.cos(t), math.sin(t), 0)
        b.beam("flat_paint", d * (WR + 0.24) + V(0, 0, -0.6), d * (WR + 0.24) + V(0, 0, 0.6), 0.09, color="b9b4a4")
        for z in (-0.62, 0.62):
            b.bolt("flat_paint", d * (WR + 0.24) + V(0, 0, z), (0, 0, z), 0.1, "77736a")
    b.tint(b.all_faces(), water_paint)
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_collar.glb", 2000, 2)


def water_split():
    root = kit.node("WaterPipeSplitModel")
    for name, mid_deg in (("HalfA", 90.0), ("HalfB", 270.0)):
        b = Build(name)
        cols, rows = 12, 10
        outer, inner = [], []
        # Rows run towards -z: that way up, with j to the right, the outer skin faces out.
        for i in range(rows + 1):
            z = 9.7 - 9.4 * i / rows
            tear_lo = (noise("split", round(mid_deg - 90) % 360, i) - 0.5) * 22.0
            tear_hi = (noise("split", round(mid_deg + 90) % 360, i) - 0.5) * 22.0
            row_o, row_i = [], []
            for j in range(cols + 1):
                # Degrees down from the crown towards +x; j runs right as seen from outside.
                a = math.radians(mid_deg - 90 + tear_lo + (180 - tear_lo + tear_hi) * j / cols)
                d = V(math.sin(a), math.cos(a), 0)
                row_o.append(d * WR + V(0, 0, z))
                row_i.append(d * (WR - 0.18) + V(0, 0, z))
            outer.append(row_o)
            inner.append(row_i)
        # The torn rim is bare steel, so the thickness of the plate reads.
        faces = b.sheet("teal_paint", outer, inner, kit.TEAL, inner_color="5a4636", edge_color="b7a48f",
                        edge_mat="flat_paint")
        b.tint([f for f in faces if f.material_index == 0], water_paint)
        if name == "HalfA":
            stencil(b, "147", 8.25, 46.0, 1.2)
            stencil(b, "148", 1.75, 46.0, 1.2)
        mid = math.radians(mid_deg)
        b.done(origin=(math.sin(mid) * 1.3, math.cos(mid) * 1.3, 5.0), parent=root)
    b = Build("Stumps")
    for z0, z1, key in ((0.0, 0.3, "s0"), (10.0, 9.7, "s1")):
        water_flange(b, (0, 0, (z0 + z1) / 2), (0, 0, 1), segs=20, bolts=10)
        # Teeth of torn plate still held in the rim.
        for k in range(14):
            a = TAU * (k + noise(key, k) * 0.6) / 14
            d = V(math.sin(a), math.cos(a), 0)
            side = V(math.cos(a), -math.sin(a), 0) * (0.16 + 0.22 * noise(key, "w", k))
            tip = d * (WR - 0.05) + V(0, 0, z1 + (z1 - z0) * (1.0 + 3.0 * noise(key, "l", k)))
            base = d * (WR - 0.05) + V(0, 0, z1)
            lift = d * 0.12
            one, two = (side, -side) if z1 > z0 else (-side, side)
            b.poly_solid("teal_paint", [base + one + lift, base + two + lift, tip + lift * 2.2],
                         [base + one, base + two, tip + lift], kit.TEAL_DARK)
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_split.glb", 6000, 23)


def steam_skin(pos, c):
    c = toward(c, kit.RUST, max(0.0, noise("srust", int(pos.z * 1.7), int(pos.x * 2), int(pos.y * 2)) - 0.45) * 1.3)
    return toward(c, "241c1a", max(0.0, -pos.y / SR - 0.4) * 0.6)


# Lagging is paler than the kit's cloth: it has to read as cloth, not pipe, on the shaded side.
LAG = "dcb886"
LAG_DIRTY = "a68258"


def lagging(b, path_at, s0, s1, key, segs=12, colour=LAG):
    """Dirty cloth wound round the run between two distances along it, tied off with wire."""
    n = max(3, int((s1 - s0) / 0.32))
    path, radii = [], []
    for i in range(n + 1):
        s = s0 + (s1 - s0) * i / n
        path.append(path_at(s)[0])
        radii.append(SR + 0.06 + 0.2 * noise(key, i) - (0.08 if i in (0, n) else 0.0))
    tones = [colour, LAG_DIRTY, shade(colour, 0.86), LAG_DIRTY, shade(colour, 1.08)]
    b.tube("flat_paint", path, radii, segs, colour, smooth=True, caps=False,
           color_at=lambda i: tones[int(noise(key, "t", i) * len(tones))])
    for k, s in enumerate((s0 + 0.18, s1 - 0.18)):
        at, d = path_at(s)
        i = int(round((s - s0) / (s1 - s0) * n))
        r = radii[i] + 0.012
        a, u, v = frame(d)
        ring = [at + (u * math.cos(TAU * j / segs) + v * math.sin(TAU * j / segs)) * r for j in range(0, segs + 1, 2)]
        b.tube("hot_steel", ring, 0.034, 3, "3a302a", caps=False)
    # A loose end hanging off the bottom, its hem sagging unevenly.
    at, d = path_at(s0 + (s1 - s0) * (0.3 + 0.4 * noise(key, "tail")))
    top = at + V(0, -(SR + 0.1), 0)
    a, u, v = frame(d)
    drop = 0.22 + 0.2 * noise(key, "len")

    def hem(along, fall, out):
        return top + a * along + V(0, -drop * fall, 0) + u * out

    rag = [hem(0.34, 0.0, 0.0), hem(-0.34, 0.0, 0.0), hem(-0.38, 0.86, 0.14), hem(-0.14, 1.0, 0.2),
           hem(0.1, 0.9, 0.17), hem(0.3, 0.97, 0.12)]
    for side in (1, -1):
        b.face("flat_paint", rag if side > 0 else list(reversed(rag)), LAG_DIRTY)


def chain(b, x, z, y0, y1):
    n = int((y1 - y0) / 0.4)
    for i in range(n):
        y = y0 + (y1 - y0) * (i + 0.5) / n
        h = (y1 - y0) / n * 1.3
        if i % 2:
            b.box("hot_steel", (0.2, h, 0.06), (x, y, z), "4a3c34")
        else:
            b.box("hot_steel", (0.06, h, 0.2), (x, y, z), "3c3029")


def band(b, z, r=SR + 0.06, color="5a4a40", mat="hot_steel"):
    ring = [V(r * math.sin(TAU * j / 14), r * math.cos(TAU * j / 14), z) for j in range(15)]
    b.tube(mat, ring, 0.075, 4, color, caps=False)


def hanger_chain(b, z):
    band(b, z)
    chain(b, 0.0, z, SR + 0.05, HANG - 0.2)
    b.box("hot_steel", (0.9, 0.16, 0.5), (0, HANG - 0.1, z), kit.RUST_DARK)
    for x in (-0.3, 0.3):
        b.bolt("hot_steel", (x, HANG - 0.18, z), (0, -1, 0), 0.09, shade(kit.RUST_DARK, 1.2))


def hanger_bodge(b, z):
    """A bent bar, a turnbuckle and a length of rope, none of them meant for this."""
    ring = [V((SR + 0.06) * math.sin(TAU * j / 10), (SR + 0.06) * math.cos(TAU * j / 10), z + 0.1 * (j % 2))
            for j in range(11)]
    b.tube("flat_paint", ring, 0.07, 4, kit.ROPE, caps=False)
    b.tube("flat_paint", [V(0.05, SR + 0.06, z), V(0.3, 2.4, z + 0.12), V(0.12, 3.1, z)], 0.075, 5, kit.ROPE)
    b.box("hot_steel", (0.2, 0.55, 0.2), (0.12, 3.25, z), kit.STEEL_PALE)
    b.tube("hot_steel", [V(0.12, 3.4, z), V(-0.35, 4.1, z - 0.1), V(-0.3, HANG, z - 0.1)], 0.07, 5, "6a4a38")
    b.beam("hot_steel", (-1.0, HANG - 0.1, z - 0.35), (0.45, HANG - 0.06, z + 0.1), 0.2, color=kit.WOOD_DARK)


def straight_at(s):
    return V(0, 0, s), V(0, 0, 1)


def steam_pipe(b, path, segs=12, inner=True):
    b.tube("hot_steel", path, SR, segs, kit.STEEL_PALE, caps=False)
    if inner:
        b.tube("hot_steel", path, SR - 0.1, 10, "14100f", caps=False, inward=True)


def steam_flange(b, at, axis, bolts=5, color=kit.RUST):
    flange(b, "hot_steel", at, axis, SR - 0.1, SR + 0.24, 0.16, color, 12, bolts, 0.09, shade(color, 1.14),
           drip_color=shade(kit.RUST_DARK, 0.9))


def steam_straight():
    root = kit.node("SteamMainStraightModel")
    b = Build("Pipe")
    steam_pipe(b, [V(0, 0, s) for s in (0.0, 2.0, 4.0, 6.0, 8.0)])
    steam_flange(b, (0, 0, 0.08), (0, 0, 1))
    steam_flange(b, (0, 0, 7.92), (0, 0, 1))
    steam_flange(b, (0, 0, 4.0), (0, 0, 1), color=kit.RUST_DARK)
    b.tint(b.all_faces(), steam_skin)
    lagging(b, straight_at, 0.55, 3.45, "l0")
    lagging(b, straight_at, 4.5, 6.6, "l1", colour="8f8b7a")
    hanger_chain(b, 1.5)
    hanger_bodge(b, 6.9)
    kit.node("End", (0, 0, 8.0), root)
    b.done(parent=root)
    kit.finish(root, "ph_steam_main_straight.glb", 2000, 2)


def elbow_at(s, radius=2.4):
    a = s / radius
    return V(radius * (1 - math.cos(a)), 0, radius * math.sin(a)), V(math.sin(a), 0, math.cos(a))


def steam_elbow():
    root = kit.node("SteamMainElbowModel")
    b = Build("Pipe")
    steam_pipe(b, arc_path(2.4, 90.0, 9))
    steam_flange(b, (0, 0, 0.08), (0, 0, 1))
    end = arc_path(2.4, 90.0, 1)[-1]
    steam_flange(b, end - V(0.08, 0, 0), (1, 0, 0))
    b.tint(b.all_faces(), steam_skin)
    length = 2.4 * math.pi / 2
    lagging(b, elbow_at, 0.4, length - 0.5, "e0")
    kit.node("End", end, root).rotation_euler = (0, 0, math.radians(90))
    b.done(parent=root)
    kit.finish(root, "ph_steam_main_elbow.glb", 2000, 2)


def steam_valve():
    root = kit.node("SteamMainValveModel")
    b = Build("Body")
    steam_pipe(b, [V(0, 0, 0), V(0, 0, 0.6)])
    steam_pipe(b, [V(0, 0, 2.0), V(0, 0, 2.6)])
    steam_flange(b, (0, 0, 0.08), (0, 0, 1))
    steam_flange(b, (0, 0, 2.52), (0, 0, 1))
    b.tint(b.all_faces(), steam_skin)
    # The body: a fat casting between two rims, older iron than the pipe it sits in.
    b.tube("hot_steel", [V(0, 0, s) for s in (0.55, 0.85, 1.3, 1.75, 2.05)], [0.92, 1.12, 1.22, 1.12, 0.92], 14,
           "565058")
    for z in (0.6, 2.0):
        steam_flange(b, (0, 0, z), (0, 0, 1), bolts=10, color=kit.STEEL_DARK)
    b.cyl("hot_steel", (0, 0.9, 1.3), (0, 1.5, 1.3), 0.55, 12, "565058", smooth=False)
    b.cyl("hot_steel", (0, 1.5, 1.3), (0, 1.68, 1.3), 0.72, 12, kit.STEEL_DARK, smooth=False)
    for k in range(8):
        a = TAU * k / 8
        b.nut("hot_steel", (0.6 * math.cos(a), 1.68, 1.3 + 0.6 * math.sin(a)), (0, 1, 0), 0.07, "857872")
    for x in (-0.42, 0.42):
        b.beam("hot_steel", (x, 1.65, 1.3), (x * 0.55, 2.5, 1.3), 0.14, color=kit.STEEL_DARK)
    b.box("hot_steel", (0.75, 0.16, 0.3), (0, 2.5, 1.3), kit.STEEL_DARK)
    b.cyl("hot_steel", (0, 1.6, 1.3), (0, 2.9, 1.3), 0.09, 8, "cbbfae")
    lagging(b, straight_at, 2.02, 2.46, "v0")
    kit.node("End", (0, 0, 2.6), root)
    b.done(parent=root)
    b = Build("Wheel")
    hub = V(0, 2.82, 1.3)
    ring = [hub + V(0.95 * math.cos(TAU * j / 16), 0, 0.95 * math.sin(TAU * j / 16)) for j in range(17)]
    b.tube("hot_steel", ring, 0.1, 6, kit.HAZARD, caps=False)
    for k in range(5):
        a = TAU * k / 5
        b.beam("hot_steel", hub, hub + V(0.93 * math.cos(a), 0, 0.93 * math.sin(a)), 0.11, color=kit.RUST)
    b.cyl("hot_steel", hub + V(0, -0.12, 0), hub + V(0, 0.16, 0), 0.2, 8, kit.STEEL_DARK, smooth=False)
    b.done(origin=hub, parent=root)
    kit.finish(root, "ph_steam_main_valve.glb", 4000, 3)


def steam_split():
    root = kit.node("SteamMainSplitModel")
    for name, z0, z1, tail in (("SideA", 0.0, 4.0, 1), ("SideB", 8.0, 4.0, -1)):
        b = Build(name)
        path = [V(0, 0, z0 + (z1 - z0) * i / 2.0) for i in range(3)]
        if tail < 0:
            path = list(reversed(path))
        steam_pipe(b, path)
        steam_flange(b, (0, 0, z0 + 0.08 * tail), (0, 0, 1))
        steam_flange(b, (0, 0, z1 - 0.1 * tail), (0, 0, 1), bolts=0, color=kit.RUST_DARK)
        b.tint(b.all_faces(), steam_skin)
        if tail > 0:
            lagging(b, straight_at, 0.55, 3.45, "l0")
            hanger_chain(b, 1.5)
        else:
            lagging(b, straight_at, 4.5, 6.6, "l1", colour="8f8b7a")
            hanger_bodge(b, 6.9)
        # Sheared studs and strips of torn rag at the parted joint.
        for k in range(8):
            a = TAU * (k + 0.5) / 8
            d = V(math.sin(a), math.cos(a), 0)
            start = d * (SR + 0.1) + V(0, 0, z1 - 0.1 * tail)
            b.beam("hot_steel", start, start + V(0, 0, tail * (0.12 + 0.3 * noise(name, k))) + d * 0.08, 0.09,
                   color="d8cabb")
            if k % 2:
                base = d * (SR + 0.02) + V(0, 0, z1 - 0.3 * tail)
                side = V(math.cos(a), -math.sin(a), 0) * 0.18
                tip = base + d * (0.3 + 0.5 * noise(name, "r", k)) + V(0, -0.3, tail * 0.5)
                b.face("flat_paint", [base - side, base + side, tip], LAG_DIRTY)
                b.face("flat_paint", [base + side, base - side, tip], LAG_DIRTY)
        b.done(origin=(0, 0, (z0 + z1) / 2), parent=root)
    kit.finish(root, "ph_steam_main_split.glb", 6000, 23)


water_straight()
water_elbow()
water_collar()
water_split()
steam_straight()
steam_elbow()
steam_valve()
steam_split()
