"""The trappers' magnet frame: a crane magnet on a braced gantry (6 m wide, 5 m tall, 3 m deep)
with a fringe of scrap stuck to it. The first camp a player can smash.

Local frame: floor at y 0, open side to -z. Both files carry the same five nodes, LegL, LegR,
Beam, Magnet and Scrap, so the game can swap one for the other or ease each between the two poses.

  ph_magnet_frame.glb         standing
  ph_magnet_frame_folded.glb  legs folded at the knee, beam down, magnet on the floor, scrap spilt
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph_kit as kit
from ph_kit import Build, V, noise, mix, shade, toward, TAU

MAT = "sluice_iron"
FRAME = "a86a3a"
FRAME_DARK = "6e4a34"
MAGNET = "4a4650"
BLACK = "262220"
SAFETY = "e0a526"


# Trims round sides and nut washers: at full detail the flat-shaded frame passes the vertex cap.
kit.LOD = 0.8


def gusset(b, at, w, h, color=BLACK):
    b.box(MAT, (w, h, 0.09), at, color)
    for dx in (-w * 0.3, w * 0.3):
        for dy in (-h * 0.3, h * 0.3):
            for s in (-1, 1):
                b.rivet(MAT, V(at) + V(dx, dy, s * 0.045), (0, 0, s), 0.055, "c9b6a4", sides=5)


def foot_plate(b, x, z):
    b.box(MAT, (0.85, 0.14, 0.85), (x, 0.07, z), BLACK)
    for dx in (-0.3, 0.3):
        for dz in (-0.3, 0.3):
            b.nut(MAT, (x + dx, 0.14, z + dz), (0, 1, 0), 0.07, "b9a695")


def leg(side, folded):
    """One A-frame of two legs, each hinged at a knee it was never meant to have."""
    b = Build("LegL" if side < 0 else "LegR")
    for zs in (-1, 1):
        foot = V(side * 2.57, 0.14, zs * 1.08)
        head = V(side * 2.4, 4.52, zs * 0.28)
        knee = foot.lerp(head, 0.46)
        if folded:
            # The knee kicks out, the top half comes down past it.
            knee = foot + V(side * (1.55 + 0.25 * zs), 1.05 - 0.2 * zs, zs * 0.25)
            head = knee + V(-side * (0.5 + 0.9 * (zs > 0)), 0.0, 0.0)
            head = V(head.x + side * 0.4, 0.24, knee.z + zs * 1.6 * (1.0 if side < 0 else 0.7) - zs * 0.3)
        foot_plate(b, foot.x, foot.z)
        b.beam(MAT, foot, knee, 0.34, color=FRAME)
        b.beam(MAT, knee, head, 0.34, color=FRAME)
        b.box(MAT, (0.5, 0.42, 0.5), knee, BLACK)
        b.rivet(MAT, knee + V(0, 0, -0.26), (0, 0, -1), 0.14, "c9b6a4", sides=6)
        # Toe in hazard paint, the first thing a ball meets.
        low = foot.lerp(knee, 0.04)
        for k in range(3):
            a, c = foot.lerp(knee, 0.05 + 0.1 * k), foot.lerp(knee, 0.1 + 0.1 * k)
            b.beam(MAT, a, c, 0.37, color=SAFETY if k % 2 == 0 else BLACK)
    if not folded:
        lo_a, lo_b = V(side * 2.51, 1.55, -0.84), V(side * 2.51, 1.55, 0.84)
        b.beam(MAT, lo_a, lo_b, 0.2, color=FRAME_DARK)
        b.beam(MAT, lo_a, V(side * 2.43, 3.55, 0.46), 0.13, color=FRAME_DARK)
        b.beam(MAT, lo_b, V(side * 2.43, 3.55, -0.46), 0.13, color=FRAME_DARK)
        # The knee braces back to the top beam.
        b.beam(MAT, V(side * 2.42, 3.3, 0.0), V(side * 1.35, 4.5, 0.0), 0.22, color=FRAME)
        gusset(b, (side * 2.4, 4.28, -0.42), 0.75, 0.66)
    else:
        b.beam(MAT, (side * 3.2, 0.16, -1.2), (side * 3.9, 0.5, 0.9), 0.2, color=FRAME_DARK)
        b.beam(MAT, (side * 2.7, 0.14, 0.4), (side * 3.6, 0.14, 1.7), 0.13, color=FRAME_DARK)
    return b


def beam_part(folded):
    b = Build("Beam")
    if not folded:
        a0, a1 = V(-3.0, 4.72, 0.0), V(3.0, 4.72, 0.0)
        ax = V(1, 0, 0)
        up = V(0, 1, 0)
    else:
        a0, a1 = V(-2.7, 0.3, 0.35), V(2.9, 1.15, 0.9)
        ax = (a1 - a0).normalized()
        up = V(0, 0, -1).cross(ax).normalized()
        up = up if up.y > 0 else -up
    length = (a1 - a0).length
    # An I-section: two flanges and a web, ends painted to be seen.
    for dy, h in ((0.2, 0.09), (-0.2, 0.09)):
        b.beam(MAT, a0 + up * dy, a1 + up * dy, 0.5 if folded else 0.5, h, color=FRAME)
    b.beam(MAT, a0, a1, 0.12, 0.32, color=FRAME_DARK)
    for end, d in ((a0, 1.0), (a1, -1.0)):
        for k in range(4):
            p = end + ax * d * (0.04 + 0.2 * k)
            q = end + ax * d * (0.24 + 0.2 * k)
            b.beam(MAT, p, q, 0.54, 0.52, color=SAFETY if k % 2 == 0 else BLACK)
    for k in range(9):
        p = a0 + ax * (length * (0.16 + 0.085 * k))
        for dz in (-0.2, 0.2):
            b.rivet(MAT, p + up * 0.245 + V(0, 0, dz), up, 0.05, "c9b6a4", sides=4)
    # The trolley the magnet hangs from, and its sheave.
    mid = a0 + ax * (length * 0.5)
    b.box(MAT, (0.95, 0.34, 0.66), mid + up * -0.42, BLACK)
    for x in (-0.32, 0.32):
        for z in (-0.28, 0.28):
            b.cyl(MAT, mid + V(x, -0.22, z - 0.07), mid + V(x, -0.22, z + 0.07), 0.14, 8, "8a7d74", smooth=False)
    # A trapper's lamp slung off the beam.
    if not folded:
        b.tube(MAT, [V(1.75, 4.5, -0.2), V(1.75, 4.2, -0.6), V(1.6, 3.95, -0.62)], 0.05, 5, BLACK)
        b.lathe(MAT, (1.6, 3.58, -0.62), [(0.05, 0.0), (0.2, 0.08), (0.2, 0.28), (0.26, 0.3), (0.05, 0.4)], 8, SAFETY,
                smooth=False)
    return b


def magnet_part(centre, tilt):
    b = Build("Magnet")
    c = V(centre)
    turn = kit.basis(tilt)

    def at(p):
        return c + turn @ V(p)

    profile = [(0.05, -0.36), (1.14, -0.36), (1.21, -0.22), (1.36, -0.22), (1.36, 0.16), (1.2, 0.26), (0.82, 0.3),
               (0.66, 0.52), (0.38, 0.58), (0.05, 0.6)]
    cols = [BLACK, BLACK, MAGNET, MAGNET, MAGNET, MAGNET, MAGNET, "6a5f66", "6a5f66"]
    b.lathe(MAT, c, profile, 24, MAGNET, smooth=False, color_at=lambda i: cols[i], rot=tilt)
    # Warning chevrons round the rim.
    for k in range(12):
        a0, a1 = TAU * k / 12, TAU * (k + 0.5) / 12
        for da in (0.0,):
            quad = [at((1.375 * math.cos(a), y, 1.375 * math.sin(a))) for a, y in
                    ((a0, -0.2), (a0 + 0.12, 0.14), (a1 + 0.12, 0.14), (a1, -0.2))]
            mid = ((a0 + a1) / 2 + 0.06)
            out = turn @ V(math.cos(mid), 0, math.sin(mid))
            n = (quad[1] - quad[0]).cross(quad[2] - quad[0])
            b.face(MAT, quad if n.dot(out) > 0 else list(reversed(quad)), SAFETY)
    for k in range(8):
        a = TAU * (k + 0.3) / 8
        b.rivet(MAT, at((0.98 * math.cos(a), 0.29, 0.98 * math.sin(a))), turn @ V(0, 1, 0), 0.1, "b9a695", sides=5)
    for k in range(3):
        a = TAU * k / 3 + 0.5
        eye = at((1.0 * math.cos(a), 0.4, 1.0 * math.sin(a)))
        b.box(MAT, (0.18, 0.3, 0.18), eye, BLACK, rot=tilt)
    return b


def chain(b, a, c, color="55483f"):
    a, c = V(a), V(c)
    n = max(3, int((c - a).length / 0.24))
    d = (c - a).normalized()
    side = d.orthogonal().normalized()
    other = d.cross(side)
    for i in range(n):
        p, q = a.lerp(c, i / n), a.lerp(c, min(1.0, (i + 1.25) / n))
        w, h = (0.16, 0.06) if i % 2 else (0.06, 0.16)
        b.beam(MAT, p, q, w, h, color=color if i % 2 else shade(color, 0.75))


def gear(b, at, r, rot, color):
    m = kit.basis(rot)
    at = V(at)
    outline = []
    teeth = 8
    for k in range(teeth * 4):
        a = TAU * k / (teeth * 4)
        rr = r if k % 4 in (1, 2) else r * 0.78
        outline.append((rr * math.cos(a), rr * math.sin(a)))
    b.poly_solid(MAT, [at + m @ V(x, y, -0.09) for x, y in reversed(outline)],
                 [at + m @ V(x, y, 0.09) for x, y in reversed(outline)], color)
    b.cyl(MAT, at + m @ V(0, 0, -0.14), at + m @ V(0, 0, 0.14), r * 0.28, 6, BLACK, smooth=False)


def plate(b, at, size, rot, color, key):
    m = kit.basis(rot)
    at = V(at)
    pts = []
    for k in range(6):
        a = TAU * k / 6 + noise(key, k) * 0.7
        rr = size * (0.6 + 0.6 * noise(key, "r", k))
        pts.append((rr * math.cos(a), rr * 0.75 * math.sin(a)))
    b.poly_solid(MAT, [at + m @ V(x, y, -0.035) for x, y in reversed(pts)],
                 [at + m @ V(x, y, 0.035) for x, y in reversed(pts)], color)
    for k in (0, 2, 4):
        b.rivet(MAT, at + m @ V(pts[k][0] * 0.7, pts[k][1] * 0.7, -0.035), m @ V(0, 0, -1), 0.05, "c9b6a4", sides=4)


def pipe_bit(b, at, length, r, rot, color):
    d = kit.basis(rot) @ V(length / 2, 0, 0)
    at = V(at)
    b.tube(MAT, [at - d, at + d], r, 7, color, caps=False)
    b.tube(MAT, [at + d, at - d], r * 0.7, 7, BLACK, caps=False)
    for p in (at - d * 0.9, at + d * 0.9):
        b.tube(MAT, [p - d * 0.08, p + d * 0.08], r * 1.4, 7, shade(color, 0.7), smooth=False)


def wheel(b, at, r, rot, color):
    m = kit.basis(rot)
    at = V(at)
    ring = [at + m @ V(r * math.cos(TAU * k / 12), r * math.sin(TAU * k / 12), 0) for k in range(13)]
    b.tube(MAT, ring, r * 0.16, 5, color, caps=False)
    for k in range(4):
        b.beam(MAT, at, at + m @ V(r * math.cos(TAU * k / 4), r * math.sin(TAU * k / 4), 0), r * 0.11, color=color)


def rebar(b, at, size, rot, color, key):
    m = kit.basis(rot)
    at = V(at)
    pts = [at + m @ V(size * (i / 3.0 - 0.5), size * 0.35 * (noise(key, i) - 0.5), size * 0.25 * (noise(key, "z", i) - 0.5))
           for i in range(4)]
    b.tube(MAT, pts, 0.045, 5, color)


def bucket(b, at, r, rot):
    b.lathe(MAT, at, [(r * 0.7, -r * 0.8), (r, r * 0.8), (r * 0.9, r * 0.8), (r * 0.62, -r * 0.7)], 10, "7a8478",
            smooth=False, rot=rot)


RUSTS = ["9a5a34", "7a4228", "8a8078", "b07a44", "5f5a58", "a83c28", "3f7a70", "c2a060"]


def junk(b, i, at, size, rot):
    kind = i % 7
    color = RUSTS[(i * 5 + 1) % len(RUSTS)]
    if kind == 0:
        gear(b, at, size, rot, color)
    elif kind == 1:
        plate(b, at, size * 1.15, rot, color, "p%d" % i)
    elif kind == 2:
        pipe_bit(b, at, size * 2.3, size * 0.28, rot, color)
    elif kind == 3:
        rebar(b, at, size * 3.0, rot, color, "r%d" % i)
    elif kind == 4:
        wheel(b, at, size, rot, color)
    elif kind == 5:
        bucket(b, at, size * 0.6, rot)
    else:
        b.box(MAT, (size * 1.5, size * 0.7, size), at, color, rot=rot)
        for s in (-1, 1):
            b.nut(MAT, V(at) + kit.basis(rot) @ V(s * size * 0.45, size * 0.36, 0), kit.basis(rot) @ V(0, 1, 0),
                  size * 0.13, "c9b6a4")


def fringe(centre):
    """Stuck to the underside and the rim, longest in the middle of each clump."""
    b = Build("Scrap")
    c = V(centre)
    spots = []
    for k in range(13):
        a = TAU * (k + 0.2 * noise("fa", k)) / 13
        r = 0.82 + 0.4 * noise("fr", k)
        spots.append((V(r * math.cos(a), -0.52 - 0.18 * noise("fy", k), r * math.sin(a)), 0.3 + 0.16 * noise("fs", k)))
    for k in range(6):
        a = TAU * k / 6 + 0.4
        spots.append((V(0.5 * math.cos(a), -0.68, 0.5 * math.sin(a)), 0.36))
    # Tails that hang lower, so the outline below the disc is ragged.
    for k, (x, z) in enumerate(((-1.15, -0.35), (-0.3, 0.55), (0.45, -0.6), (1.05, 0.25))):
        spots.append((V(x, -1.05 - 0.22 * noise("tail", k), z), 0.3))
    for i, (p, size) in enumerate(spots):
        rot = (noise("rx", i) * 120 - 60, noise("ry", i) * 360, noise("rz", i) * 120 - 60)
        junk(b, i, c + p, size, rot)
    for k in range(8):
        a = TAU * (k + 0.5) / 8
        junk(b, k * 3 + 1, c + V(1.36 * math.cos(a), -0.24 - 0.2 * noise("rim", k), 1.36 * math.sin(a)), 0.2,
             (noise("q", k) * 80, noise("w", k) * 360, 0))
    return b


def spill():
    b = Build("Scrap")
    for i in range(31):
        a = TAU * noise("sa", i)
        r = 1.2 + 2.1 * noise("sr", i) ** 0.7
        size = 0.24 + 0.16 * noise("ss", i)
        rot = (90 + noise("tx", i) * 30 - 15, 0, noise("tz", i) * 360)
        if i % 7 in (2, 3):
            rot = (noise("tx", i) * 10, noise("ty", i) * 360, noise("tz", i) * 14 - 7)
        junk(b, i, V(r * math.cos(a) * 1.25, size * 0.3 + 0.02, r * math.sin(a) * 0.8), size, rot)
    return b


def lift(b):
    """Nothing lies below the floor."""
    low = min(v.co.z for v in b.bm.verts)
    if low < 0.0:
        for v in b.bm.verts:
            if v.co.z < 0.0:
                v.co.z = 0.0


def build(folded):
    root = kit.node("MagnetFrameFoldedModel" if folded else "MagnetFrameModel")
    for side in (-1, 1):
        b = leg(side, folded)
        lift(b)
        b.done(origin=(side * 2.57, 0, 0), parent=root)
    b = beam_part(folded)
    if not folded:
        # The loose cable from the trolley to a drum on the right leg, and the drum.
        b.tube(MAT, [V(0.45, 4.4, 0.2), V(1.3, 3.55, 0.55), V(2.0, 3.8, 0.75), V(2.55, 2.55, 0.8),
                     V(2.62, 1.75, 0.55)], 0.055, 5, BLACK)
        b.box(MAT, (0.55, 0.65, 0.75), (2.62, 1.98, 0.35), "4f6a5c")
        for x in (2.32, 2.93):
            b.rivet(MAT, (x, 2.1, 0.35), (1 if x > 2.6 else -1, 0, 0), 0.14, SAFETY, sides=8)
    b.done(origin=(0, 0.3 if folded else 4.72, 0), parent=root)

    centre = V(-0.45, 0.62, -0.35) if folded else V(0.0, 2.6, 0.0)
    tilt = (-13, 0, 11) if folded else (0, 0, 0)
    b = magnet_part(centre, tilt)
    turn = kit.basis(tilt)
    for k in range(3):
        a = TAU * k / 3 + 0.5
        eye = centre + turn @ V(1.0 * math.cos(a), 0.5, 1.0 * math.sin(a))
        if folded:
            chain(b, eye, eye + V(1.4 * math.cos(a), -eye.y + 0.08, 1.4 * math.sin(a)))
        else:
            chain(b, eye, (0.12 * math.cos(a), 4.2, 0.12 * math.sin(a)))
    lift(b)
    b.done(origin=centre, parent=root)
    b = spill() if folded else fringe(centre)
    if folded:
        lift(b)
    b.done(origin=(0, 0.2, 0) if folded else centre, parent=root)
    if folded:
        kit.finish(root, "ph_magnet_frame_folded.glb", 6000, 23)
    else:
        kit.finish(root, "ph_magnet_frame.glb", 4500, 5)


build(False)
build(True)
