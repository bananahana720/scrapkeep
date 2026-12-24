"""What each part is. One function per part, front to -Y, drawn in units of 1.58 cm: x within 11.6, y within 9.4, z up to 23.2.

Nodes: Body; Move, the piece that shows the part at work; Grow1 and Grow2, what a second and a third copy add to the outline.
"""
import math

from mathutils import Matrix, Vector

from kit import CLEAN, FACING, GLARE, along, at, circle, cut_corners, turn


def forward(x, y, z):
    """Local +Z points at the viewer."""
    return at(x, y, z) @ turn("X", 90)


def sideways(x, y, z, way=1):
    return at(x, y, z) @ turn("Y", 90 * way)


def foot(b, metal="iron", x=9.2, y=7.6):
    """A cast sole with a bolt in each corner and a clamp under it that takes the ring's rail."""
    b.plate(at(), cut_corners(x, y, 2.4), -0.2, 1.5, metal, 0.3)
    b.box(at(0, 0, -0.65), (7.0, 4.6, 1.4), metal, 0.25)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.nut(at(sx * (x - 1.9), sy * (y - 1.9), 1.5), 1.15, 1.0)


def flange(b, metal="iron", r=8.0):
    """A pipe flange: the sole of everything that shapes the shot."""
    b.turned(at(), r, -0.2, 1.5, metal, b.segs(12, 24), 0.3)
    b.box(at(0, 0, -0.65), (7.0, 4.6, 1.4), metal, 0.25)
    for i in range(6):
        a = math.radians(60 * i + 30)
        b.nut(at((r - 1.5) * math.cos(a), (r - 1.5) * math.sin(a), 1.5), 1.0, 0.9)


def bar(b, p, q, r, metal, segs=6):
    b.tube([p, q], r, metal, segs)


def ring(b, m, r, thick, metal, segs, round_=6):
    """A closed hoop about local Z."""
    points = [m @ Vector((r * math.cos(math.tau * i / segs), r * math.sin(math.tau * i / segs), 0)) for i in range(segs)]
    b.tube(points, thick, metal, round_, closed=True)


def porcelain(b, m, high, r=2.1):
    n = high
    if b.fine:
        sheds = [(r * 0.7, 0), (r, n * 0.14, None, True), (r, n * 0.22), (r * 0.6, n * 0.34), (r * 0.93, n * 0.5, None, True), (r * 0.93, n * 0.57),
                 (r * 0.55, n * 0.69), (r * 0.8, n * 0.83, None, True), (r * 0.8, n * 0.9), (r * 0.5, n)]
    else:
        sheds = [(r * 0.7, 0), (r, n * 0.24), (r * 0.57, n * 0.47), (r * 0.93, n * 0.72), (r * 0.5, n)]
    b.lathe(m, sheds, "ceramic", b.segs(8, 16))


def shell(b, m, length, r, tip="gunmetal"):
    n = length
    if not b.fine:
        b.lathe(m, [(r, 0), (r, n * 0.62), (r * 0.66, n * 0.72, tip), (0, n, tip)], "brass", 8)
        return
    b.lathe(m, [(r * 1.12, 0, None, True), (r * 1.12, n * 0.05, "dark"), (r * 0.9, n * 0.08), (r, n * 0.12), (r * 0.95, n * 0.60, None, True),
                (r * 0.66, n * 0.70, tip), (r * 0.6, n * 0.80, tip), (0, n, tip)], "brass", 14)


# --- guns -----------------------------------------------------------------------------------------------------------------------

def double_feed(b):
    """Open gravity magazines on one brass receiver, as on a Gardner gun: more shells for one barrel."""
    foot(b, "iron", 8.6, 7.4)
    b.box(at(0, 0.6, 5.0), (11.0, 10.4, 7.2), "brass", 0.45)
    b.box(at(0, 0.6, 8.9), (13.0, 9.6, 1.0), "steel", 0.25)
    b.lathe(forward(0, -4.4, 5.2), [(3.1, 0), (3.1, 1.0, None, True), (2.7, 1.3, "iron"), (2.1, 1.3, "iron"), (2.1, 3.6, "iron", True), (2.6, 3.8, "iron"),
                                    (2.6, 4.7, "iron", True), (2.3, 4.9, "iron"), (1.35, 4.9, "dark"), (1.2, 3.4, "dark")], "brass", b.segs(12, 22))
    for sx in (-1, 1):
        for z in (2.9, 7.1):
            b.lathe(forward(sx * 4.2, -4.5, z), [(0.75, 0), (0.7, 0.35, None, True), (0.35, 0.6)], "steel", b.segs(5, 10))
        b.stamp(at(sx * 5.5, 0.6, 5.2) @ turn("Z", 90 * sx) @ turn("X", 90), 6.4)

    def magazine(lean, x, y, rows, dropping=False):
        side = 1 if lean > 0 else -1
        stand = at(x, y, 8.9) @ turn("Y", lean)
        long = rows * 2.62 + 1.2
        for end in (-1, 1):
            b.box(stand @ at(end * 3.45, 0, long * 0.5), (0.7, 3.2, long), "green", 0.2)
        for k in range(rows):
            if k == 0 and dropping:
                b.node("Move", stand @ Vector((0, 0, 2.2)))
            shell(b, stand @ at(-3.1 * side, 0, 2.2 + k * 2.62) @ turn("Y", 90 * side), 6.2, 1.24)
            if dropping:
                b.node("Body")

    magazine(-15, -3.6, -1.6, 4)
    magazine(15, 3.6, -1.6, 4, True)
    b.node("Grow1")
    magazine(44, 2.6, 3.4, 3)
    b.node("Grow2")
    magazine(-44, -2.6, 3.4, 3)


def hot_rivets(b):
    """A rivet at welding heat, standing on its shank in an iron die that is open in front, and the air hammer right above it."""
    foot(b, "iron", 8.6, 7.4)
    b.box(at(0, 0, 2.2), (9.6, 9.6, 1.6), "gunmetal", 0.2)
    b.box(at(0, 0, 3.4), (20.6, 12.4, 1.4), "green", 0.3)
    b.number(at(5.6, -4.2, 4.1), 5.0, 2)
    b.plate(at(), [(-6.4, 5.6), (-6.4, -1.4), (-3.2, -1.4), (-3.0, 1.4), (3.0, 1.4), (3.2, -1.4), (6.4, -1.4), (6.4, 5.6)], 4.0, 9.4, "iron", 0.35)
    y, n = -1.6, b.segs(12, 22)
    b.lathe(at(0, y, 0), [(2.6, 4.1), (2.6, 4.9), (2.6, 6.0), (2.6, 7.4), (2.6, 8.7), (2.6, 9.6)], "dark", n, tints=["7d6a3e", "d9bc5c", "fbe27c", "fffbe0", "fdeb98", "d9bc5c"])
    start = len(b.bm.verts)
    b.lathe(at(0, y, 0) @ turn("Z", 18), [(2.7, 9.4), (4.0, 9.4), (4.3, 9.6), (4.2, 10.8, None, True), (3.5, 11.5), (0, 11.5)], "dark", b.segs(9, 11))
    # The head has lost its heat to the hammer: flats where it was struck, black scale, and pale steel where the scale has sprung off.
    for v in list(b.bm.verts)[start:]:
        if v.co.z > 11.4:
            v.co.z -= 0.45 * (math.sin(v.co.x * 2.9 + v.co.y * 5.1) > 0.2)
    b.stain(start, lambda c: "d9bc5c" if c.z < 9.5 else "77705f" if math.sin(c.x * 2.3 + 1.0) * math.sin(c.y * 2.1) > 0.45 else "2f2b29")
    for sx in (-1, 1):
        bar(b, (sx * 5.2, 1.6, 9.0), (sx * 5.2, 1.6, 19.4), 0.6, "steel", b.segs(5, 10))
        b.nut(at(sx * 5.2, 1.6, 18.6), 1.1, 0.9)
    b.box(at(0, 0.6, 17.9), (12.8, 3.4, 1.4), "green", 0.25)
    b.node("Move", (0, y, 14.0))
    b.lathe(at(0, y, 0), [(2.1, 14.0, "steel", True), (2.5, 14.3, "steel"), (2.5, 15.2, "steel", True), (1.4, 15.7, "steel"), (1.4, 16.6, "steel"), (2.7, 16.8, None, True), (2.9, 17.1), (2.9, 20.0, "brass", True),
                          (2.9, 20.7, "brass"), (2.6, 21.0, None, True), (1.8, 21.4)], "gunmetal", b.segs(10, 20), tints=["f2ead2", "e2ddcc", "a9aaa6"])
    bar(b, (-5.0, y, 22.0), (5.0, y, 22.0), 0.95, "gunmetal", b.segs(6, 12))
    b.node("Body")
    b.tube([(4.2, y, 22.0), (8.0, 0.4, 21.0), (9.0, 3.6, 15.0), (8.6, 4.6, 8.0), (8.4, 4.6, 3.6)], 0.8, "rubber", b.segs(5, 10))
    b.node("Grow1")
    b.lathe(at(-8.4, 2.6, 4.0), [(1.8, 0), (1.8, 12.4, None, True), (0.8, 14.2, "brass"), (0.8, 16.2, "brass", True), (0.5, 16.4)], "blue", b.segs(8, 18))
    b.node("Grow2")
    b.lathe(at(-8.2, -3.4, 4.0), [(1.2, 0), (1.2, 7.0), (2.3, 7.2, None, True), (2.3, 8.4, None, True), (1.4, 9.2)], "steel", b.segs(8, 18))


