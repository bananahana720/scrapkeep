"""Powder car (world 2): a blaster's mine cart. Three kegs of powder lie in a rack that slopes down to its nose, and a
blasting machine with a T handle stands at its back. The gate drops, a keg rolls out, the handle climbs and is pushed
home: that sets the keg off.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4
from world_two import _wheel

SLOPE = -15.0
RACK = mat4((0, 0.15, 1.34), (SLOPE, 0, 0))
KEG_R = 0.50
KEG_HALF = 0.62


def _side(x):
    return Matrix(((0, 0, 1, x), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def _keg(part, centre):
    """A cooper's keg across the rack: staves that swell in the middle, four hoops, a plain head each side."""
    x, y, z = centre
    a, b = (x - KEG_HALF, y, z), (x + KEG_HALF, y, z)
    segs = 12 if kit.COARSE else 16
    L = 2 * KEG_HALF
    part.lathe([(0.05, 0), (0.05, 0.37), (0, 0.385), (0, 0.42), (L * 0.25, 0.475), (L * 0.5, KEG_R - 0.01), (L * 0.75, 0.475), (L, 0.42), (L, 0.385),
                (L - 0.05, 0.37), (L - 0.05, 0)], a, b, segs, "timber", smooth=24)
    for at, r in ((0.09, 0.437), (0.32, 0.474), (L - 0.40, 0.474), (L - 0.17, 0.437)):
        part.lathe([(at, r - 0.02), (at, r + 0.022), (at + 0.08, r + 0.030), (at + 0.08, r - 0.02)], a, b, segs, "cast")
    if not kit.COARSE:
        part.disc((x, y + 0.02, z + KEG_R - 0.02), (0, 0, 1), 0.07, 0.07, 10, "brass")


