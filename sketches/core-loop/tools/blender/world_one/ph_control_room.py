"""The bricked-up control room behind the boiler: someone left in the middle of a shift. Fits a
6 x 4 x 5 m room. Every file stands on y 0 and faces -z.

  ph_control_gauges.glb    the gauge wall and its log desk (4.2 m wide)
  ph_control_chair.glb     the chair pulled up to it
  ph_control_kettle.glb    a lagged pipe on brackets with `Kettle` standing on it; SteamOut at the spout
  ph_control_tin.glb       a shut lunch tin
  ph_control_tin_open.glb  the other one, opened and left
  ph_control_coats.glb     six hooks, five coats at one height. The sixth hook is lower and more worn
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph_kit as kit
from ph_kit import Build, V, noise, shade, toward, TAU

PLINTH = "8d877c"
BRASS = kit.BRASS
DARK = "2e2c2b"
PAPER = "d9d2bd"
INK = "3a3530"
# Mean colour each textured slot multiplies the vertex colour by in game, linear.
ALBEDO = {"soot": (0.33, 0.30, 0.28), "hot_steel": (0.66, 0.60, 0.57)}


def seen(b, mat):
    """Undoes a slot's texture darkening, so its faces show the colours they were painted."""
    i = b.p.slots.index(mat)
    k = ALBEDO[mat]
    b.tint([f for f in b.all_faces() if f.material_index == i],
           lambda _pos, c: tuple(min(1.0, x / a) for x, a in zip(c, k)))


def blotch(b, mat, at, u, v, rx, ry, color, key, sides=7):
    """A ragged flat mark lying in the plane of u and v, facing u x v."""
    at, u, v = V(at), V(u).normalized(), V(v).normalized()
    pts = [at + u * rx * (0.55 + 0.6 * noise(key, k)) * math.cos(TAU * k / sides)
           + v * ry * (0.55 + 0.6 * noise(key, "y", k)) * math.sin(TAU * k / sides) for k in range(sides)]
    return b.face(mat, pts, color)


def dial(b, x, y, z, r, needle_deg, key, red_from=200.0):
    """A brass-rimmed gauge facing -z."""
    b.cyl("flat_paint", (x, y, z), (x, y, z - 0.11), r * 1.18, 16, BRASS, smooth=False)
    b.cyl("flat_paint", (x, y, z - 0.11), (x, y, z - 0.125), r, 16, kit.ENAMEL, smooth=False)

    def at(deg, rr, lift=0.0):
        a = math.radians(deg)
        # 0 degrees is the needle's rest at lower left, running clockwise as read from the front.
        a = math.radians(225.0 - deg)
        return V(x - rr * math.cos(a), y + rr * math.sin(a), z - 0.13 - lift)

    for k in range(10):
        deg = k * 30.0
        b.beam("flat_paint", at(deg, r * 0.72), at(deg, r * 0.9), r * 0.07, 0.008, color=INK)
    for k in range(3):
        deg = red_from + 14 + k * 20
        b.beam("flat_paint", at(deg - 9, r * 0.82, 0.004), at(deg + 9, r * 0.82, 0.004), r * 0.16, 0.006, color=kit.HAZARD)
    b.beam("flat_paint", at(needle_deg + 180, r * 0.25, 0.02), at(needle_deg, r * 0.8, 0.02), r * 0.09, 0.012, color="1c1a19")
    b.cyl("flat_paint", (x, y, z - 0.13), (x, y, z - 0.165), r * 0.14, 8, BRASS, smooth=False)


def small_wheel(b, x, y, z, r, color):
    ring = [V(x + r * math.cos(TAU * k / 12), y + r * math.sin(TAU * k / 12), z) for k in range(13)]
    b.tube("flat_paint", ring, r * 0.13, 5, color, caps=False)
    for k in range(4):
        a = TAU * k / 4 + 0.4
        b.beam("flat_paint", (x, y, z), (x + r * math.cos(a), y + r * math.sin(a), z), r * 0.1, color=color)
    b.cyl("flat_paint", (x, y, z + 0.2), (x, y, z - 0.05), r * 0.14, 8, DARK)


