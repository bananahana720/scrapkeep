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


def flange(b, mat, at, axis, r_in, r_out, thick, color, segs, bolts=0, bolt_r=0.1, bolt_color=None, bolt_mat=None):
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
    for k in range(bolts):
        t = TAU * (k + 0.5) / bolts
        p = at + (u * math.cos(t) + v * math.sin(t)) * ((r_in + r_out) / 2 + (r_out - r_in) * 0.08)
        for s in (-1, 1):
            b.rivet(bolt_mat or mat, p + a * (s * thick / 2), a * s, bolt_r, bolt_color or color, h=bolt_r, sides=6)
    return faces


# Seven-segment strokes in a 1 x 2 cell, broken at the joints like a stencil.
STROKES = {"a": ((0.1, 2.0), (0.9, 2.0)), "b": ((1.0, 1.9), (1.0, 1.1)), "c": ((1.0, 0.9), (1.0, 0.1)),
           "d": ((0.1, 0.0), (0.9, 0.0)), "e": ((0.0, 0.9), (0.0, 0.1)), "f": ((0.0, 1.9), (0.0, 1.1)),
           "g": ((0.1, 1.0), (0.9, 1.0))}
DIGITS = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc",
          "8": "abcdefg", "9": "abcdfg"}


def stencil(b, text, z_mid, angle, height=1.3, color=None, r=WR):
    """Paints a number round the shoulder of a pipe running along z, read from +x. angle is the
    centre of the digits, degrees down from the crown towards +x."""
    cell = height / 2.0
    width, gap = cell, cell * 0.55
    total = len(text) * width + (len(text) - 1) * gap
    thick = cell * 0.24

    def on(z, up):
        a = math.radians(angle) + (height / 2 - up) / r
        return V((r + 0.012) * math.sin(a), (r + 0.012) * math.cos(a), z)

    for i, ch in enumerate(text):
        # Reading left to right from +x runs towards -z.
        left = z_mid + total / 2 - i * (width + gap)
        for key in DIGITS[ch]:
            (x0, y0), (x1, y1) = STROKES[key]
            if y0 == y1:
                lo, hi = sorted((x0, x1))
                za, zb = left - lo * cell, left - hi * cell
                h0, h1 = y0 * cell - thick / 2, y0 * cell + thick / 2
                b.face("paint", [on(za, h0), on(zb, h0), on(zb, h1), on(za, h1)], color or kit.ENAMEL)
            else:
                lo, hi = sorted((y0, y1))
                z = left - x0 * cell
                za, zb = z + thick / 2, z - thick / 2
                for s in range(2):
                    h0 = (lo + (hi - lo) * s / 2) * cell
                    h1 = (lo + (hi - lo) * (s + 1) / 2) * cell
                    b.face("paint", [on(za, h0), on(zb, h0), on(zb, h1), on(za, h1)], color or kit.ENAMEL)


def water_paint(pos, c):
    """Kept paint: dust settled on the crown, a slightly tired underside, nothing running."""
    c = toward(c, (1.0, 1.0, 0.96), max(0.0, pos.y / WR - 0.55))
    return toward(c, kit.TEAL_DARK, max(0.0, -pos.y / WR - 0.35) * 1.2)


def water_body(b, path, segs=24):
    b.tube("teal_paint", path, WR, segs, kit.TEAL, caps=False)
    b.tube("teal_paint", list(reversed(path)), WR - 0.18, 16, TEAL_IN, caps=False)