def loose_trigger(b):
    """A gun lock, open, lying in a cradle: cocked hammer, leaf spring, trigger and guard."""
    foot(b, "iron", 9.6, 6.6)
    for x in (-8.6, 8.6):
        b.plate(at(x, 0, 0) @ turn("Z", 90) @ FACING, [(-4.4, 1.4), (4.4, 1.4), (4.4, 12.4), (2.4, 12.4), (2.0, 9.2), (-2.0, 9.2), (-2.4, 10.8), (-4.4, 10.8)], -0.8, 0.8, "green", 0.25)
    b.plate(FACING, [(-11.2, 10.4), (-9.4, 9.2), (9.6, 9.2), (11.4, 11.4), (10.4, 14.4), (3.0, 15.6), (-5.0, 15.0), (-11.2, 13.4)], -1.4, 1.6, "gunmetal", 0.35)
    b.plate(FACING, [(-6.6, 10.2), (6.8, 10.2), (6.8, 13.6), (2.6, 14.4), (-6.6, 13.2)], -1.8, -1.2, "cream", 0.15)
    # The leaf spring bears on the hammer's tumbler.
    b.tube([(3.0, -2.6, 13.0), (-1.6, -2.6, 13.4), (-5.8, -2.6, 12.0), (-1.6, -2.6, 11.0), (1.6, -2.6, 11.0)], [0.35, 0.5, 0.65, 0.5, 0.35], "steel", b.segs(4, 8))
    for x, z in ((-8.8, 11.6), (9.4, 12.2)):
        b.lathe(forward(x, -1.4, z), [(1.0, 0), (0.9, 0.5, None, True), (0.4, 0.7)], "brass", b.segs(6, 12))
    b.tube([(-7.0, 0, 9.6), (-6.4, 0, 6.0), (-3.6, 0, 3.6), (0.8, 0, 3.4), (4.2, 0, 5.2), (5.8, 0, 9.4)], 1.0, "brass", b.segs(6, 12))
    b.node("Move", (-0.8, 0, 9.8))
    b.plate(FACING, [(-2.6, 10.0), (1.4, 10.0), (1.0, 7.8), (-0.6, 5.8), (-3.0, 4.8), (-3.6, 5.8), (-2.4, 7.0), (-2.0, 8.4)], -1.1, 1.1, "steel", 0.3)
    b.node("Click", (4.4, 0, 12.2))
    b.lathe(forward(4.4, -1.6, 12.2), [(2.7, 0), (2.7, 1.5, None, True), (1.4, 1.7, "brass"), (1.2, 2.4, "brass", True), (0.8, 2.6, "brass")], "steel", b.segs(10, 20))
    b.plate(FACING, [(2.4, 13.0), (6.2, 13.4), (7.0, 16.6), (6.6, 18.6), (8.6, 19.6), (11.2, 21.6), (10.4, 23.0), (6.8, 21.8), (2.0, 21.6), (-0.6, 20.0), (-0.6, 18.0), (3.0, 18.4), (3.8, 16.6)], -2.6, -0.4, "steel", 0.35)
    b.node("Grow1")
    b.lathe(sideways(-11.4, 0, 17.4), [(1.5, 0, None, True), (1.7, 0.3), (1.7, 9.4, None, True), (1.4, 9.7)], "cream", b.segs(8, 16))
    b.plate(FACING, [(-9.2, 13.4), (-5.6, 14.4), (-5.6, 16.4), (-9.2, 16.4)], -0.6, 0.6, "gunmetal", 0.2)
    b.node("Grow2")
    b.plate(FACING, [(-10.6, 18.8), (-3.0, 18.8), (-4.0, 22.8), (-6.6, 22.8), (-8.6, 21.0)], -1.2, 1.2, "brass", 0.3)


def long_barrel(b):
    """A quick-firing gun's long tube on its trunnion, pointing up and away."""
    foot(b)
    ring(b, forward(-1.6, -5.4, 8.0), 3.4, 0.55, "steel", b.segs(12, 22), b.segs(4, 8))
    for k in range(2):
        bar(b, at(-1.6, -5.4, 8.0) @ turn("Y", 90 * k + 45) @ Vector((-3.4, 0, 0)), at(-1.6, -5.4, 8.0) @ turn("Y", 90 * k + 45) @ Vector((3.4, 0, 0)), 0.45, "steel", 4)
    b.number(at(3.4, -5.6, 1.5), 4.6, 2)
    for sy in (-1, 1):
        b.plate(at(0, sy * 3.4, 0) @ FACING, [(-6.4, 1.4), (2.4, 1.4), (0.4, 8.8), (-1.6, 10.2), (-3.6, 8.8)], -0.7, 0.7, "iron", 0.25)
    b.lathe(forward(-1.6, 4.6, 8.0), [(1.3, 0), (1.3, 9.2, None, True), (1.0, 9.5)], "brass", b.segs(8, 14))
    tube = along((-8.6, 0, 2.8), (9.6, 0, 21.4))
    b.lathe(tube, [(1.6, 0, None, True), (2.6, 0.6), (2.6, 5.0, None, True), (2.9, 5.3, "brass"), (2.9, 6.6, "brass", True), (2.3, 6.9), (2.2, 11.0)], "gunmetal", b.segs(10, 20))
    b.node("Move", tube @ Vector((0, 0, 11)))
    b.lathe(tube, [(1.9, 9.0), (1.8, 16.0, None, True), (2.2, 16.2, "brass"), (2.2, 17.2, "brass", True), (1.6, 17.5), (1.45, 22.6, None, True), (2.1, 23.0, "brass"),
                   (2.1, 25.4, "brass", True), (1.8, 25.7, "brass"), (1.0, 25.7, "dark"), (0.9, 24.0, "dark")], "cream", b.segs(10, 20))
    b.node("Grow1")
    b.lathe(tube, [(2.0, 11.6), (3.6, 12.0, None, True), (3.6, 14.8, None, True), (2.0, 15.2)], "green", b.segs(10, 20))
    b.node("Grow2")
    second = along((-2.6, 0, 1.4), (10.4, 0, 14.6))
    b.lathe(second, [(1.5, 1.0), (1.5, 14.4, None, True), (2.0, 14.7, "brass"), (2.0, 16.6, "brass", True), (1.0, 16.6, "dark"), (0.9, 15.4, "dark")], "cream", b.segs(8, 16))


def load_dividend(b):
    """Cast weights in steps with a lifting eye, as on a weighbridge."""
    foot(b, "iron", 8.6, 7.4)
    b.box(at(0, -8.2, 3.9), (7.2, 1.9, 3.8), "iron", 0.2)
    b.number(forward(0, -9.15, 3.9), 6.4, 7)
    b.box(at(0, -7.0, 8.4), (5.2, 1.8, 2.8), "cream", 0.2)
    b.number(forward(0, -7.9, 8.4), 4.4, 1)
    n = b.segs(12, 26)
    b.turned(Matrix.Diagonal((1, 0.86, 1, 1)), 10.6, 1.6, 6.2, "iron", n, 0.4)
    b.turned(at(), 7.8, 6.3, 10.4, "cream", n, 0.4)
    b.node("Move", (0, 0, 10.5))
    b.turned(at(), 5.0, 10.5, 14.2, "iron", n, 0.4)
    b.nut(at(0, 0, 14.2), 2.2, 1.7, "steel")
    ring(b, forward(0, 0, 18.6), 3.2, 0.95, "brass", b.segs(10, 22), b.segs(5, 10))
    b.node("Grow1")
    for sx in (-1, 1):
        b.lathe(sideways(sx * 7.6, 0, 9.6, sx), [(1.0, 0), (1.0, 1.0), (3.2, 1.1, None, True), (3.4, 1.4), (3.4, 3.2, None, True), (3.0, 3.5)], "iron", b.segs(10, 20))
    b.node("Grow2")
    for sx in (-1, 1):
        b.lathe(at(sx * 8.6, 0, 6.2), [(2.6, 6.8, None, True), (2.8, 7.1), (2.8, 10.6, None, True), (1.2, 11.0), (1.2, 12.6, None, True), (0.9, 12.9)], "iron", b.segs(8, 18))


def slag_rounds(b):
    """A fat shell in its hoist: hoops and posts round it, the lifting wheel on top."""
    foot(b, "iron", 8.6, 7.4)
    n = b.segs(12, 24)
    b.turned(at(), 6.8, 1.5, 2.6, "gunmetal", n, 0.25)
    b.node("Move", (0, 0, 2.6))
    b.lathe(at(), [(4.3, 2.6, None, True), (4.6, 3.0), (4.6, 9.6, None, True), (4.9, 9.8, "copper"), (4.9, 10.9, "copper", True), (4.5, 11.1, "gunmetal"), (4.0, 13.6, "gunmetal"),
                   (2.7, 15.8, "gunmetal"), (1.2, 17.2, "cream"), (0.6, 17.9, "cream")], "brass", b.segs(12, 26))
    b.node("Body")
    for z in (4.6, 12.4):
        ring(b, at(0, 0, z), 6.6, 0.7, "green", n, b.segs(4, 8))
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.tube([(sx * 5.4, sy * 3.8, 1.5), (sx * 5.4, sy * 3.8, 12.6), (sx * 1.4, sy * 1.5, 18.6)], 0.75, "green", b.segs(4, 8))
    b.box(at(0, 0, 18.4), (4.4, 4.6, 1.0), "green", 0.2)
    b.lathe(forward(0, 1.2, 20.6), [(2.5, 0, None, True), (2.1, 0.7), (2.1, 1.6), (2.5, 2.4, None, True), (0.9, 2.5, "brass"), (0.9, 3.2, "brass")], "gunmetal", n)
    b.tube([(2.2, 0, 20.6), (7.8, 0, 13.0), (8.2, 0, 5.6)], 0.5, "rope", b.segs(4, 8))
    b.lathe(sideways(6.0, 0, 5.4), [(1.9, 0, None, True), (1.9, 2.6, None, True), (0.6, 2.7), (0.6, 4.4)], "gunmetal", b.segs(8, 16))
    b.tube([(10.2, 0, 5.4), (10.2, -3.4, 3.4), (11.0, -3.6, 3.4)], 0.55, "steel", b.segs(4, 8))
    for grow, sx in (("Grow1", -1), ("Grow2", 1)):
        b.node(grow)
        b.lathe(at(sx * 9.2, 3.0 if sx > 0 else 0, 0), [(2.2, 1.5), (2.2, 9.6, None, True), (1.9, 10.0, "gunmetal"), (1.3, 13.4, "gunmetal"), (0, 15.6)], "brass", b.segs(10, 20))