def gauges():
    root = kit.node("ControlGaugesModel")
    b = Build("Wall")
    b.box("flat_paint", (4.3, 0.55, 0.55), (0, 0.275, 0.1), PLINTH)
    b.box("teal_paint", (4.2, 2.5, 0.28), (0, 1.8, 0.16), kit.TEAL)
    b.box("teal_paint", (4.36, 0.14, 0.36), (0, 3.1, 0.14), kit.TEAL_DARK)
    for x in (-2.08, -0.7, 0.7, 2.08):
        b.box("teal_paint", (0.1, 2.5, 0.08), (x, 1.8, -0.01), kit.TEAL_DARK)
        for y in (0.7, 1.45, 2.2, 2.9):
            b.bolt("flat_paint", (x, y, -0.05), (0, 0, -1), 0.03, "9fb0a6",
                   drip=[((x, y - 0.026, -0.052), 0.014), ((x, y - 0.11, -0.052), 0.0)])
    dial(b, 0.0, 2.35, 0.02, 0.44, 118.0, "main")
    dial(b, -1.38, 2.52, 0.02, 0.27, 40.0, "a")
    dial(b, -1.38, 1.82, 0.02, 0.27, 232.0, "b")
    dial(b, 1.38, 2.52, 0.02, 0.27, 76.0, "c")
    dial(b, 1.38, 1.82, 0.02, 0.27, 12.0, "d")
    # Station number on an enamel plate over the big gauge.
    b.box("flat_paint", (0.9, 0.2, 0.04), (0, 2.96, 0.0), kit.ENAMEL)
    for k, x in enumerate((-0.26, -0.09, 0.08, 0.25)):
        b.box("flat_paint", (0.07, 0.11, 0.02), (x, 2.96, -0.025), INK)
    small_wheel(b, -0.6, 1.5, -0.2, 0.27, "9a3f2c")
    small_wheel(b, 0.62, 1.5, -0.2, 0.2, DARK)
    for k, x in enumerate((-0.18, 0.04, 0.26)):
        b.box("flat_paint", (0.1, 0.36, 0.08), (x, 1.55, 0.0), DARK)
        top = 1.72 if k != 1 else 1.42
        b.beam("flat_paint", (x, 1.55, -0.03), (x, top, -0.26), 0.05, color="b9b2a4")
        b.lathe("flat_paint", (x, top - 0.02, -0.28), [(0.02, -0.06), (0.055, 0.0), (0.02, 0.06)], 8, "1f1b19")
    for x, c in ((-1.85, "8c3326"), (1.85, "38583c")):
        b.lathe("flat_paint", (x, 2.82, 0.025), [(0.09, 0.0), (0.075, 0.05), (0.02, 0.09)], 10, c, rot=(-90, 0, 0))
    # Impulse pipes down behind the desk.
    for x, x1 in ((-1.38, -1.7), (1.38, 1.72), (0.0, 0.34)):
        b.tube("flat_paint", [V(x, 1.5 if x else 1.88, -0.02), V(x1, 1.25, -0.04), V(x1, 0.55, -0.04)], 0.035, 6,
               "a96d3c")
    # The log desk, its book open, pencil lying across it.
    b.box("flat_paint", (2.3, 0.07, 0.62), (0, 1.0, -0.3), kit.WOOD, rot=(-5, 0, 0))
    b.box("flat_paint", (2.3, 0.1, 0.05), (0, 0.97, -0.61), kit.WOOD_DARK)
    for x in (-1.0, 1.0):
        b.beam("flat_paint", (x, 0.55, -0.02), (x, 0.97, -0.5), 0.07, color=DARK)
    for s in (-1, 1):
        b.box("flat_paint", (0.34, 0.035, 0.42), (s * 0.175 - 0.25, 1.06, -0.32), PAPER, rot=(-5, 0, s * 4))
        for k in range(6):
            w = 0.26 if (k + (s > 0) * 3) % 5 else 0.12
            if s > 0 and k > 2:
                continue
            b.box("flat_paint", (w, 0.006, 0.016), (s * 0.175 - 0.25 - (0.26 - w) / 2, 1.084, -0.47 + 0.055 * k), INK,
                  rot=(-5, 0, s * 4))
    b.beam("flat_paint", (-0.02, 1.095, -0.46), (0.22, 1.1, -0.2), 0.025, color="c89132")
    b.lathe("flat_paint", (0.72, 1.04, -0.3), [(0.02, 0.0), (0.085, 0.01), (0.095, 0.2), (0.08, 0.2), (0.07, 0.04)], 10,
            "d8d3c4")
    b.done(parent=root)
    kit.finish(root, "ph_control_gauges.glb", 4000, 2)