def water_flange(b, at, axis, segs=24, bolts=14):
    flange(b, "teal_paint", at, axis, WR - 0.18, WR + 0.3, 0.3, kit.TEAL_DARK, segs, bolts, 0.12, "c9c4b4", "paint")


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
        b.lathe("paint", (0, 0, z), [(WR + 0.008, -0.09), (WR + 0.008, 0.09)], 24, kit.ENAMEL, rot=(90, 0, 0))

    def shoulder(z, a, out=0.02):
        return V((WR + out) * math.sin(math.radians(a)), (WR + out) * math.cos(math.radians(a)), z)

    b.face("paint", [shoulder(5.45, 62), shoulder(4.55, 62), shoulder(4.55, 48), shoulder(5.45, 48)], kit.BRASS)
    for k in range(3):
        b.face("paint", [shoulder(5.3, 59 - 4 * k, 0.03), shoulder(4.7 + 0.15 * k, 59 - 4 * k, 0.03),
                         shoulder(4.7 + 0.15 * k, 57.6 - 4 * k, 0.03), shoulder(5.3, 57.6 - 4 * k, 0.03)], "6b5322")
    for z, a in ((4.62, 63.5), (5.38, 63.5), (4.62, 46.5), (5.38, 46.5)):
        b.rivet("paint", shoulder(z, a), shoulder(0, a, 0), 0.04, "e2c070")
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
    b.lathe("paint", mid, [(WR + 0.008, -0.09), (WR + 0.008, 0.09)], 24, kit.ENAMEL, rot=(90, 22.5, 0))
    kit.node("End", end, root).rotation_euler = (0, 0, math.radians(45))
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_elbow.glb", 2000, 2)


def water_collar():
    root = kit.node("WaterPipeCollarModel")
    b = Build("Collar")
    b.tube("teal_paint", [V(0, 0, -0.45), V(0, 0, 0.45)], WR + 0.14, 24, kit.TEAL_DARK, caps=False)
    for z in (-0.5, 0.5):
        flange(b, "teal_paint", (0, 0, z), (0, 0, 1), WR - 0.02, WR + 0.34, 0.2, kit.TEAL_DARK, 24, 16, 0.1,
               "c9c4b4", "paint")
    for k in range(6):
        t = TAU * k / 6 + 0.25
        d = V(math.cos(t), math.sin(t), 0)
        b.beam("paint", d * (WR + 0.24) + V(0, 0, -0.6), d * (WR + 0.24) + V(0, 0, 0.6), 0.09, color="b9b4a4")
        for z in (-0.62, 0.62):
            b.rivet("paint", d * (WR + 0.24) + V(0, 0, z), (0, 0, z), 0.1, "8a857a", sides=6)
    b.tint(b.all_faces(), water_paint)
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_collar.glb", 2000, 2)


def water_split():
    root = kit.node("WaterPipeSplitModel")
    for name, mid_deg in (("HalfA", 90.0), ("HalfB", 270.0)):
        b = Build(name)
        cols, rows = 12, 10
        outer, inner = [], []
        for i in range(rows + 1):
            z = 0.3 + 9.4 * i / rows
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
        faces = b.sheet("teal_paint", outer, inner, kit.TEAL, inner_color="5a4636", edge_color="c8d2c8")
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
            b.poly_solid("teal_paint", [base - side + lift, base + side + lift, tip + lift * 2.2],
                         [base - side, base + side, tip + lift], kit.TEAL_DARK)
    b.done(parent=root)
    kit.finish(root, "ph_water_pipe_split.glb", 6000, 23)


def steam_skin(pos, c):
    c = toward(c, kit.RUST, max(0.0, noise("srust", int(pos.z * 1.7), int(pos.x * 2), int(pos.y * 2)) - 0.45) * 1.3)
    return toward(c, "241c1a", max(0.0, -pos.y / SR - 0.4) * 0.6)