def focus_lens(b):
    """A lighthouse glass in a brass hoop."""
    foot(b, "iron", 7.4, 6.4)
    b.tube([(0, 2.6, 5.6), (3.0, 4.4, 4.0), (5.4, 4.2, 1.8)], 0.55, "rubber", b.segs(4, 8))
    b.tube([(-9.8, 0, 13.6), (-10.6, -2.6, 9.6)], 0.6, "steel", b.segs(4, 8))
    b.ball(at(-10.6, -2.8, 9.0), 1.1, "brass", b.segs(6, 12), b.segs(4, 8))
    b.lathe(at(), [(3.4, 1.5), (2.0, 2.6, None, True), (1.6, 3.4)], "gunmetal", b.segs(8, 16))
    b.tube([(-10.4, 0, 13.6), (-9.8, 0, 8.4), (-6.4, 0, 4.4), (0, 0, 3.0), (6.4, 0, 4.4), (9.8, 0, 8.4), (10.4, 0, 13.6)], 0.9, "gunmetal", b.segs(5, 10))
    centre = (0, 0, 13.6)
    b.node("Move", centre)
    n = b.segs(18, 32)
    b.plate(at(0, 0, 0) @ FACING, circle(9.4, n, (0, 13.6)), -2.2, 2.2, "brass", 0.5, hole=circle(7.4, n, (0, 13.6)))
    b.lathe(forward(0, 7.6, 13.6), [(1.6, 0, None, True), (2.6, 0.6), (3.4, 2.0), (7.6, 5.0), (8.4, 6.0)], "green", n)
    b.lathe(forward(0, 0, 13.6), [(0, -1.6), (4.6, -1.1), (7.5, 0), (4.6, 1.1), (0, 1.6)], "glass", n)
    b.node("Body")
    for sx in (-1, 1):
        b.lathe(sideways(sx * 9.2, 0, 13.6, sx), [(0.9, 0), (0.9, 0.9), (1.6, 1.0, None, True), (1.6, 2.2, None, True), (1.2, 2.4)], "gunmetal", b.segs(6, 12))
    for grow, x in (("Grow1", 8.2), ("Grow2", -8.2)):
        b.node(grow)
        m = b.segs(12, 22)
        b.plate(FACING, circle(3.4, m, (x, 19.6)), 1.0, 3.2, "brass", 0.3, hole=circle(2.3, m, (x, 19.6)))
        b.lathe(forward(x, 2.1, 19.6), [(0, -0.6), (2.4, 0), (0, 0.6)], "glass", m)


def horizon_optic(b):
    """A ship's rangefinder: one long tube, an eye at each end."""
    foot(b, "iron", 7.4, 6.4)
    b.lathe(at(), [(4.6, 1.5), (4.6, 3.0, None, True), (2.4, 4.0), (2.0, 11.0), (3.0, 12.4)], "gunmetal", b.segs(10, 20))
    b.node("Move", (0, 0, 14.6))
    b.lathe(sideways(-11.4, 0, 14.6), [(2.4, 0, None, True), (2.8, 0.4), (2.8, 4.6, None, True), (2.3, 4.8, "cream"), (2.3, 18.0, "cream"), (2.8, 18.2), (2.8, 22.4, None, True), (2.4, 22.8)],
            "gunmetal", b.segs(10, 20))
    b.box(at(0, 0, 14.6), (4.2, 6.6, 6.0), "gunmetal", 0.4)
    b.node("Body")
    b.tube([(1.8, 1.0, 11.0), (4.6, 1.6, 8.4), (5.2, 2.0, 4.0), (4.6, 2.0, 1.6)], 0.6, "rubber", b.segs(4, 8))
    b.box(at(-3.0, 0, 6.4), (2.6, 1.2, 1.2), "brass", 0.2)
    b.node("Move")
    for sx in (-1, 1):
        b.lathe(forward(sx * 9.2, -2.4, 14.6), [(2.1, 0), (2.1, 1.6, None, True), (1.5, 1.6, "glass"), (0, 1.9, "glass")], "brass", b.segs(10, 18))
        b.lathe(forward(sx * 1.1, -3.2, 14.9), [(0.8, 0), (0.8, 1.8, None, True), (0.5, 1.9, "dark")], "brass", b.segs(6, 12))
    b.node("Grow1")
    b.lathe(sideways(-6.0, 0, 19.4), [(1.7, 0, None, True), (1.9, 0.3), (1.9, 11.7, None, True), (1.7, 12.0)], "cream", b.segs(8, 18))
    b.node("Grow2")
    for sx in (-1, 1):
        b.lathe(at(sx * 9.4, 0, 17.0), [(1.8, 0), (1.8, 5.4, None, True), (1.2, 6.0)], "gunmetal", b.segs(8, 16))


def sunforged_core(b):
    """A forge's trip hammer: a cam wheel lifts the great head and lets it fall on a white-hot block."""
    foot(b, "iron", 9.6, 7.4)
    b.lathe(at(-6.0, 0, 0), [(4.4, 1.5), (4.4, 2.6, None, True), (2.8, 3.4), (2.8, 4.4), (4.4, 5.2), (4.4, 6.6, None, True), (4.1, 6.9)], "gunmetal", b.segs(4, 8), 0.5)
    b.box(at(-6.0, 0, 7.9), (5.4, 4.2, 2.0), "ceramic", 0.5, GLARE)
    for y in (-3.2, 3.2):
        b.plate(at(0, y, 0) @ FACING, [(-0.4, 1.4), (6.8, 1.4), (4.4, 14.4), (3.2, 15.2), (2.0, 14.4)], -0.6, 0.6, "green", 0.3)
    b.lathe(forward(3.2, 4.4, 12.6), [(1.3, 0), (1.3, 8.8, None, True), (0.9, 9.2)], "brass", b.segs(8, 14))
    pivot = Vector((3.2, 0, 12.6))
    b.node("Move", pivot)
    arm = at(*pivot) @ turn("Y", 24)
    b.box(arm @ at(-3.0, 0, 0), (17.4, 2.4, 2.4), "cream", 0.4)
    b.box(arm @ at(-9.6, 0, 0.2), (6.2, 7.0, 9.6), "gunmetal", 0.8)
    b.box(arm @ at(-9.6, 0, -5.2), (4.8, 5.6, 1.6), "steel", 0.4)
    for y in (-0.9, 0.9):
        b.box(arm @ at(-9.6, 0, 3.0 * y), (6.6, 7.4, 0.9), "brass", 0.2)
    b.node("Click", (8.0, 0, 5.6))
    cam = []
    for i in range(8):
        for da, r in ((-0.16, 3.4), (0.0, 5.0), (0.16, 3.4)):
            a = math.tau * i / 8 + da
            cam.append((min(11.6, 7.0 + r * math.cos(a)), 6.4 + r * math.sin(a)))
    b.plate(FACING, cam, -6.0, -4.4, "brass", 0.3)
    b.lathe(forward(7.0, 4.6, 6.4), [(1.0, 0), (1.0, 10.8, None, True), (0.7, 11.2)], "steel", b.segs(6, 12))
    b.node("Grow1")
    b.box(arm @ at(-9.6, 0, 5.6), (4.6, 5.4, 1.8), "steel", 0.5)
    b.node("Grow2")
    for y in (-1, 1):
        b.lathe(at(9.0, y * 3.4 + 2.6, 0), [(1.7, 1.5), (1.7, 19.4, None, True), (2.0, 19.6, "gunmetal"), (2.0, 21.6, "gunmetal", True), (1.3, 21.6, "dark"), (1.2, 20.0, "dark")], "iron", b.segs(8, 16))


def gatling_heart(b):
    """Six barrels in a bundle, pointing up, with the crank at the side."""
    foot(b, "iron", 8.6, 7.4)
    b.box(at(0, -5.4, 4.8), (6.6, 3.6, 4.0), "green", 0.25)
    b.number(forward(0, -7.2, 4.8), 5.2, 7)
    b.lathe(at(), [(6.0, 1.5), (6.4, 2.0), (6.4, 7.4, None, True), (5.6, 8.2)], "green", b.segs(12, 24))
    b.node("Move", (0, 0, 8.0))
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        b.lathe(at(4.9 * math.cos(a), 4.9 * math.sin(a), 0), [(1.35, 7.8), (1.25, 21.0, None, True), (0.7, 21.0, "dark"), (0.6, 20.0, "dark")], "steel", b.segs(6, 12))
    for z in (9.4, 13.4):
        b.turned(at(), 6.4, z, z + 1.7, "brass", b.segs(12, 22), 0.25)
    b.node("Body")
    b.tube([(6.2, 0, 4.8), (9.6, 0, 4.8), (9.6, 0, 9.6)], 0.8, "gunmetal", b.segs(5, 10))
    b.lathe(at(9.6, 0, 9.2), [(1.3, 0, None, True), (1.5, 0.4), (1.5, 3.0, None, True), (1.2, 3.4)], "cream", b.segs(7, 14))
    b.node("Grow1")
    b.lathe(forward(-7.6, 2.4, 12.6), [(3.4, 0, None, True), (3.7, 0.3), (3.7, 4.4, None, True), (3.4, 4.7), (1.1, 4.7, "brass", True), (0.9, 5.3, "brass")], "green", b.segs(10, 20))
    b.node("Grow2")
    b.lathe(forward(7.6, 2.4, 17.6), [(3.4, 0, None, True), (3.7, 0.3), (3.7, 4.4, None, True), (3.4, 4.7), (1.1, 4.7, "brass", True), (0.9, 5.3, "brass")], "green", b.segs(10, 20))


