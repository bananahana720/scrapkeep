"""The Admiral's body: seated upright and belly first, in a patched greatcoat too big for him, a mooring
rope for a sash, brass from several uniforms, shovel paws, and the clipboard he counts other people's
things on."""
import math

from mathutils import Matrix, Vector as V

import common
from brindle_brush import *  # noqa: F403

COAT = "2f4a78"
COAT_DEEP = "1b2946"
LINING = "83302a"
TROUSER = "3b352f"
BOOT = "201c1b"
LEATHER = "7a5434"
ROPE = "c2a46c"
ROPE_DEEP = "8d7044"
BRASS = ("e6b23a", "c98a36", "d8d2be", "f0c95a", "a9762a", "b9c0c2", "e6b23a", "c46a3c")
PAPER = "f4ead0"
INK = "2a241f"
BOARD = "8a5a34"
CLAW = "e4d8bc"

# Where the arms turn, how long they hang to the paw, and how they rest (x, z in Godot's frame).
SHOULDER = V((0.82, 0.83, 0.0))
PAW_DROP = 1.22
# His right sleeve, the one he points with, is longer still.
POINT_REACH = 0.25
REST = (1.26, 0.15)


def rest_basis(side):
    return Matrix.Rotation(REST[0], 3, "X") @ Matrix.Rotation(REST[1] * side, 3, "Z")


def grip(side=-1):
    return V((SHOULDER.x * side, SHOULDER.y, SHOULDER.z)) + rest_basis(side) @ V((0.0, -PAW_DROP, 0.0))


# ---------------------------------------------------------------- the coat
# (height, half width, depth in front, depth behind)
COAT_RINGS = [(-0.14, 1.20, 0.60, 0.80), (0.00, 1.10, 0.66, 0.72), (0.22, 0.98, 0.82, 0.62),
              (0.45, 0.96, 0.94, 0.56), (0.68, 0.95, 0.82, 0.54), (0.90, 0.99, 0.64, 0.52),
              (1.00, 0.90, 0.52, 0.48), (1.10, 0.56, 0.36, 0.38)]
# Half angle of the open front, where the waistcoat shows, by height.
OPENING = [(-0.14, 22.0), (0.22, 27.0), (0.45, 30.0), (0.68, 25.0), (0.90, 17.0), (1.10, 13.0)]


def along(table, y):
    """Straight interpolation in a table of rows keyed by their first number."""
    if y <= table[0][0]:
        return table[0][1:]
    for a, b in zip(table, table[1:]):
        if y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return tuple(p + (q - p) * t for p, q in zip(a[1:], b[1:]))
    return table[-1][1:]


def on_coat(y, deg, lift=0.0):
    """A point on the coat: 0 degrees is straight ahead, positive is towards his right."""
    w, front, back = along(COAT_RINGS, y)
    a = math.radians(deg)
    s, c = math.sin(a), math.cos(a)
    depth = front if c >= 0 else back
    return V(((w + lift) * math.copysign(abs(s) ** 0.85, s), y, -(depth + lift) * math.copysign(abs(c) ** 0.85, c)))


def out_of_coat(y, deg):
    return (on_coat(y, deg, 0.1) - on_coat(y, deg)).normalized()


def worn(c, q):
    """Dirt climbs from the hem and the cloth has faded on the shoulders."""
    low = max(0.0, min(1.0, (0.40 - q[1]) / 0.50))
    high = max(0.0, min(1.0, (q[1] - 0.75) / 0.40))
    return blend(blend(c, COAT_DEEP, low * 0.75), "5573a6", high * 0.55)


def sheet(p, rows, cols, at, colour, thick=0.03, shade=None, amount=0.08):
    """A piece of cloth with two faces and an edge: at(u, v, lift) places it."""
    rings = []
    for i in range(rows + 1):
        v = i / rows
        outer = [at(k / cols, v, thick) for k in range(cols + 1)]
        inner = [at(k / cols, v, 0.0) for k in range(cols + 1)]
        rings.append(outer + list(reversed(inner)))
    skin(p, rings, colour, shade=shade, amount=amount, ladder=True)