def lagging(b, path_at, s0, s1, key, segs=12, colour=kit.CLOTH):
    """Dirty cloth wound round the run between two distances along it, tied off with wire."""
    n = max(3, int((s1 - s0) / 0.32))
    path, radii = [], []
    for i in range(n + 1):
        s = s0 + (s1 - s0) * i / n
        path.append(path_at(s)[0])
        swell = 0.13 + 0.09 * noise(key, i)
        radii.append(SR + (swell if i % 2 else swell * 0.45) - (0.08 if i in (0, n) else 0.0))
    tones = [colour, kit.CLOTH_DIRTY, shade(colour, 0.86), kit.CLOTH_DIRTY, shade(colour, 1.08)]
    b.tube("paint", path, radii, segs, colour, smooth=False, caps=False,
           color_at=lambda i: tones[int(noise(key, "t", i) * len(tones))])
    for k, s in enumerate((s0 + 0.18, s1 - 0.18)):
        at, d = path_at(s)
        i = int(round((s - s0) / (s1 - s0) * n))
        r = radii[i] + 0.012
        a, u, v = frame(d)
        ring = [at + (u * math.cos(TAU * j / segs) + v * math.sin(TAU * j / segs)) * r for j in range(0, segs + 1, 2)]
        b.tube("hot_steel", ring, 0.034, 3, "3a302a", caps=False)
    # A loose end flapping off the bottom.
    at, d = path_at(s0 + (s1 - s0) * (0.3 + 0.4 * noise(key, "tail")))
    top = at + V(0, -(SR + 0.1), 0)
    a, u, v = frame(d)
    drop = 0.55 + 0.45 * noise(key, "len")
    # Frayed: a hem torn in three uneven steps, both sides drawn.
    rag = [top + a * 0.45, top - a * 0.45, top - a * 0.5 + V(0, -drop * 0.75, 0) + u * 0.18,
           top - a * 0.16 + V(0, -drop * 0.55, 0) + u * 0.16, top + a * 0.02 + V(0, -drop, 0) + u * 0.22,
           top + a * 0.22 + V(0, -drop * 0.5, 0) + u * 0.15, top + a * 0.4 + V(0, -drop * 0.82, 0) + u * 0.18]
    for side in (1, -1):
        b.face("paint", rag if side > 0 else list(reversed(rag)), kit.CLOTH_DIRTY)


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
        b.rivet("hot_steel", (x, HANG - 0.18, z), (0, -1, 0), 0.08, "b09a86")


def hanger_bodge(b, z):
    """A bent bar, a turnbuckle and a length of rope, none of them meant for this."""
    ring = [V((SR + 0.2) * math.sin(TAU * j / 10), (SR + 0.2) * math.cos(TAU * j / 10), z + 0.1 * (j % 2))
            for j in range(11)]
    b.tube("paint", ring, 0.07, 4, kit.ROPE, caps=False)
    b.tube("paint", [V(0.05, SR + 0.2, z), V(0.3, 2.4, z + 0.12), V(0.12, 3.1, z)], 0.075, 5, kit.ROPE)
    b.box("hot_steel", (0.2, 0.55, 0.2), (0.12, 3.25, z), kit.STEEL_PALE)
    b.tube("hot_steel", [V(0.12, 3.4, z), V(-0.35, 4.1, z - 0.1), V(-0.3, HANG, z - 0.1)], 0.07, 5, "6a4a38")
    b.beam("hot_steel", (-1.0, HANG - 0.1, z - 0.35), (0.45, HANG - 0.06, z + 0.1), 0.2, color=kit.WOOD_DARK)


def straight_at(s):
    return V(0, 0, s), V(0, 0, 1)


def steam_pipe(b, path, segs=12, inner=True):
    b.tube("hot_steel", path, SR, segs, kit.STEEL_PALE, caps=False)
    if inner:
        b.tube("hot_steel", list(reversed(path)), SR - 0.1, 10, "14100f", caps=False)


def steam_flange(b, at, axis, bolts=6, color=kit.RUST):
    flange(b, "hot_steel", at, axis, SR - 0.1, SR + 0.24, 0.16, color, 12, bolts, 0.09, "b8a393")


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
        b.nut("hot_steel", (0.6 * math.cos(a), 1.68, 1.3 + 0.6 * math.sin(a)), (0, 1, 0), 0.07, "b8a393")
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
                b.face("paint", [base - side, base + side, tip], kit.CLOTH_DIRTY)
                b.face("paint", [base + side, base - side, tip], kit.CLOTH_DIRTY)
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