def rime_rounds(b):
    """An ice plant's compressor and its cold coil: bare copper pipe with a crust of rime along its undersides."""
    foot(b, "iron", 9.6, 7.2)
    fins, m = [(3.8, 1.5), (3.8, 4.0, None, True), (2.8, 4.2)], at(-6.8, 0, 0)
    for k in range(b.segs(4, 5)):
        z = 5.0 + k * b.segs(2.6, 2.1)
        fins += [(2.8, z), (4.6, z + 0.1, None, True), (4.6, z + 0.9), (2.8, z + 1.1)]
    b.lathe(m, fins + [(2.8, 15.6), (3.6, 15.8, None, True), (3.6, 17.2, None, True), (2.0, 17.8)], "blue", b.segs(10, 20))
    turns, around, r, mid = 4, b.segs(8, 16), 4.7, Vector((4.8, 0.4, 0))
    path = [Vector((-6.8, 0, 17.4)), Vector((-6.6, 0, 20.6)), Vector((-4.2, 0, 21.4)), Vector((0.2, 0, 20.8))]
    for i in range(turns * around + 1):
        a = math.pi + math.tau * i / around
        path.append(mid + Vector((r * math.cos(a), r * math.sin(a), 19.6 - 13.6 * i / (turns * around))))
    path += [Vector((-1.6, 0, 4.6)), Vector((-4.0, 0, 4.0))]
    def frosted(i):
        return math.sin(i * 0.9 * 9 / around) + 0.6 * math.sin(i * 0.37 * 9 / around + 1.0) > -0.55
    b.tube(path, 0.9, "copper", b.segs(5, 8))

    def rime(line, rough):
        start = len(b.bm.verts)
        b.tube([c - Vector((0, 0, 0.65)) + (c - mid - Vector((0, 0, c.z))).normalized() * 0.25 for c in line], [0.35 if k in (0, len(line) - 1) else rough(k) for k in range(len(line))], "dark", b.segs(4, 7))
        b.stain(start, lambda c: "dfe9ea" if math.sin(c.x * 3.1 + c.z * 2.0) * math.sin(c.y * 2.7) > -0.2 else "b4cacf")

    start = 0
    for i in range(5, len(path) - 2):
        if i == len(path) - 3 or frosted(i) != frosted(start):
            if start and frosted(start) and i - start > 1:
                rime(path[start:i + 1], lambda k: 0.95 + 0.25 * math.sin(k * 2.6 + start))
            start = i
    for a, z, long in ((-100, 16.6, 3.6), (-55, 15.8, 2.4), (-125, 12.6, 2.6), (-80, 12.4, 3.8), (-35, 11.8, 2.4), (-95, 8.8, 3.4)):
        x, y = mid.x + r * math.cos(math.radians(a)), mid.y + r * math.sin(math.radians(a))
        b.lathe(along((x, y, z), (x, y, z - long)), [(0.45, 0), (0.3, long * 0.5), (0, long)], "glass", b.segs(4, 6))
    b.node("Move", (-6.8, 0, 11.0))
    b.lathe(forward(-6.8, -4.4, 11.0), [(1.0, -0.4), (1.0, 1.6), (0.6, 2.2)], "brass", b.segs(6, 12))
    ring(b, forward(-6.8, -6.0, 11.0), 3.2, 0.6, "brass", b.segs(12, 22), b.segs(4, 8))
    for k in range(3):
        a = math.pi * k / 3
        bar(b, (-6.8 - 3.2 * math.cos(a), -6.0, 11.0 - 3.2 * math.sin(a)), (-6.8 + 3.2 * math.cos(a), -6.0, 11.0 + 3.2 * math.sin(a)), 0.4, "brass", 4)
    b.node("Grow1")
    bar(b, (mid.x + 4.2, mid.y, 16.0), (mid.x + 4.2, mid.y, 22.0), 0.7, "copper", b.segs(5, 9))
    ring(b, at(mid.x, mid.y, 22.2), 4.7, 0.9, "copper", b.segs(9, 18), b.segs(5, 9))
    rime([Vector((mid.x + 4.7 * math.cos(math.radians(a)), mid.y + 4.7 * math.sin(math.radians(a)), 22.2)) for a in range(-170, 20, 24)], lambda k: 0.95 + 0.25 * math.sin(k * 2.6))
    for a, long in ((-130, 4.0), (-75, 5.4), (-25, 3.6)):
        x, y = mid.x + r * math.cos(math.radians(a)), mid.y + r * math.sin(math.radians(a))
        b.lathe(along((x, y, 21.6), (x, y, 21.6 - long)), [(0.5, 0), (0, long)], "glass", b.segs(4, 6))
    b.node("Grow2")
    b.lathe(at(-9.4, 5.4, 0), [(2.1, 1.5), (2.1, 18.4, None, True), (1.1, 20.4), (0.9, 20.6, "brass"), (0.9, 22.4, "brass", True), (0.6, 22.6)], "blue", b.segs(10, 20))


def galvanic_rounds(b):
    """A shell clamped between the two horns of a lightning arrester, wired to both."""
    foot(b, "iron", 9.2, 6.4)
    shell(b, at(0, 0, 1.5), 14.6, 2.5)
    b.turned(at(), 3.1, 6.8, 8.6, "gunmetal", b.segs(10, 18), 0.25)
    for sx in (-1, 1):
        porcelain(b, at(sx * 6.4, 0, 1.4), 6.4, 2.7)
        b.lathe(at(sx * 6.4, 0, 7.4), [(1.6, 0), (1.6, 2.0, None, True), (1.3, 2.3)], "brass", b.segs(6, 12))
        b.box(at(sx * 4.2, 0, 7.8), (5.0, 1.8, 0.9), "copper", 0.2)
        b.tube([(sx * 6.4, 0, 9.2), (sx * 4.6, 0, 12.0), (sx * 4.8, 0, 14.6), (sx * 7.4, 0, 18.0), (sx * 11.0, 0, 20.4)], 0.95, "copper", b.segs(5, 10))
    b.tube([(-6.4, -1.4, 8.2), (-8.8, -3.6, 6.0), (-8.6, -4.6, 2.6), (-6.0, -5.0, 1.8)], 0.55, "rubber", b.segs(4, 8))
    b.node("Spark", (0, 0, 16.0))
    b.tube([(-4.8, 0, 14.4), (-2.6, 0, 16.0), (-1.4, 0, 14.8), (0, 0, 16.2), (1.6, 0, 14.6), (2.8, 0, 15.8), (4.8, 0, 14.4)], 0.35, "glass", 4)
    b.node("Grow1")
    for sx in (-1, 1):
        b.ball(at(sx * 10.0, 0, 21.2), 1.6, "brass", b.segs(8, 14), b.segs(5, 8))
    b.node("Grow2")
    b.tube([(-10.0, 0, 21.2), (-6.0, 0, 19.6), (-3.4, 0, 22.4), (0.6, 0, 19.0), (3.6, 0, 22.0), (6.4, 0, 19.8), (10.0, 0, 21.2)], 0.75, "glass", b.segs(4, 6))


# --- patterns -------------------------------------------------------------------------------------------------------------------

def _nozzle(b, centre, degrees, start, end, r=2.1):
    a = math.radians(degrees)
    way = Vector((math.cos(a), 0, math.sin(a)))
    b.lathe(along(centre + way * start, centre + way * end), [(r * 0.8, 0), (r * 0.8, (end - start) * 0.35, None, True), (r * 1.0, (end - start) * 0.4, "brass"),
            (r * 1.65, end - start, "brass", True), (r * 1.2, end - start, "dark"), (r * 0.6, (end - start) * 0.6, "dark")], "gunmetal", b.segs(8, 18))


def cross_split(b):
    """A four-way pipe piece, a nozzle on every arm."""
    flange(b)
    b.tube([(0, 2.0, 12.4), (0, 6.6, 12.4), (0, 7.4, 10.6), (0, 7.0, 1.4)], 1.5, "gunmetal", b.segs(6, 12))
    b.tube([(0, 7.0, 6.4), (7.0, 6.4, 6.4)], 0.6, "steel", b.segs(4, 8))
    ring(b, sideways(7.4, 6.4, 6.4), 2.3, 0.5, "brass", b.segs(10, 20), b.segs(4, 8))
    centre = Vector((0, 0, 12.0))
    b.lathe(at(), [(2.2, 1.5), (2.2, 3.0)], "gunmetal", b.segs(8, 16))
    b.box(at(*centre), (7.0, 6.4, 7.0), "cream", 0.9)
    for degrees in (0, 90, 180, 270):
        _nozzle(b, centre, degrees, 3.2, 10.6 if degrees != 270 else 9.4, 2.3)
    b.node("Move", centre)
    b.lathe(forward(0, -3.1, 12.0), [(1.6, 0), (1.6, 1.0), (2.6, 1.1, None, True), (2.6, 2.0, None, True), (2.2, 2.2)], "brass", b.segs(6, 12))
    b.node("Grow1")
    for degrees in (45, 135):
        _nozzle(b, centre, degrees, 3.4, 12.0, 1.5)
    b.node("Grow2")
    for degrees in (225, 315):
        _nozzle(b, centre, degrees, 3.4, 12.0, 1.5)