def chair():
    root = kit.node("ControlChairModel")
    b = Build("Chair")
    seat = 0.66
    for x in (-0.33, 0.33):
        b.beam("flat_paint", (x * 1.15, 0.0, -0.36), (x, seat, -0.3), 0.09, color=kit.WOOD_DARK)
        b.beam("flat_paint", (x * 1.15, 0.0, 0.4), (x, seat, 0.3), 0.09, color=kit.WOOD_DARK)
        b.beam("flat_paint", (x, seat, 0.3), (x * 0.96, 1.52, 0.44), 0.09, color=kit.WOOD)
        b.beam("flat_paint", (x * 1.08, 0.22, -0.34), (x * 1.08, 0.22, 0.37), 0.05, color=kit.WOOD_DARK)
    b.beam("flat_paint", (-0.36, 0.3, -0.33), (0.36, 0.3, -0.33), 0.055, color=kit.WOOD_DARK)
    b.box("flat_paint", (0.8, 0.08, 0.72), (0, seat + 0.02, 0.0), kit.WOOD)
    b.box("flat_paint", (0.42, 0.012, 0.5), (0.02, seat + 0.064, -0.08), "9b7650")
    # A flat old cushion, dented where somebody sat.
    b.lathe("flat_paint", (0.0, seat + 0.06, 0.02), [(0.3, 0.0), (0.355, 0.05), (0.3, 0.095), (0.17, 0.07), (0.004, 0.064)],
            10, "7c4038", smooth=False)
    for y, z, h in ((1.02, 0.36, 0.1), (1.43, 0.43, 0.2)):
        b.box("flat_paint", (0.72, h, 0.06), (0, y, z), kit.WOOD, rot=(9, 0, 0))
    for x in (-0.13, 0.13):
        b.beam("flat_paint", (x, 1.04, 0.37), (x, 1.36, 0.42), 0.07, 0.03, color=kit.WOOD)
    # A scarf left over the back.
    b.box("flat_paint", (0.2, 0.62, 0.035), (-0.21, 1.22, 0.49), "b9542f", rot=(7, 0, 4))
    b.box("flat_paint", (0.2, 0.36, 0.035), (-0.2, 1.36, 0.385), "b9542f", rot=(9, 0, -3))
    b.box("flat_paint", (0.2, 0.05, 0.16), (-0.2, 1.545, 0.44), "a84b2a", rot=(0, 0, 0))
    for y in (0.98, 1.06):
        b.box("flat_paint", (0.205, 0.04, 0.045), (-0.21 - (y - 0.98) * 0.07, y, 0.462 + (y - 0.98) * 0.12), "d8c9a0",
              rot=(7, 0, 4))
    b.done(parent=root)
    kit.finish(root, "ph_control_chair.glb", 2000, 2)