def powder_car():
    m = Machine("powder_car")
    b = m.part("PowderCar", (0, -0.1, 0.55))
    # A plank tub on a cast frame, open at its nose.
    for s in (-1, 1):
        b.beam((s * 0.62, -1.42, 0.56), (s * 0.62, 1.30, 0.56), 0.16, 0.20, "cast", ch=0.02)
        b.plate([(-1.40, 0.66), (1.16, 0.66), (1.34, 0.98), (1.16, 1.30), (-0.50, 1.78), (-1.40, 1.78)], 0.09, _side(s * 0.80), "painted", "ochre", 0.02)
        for y, low, high in ((-1.18, 0.60, 1.86), (0.02, 0.60, 1.68), (1.02, 0.60, 1.38)):
            b.beam((s * 0.87, y, low), (s * 0.87, y, high), 0.12, 0.07, "cast", ch=0.01)
        if not kit.COARSE:
            for y, z in ((-1.18, 0.80), (-1.18, 1.62), (0.02, 0.80), (0.02, 1.44), (1.02, 0.80), (1.02, 1.16)):
                b.nut((s * 0.905, y, z), (s, 0, 0), 0.042)
        b.number((s * 0.848, -0.58, 1.30), (s, 0, 0), 0.42)
        # Boards that show between the irons.
        b.beam((s * 0.80, -0.50, 1.80), (s * 0.80, 1.18, 1.32), 0.13, 0.07, "steel", ch=0.01)
    for y in (-1.36, 1.24):
        b.box((1.36, 0.16, 0.22), (0, y, 0.58), mat="cast", ch=0.03)
    for s in (-1, 1):
        b.disc((s * 0.46, 1.38, 0.60), (0, 1, 0), 0.13, 0.10, 14, "steel")
    # The two rails the kegs roll down on.
    with b.on(RACK):
        for s in (-1, 1):
            b.beam((s * 0.40, -1.10, -0.495), (s * 0.40, 1.12, -0.495), 0.10, 0.13, "steel", ch=0.01)
        for y in (-1.0, 0.95):
            b.beam((-0.76, y, -0.58), (0.76, y, -0.58), 0.12, 0.10, "timber", ch=0.01)
    b.box((1.50, 0.08, 1.10), (0, -1.36, 1.22), mat="painted", paint="slate", ch=0.015)
    # The blasting machine: a wooden box in an iron frame, two brass posts, a reel of wire at its side.
    b.box((0.62, 0.52, 0.92), (0, -1.68, 1.42), mat="timber", ch=0.03)
    for z in (1.02, 1.82):
        b.box((0.68, 0.58, 0.09), (0, -1.68, z), mat="cast", ch=0.015)
    b.box((0.30, 0.02, 0.24), (0, -1.95, 1.50), mat="brass", ch=0.0)
    b.beam((0, -1.40, 0.74), (0, -1.96, 0.96), 0.50, 0.10, "cast", ch=0.02)
    for s in (-1, 1):
        b.rod((s * 0.22, -1.52, 1.84), (s * 0.22, -1.52, 2.00), 0.05, 8, "brass")
    b.disc((0.66, -1.62, 1.20), (1, 0, 0), 0.25, 0.22, 16, "rope")
    for x in (0.54, 0.78):
        b.disc((x, -1.62, 1.20), (1, 0, 0), 0.32, 0.04, 16, "cast")
    b.rod((0.30, -1.62, 1.20), (0.84, -1.62, 1.20), 0.05, 8, "steel")
    if not kit.COARSE:
        b.tube([(0.22, -1.52, 1.98), (0.40, -1.40, 1.96), (0.62, -1.42, 1.72), (0.66, -1.58, 1.46)], 0.025, 5, "rubber", steps=2)
    for name, x, y in (("WheelFL", -1, 0.82), ("WheelFR", 1, 0.82), ("WheelRL", -1, -0.92), ("WheelRR", 1, -0.92)):
        w = m.part(name, (x * 0.80, y, 0.40), "PowderCar")
        _wheel(w, x * 0.80, y, 0.40, r=0.40, width=0.16, spokes=6)
        m.roll(name, 0.40)
    for y in (0.82, -0.92):
        b.rod((-0.80, y, 0.40), (0.80, y, 0.40), 0.065, 8, "cast")
    m.lamp("PowderCar", (-0.80, 1.00, 1.86), (0, 1, -0.08), 0.95, (-0.80, 0.86, 1.36))

    # The T handle with its toothed bar. Pushed home it stands low; the wind-up lifts it.
    h = m.part("Handle", (0, -1.68, 1.86), "PowderCar")
    h.beam((0, -1.68, 1.00), (0, -1.68, 2.20), 0.09, 0.07, "steel", ch=0.01)
    if not kit.COARSE:
        for i in range(9):
            h.box((0.06, 0.03, 0.035), (0, -1.725, 1.22 + i * 0.09), mat="cast", ch=0.0)
    h.lathe([(0, 0), (0.02, 0.075), (0.16, 0.090), (0.42, 0.062), (0.52, 0.085), (0.62, 0.062), (0.88, 0.090), (1.02, 0.075), (1.04, 0)],
            (-0.52, -1.68, 2.24), (0.52, -1.68, 2.24), 12, "painted", "cream", smooth=40)

    # The gate at the nose. It drops forward and is the ramp the keg leaves by.
    g = m.part("Gate", (0, 1.24, 0.80), "PowderCar")
    for s in (-1, 1):
        g.beam((s * 0.42, 1.26, 0.80), (s * 0.42, 1.34, 1.56), 0.10, 0.07, "steel", ch=0.01)
    g.rod((-0.60, 1.26, 0.745), (0.60, 1.26, 0.745), 0.07, 10, "steel")
    for z in (0.98, 1.24, 1.50):
        g.box((1.42, 0.07, 0.17), (0, 1.27 + (z - 0.80) * 0.105 + 0.07, z), mat="painted", paint="cream", ch=0.015)

    for i, name in enumerate(("Keg", "KegMid", "KegBack")):
        at = RACK @ Vector((0, 0.60 - i * 1.03, -0.01))
        _keg(m.part(name, at, "PowderCar"), at)
    m.look.append(["load", "Keg", 0.5])
    m.load = "Keg"
    m.socket("muzzle", (0, 1.70, 0.9), "PowderCar", (0, 1, 0))

    m.breaks = [
        ["Part_Handle", "Handle", 0.5],
        ["Part_Gate", "Gate", 0.6],
        ["Part_KegMid", "KegMid", 0.8],
        ["Part_KegBack", "KegBack", 0.8],
        ["Part_WheelL", "WheelFL", 0.35],
        ["Part_WheelR", "WheelRR", 0.35],
    ]
    m.rolling, m.tools = ["Part_KegMid", "Part_KegBack", "Part_WheelL", "Part_WheelR"], ["Part_Handle"]

    down = ((0, 0, -0.16), (0, 0, 0))
    m.pose("rest")
    m.pose("notice", PowderCar=((0, 0, 0), (2, 0, 0)), Handle=((0, 0, 0.12), (0, 0, 0)))
    # It dips its nose. The gate, the handle and the kegs in the rack are moved by the game, on the blow's own clock.
    m.pose("gather", PowderCar=((0, 0.05, 0), (-2.5, 0, 0)))
    # The car leans back from its own keg.
    m.pose("windup", PowderCar=((0, -0.10, 0.0), (2, 0, 0)))
    m.pose("strike", PowderCar=((0, -0.02, 0), (0, 0, 0)))
    m.pose("spent", PowderCar=((0, -0.06, 0), (0.5, 0, 0)))
    m.pose("work", Handle=((0, 0, 0.30), (0, 0, 0)))
    m.pose("off", PowderCar=((0, 0, 0), (0, 2, 0)), Gate=((0, 0, 0), (-100, 0, 0)), Handle=down)
    m.pose("crouch", PowderCar=((0, 0, -0.05), (0, 0, 0)), Handle=down)
    m.pose("stumble", PowderCar=((0, -0.05, 0.07), (5, 7, 5)), Gate=((0, 0, 0), (-30, 0, 0)), Handle=((0, 0, 0.24), (0, 0, 0)))
    m.pose("wave", PowderCar=((0, 0, 0.02), (0, 3, 0)), Handle=((0, 0, 0.45), (0, 0, 0)))
    m.pose("brace", PowderCar=((0, -0.05, -0.04), (-2, 0, 0)), Handle=down)
    m.pose("hang", PowderCar=((0, 0, 0), (0, 12, 0)), Gate=((0, 0, 0), (-60, 0, 0)))
    m.pose("lean", PowderCar=((0.08, 0, 0.09), (0, 9, 0)))
    m.pose("hop", PowderCar=((0, 0, 0.15), (3, 0, 0)), Handle=((0, 0, 0.20), (0, 0, 0)))
    m.pose("open", PowderCar=((0, 0, 0.11), (0, 11, 0)), Gate=((0, 0, 0), (-80, 0, 0)))
    m.pose("dragged", PowderCar=((0, 0, 0.05), (-5, 0, 0)), Gate=((0, 0, 0), (-40, 0, 0)))
    return m


ALL = {"powder_car": powder_car}
