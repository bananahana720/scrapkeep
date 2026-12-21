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
from ph_kit import Build, V, noise, mix, shade, toward, TAU

PLINTH = "8d877c"
BRASS = kit.BRASS
DARK = "2e2c2b"
PAPER = "d9d2bd"
INK = "3a3530"


def dial(b, x, y, z, r, needle_deg, key, red_from=200.0):
    """A brass-rimmed gauge facing -z."""
    b.cyl("paint", (x, y, z), (x, y, z - 0.11), r * 1.18, 16, BRASS, smooth=False)
    b.cyl("paint", (x, y, z - 0.11), (x, y, z - 0.125), r, 16, kit.ENAMEL, smooth=False)

    def at(deg, rr, lift=0.0):
        a = math.radians(deg)
        # 0 degrees is the needle's rest at lower left, running clockwise as read from the front.
        a = math.radians(225.0 - deg)
        return V(x - rr * math.cos(a), y + rr * math.sin(a), z - 0.13 - lift)

    for k in range(10):
        deg = k * 30.0
        b.beam("paint", at(deg, r * 0.72), at(deg, r * 0.9), r * 0.07, 0.008, color=INK)
    for k in range(3):
        deg = red_from + 14 + k * 20
        b.beam("paint", at(deg - 9, r * 0.82, 0.004), at(deg + 9, r * 0.82, 0.004), r * 0.16, 0.006, color=kit.HAZARD)
    b.beam("paint", at(needle_deg + 180, r * 0.25, 0.02), at(needle_deg, r * 0.8, 0.02), r * 0.09, 0.012, color="1c1a19")
    b.cyl("paint", (x, y, z - 0.13), (x, y, z - 0.165), r * 0.14, 8, BRASS, smooth=False)


def small_wheel(b, x, y, z, r, color):
    ring = [V(x + r * math.cos(TAU * k / 12), y + r * math.sin(TAU * k / 12), z) for k in range(13)]
    b.tube("paint", ring, r * 0.13, 5, color, caps=False)
    for k in range(4):
        a = TAU * k / 4 + 0.4
        b.beam("paint", (x, y, z), (x + r * math.cos(a), y + r * math.sin(a), z), r * 0.1, color=color)
    b.cyl("paint", (x, y, z + 0.2), (x, y, z - 0.05), r * 0.14, 8, DARK)