def panel(p, y0, y1, a0, a1, colour, lift=0.0, thick=0.035, shade=None, rows=4, cols=3):
    """A piece of cloth laid on the coat: a lapel or a patch. a0 and a1 are fn(v) or numbers."""
    f0 = a0 if callable(a0) else (lambda _v: a0)
    f1 = a1 if callable(a1) else (lambda _v: a1)

    def at(u, v, extra):
        deg = f0(v) + (f1(v) - f0(v)) * u
        return on_coat(y0 + (y1 - y0) * v, deg, lift - 0.012 + extra)

    sheet(p, rows, cols, at, colour, thick=thick, shade=shade)


def stitches(p, y0, y1, a0, a1, thread, count=4, lift=0.04):
    for n in range(count):
        deg = a0 + (a1 - a0) * (n + 0.5) / count
        for y, dy in ((y0, 0.035), (y1, -0.035)):
            tube(p, [on_coat(y - dy, deg, lift), on_coat(y + dy, deg + 1.0, lift)], [0.012, 0.012], 3, thread,
                 amount=0.0)


def stud(p, at, out, radius, colour, sides=8):
    """A domed button facing `out`."""
    at, out = V(at), V(out).normalized()
    side = out.cross(V((0, 1, 0))).normalized()
    up = side.cross(out).normalized()
    ring = lambda r, h: [at + out * h + side * (r * math.cos(k * math.tau / sides)) + up * (r * math.sin(k * math.tau / sides))
                         for k in range(sides)]
    pale = lambda c, q: blend(c, "fff3c8", max(0.0, min(1.0, ((V(q) - at).dot(up) - (V(q) - at).dot(side)) / radius - 0.35)))
    skin(p, [ring(radius * 0.9, -0.015), ring(radius, 0.018), ring(radius * 0.4, 0.06)],
         colour, shade=pale, amount=0.0)


def angles_round(gap):
    side = [0.0, gap * 0.5, gap] + [gap + (180.0 - gap) * i / 9 for i in range(1, 10)]
    return side + [-a for a in reversed(side[1:-1])]