def kettle():
    root = kit.node("ControlKettleModel")
    b = Build("Pipe")
    y = 0.62
    iron = "63504a"
    b.tube("hot_steel", [V(-1.1 + 2.2 * i / 10, y, 0) for i in range(11)], 0.19, 12, iron, caps=False)
    for x in (-1.1, 1.1):
        b.cyl("hot_steel", (x - 0.05, y, 0), (x + 0.05, y, 0), 0.29, 12, "573426", smooth=False)
        for k in range(6):
            t = TAU * (k + 0.5) / 6
            p = V(x + math.copysign(0.05, x), y + 0.235 * math.sin(t), 0.235 * math.cos(t))
            b.bolt("hot_steel", p, (math.copysign(1, x), 0, 0), 0.032, "8a6450",
                   drip=[(p + V(math.copysign(0.004, x), -0.025, 0), 0.016), (p + V(math.copysign(0.004, x), -0.07, 0), 0.0)])
    for x in (-0.75, 0.75):
        b.beam("hot_steel", (x, 0.0, 0.05), (x, y - 0.15, 0.0), 0.11, color="5c4a40")
        b.box("hot_steel", (0.34, 0.05, 0.34), (x, 0.025, 0.05), "4c3c32")
    # A plate wired to the pipe to stand things on.
    b.box("hot_steel", (0.56, 0.05, 0.5), (0.22, y + 0.205, 0.0), "5c4a40")

    def weathering(pos, c):
        c = toward(c, kit.RUST, max(0.0, noise("krust", int(pos.x * 9), int(pos.y * 14), int(pos.z * 14)) - 0.3) * 1.5)
        c = toward(c, "d8cdb8", max(0.0, noise("scale", int(pos.x * 13), int(pos.z * 9)) - 0.8) * 2.5)
        return toward(c, "241a15", max(0.0, (y - pos.y) / 0.19) * 0.55)

    b.tint(b.all_faces(), weathering)
    # A kettle's worth of rag round it, stained where it has been grabbed with wet hands.
    xs = (-0.66, -0.57, -0.5, -0.42, -0.34)
    path = [V(x, y, 0) for x in xs]
    cloth = [kit.CLOTH, "8d7f66", kit.CLOTH, kit.CLOTH_DIRTY]
    b.tube("hot_steel", path, [0.2, 0.255, 0.235, 0.25, 0.2], 10, kit.CLOTH, caps=False, smooth=False,
           color_at=lambda i: cloth[i])
    for k, x in enumerate((-0.61, -0.39)):
        b.tube("hot_steel", [V(x, y + 0.228 * math.sin(TAU * j / 8), 0.228 * math.cos(TAU * j / 8)) for j in range(9)],
               0.012, 3, "3a302a", caps=False)
    b.face("hot_steel", [V(-0.57, y - 0.2, -0.16), V(-0.53, y - 0.44, -0.2), V(-0.4, y - 0.2, -0.16)], kit.CLOTH_DIRTY)
    b.face("hot_steel", [V(-0.4, y - 0.2, -0.16), V(-0.53, y - 0.44, -0.2), V(-0.57, y - 0.2, -0.16)], kit.CLOTH_DIRTY)
    seen(b, "hot_steel")
    b.done(parent=root)
    base = V(0.22, y + 0.232, 0.0)
    b = Build("Kettle")
    enamel = "4a6d8c"
    b.lathe("flat_paint", base, [(0.03, 0.0), (0.21, 0.0), (0.25, 0.08), (0.23, 0.24), (0.15, 0.33), (0.11, 0.35),
                            (0.03, 0.36)], 14, enamel)
    b.lathe("flat_paint", base, [(0.252, 0.075), (0.252, 0.1)], 14, kit.ENAMEL)
    b.lathe("flat_paint", base + V(0, 0.36, 0), [(0.12, -0.02), (0.1, 0.02), (0.03, 0.04), (0.02, 0.07), (0.045, 0.1),
                                             (0.015, 0.12)], 10, "2a2624")
    b.tube("flat_paint", [base + V(0.19, 0.11, 0), base + V(0.34, 0.2, 0), base + V(0.42, 0.34, 0)], [0.065, 0.045, 0.028],
           8, enamel)
    arc = [base + V(0.2 * math.cos(math.radians(a)), 0.27 + 0.27 * math.sin(math.radians(a)), 0)
           for a in range(10, 171, 20)]
    b.tube("flat_paint", arc, 0.022, 6, "2a2624")
    b.tube("flat_paint", arc[3:6], 0.04, 7, kit.WOOD)
    # Chips in the enamel, where it has been set down for years.
    for k in range(5):
        a = TAU * noise("chip", k)
        p = base + V(0.246 * math.cos(a), 0.06 + 0.05 * noise("chy", k), 0.246 * math.sin(a))
        out = V(math.cos(a), 0, math.sin(a))
        blotch(b, "flat_paint", p + out * 0.006, V(0, 1, 0).cross(out), (0, 1, 0), 0.028, 0.022, "23211f", "chip%d" % k, 5)
    b.done(origin=base, parent=root)
    kit.node("SteamOut", base + V(0.43, 0.36, 0), root)
    kit.finish(root, "ph_control_kettle.glb", 2000, 2)


def tin_shell(b, color, w=0.62, h=0.24, d=0.4, chamfer=0.09):
    hw, hd = w / 2, d / 2
    pts = [(hw - chamfer, -hd), (-hw + chamfer, -hd), (-hw, -hd + chamfer), (-hw, hd - chamfer),
           (-hw + chamfer, hd), (hw - chamfer, hd), (hw, hd - chamfer), (hw, -hd + chamfer)]
    return pts


def tin_wear(b, pts, low, high, grow, key, color):
    """Rust creeping up from the foot, scuffs, and chips to bare metal along the rim."""
    n = len(pts)
    for i in range(n):
        x0, z0 = (c * grow for c in pts[i])
        x1, z1 = (c * grow for c in pts[(i + 1) % n])
        along = V(x1 - x0, 0, z1 - z0)
        length = along.length
        along = along.normalized()
        out = along.cross(V(0, 1, 0))
        if out.dot(V(x0 + x1, 0, z0 + z1)) < 0:
            out = -out
        u = V(0, 1, 0).cross(out)

        def put(t, y, rx, ry, c, mark, depth):
            at = V(x0 + (x1 - x0) * t, y, z0 + (z1 - z0) * t) + out * depth
            blotch(b, "hot_steel", at, u, (0, 1, 0), rx, ry, c, "%s%d%s" % (key, i, mark))

        span = high - low
        put(0.25 + 0.5 * noise(key, i, "a"), low + span * 0.14, min(0.07, length * 0.3), span * 0.13, kit.RUST,
            "a", 0.0025)
        put(0.2 + 0.6 * noise(key, i, "b"), low + span * 0.6, min(0.05, length * 0.2), span * 0.18,
            shade(color, 1.3 if i % 2 else 0.7), "b", 0.003)
        put(0.05 if i % 2 else 0.95, high - span * 0.07, 0.022, span * 0.09, "b9b2a4", "c", 0.0035)


