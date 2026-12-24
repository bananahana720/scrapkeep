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
    # Two stanchions from the barrel's end ring: the vane of the lamp swings between them.
    m.crest("ChaserBody", (0, -1.20, 2.95), [[(s * 0.34, -1.11, 1.50), (s * 0.26, -1.18, 2.0), (s * 0.20, -1.20, 2.90)] for s in (-1, 1)])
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
    m.crest("LobberBody", (0, -1.15, 2.55), [w for s in (-1, 1) for w in ([(s * 0.30, -0.86, 2.34), (s * 0.20, -1.00, 2.50)], [(s * 0.30, -0.97, 1.72), (s * 0.20, -1.34, 2.48)])])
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
    # Ballast counterweight with a cream rear stripe and brass switch box so the back reads at 30 m.
    b.box((1.45, 0.62, 0.78), (0, -1.35, 0.78), mat="cast", ch=0.07)
    b.box((1.50, 0.08, 0.26), (0, -1.67, 0.98), mat="painted", paint="cream", ch=0.015)
    b.number((0, -1.672, 0.62), (0, -1, 0), 0.34)
    b.box((0.36, 0.24, 0.34), (0.48, -1.35, 1.32), mat="brass", ch=0.025)
    b.lathe([(0, 0.0), (0, 0.42), (0.07, 0.42), (0.07, 0.27), (0.83, 0.27), (0.83, 0.42), (0.9, 0.42), (0.9, 0)], (-0.45, -0.62, 1.0), (1, -0.62, 1.0), 22, "painted", "graphite")
    b.lathe([(0, 0.36), (0.72, 0.36)], (-0.36, -0.62, 1.0), (1, -0.62, 1.0), 22, "brass", wear=0.4)
    wheels(m, {"WheelL": (-1.05, 0.35, 0.52), "WheelR": (1.05, 0.35, 0.52)}, "MagTrapperBody", 0.52, 0.18, spokes=8, hub=0.12, rim=0.09, segs=22)
    # Jib over the front.
    b.rod((-0.30, -0.33, 2.97), (0.30, -0.33, 2.97), 0.10, 12, "cast")
    b.beam((0, -0.72, 2.86), (0, 1.75, 3.42), 0.20, 0.30, "painted", "petrol")
    b.beam((0, -0.36, 2.2), (0, 0.95, 3.14), 0.12, 0.14, "painted", "graphite")
    b.disc((0, 1.78, 3.40), (1, 0, 0), 0.24, 0.12, 18, "cast")
    for s in (-1, 1):
        b.box((0.05, 0.42, 0.50), (s * 0.10, 1.76, 3.40), mat="painted", paint="cream", ch=0.015)
    b.tube([(0, -0.62, 1.4), (0.05, -0.62, 2.6), (0.03, 0.2, 3.32), (0, 1.55, 3.60)], 0.03, 6, "rubber", steps=5)
    m.lamp("MagTrapperBody", (0, 1.30, 3.84), (0, 0.55, -1), 1.0, (0, 1.05, 3.4))
    b.number((0.111, 0.45, 3.13), (1, 0, 0), 0.24, (0, -0.22, 1))
    b.number((-0.111, 0.45, 3.13), (-1, 0, 0), 0.24, (0, -0.22, 1))
    # The tool: hoist rod extends high enough that dropping the magnet keeps it connected to the jib pulley.
    t = m.part("MagStack", (0, 1.94, 3.1), "MagTrapperBody")
    t.rod((0, 1.94, 4.10), (0, 1.94, 2.10), 0.045, 8, "steel")
    t.lathe([(0, 0.0), (0, 0.17), (0.10, 0.24), (0.28, 0.24), (0.36, 0.16), (0.36, 0)], (0, 1.94, 2.05), None, 14, "cast")
    for i in range(3):
        g = math.tau * i / 3 + math.pi / 2
        t.beam((0.10 * math.cos(g), 1.94 + 0.10 * math.sin(g), 2.16), (0.86 * math.cos(g), 1.94 + 0.86 * math.sin(g), 1.62), 0.07, 0.07, "steel")
        t.box((0.20, 0.20, 0.22), (0.86 * math.cos(g), 1.94 + 0.86 * math.sin(g), 1.60), (0, 0, math.degrees(g)), "cast", ch=0.04)
    # Lifting magnet disc: cream painted outer collar for 30 m visibility, dark graphite/cast inside.
    d = m.part("MagTopDisc", (0, 1.94, 1.4), "MagStack")
    d.lathe([(0, 0.0), (0, 1.22), (0.04, 1.30), (0.34, 1.30), (0.38, 1.26), (0.42, 1.12), (0.48, 1.06), (0.52, 0.55), (0.56, 0.50), (0.56, 0.0)], (0, 1.94, 1.02), None, 32, "painted", "graphite")
    d.lathe([(0, 1.315), (0.14, 1.315)], (0, 1.94, 1.15), None, 32, "painted", "cream", wear=0.2)
    d.lathe([(0, 1.318), (0.06, 1.318)], (0, 1.94, 1.05), None, 32, "steel", wear=0.9)
    d.lathe([(-0.02, 0.0), (-0.02, 1.0), (-0.012, 1.04), (0.0, 1.05)], (0, 1.94, 1.02), None, 28, "steel", wear=0.8)
    for i in range(12):
        g = math.tau * i / 12
        d.beam((0.60 * math.cos(g), 1.94 + 0.60 * math.sin(g), 1.55), (1.10 * math.cos(g), 1.94 + 1.10 * math.sin(g), 1.47), 0.05, 0.05, "painted", "graphite", ch=0.0)
    b.grease((0, 1.78, 3.4), 0.5)
    m.load = "MagTopDisc"
    m.breaks = [["Part_Frame", "MagTrapperBody", 1.0], ["Part_Jib", "MagStack", 0.8], ["Part_WheelL", "WheelL", 0.4], ["Part_WheelR", "WheelR", 0.4]]
    m.look.append(["load", "MagTopDisc", 0.3])
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Jib"]
    m.crest("MagTrapperBody", (0, -0.52, 3.16), [[(s * 0.33, -0.34, 3.00), (s * 0.20, -0.36, 3.11)] for s in (-1, 1)] + [[(0, -0.70, 2.99), (0, -0.70, 3.12)]])
    m.pose("rest")
    m.pose("notice", MagTrapperBody=((0, 0, 0), (4, 0, 0)), MagStack=((0, 0, 0.10), (8, 0, 0)))
    m.pose("windup", MagTrapperBody=((0, -0.15, 0), (13, 0, 0)), MagStack=((0, -0.05, 0.42), (-13, 0, 0)), MagTopDisc=((0, 0, 0.45), (0, 0, 60)))
    m.pose("strike", MagTrapperBody=((0, 0.12, -0.03), (-8, 0, 0)), MagStack=((0, 0, -0.85), (8, 0, 0)), MagTopDisc=((0, 0, 0), (0, 0, 60)))
    m.pose("spent", MagTrapperBody=((0, 0.14, -0.05), (-18, 0, 0)), MagStack=((0, 0.10, -0.42), (18, 0, 0)), MagTopDisc=((0, 0, 0), (0, 0, 60)))
    m.pose("work", MagStack=((0, 0, -0.35), (0, 6, 0)))
    m.pose("off", MagTrapperBody=((0, 0, -0.03), (-9, 0, 0)), MagStack=((0, 0, -0.80), (9, 0, 0)))
    m.pose("wave", MagTrapperBody=((0, 0, 0.03), (5, 8, -8)), MagStack=((0, 0, 0.25), (0, -28, 0)), MagTopDisc=((0, 0, 0), (0, 0, 45)))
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
    # Over the reel, on the cheeks that carry it.
    m.crest("TenderHull", (0, -0.60, 2.36), [[(s * 0.53, -0.56, 1.84), (s * 0.56, -0.57, 2.22), (s * 0.20, -0.60, 2.30)] for s in (-1, 1)])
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
HOOK_Y = 2.48