def coat():
    p = part("Greatcoat")
    heights = [row[0] for row in smooth_path(COAT_RINGS, 2)]
    rings = []
    for y in heights:
        gap = along(OPENING, y)[0]
        ring = []
        for deg in angles_round(gap):
            q = on_coat(y, deg)
            if y < 0.22 and abs(deg) < 62:
                # Cut away in front, over his legs.
                q = on_coat(max(y, 0.18 + 0.3 * (y + 0.14)), deg)
            elif y < -0.1:
                # A frayed hem.
                q.y += 0.05 if int(abs(deg) / 17) % 2 else 0.0
            ring.append(q)
        rings.append(ring)
    n = len(rings[0])
    skin(p, rings, lambda _i, k: LINING if k in (0, 1, n - 2, n - 1) else COAT, shade=worn, amount=0.1)
    # The one bright edge: braid down both fronts and round the hem.
    for side in (-1, 1):
        edge = [on_coat(y, side * along(OPENING, y)[0], 0.025) for y in heights if y >= 0.2]
        tube(p, edge, [0.05] * len(edge), 4, GOLD, amount=0.0)
    hem = [on_coat(-0.1, deg, 0.015) for deg in range(62, 299, 13)]
    tube(p, hem, [0.058] * len(hem), 4, GOLD, amount=0.0)
    # Lapels, wide and notched.
    for side in (-1, 1):
        inner = lambda v, side=side: side * (along(OPENING, 0.55 + 0.51 * v)[0] + 1.0)
        outer = lambda v, side=side: side * (along(OPENING, 0.55 + 0.51 * v)[0] + 4.0 + 38.0 * v * (0.55 if v == 0.75 else 1.0))
        panel(p, 0.55, 1.06, inner, outer, COAT_DEEP, lift=0.035)
        lip = [on_coat(0.55 + 0.1275 * i, outer(i / 4.0), 0.07) for i in range(5)]
        tube(p, lip, [0.03] * 5, 4, GOLD, amount=0.0)
    # Brass in every size, no two from one uniform.
    for side, ys, radii, first in ((-1, (0.90, 0.72, 0.55, 0.34), (0.055, 0.095, 0.070, 0.115), 0),
                                   (1, (0.84, 0.65, 0.45), (0.105, 0.060, 0.090), 4)):
        for i, (y, radius) in enumerate(zip(ys, radii)):
            deg = side * (along(OPENING, y)[0] + 11.0)
            stud(p, on_coat(y, deg, 0.045), out_of_coat(y, deg), radius, BRASS[first + i])
    # A medal that was a bottle cap.
    at, face_out = on_coat(0.84, -50.0, 0.075), out_of_coat(0.84, -50.0)
    for x, colour in ((-0.045, "2f6b5a"), (0.045, "c2452f")):
        tube(p, [at + V((x * 1.6, 0.21, 0.035)), at + V((x * 0.5, 0.08, 0.0))], [0.045, 0.045], 4, colour,
             squash=0.3, up=(face_out.x, face_out.y, face_out.z), amount=0.0)
    side = face_out.cross(V((0, 1, 0))).normalized()
    up = side.cross(face_out).normalized()
    crimp = lambda r, h, teeth: [at + face_out * h + (side * math.cos(k * math.tau / 16) + up * math.sin(k * math.tau / 16))
                                 * (r * (1.0 if k % 2 or not teeth else 0.82)) for k in range(16)]
    skin(p, [crimp(0.115, -0.015, True), crimp(0.12, 0.015, True), crimp(0.095, 0.035, False),
             crimp(0.07, 0.04, False), crimp(0.03, 0.045, False)],
         lambda i, _k: "d6d3cc" if i < 2 else "b8352c", amount=0.0, smooth=False)
    # Patched like the hat.
    for y0, y1, a0, a1, colour, thread in ((0.42, 0.70, 52.0, 76.0, "4b6b72", "e8d9ae"),
                                          (0.06, 0.30, -96.0, -72.0, "7a4a36", "d9c48a"),
                                          (0.50, 0.80, 148.0, 174.0, "7a4a36", "d9c48a")):
        panel(p, y0, y1, a0, a1, colour, lift=0.03, rows=2, cols=2)
        stitches(p, y0, y1, a0, a1, thread, lift=0.055)
    collar(p)
    epaulettes(p)
    legs(p)
    rope(p)


def collar(p):
    """Standing, far too big for him, it hides the back of his head."""
    def at(u, v, lift):
        a = math.radians(74 + 212 * u)
        rx = 0.62 + 0.30 * v + lift
        rz = 0.46 + 0.36 * v + lift
        ends = min(1.0, math.sin(math.pi * u) * 2.6)
        return V((rx * math.sin(a), 0.97 + (0.20 + 0.40 * ends) * v, -rz * math.cos(a)))

    sheet(p, 3, 14, at, lambda _i, _k: COAT_DEEP, thick=0.06, amount=0.08)
    rim = [at(i / 16.0, 1.0, 0.03) for i in range(17)]
    tube(p, rim, [0.048] * len(rim), 4, GOLD, amount=0.0)
    # His throat, so that nothing is hollow when the head turns.
    tube(p, [(0, 0.95, 0.04), (0, 1.22, 0.05), (0, 1.40, 0.06)], [0.46, 0.42, 0.30], 10, FUR_CHIN)