def lid_edge(b, at, pts, grow, color):
    n = len(pts)
    for i in range(n):
        a = at(pts[i][0] * grow, pts[i][1] * grow)
        c = at(pts[(i + 1) % n][0] * grow, pts[(i + 1) % n][1] * grow)
        b.beam("hot_steel", a, c, 0.014, color=shade(color, 1.35) if i % 3 else "b9b2a4")


def tin_closed():
    root = kit.node("ControlTinModel")
    b = Build("Tin")
    color = "a83f2e"
    pts = tin_shell(b, color)
    b.poly_solid("hot_steel", [V(x, 0.22, z) for x, z in pts], [V(x, 0.0, z) for x, z in pts], color)
    b.poly_solid("hot_steel", [V(x * 1.03, 0.31, z * 1.03) for x, z in pts], [V(x * 1.03, 0.22, z * 1.03) for x, z in pts],
                 shade(color, 0.82))
    lid_edge(b, lambda x, z: V(x, 0.31, z), pts, 1.03, color)
    tin_wear(b, pts, 0.0, 0.22, 1.0, "body", color)
    tin_wear(b, pts, 0.22, 0.31, 1.03, "lid", shade(color, 0.82))
    # The label rubbed half off, and a dent's worth of shadow on top.
    blotch(b, "hot_steel", (0.1, 0.3125, -0.03), (1, 0, 0), (0, 0, -1), 0.11, 0.08, "d9cfb4", "label")
    blotch(b, "hot_steel", (-0.16, 0.313, 0.07), (1, 0, 0), (0, 0, -1), 0.07, 0.05, shade(color, 0.55), "dent")
    b.tube("hot_steel", [V(-0.16, 0.31, 0), V(-0.13, 0.4, 0), V(0.13, 0.4, 0), V(0.16, 0.31, 0)], 0.022, 6, "c9c4b6")
    b.box("hot_steel", (0.09, 0.11, 0.025), (0, 0.22, -0.212), "c9c4b6")
    seen(b, "hot_steel")
    b.done(parent=root)
    kit.finish(root, "ph_control_tin.glb", 2000, 2)


def tin_open():
    root = kit.node("ControlTinOpenModel")
    b = Build("Tin")
    color = "3f7a70"
    pts = tin_shell(b, color)
    b.poly_solid("hot_steel", [V(x, 0.03, z) for x, z in pts], [V(x, 0.0, z) for x, z in pts], color)
    n = len(pts)
    DEEP = 0.12
    for i in range(n):
        x0, z0 = pts[i]
        x1, z1 = pts[(i + 1) % n]
        outer = [V(x0, 0.0, z0), V(x1, 0.0, z1), V(x1, DEEP, z1), V(x0, DEEP, z0)]
        inner = [V(p.x * 0.93, max(p.y, 0.03), p.z * 0.9) for p in outer]
        b.face("hot_steel", outer, color)
        b.face("hot_steel", list(reversed(inner)), "c9c4b6" if i % 3 else "a8a294")
        b.face("hot_steel", [outer[3], outer[2], inner[2], inner[3]], "d8d4c8")
    # The lid laid back on its hinge.
    turn = kit.basis((112, 0, 0))
    hinge = V(0, DEEP, 0.2)

    def lid(x, y, z):
        return hinge + turn @ V(x * 1.03, y, z * 1.03 - 0.206)

    tin_wear(b, pts, 0.0, DEEP, 1.0, "open", color)
    b.poly_solid("hot_steel", [lid(x, 0.07, z) for x, z in pts], [lid(x, 0.0, z) for x, z in pts], shade(color, 0.85))
    b.poly_solid("hot_steel", [lid(x * 0.82, -0.004, z * 0.78) for x, z in pts],
                 [lid(x * 0.82, -0.012, z * 0.78) for x, z in pts], "c9c4b6")
    lid_edge(b, lambda x, z: lid(x / 1.03, 0.0, z / 1.03), pts, 1.03, color)
    # One half of a sandwich still in the tin; the other bitten and left on its cloth with an apple.
    def half(at, tri, k):
        for y, h, col in ((0.0, 0.045, "d9b877"), (0.045, 0.03, "8a5a3c"), (0.075, 0.045, "c99a58")):
            b.poly_solid("flat_paint", [at + V(x, y + h, z) for x, z in reversed(tri)],
                         [at + V(x, y, z) for x, z in reversed(tri)], col)

    half(V(-0.06, 0.06, 0.0), [(-0.19, -0.13), (0.09, -0.13), (-0.19, 0.13)], 0)
    b.box("flat_paint", (0.44, 0.012, 0.38), (-0.14, 0.006, -0.46), "cfd3d6", rot=(0, 14, 0))
    b.box("flat_paint", (0.42, 0.004, 0.05), (-0.14, 0.014, -0.4), "b9452f", rot=(0, 14, 0))
    half(V(-0.16, 0.012, -0.46), [(0.12, 0.11), (-0.12, 0.11), (-0.04, 0.04), (-0.02, -0.03), (0.05, -0.02),
                                  (0.11, -0.07)], 1)
    b.lathe("flat_paint", (0.18, 0.05, -0.02), [(0.02, 0.0), (0.075, 0.015), (0.11, 0.09), (0.095, 0.165), (0.04, 0.18),
                                            (0.008, 0.155)], 12, "a9b23c")
    b.beam("flat_paint", (0.18, 0.18, -0.02), (0.2, 0.255, -0.015), 0.016, color="4a321c")
    # Crumbs on the lid's lip.
    for k in range(5):
        b.lump("flat_paint", (-0.2 + 0.34 * noise("crumb", k), 0.036, 0.08 + 0.06 * noise("cz", k)), (0.03, 0.02, 0.03),
               "crumb%d" % k, "d9b877")
    seen(b, "hot_steel")
    b.done(parent=root)
    kit.finish(root, "ph_control_tin_open.glb", 2000, 2)