def spiral_wave(b):
    """An auger in an open trough that screws every shell on its way out."""
    foot(b, "iron", 8.6, 6.6)
    z = 11.4
    for x in (-6.4, 5.6):
        b.box(at(x, 0, 3.4), (2.0, 8.6, 4.4), "iron", 0.3)
    n, trough, inner = b.segs(8, 16), [], []
    for i in range(n + 1):
        a = math.pi + math.pi * i / n
        trough.append((7.0 * math.cos(a), z + 6.9 * math.sin(a)))
        inner.append((6.1 * math.cos(a), z + 6.0 * math.sin(a)))
    b.plate(turn("Z", 90) @ FACING, trough + inner[::-1], -7.6, 8.4, "cream", 0.2)
    b.node("Move", (0, 0, z))
    b.lathe(sideways(-8.6, 0, z), [(1.7, 0), (1.7, 15.2)], "gunmetal", b.segs(8, 14))
    b.screw(sideways(-7.8, 0, z), 1.6, 5.7, 14.0, 3.0, "violet", b.segs(36, 72), 0.8)
    b.lathe(sideways(6.4, 0, z), [(2.5, 0, None, True), (2.5, 0.4), (2.5, 1.6, None, True), (2.0, 2.0, "gunmetal"), (1.3, 3.6, "gunmetal"), (0, 5.1)], "brass", b.segs(10, 18))
    b.node("Body")
    teeth, cog = 12, []
    for i in range(teeth):
        for da, r in ((-0.12, 5.0), (0.12, 5.0), (0.18, 4.1), (0.34, 4.1)):
            a = math.tau * i / teeth + da
            cog.append((r * math.cos(a), z + r * math.sin(a)))
    b.plate(turn("Z", 90) @ FACING, cog, 9.0, 10.6, "brass", 0.2)
    b.lathe(sideways(-10.4, 0, z, -1), [(1.4, 0), (1.4, 1.0, None, True), (1.0, 1.2)], "steel", 6)
    b.node("Grow1")
    b.lathe(at(-3.4, 0, 17.4), [(2.0, 0), (2.0, 1.4), (4.6, 5.0, None, True), (4.6, 5.8, None, True), (3.8, 5.8, "dark"), (1.4, 1.8, "dark")], "green", b.segs(4, 8), 0.5)
    b.node("Grow2")
    b.lathe(sideways(1.4, 0, 20.4), [(0.9, 0), (0.9, 8.4)], "gunmetal", b.segs(6, 12))
    b.screw(sideways(1.8, 0, 20.4), 0.8, 2.6, 8.0, 2.5, "violet", b.segs(20, 40), 0.5)


def chain_arc(b):
    """A surge generator: three capacitors on a leaning ladder, and the bent copper rods the charge jumps from, ball to ball."""
    foot(b, "iron", 9.2, 7.2)
    low, high = Vector((-9.0, 0, 1.4)), Vector((10.0, 0, 9.6))
    way = (high - low).normalized()
    up = Vector((-way.z, 0, way.x))
    for y in (-3.6, 3.6):
        bar(b, low + Vector((0, y, 0)), high + Vector((0, y, 0)), 0.9, "green", b.segs(4, 8))
        bar(b, (8.4, y, 1.4), (8.0, y, 8.6), 0.8, "green", b.segs(4, 8))
    balls = []
    for s in (0.10, 0.48, 0.86):
        c = low.lerp(high, s) + up * 1.0
        b.lathe(forward(c.x, 5.0, c.z), [(2.5, 0, None, True), (2.8, 0.3), (2.8, 9.2, None, True), (2.5, 9.5, "cream"), (1.0, 9.6, "brass"), (1.0, 10.6, "brass", True), (0.7, 10.8, "brass")], "blue", b.segs(10, 20))
        porcelain(b, at(c.x, 0, c.z + 2.4), 3.6, 1.7)
        balls.append(Vector((c.x, 0, c.z + 7.2)))
        b.ball(at(*balls[-1]), 1.9, "brass", b.segs(8, 14), b.segs(6, 9))
    b.tube([(-8.0, -5.6, 3.8), (-9.6, -6.6, 3.4), (-7.0, -6.6, 1.8)], 0.55, "rubber", b.segs(4, 8))
    b.node("Move", balls[1])
    for p, q in zip(balls, balls[1:]):
        # A copper rod soldered to one ball and bent up, over and down until it all but touches the next.
        path = [p.lerp(q, k) + Vector((0, -0.3, h)) for k, h in ((0.0, 1.4), (0.16, 4.6), (0.34, 2.9), (0.50, 5.6), (0.62, 3.0), (0.74, 4.5), (0.80, 2.4))]
        start = len(b.bm.verts)
        b.tube(path, 0.6, "copper", b.segs(5, 8))
        b.tube([path[3], path[3].lerp(path[4], 0.3) + Vector((0, -0.2, 1.7)), path[3] + Vector((0.6, -0.2, 2.6))], [0.5, 0.45, 0.3], "copper", b.segs(4, 8))
        b.stain(start, lambda c: "3a302a" if (c - path[-1]).length < 1.2 or c.z > path[3].z - 0.6 else "6e5442" if (c - path[1]).length < 1.0 or (c - path[5]).length < 1.0 else "ab8660")
        b.tube([path[-1], q + (path[-1] - q).normalized() * 1.7], [0.4, 0.3], "glass", 4, worn=GLARE)
    b.node("Grow1")
    porcelain(b, at(9.6, 4.0, 1.5), 17.4, 1.8)
    b.ball(at(9.6, 4.0, 20.6), 2.0, "brass", b.segs(8, 14), b.segs(5, 8))
    b.node("Grow2")
    porcelain(b, at(-9.4, 3.6, 1.5), 13.6, 1.8)
    b.ball(at(-9.4, 3.6, 16.6), 2.1, "brass", b.segs(8, 14), b.segs(5, 8))


# --- moves ----------------------------------------------------------------------------------------------------------------------

def grip_tread(b):
    """A length of crawler track round two wheels."""
    foot(b, "iron", 7.0, 6.6)
    line, inner, lugs = [], [], b.segs(16, 16)
    half, r, z = 5.4, 4.7, 7.2
    around = 4 * half + math.tau * r

    def loop(s, out):
        s %= around
        if s < 2 * half:
            return (-half + s, z + r + out)
        s -= 2 * half
        if s < math.pi * r:
            a = math.pi / 2 - s / r
            return (half + (r + out) * math.cos(a), z + (r + out) * math.sin(a))
        s -= math.pi * r
        if s < 2 * half:
            return (half - s, z - r - out)
        a = -math.pi / 2 - (s - 2 * half) / r
        return (-half + (r + out) * math.cos(a), z + (r + out) * math.sin(a))

    for i in range(lugs):
        for share, out in ((0.04, 1.4), (0.46, 1.4), (0.54, 0.1), (0.96, 0.1)):
            line.append(loop((i + share) * around / lugs, out))
            inner.append(loop((i + share) * around / lugs, -0.8))
    b.plate(FACING, line, -4.6, 4.6, "rubber", 0.2, hole=inner)
    b.node("Move", (-half, 0, z))
    b.turned(forward(-half, 0, z), 3.8, -4.0, 4.0, "cream", b.segs(10, 20), 0.4)
    b.lathe(forward(-half, 4.0, z), [(1.3, 0), (1.3, 8.6, None, True), (0.9, 9.0)], "brass", 6)
    b.node("Body")
    b.turned(forward(half, 0, z), 3.8, -4.0, 4.0, "cream", b.segs(10, 20), 0.4)
    b.lathe(forward(half, 4.0, z), [(1.3, 0), (1.3, 8.6, None, True), (0.9, 9.0)], "brass", 6)
    b.box(at(0, -4.7, z), (12.4, 1.0, 3.0), "green", 0.25)
    b.number(forward(0, -5.2, z), 5.0, 0)
    b.node("Grow1")
    b.plate(FACING, [(-11.4, 14.0), (11.4, 14.0), (9.0, 16.2), (-9.0, 16.2)], -4.8, 4.8, "green", 0.3)
    b.node("Grow2")
    b.lathe(at(6.0, 0, 16.0), [(1.6, 0), (1.6, 6.0, None, True), (1.1, 6.4)], "gunmetal", b.segs(8, 16))
    b.lathe(at(-6.0, 0, 16.0), [(1.6, 0), (1.6, 6.0, None, True), (1.1, 6.4)], "gunmetal", b.segs(8, 16))


def vent_baffle(b):
    """A ship's ventilator: a bent cowl with a wide mouth and a fan in it."""
    foot(b, "iron", 7.6, 7.0)
    b.tube([(5.8, -1.4, 6.4), (8.4, -3.4, 8.4), (9.0, -3.8, 11.4)], 0.55, "steel", b.segs(4, 8))
    b.ball(at(9.0, -3.8, 11.8), 1.1, "brass", b.segs(6, 12), b.segs(4, 8))
    b.number(at(-1.4, -5.2, 1.5), 5.0, 6)

    def cowl(turned, x, y, size):
        frame = at(x, y, 0) @ turn("Z", turned) @ Matrix.Scale(size, 4)
        path = [(3.4, 0, 1.4 / size), (3.4, 0, 7.0), (2.9, 0, 10.8), (0.8, 0, 13.8), (-2.4, 0, 15.0), (-5.4, 0, 15.0)]
        b.tube([frame @ Vector(p) for p in path], [r * size for r in (3.4, 3.4, 3.8, 4.8, 6.2, 7.4)], "cream", b.segs(12, 24))
        mouth = frame @ along((-5.2, 0, 15.0), (-7.0, 0, 15.0))
        b.lathe(mouth, [(7.4 * size, 0), (8.0 * size, 0.5, None, True), (8.0 * size, 1.5, None, True), (6.6 * size, 1.6, "dark"), (5.6 * size, 0.4, "dark")], "brass", b.segs(12, 24))
        return mouth

    mouth = cowl(32, 1.6, 1.0, 1.0)
    b.node("Move", mouth @ Vector((0, 0, 1.0)))
    for i in range(5):
        b.box(mouth @ at(0, 0, 0.9) @ turn("Z", 72 * i) @ at(3.4, 0, 0) @ turn("X", 32), (5.6, 2.8, 0.4), "steel", 0.1)
    b.lathe(mouth, [(1.6, 0.4), (1.6, 1.8, None, True), (0.8, 2.6)], "brass", b.segs(8, 14))
    b.node("Grow1")
    cowl(150, 5.0, 3.6, 0.52)
    b.node("Grow2")
    b.lathe(at(3.9, 2.0, 13.6), [(1.7, 0), (1.7, 6.4), (3.4, 6.6, None, True), (3.4, 7.4, None, True), (0.6, 9.2)], "gunmetal", b.segs(8, 18))