def gauges():
    root = kit.node("ControlGaugesModel")
    b = Build("Wall")
    b.box("paint", (4.3, 0.55, 0.55), (0, 0.275, 0.1), PLINTH)
    b.box("teal_paint", (4.2, 2.5, 0.28), (0, 1.8, 0.16), kit.TEAL)
    b.box("teal_paint", (4.36, 0.14, 0.36), (0, 3.1, 0.14), kit.TEAL_DARK)
    for x in (-2.08, -0.7, 0.7, 2.08):
        b.box("teal_paint", (0.1, 2.5, 0.08), (x, 1.8, -0.01), kit.TEAL_DARK)
        for y in (0.7, 1.45, 2.2, 2.9):
            b.rivet("paint", (x, y, -0.05), (0, 0, -1), 0.03, "cdc8b8", sides=6)
    dial(b, 0.0, 2.35, 0.02, 0.44, 118.0, "main")
    dial(b, -1.38, 2.52, 0.02, 0.27, 40.0, "a")
    dial(b, -1.38, 1.82, 0.02, 0.27, 232.0, "b")
    dial(b, 1.38, 2.52, 0.02, 0.27, 76.0, "c")
    dial(b, 1.38, 1.82, 0.02, 0.27, 12.0, "d")
    # Station number on an enamel plate over the big gauge.
    b.box("paint", (0.9, 0.2, 0.04), (0, 2.96, 0.0), kit.ENAMEL)
    for k, x in enumerate((-0.26, -0.09, 0.08, 0.25)):
        b.box("paint", (0.07, 0.11, 0.02), (x, 2.96, -0.025), INK)
    small_wheel(b, -0.6, 1.5, -0.2, 0.27, "9a3f2c")
    small_wheel(b, 0.62, 1.5, -0.2, 0.2, DARK)
    for k, x in enumerate((-0.18, 0.04, 0.26)):
        b.box("paint", (0.1, 0.36, 0.08), (x, 1.55, 0.0), DARK)
        top = 1.72 if k != 1 else 1.42
        b.beam("paint", (x, 1.55, -0.03), (x, top, -0.26), 0.05, color="b9b2a4")
        b.lathe("paint", (x, top - 0.02, -0.28), [(0.02, -0.06), (0.055, 0.0), (0.02, 0.06)], 8, "1f1b19")
    for x, c in ((-1.85, "8c3326"), (1.85, "38583c")):
        b.lathe("paint", (x, 2.82, -0.02), [(0.09, 0.0), (0.075, 0.05), (0.02, 0.09)], 10, c, rot=(-90, 0, 0))
    # Impulse pipes down behind the desk.
    for x, x1 in ((-1.38, -1.7), (1.38, 1.72), (0.0, 0.34)):
        b.tube("paint", [V(x, 1.5 if x else 1.88, -0.02), V(x1, 1.25, -0.04), V(x1, 0.55, -0.04)], 0.035, 6,
               "a96d3c")
    # The log desk, its book open, pencil lying across it.
    b.box("paint", (2.3, 0.07, 0.62), (0, 1.0, -0.3), kit.WOOD, rot=(-5, 0, 0))
    b.box("paint", (2.3, 0.1, 0.05), (0, 0.97, -0.61), kit.WOOD_DARK)
    for x in (-1.0, 1.0):
        b.beam("paint", (x, 0.55, -0.02), (x, 0.97, -0.5), 0.07, color=DARK)
    for s in (-1, 1):
        b.box("paint", (0.34, 0.035, 0.42), (s * 0.175 - 0.25, 1.06, -0.32), PAPER, rot=(-5, 0, s * 4))
        for k in range(6):
            w = 0.26 if (k + (s > 0) * 3) % 5 else 0.12
            if s > 0 and k > 2:
                continue
            b.box("paint", (w, 0.006, 0.016), (s * 0.175 - 0.25 - (0.26 - w) / 2, 1.084, -0.47 + 0.055 * k), INK,
                  rot=(-5, 0, s * 4))
    b.beam("paint", (-0.02, 1.095, -0.46), (0.22, 1.1, -0.2), 0.025, color="c89132")
    b.lathe("paint", (0.72, 1.04, -0.3), [(0.02, 0.0), (0.085, 0.01), (0.095, 0.2), (0.08, 0.2), (0.07, 0.04)], 10,
            "d8d3c4")
    b.done(parent=root)
    kit.finish(root, "ph_control_gauges.glb", 4000, 2)