def epaulettes(p):
    """A grand gold one on the right; on the left, what was once a deck brush."""
    for side, colour, rx, rz, drop, count, thick in ((1, GOLD, 0.36, 0.32, 0.24, 11, 0.026),
                                                     (-1, "c46a3c", 0.30, 0.27, 0.17, 7, 0.042)):
        centre = V((0.92 * side, 1.04, 0.0))
        lean = Matrix.Rotation(math.radians(-14 * side), 3, "Z")
        blob(p, centre, (rx, 0.085, rz), colour, seg=14, stacks=5, rot=lean)
        stud(p, centre + lean @ V((0.0, 0.085, 0.0)), lean @ V((0, 1, 0.001)), 0.07, "d8d2be")
        for k in range(count):
            a = math.radians(-100 + 200 * k / (count - 1))
            top = centre + lean @ V((side * rx * math.cos(a), 0.0, rz * math.sin(a)))
            tube(p, [top, top + V((0.05 * side, -drop, 0.0))], [thick * 0.8, thick], 4,
                 GOLD if side > 0 else ROPE, amount=0.05)


def legs(p):
    for side in (-1, 1):
        tube(p, [(0.40 * side, 0.10, -0.10), (0.50 * side, 0.16, -0.66), (0.56 * side, 0.05, -0.92)],
             [0.30, 0.27, 0.20], 8, TROUSER)
        tube(p, [(0.53 * side, 0.12, -0.78), (0.565 * side, 0.03, -0.96)], [0.27, 0.25], 8, LEATHER)
        blob(p, (0.59 * side, 0.08, -1.10), (0.25, 0.22, 0.31), BOOT, seg=10, stacks=6)
        tube(p, [(0.59 * side, -0.10, -0.86), (0.60 * side, -0.10, -1.12), (0.61 * side, -0.08, -1.40)],
             [0.20, 0.27, 0.13], 8, "6b4a30", squash=0.22)


def rope(p):
    """The mooring line he wears from one shoulder, laid as two strands."""
    keys = [(1.02, 70), (0.92, 50), (0.78, 28), (0.60, 4), (0.44, -24), (0.30, -50), (0.24, -74),
            (0.30, -120), (0.55, -165), (0.85, -215), (1.00, -255), (1.02, -290)]
    path = [on_coat(y, deg, 0.14 if abs(deg) < 80 else 0.07) for y, deg in smooth_path(keys, 3)]
    run = 0.0
    strands = [[], []]
    for i, at in enumerate(path):
        step = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        out = V((at.x, 0.0, at.z)).normalized()
        across = step.cross(out).normalized()
        out = across.cross(step).normalized()
        if i:
            run += (at - path[i - 1]).length
        for n, strand in enumerate(strands):
            a = run * 11.0 + math.pi * n
            strand.append(at + (out * math.cos(a) + across * math.sin(a)) * 0.042)
    for strand, colour in zip(strands, (ROPE, ROPE_DEEP)):
        tube(p, strand, [0.058] * len(strand), 4, colour, amount=0.08)


def sash_end():
    """The free end of the rope, knotted at his hip and frayed."""
    p = part("Sash")
    knot = SASH_KNOT
    blob(p, knot, (0.14, 0.12, 0.13), ROPE, seg=10, stacks=7)
    for tail in (((-0.14, -0.18, -0.20), (-0.20, -0.30, -0.45)), ((-0.24, -0.14, 0.00), (-0.42, -0.30, -0.10))):
        mid, end = (knot + V(q) for q in tail)
        end.y = max(end.y, -0.10)
        tube(p, [knot, mid, end], [0.075, 0.062, 0.058], 6, ROPE)
        tube(p, [end, end + (end - mid).normalized() * 0.07], [0.075, 0.075], 8, "a9443a", amount=0.0)
        for k in range(4):
            spread = V((0.05 * math.cos(k * math.pi / 2), 0.02 * math.sin(k * math.pi / 2), 0.05 * math.sin(k * math.pi / 2)))
            tube(p, [end + (end - mid).normalized() * 0.05, end + (end - mid).normalized() * 0.24 + spread * 1.6],
                 [0.03, 0.004], 3, ROPE_DEEP, amount=0.0)


SASH_KNOT = on_coat(0.24, -72, 0.14)
TAIL_PIVOT = V((0.0, 0.34, 0.54))