def hook(b, x, y, worn=False):
    """A double coat hook on the rail."""
    metal = "d6d1c4" if worn else "4d4944"
    b.box("soot", (0.16, 0.26, 0.025), (x, y, -0.07), "8f877a" if worn else "3a3734")
    for dy in (-0.065, 0.065):
        b.bolt("soot", (x, y + dy, -0.083), (0, 0, -1), 0.018, "ded9cc" if worn else "8a847a",
               drip=[((x, y + dy - 0.016, -0.085), 0.009), ((x, y + dy - 0.06, -0.085), 0.0)])
    b.tube("soot", [V(x, y + 0.02, -0.08), V(x, y + 0.01, -0.25), V(x, y + 0.17, -0.31)], 0.038, 6, metal)
    b.lathe("soot", (x, y + 0.17, -0.31), [(0.025, -0.04), (0.062, 0.0), (0.02, 0.055)], 8, metal)
    b.tube("soot", [V(x, y - 0.07, -0.08), V(x, y - 0.12, -0.2), V(x, y - 0.04, -0.25)], 0.03, 6, metal)


# Five people's coats: cut, wear and what was left in or on each.
COATS = [
    # A long greatcoat, darned at the shoulder.
    {"color": "3f4f6c", "length": 1.42, "width": 1.0, "flare": 1.12, "patch": ("shoulder", "6c6f7a"), "belt": True},
    # A short canvas jacket, sun-bleached, oil down one side.
    {"color": "a07c3c", "length": 0.98, "width": 1.06, "flare": 0.94, "patch": ("pocket", "7a6a44"), "oil": True},
    # A fitter's drill coat with a leather elbow and a rag in the pocket.
    {"color": "66704c", "length": 1.22, "width": 0.94, "flare": 1.0, "patch": ("elbow", "6e4a32"), "rag": "a8432c"},
    # Grey wool, hooded, the smallest.
    {"color": "7d7a74", "length": 1.08, "width": 0.84, "flare": 1.05, "hood": True, "patch": ("hem", "55585c")},
    # A brown waxed coat with one sleeve turned inside out.
    {"color": "80503a", "length": 1.3, "width": 1.08, "flare": 0.98, "lining": "b8a47c", "patch": ("pocket", "4c3a2c")},
]