def chair():
    root = kit.node("ControlChairModel")
    b = Build("Chair")
    seat = 0.66
    for x in (-0.33, 0.33):
        b.beam("paint", (x * 1.15, 0.0, -0.36), (x, seat, -0.3), 0.09, color=kit.WOOD_DARK)
        b.beam("paint", (x * 1.15, 0.0, 0.4), (x, seat, 0.3), 0.09, color=kit.WOOD_DARK)
        b.beam("paint", (x, seat, 0.3), (x * 0.96, 1.52, 0.44), 0.09, color=kit.WOOD)
        b.beam("paint", (x * 1.08, 0.22, -0.34), (x * 1.08, 0.22, 0.37), 0.05, color=kit.WOOD_DARK)
    b.beam("paint", (-0.36, 0.3, -0.33), (0.36, 0.3, -0.33), 0.055, color=kit.WOOD_DARK)
    b.box("paint", (0.8, 0.08, 0.72), (0, seat + 0.02, 0.0), kit.WOOD)
    b.box("paint", (0.42, 0.012, 0.5), (0.02, seat + 0.064, -0.08), "9b7650")
    # A flat old cushion, dented where somebody sat.
    b.lathe("paint", (0.0, seat + 0.06, 0.02), [(0.3, 0.0), (0.355, 0.05), (0.3, 0.095), (0.17, 0.07), (0.004, 0.064)],
            10, "7c4038", smooth=False)
    for y, z, h in ((1.02, 0.36, 0.1), (1.43, 0.43, 0.2)):
        b.box("paint", (0.72, h, 0.06), (0, y, z), kit.WOOD, rot=(9, 0, 0))
    for x in (-0.13, 0.13):
        b.beam("paint", (x, 1.04, 0.37), (x, 1.36, 0.42), 0.07, 0.03, color=kit.WOOD)
    # A scarf left over the back.
    b.box("paint", (0.2, 0.62, 0.035), (-0.21, 1.22, 0.49), "b9542f", rot=(7, 0, 4))
    b.box("paint", (0.2, 0.36, 0.035), (-0.2, 1.36, 0.385), "b9542f", rot=(9, 0, -3))
    b.box("paint", (0.2, 0.05, 0.16), (-0.2, 1.545, 0.44), "a84b2a", rot=(0, 0, 0))
    for y in (0.98, 1.06):
        b.box("paint", (0.205, 0.04, 0.045), (-0.21 - (y - 0.98) * 0.07, y, 0.462 + (y - 0.98) * 0.12), "d8c9a0",
              rot=(7, 0, 4))
    b.done(parent=root)
    kit.finish(root, "ph_control_chair.glb", 2000, 2)


def kettle():
    root = kit.node("ControlKettleModel")
    b = Build("Pipe")
    y = 0.62
    b.cyl("paint", (-1.1, y, 0), (1.1, y, 0), 0.19, 12, "8b7468")
    for x in (-1.1, 1.1):
        b.cyl("paint", (x - 0.05, y, 0), (x + 0.05, y, 0), 0.29, 12, "7a4a34", smooth=False)
    for x in (-0.75, 0.75):
        b.beam("paint", (x, 0.0, 0.05), (x, y - 0.15, 0.0), 0.11, color="4a3c34")
        b.box("paint", (0.34, 0.05, 0.34), (x, 0.025, 0.05), "3c302a")
    b.tube("paint", [V(x, y, 0) for x in (-0.66, -0.55, -0.42, -0.34)], [0.2, 0.25, 0.24, 0.2], 10, kit.CLOTH,
           caps=False, smooth=False)
    # A plate wired to the pipe to stand things on.
    b.box("paint", (0.56, 0.05, 0.5), (0.22, y + 0.205, 0.0), "4a3c34")
    b.done(parent=root)
    base = V(0.22, y + 0.232, 0.0)
    b = Build("Kettle")
    enamel = "4a6d8c"
    b.lathe("paint", base, [(0.03, 0.0), (0.21, 0.0), (0.25, 0.08), (0.23, 0.24), (0.15, 0.33), (0.11, 0.35),
                            (0.03, 0.36)], 14, enamel)
    b.lathe("paint", base, [(0.252, 0.075), (0.252, 0.1)], 14, kit.ENAMEL)
    b.lathe("paint", base + V(0, 0.36, 0), [(0.12, -0.02), (0.1, 0.02), (0.03, 0.04), (0.02, 0.07), (0.045, 0.1),
                                             (0.015, 0.12)], 10, "2a2624")
    b.tube("paint", [base + V(0.19, 0.11, 0), base + V(0.34, 0.2, 0), base + V(0.42, 0.34, 0)], [0.065, 0.045, 0.028],
           8, enamel)
    arc = [base + V(0.2 * math.cos(math.radians(a)), 0.27 + 0.27 * math.sin(math.radians(a)), 0)
           for a in range(10, 171, 20)]
    b.tube("paint", arc, 0.022, 6, "2a2624")
    b.tube("paint", arc[3:6], 0.04, 7, kit.WOOD)
    # Chips in the enamel, where it has been set down for years.
    for k in range(5):
        a = TAU * noise("chip", k)
        p = base + V(0.246 * math.cos(a), 0.06 + 0.05 * noise("chy", k), 0.246 * math.sin(a))
        b.rivet("paint", p, (math.cos(a), 0, math.sin(a)), 0.025, "23211f", h=0.006, sides=5)
    b.done(origin=base, parent=root)
    kit.node("SteamOut", base + V(0.43, 0.36, 0), root)
    kit.finish(root, "ph_control_kettle.glb", 2000, 2)