def spring_shims(b):
    """A buffer spring under a stack of round plates."""
    foot(b, "iron", 8.6, 7.4)
    b.box(at(0, -6.4, 2.9), (5.8, 2.0, 3.0), "gunmetal", 0.2)
    b.number(forward(0, -7.4, 2.9), 5.0, 4)
    b.turned(at(), 7.2, 1.5, 2.8, "gunmetal", b.segs(12, 22), 0.25)
    turns, steps = 3.0, b.segs(30, 60)
    start = len(b.bm.verts)
    b.tube([(5.4 * math.cos(math.tau * turns * i / steps), 5.4 * math.sin(math.tau * turns * i / steps), 3.6 + 9.6 * i / steps) for i in range(steps + 1)], 1.35, "blue", b.segs(6, 10), worn=CLEAN)
    # Bare on the outside of each turn, where things rub it.
    for v in list(b.bm.verts)[start:]:
        v[b.edge] = int(v.co.xy.length > 5.4 + 1.35 * 0.93)
    bar(b, (0, 0, 2.0), (0, 0, 14.0), 1.5, "steel", b.segs(6, 12))
    b.node("Move", (0, 0, 14.4))
    b.turned(at(), 7.6, 14.2, 16.2, "brass", b.segs(12, 24), 0.3)
    b.nut(at(0, 0, 16.2), 2.0, 1.4)
    b.node("Grow1")
    b.turned(at(), 9.4, 16.4, 18.6, "cream", b.segs(12, 24), 0.3)
    b.node("Grow2")
    b.turned(at(), 11.4 * 0.82, 18.8, 19.4, "gunmetal", b.segs(12, 24), 0.15)
    b.turned(at(), 7.0, 19.4, 22.6, "brass", b.segs(12, 24), 0.3)


def runner_overclock(b):
    """A steam engine's governor: two balls that swing out as it runs faster."""
    foot(b)
    b.tube([(4.6, -2.0, 3.0), (8.4, -4.0, 4.0), (9.6, -4.4, 6.4)], 0.55, "steel", b.segs(4, 8))
    b.ball(at(9.7, -4.4, 6.8), 1.0, "rubber", b.segs(6, 12), b.segs(4, 8))
    b.box(at(0, -5.2, 2.9), (5.6, 2.6, 2.8), "gunmetal", 0.2)
    b.number(forward(0, -6.5, 2.9), 4.8, 3)
    b.lathe(at(), [(5.4, 1.5), (5.4, 3.6, None, True), (2.6, 5.0), (2.2, 6.0)], "cream", b.segs(10, 20))
    b.node("Move", (0, 0, 6.0))
    b.lathe(at(), [(1.0, 5.0), (1.0, 20.4), (2.0, 20.6, "brass"), (2.0, 22.0, "brass", True), (1.0, 22.8, "brass")], "steel", b.segs(6, 12))
    b.lathe(at(), [(2.9, 6.4, None, True), (2.9, 7.6, None, True), (1.9, 7.8), (1.9, 9.6), (2.9, 9.8, None, True), (2.9, 11.0, None, True), (1.4, 11.3)], "brass", b.segs(8, 18))
    for sx in (-1, 1):
        ball = Vector((sx * 8.2, 0, 13.0))
        bar(b, (sx * 0.8, 0, 21.0), ball, 0.75, "gunmetal", b.segs(5, 8))
        bar(b, (sx * 1.6, 0, 7.6), ball, 0.75, "gunmetal", b.segs(5, 8))
        b.ball(at(*ball), 3.3, "gunmetal", b.segs(10, 18), b.segs(6, 10))
        b.lathe(along(ball + Vector((0, 0, 3.0)), ball + Vector((0, 0, 4.4))), [(1.1, 0), (0.9, 1.0, None, True), (0.5, 1.3)], "brass", b.segs(6, 10))
    b.node("Grow1")
    for sx in (-1, 1):
        bar(b, (sx * 1.0, 0, 21.2), (sx * 7.0, 0, 21.2), 0.6, "gunmetal", b.segs(5, 8))
        b.ball(at(sx * 7.6, 0, 21.0), 1.9, "cream", b.segs(8, 14), b.segs(5, 8))
    b.node("Grow2")
    for sx in (-1, 1):
        b.turned(sideways(0, 0, 4.6), 3.4, sx * 9.6 - 1.2, sx * 9.6 + 1.2, "brass", b.segs(10, 20), 0.3)


def pylon_capacitor(b):
    """The pilot's own wall pylon, small: anchor plate, finned mast and four dark insulators, on a launching spring."""
    foot(b, "iron", 8.6, 7.4)
    turns, steps = 2.0, b.segs(20, 44)
    b.tube([(4.6 * math.cos(math.tau * turns * i / steps), 4.6 * math.sin(math.tau * turns * i / steps), 2.4 + 3.4 * i / steps) for i in range(steps + 1)], 0.95, "copper", b.segs(5, 8))
    b.node("Move", (0, 0, 7.0))
    b.lathe(at(), [(8.8, 6.6, None, True), (9.2, 7.0), (9.2, 7.8, None, True), (8.4, 8.2, "gunmetal", True), (7.8, 8.5, "gunmetal"), (4.8, 8.5, "gunmetal"), (4.0, 9.6, "gunmetal")], "cream", 8, 0.5)
    b.lathe(at(), [(3.2, 9.0), (1.9, 21.6), (2.7, 22.0, None, True), (2.7, 22.9, None, True), (2.3, 23.1)], "cream", 8, 0.5)
    for f in (0.24, 0.44, 0.64, 0.84):
        z, r = 8.6 + 13.4 * f, 3.2 - 1.3 * f
        b.lathe(at(0, 0, z), [(r, -0.9), (r + 2.0, -0.4, None, True), (r + 2.0, 0.4), (r, 0.9)], "rubber", b.segs(10, 20))
    b.node("Grow1")
    for sx in (-1, 1):
        b.plate(FACING, [(sx * 3.4, 8.4), (sx * 10.8, 8.4), (sx * 10.8, 9.8), (sx * 3.0, 17.6)], -0.6, 0.6, "gunmetal", 0.2)
    b.node("Grow2")
    for sx in (-1, 1):
        b.lathe(at(sx * 9.2, 0, 8.2), [(1.8, 0), (1.8, 9.0, None, True), (1.2, 9.6, "ceramic"), (1.2, 11.4, "ceramic"), (0.6, 11.6, "brass"), (0.6, 13.6, "brass")], "blue", b.segs(8, 16))


# --- hooks and haul ----------------------------------------------------------------------------------------------------------------

def winch_pawl(b):
    """A hand winch seen from the rope's side: drum, falling rope and hook, and the toothed wheel its pawl holds."""
    foot(b, "iron", 9.2, 6.6)
    z = 13.4
    side = turn("Z", 90) @ FACING
    for x in (-8.4, 7.2):
        b.plate(at(x, 0, 0) @ side, [(-5.8, 1.4), (5.8, 1.4), (3.0, 15.6), (1.2, 17.0), (-1.2, 17.0), (-3.0, 15.6)], -0.6, 0.6, "green", 0.3)
    bar(b, (-8.4, 4.2, 4.6), (7.2, 4.2, 4.6), 0.8, "iron", b.segs(5, 10))
    b.number(sideways(-9.0, 0.3, 7.4, -1) @ turn("Z", -90), 5.0, 1)
    axle = sideways(0, 0, z)
    b.node("Move", (0, 0, z))
    b.wound(axle @ at(0, 0, -0.6), 3.4, 5.3, 1.05, 5, "rope", b.segs(12, 24))
    for x in (-7.2, 5.4):
        b.lathe(axle, [(6.6, x, None, True), (7.0, x + 0.3), (7.0, x + 0.8, None, True), (6.6, x + 1.1)], "gunmetal", b.segs(12, 24))
    # Small teeth lean one way, so the pawl lets them pass and then holds them.
    teeth, rim = 14, []
    for i in range(teeth):
        a = math.tau * i / teeth
        rim += [(5.6 * math.cos(a), z + 5.6 * math.sin(a)), (4.6 * math.cos(a + 0.08), z + 4.6 * math.sin(a + 0.08))]
    b.plate(side, rim, -9.6, -8.2, "steel", 0.2)
    b.lathe(axle, [(1.6, -9.4), (1.6, 10.2, None, True), (1.1, 10.6)], "brass", b.segs(6, 14))
    b.node("Click", (8.9, 2.6, 20.6))
    b.plate(side, [(3.4, 20.0), (3.0, 21.8), (1.4, 22.0), (-2.6, 20.6), (-3.6, 17.8), (-2.6, 17.6), (-1.4, 19.0), (1.6, 19.6)], -9.5, -8.3, "brass", 0.2)
    b.node("Body")
    b.tube([(7.4, 3.4, 15.0), (8.6, 3.2, 18.0), (8.7, 2.4, 20.8)], 0.7, "green", b.segs(5, 8))
    # The rope comes off the front of the drum and ends in the hook.
    b.tube([(-0.6, -5.4, z), (-0.6, -7.4, z - 2.0), (-0.6, -7.8, 8.2)], 0.85, "rope", b.segs(6, 10))
    b.lathe(at(-0.6, -7.8, 6.8), [(1.2, 0, None, True), (1.5, 0.3), (1.5, 2.0, None, True), (1.0, 2.4)], "brass", b.segs(8, 14))
    b.tube([(-0.6, -7.9, 7.0), (-0.6, -7.9, 5.4), (1.8, -7.9, 4.2), (2.6, -7.9, 2.0), (1.0, -7.9, 0.2), (-1.6, -7.9, 0.0), (-3.4, -7.9, 1.6), (-3.8, -7.9, 3.4)], [0.8, 1.0, 1.25, 1.35, 1.35, 1.2, 0.8, 0.15], "steel", b.segs(6, 12))
    b.node("Grow1")
    b.wound(sideways(-0.6, 1.2, 20.6), 1.4, 2.0, 0.9, 5, "rope", b.segs(8, 18))
    for x in (-6.4, 4.4):
        b.turned(sideways(x, 1.2, 20.6), 2.6, 0, 0.8, "gunmetal", b.segs(10, 18), 0.15)
        b.plate(at(x + 0.4, 1.2, 0) @ side, [(-1.0, 15.0), (1.0, 15.0), (0.8, 21.0), (-0.8, 21.0)], -0.4, 0.4, "green", 0.1)
    b.node("Grow2")
    b.tube([(-9.2, 0, z), (-10.4, 0, z), (-10.6, -4.6, z + 5.4)], 0.75, "steel", b.segs(5, 8))
    b.lathe(sideways(-11.6, -4.6, z + 5.4), [(1.2, 0, None, True), (1.4, 0.3), (1.4, 5.0, None, True), (1.1, 5.3)], "cream", b.segs(8, 14))