def coat(b, x, y, style, key):
    """A work coat hung by its collar from the hook at (x, y): shoulders, sleeves, a gaping front."""
    color, length, wide = style["color"], style["length"], style["width"]
    widths = [0.09, 0.3, 0.31, 0.272, 0.25, 0.265, 0.29, 0.308, 0.322]
    drops = [0.0, 0.12, 0.23, 0.4, 0.55, 0.7, 0.86, 1.05, 1.28]
    bulge = [0.07, 0.11, 0.13, 0.12, 0.108, 0.122, 0.13, 0.12, 0.11]
    rows = len(drops)
    cols = 8
    front, back = [], []
    for i in range(rows - 1, -1, -1):
        k = i / (rows - 1)
        drop = drops[i] if i < 3 else drops[2] + (length - drops[2]) * (drops[i] - drops[2]) / (drops[-1] - drops[2])
        half = widths[i] * wide * (1.0 + (style["flare"] - 1.0) * k)
        row_f, row_b = [], []
        for j in range(cols + 1):
            u = j / cols * 2.0 - 1.0
            # Folds deepen downwards; creases break them across.
            fold = 0.05 * (1 if j % 2 else -1) * min(1.0, drop / 0.5) * (0.35 + noise(key, j))
            fold += 0.028 * (noise(key, "crease", i, j) - 0.5) * (1 if i not in (0, rows - 1) else 0)
            depth = bulge[i] * (1.0 - abs(u) ** 3 * 0.75) + fold
            yy = y - drop + (0.06 * (noise(key, "hem", j) - 0.5) if i == rows - 1 else 0.0)
            yy -= abs(u) * 0.11 if i == 1 else 0.0
            px = x - u * half + 0.02 * (noise(key, "sag", i) - 0.5)
            row_f.append(V(px, yy, -0.14 - depth))
            row_b.append(V(px, yy, -0.1))
        front.append(row_f)
        back.append(row_b)
    body = b.sheet("soot", front, back, color, inner_color=shade(color, 0.6), edge_color=shade(color, 0.8),
                   smooth=False)

    def worn(pos, c):
        fall = (y - pos.y) / length
        u = (pos.x - x) / 0.31
        grain = noise(key, "m", int(pos.x * 23), int(pos.y * 19))
        c = tuple(v * (1.0 + 0.55 * grain) for v in c)
        # Valleys of the folds hold dirt, ridges and shoulders are rubbed pale.
        ridge = max(-1.0, min(1.0, (-pos.z - 0.24) / 0.05))
        c = tuple(v * (1.0 + 0.32 * ridge) for v in c)
        c = toward(c, "c9bda6", max(0.0, 1.0 - fall / 0.22) * 0.3 + (0.18 if abs(u) > 0.85 else 0.0) * grain)
        c = toward(c, "3a2c20", max(0.0, (fall - 0.7) / 0.3) * 0.75)
        if style.get("oil"):
            c = toward(c, "1c1712", max(0.0, 1.0 - math.hypot((u - 0.45) / 0.5, (fall - 0.68) / 0.3)) * 1.4)
        return c

    b.tint(body, worn)
    # Sleeves hanging a little forward of the body, with turned cuffs.
    for s in (-1, 1):
        sh = V(x + s * 0.27 * wide, y - 0.17, -0.2)
        elbow = V(x + s * (0.35 * wide + 0.04 * noise(key, s)), y - 0.55, -0.25)
        cuff = V(x + s * (0.31 * wide + 0.07 * noise(key, s, "c")), y - 0.2 - 0.66 * length, -0.26)
        upper = sh.lerp(elbow, 0.6)
        low = elbow.lerp(cuff, 0.45)
        inside_out = s > 0 and "lining" in style
        arm = style["lining"] if inside_out else color
        sleeve = b.tube("soot", [sh, upper, elbow, low, cuff], [0.09, 0.077, 0.087, 0.07, 0.063], 6, shade(arm, 0.93),
                        smooth=False)
        b.tint(sleeve, lambda p, c, s=s: toward(tuple(v * (0.78 + 0.4 * noise(key, "a", s, int(p.y * 17),
                                                                                int(p.x * 29))) for v in c),
                                                 "3a2c20", max(0.0, 1.0 - (p.y - cuff.y) / 0.16) * 0.6))
        b.tube("soot", [cuff + V(0, 0.08, 0), cuff + V(0, -0.02, 0)], 0.074, 6, shade(color, 0.62), smooth=False)
    # Collar, the opening down the front, buttons (one gone).
    for s in (-1, 1):
        tri = [V(x + s * 0.015, y - 0.02, -0.245), V(x + s * 0.19 * wide, y - 0.13 - 0.03 * noise(key, "lap", s), -0.29),
               V(x + s * 0.035, y - 0.37, -0.31)]
        b.face("soot", tri if s > 0 else list(reversed(tri)), shade(color, 1.3))
    b.tube("soot", [V(x + 0.01, y - 0.34, -0.3), V(x + 0.025, y - 0.2 - length * 0.5, -0.29),
                    V(x + 0.035, y - length + 0.02, -0.285)], 0.017, 4, shade(color, 0.45))
    missing = int(noise(key, "lost") * 3)
    for k in range(3):
        at = V(x - 0.045, y - 0.46 - 0.21 * k, -0.3)
        if k != missing:
            b.bolt("soot", at, (0, 0, -1), 0.026, "c9b27a")
        else:
            b.beam("soot", at, at + V(0.01, -0.06, -0.006), 0.008, color="d8cfb8")

    def patch(cx, cy, w, h, col, z):
        pts = [V(cx - w * (0.9 + 0.2 * noise(key, "p0")), cy - h, z), V(cx + w, cy - h * 0.85, z),
               V(cx + w * 0.9, cy + h, z), V(cx - w, cy + h * (0.85 + 0.25 * noise(key, "p3")), z)]
        b.face("soot", list(reversed(pts)), col)
        # Big running stitches round it.
        for a, c in zip(pts, pts[1:] + pts[:1]):
            for t in (0.25, 0.75):
                m = a.lerp(c, t) + V(0, 0, -0.004)
                d = (c - a).normalized() * 0.024
                side = d.cross(V(0, 0, -1)).normalized() * 0.005
                b.face("soot", [m - d + side, m + d + side, m + d - side, m - d - side], "d8cfb8")

    where, col = style["patch"]
    px, py, z = {"shoulder": (x - 0.17 * wide, y - 0.26, -0.315), "pocket": (x - 0.15 * wide, y - 0.2 - 0.6 * length, -0.315),
                 "elbow": (x + 0.37 * wide, y - 0.55, -0.34), "hem": (x + 0.13, y - length + 0.16, -0.31)}[where]
    patch(px, py, 0.075, 0.085, col, z)
    if where != "pocket":
        patch(x + (-0.15 if where != "shoulder" else 0.15) * wide, y - 0.2 - 0.6 * length, 0.08, 0.07,
              shade(color, 1.18), -0.305)
    if style.get("belt"):
        b.tube("soot", [V(x - 0.27 * wide, y - 0.62, -0.2), V(x, y - 0.63, -0.33), V(x + 0.27 * wide, y - 0.62, -0.2)],
               0.035, 4, "4c3624", smooth=False)
        b.beam("soot", (x + 0.14, y - 0.64, -0.31), (x + 0.2, y - 0.96, -0.3), 0.055, 0.02, color="4c3624")
    if style.get("rag"):
        rag = [V(x + 0.1, y - 0.2 - 0.58 * length, -0.32), V(x + 0.22, y - 0.2 - 0.58 * length, -0.31),
               V(x + 0.19, y - 0.45 - 0.58 * length, -0.34)]
        b.face("soot", rag, style["rag"])
        b.face("soot", list(reversed(rag)), shade(style["rag"], 0.6))
    if style.get("hood"):
        b.lathe("soot", (x, y - 0.2, -0.17), [(0.02, -0.2), (0.15, -0.12), (0.18, 0.02), (0.11, 0.11), (0.02, 0.13)],
                9, shade(color, 0.86), smooth=False)