def tails():
    """Two long coat tails lying out behind him on the deck."""
    p = part("Tails")
    for side in (-1, 1):
        def at(u, v, lift, side=side):
            inner, outer = 0.04 + 0.20 * v, 0.66 + 0.46 * v
            y = max(-0.11 + 0.02 * v, 0.36 - 0.80 * v + 0.30 * v * v)
            notch = 0.16 * v ** 6 * (1.0 - abs(u - 0.5) * 2.0)
            return V(((inner + (outer - inner) * u) * side, y + lift + 0.05 * math.sin(u * math.tau) * v,
                      0.52 + 0.95 * v - notch))

        sheet(p, 5, 4, at, lambda _i, k: COAT, thick=0.05, shade=worn)
        edge = [at(1.0, i / 5.0, 0.04) for i in range(6)] + [at(1.0 - i / 4.0, 1.0, 0.04) for i in range(1, 5)]
        tube(p, edge, [0.045] * len(edge), 5, GOLD, amount=0.0)
        stud(p, at(0.5, 0.06, 0.06), (0, 0.8, 0.6), 0.085 if side > 0 else 0.065, BRASS[1 if side > 0 else 2])
    patch_at = lambda u, v, lift: V((0.45 + 0.32 * u, 0.36 - 0.80 * (0.45 + 0.3 * v) + 0.30 * (0.45 + 0.3 * v) ** 2 + 0.06 + lift,
                                     0.52 + 0.95 * (0.45 + 0.3 * v)))
    sheet(p, 2, 2, patch_at, lambda _i, _k: "4b6b72", thick=0.02)


# ---------------------------------------------------------------- arms
def sleeve(name, side):
    """Built hanging straight down from the shoulder; the joint turns it."""
    p = part(name)
    root = V((SHOULDER.x * side, SHOULDER.y, SHOULDER.z))
    reach = POINT_REACH if side > 0 else 0.0
    # Everything from the cuff down hangs that much lower.
    q = lambda x, y, z: root + V((x * side, y - reach if y < -0.5 else y, z))
    faded = lambda c, v: blend(c, "5573a6", max(0.0, min(1.0, 1.0 - (V(v) - root).length / 0.5)) * 0.5)
    tube(p, [q(-0.06, 0.16, 0), q(0.02, 0.02, 0), q(0.08, -0.34, 0), q(0.08, -0.70, 0)],
         [0.14, 0.34, 0.29, 0.31], 10, COAT, shade=faded, amount=0.09)
    # The cuff: turned back, huge, with its own buttons.
    tube(p, [q(0.08, -0.66, 0), q(0.08, -0.72, 0), q(0.08, -0.98, 0), q(0.08, -1.02, 0)],
         [0.30, 0.39, 0.45, 0.36], 12, COAT_DEEP, amount=0.08)
    for y, r in ((-0.72, 0.40), (-0.98, 0.455)):
        ring = [q(0.08 + r * math.cos(k * math.tau / 12), y, r * math.sin(k * math.tau / 12)) for k in range(13)]
        tube(p, ring, [0.035] * len(ring), 4, GOLD, amount=0.0)
    for k, radius in enumerate((0.07, 0.055, 0.085)):
        deg = math.radians(-70 + 34 * k)
        out = V((math.cos(deg) * side, 0.0, math.sin(deg)))
        stud(p, q(0.08, -0.85, 0) + out * 0.425, out, radius, BRASS[(k + (0 if side < 0 else 5)) % len(BRASS)])
    return p, q


