"""The finds that change a rule or a throw. Each shows what it does in one picture."""
import math

from mathutils import Matrix, Vector

from shape import FRONT, turn


def cog(s, r, x, y, d=0.5, teeth=7, mat="steel", paint=0):
    """A small toothed wheel: what is left of a machine."""
    s.wheel(r * 0.82, d, x, y, mat=mat, paint=paint, segs=10)
    for i in range(teeth):
        w = turn(360 / teeth * i) * r * 0.86
        s.box(r * 0.34, r * 0.3, d * 0.9, x + w.x, y + w.y, 0, 360 / teeth * i, mat, paint, ch=0.03)
    s.wheel(r * 0.3, d * 1.3, x, y, mat="brass", segs=6)


def wrong_way_down(s):
    """Down, bent sideways: the arrow presses a machine flat against a wall."""
    for i in range(3):
        s.box(0.95, 1.47, 1.7 if i % 2 else 1.5, 1.7, -1.44 + 1.44 * i, mat="stone", ch=0.1)
    arrow = [(-1.95, 2.15), (-1.05, 2.15), (-1.05, 0.3), (-0.95, 0.02), (-0.75, -0.1), (-0.65, -0.1), (-0.65, 0.65), (0.45, -0.6), (-0.65, -1.85), (-0.65, -1.1), (-0.9, -1.1), (-1.45, -0.98), (-1.83, -0.6), (-1.95, -0.05)]
    s.slab(arrow[::-1], 0.6, 0, 0, 0, mat="brass", ch=0.07, edge=0.1)
    cog(s, 0.68, 0.72, -0.6, 0.9, 8, "painted", "petrol")


def no_floor(s):
    """A floor that bursts open: all that stood on it goes up."""
    s.box(1.5, 0.3, 1.5, 0, -2.1, mat="cast")
    for k in (-1, 1):
        for far, lean, z, w in ((2.3, 62, 0.0, 1.5), (1.9, 34, -0.2, 1.2)):
            foot = Vector((0.5 * k, -2.0, z))
            s.beam(foot, foot + turn(-lean * k) * far, 0.34, w, "stone", ch=0.08)
        cog(s, 0.66, 1.5 * k, 0.1, 0.6, 7, "painted", "petrol")
    s.slab([(-0.36, -2.0), (0.36, -2.0), (0.36, -0.35), (0.95, -0.35), (0, 0.75), (-0.95, -0.35), (-0.36, -0.35)], 0.55, 0, 0, 0, paint="cream", ch=0.07, edge=0.1)
    s.ball(0.84, 0, 1.4, mat="brass", segs=18)
    s.ring(0.85, 0.1, 0, 1.4, mat="cast", segs=20, thick=6)


def the_pot(s):
    """A boulder pressed out of scrap, held by barrel hoops."""
    s.ball(1.55, mat="rust", segs=12, rings=6)
    golden = math.pi * (3 - math.sqrt(5))
    kinds = (("steel", 0), ("painted", "petrol"), ("rust", 0), ("painted", "cream"), ("cast", 0), ("painted", "ochre"))
    n = 18
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - y * y)
        out = Vector((math.cos(golden * i) * r, y, math.sin(golden * i) * r))
        m = Matrix.Translation(out * 1.5) @ out.to_track_quat("Z", "Y").to_matrix().to_4x4() @ Matrix.Rotation(i * 1.9, 4, "Z")
        mat, paint = kinds[i % 6]
        with s.p.on(m):
            s.p.box((0.95 - 0.1 * (i % 3), 0.62 + 0.12 * (i % 4), 0.5 + 0.14 * (i % 3)), (0, 0, 0), (9 * (i % 3) - 9, 12 * (i % 2) - 6, 0), mat, paint, 0.06, 0.1)
    for tilt, yaw in ((68, 24), (0, 66), (78, -52)):
        with s.at(0, 0, 0, 0, 1, tilt, yaw):
            s.p.lathe([(-0.2, 1.92), (-0.2, 2.06), (-0.14, 2.1), (0.14, 2.1), (0.2, 2.06), (0.2, 1.92), (-0.2, 1.92)], (0, 0, 0), FRONT, 22, "brass", 0, 30)


def ramrod(s):
    """A field gun whose rammer drives the shot home."""
    with s.at(-0.75, 0.3, 0, 16, 0.95):
        gun = [(-1.5, 0), (-1.45, 0.18), (-1.3, 0.2), (-1.24, 0.52), (-1.1, 0.76), (-0.9, 0.78), (-0.85, 0.7), (0.5, 0.6), (0.65, 0.74), (0.85, 0.74), (0.87, 0.43), (0.6, 0.43), (0.6, 0)]
        s.p.lathe(gun, (0, 0, 0), (1, 0, 0), 18, "brass", 0, 30)
        s.ball(0.47, 1.04, 0, mat="cast", segs=14, rings=8)
        s.rod((1.45, 0), (1.95, 0), 0.5, 0.5, "painted", "cream", segs=14)
        s.rod((1.9, 0), (3.15, 0), 0.15, 0.15, "timber", segs=8)
    s.beam((-0.4, -0.25), (-2.2, -1.95), 0.42, 0.5, "painted", "petrol")
    s.rod((-0.6, -0.85, -0.9), (-0.6, -0.85, 0.9), 0.16, 0.16, "cast", segs=8)
    for z in (-0.76, 0.76):
        s.ring(1.15, 0.15, -0.6, -0.85, z, mat="steel", segs=20, thick=6)
        for i in range(4):
            w = turn(45 * i + 10) * 1.1
            s.beam((-0.6 - w.x, -0.85 - w.y, z), (-0.6 + w.x, -0.85 + w.y, z), 0.15, 0.13, "timber")
        s.wheel(0.27, 0.34, -0.6, -0.85, z, mat="painted", paint="petrol", segs=10)


def cushion_rail(s):
    """The corner of a billiard table, and a ball that comes off its cushion."""
    s.box(4.3, 0.7, 1.4, 0, -1.8, mat="timber")
    s.box(4.1, 0.62, 1.0, 0, -1.15, paint="petrol")
    for x in (-1.4, 0, 1.4):
        for z in (-0.72, 0.72):
            s.wheel(0.17, 0.1, x, -1.8, z, mat="brass", segs=10)
    met = Vector((-0.3, -0.78, 0))
    s.rod(met + Vector((-1.5, 2.2, 0)), met, 0.12, 0.2, "brass", segs=8)
    s.rod(met, met + Vector((1.2, 1.5, 0)), 0.2, 0.2, "brass", segs=8)
    s.ball(0.8, 1.3, 1.3, mat="painted", paint="red_lead", segs=20)


def yo_yo_reel(s):
    """A yo-yo on its string, with the loop for the finger."""
    s.dish([(0.16, 0.5), (0.2, 1.3), (0.34, 1.46), (0.62, 1.42), (0.78, 1.1), (0.8, 0.62), (0.9, 0.55), (0.92, 0)], 0, -0.75, paint="cobalt", smooth=40)
    s.wheel(1.0, 0.36, 0, -0.75, mat="rope", segs=22)
    s.wheel(0.4, 1.98, 0, -0.75, mat="brass", segs=14)
    s.rod((0.97, -0.75), (0.97, 1.45), 0.12, 0.12, "rope", segs=8)
    s.ring(0.42, 0.12, 0.97, 1.82, mat="rope", segs=18, thick=7)


ALL = [wrong_way_down, no_floor, the_pot, ramrod, cushion_rail, yo_yo_reel]