def tin_shell(b, color, w=0.62, h=0.24, d=0.4, chamfer=0.09):
    hw, hd = w / 2, d / 2
    pts = [(hw - chamfer, -hd), (-hw + chamfer, -hd), (-hw, -hd + chamfer), (-hw, hd - chamfer),
           (-hw + chamfer, hd), (hw - chamfer, hd), (hw, hd - chamfer), (hw, -hd + chamfer)]
    return pts


def tin_closed():
    root = kit.node("ControlTinModel")
    b = Build("Tin")
    color = "a83f2e"
    pts = tin_shell(b, color)
    b.poly_solid("paint", [V(x, 0.22, z) for x, z in pts], [V(x, 0.0, z) for x, z in pts], color)
    b.poly_solid("paint", [V(x * 1.03, 0.31, z * 1.03) for x, z in pts], [V(x * 1.03, 0.22, z * 1.03) for x, z in pts],
                 shade(color, 0.82))
    b.tube("paint", [V(-0.16, 0.31, 0), V(-0.13, 0.4, 0), V(0.13, 0.4, 0), V(0.16, 0.31, 0)], 0.022, 6, "c9c4b6")
    b.box("paint", (0.09, 0.11, 0.025), (0, 0.22, -0.212), "c9c4b6")
    b.done(parent=root)
    kit.finish(root, "ph_control_tin.glb", 2000, 2)


def tin_open():
    root = kit.node("ControlTinOpenModel")
    b = Build("Tin")
    color = "3f7a70"
    pts = tin_shell(b, color)
    b.poly_solid("paint", [V(x, 0.03, z) for x, z in pts], [V(x, 0.0, z) for x, z in pts], color)
    n = len(pts)
    DEEP = 0.12
    for i in range(n):
        x0, z0 = pts[i]
        x1, z1 = pts[(i + 1) % n]
        outer = [V(x0, 0.0, z0), V(x1, 0.0, z1), V(x1, DEEP, z1), V(x0, DEEP, z0)]
        inner = [V(p.x * 0.93, max(p.y, 0.03), p.z * 0.9) for p in outer]
        b.face("paint", outer, color)
        b.face("paint", list(reversed(inner)), "c9c4b6")
        b.face("paint", [outer[3], outer[2], inner[2], inner[3]], "d8d4c8")
    # The lid laid back on its hinge.
    turn = kit.basis((112, 0, 0))
    hinge = V(0, DEEP, 0.2)

    def lid(x, y, z):
        return hinge + turn @ V(x * 1.03, y, z * 1.03 - 0.206)

    b.poly_solid("paint", [lid(x, 0.07, z) for x, z in pts], [lid(x, 0.0, z) for x, z in pts], shade(color, 0.85))
    b.poly_solid("paint", [lid(x * 0.82, -0.004, z * 0.78) for x, z in pts],
                 [lid(x * 0.82, -0.012, z * 0.78) for x, z in pts], "c9c4b6")
    # One half of a sandwich still in the tin; the other bitten and left on its cloth with an apple.
    def half(at, tri, k):
        for y, h, col in ((0.0, 0.045, "d9b877"), (0.045, 0.03, "8a5a3c"), (0.075, 0.045, "c99a58")):
            b.poly_solid("paint", [at + V(x, y + h, z) for x, z in reversed(tri)],
                         [at + V(x, y, z) for x, z in reversed(tri)], col)

    half(V(-0.06, 0.06, 0.0), [(-0.19, -0.13), (0.09, -0.13), (-0.19, 0.13)], 0)
    b.box("paint", (0.44, 0.012, 0.38), (-0.14, 0.006, -0.46), "cfd3d6", rot=(0, 14, 0))
    b.box("paint", (0.42, 0.004, 0.05), (-0.14, 0.014, -0.4), "b9452f", rot=(0, 14, 0))
    half(V(-0.16, 0.012, -0.46), [(0.11, -0.07), (0.05, -0.02), (-0.02, -0.03), (-0.04, 0.04), (-0.12, 0.11),
                                  (0.12, 0.11)], 1)
    b.lathe("paint", (0.18, 0.05, -0.02), [(0.02, 0.0), (0.075, 0.015), (0.11, 0.09), (0.095, 0.165), (0.04, 0.18),
                                            (0.008, 0.155)], 12, "a9b23c")
    b.beam("paint", (0.18, 0.18, -0.02), (0.2, 0.255, -0.015), 0.016, color="4a321c")
    # Crumbs on the lid's lip.
    for k in range(5):
        b.rivet("paint", (-0.2 + 0.34 * noise("crumb", k), 0.033, 0.08 + 0.06 * noise("cz", k)), (0, 1, 0), 0.016,
                "d9b877", h=0.012, sides=4)
    b.done(parent=root)
    kit.finish(root, "ph_control_tin_open.glb", 2000, 2)