def arc_coil(b):
    """A Ruhmkorff spark coil: copper turns between two flanges, and two brass balls a spark apart."""
    foot(b)
    z = 7.0
    for sx in (-1, 1):
        b.box(at(sx * 6.6, 0, 2.6), (1.8, 8.0, 2.8), "iron", 0.3)
    axle = at(0, 0, z) @ turn("Y", 90)
    b.stamp(at(0, -5.8, 1.5), 6.0)
    b.wound(axle, 3.2, 4.5, b.segs(0.96, 0.83), b.segs(6, 7), "copper", b.segs(12, 22))
    top = 16.0
    for sx in (-1, 1):
        b.lathe(axle @ (Matrix.Identity(4) if sx > 0 else turn("X", 180)),
                [(5.0, 5.7, None, True), (5.3, 6.0), (5.3, 7.1, None, True), (5.0, 7.4), (2.4, 7.4, "brass", True), (2.0, 8.2, "brass")] if b.fine
                else [(5.3, 5.7), (5.3, 7.1, None, True), (5.0, 7.4), (2.4, 7.4, "brass"), (2.0, 8.2, "brass")], "rubber", b.segs(12, 22))
        b.tube([(sx * 8.1, 0, z), (sx * 9.4, -1.6, 5.8), (sx * 9.2, -4.4, 3.6), (sx * 7.4, -5.7, 2.4)], 0.42, "rubber", b.segs(3, 8))
        porcelain(b, at(sx * 6.5, 0, 11.6), 3.2, 2.1)
        b.lathe(at(sx * 6.5, 0, 0), [(1.2, 14.6), (1.2, 17.0, None, True), (0.8, 17.4)], "brass", b.segs(6, 14))
        b.tube([(sx * 9.0, 0, top), (sx * 3.2, 0, top)], 0.5, "brass", b.segs(4, 8))
        b.ball(sideways(sx * 2.8, 0, top), 2.0, "brass", b.segs(8, 14), b.segs(5, 7))
        b.lathe(sideways(sx * 9.0, 0, top, sx), [(0.9, 0, None, True), (1.1, 0.3), (1.1, 1.2, None, True), (0.8, 1.5)] if b.fine else [(1.1, 0), (1.0, 1.5)], "rubber", b.segs(5, 8))
    # An enamel works plate on two screws, its rim chipped down to the iron.
    chipped = [(x * (0.94 if i in (3, 4, 11) else 1.0), y * (0.94 if i in (3, 4, 11) else 1.0)) for i, (x, y) in enumerate(cut_corners(2.7, 2.3, 0.5) if not b.fine else circle(2.7, 16))]
    face = forward(0, -4.9, z)
    b.plate(face, [(x * 1.1, y * 1.1) for x, y in (cut_corners(2.7, 2.3, 0.5) if not b.fine else circle(2.7, 16))], 0, 0.35, "iron", 0.1)

    def badge():
        b.plate(face, chipped, 0.3, 0.6, "cream", 0.1)
        b.plate(face, [(x * 1.7, y * 1.7) for x, y in ((0.25, 1.0), (-0.62, -0.12), (-0.08, -0.12), (-0.32, -1.0), (0.62, 0.22), (0.06, 0.22), (0.62, 1.0))], 0.55, 0.68, "dark", 0.03)
        for sx in (-1, 1):
            b.lathe(face @ at(sx * 2.1, 0, 0.55), [(0.4, 0), (0.3, 0.25)], "steel", b.segs(4, 8))

    b.mark("badge", face, chipped, 0.6, badge)
    b.node("Spark", (0, 0, top))
    b.tube([(-1.4, 0, top), (-0.5, 0, top + 0.9), (0.4, 0, top - 0.8), (1.4, 0, top)], 0.32, "glass", 4)
    b.node("Grow1")
    for sx in (-1, 1):
        porcelain(b, at(sx * 6.5, 0, 17.2), 3.4, 1.8)
        b.tube([(sx * 6.5, 0, 20.4), (sx * 6.5, 0, 21.4), (sx * 3.4, 0, 21.4)], 0.55, "brass", b.segs(4, 8))
        b.ball(sideways(sx * 3.0, 0, 21.4), 1.7, "brass", b.segs(8, 14), b.segs(5, 7))
    b.node("Grow2")
    for sx in (-1, 1):
        b.lathe(at(sx * 9.4, 4.6, 0), [(2.0, 1.5), (2.0, 8.6, None, True), (1.4, 9.2, "ceramic"), (1.4, 11.4, "ceramic"), (0.5, 11.6, "brass"), (0.5, 14.6, "brass"), (1.1, 15.0, "brass"),
                                                 (0, 16.2, "brass")], "copper", b.segs(8, 18))


def live_line(b):
    """A short harpoon gun over the drum that holds its line."""
    foot(b, "iron", 9.2, 7.2)
    z = 6.6
    side = turn("Z", 90) @ FACING
    for x in (-5.6, 5.6):
        b.plate(at(x, 0, 0) @ side, [(-6.0, 1.4), (6.0, 1.4), (2.2, 12.6), (-2.2, 12.6)], -0.6, 0.6, "green", 0.3)
    b.wound(sideways(0, 0, z), 2.6, 4.2, 0.85, 6, "rope", b.segs(12, 24))
    b.lathe(sideways(-7.2, 0, z), [(1.3, 0), (1.3, 14.4, None, True), (1.0, 14.6)], "brass", b.segs(6, 12))
    b.lathe(at(0, 0, 11.6), [(6.0, 0, None, True), (6.0, 1.0, None, True), (2.4, 1.2), (2.0, 3.0)], "gunmetal", b.segs(10, 20))
    gun = along((9.6, 0, 14.8), (-11.0, 0, 18.4))
    b.lathe(gun, [(1.6, 0.4, None, True), (2.6, 1.0), (2.6, 8.4, None, True), (2.9, 8.6, "brass"), (2.9, 10.2, "brass", True), (2.2, 10.4), (2.2, 12.6, None, True), (1.3, 12.6, "dark"), (1.2, 11.6, "dark")], "gunmetal", b.segs(10, 20))
    b.tube([gun @ Vector((0, 0, 0.8)), (10.6, 0, 12.8), (10.8, 0, 9.4)], 0.85, "cream", b.segs(5, 10))
    b.node("Move", gun @ Vector((0, 0, 12.6)))
    b.lathe(gun, [(0.85, 11.0), (0.85, 17.4, None, True), (1.4, 17.6), (0.0, 21.6)], "steel", b.segs(6, 12))
    # The barbs fold forward to go in and open to hold. Drawn along the gun, tip first.
    way, across = Vector((-0.985, 0.172)), Vector((0.172, 0.985))
    for s in (-1, 1):
        b.plate(FACING, [Vector((9.6, 14.8)) + way * far + across * (s * out) for far, out in ((20.8, 0.5), (14.0, 5.0), (12.8, 4.2), (17.0, 0.5))], -0.7, 0.7, "cream", 0.15)
    b.tube([gun @ Vector((0, -1.1, 13.4)), (-4.6, -4.4, 11.6), (-3.2, -5.0, 8.4), (-2.6, -4.2, z)], 0.6, "rope", b.segs(5, 8))
    b.node("Grow1")
    upper = along((7.4, 0, 19.0), (-9.4, 0, 21.8))
    b.lathe(upper, [(1.5, 0, None, True), (1.7, 0.4), (1.7, 7.6, None, True), (0.7, 7.8, "steel"), (0.7, 13.2, "steel", True), (1.4, 13.4, "cream"), (0, 16.8)], "gunmetal", b.segs(8, 16))
    b.node("Grow2")
    for sx in (-1, 1):
        b.wound(sideways(sx * 9.4, 0, 4.6), 0.8, 2.6, 0.7, 2, "rope", b.segs(10, 18))


def magnet_spool(b):
    """An electromagnet: a blue iron yoke, open end up, a copper winding and its cable on each leg."""
    foot(b, "iron", 8.6, 7.0)
    n, out, inn = b.segs(8, 16), 9.2, 4.2
    line = [(out * math.cos(math.pi + math.pi * i / n), 10.4 + 8.8 * math.sin(math.pi + math.pi * i / n)) for i in range(n + 1)]
    back = [(inn * math.cos(-math.pi * i / n), 10.4 + inn * math.sin(-math.pi * i / n)) for i in range(n + 1)]
    b.plate(FACING, line + [(out, 14.2), (inn, 14.2)] + back + [(-inn, 14.2), (-out, 14.2)], -3.0, 3.0, "blue", 0.5)
    for sx in (-1, 1):
        b.box(at(sx * 6.7, 0, 16.8), (5.0, 6.0, 5.4), "steel", 0.4)
        b.wound(at(sx * 6.7, 0, 12.0) @ turn("Z", 45), 3.6, 4.3, 0.75, 4, "copper", b.segs(8, 18))
    b.tube([(-8.6, -3.4, 9.0), (-10.4, -4.6, 5.6), (-8.0, -5.6, 2.2), (0, -6.0, 2.2), (8.0, -5.6, 2.2), (10.4, -4.6, 5.6), (8.6, -3.4, 9.0)], 0.6, "rubber", b.segs(4, 8))
    b.box(at(0, -5.4, 2.4), (4.6, 2.0, 2.2), "gunmetal", 0.2)
    bar(b, (-4.6, 0, 16.6), (4.6, 0, 16.6), 0.55, "steel", b.segs(5, 10))
    b.node("Move", (0, 0, 16.6))
    b.nut(at(0, 1.0, 16.6) @ turn("X", 90), 2.0, 2.0, "brass")
    b.node("Grow1")
    for sx in (-1, 1):
        b.box(at(sx * 6.7, 0, 21.0), (6.8, 6.6, 3.2), "steel", 0.4)
    b.node("Grow2")
    for sx in (-1, 1):
        b.nut(sideways(sx * 9.0, 0, 17.0, sx), 2.4, 2.2, "brass")