def hooker():
    """Mooring winch: one big drum, a toothed bull gear, and one big forged hook on a swan davit.
    Swings the hook back over its head, casts it down the lane, and reels you in."""
    def cog(r_in, r_out, teeth):
        pts = []
        step = math.tau / teeth
        for i in range(teeth):
            g = i * step
            for a, r in ((0.0, r_in), (0.14, r_out), (0.42, r_out), (0.56, r_in)):
                pts.append((r * math.cos(g + a * step), r * math.sin(g + a * step)))
        return pts

    m = Machine("hooker")
    b = m.part("HookerBody", (0, -0.2, 0.5))
    yz = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    # Twin A-frame cheeks on heavy cast skid beams and bolted anchor feet.
    for s in (-1, 1):
        cheek = [(-1.12, 0.0), (1.06, 0.0), (0.86, 0.56), (0.34, 1.48), (-0.34, 1.48), (-0.86, 0.56)]
        b.plate(cheek, 0.11, Matrix(((0, 0, 1, s * 0.78), (1, 0, 0, -0.2), (0, 1, 0, 0.26), (0, 0, 0, 1))),
                "painted", "petrol", 0.03,
                holes=[circle(0.14, 8, (0.52, 0.30)), circle(0.14, 8, (-0.58, 0.30))], edge=0.025)
        b.beam((s * 0.78, -1.48, 0.24), (s * 0.78, 1.08, 0.24), 0.22, 0.16, "cast", ch=0.0)
        b.disc((s * 0.88, -0.2, 1.28), (1, 0, 0), 0.24, 0.18, 12, "cast")
        b.disc((s * 0.96, -0.2, 1.28), (1, 0, 0), 0.12, 0.08, 10, "brass")
        for fy in (-1.34, 0.96):
            b.box((0.46, 0.36, 0.18), (s * 0.84, fy, 0.09), mat="cast", ch=0.02)
            with b.detail():
                b.nut((s * 0.98, fy, 0.18), (0, 0, 1), 0.038, 0.035)
        # Front pivot bracket ears holding the davit hinge pin securely to the cheeks.
        b.plate([(0.56, 0.56), (0.98, 0.56), (1.06, 0.86), (0.72, 1.12), (0.46, 1.12)], 0.12,
                Matrix(((0, 0, 1, s * 0.76), (1, 0, 0, 0.0), (0, 1, 0, 0.0), (0, 0, 0, 1))),
                "cast", 0, 0.015, edge=0.014)
        b.beam((s * 0.78, 0.86, 0.42), (s * 0.78, 0.82, 0.62), 0.16, 0.16, "cast", ch=0.0)
    # Crossbars tie the skid frame square.
    b.beam((-0.82, 0.86, 0.42), (0.82, 0.86, 0.42), 0.16, 0.20, "cast", ch=0.0)
    b.beam((-0.82, -1.28, 0.42), (0.82, -1.28, 0.42), 0.18, 0.22, "cast", ch=0.0)
    # Upper layshaft (pinion shaft) bridging both cheeks behind the drum.
    b.rod((-0.98, -0.84, 1.62), (0.98, -0.84, 1.62), 0.065, 8, "steel")
    for s in (-1, 1):
        b.disc((s * 0.78, -0.84, 1.62), (1, 0, 0), 0.12, 0.16, 8, "cast")
    # Right side: cast pinion gear meshing with the drum's toothed bull gear.
    b.plate(cog(0.17, 0.24, 6), 0.10,
            yz @ Matrix.Translation((-0.84, 1.62, 0.92)), "cast", 0, 0.005, edge=0.005)
    # Left side: ratchet pawl lever pinned over the drum cheek + bolted brake lever with brass knob.
    b.rod((-0.82, -0.78, 1.62), (-0.82, -0.28, 2.02), 0.036, 7, "steel")
    b.box((0.10, 0.30, 0.11), (-0.82, -0.34, 2.04), (32, 0, 0), "painted", "red_lead", ch=0.01)
    b.box((0.18, 0.20, 0.22), (-0.80, -1.24, 0.46), mat="cast", ch=0.0)
    b.rod((-0.82, -1.24, 0.50), (-1.08, -1.56, 1.72), 0.034, 7, "cast")
    b.lathe([(0, 0.0), (0, 0.05), (0.04, 0.075), (0.11, 0.075), (0.14, 0.04), (0.14, 0.0)],
            (-1.08, -1.56, 1.72), (-1.11, -1.63, 1.86), 8, "brass", smooth=40)
    # Rear donkey-motor housing & gear guard: gives the back a finished industrial silhouette
    # with a cream band visible from 30 m when the player rolls behind for the whip attack.
    b.box((1.34, 0.58, 0.92), (0, -1.16, 0.88), mat="painted", paint="petrol", ch=0.03)
    b.box((1.40, 0.07, 0.28), (0, -1.46, 1.16), mat="painted", paint="cream", ch=0.012)
    b.box((0.68, 0.05, 0.44), (0, -1.455, 0.74), mat="painted", paint="petrol", ch=0.01)
    b.number((0, -1.482, 0.74), (0, -1, 0), 0.40)
    # Exhaust pipe off the rear-left of the motor housing (wind-up steam vents here).
    b.lathe([(0, 0.075), (0.68, 0.075), (0.68, 0.11), (0.80, 0.11), (0.80, 0.06), (0.66, 0.055)],
            (-0.46, -1.22, 1.32), None, 8, "rust")
    b.disc((-0.46, -1.22, 2.13), (0.2, 0.0, 1.0), 0.095, 0.03, 8, "cast")
    m.socket("Exhaust", (-0.46, -1.22, 2.16), "HookerBody", (0, 0, 1))
    # Horizontal cast crossbar + central vertical kingpost swivel bearing (so the davit swivels around Z cleanly).
    b.rod((-0.86, 0.82, 0.98), (0.86, 0.82, 0.98), 0.085, 8, "steel")
    b.disc((0, 0.82, 0.94), (0, 0, 1), 0.28, 0.24, 12, "cast")
    b.beam((0, 0.82, 0.42), (0, 0.82, 0.94), 0.20, 0.20, "cast", ch=0.0)
    # Big red-lead flanged drum with spoked stiffening ribs and layered coiled rope wraps.
    d = m.part("HookerDrum", (0, -0.2, 1.28), "HookerBody")
    d.lathe([(0, 0), (0, 0.86), (0.03, 0.90), (0.09, 0.90), (0.12, 0.86),
             (0.12, 0.38), (1.16, 0.38), (1.16, 0.86), (1.19, 0.90),
             (1.25, 0.90), (1.28, 0.86), (1.28, 0)],
            (-0.64, -0.2, 1.28), (1, -0.2, 1.28), 18, "painted", "red_lead")
    d.rod((-0.78, -0.2, 1.28), (0.78, -0.2, 1.28), 0.12, 8, "steel")
    # Coiled hawser/cable: closed ridged profile so winding is clean and rope looks layered.
    rope_prof = [(0.0, 0.38)]
    for i in range(4):
        x0 = 0.04 + i * 0.24
        rope_prof += [(x0, 0.61), (x0 + 0.04, 0.68), (x0 + 0.18, 0.68), (x0 + 0.22, 0.61)]
    rope_prof += [(1.02, 0.38)]
    d.lathe(rope_prof, (-0.51, -0.2, 1.28), (1, -0.2, 1.28), 16, "rope", wear=0.30, smooth=55)
    for s in (-1, 1):
        d.disc((s * 0.65, -0.2, 1.28), (1, 0, 0), 0.21, 0.06, 10, "cast")
        for i in range(6):
            g = math.tau * i / 6
            d.beam((s * 0.66, -0.2 + 0.22 * math.cos(g), 1.28 + 0.22 * math.sin(g)),
                   (s * 0.66, -0.2 + 0.82 * math.cos(g), 1.28 + 0.82 * math.sin(g)),
                   0.085, 0.055, "painted", "red_lead", ch=0.0, up=(1, 0, 0))
    # Right-side outer toothed bull gear plate riding on the drum shaft (real mooring-winch cog!).
    d.plate(cog(0.60, 0.72, 12), 0.08,
            yz @ Matrix.Translation((-0.2, 1.28, 0.88)), "cast", 0, 0.006,
            holes=[circle(0.46, 12)], edge=0.006)
    # Davit: twin bent swan-neck arms pinned onto the central kingpost turret, topped by a cream-hooded sheave head.
    v = m.part("HookerDavit", (0, 0.82, 0.98), "HookerBody")
    v.disc((0, 0.82, 1.08), (0, 0, 1), 0.24, 0.22, 12, "cast")
    for s in (-1, 1):
        v.tube([(s * 0.16, 0.82, 1.08), (s * 0.30, 1.12, 2.02), (s * 0.22, 1.62, 3.16), (s * 0.13, 2.24, 3.80)],
               0.085, 7, "painted", "petrol", steps=2)
        v.box((0.05, 0.48, 0.56), (s * 0.12, 2.28, 3.82), mat="painted", paint="cream", ch=0.012)
    v.rod((-0.30, 1.54, 3.00), (0.30, 1.54, 3.00), 0.05, 7, "steel")
    v.disc((0, 0.82, 1.20), (1, 0, 0), 0.13, 0.14, 10, "cast")
    v.disc((0, 2.30, 3.82), (1, 0, 0), 0.29, 0.14, 14, "cast")
    v.rod((-0.24, 2.30, 3.82), (0.24, 2.30, 3.82), 0.055, 7, "steel")
    # Continuous hawser runs up from the davit fairlead roller along the jib over the sheave to the hook swivel.
    v.tube([(0, 0.82, 1.22), (0, 1.32, 2.52), (0, 2.22, 4.10), (0, 2.48, 3.92), (0, HOOK_Y, 3.62)],
           0.038, 5, "rope", steps=2)
    # Lamp stands on an arched hoop over the drum, square to the frame, clear of the davit at rest.
    b.tube([(-0.78, -0.18, 1.72), (-0.78, -0.14, 2.36), (-0.42, -0.10, 2.66),
            (0.42, -0.10, 2.66), (0.78, -0.14, 2.36), (0.78, -0.18, 1.72)],
           0.05, 6, "painted", "petrol", steps=2)
    m.lamp("HookerBody", (0, 0.06, 2.94), (0, 1, -0.25), 1.15, (0, -0.10, 2.66))
    # The tool: chamfered cream crane-hook block (dark cast sheave inside) + flat dark forged open C-hook.
    k = m.part("HookerHarpoon", (0, HOOK_Y, 3.72), "HookerDavit")
    k.rod((0, HOOK_Y, 3.76), (0, HOOK_Y, 3.38), 0.045, 6, "rope")
    # Weighted sheave block cheeks in cream, dark cast pulley cavity inside.
    for s in (-1, 1):
        k.box((0.12, 0.34, 0.56), (s * 0.19, HOOK_Y, 3.16), mat="painted", paint="cream", ch=0.025)
        k.number((s * 0.253, HOOK_Y, 3.16), (s, 0, 0), 0.26)
    k.box((0.36, 0.30, 0.18), (0, HOOK_Y, 3.38), mat="painted", paint="cream", ch=0.02)
    k.box((0.36, 0.30, 0.16), (0, HOOK_Y, 2.93), mat="painted", paint="cream", ch=0.02)
    k.disc((0, HOOK_Y, 3.18), (1, 0, 0), 0.16, 0.18, 10, "cast")
    k.rod((-0.28, HOOK_Y, 2.93), (0.28, HOOK_Y, 2.93), 0.05, 7, "cast")
    # Swivel collar & shank.
    k.disc((0, HOOK_Y, 2.82), (0, 0, 1), 0.16, 0.14, 10, "cast")
    k.rod((0, HOOK_Y, 2.84), (0, HOOK_Y, 2.48), 0.09, 8, "cast")
    # Forged open C-hook: flat slab in the XZ plane (0.14 m thick in Y) so it reads as a hook
    # from every side, never a club or mushroom. Dark forged cast body; worn bright steel ONLY
    # along the inner curve saddle and the open tip.
    xz = Matrix(((1, 0, 0, 0), (0, 0, 1, HOOK_Y), (0, 1, 0, 0), (0, 0, 0, 1)))
    z0 = 1.88
    # Arc angles from shank (+92 deg) down the back (0 deg), across the saddle (-90 deg),
    # to a wide open upturned tip (-145 deg).
    outer_pts, inner_pts = [], []
    steps = 12
    for i in range(steps + 1):
        u = i / steps
        g = math.radians(92 - 237 * u)
        c, s = math.cos(g), math.sin(g)
        r_mid = 0.50
        half_w = 0.18 * math.sin(math.pi * (0.16 + 0.78 * u)) + 0.045 * (1.0 - u)
        if i == steps:
            outer_pts.append((r_mid * c, z0 + r_mid * s))
            inner_pts.append((r_mid * c, z0 + r_mid * s))
        else:
            ro, ri = r_mid + half_w, r_mid - half_w
            outer_pts.append((ro * c, z0 + ro * s))
            inner_pts.append((ri * c, z0 + ri * s))
    hook_outline = outer_pts[:-1] + [outer_pts[-1]] + list(reversed(inner_pts[:-1]))
    k.plate(hook_outline, 0.14, xz, "cast", 0, 0.022, edge=0.02)
    # Bright worn bare steel lip along the inner concave saddle and open tip (where loads rub).
    wear_pts = []
    for i in range(4, steps):
        u = i / steps
        g = math.radians(92 - 237 * u)
        c, s = math.cos(g), math.sin(g)
        r_mid = 0.50
        half_w = 0.18 * math.sin(math.pi * (0.16 + 0.78 * u)) + 0.045 * (1.0 - u)
        ri = r_mid - half_w + 0.03
        wear_pts.append(Vector((ri * c, HOOK_Y, z0 + ri * s)))
    tip_pt = outer_pts[-1]
    wear_pts.append(Vector((tip_pt[0], HOOK_Y, tip_pt[1])))
    k.tube(wear_pts, [0.068] * (len(wear_pts) - 1) + [0.035], 6, "steel", wear=0.90)
    # Hinged safety latch clipped across the open hook throat.
    tx, tz = tip_pt
    k.beam((-0.09, HOOK_Y, 2.34), (tx + 0.03, HOOK_Y, tz + 0.03), 0.045, 0.065, "painted", "cream", ch=0.0, up=(0, 1, 0))
    k.disc((-0.09, HOOK_Y, 2.34), (0, 1, 0), 0.05, 0.14, 8, "cast")
    b.grease((0.88, -0.2, 1.28), 0.55)
    b.grease((-0.82, -0.2, 1.28), 0.45)
    d.grease((0, -0.2, 1.28), 0.45)
    v.grease((0, 2.30, 3.82), 0.45)
    m.breaks = [["Part_Drum", "HookerDrum", 1.3], ["Part_Frame", "HookerBody", 1.0],
                ["Part_Hook", "HookerHarpoon", 0.8], ["Part_Jib", "HookerDavit", 0.6]]
    m.rolling, m.tools = ["Part_Drum"], ["Part_Hook"]
    # Rest: davit swung off to the right, hook hanging vertical facing forward so drum and lamp show.
    m.crest("HookerBody", (0, -1.30, 2.60), [w for s in (-1, 1) for w in ([(s * 0.34, -1.38, 1.32), (s * 0.20, -1.36, 2.54)], [(s * 0.47, -0.80, 1.65), (s * 0.20, -1.12, 2.54)])])
    m.pose("rest", HookerDavit=((0, 0, 0), (-6, 0, -46)), HookerHarpoon=((0, 0, 0), (6, 0, 46)))
    m.pose("notice", HookerBody=((0, 0, 0.02), (3, 0, 0)),
           HookerDavit=((0, 0, 0), (6, 0, -24)), HookerHarpoon=((0, 0, 0), (-6, 0, 24)))
    # Windup: rocks back, drum cranks, davit rears high to the right so the red lamp stays clear, hook cocked back.
    m.pose("windup", HookerBody=((0, -0.14, 0.02), (8, 0, 0)),
           HookerDavit=((0, 0, 0), (26, 0, -28)), HookerDrum=((0, 0, 0), (160, 0, 0)),
           HookerHarpoon=((0, 0, 0), (-48, 0, 28)))
    # Strike: slams down and forward onto the marked lane at ball height.
    m.pose("strike", HookerBody=((0, 0.16, -0.02), (-8, 0, 0)),
           HookerDavit=((0, 0, 0), (-26, 0, 0)), HookerDrum=((0, 0, 0), (-90, 0, 0)),
           HookerHarpoon=((0, 0, 0), (74, 0, 0)))
    m.pose("spent", HookerBody=((0, 0.06, -0.02), (-6, 0, 0)),
           HookerDavit=((0, 0, 0), (-24, 0, 0)), HookerDrum=((0, 0, 0), (-90, 0, 0)),
           HookerHarpoon=((0, 0, 0), (30, 0, 0)))
    m.pose("work", HookerDavit=((0, 0, 0), (-8, 0, -46)),
           HookerDrum=((0, 0, 0), (90, 0, 0)), HookerHarpoon=((0, 0, -0.22), (8, 12, 46)))
    m.pose("off", HookerBody=((0, 0, -0.02), (-4, 0, 3)),
           HookerDavit=((0, 0, 0), (-20, 0, -34)), HookerHarpoon=((0, 0, 0), (20, 0, 34)))
    # Wave: runs and calls, swinging the giant hook wide side to side like a bell.
    m.pose("wave", HookerBody=((0, 0, 0.02), (4, 10, -8)),
           HookerDavit=((0, 0, 0), (14, 0, -56)), HookerDrum=((0, 0, 0), (45, 0, 0)),
           HookerHarpoon=((0, 0, 0), (-14, -22, 36)))
    # Dragged: torn off his feet behind the ball, skidding flat on his back with davit and hook line taut forward.
    m.pose("dragged", HookerBody=((0, 0, 0.85), (72, 0, 8)),
           HookerDavit=((0, 0, 0), (-106, 0, -8)), HookerDrum=((0, 0, 0), (-160, 0, 0)),
           HookerHarpoon=((0, 0, 0), (124, 0, 0)))
    return m