def hook(b, x, y, worn=False):
    """A double coat hook on the rail."""
    metal = "d6d1c4" if worn else "4d4944"
    b.box("paint", (0.16, 0.26, 0.025), (x, y, -0.07), "8f877a" if worn else "3a3734")
    for dy in (-0.065, 0.065):
        b.rivet("paint", (x, y + dy, -0.083), (0, 0, -1), 0.018, "ded9cc" if worn else "8a847a", sides=6)
    b.tube("paint", [V(x, y + 0.02, -0.08), V(x, y + 0.01, -0.25), V(x, y + 0.17, -0.31)], 0.038, 6, metal)
    b.lathe("paint", (x, y + 0.17, -0.31), [(0.025, -0.04), (0.062, 0.0), (0.02, 0.055)], 8, metal)
    b.tube("paint", [V(x, y - 0.07, -0.08), V(x, y - 0.12, -0.2), V(x, y - 0.04, -0.25)], 0.03, 6, metal)


def coat(b, x, y, color, key):
    """A work coat hung by its collar from the hook at (x, y): shoulders, sleeves, a gaping front."""
    widths = [0.09, 0.31, 0.3, 0.265, 0.27, 0.3, 0.325]
    drops = [0.0, 0.14, 0.34, 0.56, 0.8, 1.05, 1.28]
    bulge = [0.07, 0.11, 0.13, 0.11, 0.12, 0.13, 0.11]
    cols = 10
    front, back = [], []
    for i in range(len(drops) - 1, -1, -1):
        row_f, row_b = [], []
        for j in range(cols + 1):
            u = j / cols * 2.0 - 1.0
            fold = 0.035 * (1 if j % 2 else -1) * min(1.0, drops[i] / 0.5) * (0.5 + noise(key, j))
            depth = bulge[i] * (1.0 - abs(u) ** 3 * 0.75) + fold
            yy = y - drops[i] + (0.035 * (noise(key, "hem", j) - 0.5) if i == len(drops) - 1 else 0.0)
            yy -= abs(u) * 0.11 if i == 1 else 0.0
            px = x - u * widths[i]
            row_f.append(V(px, yy, -0.14 - depth))
            row_b.append(V(px, yy, -0.1))
        front.append(row_f)
        back.append(row_b)
    b.sheet("paint", front, back, color, inner_color=shade(color, 0.6), edge_color=shade(color, 0.8), smooth=False)
    # Sleeves hanging a little forward of the body, with turned cuffs.
    for s in (-1, 1):
        sh = V(x + s * 0.27, y - 0.17, -0.2)
        elbow = V(x + s * (0.35 + 0.03 * noise(key, s)), y - 0.56, -0.24)
        cuff = V(x + s * (0.32 + 0.05 * noise(key, s, "c")), y - 0.98, -0.25)
        b.tube("paint", [sh, elbow, cuff], [0.085, 0.078, 0.062], 7, shade(color, 0.93), smooth=False)
        b.tube("paint", [cuff + V(0, 0.07, 0), cuff + V(0, -0.02, 0)], 0.072, 7, shade(color, 0.7), smooth=False)
    # Collar, the opening down the front, buttons and a patch pocket.
    for s in (-1, 1):
        tri = [V(x + s * 0.015, y - 0.02, -0.235), V(x + s * 0.19, y - 0.13, -0.275), V(x + s * 0.035, y - 0.36, -0.295)]
        b.face("paint", tri if s > 0 else list(reversed(tri)), shade(color, 1.28))
    b.tube("paint", [V(x + 0.01, y - 0.34, -0.285), V(x + 0.02, y - 0.8, -0.275), V(x + 0.035, y - 1.26, -0.27)], 0.017,
           4, shade(color, 0.45))
    for k in range(3):
        b.rivet("paint", (x - 0.045, y - 0.46 - 0.24 * k, -0.285), (0, 0, -1), 0.024, "c9b27a", sides=6)
    b.box("paint", (0.17, 0.17, 0.03), (x - 0.15, y - 0.86, -0.265), shade(color, 1.14), rot=(0, 6, 3 * noise(key, "p")))