def paw(p, q, pointing):
    """A badger's digging paw: broad, black and armed with pale claws."""
    blob(p, q(0.08, -1.17, 0.0), (0.30, 0.23, 0.18), FUR_CHIN, seg=10, stacks=6)
    for k, x in enumerate((-0.17, -0.055, 0.065, 0.18)):
        root = q(0.08 + x, -1.28, -0.02)
        if pointing and k == 0:
            tip = q(0.08 + x * 1.1, -1.66, -0.06)
            tube(p, [root, root.lerp(tip, 0.55), tip], [0.10, 0.088, 0.066], 8, FUR_BLACK)
        elif pointing:
            tip = q(0.08 + x, -1.36, 0.14)
            tube(p, [root, q(0.08 + x, -1.45, 0.02), tip], [0.085, 0.080, 0.058], 7, FUR_BLACK)
        else:
            tip = q(0.08 + x * 1.25, -1.46, -0.05)
            tube(p, [root, root.lerp(tip, 0.55), tip], [0.085, 0.078, 0.060], 7, FUR_BLACK)
        bend = (tip - root).normalized()
        tube(p, [tip, tip + bend * 0.13 + V((0, 0, -0.015)), tip + bend * 0.25 + V((0, 0, -0.09))],
             [0.052, 0.034, 0.003], 4, CLAW, amount=0.0)
    tube(p, [q(-0.14, -1.12, -0.04), q(-0.24, -1.26, -0.10), q(-0.22, -1.38, -0.14)], [0.10, 0.08, 0.05], 7, FUR_BLACK)


def arms():
    for name, side in (("Port", -1), ("Starboard", 1)):
        p, q = sleeve(name, side)
        paw(p, q, pointing=side > 0)


# ---------------------------------------------------------------- the clipboard
def board_frame():
    centre = grip() + V((-0.12, 0.40, -0.10))
    basis = Matrix.Rotation(0.30, 3, "Y") @ Matrix.Rotation(0.16, 3, "X")
    # across, up, and out of the written face
    return centre, basis @ V((1, 0, 0)), basis @ V((0, 1, 0)), basis @ V((0, 0, -1))


def card(p, at, across, up, out, wide, tall, thick, colour, corner=0.05, amount=0.05):
    """A flat card with its corners knocked off."""
    outline = [(-wide, -tall + corner), (-wide + corner, -tall), (wide - corner, -tall), (wide, -tall + corner),
               (wide, tall - corner), (wide - corner, tall), (-wide + corner, tall), (-wide, tall - corner)]
    ring = lambda k, h: [at + across * (x * k) + up * (y * k) + out * h for x, y in outline]
    skin(p, [ring(0.97, -thick), ring(1.0, -thick * 0.6), ring(1.0, thick * 0.6), ring(0.97, thick)], colour,
         smooth=False, amount=amount)


# The invoice that runs off the board and across the deck, in steps from the foot of the paper.
STRIP = [(0.0, 0.0, 0.0), (-0.02, -0.26, -0.04), (-0.08, -0.52, -0.12), (-0.18, -0.66, -0.34),
         (-0.30, -0.68, -0.58), (-0.38, -0.60, -0.70), (-0.34, -0.51, -0.62), (-0.30, -0.56, -0.54)]


def strip_path():
    centre, _across, up, out = board_frame()
    foot = centre - up * 0.36 + out * 0.07
    path = []
    for x, y, z in smooth_path(STRIP, 2):
        q = foot + V((x, y, z))
        q.y = max(q.y, -0.12)
        path.append(q)
    return path