def coats():
    root = kit.node("ControlCoatsModel")
    b = Build("Rail")
    xs = [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0]
    top, low = 2.3, 1.82
    b.box("teal_paint", (4.7, 0.34, 0.1), (0.0, top, 0.0), kit.TEAL_DARK)
    b.box("teal_paint", (4.7, 0.05, 0.14), (0.0, top + 0.19, -0.01), kit.TEAL)
    # The sixth hook hangs lower, on a plank screwed on later, its paint long since rubbed through.
    low_x = xs[5] + 0.12
    b.box("soot", (0.62, 1.05, 0.08), (low_x, low - 0.3, 0.0), kit.WOOD)
    for k in range(5):
        gx = low_x - 0.24 + 0.12 * k
        b.face("soot", [V(gx + 0.012, low - 0.8, -0.0405), V(gx - 0.012, low - 0.8, -0.0405),
                        V(gx - 0.008, low + 0.2, -0.0405), V(gx + 0.008, low + 0.2, -0.0405)], kit.WOOD_DARK)
    for dx in (-0.24, 0.24):
        for dy in (0.16, -0.76):
            b.bolt("soot", (low_x + dx, low + dy, -0.042), (0, 0, -1), 0.028, "6e665c",
                   drip=[((low_x + dx, low + dy - 0.025, -0.043), 0.014), ((low_x + dx, low + dy - 0.13, -0.043), 0.0)])

    def scuff(cx, cy, rx, ry, color, out, key):
        pts = [V(cx + rx * (0.75 + 0.35 * noise(key, k)) * math.cos(TAU * k / 11),
                 cy + ry * (0.8 + 0.3 * noise(key, "y", k)) * math.sin(TAU * k / 11), -0.04 - out) for k in range(11)]
        b.face("soot", list(reversed(pts)), color)

    scuff(low_x, low - 0.38, 0.24, 0.42, "a3825a", 0.002, "rub")
    scuff(low_x - 0.02, low - 0.3, 0.13, 0.24, "c2a476", 0.004, "bare")
    for i in range(5):
        hook(b, xs[i], top)
    hook(b, low_x, low, worn=True)
    for i, style in enumerate(COATS):
        coat(b, xs[i], top + 0.04, style, "coat%d" % i)
    seen(b, "soot")
    b.done(parent=root)
    kit.finish(root, "ph_control_coats.glb", 4000, 2)


gauges()
chair()
kettle()
tin_closed()
tin_open()
coats()