def coats():
    root = kit.node("ControlCoatsModel")
    b = Build("Rail")
    xs = [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0]
    top, low = 2.3, 1.82
    b.box("teal_paint", (4.7, 0.34, 0.1), (0.0, top, 0.0), kit.TEAL_DARK)
    b.box("teal_paint", (4.7, 0.05, 0.14), (0.0, top + 0.19, -0.01), kit.TEAL)
    # The sixth hook hangs lower, on a plank screwed on later, its paint long since rubbed through.
    low_x = xs[5] + 0.12
    b.box("paint", (0.62, 1.05, 0.08), (low_x, low - 0.3, 0.0), kit.WOOD)
    for dx in (-0.24, 0.24):
        for dy in (0.16, -0.76):
            b.rivet("paint", (low_x + dx, low + dy, -0.042), (0, 0, -1), 0.028, "6e665c", sides=6)

    def scuff(cx, cy, rx, ry, color, out, key):
        pts = [V(cx + rx * (0.75 + 0.35 * noise(key, k)) * math.cos(TAU * k / 11),
                 cy + ry * (0.8 + 0.3 * noise(key, "y", k)) * math.sin(TAU * k / 11), -0.04 - out) for k in range(11)]
        b.face("paint", list(reversed(pts)), color)

    scuff(low_x, low - 0.38, 0.24, 0.42, "a3825a", 0.002, "rub")
    scuff(low_x - 0.02, low - 0.3, 0.13, 0.24, "c2a476", 0.004, "bare")
    for i in range(5):
        hook(b, xs[i], top)
    hook(b, low_x, low, worn=True)
    for i, color in enumerate(("39485e", "9a7436", "5d6143", "6d6a66", "764a33")):
        coat(b, xs[i], top + 0.04, color, "coat%d" % i)
    b.done(parent=root)
    kit.finish(root, "ph_control_coats.glb", 4000, 2)


gauges()
chair()
kettle()
tin_closed()
tin_open()
coats()