def ramp_flipper():
    """Tide flap: a gate leaf carried on the back of its own ram cart. Lays it down and kicks it up."""
    m = Machine("ramp_flipper")
    b = m.part("RampBody", (0, 0, 0.42))
    # Low flat cart deck, nose box, and low hydraulic accumulator tank so nothing ever pokes through the plate.
    b.box((1.65, 1.95, 0.18), (0, 0, 0.36), mat="painted", paint="petrol", ch=0.03)
    b.box((1.15, 0.52, 0.18), (0, 0.68, 0.49), mat="painted", paint="petrol", ch=0.03)
    b.box((1.72, 0.08, 0.18), (0, -1.03, 0.36), mat="painted", paint="cream", ch=0.015)
    b.lathe([(0, 0), (0, 0.10), (0.04, 0.125), (1.06, 0.125), (1.10, 0.10), (1.10, 0)], (-0.55, 0.12, 0.46), (1, 0.12, 0.46), 16, "rust")
    for y in (-0.82, 0.82):
        b.beam((-1.0, y, 0.38), (1.0, y, 0.38), 0.12, 0.12, "cast", ch=0.0)
    wheels(m, {"WheelFL": (-1.06, 0.72, 0.38), "WheelFR": (1.06, 0.72, 0.38), "WheelRL": (-1.06, -0.72, 0.38), "WheelRR": (1.06, -0.72, 0.38)},
           "RampBody", 0.38, 0.20, spokes=6, hub=0.10, rim=0.09, segs=18)
    # Lamp sits on a forward bumper post past the tip of the flat windup ramp so the leaf never cuts it.
    b.beam((0, 0.92, 0.36), (0, 1.88, 0.36), 0.12, 0.12, "cast", ch=0.0)
    b.beam((0, 1.84, 0.36), (0, 1.84, 1.24), 0.09, 0.09, "cast", ch=0.0)
    m.lamp("RampBody", (0, 1.88, 1.48), (0, 1, -0.35), 1.05, (0, 1.84, 1.22))
    b.number((0.58, 0.68, 0.49), (1, 0, 0), 0.22)
    b.number((-0.58, 0.68, 0.49), (-1, 0, 0), 0.22)
    # Two low hydraulic rams tucked cleanly under the plate, telescoping up only on strike.
    rr = m.part("RampRams", (0, 0.62, 0.42), "RampBody")
    for s in (-1, 1):
        rr.rod((s * 0.62, 0.62, 0.40), (s * 0.62, 0.18, 0.47), 0.085, 10, "painted", "red_lead", ch=0.01)
        rr.rod((s * 0.62, 0.18, 0.47), (s * 0.62, -0.22, 0.52), 0.052, 8, "steel")
    # The leaf: a cast tide flap with cream outer edge trim (dark ribbed back, bright steel top face).
    # Hinged low at the tail with a ground-hugging tapered steel toe lip so a rolling ball meets zero gap.
    p = m.part("RampPlate", (0, -1.15, 0.46), "RampBody")
    lean = mat4((0, -1.15, 0.46), (36, 0, 0))
    with p.on(lean):
        out = [(-1.35, 0.0), (1.35, 0.0), (1.80, 0.55), (1.80, 2.45), (1.30, 3.05), (-1.30, 3.05), (-1.80, 2.45), (-1.80, 0.55)]
        p.plate(out, 0.10, None, "cast", 0, 0.03, edge=0.08)
        # Beveled steel approach apron collinear with the plate, kissing z=0.0 at rest with zero kink.
        p.plate([(-1.36, -0.78), (1.36, -0.78), (1.36, 0.14), (-1.36, 0.14)], 0.06,
                mat4((0, -0.02, 0.0), (0, 0, 0)), "steel", 0, 0.012, edge=0.012)
        # Wide cream border all round the plate (~20 cm) + low apron lip, standing proud of the dark cast deck.
        p.box((2.64, 0.24, 0.16), (0, 2.94, 0.02), mat="painted", paint="cream", ch=0.012)
        p.box((2.72, 0.22, 0.035), (0, -0.64, 0.034), mat="painted", paint="cream", ch=0.008)
        for s in (-1, 1):
            p.box((0.22, 1.96, 0.16), (s * 1.69, 1.50, 0.02), mat="painted", paint="cream", ch=0.012)
            p.beam((s * 1.26, -0.72, 0.034), (s * 1.26, 0.06, 0.034), 0.20, 0.034, "painted", "cream", ch=0.006)
            p.beam((s * 1.26, 0.02, 0.082), (s * 1.69, 0.56, 0.088), 0.22, 0.036, "painted", "cream", ch=0.006)
            p.beam((s * 1.69, 2.44, 0.088), (s * 1.24, 2.96, 0.088), 0.22, 0.036, "painted", "cream", ch=0.006)
        p.beam((-1.26, 0.06, 0.088), (1.26, 0.06, 0.088), 0.20, 0.036, "painted", "cream", ch=0.006)
        # Two broad cream chevrons pointing up the slope (+Y), bright against the dark cast iron deck.
        for cy in (1.42, 2.42):
            for s in (-1, 1):
                p.beam((s * 1.12, cy - 0.72, 0.092), (0.0, cy, 0.092), 0.38, 0.038, "painted", "cream", ch=0.008)
            p.box((0.30, 0.30, 0.038), (0.0, cy + 0.01, 0.092), (0, 0, 45), "painted", "cream", ch=0.008)
        for x in (-1.15, -0.4, 0.4, 1.15):
            p.box((0.10, 2.72, 0.10), (x, 1.52, -0.09), mat="cast", ch=0.015)
        for y in (0.45, 1.35, 2.3):
            p.box((3.1, 0.11, 0.12), (0, y, -0.095), mat="cast", ch=0.015)
        # Oversized hinge pin & torsion spring across the tail, plus a red-lead lifting ring at the tip.
        p.rod((-1.52, 0, 0), (1.52, 0, 0), 0.10, 10, "steel")
        p.spring((-0.55, 0, 0), (0.55, 0, 0), 0.14, 0.026, 5, 5, 8)
        p.tube([(-0.22, 2.70, 0.08), (-0.22, 2.86, 0.24), (0.22, 2.86, 0.24), (0.22, 2.70, 0.08)], 0.036, 6, "painted", "red_lead", steps=2)
        p.plate([(-1.62, 0.62), (1.62, 0.62), (1.62, 2.38), (1.18, 2.88), (-1.18, 2.88), (-1.62, 2.38)], 0.03, Matrix.Translation((0, 0, 0.065)), "cast", 0, 0.01)
        p.number((0, 1.52, -0.16), (0, 0, -1), 0.62, (0, 1, 0))
        for i in range(9):
            p.rivets([(-1.5 + 0.375 * i, 0.30, 0.05), (-1.2 + 0.3 * i, 2.97, 0.05)], (0, 0, 1), 0.032, "cast")
    b.grease((0, -1.15, 0.46), 0.7)
    # Gusset brackets tie the low ramp hinge solidly into the rear axle frame.
    for s in (-1, 1):
        b.beam((s * 0.88, -0.72, 0.38), (s * 0.88, -1.15, 0.46), 0.14, 0.14, "cast", ch=0.0)
    m.breaks = [["Part_Flap", "RampPlate", 1.4], ["Part_Cart", "RampBody", 1.0], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Flap"]
    # Clear of the lamp on both sides, and out of the way of the plate.
    m.crest("RampBody", (0, 2.30, 2.00), [[(s * 0.50, 0.97, 0.42), (s * 0.44, 1.90, 0.95), (s * 0.20, 2.28, 1.94)] for s in (-1, 1)])
    m.pose("rest")
    m.pose("notice", RampBody=((0, 0, 0.03), (2, 0, 0)), RampPlate=((0, 0, 0), (5, 0, 0)))
    m.pose("windup", RampBody=((0, -0.08, -0.04), (-4, 0, 0)), RampPlate=((0, 0, 0), (-16, 0, 0)), RampRams=((0, 0.0, -0.05), (-8, 0, 0)))
    m.pose("strike", RampBody=((0, 0, 0.06), (6, 0, 0)), RampPlate=((0, 0, 0), (26, 0, 0)), RampRams=((0, 0, 0.0), (58, 0, 0)))
    m.pose("spent", RampBody=((0, 0, 0), (2, 0, 0)), RampPlate=((0, 0, 0), (16, 0, 0)), RampRams=((0, 0, 0.0), (38, 0, 0)))
    m.pose("work", RampPlate=((0, 0, 0), (-12, 0, 0)))
    m.pose("off", RampBody=((0, 0, -0.02), (0, 0, 0)), RampPlate=((0, 0, 0), (12, 0, 0)))
    # Answers to a charging ball (right side; machine_body mirrors for left).
    m.pose("crouch", RampBody=((0.08, 0, -0.10), (-4, 8, 0)), RampPlate=((0, 0, 0), (-14, 0, 0)), RampRams=((0, 0, -0.04), (-6, 0, 0)))
    m.pose("lean", RampBody=((0.14, 0, 0.0), (0, 14, 0)), RampPlate=((0, 0, 0), (-10, -10, 0)))
    m.pose("hop", RampBody=((0, 0, 0.16), (8, 6, 0)), RampPlate=((0, 0, 0), (-14, 0, 0)))
    m.pose("open", RampBody=((-0.06, 0, -0.08), (-8, -14, 8)), RampPlate=((0, 0, 0), (24, 0, 0)))
    m.pose("stumble", RampBody=((0, 0.08, 0.06), (-10, -16, 12)), RampPlate=((0, 0, 0), (20, 12, 0)))
    m.pose("gather", RampBody=((0, -0.08, -0.12), (-6, 0, 0)), RampPlate=((0, 0, 0), (-16, 0, 0)), RampRams=((0, 0, -0.05), (-8, 0, 0)))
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
    b.lathe([(0, 0), (0, 0.34), (0.07, 0.34), (0.07, 0.22), (1.33, 0.22), (1.33, 0.34), (1.4, 0.34), (1.4, 0)], (-0.7, 0, 4.02), (1, 0, 4.02), 10, "cast")
    # Boiler between the legs.
    b.lathe([(0, 0), (0, 0.55), (0.06, 0.62), (1.50, 0.62), (1.62, 0.52), (1.78, 0.28), (1.80, 0)], (0, -0.42, 0.55), None, 14, "rust")
    for z in (0.75, 1.35, 1.95):
        b.lathe([(-0.04, 0.622), (-0.04, 0.655), (0.04, 0.655), (0.04, 0.622)], (0, -0.42, z), None, 14, "painted", "petrol")
    b.beam((-1.6, -0.42, 0.62), (1.6, -0.42, 0.62), 0.24, 0.20, "cast")
    b.beam((-1.6, 0.42, 0.62), (1.6, 0.42, 0.62), 0.18, 0.18, "cast")
    for s in (-1, 1):
        # The rack the stoplogs ride in: two arms out in front, two posts.
        b.beam((s * 0.86, 0.36, 0.60), (s * 0.86, 1.06, 0.60), 0.16, 0.14, "cast")
        b.beam((s * 0.86, 0.83, 0.53), (s * 0.86, 0.83, 2.36), 0.12, 0.14, "cast")
    b.lathe([(0, 0.10), (0.9, 0.10), (0.9, 0.14), (1.0, 0.14), (1.0, 0.08)], (0.0, -0.55, 2.3), None, 10, "rust")
    # The soft side, bare once the stoplogs are gone: the fire door, its pipes and its gauge.
    b.disc((0, 0.24, 1.18), (0, 1, 0), 0.44, 0.10, 12, "cast")
    b.disc((0, 0.32, 1.18), (0, 1, 0), 0.34, 0.07, 12, "steel")
    b.box((0.72, 0.05, 0.09), (0, 0.38, 1.18), mat="cast", ch=0.015)
    b.tube([(-0.12, 0.44, 1.18), (0, 0.44, 1.30), (0.12, 0.44, 1.18), (0, 0.44, 1.06)], 0.022, 6, "steel", steps=2, close=True)
    for z in (0.98, 1.38):
        b.box((0.20, 0.09, 0.10), (-0.44, 0.29, z), mat="cast", ch=0.02)
    for s in (-1, 1):
        b.tube([(s * 0.56, 0.20, 0.70), (s * 0.60, 0.30, 1.00), (s * 0.60, 0.30, 1.85), (s * 0.34, 0.16, 2.12), (s * 0.20, -0.10, 2.22)], 0.055, 6, "brass", steps=2)
        b.lathe([(-0.05, 0), (-0.05, 0.095), (0.05, 0.095), (0.05, 0)], (s * 0.60, 0.30, 1.45), None, 8, "brass")
    b.disc((0, 0.20, 1.86), (0, 1, 0), 0.17, 0.17, 12, "brass")
    b.disc((0, 0.295, 1.86), (0, 1, 0), 0.14, 0.02, 12, "enamel", "cream")
    b.box((0.02, 0.015, 0.12), (0.03, 0.312, 1.89), (0, 35, 0), "painted", "graphite", ch=0.003)
    m.lamp("BruteBody", (0, 0.62, 3.98), (0, 1, -0.5), 1.35, (0, 0.40, 3.7))
    b.number((-0.95, 0.432, 3.60), (0, 1, 0), 0.30)
    b.number((0.95, -0.432, 3.60), (0, -1, 0), 0.30)
    # The tools: two cast weights in the guides.
    for s, name in ((-1, "SlamPadLeft"), (1, "SlamPadRight")):
        p = m.part(name, (s * 1.62, 0, 1.4), "BruteBody")
        p.box((0.98, 1.02, 1.05), (s * 1.62, 0, 1.20), mat="cast", ch=0.09, inset=0.10)
        p.box((1.08, 1.12, 0.22), (s * 1.62, 0, 0.66), mat="steel", ch=0.05)
        p.tube([(s * 1.62, -0.16, 1.70), (s * 1.62, -0.16, 1.95), (s * 1.62, 0.16, 1.95), (s * 1.62, 0.16, 1.70)], 0.055, 6, "steel", steps=3)
        # A stamp's rod: it slides up through the head of the gantry, and stands over it when the weight is drawn.
        p.rod((s * 1.62, 0, 1.6), (s * 1.62, 0, 3.86), 0.075, 8, "steel")
        p.lathe([(0, 0), (0, 0.17), (0.05, 0.20), (0.17, 0.20), (0.22, 0.15), (0.22, 0)], (s * 1.62, 0, 3.80), None, 10, "cast")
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
                g.lathe([(0.08, 0.19), (0.08, 0.27), (0.17, 0.27), (0.20, 0.24), (0.20, 0.19), (0.11, 0.17), (0.11, 0)], c, (c[0], c[1] + 1, c[2]), 12, "steel")
                g.disc((c[0], y + 0.115, c[2]), (0, 1, 0), 0.185, 0.02, 12, "rubber")
                # Brows.
                g.box((0.76, 0.24, 0.14), (s * 0.53, y + 0.16, z + 0.28), (0, s * -14, 0), "cast", ch=0.03)
    m.socket("Exhaust", (0, -0.55, 3.32), "BruteBody", (0, 0, 1))
    m.socket("PlateMark", (0, 1.53, 1.62), "BrutePlate2")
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
    m.crest("BruteBody", (0, -0.389, 4.25))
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
    k.lathe([(-0.30, 0), (-0.30, 1.02), (-0.24, 1.10), (0.24, 1.10), (0.30, 1.02), (0.30, 0.94), (0.22, 0.90), (0.22, 0)], (0, 0, 4.45), (0, 1, 4.45), 34, "cast")
    # Cream outer rim round both front and back of the clock drum so it reads at 30 m from any side.
    k.lathe([(0.16, 1.11), (0.25, 1.11)], (0, 0, 4.45), (0, 1, 4.45), 34, "painted", "cream", wear=0.1)
    k.lathe([(-0.25, 1.11), (-0.16, 1.11)], (0, 0, 4.45), (0, 1, 4.45), 34, "painted", "cream", wear=0.1)
    # Bright cream dial pushed flush forward out of the rim shadow (the lightest thing on him!).
    k.lathe([(0.255, 0.92), (0.268, 0.0)], (0, 0, 4.45), (0, 1, 4.45), 34, "painted", "cream", wear=0.0)
    # Finished back: matching bright cream dial disc, crew number, and brass T-handle winding key.
    k.disc((0, -0.312, 4.45), (0, -1, 0), 0.88, 0.04, 28, "painted", "cream")
    k.number((0, -0.338, 4.00), (0, -1, 0), 0.34)
    k.rod((0, -0.30, 4.55), (0, -0.68, 4.55), 0.05, 8, "brass")
    k.beam((-0.28, -0.68, 4.55), (0.28, -0.68, 4.55), 0.08, 0.08, "brass", ch=0.015)
    for i in range(12):
        g = math.tau * i / 12
        with k.on(Matrix.Translation((0, 0.278, 4.45)) @ Matrix.Rotation(g, 4, "Y")):
            k.box((0.05 if i % 3 else 0.095, 0.025, 0.20), (0, 0, 0.74), mat="painted", paint="graphite", ch=0.004)
    h = m.part("ForemanHand", (0, 0.295, 4.45), "ForemanClock")
    h.plate([(-0.055, -0.18), (0.055, -0.18), (0.04, 0.66), (0.0, 0.78), (-0.04, 0.66)], 0.03, Matrix(((1, 0, 0, 0), (0, 0, 1, 0.295), (0, 1, 0, 4.45), (0, 0, 0, 1))), "painted", "graphite", 0.006, edge=0.006)
    h.plate([(-0.065, -0.10), (0.065, -0.10), (0.05, 0.44), (0.0, 0.52), (-0.05, 0.44)], 0.03, Matrix(((1, 0, 0, 0), (0, 0, 1, 0.31), (0, 1, 0, 4.45), (0, 0, 0, 1))) @ Matrix.Rotation(math.radians(-65), 4, "Z"), "painted", "red_lead", 0.005, edge=0.005)
    h.disc((0, 0.315, 4.45), (0, 1, 0), 0.085, 0.05, 12, "brass")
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
    m.socket("Exhaust", (0, -0.1, 6.1), "ForemanHorn", (0, 0, 1))
    m.socket("SteamValve", (0.62, 0, 5.78), "ForemanHorn")
    m.breaks = [["Part_Case", "ForemanBody", 1.3], ["Part_Clock", "ForemanClock", 1.0], ["Part_Whistle", "ForemanHorn", 0.6], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_Clock", "Part_WheelL", "Part_WheelR"], ["Part_Whistle"]
    m.crest("ForemanBody", (1.60, 0, 2.00), [w for s in (-1, 1) for w in ([(0.60, s * 0.20, 1.95), (1.70, s * 0.20, 1.94)], [(0.60, s * 0.20, 1.25), (1.55, s * 0.20, 1.92)])])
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
        # Dark glossy window glass at rest (paint != 0 disables lamp emission in worn_surface.gdshader).
        b.box((0.42, 0.04, 0.46), (x, 0.84, 1.02), mat="glass", paint="graphite", ch=0.01)
        b.box((0.05, 0.08, 0.54), (x + 0.275, 0.85, 1.02), mat="painted", paint="cream", ch=0.01)
    # Finished rear cabin wall: cream fascia trim, shuttered service hatch, crew number, and stove chimney.
    b.box((2.12, 0.06, 0.18), (0, -0.84, 1.32), mat="painted", paint="cream", ch=0.012)
    b.box((0.86, 0.05, 0.64), (-0.42, -0.84, 0.72), mat="painted", paint="petrol", ch=0.012)
    b.number((0.46, -0.84, 0.82), (0, -1, 0), 0.48)
    b.lathe([(0, 0.07), (0.65, 0.07), (0.65, 0.11), (0.76, 0.11), (0.76, 0.055)], (-0.72, -0.52, 1.88), None, 10, "rust")
    m.socket("Exhaust", (-0.72, -0.52, 2.66), "DispatcherBody", (0, 0, 1))
    # The tool: the swan neck.
    k = m.part("DispatcherNeck", (0, -0.15, 1.9), "DispatcherBody")
    k.lathe([(0, 0.34), (0.10, 0.34), (0.14, 0.24), (0.30, 0.24)], (0, -0.15, 1.95), None, 18, "cast")
    path = [(0, -0.15, 2.1), (0, -0.15, 3.3), (0, 0.05, 4.05), (0, 0.75, 4.55), (0, 1.65, 4.50), (0, 2.35, 3.95), (0, 2.52, 3.2)]
    k.tube(path, 0.21, 14, "painted", "petrol", steps=5)
    for p, q in ((Vector((0, -0.15, 2.9)), Vector((0, 0, 1))), (Vector((0, 0.75, 4.55)), Vector((0, 1, 0.15))), (Vector((0, 2.52, 3.25)), Vector((0, 0.15, -1)))):
        k.disc(p, q, 0.31, 0.10, 16, "cast", bore=0.18)
    # Cream identification collar on the swan neck crown so it reads against dark gates at 30 m.
    k.disc(Vector((0, 1.25, 4.56)), Vector((0, 1, 0)), 0.265, 0.34, 16, "painted", "cream")
    k.beam((0, -0.15, 3.1), (0, 1.5, 4.36), 0.07, 0.07, "steel", up=(1, 0, 0))
    n = m.part("DispatcherMouth", (0, 2.54, 3.2), "DispatcherNeck")
    n.lathe([(0, 0.24), (0.14, 0.26), (0.28, 0.24), (0.42, 0.29), (0.56, 0.27), (0.72, 0.34), (0.90, 0.44), (0.92, 0.42), (0.74, 0.31)], (0, 2.54, 3.2), (0, 2.6, -1), 16, "canvas", smooth=60)
    n.disc((0, 2.57, 2.30), (0, 0.02, -1), 0.46, 0.06, 18, "brass", bore=0.40)
    m.lamp("DispatcherBody", (0, 0.52, 2.48), (0, 1, -0.4), 1.35, (0, 0.24, 2.0))
    b.number((1.032, 0, 0.85), (1, 0, 0), 0.6)
    b.number((-1.032, 0, 0.85), (-1, 0, 0), 0.6)
    r = m.part("DispatcherRadar", (0.85, -0.55, 2.0), "DispatcherBody")
    r.rod((0.85, -0.55, 1.7), (0.85, -0.55, 3.0), 0.045, 8, "steel")
    r.plate([(0, -0.12), (0.95, -0.16), (0.82, 0.0), (0.95, 0.16), (0, 0.12)], 0.03, Matrix(((1, 0, 0, 0.85), (0, 0, 1, -0.55), (0, 1, 0, 2.9), (0, 0, 0, 1))), "enamel", "ochre", 0.008)
    m.socket("drop_mouth", (0, 2.58, 2.28), "DispatcherMouth")
    m.socket("Beacon", (0, 0.52, 2.48), "DispatcherBody")
    m.breaks = [["Part_Cabin", "DispatcherBody", 1.6], ["Part_Neck", "DispatcherNeck", 1.0], ["Part_Signal", "DispatcherRadar", 0.4]]
    m.rolling, m.tools = [], ["Part_Neck"]
    m.crest("DispatcherBody", (-1.00, -1.00, 2.00), [[(x, y, z), (-1.00 + (x + 1.00) * 0.9, y, 1.94)] for x, y, z in ((-1.22, -1.20, 1.45), (-0.78, -1.20, 1.45), (-1.22, -0.80, 1.54), (-0.78, -0.80, 1.66))])
    m.pose("rest")
    m.pose("notice", DispatcherNeck=((0, 0, 0), (0, 0, 14)), DispatcherRadar=((0, 0, 0), (0, -40, 0)))
    m.pose("windup", DispatcherNeck=((0, 0, 0.1), (17, 0, 0)), DispatcherMouth=((0, 0, 0), (34, 0, 0)), DispatcherRadar=((0, 0, 0), (0, -48, 0)))
    m.pose("strike", DispatcherNeck=((0, 0, -0.12), (-13, 0, 0)), DispatcherMouth=((0, 0, -0.1), (-22, 0, 0)))
    m.pose("spent", DispatcherNeck=((0, 0.08, -0.16), (-28, 0, 0)), DispatcherMouth=((0, 0, -0.14), (-38, 0, 0)), DispatcherRadar=((0, 0, 0), (0, 56, 0)))
    m.pose("work", DispatcherNeck=((0, 0, 0), (0, 0, -24)))
    m.pose("off", DispatcherNeck=((0, 0, 0), (-6, 0, 30)), DispatcherMouth=((0, 0, -0.1), (-10, 0, 0)), DispatcherRadar=((0, 0, 0), (0, 50, 0)))
    return m


ALL = {f.__name__: f for f in (chaser, lobber, mag_trapper, boom_tender, hooker, ramp_flipper, plated_brute, foreman, dispatcher)}
