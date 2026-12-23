"""The nine machines a World 1 run meets. Each is the one tool that hits you, a third bigger than
real, on the simplest thing that could carry it."""
import math

from mathutils import Matrix, Vector

from kit import Machine, circle, frame, mat4


def wheels(m, spots, parent, r, width, axis=(1, 0, 0), **how):
    """Separate wheels that turn with the ground they cover."""
    for name, at in spots.items():
        w = m.part(name, at, parent)
        w.spoked(at, axis, r, width, **how)
        w.grease(at, r * 0.5)
        m.roll(name, r)


def chaser():
    """Pipe pig: the scraper that cleaned the penstocks. Cocks its disc on a spring and rams."""
    m = Machine("chaser")
    b = m.part("ChaserBody", (0, -0.35, 0.95))
    # Barrel: spring housing with bolted end flanges.
    b.lathe([(0, 0), (0, 0.30), (0.05, 0.36), (0.09, 0.36), (0.09, 0.44), (0.15, 0.44), (0.15, 0.33), (0.86, 0.33), (0.86, 0.46), (0.95, 0.46), (0.95, 0.20), (0.95, 0.0)],
            (0, -0.95, 1.05), (0, 0, 1.05), 16, "painted", "petrol")
    for y in (-0.62, -0.38, -0.14):
        b.disc((0, y, 1.05), (0, 1, 0), 0.355, 0.05, 16, "painted", "petrol", bore=0.30)
    for i in range(8):
        g = math.tau * i / 8
        b.nut((0.39 * math.cos(g), 0.0, 1.05 + 0.39 * math.sin(g)), (0, 1, 0), 0.035)
        b.nut((0.39 * math.cos(g), -0.87, 1.05 + 0.39 * math.sin(g)), (0, -1, 0), 0.035)
    # Tail cup: the worn rubber seal that used to hold the water behind it.
    b.lathe([(0, 0.16), (0, 0.52), (0.05, 0.60), (0.12, 0.62), (0.16, 0.60), (0.12, 0.45), (0.10, 0.16)], (0, -1.16, 1.05), (0, 0, 1.05), 18, "rubber")
    # Its back is what the player sees after a jump: painted, with a cream ring.
    b.lathe([(0, 0.36), (0.03, 0.36), (0.03, 0.17), (0, 0.17)], (0, -1.17, 1.05), (0, -2, 1.05), 18, "painted", "petrol")
    b.lathe([(0, 0.55), (0.05, 0.53), (0.05, 0.39), (0, 0.37)], (0, -1.17, 1.05), (0, -2, 1.05), 20, "painted", "cream")
    b.rod((0, -1.2, 1.05), (0, -0.9, 1.05), 0.17, 12, "steel")
    b.nut((0, -1.2, 1.05), (0, -1, 0), 0.09, 0.07)
    # Tow eye and lifting lug.
    b.tube([(0, -1.2, 1.05), (0, -1.38, 1.12), (0, -1.46, 1.05), (0, -1.38, 0.98), (0, -1.22, 1.05)], 0.035, 7, "steel", steps=3)
    b.plate([(-0.16, 0), (0.16, 0), (0.09, 0.20), (-0.09, 0.20)], 0.05, frame((-0.025, -0.5, 1.38), (0.025, -0.5, 1.38), (0, 0, 1))[0], "painted", "petrol", holes=[circle(0.032, 8, (0, 0.10))], edge=0.008)
    # Four sprung arms, as in the pipe, now spread to stand on open ground.
    for s in (-1, 1):
        for end, y, lean, out in (("R", -0.72, -0.24, 0.78), ("F", -0.16, 0.26, 0.92)):
            hub = (s * out, y + lean, 0.34)
            leg = m.part("ChaserLeg" + end + ("R" if s > 0 else "L"), (s * 0.27, y, 0.88), "ChaserBody")
            leg.beam((s * 0.27, y, 0.88), hub, 0.13, 0.09, "painted", "red_lead", up=(0, 1, 0))
            leg.disc((s * 0.27, y, 0.88), (0, 1, 0), 0.10, 0.17, 12, "cast")
            leg.spring((s * 0.30, y, 1.22), (s * (out - 0.1), y + lean * 0.8, 0.56), 0.055, 0.018, 4, 4, 6)
            leg.rod((s * 0.30, y, 1.22), (s * (out - 0.1), y + lean * 0.8, 0.56), 0.024, 8)
    spots = {"WheelRL": (-0.86, -0.96, 0.34), "WheelRR": (0.86, -0.96, 0.34), "WheelFL": (-1.0, 0.10, 0.34), "WheelFR": (1.0, 0.10, 0.34)}
    for name, at in spots.items():
        wheels(m, {name: at}, "ChaserLeg" + name[-2:], 0.34, 0.17, spokes=5, tyre="rubber", hub=0.08, rim=0.10, segs=14)
    m.lamp("ChaserBody", (0, 0.05, 2.48), (0, 1, -0.05), 1.9, (0, -0.28, 1.36), bends=True)
    for s in (-1, 1):
        b.box((0.05, 0.50, 0.38), (s * 0.36, -0.42, 1.12), mat="painted", paint="petrol", ch=0.012)
        b.number((s * 0.387, -0.42, 1.12), (s, 0, 0), 0.32)
    # The tool. A shaft, a stack of cups, and a blade ring round the front.
    t = m.part("ChaserRam", (0, 0.0, 1.05), "ChaserBody")
    t.rod((0, -0.5, 1.05), (0, 0.72, 1.05), 0.095, 14, "steel")
    t.lathe([(0, 0.10), (0, 0.17), (0.08, 0.17), (0.08, 0.10)], (0, 0.38, 1.05), (0, 2, 1.05), 14, "cast")
    d = m.part("ChaserDisc", (0, 0.62, 1.05), "ChaserRam")
    d.stack.append(Matrix.Translation((0, 0.62, 1.05)) @ Matrix.Diagonal((0.86, 1, 0.86, 1)) @ Matrix.Translation((0, -0.62, -1.05)))
    d.lathe([(0, 0.12), (0.02, 0.50), (0.06, 0.62), (0.14, 0.68), (0.20, 0.68), (0.17, 0.60), (0.13, 0.12)], (0, 0.48, 1.05), (0, 2, 1.05), 18, "rubber")
    # The rim scrapes, so it is bare and bright. The dish behind it is painted.
    d.lathe([(0, 0.12), (0, 0.80), (0.05, 0.88), (0.05, 1.0)], (0, 0.68, 1.05), (0, 2, 1.05), 30, "painted", "petrol")
    d.lathe([(0.05, 1.0), (0.15, 1.04), (0.17, 1.02), (0.13, 0.85)], (0, 0.68, 1.05), (0, 2, 1.05), 30, "steel", wear=1.0)
    # Between rim and dish the old cream was never painted over. It is the light ring one sees from far away.
    d.lathe([(0.13, 0.86), (0.12, 0.72)], (0, 0.68, 1.05), (0, 2, 1.05), 30, "painted", "cream")
    d.lathe([(0.12, 0.72), (0.22, 0.30), (0.24, 0.0)], (0, 0.68, 1.05), (0, 2, 1.05), 30, "painted", "petrol")
    d.number((0, 0.875, 1.05 + 0.53), (0, 0.975, 0.22), 0.40)
    for i in range(9):
        g = math.tau * i / 9
        c, s = math.cos(g), math.sin(g)
        if s < 0.8:
            d.nut((0.66 * c, 0.815, 1.05 + 0.66 * s), (0, 1, 0), 0.045, 0.045)
        # Scraper blades, bolted on and swapped when blunt.
        with d.on(d.stack[-1] @ Matrix.Translation((0, 0.84, 1.05)) @ Matrix.Rotation(-g, 4, "Y")):
            d.box((0.12, 0.20, 0.30), (0.97, 0.05, 0), (0, 0, 12), "steel", ch=0.03)
    d.rod((0, 0.88, 1.05), (0, 1.02, 1.05), 0.17, 6, "cast", ch=0.03)
    s = m.part("ChaserSpring", (0, 0.02, 1.05), "ChaserBody")
    s.spring((0, 0.02, 1.05), (0, 0.42, 1.05), 0.205, 0.038, 4, 5, 10)
    b.grease((0, 0.0, 1.05), 0.55)
    t.grease((0, 0.3, 1.05), 0.6)
    m.breaks = [["Part_Disc", "ChaserRam", 1.2], ["Part_Barrel", "ChaserBody", 1.0], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_Disc", "Part_WheelL", "Part_WheelR"], ["Part_Disc"]
    # It carries the disc nose down, so that lamp and wheels show over it. Squaring the disc up is the sign.
    m.pose("rest", ChaserRam=((0, -0.10, -0.10), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-20, 0, 0)))
    m.pose("notice", ChaserBody=((0, -0.05, 0.04), (8, 0, 0)), ChaserDisc=((0, 0, 0), (-8, 0, 0)))
    m.pose("windup", ChaserBody=((0, -0.34, 0.02), (17, 0, 0)), ChaserRam=((0, -0.34, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (0, 70, 0)))
    m.pose("strike", ChaserBody=((0, 0.30, -0.05), (-6, 0, 0)), ChaserRam=((0, 0.95, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (0, -30, 0)))
    m.pose("spent", ChaserBody=((0, 0.05, 0), (-9, 0, 4)), ChaserRam=((0, 0.80, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-62, 0, 14)))
    m.pose("work", ChaserBody=((0, 0, 0), (-4, 0, 0)), ChaserRam=((0, 0.30, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-10, 0, 0)))
    m.pose("off", ChaserBody=((0, 0, -0.06), (-5, 0, 7)), ChaserRam=((0, 0.55, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-70, 0, 20)))
    # Answers to a ball that comes at it. Down on the springs of its right side, tool tucked in: that is the way it will jump.
    m.pose("crouch", ChaserBody=((0.10, 0, -0.16), (0, 11, 0)), ChaserRam=((0, -0.34, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-66, 0, 0)),
           ChaserLegFR=((0, 0, 0), (0, -32, 0)), ChaserLegRR=((0, 0, 0), (0, -32, 0)))
    m.pose("stumble", ChaserBody=((0, 0.08, 0.10), (-13, -17, 12)), ChaserRam=((0, 0.45, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-70, 0, 26)), ChaserLegFR=((0, 0, 0), (0, 24, 0)))
    # Out of the way: it leans to where it will go, jumps with everything tucked in, and lands off balance.
    # The whole machine lies over on its right wheels, the lamp far out, the front left wheel in the air. It has to be read from 20 m.
    m.pose("lean", ChaserBody=((0.42, 0, 0.0), (0, 34, 0)), ChaserRam=((0, -0.28, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-34, 0, 0)),
           ChaserLegFR=((0, 0, 0), (0, -44, 0)), ChaserLegRR=((0, 0, 0), (0, -48, 0)), ChaserLegFL=((0, 0, 0), (0, 6, 0)), ChaserLegRL=((0, 0, 0), (0, -58, 0)))
    m.pose("hop", ChaserBody=((0, 0, 0.12), (12, 8, 0)), ChaserRam=((0, -0.34, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-56, 0, 0)),
           ChaserLegFR=((0, 0, 0), (0, 24, 0)), ChaserLegRR=((0, 0, 0), (0, 24, 0)), ChaserLegFL=((0, 0, 0), (0, -24, 0)), ChaserLegRL=((0, 0, 0), (0, -24, 0)))
    m.pose("open", ChaserBody=((-0.06, 0, -0.14), (-9, -15, 8)), ChaserRam=((0, 0.42, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-64, 0, 18)),
           ChaserLegFR=((0, 0, 0), (0, -30, 0)), ChaserLegFL=((0, 0, 0), (0, 36, 0)), ChaserLegRL=((0, 0, 0), (0, 34, 0)))
    # Its turn next: flat on all four springs, nose and head down towards the ball. The wind-up rears up out of this.
    m.pose("gather", ChaserBody=((0, -0.12, -0.20), (-19, 0, 0)), ChaserRam=((0, -0.34, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-40, 0, 0)),
           ChaserLegFR=((0, 0, 0), (0, -40, 0)), ChaserLegFL=((0, 0, 0), (0, 40, 0)), ChaserLegRR=((0, 0, 0), (0, -12, 0)), ChaserLegRL=((0, 0, 0), (0, 12, 0)))
    # On a hook. The game goes to and fro between this and its mirror, so opposite legs kick. The cable comes down through
    # the middle: the mast bends back from it, and the lamp looks past it at whoever comes.
    m.pose("hang", ChaserBody=((0, 0, 0), (0, 0, -9)), ChaserRam=((0, 0.35, 0), (0, 0, 0)), ChaserDisc=((0, 0, 0), (-58, 0, 12)), Mast=((0, 0, 0), (50, 0, 0)), Look=((0, 0, 0), (-65, 0, 0)),
           ChaserLegFR=((0, 0, 0), (0, -42, 0)), ChaserLegRL=((0, 0, 0), (0, 42, 0)), ChaserLegFL=((0, 0, 0), (0, -20, 0)), ChaserLegRR=((0, 0, 0), (0, 20, 0)))
    return m


def lobber():
    """Rocker shovel: scooped spoil and threw it over its own back into the wagon. Now over yours."""
    m = Machine("lobber")
    c = m.part("LobberChassis", (0, 0, 0.6))
    c.box((1.25, 2.1, 0.34), (0, -0.1, 0.62), mat="painted", paint="red_lead", ch=0.04)
    c.box((1.45, 0.16, 0.44), (0, -1.20, 0.62), mat="cast", ch=0.05)
    c.box((1.45, 0.16, 0.44), (0, 1.0, 0.62), mat="painted", paint="ochre", ch=0.05)
    for s in (-1, 1):
        c.box((0.10, 1.7, 0.16), (s * 0.60, -0.1, 0.44), mat="cast")
    wheels(m, {"WheelFL": (-0.68, 0.55, 0.36), "WheelFR": (0.68, 0.55, 0.36), "WheelRL": (-0.68, -0.72, 0.36), "WheelRR": (0.68, -0.72, 0.36)},
           "LobberChassis", 0.36, 0.17, spokes=5, hub=0.10, rim=0.08, segs=20)
    # Engine house: the slab-sided box with the bell crank covers.
    b = m.part("LobberBody", (0, -0.1, 0.8), "LobberChassis")
    # It stands on a turntable with springs round it, so it leans when it throws and rocks when it is hit.
    c.disc((0, -0.1, 0.83), (0, 0, 1), 0.60, 0.09, 24, "cast", ch=0.03)
    b.disc((0, -0.1, 0.94), (0, 0, 1), 0.22, 0.20, 14, "steel")
    for i in range(6):
        g = math.tau * (i + 0.5) / 6
        c.spring((0.43 * math.cos(g), -0.1 + 0.43 * math.sin(g), 0.86), (0.43 * math.cos(g), -0.1 + 0.43 * math.sin(g), 1.08), 0.085, 0.028, 2.5, 4, 6)
    b.plate([(-0.95, 0.24), (0.68, 0.24), (0.80, 0.42), (0.80, 1.35), (0.40, 1.85), (-0.50, 1.85), (-0.95, 1.35)], 0.95,
            Matrix(((0, 0, 1, 0), (1, 0, 0, -0.1), (0, 1, 0, 0.8), (0, 0, 0, 1))), "painted", "petrol", 0.05)
    for s in (-1, 1):
        b.disc((s * 0.50, 0.12, 1.75), (1, 0, 0), 0.40, 0.12, 24, "painted", "petrol", ch=0.04)
        b.disc((s * 0.56, 0.12, 1.75), (1, 0, 0), 0.17, 0.14, 14, "cast")
        b.tube([(s * 0.50, -0.84, 1.75), (s * 0.62, -0.86, 1.8), (s * 0.62, -0.78, 2.1), (s * 0.40, -0.72, 2.45)], 0.045, 8, "rubber", steps=5)
        for i in range(8):
            g = math.tau * i / 8
            b.nut((s * 0.56, 0.12 + 0.32 * math.cos(g), 1.75 + 0.32 * math.sin(g)), (s, 0, 0), 0.03)
        b.box((0.05, 0.74, 0.54), (s * 0.49, -0.52, 1.42), mat="painted", paint="petrol", ch=0.012)
    b.lathe([(0, 0.11), (0.5, 0.11), (0.5, 0.15), (0.6, 0.15), (0.6, 0.09), (0.45, 0.09)], (0.22, -0.55, 2.6), None, 14, "rust")
    # Small: the bucket is the main thing here.
    m.lamp("LobberBody", (0, 0.46, 2.92), (0, 1, -0.05), 0.95, (0, 0.30, 2.5))
    m.look.append(["load", "LobberLoad", 0.3])
    b.number((0, 0.712, 1.70), (0, 1, 0), 0.66)
    b.number((0.518, -0.52, 1.42), (1, 0, 0), 0.46)
    b.number((-0.518, -0.52, 1.42), (-1, 0, 0), 0.46)
    # The tool: twin rocker arms and the bucket, thrown over from the back.
    a = m.part("LobberArm", (0, 0.12, 1.75), "LobberBody")
    for s in (-1, 1):
        curve = []
        for i in range(9):
            t = i / 8
            curve.append((-0.16 + 0.60 * math.sin(math.pi * t) * 0.55 + 0.16 * t, 3.72 * t - 0.15))
        back = [(x - 0.13 - 0.12 * (1 - abs(2 * (i / 8) - 1)), y) for i, (x, y) in enumerate(curve)]
        front = [(x + 0.13, y) for x, y in curve]
        # Outline in (forward, up), a plate each side.
        a.plate(front + list(reversed(back)), 0.10, Matrix(((0, 0, 1, s * 0.68), (1, 0, 0, 0.12), (0, 1, 0, 1.75), (0, 0, 0, 1))), "painted", "red_lead", 0.025,
                holes=[circle(0.05, 10, (0.08, 0.75)), circle(0.05, 10, (0.17, 1.35))], edge=0.012)
        a.disc((s * 0.68, 0.12, 1.75), (1, 0, 0), 0.24, 0.17, 18, "cast")
    a.rod((-0.68, 0.32, 3.44), (0.68, 0.32, 3.44), 0.07, 10, "steel")
    a.rod((-0.68, 0.28, 4.35), (0.68, 0.28, 4.35), 0.05, 10, "steel")
    k = m.part("LobberBucket", (0, 0.10, 5.27), "LobberArm")
    grown = Matrix.Translation((0, 0.10, 5.27)) @ Matrix.Scale(1.32, 4) @ Matrix.Translation((0, -0.10, -4.1))
    k.stack.append(grown)
    # Bucket: a deep scoop, open to the front and up, with a worn lip and teeth.
    side = [(-0.45, 0.40), (-0.55, -0.05), (-0.35, -0.38), (0.10, -0.46), (0.85, -0.30), (0.95, -0.18), (0.45, 0.32)]
    for s in (-1, 1):
        k.plate(side, 0.06, Matrix(((0, 0, 1, s * 0.80), (1, 0, 0, 0.10), (0, 1, 0, 4.22), (0, 0, 0, 1))), "painted", "cream", 0.018, edge=0.08)
    wall = [(-0.45, 0.40), (-0.55, -0.05), (-0.35, -0.38), (0.10, -0.46), (0.90, -0.27)]
    for i, (p, q) in enumerate(zip(wall, wall[1:])):
        # The floor is scoured bare. The back still has the old cream.
        k.beam((0, 0.10 + p[0], 4.22 + p[1]), (0, 0.10 + q[0], 4.22 + q[1]), 1.6, 0.05, "painted" if i < 2 else "steel", "cream")
    # Dark inside, so that the stones in it show from far away.
    for s in (-1, 1):
        lining = [(s * 0.766, 0.10 + y * 0.97, 4.22 + z * 0.97) for y, z in side]
        k.face(lining if s < 0 else list(reversed(lining)), "cast")
    for p, q in zip(wall[:2], wall[1:3]):
        inward = Vector((0, q[1] - p[1], p[0] - q[0])).normalized() * -0.03
        a, z = (Vector((0, 0.10 + e[0], 4.22 + e[1])) + inward for e in (p, q))
        x = Vector((0.766, 0, 0))
        k.face([a + x, z + x, z - x, a - x], "cast")
    for i in range(5):
        k.box((0.13, 0.30, 0.07), (-0.6 + 0.3 * i, 1.06, 3.98), (8, 0, 0), "steel", ch=0.025)
    # The cutting edge, bright from the stones.
    k.beam((-0.82, 0.99, 3.955), (0.82, 0.99, 3.955), 0.14, 0.07, "steel", ch=0.034)
    k.rod((-0.86, 0.10, 4.05), (0.86, 0.10, 4.05), 0.07, 10, "cast")
    m.load = "LobberLoad"
    m.sprung = "LobberBody"
    load = m.part("LobberLoad", (0, 0.17, 5.34), "LobberBucket")
    load.stack.append(grown)
    for i, (x, y, z, r) in enumerate([(-0.38, 0.0, 0.02, 0.33), (0.30, 0.12, 0.05, 0.36), (0.0, -0.16, 0.20, 0.34), (0.05, 0.42, -0.06, 0.28), (-0.35, 0.45, -0.1, 0.24)]):
        load.stone((x, 0.15 + y, 4.18 + z), r * 1.02, i)
    m.socket("Muzzle", (0, 0.17, 5.66), "LobberBucket")
    m.socket("Exhaust", (0.22, -0.55, 3.22), "LobberBody", (0, 0, 1))
    b.grease((0.55, 0.12, 1.75), 0.5)
    b.grease((-0.55, 0.12, 1.75), 0.5)
    m.breaks = [["Part_Bucket", "LobberBucket", 0.8], ["Part_Arms", "LobberArm", 0.7], ["Part_House", "LobberBody", 1.4], ["Part_Cart", "LobberChassis", 1.0], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Arms"]
    m.pose("rest", LobberArm=((0, 0, 0), (-28, 0, 0)), LobberBucket=((0, 0, 0), (14, 0, 0)))
    m.pose("notice", LobberArm=((0, 0, 0), (-6, 0, 0)), LobberBody=((0, 0, 0.03), (3, 0, 0)))
    m.pose("windup", LobberArm=((0, 0, 0), (88, 0, 0)), LobberBucket=((0, 0, 0), (-52, 0, 0)), LobberChassis=((0, 0, 0.05), (9, 0, 0)))
    # The end of the wind-up: the arm whips up, and at the top the stones leave.
    m.pose("release", LobberArm=((0, 0, 0), (2, 0, 0)), LobberBucket=((0, 0, 0), (-30, 0, 0)), LobberChassis=((0, 0.04, 0.02), (-3, 0, 0)))
    m.pose("strike", LobberArm=((0, 0, 0), (-42, 0, 0)), LobberBucket=((0, 0, 0), (-70, 0, 0)), LobberChassis=((0, 0.08, 0), (-8, 0, 0)))
    m.pose("spent", LobberArm=((0, 0, 0), (-104, 0, 0)), LobberBucket=((0, 0, 0), (-50, 0, 0)), LobberChassis=((0, 0, 0), (-3, 0, 0)))
    m.pose("work", LobberArm=((0, 0, 0), (-112, 0, 0)), LobberBucket=((0, 0, 0), (70, 0, 0)))
    m.pose("off", LobberArm=((0, 0, 0), (-112, 0, 0)), LobberBucket=((0, 0, 0), (62, 0, 0)), LobberChassis=((0, 0, -0.04), (-4, 0, 3)))
    # Running away it swings the empty bucket to one side and the other over its roof, for the rest to see.
    m.pose("wave", LobberBody=((0, 0, 0), (0, 0, -34)), LobberArm=((0, 0, 0), (-46, 0, 0)), LobberBucket=((0, 0, 0), (-48, 0, 0)), LobberChassis=((0, 0, 0.02), (-4, 5, 0)))
    return m


def mag_trapper():
    """Lifting magnet from the trash rack: a disc on chains under a jib. Lifts it, drops it, holds you."""
    m = Machine("mag_trapper")
    b = m.part("MagTrapperBody", (0, 0.4, 0.5))
    # An A frame on two big wheels, a coil drum and a ballast block behind.
    for s in (-1, 1):
        b.beam((s * 0.95, 0.35, 0.55), (s * 0.24, -0.30, 3.05), 0.16, 0.20, "painted", "petrol", up=(1, 0, 0))
        b.beam((s * 0.80, -1.45, 0.42), (s * 0.24, -0.42, 3.0), 0.12, 0.16, "painted", "petrol", up=(1, 0, 0))
        b.beam((s * 0.92, 0.42, 0.50), (s * 0.78, -1.5, 0.42), 0.16, 0.18, "painted", "petrol")
    b.beam((-0.72, 0.12, 1.4), (0.72, 0.12, 1.4), 0.10, 0.14, "painted", "graphite")
    b.box((1.45, 0.62, 0.78), (0, -1.35, 0.78), mat="cast", ch=0.07)
    b.lathe([(0, 0.0), (0, 0.42), (0.07, 0.42), (0.07, 0.27), (0.83, 0.27), (0.83, 0.42), (0.9, 0.42), (0.9, 0)], (-0.45, -0.62, 1.0), (1, -0.62, 1.0), 22, "painted", "graphite")
    b.lathe([(0, 0.36), (0.72, 0.36)], (-0.36, -0.62, 1.0), (1, -0.62, 1.0), 22, "brass", wear=0.4)
    wheels(m, {"WheelL": (-1.05, 0.35, 0.52), "WheelR": (1.05, 0.35, 0.52)}, "MagTrapperBody", 0.52, 0.18, spokes=8, hub=0.12, rim=0.09, segs=26)
    # Jib over the front.
    b.rod((-0.30, -0.33, 2.97), (0.30, -0.33, 2.97), 0.10, 12, "cast")
    b.beam((0, -0.72, 2.86), (0, 1.75, 3.42), 0.20, 0.30, "painted", "petrol")
    b.beam((0, -0.36, 2.2), (0, 0.95, 3.14), 0.12, 0.14, "painted", "graphite")
    b.disc((0, 1.78, 3.40), (1, 0, 0), 0.24, 0.12, 20, "cast")
    for s in (-1, 1):
        b.box((0.05, 0.42, 0.50), (s * 0.10, 1.76, 3.40), mat="cast")
    b.tube([(0, -0.62, 1.4), (0.05, -0.62, 2.6), (0.03, 0.2, 3.32), (0, 1.55, 3.60)], 0.03, 6, "rubber", steps=5)
    m.lamp("MagTrapperBody", (0, 1.30, 3.84), (0, 0.55, -1), 1.0, (0, 1.05, 3.4))
    b.number((0.111, 0.45, 3.13), (1, 0, 0), 0.24, (0, -0.22, 1))
    b.number((-0.111, 0.45, 3.13), (-1, 0, 0), 0.24, (0, -0.22, 1))
    # The tool.
    t = m.part("MagStack", (0, 1.94, 3.1), "MagTrapperBody")
    t.rod((0, 1.94, 3.36), (0, 1.94, 2.10), 0.045, 8, "steel")
    t.lathe([(0, 0.0), (0, 0.17), (0.10, 0.24), (0.28, 0.24), (0.36, 0.16), (0.36, 0)], (0, 1.94, 2.05), None, 14, "cast")
    for i in range(3):
        g = math.tau * i / 3 + math.pi / 2
        t.beam((0.10 * math.cos(g), 1.94 + 0.10 * math.sin(g), 2.16), (0.86 * math.cos(g), 1.94 + 0.86 * math.sin(g), 1.62), 0.07, 0.07, "steel")
        t.box((0.20, 0.20, 0.22), (0.86 * math.cos(g), 1.94 + 0.86 * math.sin(g), 1.60), (0, 0, math.degrees(g)), "cast", ch=0.04)
    d = m.part("MagTopDisc", (0, 1.94, 1.4), "MagStack")
    d.lathe([(0, 0.0), (0, 1.22), (0.04, 1.30), (0.34, 1.30), (0.38, 1.26), (0.42, 1.12), (0.48, 1.06), (0.52, 0.55), (0.56, 0.50), (0.56, 0.0)], (0, 1.94, 1.02), None, 40, "painted", "graphite")
    d.lathe([(0, 1.315), (0.10, 1.315)], (0, 1.94, 1.16), None, 40, "steel", wear=0.9)
    d.lathe([(-0.02, 0.0), (-0.02, 1.0), (-0.012, 1.04), (0.0, 1.05)], (0, 1.94, 1.02), None, 40, "steel", wear=0.8)
    for i in range(16):
        g = math.tau * i / 16
        d.beam((0.60 * math.cos(g), 1.94 + 0.60 * math.sin(g), 1.55), (1.10 * math.cos(g), 1.94 + 1.10 * math.sin(g), 1.47), 0.05, 0.05, "painted", "graphite")
    b.grease((0, 1.78, 3.4), 0.5)
    m.breaks = [["Part_Magnet", "MagTopDisc", 1.4], ["Part_Frame", "MagTrapperBody", 1.0], ["Part_WheelL", "WheelL", 0.4], ["Part_WheelR", "WheelR", 0.4]]
    m.rolling, m.tools = ["Part_Magnet", "Part_WheelL", "Part_WheelR"], ["Part_Magnet"]
    m.pose("rest")
    m.pose("notice", MagTrapperBody=((0, 0, 0), (4, 0, 0)), MagStack=((0, 0, 0.10), (8, 0, 0)))
    m.pose("windup", MagTrapperBody=((0, -0.15, 0), (13, 0, 0)), MagStack=((0, -0.05, 0.42), (-13, 0, 0)), MagTopDisc=((0, 0, 0.45), (0, 0, 60)))
    m.pose("strike", MagTrapperBody=((0, 0.12, -0.03), (-8, 0, 0)), MagStack=((0, 0, -0.85), (8, 0, 0)), MagTopDisc=((0, 0, 0), (0, 0, 60)))
    m.pose("spent", MagTrapperBody=((0, 0.06, -0.02), (-9, 0, 0)), MagStack=((0, 0, -0.78), (9, 0, 0)), MagTopDisc=((0, 0, 0), (0, 0, 60)))
    m.pose("work", MagStack=((0, 0, -0.35), (0, 6, 0)))
    m.pose("off", MagTrapperBody=((0, 0, -0.03), (-9, 0, 0)), MagStack=((0, 0, -0.80), (9, 0, 0)))
    return m


def _heap(slope, hull):
    """The string on the ground: its first length comes down by slope from a hull tipped by hull, the others lie flat, turned to and fro."""
    down = Matrix.Rotation(math.radians(slope), 3, "X")
    moves, was = {"Boom": ((0, 0, 0), (hull - slope, 0, 0))}, 0
    for name, way, slip in (("Link2", 36, 0), ("Link3", -42, 0.1), ("Link4", -88, 0), ("Link5", -130, 0)):
        turn = Matrix.Rotation(math.radians(way - was), 3, "Z")
        turn = down @ turn if name == "Link2" else turn
        # Where two of them fold sharply the rope between them is drawn out, or they would stick in each other.
        moves[name] = ((0, slip, 0), tuple(math.degrees(a) for a in turn.to_euler()))
        was = way
    return moves


def boom_tender():
    """The river boom: five barrel floats on a spar. Stands it up and drops it into the lane in front."""
    m = Machine("boom_tender")
    t = m.part("TenderTracks", (0, 0, 0.3))
    for s in (-1, 1):
        track = [(-1.30, 0.16), (-1.10, 0.0), (0.98, 0.0), (1.25, 0.20), (1.25, 0.46), (1.02, 0.62), (-1.10, 0.62), (-1.30, 0.48)]
        t.plate(track, 0.30, Matrix(((0, 0, 1, s * 1.02), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "rubber", 0, 0.04)
        for i in range(4):
            t.disc((s * 1.18, -0.92 + 0.61 * i, 0.30), (1, 0, 0), 0.20, 0.08, 14, "cast")
        for y in (-0.85, 0.80):
            t.spring((s * 0.70, y, 0.30), (s * 0.70, y, 0.62), 0.10, 0.03, 3, 4, 6)
    t.beam((-1.0, -0.85, 0.30), (1.0, -0.85, 0.30), 0.16, 0.16, "cast")
    t.beam((-1.0, 0.80, 0.30), (1.0, 0.80, 0.30), 0.16, 0.16, "cast")
    # A steel work punt that rides on springs between its tracks.
    h = m.part("TenderHull", (0, 0, 0.5), "TenderTracks")
    side = [(-1.55, 0.30), (-1.30, 0.0), (1.05, 0.0), (1.62, 0.55), (1.62, 0.70), (-1.55, 0.70)]
    h.plate(side, 1.62, Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0.42), (0, 0, 0, 1))), "painted", "petrol", 0.05)
    h.box((1.80, 3.15, 0.09), (0, 0.02, 1.13), mat="timber", ch=0.02)
    # The old cream shows on the stern, for whoever has jumped over it.
    h.box((1.30, 0.05, 0.26), (0, -1.565, 0.92), mat="painted", paint="cream", ch=0.012)
    for s in (-1, 1):
        h.beam((s * 0.90, -1.6, 1.10), (s * 0.90, 1.66, 1.10), 0.12, 0.16, "cast")
        h.lathe([(0, 0), (0, 0.10), (0.18, 0.08), (0.22, 0.14), (0.28, 0.14), (0.28, 0)], (s * 0.74, -1.30, 1.16), None, 12, "cast")
    h.number((0.822, -0.35, 0.80), (1, 0, 0), 0.4)
    h.number((-0.822, -0.35, 0.80), (-1, 0, 0), 0.4)
    # The engine sits behind on the left, its pipe up beside the reel.
    h.box((0.52, 0.72, 0.52), (-0.52, 0.42, 1.44), mat="painted", paint="petrol", ch=0.03)
    h.lathe([(0, 0.07), (0.80, 0.07), (0.80, 0.10), (0.92, 0.10), (0.92, 0.055), (0.78, 0.05)], (-0.58, 0.42, 1.68), None, 12, "rust")
    m.socket("Exhaust", (-0.58, 0.42, 2.62), "TenderHull", (0, 0, 1))
    r = m.part("TenderReel", (0, -0.55, 1.78), "TenderHull")
    r.lathe([(0, 0), (0, 0.55), (0.06, 0.55), (0.06, 0.34), (0.74, 0.34), (0.74, 0.55), (0.8, 0.55), (0.8, 0)], (-0.4, -0.55, 1.78), (1, -0.55, 1.78), 24, "cast")
    r.lathe([(0, 0.42), (0.64, 0.42)], (-0.32, -0.55, 1.78), (1, -0.55, 1.78), 20, "rope", wear=0.3)
    r.rod((-0.60, -0.55, 1.78), (0.60, -0.55, 1.78), 0.09, 12, "steel")
    for s in (-1, 1):
        h.plate([(-0.46, 0), (0.46, 0), (0.14, 0.72), (-0.14, 0.72)], 0.08, Matrix(((0, 0, 1, s * 0.50), (1, 0, 0, -0.55), (0, 1, 0, 1.17), (0, 0, 0, 1))), "painted", "petrol")
    # The lamp stands beside the spar, never behind it.
    m.lamp("TenderHull", (0.60, 0.62, 2.62), (0, 1, -0.10), 1.35, (0.60, 0.40, 1.17))
    # The spar hinges low at the bow, so that it can lie on the ground.
    for s in (-1, 1):
        h.plate([(-0.26, 0), (0.30, 0), (0.18, 0.34), (-0.12, 0.34)], 0.08, Matrix(((0, 0, 1, s * 0.22), (1, 0, 0, 1.45), (0, 1, 0, 0.98), (0, 0, 0, 1))), "painted", "red_lead", edge=0.02)
    a = m.part("Boom", (0, TENDER_HINGE[0], TENDER_HINGE[1]), "TenderHull")
    hy, hz = TENDER_HINGE
    # Pulled tight by the reel it stands like a mast. Let go it is a chain of floats and lies as it falls.
    a.rod((0, hy - 0.45, hz), (0, TENDER_JOINTS[0], hz), 0.085, 10, "timber")
    links = [a]
    for i, (y, far) in enumerate(zip(TENDER_JOINTS, TENDER_JOINTS[1:] + (7.75,))):
        link = m.part("Link%d" % (i + 2), (0, y, hz), links[-1].name)
        link.disc((0, y, hz), (1, 0, 0), 0.13, 0.14, 12, "cast")
        link.rod((0, y, hz), (0, far, hz), 0.085, 10, "timber")
        links.append(link)
    a.disc((0, hy, hz), (1, 0, 0), 0.17, 0.34, 14, "cast")
    a.box((0.36, 0.34, 0.36), (0, hy - 0.42, hz), mat="cast", ch=0.04)
    links[-1].disc((0, 7.72, hz), (0, 1, 0), 0.13, 0.12, 12, "cast")
    # The floats lie where the game counts them, measured from the middle of the machine.
    for i, y in enumerate((2.07, 3.37, 4.67, 5.97, 7.27)):
        f = m.part("Float%d" % (i + 1), (0, y, hz), links[i].name)
        f.lathe([(-0.50, 0.10), (-0.50, 0.26), (-0.44, 0.36), (-0.24, 0.43), (0.24, 0.43), (0.44, 0.36), (0.50, 0.26), (0.50, 0.10)], (0, y, hz), (0, y + 1, hz), 18, "painted", "ochre" if i % 2 else "cream")
        for q in (-0.27, 0.27):
            f.lathe([(q - 0.035, 0.42), (q - 0.035, 0.455), (q + 0.035, 0.455), (q + 0.035, 0.42)], (0, y, hz), (0, y + 1, hz), 18, "rust")
    # The buoy at the tip, which it throws once two floats are gone.
    k = m.part("Buoy", (0, 8.12, hz), links[-1].name)
    k.lathe([(-0.36, 0.0), (-0.34, 0.16), (-0.20, 0.34), (0.0, 0.40), (0.20, 0.34), (0.34, 0.16), (0.36, 0.0)], (0, 8.12, hz), (0, 9.12, hz), 16, "painted", "red_lead", smooth=60)
    k.lathe([(-0.06, 0.38), (-0.06, 0.425), (0.06, 0.425), (0.06, 0.38)], (0, 8.12, hz), (0, 9.12, hz), 16, "painted", "cream")
    m.load, m.sprung, m.sway, m.spent = "Buoy", "TenderHull", 0.4, 3.0
    m.look.append(["load", "Buoy", 0.3])
    m.breaks = [["Part_Hull", "TenderTracks", 1.6], ["Part_Spar", "Boom", 0.8], ["Part_Reel", "TenderReel", 0.6]] + [["Part_Float%d" % (i + 1), "Float%d" % (i + 1), 0.3] for i in range(5)]
    m.rolling, m.tools = ["Part_Reel"] + ["Part_Float%d" % (i + 1) for i in range(5)], ["Part_Spar"]
    # Down in the lane: the first length slopes from the bow to the ground, the other floats lie on it.
    slope = math.degrees(math.asin((hz - 0.45) / (TENDER_JOINTS[0] - hy)))
    lying = {"Link2": ((0, 0, 0), (slope, 0, 0))}
    m.pose("rest", Boom=((0, 0, 0), (36, 0, 0)))
    m.pose("notice", Boom=((0, 0, 0), (46, 0, 0)), TenderHull=((0, 0, 0.02), (2, 0, 0)))
    m.pose("windup", TenderHull=((0, -0.06, 0.02), (6, 0, 0)), Boom=((0, 0, 0), (80, 0, 0)), TenderReel=((0, 0, 0), (-150, 0, 0)))
    for name in ("release", "strike"):
        m.pose(name, TenderHull=((0, 0.05, -0.02), (-3, 0, 0)), Boom=((0, 0, 0), (3 - slope, 0, 0)), **lying)
    # Nothing left in it: hull and lamp hang over the bow, and the floats lie in a heap as they fell, the last two
    # curled round to the side, so that the line is broken from everywhere, until the reel drags them all up again.
    pin = 0.48 + (hz - 0.5) * math.cos(math.radians(9)) - hy * math.sin(math.radians(9))
    m.pose("spent", TenderHull=((0, 0, -0.02), (-9, 0, 0)), Look=((0, 0, 0), (-28, 0, 12)), **_heap(math.degrees(math.asin((pin - 0.45) / (TENDER_JOINTS[0] - hy))), 9))
    m.pose("off", TenderHull=((0, 0, -0.05), (-2, 4, 0)), **_heap(slope, 2))
    m.pose("work", Boom=((0, 0, 0), (14, 0, 0)), TenderReel=((0, 0, 0), (120, 0, 0)))
    # A ball comes at it: down on its springs, the spar low in front like a barrier.
    m.pose("brace", TenderHull=((0, -0.10, -0.10), (-5, 0, 0)), Boom=((0, 0, 0), (13, 0, 0)))
    return m


# Forward and up, of the pin its spar turns on.
TENDER_HINGE = (1.45, 1.18)
# Where the string of floats bends, halfway between one float and the next.
TENDER_JOINTS = (2.72, 4.02, 5.32, 6.62)


# How far out in front of the winch its hook hangs.
HOOK_Y = 2.35


def hooker():
    """Mooring winch: one big drum and one big hook. Swings the hook back, lets it fly, reels you in."""
    m = Machine("hooker")
    b = m.part("HookerBody", (0, -0.2, 0.5))
    for s in (-1, 1):
        cheek = [(-1.15, 0.0), (1.05, 0.0), (0.75, 0.55), (0.32, 1.50), (-0.32, 1.50), (-0.85, 0.55)]
        b.plate(cheek, 0.10, Matrix(((0, 0, 1, s * 0.80), (1, 0, 0, -0.2), (0, 1, 0, 0.26), (0, 0, 0, 1))), "painted", "petrol", 0.03, holes=[circle(0.15, 14, (0.55, 0.30)), circle(0.15, 14, (-0.60, 0.30))], edge=0.03)
        b.beam((s * 0.80, -1.45, 0.24), (s * 0.80, 1.0, 0.24), 0.20, 0.16, "cast")
        b.disc((s * 0.90, -0.2, 1.32), (1, 0, 0), 0.24, 0.16, 16, "cast")
        b.box((0.42, 0.34, 0.18), (s * 0.86, -1.35, 0.09), mat="cast", ch=0.03)
        b.box((0.42, 0.34, 0.18), (s * 0.86, 0.95, 0.09), mat="cast", ch=0.03)
    b.beam((-0.8, 0.86, 0.42), (0.8, 0.86, 0.42), 0.14, 0.18, "cast")
    b.beam((-0.8, -1.30, 0.42), (0.8, -1.30, 0.42), 0.14, 0.18, "cast")
    d = m.part("HookerDrum", (0, -0.2, 1.32), "HookerBody")
    d.lathe([(0, 0), (0, 1.05), (0.03, 1.09), (0.09, 1.09), (0.12, 1.05), (0.12, 0.42), (1.18, 0.42), (1.18, 1.05), (1.21, 1.09), (1.27, 1.09), (1.30, 1.05), (1.30, 0)], (-0.65, -0.2, 1.32), (1, -0.2, 1.32), 34, "painted", "red_lead")
    d.rod((-0.78, -0.2, 1.32), (0.78, -0.2, 1.32), 0.13, 12, "steel")
    for s in (-1, 1):
        d.disc((s * 0.66, -0.2, 1.32), (1, 0, 0), 0.22, 0.06, 14, "cast")
    for i in range(3):
        d.lathe([(0.0, 0.41), (0.0, 0.62 + 0.09 * i), (0.02, 0.66 + 0.09 * i), (0.98 - 0.2 * i, 0.66 + 0.09 * i), (1.0 - 0.2 * i, 0.62 + 0.09 * i)], (-0.51 + 0.1 * i, -0.2, 1.32), (1, -0.2, 1.32), 30, "rope", wear=0.35)
    for s in (-1, 1):
        for i in range(6):
            g = math.tau * i / 6
            d.beam((s * 0.67, -0.2 + 0.25 * math.cos(g), 1.32 + 0.25 * math.sin(g)), (s * 0.67, -0.2 + 1.0 * math.cos(g), 1.32 + 1.0 * math.sin(g)), 0.10, 0.06, "painted", "red_lead", up=(1, 0, 0))
    # Davit: a swan of bent plate that carries the hook out in front.
    v = m.part("HookerDavit", (0, 0.62, 1.0), "HookerBody")
    for s in (-1, 1):
        v.tube([(s * 0.62, 0.62, 0.62), (s * 0.50, 0.98, 1.75), (s * 0.28, 1.45, 2.85), (s * 0.12, 2.10, 3.42)], 0.085, 10, "painted", "petrol", steps=5)
    v.disc((0, 2.14, 3.44), (1, 0, 0), 0.27, 0.14, 18, "cast")
    v.rod((-0.24, 2.14, 3.44), (0.24, 2.14, 3.44), 0.05, 8, "steel")
    v.tube([(0, 0.42, 1.95), (0, 1.15, 2.85), (0, 2.08, 3.72)], 0.04, 7, "rope", steps=1)
    # The lamp stands on a hoop over the drum, square to the frame, whatever the jib does.
    b.tube([(-0.80, -0.15, 1.72), (-0.80, -0.10, 2.35), (-0.45, -0.05, 2.62), (0.45, -0.05, 2.62), (0.80, -0.10, 2.35), (0.80, -0.15, 1.72)], 0.05, 8, "painted", "petrol", steps=4)
    m.lamp("HookerBody", (0, 0.10, 2.84), (0, 1, -0.3), 1.0, (0, -0.05, 2.62))
    b.number((0.852, -0.2, 0.90), (1, 0, 0), 0.4)
    b.number((-0.852, -0.2, 0.90), (-1, 0, 0), 0.4)
    k = m.part("HookerHarpoon", (0, HOOK_Y, 3.35), "HookerDavit")
    k.rod((0, HOOK_Y, 3.40), (0, HOOK_Y, 3.0), 0.05, 8, "rope")
    k.box((0.44, 0.30, 0.42), (0, HOOK_Y, 2.86), mat="painted", paint="ochre", ch=0.05)
    k.disc((0, HOOK_Y, 2.90), (0, 1, 0), 0.21, 0.40, 16, "cast")
    k.rod((0, HOOK_Y, 2.70), (0, HOOK_Y, 2.34), 0.10, 12, "steel")
    # The hook itself: a forged C, thick at the belly. It lies square to the front, where the player is.
    pts = [Vector((0, HOOK_Y, 2.40))]
    z0, rad = 1.66, 0.62
    for i in range(17):
        g = math.radians(92 - 262 * i / 16)
        pts.append(Vector((rad * math.cos(g), HOOK_Y, z0 + rad * math.sin(g))))
    n = len(pts) - 1
    k.tube(pts, [max(0.035, 0.10 + 0.13 * math.sin(math.pi * (i / n) ** 0.8)) for i in range(n)] + [0.035], 14, "steel", wear=0.35)
    d.grease((0, -0.2, 1.32), 0.5)
    v.grease((0, 2.14, 3.44), 0.45)
    m.breaks = [["Part_Drum", "HookerDrum", 1.3], ["Part_Frame", "HookerBody", 1.0], ["Part_Hook", "HookerHarpoon", 0.8], ["Part_Jib", "HookerDavit", 0.6]]
    m.rolling, m.tools = ["Part_Drum"], ["Part_Hook"]
    # It holds the hook out to one side while it waits. Swinging it to the middle is the aim.
    m.pose("rest", HookerDavit=((0, 0, 0), (0, 0, -44)), HookerHarpoon=((0, 0, 0), (0, 0, 44)))
    m.pose("notice", HookerDavit=((0, 0, 0), (6, 0, -30)), HookerHarpoon=((0, 0, 0), (-6, 0, 30)))
    m.pose("windup", HookerBody=((0, -0.12, 0), (8, 0, 0)), HookerDavit=((0, 0, 0), (34, 0, 0)), HookerDrum=((0, 0, 0), (170, 0, 0)), HookerHarpoon=((0, 0, 0), (-62, 0, 0)))
    m.pose("strike", HookerBody=((0, 0.15, 0), (-7, 0, 0)), HookerDavit=((0, 0, 0), (-24, 0, 0)), HookerDrum=((0, 0, 0), (-60, 0, 0)), HookerHarpoon=((0, 0, 0), (75, 0, 0)))
    m.pose("spent", HookerBody=((0, 0.05, 0), (-5, 0, 0)), HookerDavit=((0, 0, 0), (-20, 0, 0)), HookerDrum=((0, 0, 0), (-60, 0, 0)), HookerHarpoon=((0, 0, 0), (22, 0, 0)))
    m.pose("work", HookerDavit=((0, 0, 0), (0, 0, -44)), HookerDrum=((0, 0, 0), (60, 0, 0)), HookerHarpoon=((0, 0, -0.4), (0, 14, 44)))
    m.pose("off", HookerBody=((0, 0, 0), (-3, 0, 0)), HookerDavit=((0, 0, 0), (-16, 0, -30)), HookerHarpoon=((0, 0, 0), (16, 0, 30)))
    return m


def ramp_flipper():
    """Tide flap: a gate leaf carried on the back of its own ram cart. Lays it down and kicks it up."""
    m = Machine("ramp_flipper")
    b = m.part("RampBody", (0, 0, 0.5))
    b.box((1.7, 2.0, 0.28), (0, 0, 0.56), mat="painted", paint="petrol", ch=0.04)
    b.box((1.2, 0.8, 0.62), (0, 0.42, 0.98), mat="painted", paint="petrol", ch=0.05)
    b.lathe([(0, 0), (0, 0.30), (0.06, 0.34), (1.24, 0.34), (1.30, 0.30), (1.30, 0)], (-0.65, -0.45, 0.98), (1, -0.45, 0.98), 20, "rust")
    for y in (-0.9, 0.9):
        b.beam((-1.0, y, 0.42), (1.0, y, 0.42), 0.12, 0.14, "cast")
    wheels(m, {"WheelFL": (-1.06, 0.72, 0.38), "WheelFR": (1.06, 0.72, 0.38), "WheelRL": (-1.06, -0.72, 0.38), "WheelRR": (1.06, -0.72, 0.38)},
           "RampBody", 0.38, 0.20, spokes=6, hub=0.10, rim=0.09, segs=20)
    m.lamp("RampBody", (0, 1.10, 1.66), (0, 1, -0.45), 1.0, (0, 0.72, 1.25))
    b.number((0.612, 0.42, 0.98), (1, 0, 0), 0.4)
    b.number((-0.612, 0.42, 0.98), (-1, 0, 0), 0.4)
    # Two rams stand under the leaf.
    rr = m.part("RampRams", (0, 0.1, 0.8), "RampBody")
    for s in (-1, 1):
        rr.rod((s * 0.72, 0.55, 0.72), (s * 0.72, -0.10, 1.42), 0.13, 14, "painted", "red_lead", ch=0.02)
        rr.rod((s * 0.72, -0.10, 1.42), (s * 0.72, -0.62, 1.98), 0.07, 12, "steel")
    # The leaf: a cast tide flap, ribbed on the back, hinged at the tail.
    p = m.part("RampPlate", (0, -1.05, 0.95), "RampBody")
    lean = mat4((0, -1.05, 0.95), (62, 0, 0))
    with p.on(lean):
        out = [(-1.35, 0.0), (1.35, 0.0), (1.80, 0.55), (1.80, 2.45), (1.30, 3.05), (-1.30, 3.05), (-1.80, 2.45), (-1.80, 0.55)]
        p.plate(out, 0.12, None, "cast", 0, 0.04, edge=0.10)
        for x in (-1.15, -0.4, 0.4, 1.15):
            p.box((0.10, 2.72, 0.22), (x, 1.52, -0.14), mat="cast", ch=0.03)
        for y in (0.45, 1.35, 2.3):
            p.box((3.1, 0.11, 0.26), (0, y, -0.15), mat="cast", ch=0.03)
        p.rod((-1.45, 0, 0), (1.45, 0, 0), 0.12, 14, "steel")
        p.plate([(-1.62, 0.62), (1.62, 0.62), (1.62, 2.38), (1.18, 2.88), (-1.18, 2.88), (-1.62, 2.38)], 0.03, Matrix.Translation((0, 0, 0.075)), "steel", 0, 0.01)
        for i in range(9):
            p.rivets([(-1.5 + 0.375 * i, 0.30, 0.06), (-1.2 + 0.3 * i, 2.97, 0.06)], (0, 0, 1), 0.035, "cast")
    b.grease((0, -1.0, 0.95), 0.7)
    m.breaks = [["Part_Flap", "RampPlate", 1.4], ["Part_Cart", "RampBody", 1.0], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Flap"]
    m.pose("rest")
    m.pose("notice", RampBody=((0, 0, 0.04), (3, 0, 0)), RampPlate=((0, 0, 0), (7, 0, 0)))
    m.pose("windup", RampBody=((0, -0.1, -0.08), (-9, 0, 0)), RampPlate=((0, 0, 0), (-48, 0, 0)), RampRams=((0, 0.1, -0.35), (0, 0, 0)))
    m.pose("strike", RampBody=((0, 0, 0.10), (9, 0, 0)), RampPlate=((0, 0, 0), (52, 0, 0)), RampRams=((0, 0, 0.3), (0, 0, 0)))
    m.pose("spent", RampBody=((0, 0, 0), (3, 0, 0)), RampPlate=((0, 0, 0), (34, 0, 0)), RampRams=((0, 0, 0.2), (0, 0, 0)))
    m.pose("work", RampPlate=((0, 0, 0), (-14, 0, 0)))
    m.pose("off", RampBody=((0, 0, -0.03), (0, 0, 0)), RampPlate=((0, 0, 0), (26, 0, 0)))
    return m


def plated_brute():
    """Stoplog setter: a gantry with two drop weights, and the stoplogs it never got to set for armour."""
    m = Machine("plated_brute")
    b = m.part("BruteBody", (0, 0, 0.6))
    for s in (-1, 1):
        for y in (-0.52, 0.52):
            b.beam((s * 1.62, y, 0.30), (s * 1.62, y, 3.55), 0.16, 0.20, "painted", "petrol")
        for i in range(4):
            z = 0.55 + 0.75 * i
            b.beam((s * 1.62, -0.48, z), (s * 1.62, 0.48, z + 0.70), 0.07, 0.07, "painted", "petrol", up=(1, 0, 0))
        b.box((0.52, 1.75, 0.34), (s * 1.62, 0, 0.24), mat="cast", ch=0.06)
        b.box((0.30, 1.30, 0.24), (s * 1.62, 0, 3.62), mat="cast", ch=0.04)
    b.beam((-1.75, -0.30, 3.60), (1.75, -0.30, 3.60), 0.26, 0.38, "painted", "petrol")
    b.beam((-1.75, 0.30, 3.60), (1.75, 0.30, 3.60), 0.26, 0.38, "painted", "petrol")
    b.lathe([(0, 0), (0, 0.34), (0.07, 0.34), (0.07, 0.22), (1.33, 0.22), (1.33, 0.34), (1.4, 0.34), (1.4, 0)], (-0.7, 0, 4.02), (1, 0, 4.02), 14, "cast")
    # Boiler between the legs.
    b.lathe([(0, 0), (0, 0.55), (0.06, 0.62), (1.50, 0.62), (1.62, 0.52), (1.78, 0.28), (1.80, 0)], (0, -0.42, 0.55), None, 20, "rust")
    for z in (0.75, 1.35, 1.95):
        b.lathe([(-0.04, 0.622), (-0.04, 0.655), (0.04, 0.655), (0.04, 0.622)], (0, -0.42, z), None, 20, "painted", "petrol")
    b.beam((-1.6, -0.42, 0.62), (1.6, -0.42, 0.62), 0.24, 0.20, "cast")
    b.beam((-1.6, 0.42, 0.62), (1.6, 0.42, 0.62), 0.18, 0.18, "cast")
    for s in (-1, 1):
        # The rack the stoplogs ride in: two arms out in front, two posts.
        b.beam((s * 0.86, 0.36, 0.60), (s * 0.86, 1.06, 0.60), 0.16, 0.14, "cast")
        b.beam((s * 0.86, 0.83, 0.53), (s * 0.86, 0.83, 2.36), 0.12, 0.14, "cast")
    b.lathe([(0, 0.10), (0.9, 0.10), (0.9, 0.14), (1.0, 0.14), (1.0, 0.08)], (0.0, -0.55, 2.3), None, 12, "rust")
    # The soft side, bare once the stoplogs are gone: the fire door, its pipes and its gauge.
    b.disc((0, 0.24, 1.18), (0, 1, 0), 0.44, 0.10, 24, "cast")
    b.disc((0, 0.32, 1.18), (0, 1, 0), 0.34, 0.07, 24, "steel")
    b.box((0.72, 0.05, 0.09), (0, 0.38, 1.18), mat="cast", ch=0.015)
    b.tube([(-0.12, 0.44, 1.18), (0, 0.44, 1.30), (0.12, 0.44, 1.18), (0, 0.44, 1.06)], 0.022, 6, "steel", steps=2, close=True)
    for z in (0.98, 1.38):
        b.box((0.20, 0.09, 0.10), (-0.44, 0.29, z), mat="cast", ch=0.02)
    for s in (-1, 1):
        b.tube([(s * 0.56, 0.20, 0.70), (s * 0.60, 0.30, 1.00), (s * 0.60, 0.30, 1.85), (s * 0.34, 0.16, 2.12), (s * 0.20, -0.10, 2.22)], 0.055, 7, "brass", steps=2)
        b.lathe([(-0.05, 0), (-0.05, 0.095), (0.05, 0.095), (0.05, 0)], (s * 0.60, 0.30, 1.45), None, 10, "brass")
    b.disc((0, 0.24, 1.86), (0, 1, 0), 0.17, 0.09, 18, "brass")
    b.disc((0, 0.295, 1.86), (0, 1, 0), 0.14, 0.02, 18, "enamel", "cream")
    b.box((0.02, 0.015, 0.12), (0.03, 0.312, 1.89), (0, 35, 0), "painted", "graphite", ch=0.003)
    m.lamp("BruteBody", (0, 0.62, 3.98), (0, 1, -0.5), 1.35, (0, 0.40, 3.7))
    b.number((-0.95, 0.432, 3.60), (0, 1, 0), 0.30)
    b.number((0.95, -0.432, 3.60), (0, -1, 0), 0.30)
    # The tools: two cast weights in the guides.
    for s, name in ((-1, "SlamPadLeft"), (1, "SlamPadRight")):
        p = m.part(name, (s * 1.62, 0, 1.4), "BruteBody")
        p.box((0.98, 1.02, 1.05), (s * 1.62, 0, 1.20), mat="cast", ch=0.09, inset=0.10)
        p.box((1.08, 1.12, 0.22), (s * 1.62, 0, 0.66), mat="steel", ch=0.05)
        p.tube([(s * 1.62, -0.16, 1.70), (s * 1.62, -0.16, 1.95), (s * 1.62, 0.16, 1.95), (s * 1.62, 0.16, 1.70)], 0.055, 8, "steel", steps=3)
        # A stamp's rod: it slides up through the head of the gantry, and stands over it when the weight is drawn.
        p.rod((s * 1.62, 0, 1.6), (s * 1.62, 0, 3.86), 0.075, 10, "steel")
        p.lathe([(0, 0), (0, 0.17), (0.05, 0.20), (0.17, 0.20), (0.22, 0.15), (0.22, 0)], (s * 1.62, 0, 3.80), None, 14, "cast")
    # Stoplogs across the front, and the face the crew gave them: sight ports, a jaw that stands out, log hooks for tusks.
    for i, (z, tall, out) in enumerate(((0.93, 0.54, 0.12), (1.50, 0.52, 0.0), (2.12, 0.64, 0.05))):
        g = m.part("BrutePlate%d" % (i + 1), (0, 0.98, z), "BruteBody")
        y = 1.0 + out
        g.box((2.42, 0.20 + out, tall), (0, y - out * 0.5, z), mat="timber", ch=0.045)
        for s in (-1, 1):
            g.box((0.18, 0.27 + out, tall + 0.02), (s * 1.09, y - out * 0.5, z), mat="rust", ch=0.03)
            for d in (-0.15, 0.15):
                g.nut((s * 1.09, y + 0.135, z + d), (0, 1, 0), 0.045, 0.04)
        if i == 0:
            for k in range(6):
                g.box((0.20, 0.11, 0.26), (-0.70 + 0.28 * k, y + 0.12, z + 0.17), mat="steel", ch=0.03)
            for s in (-1, 1):
                g.tube([(s * 1.02, y + 0.06, z - 0.16), (s * 1.06, y + 0.34, z - 0.12), (s * 1.10, y + 0.42, z + 0.16), (s * 1.06, y + 0.36, z + 0.56)], 0.085, 8, "steel", steps=3)
        elif i == 1:
            # The ring they are lifted by.
            g.box((0.26, 0.07, 0.24), (0, y + 0.12, z), mat="cast", ch=0.03)
            g.tube([(-0.17, y + 0.20, z - 0.03), (-0.15, y + 0.20, z - 0.24), (0.15, y + 0.20, z - 0.24), (0.17, y + 0.20, z - 0.03), (0, y + 0.20, z + 0.05)], 0.032, 7, "steel", steps=3, close=True)
        else:
            for s in (-1, 1):
                c = (s * 0.54, y, z - 0.03)
                g.lathe([(0.08, 0.19), (0.08, 0.27), (0.17, 0.27), (0.20, 0.24), (0.20, 0.19), (0.11, 0.17), (0.11, 0)], c, (c[0], c[1] + 1, c[2]), 16, "steel")
                g.disc((c[0], y + 0.115, c[2]), (0, 1, 0), 0.185, 0.02, 18, "rubber")
                # Brows.
                g.box((0.76, 0.24, 0.14), (s * 0.53, y + 0.16, z + 0.28), (0, s * -14, 0), "cast", ch=0.03)
    m.socket("Exhaust", (0, -0.55, 3.32), "BruteBody", (0, 0, 1))
    m.socket("PlateMark", (0, 1.46, 1.62), "BrutePlate2")
    # Two steel clamps hold all three, so they go together. The game lights them: they say whether a hit would break them loose.
    f = m.part("BruteFrame", (0, 0.98, 1.50), "BrutePlate2")
    for s in (-1, 1):
        f.beam((s * 1.27, 1.06, 0.56), (s * 1.27, 1.06, 2.55), 0.10, 0.16, "steel", up=(0, 1, 0))
        for z in (0.60, 2.51):
            f.beam((s * 1.24, 1.06, z), (s * 0.98, 1.06, z), 0.16, 0.08, "steel")
    m.breaks = [["Part_WeightL", "SlamPadLeft", 1.4], ["Part_WeightR", "SlamPadRight", 1.4], ["Part_Gantry", "BruteBody", 1.6], ["Part_Frame", "BruteFrame", 0.4], ["Part_LogA", "BrutePlate1", 0.5], ["Part_LogB", "BrutePlate2", 0.5], ["Part_LogC", "BrutePlate3", 0.5]]
    m.rolling, m.tools = [], ["Part_Frame", "Part_LogA", "Part_LogB", "Part_LogC"]
    def stand(name, body, turn, left, right, brow=0):
        m.pose(name, BruteBody=(body, turn), SlamPadLeft=((0, 0, left), (0, 0, 0)), SlamPadRight=((0, 0, right), (0, 0, 0)), BrutePlate3=((0, 0, 0), (brow, 0, 0)))
    m.pose("rest")
    stand("notice", (0, 0, 0), (3, 0, 0), 0.35, 0, 5)
    # Slam: both weights drawn, both rods stand over it.
    stand("windup", (0, -0.10, 0.12), (11, 0, 0), 1.95, 1.95, -8)
    stand("strike", (0, 0.10, 0.02), (-9, 0, 0), -0.45, -0.45, -8)
    stand("spent", (0, 0.04, -0.02), (-6, 0, 0), -0.45, -0.45, 6)
    # Charge: head down, up on its toes, and the weights swung out from the gantry like a bull's shoulders.
    def shoulders(name, body, turn, swing):
        far, up = 2.6 * math.sin(math.radians(swing)), 2.6 * (1 - math.cos(math.radians(swing))) - 0.40
        m.pose(name, BruteBody=(body, turn), SlamPadLeft=((-far, 0, up), (0, swing, 0)), SlamPadRight=((far, 0, up), (0, -swing, 0)), BrutePlate3=((0, 0, 0), (-12, 0, 0)))
    shoulders("charge", (0, 0.12, 0.20), (-19, 0, 0), 20)
    shoulders("rush", (0, 0.20, 0.27), (-24, 0, 0), 9)
    # Hurl: one weight drawn, and it leans away from it.
    stand("hurl", (0.18, -0.05, 0.26), (4, 10, 0), 1.95, -0.40, -8)
    stand("hurled", (-0.10, 0.10, 0.12), (-6, -5, 0), -0.45, -0.40, 0)
    stand("work", (0, 0, 0), (0, 0, 0), 0.6, 0)
    stand("off", (0, 0, -0.10), (-3, 0, 2), -0.45, -0.45, 8)
    # Drawn at its real size, then brought to the body the ball hits: 3.1 m wide, its middle a little ahead of its feet.
    m.fit(0.72, 0.28)
    return m


def foreman():
    """The works clock and its whistle. Winds up steam and blows the crew into step."""
    m = Machine("foreman")
    b = m.part("ForemanBody", (0, 0, 0.5))
    b.box((1.45, 1.25, 0.24), (0, 0, 0.62), mat="cast", ch=0.05)
    b.box((1.10, 0.90, 1.60), (0, 0, 1.52), mat="painted", paint="petrol", ch=0.05)
    b.box((1.24, 1.04, 0.12), (0, 0, 2.36), mat="painted", paint="petrol", ch=0.04)
    # Card racks: the crew's shift cards, still sorted.
    for s in (-1, 1):
        for r in range(4):
            for c in range(4):
                b.box((0.03, 0.15, 0.24), (s * 0.565, -0.29 + 0.19 * c, 1.0 + 0.33 * r), mat="enamel", paint="cream", ch=0.006)
    b.lathe([(0, 0.20), (0.10, 0.15), (0.12, 0.12), (1.00, 0.10), (1.02, 0.16), (1.12, 0.16)], (0, 0, 2.42), None, 16, "cast")
    wheels(m, {"WheelFL": (-0.80, 0.45, 0.32), "WheelFR": (0.80, 0.45, 0.32), "WheelRL": (-0.80, -0.45, 0.32), "WheelRR": (0.80, -0.45, 0.32)},
           "ForemanBody", 0.32, 0.14, spokes=6, hub=0.08, rim=0.07, segs=18)
    k = m.part("ForemanClock", (0, 0, 3.4), "ForemanBody")
    k.lathe([(-0.30, 0), (-0.30, 1.02), (-0.24, 1.10), (0.24, 1.10), (0.30, 1.02), (0.30, 0.94), (0.22, 0.90), (0.22, 0)], (0, 0, 4.45), (0, 1, 4.45), 40, "cast")
    k.lathe([(0.225, 0.90), (0.235, 0.0)], (0, 0, 4.45), (0, 1, 4.45), 40, "enamel", "cream", wear=0.1)
    for i in range(12):
        g = math.tau * i / 12
        with k.on(Matrix.Translation((0, 0.245, 4.45)) @ Matrix.Rotation(g, 4, "Y")):
            k.box((0.05 if i % 3 else 0.09, 0.02, 0.20), (0, 0, 0.74), mat="painted", paint="graphite", ch=0.004)
    h = m.part("ForemanHand", (0, 0.28, 4.45), "ForemanClock")
    h.plate([(-0.05, -0.18), (0.05, -0.18), (0.035, 0.66), (0.0, 0.78), (-0.035, 0.66)], 0.03, Matrix(((1, 0, 0, 0), (0, 0, 1, 0.28), (0, 1, 0, 4.45), (0, 0, 0, 1))), "painted", "graphite", 0.006, edge=0.006)
    h.disc((0, 0.29, 4.45), (0, 1, 0), 0.08, 0.05, 12, "brass")
    # The whistle: a brass bell over a cup, big as a bucket.
    w = m.part("ForemanHorn", (0, 0, 5.5), "ForemanClock")
    w.lathe([(0, 0.11), (0.26, 0.11), (0.28, 0.20), (0.38, 0.30), (0.44, 0.31), (0.46, 0.26), (0.40, 0.10)], (0, 0, 5.48), None, 20, "brass")
    w.lathe([(0, 0.25), (0.0, 0.31), (0.80, 0.31), (0.92, 0.27), (1.02, 0.14), (1.06, 0.06), (1.16, 0.05), (1.18, 0)], (0, 0, 6.06), None, 22, "brass")
    w.rod((0, 0, 5.5), (0, 0, 6.9), 0.05, 8, "steel")
    w.disc((0, 0, 5.6), (0, 0, 1), 0.13, 0.06, 12, "brass")
    w.disc((0, 0, 6.5), (0, 0, 1), 0.31, 0.05, 14, "brass")
    w.beam((0, 0, 5.62), (0.62, 0, 5.78), 0.05, 0.05, "steel")
    b.tube([(0.35, -0.42, 2.4), (0.55, -0.52, 3.2), (1.22, -0.30, 4.4), (0.50, -0.15, 5.62), (0.1, 0, 5.62)], 0.05, 8, "brass", steps=6)
    m.lamp("ForemanBody", (0, 0.62, 2.72), (0, 1, -0.4), 1.0, (0, 0.38, 2.42))
    b.number((0, 0.452, 1.75), (0, 1, 0), 0.5)
    m.socket("ClockFace", (0, 0.28, 4.45), "ForemanClock")
    m.socket("HornMouth", (0, 0.1, 6.0), "ForemanHorn")
    m.breaks = [["Part_Clock", "ForemanClock", 1.0], ["Part_Case", "ForemanBody", 1.3], ["Part_Whistle", "ForemanHorn", 0.6], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_Clock", "Part_WheelL", "Part_WheelR"], ["Part_Whistle"]
    m.pose("rest")
    m.pose("notice", ForemanClock=((0, 0, 0.08), (0, 0, 12)), ForemanHand=((0, 0, 0), (0, 30, 0)))
    m.pose("windup", ForemanBody=((0, 0, -0.06), (7, 0, 0)), ForemanClock=((0, 0, -0.16), (10, 0, 0)), ForemanHand=((0, 0, 0), (0, 175, 0)), ForemanHorn=((0, 0, -0.14), (0, 0, 0)))
    m.pose("strike", ForemanBody=((0, 0, 0.05), (-5, 0, 0)), ForemanClock=((0, 0, 0.14), (-10, 0, 0)), ForemanHand=((0, 0, 0), (0, 178, 0)), ForemanHorn=((0, 0, 0.22), (0, 0, 0)))
    m.pose("spent", ForemanClock=((0, 0, -0.05), (-13, 0, 6)), ForemanHand=((0, 0, 0), (0, 178, 0)))
    m.pose("work", ForemanClock=((0, 0, 0), (0, 0, -18)))
    m.pose("off", ForemanBody=((0, 0, -0.04), (0, 0, 0)), ForemanClock=((0, 0, -0.10), (-16, 0, 9)), ForemanHand=((0, 0, 0), (0, 178, 0)))
    return m


def dispatcher():
    """Water crane and signal cabin: a swan-neck pipe that drops canisters where the cabin says."""
    m = Machine("dispatcher")
    b = m.part("DispatcherBody", (0, 0, 0.4))
    b.box((2.5, 2.1, 0.16), (0, 0, 0.10), mat="cast", ch=0.04)
    b.box((2.05, 1.65, 1.25), (0, 0, 0.80), mat="timber", ch=0.03)
    for x in (-1.0, 1.0):
        for y in (-0.80, 0.80):
            b.beam((x, y, 0.18), (x, y, 1.45), 0.12, 0.12, "painted", "petrol")
    # A hipped tin roof.
    e, t, z0, z1 = (1.45, 1.25), (0.55, 0.28), 1.44, 2.02
    low = [(-e[0], -e[1], z0), (e[0], -e[1], z0), (e[0], e[1], z0), (-e[0], e[1], z0)]
    top = [(-t[0], -t[1], z1), (t[0], -t[1], z1), (t[0], t[1], z1), (-t[0], t[1], z1)]
    for i in range(4):
        j = (i + 1) % 4
        b.face([low[i], low[j], top[j], top[i]], "painted", "petrol", [1, 1, 0.2, 0.2])
        b.beam(low[i], low[j], 0.09, 0.09, "painted", "petrol")
    b.face(top, "painted", "petrol")
    b.face(list(reversed(low)), "timber")
    for x in (-0.55, 0.0, 0.55):
        b.box((0.42, 0.04, 0.46), (x, 0.84, 1.02), mat="glass", paint="graphite", ch=0.01)
        b.box((0.05, 0.08, 0.54), (x + 0.275, 0.85, 1.02), mat="painted", paint="cream", ch=0.01)
    # The tool: the swan neck.
    k = m.part("DispatcherNeck", (0, -0.15, 1.9), "DispatcherBody")
    k.lathe([(0, 0.34), (0.10, 0.34), (0.14, 0.24), (0.30, 0.24)], (0, -0.15, 1.95), None, 18, "cast")
    path = [(0, -0.15, 2.1), (0, -0.15, 3.3), (0, 0.05, 4.05), (0, 0.75, 4.55), (0, 1.65, 4.50), (0, 2.35, 3.95), (0, 2.52, 3.2)]
    k.tube(path, 0.21, 16, "painted", "petrol", steps=6)
    for p, q in ((Vector((0, -0.15, 2.9)), Vector((0, 0, 1))), (Vector((0, 0.75, 4.55)), Vector((0, 1, 0.15))), (Vector((0, 2.52, 3.25)), Vector((0, 0.15, -1)))):
        k.disc(p, q, 0.31, 0.10, 18, "cast", bore=0.18)
    k.beam((0, -0.15, 3.1), (0, 1.5, 4.36), 0.07, 0.07, "steel", up=(1, 0, 0))
    n = m.part("DispatcherMouth", (0, 2.54, 3.2), "DispatcherNeck")
    n.lathe([(0, 0.24), (0.14, 0.26), (0.28, 0.24), (0.42, 0.29), (0.56, 0.27), (0.72, 0.34), (0.90, 0.44), (0.92, 0.42), (0.74, 0.31)], (0, 2.54, 3.2), (0, 2.6, -1), 18, "canvas", smooth=60)
    n.disc((0, 2.57, 2.30), (0, 0.02, -1), 0.46, 0.06, 20, "brass", bore=0.40)
    m.lamp("DispatcherBody", (0, 0.52, 2.48), (0, 1, -0.4), 1.35, (0, 0.24, 2.0))
    b.number((1.032, 0, 0.85), (1, 0, 0), 0.6)
    b.number((-1.032, 0, 0.85), (-1, 0, 0), 0.6)
    r = m.part("DispatcherRadar", (0.85, -0.55, 2.0), "DispatcherBody")
    r.rod((0.85, -0.55, 1.7), (0.85, -0.55, 3.0), 0.045, 8, "steel")
    r.plate([(0, -0.12), (0.95, -0.16), (0.82, 0.0), (0.95, 0.16), (0, 0.12)], 0.03, Matrix(((1, 0, 0, 0.85), (0, 0, 1, -0.55), (0, 1, 0, 2.9), (0, 0, 0, 1))), "enamel", "ochre", 0.008)
    m.socket("drop_mouth", (0, 2.58, 2.28), "DispatcherMouth")
    m.socket("Beacon", (0, 0.52, 2.48), "DispatcherBody")
    m.breaks = [["Part_Neck", "DispatcherNeck", 1.0], ["Part_Cabin", "DispatcherBody", 1.6], ["Part_Signal", "DispatcherRadar", 0.4]]
    m.rolling, m.tools = [], ["Part_Neck"]
    m.pose("rest")
    m.pose("notice", DispatcherNeck=((0, 0, 0), (0, 0, 14)), DispatcherRadar=((0, 0, 0), (0, -40, 0)))
    m.pose("windup", DispatcherNeck=((0, 0, 0.1), (17, 0, 0)), DispatcherMouth=((0, 0, 0), (34, 0, 0)), DispatcherRadar=((0, 0, 0), (0, -48, 0)))
    m.pose("strike", DispatcherNeck=((0, 0, -0.12), (-13, 0, 0)), DispatcherMouth=((0, 0, -0.1), (-22, 0, 0)))
    m.pose("spent", DispatcherNeck=((0, 0, -0.05), (-9, 0, 0)), DispatcherMouth=((0, 0, 0), (-8, 0, 0)), DispatcherRadar=((0, 0, 0), (0, 42, 0)))
    m.pose("work", DispatcherNeck=((0, 0, 0), (0, 0, -24)))
    m.pose("off", DispatcherNeck=((0, 0, 0), (-6, 0, 30)), DispatcherMouth=((0, 0, -0.1), (-10, 0, 0)), DispatcherRadar=((0, 0, 0), (0, 50, 0)))
    return m


ALL = {f.__name__: f for f in (chaser, lobber, mag_trapper, boom_tender, hooker, ramp_flipper, plated_brute, foreman, dispatcher)}