def drop_weight(b):
    """A drop hammer: a cast block held high between two rails by a rope over a pulley."""
    foot(b, "iron", 9.2, 7.4)
    b.box(at(0, 0, 2.6), (9.4, 8.4, 2.6), "steel", 0.4)
    for sx in (-1, 1):
        b.box(at(sx * 7.6, 0, 11.2), (2.0, 4.4, 19.6), "green", 0.3)
        b.plate(at(sx * 7.6, 0, 0) @ turn("Z", 90) @ FACING, [(1.8, 1.4), (6.2, 1.4), (1.8, 9.0)], -0.6, 0.6, "green", 0.2)
    b.box(at(0, 0, 19.6), (17.8, 3.0, 1.8), "green", 0.3)
    b.lathe(forward(0, 1.6, 20.4), [(2.7, 0, None, True), (2.1, 0.8), (2.1, 2.4), (2.7, 3.2, None, True), (1.0, 3.3, "brass"), (0.9, 4.2, "brass")], "gunmetal", b.segs(12, 24))
    b.tube([(2.3, 0, 20.4), (4.8, -2.8, 12.0), (8.2, -3.6, 4.6)], 0.55, "rope", b.segs(5, 8))
    b.node("Move", (0, 0, 13.0))
    bar(b, (-2.3, 0, 20.2), (-1.2, 0, 16.4), 0.6, "rope", b.segs(5, 8))
    b.box(at(0, 0, 12.9), (12.6, 7.6, 7.2), "gunmetal", 0.7)
    b.box(at(0, 0, 8.6), (6.6, 6.0, 1.8), "steel", 0.4)
    b.number(forward(0, -3.8, 13.0), 7.0, 5)
    b.node("Grow1")
    for sx in (-1, 1):
        b.box(at(sx * 10.0, 0, 13.0), (3.0, 6.6, 6.0), "gunmetal", 0.4)
    b.node("Grow2")
    for sx in (-1, 1):
        b.plate(FACING, [(sx * 3.2, 20.4), (sx * 9.0, 20.4), (sx * 7.6, 23.1), (sx * 4.6, 23.1)], -2.0, 2.0, "steel", 0.3)


# --- hull and stores ------------------------------------------------------------------------------------------------------------

def rivet_plating(b):
    """Armour from boiler plate: three bent courses that overlap, riveted, with the dents of what it stopped."""
    foot(b, "iron", 8.8, 7.0)
    for sx in (-1, 1):
        b.plate(at(sx * 4.4, 0, 0) @ turn("Z", 90) @ FACING, [(-3.4, 1.4), (6.4, 1.4), (-3.4, 18.0)], -0.6, 0.6, "iron", 0.2)

    def course(low, high, y, metal, wide=5.6):
        for sx in (-1, 0, 1):
            frame = at(sx * wide, y, 0) @ turn("Z", 34 * sx) if sx else at(0, y, 0)
            line = [(-wide, low), (wide, low), (wide, high), (-wide, high)] if sx == 0 else [(0, low), (sx * 6.6, low), (sx * 6.6, high - 0.8), (0, high)]
            b.plate(frame @ FACING, line, 0.0, 1.3, metal, 0.3)
            for x in ((-0.68 * wide, 0.0, 0.68 * wide) if sx == 0 else (sx * 1.7, sx * 4.9)):
                b.lathe(frame @ forward(x, 0, low + 1.3), [(1.05, 0), (0.95, 0.6, None, True), (0, 1.1)], "steel", b.segs(6, 12))

    course(1.8, 9.0, -4.0, "green", 3.4)
    course(7.2, 14.8, -5.2, "green", 4.5)
    course(13.0, 20.6, -6.4, "green")
    for x, y, z in ((-2.6, -6.4, 17.8), (2.4, -5.2, 11.6), (-1.6, -4.0, 5.6)):
        b.lathe(forward(x, y, z), [(1.7, 0), (1.4, 0.35, None, True), (0.9, 0.1, "dark"), (0, 0.05)], "steel", b.segs(7, 12))
    b.number(forward(2.8, -6.4, 18.0), 4.2, 6)
    b.node("Move", (-2.6, -6.6, 17.8))
    b.lathe(forward(-2.6, -6.4, 17.8), [(0.9, 0), (1.2, 0.7, None, True), (0.4, 1.2)], "brass", b.segs(6, 10))
    b.node("Grow1")
    for sx in (-1, 1):
        b.plate(at(0, -1.4, 0) @ FACING, [(sx * 8.6, 5.0), (sx * 11.5, 6.4), (sx * 11.5, 22.0), (sx * 8.6, 23.0)], 0.0, 1.4, "steel", 0.3)
    b.node("Grow2")
    b.plate(at(0, -5.6, 0) @ FACING, [(-6.2, 20.0), (6.2, 20.0), (4.4, 23.1), (-4.4, 23.1)], 0.0, 1.4, "steel", 0.3)


def ram_plow(b):
    """A track plough: two blades that meet in a prow and rise to the sides."""
    foot(b, "iron", 7.6, 7.0)
    for sx in (-1, 1):
        frame = at(0, -8.6, 0) @ turn("Z", sx * 24 if sx > 0 else -24)
        outline = [(0.0, 0.2), (sx * 12.2, 1.4), (sx * 12.2, 13.8), (sx * 9.6, 13.0), (0.0, 7.6)]
        b.plate(frame @ FACING, outline, 0.0, 1.6, "cream", 0.4)
        for k in range(3):
            x = sx * (2.7 + k * 3.0)
            stripe = [(x, 2.0 + k * 0.2), (x + sx * 1.5, 2.0 + k * 0.2), (x + sx * 2.9, 7.8 + k * 1.6), (x + sx * 1.4, 7.0 + k * 1.6)]
            b.mark("stripe", frame @ forward(0, 0, 0), stripe, 0.12, lambda: b.plate(frame @ at(0, -0.12, 0) @ FACING, stripe, 0.0, 0.3, "dark", 0.05))
        b.box(at(sx * 5.0, 0.4, 5.0), (1.6, 9.0, 2.0), "iron", 0.3)
    b.lathe(at(0, -8.0, 0), [(1.4, 0.0), (1.4, 8.6, None, True), (0.8, 9.4)], "steel", b.segs(6, 12))
    b.node("Move", (0, 3.0, 5.0))
    b.box(at(0, 3.0, 5.2), (7.0, 4.4, 5.0), "gunmetal", 0.4)
    b.node("Grow1")
    for sx in (-1, 1):
        b.plate(at(0, -3.4, 0) @ FACING, [(sx * 8.2, 12.6), (sx * 11.4, 13.0), (sx * 11.4, 20.6)], -0.8, 0.8, "steel", 0.2)
    b.node("Grow2")
    b.plate(at(0, -7.0, 0) @ FACING, [(-2.6, 8.0), (2.6, 8.0), (0.0, 19.0)], -0.9, 0.9, "steel", 0.3)


def spare_cell(b):
    """A wet cell in a black case with two tall poles."""
    foot(b, "iron", 8.6, 7.0)
    b.box(at(0, 0, 7.6), (17.6, 10.6, 12.0), "rubber", 0.6)
    for y in (-5.4, 5.4):
        b.box(at(0, y, 7.0), (13.4, 0.6, 7.6), "cream", 0.15)
        for k in range(3):
            bar_at = at(-4.2 + k * 4.2, y * 1.05, 7.0)
            face = forward(-4.2 + k * 4.2, 0, 7.0) if y < 0 else turn("Z", 180) @ forward(4.2 - k * 4.2, 0, 7.0)
            b.mark("stripe", face @ at(0, 0, 5.7), [(-0.6, -2.7), (0.6, -2.7), (0.6, 2.7), (-0.6, 2.7)], 0.27, lambda: b.box(bar_at, (1.2, 0.6, 5.4), "gunmetal", 0.1))
    b.box(at(0, 0, 13.9), (18.6, 11.4, 1.4), "gunmetal", 0.3)
    b.tube([(-6.0, -1.6, 17.0), (-7.6, -5.0, 17.4), (-10.2, -6.2, 13.0), (-10.0, -6.4, 5.0), (-8.0, -6.2, 2.0)], 0.7, "rubber", b.segs(5, 10))
    for sx in (-1, 1):
        b.lathe(at(sx * 6.0, 0, 14.4), [(2.3, 0), (2.3, 1.2, None, True), (1.5, 1.4), (1.5, 5.0, None, True), (1.2, 5.4)], "brass", b.segs(8, 16))
    b.node("Move", (0, 0, 14.6))
    b.lathe(at(0, 0, 14.4), [(1.6, 0), (1.6, 1.0, None, True), (1.0, 1.3)], "cream", b.segs(6, 12))
    b.node("Grow1")
    b.tube([(-6.0, 0, 18.2), (-6.0, 0, 21.6), (6.0, 0, 21.6), (6.0, 0, 18.2)], 1.1, "copper", b.segs(5, 10))
    b.node("Grow2")
    for sx in (-1, 1):
        b.box(at(sx * 10.2, 0, 6.6), (2.6, 8.4, 9.6), "cream", 0.4)


PARTS = {f.__name__: f for f in (
    hot_rivets, loose_trigger, long_barrel, load_dividend, slag_rounds, double_feed, focus_lens, horizon_optic, sunforged_core, gatling_heart, rime_rounds,
    galvanic_rounds, cross_split, spiral_wave, chain_arc, grip_tread, vent_baffle, spring_shims, runner_overclock, pylon_capacitor, live_line, winch_pawl,
    magnet_spool, drop_weight, arc_coil, rivet_plating, ram_plow, spare_cell)}