def clipboard():
    p = part("Clipboard")
    centre, across, up, out = board_frame()
    card(p, centre, across, up, out, 0.38, 0.50, 0.035, BOARD)
    card(p, centre - up * 0.03 + out * 0.047, across, up, out, 0.32, 0.42, 0.012, PAPER, corner=0.015, amount=0.02)
    # Columns that must balance.
    for k in range(6):
        y = 0.24 - 0.11 * k
        mark(p, centre + up * y - across * 0.07 + out * 0.063, across, up, out, 0.19 - 0.03 * (k % 3), 0.016, INK)
        mark(p, centre + up * y + across * 0.21 + out * 0.063, across, up, out, 0.055, 0.022, "b8352c" if k % 3 == 1 else INK)
    card(p, centre + up * 0.49 + out * 0.07, across, up, out, 0.17, 0.085, 0.04, GOLD)
    stud(p, centre + up * 0.53 + out * 0.11, out, 0.055, "d8d2be")
    path = strip_path()
    rings = []
    for i, q in enumerate(path):
        # The paper's thickness stands square to its own run, however it curls.
        lift = across.cross(path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized() * 0.008
        rings.append([q - across * 0.19 + lift, q + across * 0.19 + lift, q + across * 0.19 - lift, q - across * 0.19 - lift])
    skin(p, rings, PAPER, smooth=False, amount=0.03)
    for i in range(1, len(path) - 2, 2):
        tick(p, path, i, across, 0.13, INK)


def mark(p, at, across, up, out, wide, tall, colour):
    """A line of ink: flat enough that a slab of twelve triangles is all it needs."""
    ring = lambda h: [at + across * x + up * y + out * h for x, y in ((-wide, -tall), (wide, -tall), (wide, tall), (-wide, tall))]
    skin(p, [ring(-0.004), ring(0.004)], colour, smooth=False, amount=0.0)


def tick(p, path, i, across, wide, colour, shift=0.0):
    """A line of writing across the invoice, on the face that shows."""
    a, b = path[i], path[i + 1]
    run = (b - a).normalized()
    face_out = across.cross(run).normalized()
    if face_out.dot(V((0, 0.5, -1))) < 0:
        face_out = -face_out
    at = a.lerp(b, 0.5 + shift) + face_out * 0.016
    mark(p, at - across * 0.03, across, run, face_out, wide, 0.016, colour)


# ---------------------------------------------------------------- what is only seen up close
def buttons_detail():
    p = part("Greatcoat")
    for side, ys, radii in ((-1, (0.90, 0.72, 0.55, 0.34), (0.055, 0.095, 0.070, 0.115)),
                            (1, (0.84, 0.65, 0.45), (0.105, 0.060, 0.090))):
        for i, (y, radius) in enumerate(zip(ys, radii)):
            deg = side * (along(OPENING, y)[0] + 11.0)
            out = out_of_coat(y, deg)
            at = on_coat(y, deg, 0.045) + out * 0.062
            flat = out.cross(V((0, 1, 0))).normalized()
            up = flat.cross(out).normalized()
            if i % 2:
                for x, h in ((-1, -1), (-1, 1), (1, -1), (1, 1)):
                    blob(p, at + (flat * x + up * h) * radius * 0.2, (radius * 0.13,) * 3, COAT_DEEP, seg=6, stacks=4)
            else:
                line = lambda a, b: tube(p, [at + flat * a[0] * radius + up * a[1] * radius,
                                             at + flat * b[0] * radius + up * b[1] * radius],
                                         [radius * 0.09] * 2, 4, GOLD_DARK, amount=0.0)
                line((0, 0.45), (0, -0.45))
                line((-0.3, 0.2), (0.3, 0.2))
                line((-0.45, -0.1), (0, -0.45))
                line((0.45, -0.1), (0, -0.45))
    # Seams up the back and over the shoulders.
    for deg in (180.0, 118.0, -118.0):
        for k in range(12):
            y = 0.06 + 0.085 * k
            tube(p, [on_coat(y, deg - 2.0, 0.012), on_coat(y + 0.03, deg + 2.0, 0.012)], [0.01, 0.01], 3,
                 "c9b98f", amount=0.0)


def clipboard_detail():
    p = part("Clipboard")
    centre, across, up, out = board_frame()
    for k in range(5):
        mark(p, centre + up * (0.185 - 0.11 * k) - across * 0.09 + out * 0.063, across, up, out,
             0.11 + 0.02 * (k % 2), 0.009, "6b6255")
    path = strip_path()
    for i in range(1, len(path) - 2):
        tick(p, path, i, across, 0.07, "6b6255", shift=0.4)
    for x in (-0.33, 0.33):
        for y in (-0.45, 0.45):
            stud(p, centre + across * x + up * y + out * 0.035, out, 0.028, GOLD_DARK, sides=8)


def build():
    coat()
    sash_end()
    tails()
    arms()
    clipboard()


def build_detail():
    buttons_detail()
    clipboard_detail()
