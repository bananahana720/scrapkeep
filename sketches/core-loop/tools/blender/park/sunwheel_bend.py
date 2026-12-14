"""Highdraft's third crossing. Run with Blender in background mode.

The coordinate origin is the landing lip. +Z follows the descent. The same
quads form the sandstone and the ride, down to the split across each quad.
"""
import math
from pathlib import Path
import random
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyislands import MODELS, Surf, col, dim, export, lerp
from windward_mesa import UP, bush, check_closed, earth

LENGTH = 96
# Longitudinal stations include the rolled nose and the upturned tail.
STATIONS = (0, 1, 3, 6, *range(10, 87, 4), 89, 92, 94, 96)
BEDS = ((.28, .99, "ffc776"), (.84, .97, "c1582f"), (1.13, .98, "ffac59"),
        (2.1, .94, "a7442c"), (3.0, .89, "713240"), (3.42, .90, "dc663c"),
        (4.4, .82, "883637"), (5.6, .62, "603349"), (7.2, .27, "522b3c"))


def line(z):
    return 10.5 * math.sin(math.pi * z / LENGTH)**2


def grade(z):
    return -.103*z - .024*max(3-z, 0)**2 + .018*max(z-87, 0)**2


def rock_point(x, z, lift=0.0):
    # The bend rolls toward the next turn, with a higher shoulder on the outside.
    bend = math.cos(math.tau*z/LENGTH)
    roll = min(1.0, z/22, (LENGTH-z)/20)
    y = grade(z) + roll * (.021*x*x - .19*x*bend) + .021*max(abs(x)-8, 0)**2
    # Sweep the nose sideways. A short arc can glance into the recovery chute.
    t = min(1.0, z/19)
    rake = (6.5*math.tanh(.31*(x+1.5)) - 10.6) * (1 - t*t*(3-2*t))
    return line(z) + x, y + lift - rake*.04, z + rake


def rim(z, side):
    # Keep the high outside line supported through the upturned exit.
    flare = min(1.0, .52 + z/18, .95 + (LENGTH-z)/21)
    return side * (13.4 + 1.4*math.sin(z*.19+side) + .65*math.cos(z*.44+side)) * flare


def plume(inlay, p, q, tip):
    # All vertices sit on one ride triangle, even as the banking reverses.
    def at(t, u):
        x, y, z = lerp(lerp(p, q, t), tip, u)
        return x, y+.014, z

    for start, finish, color in ((.15, .82, "7b4535"), (.22, .62, "ffc16d")):
        inset = .01 if start < .2 else .11
        pts = [at(start, inset), at(finish, inset), at(.52, inset+.055), at(.18, inset+.055)]
        inlay.poly(pts, col(color), up=UP)


def sandstone(stone, collider, inlay, rng):
    rows = []
    coords = []
    for z in STATIONS:
        left, right = rim(z, -1), rim(z, 1)
        xs = [left, left*.84, left*.66, -4.2, -2, 0, 2, 4.2, right*.66, right*.84, right]
        coords.append([(x, z) for x in xs])
        rows.append([rock_point(x, z) for x in xs])
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a)-1):
            pts = [a[i], b[i], b[i+1], a[i+1]]
            shades = [earth(x, z) for x, _, z in pts]
            if i in (0, 9):
                shades = [lerp(c, col("85ab3d"), rng.uniform(.45, .97)) for c in shades]
            stone.poly(pts, shades, up=UP)
            collider.poly(pts, col("sandstone"), up=UP)
        if 12 < a[5][2] < 88:
            plume(inlay, a[3], b[3], b[4])
            plume(inlay, a[7], b[7], a[6])
    rim_points = (coords[0][:-1] + [p[-1] for p in coords[:-1]]
                  + coords[-1][:0:-1] + [p[0] for p in coords[:0:-1]])
    edge = [rock_point(x, z) for x, z in rim_points]
    previous = edge
    flutes = [rng.uniform(.91, 1.08) for _ in edge]
    for depth, radius, pigment in BEDS:
        band = []
        for i, (x, z) in enumerate(rim_points):
            along = 48 + (z-48)*min(radius, 1 - .022*depth)
            inset = radius * (1 + (flutes[i]-1)*min(1, .4*depth))
            # Curl every bed around the same swept nose as the ride surface.
            thickness = .60 * depth * (1 + .062*math.sin(i*1.38))
            band.append(rock_point(x*inset, along, -thickness))
        for i, p in enumerate(band):
            stone.poly([previous[i-1], previous[i], p, band[i-1]], dim(col(pigment), flutes[i]**2))
        previous = band
        if depth == 3.0:
            waist = band
    keel = (line(48), grade(48)-4.8, 48)
    for i, p in enumerate(edge):
        stone.poly([previous[i-1], previous[i], keel], col("4c2b36"))
        # Bridge the decorative ledges with a continuous surface under the lip.
        collider.poly([edge[i-1], p, waist[i], waist[i-1]], col("varnish"))
        collider.poly([waist[i-1], waist[i], keel], col("varnish"))
    check_closed(stone)
    check_closed(collider)


def turbine(metal, rng):
    # A raked, open-bottomed stator sits astride the bend. Two broken vanes
    # peel away at the crown. The empty bore leaves both riding lines open.
    def polar(degrees, radius, depth):
        a = math.radians(degrees)
        x, y = radius*math.cos(a), radius*math.sin(a)
        return 6.5 + x + .28*depth, 11.1 + y, 57.0 + depth - .28*x + .18*y

    def arc(start, end, steps, profile, tones):
        for i in range(steps):
            angle = start + (end-start)*i/steps
            step = (end-start)/steps
            mid = polar(angle+step*.5, sum(p[0] for p in profile)/len(profile),
                        sum(p[1] for p in profile)/len(profile))
            a = [polar(angle, *p) for p in profile]
            b = [polar(angle+step, *p) for p in profile]
            if i == 0:
                metal.poly(a, col("853c2a"), inside=mid)
            if i == steps-1:
                metal.poly(b, col("bc6735"), inside=mid)
            for k, tone in enumerate(tones):
                metal.poly([a[k-1], a[k], b[k], b[k-1]], dim(col(tone), 1-.1*(i%3)), inside=mid)

    rim_profile = [(25, -1.8), (26.5, -3.1), (30.4, -3.1), (32, -1.2),
                   (32, 2.4), (30, 3.5), (25, 3.5)]
    paint = ("153745", "428987", "214e54", "f4c679", "377674", "a55732", "6b3829")
    for start, end in [(-37, 32), (39, 122), (134, 213)]:
        arc(start, end, 11, rim_profile, paint)
    arc(-31, 216, 29, [(23.8, 2.5), (24.5, .7), (25.6, .7), (25.6, 4)],
        ("234048", "ce6929", "ffe990", "442c2c"))
    for i in range(21):
        angle = -32 + 12*i
        if 31 < angle < 40 or 120 < angle < 136:
            continue
        # Individually broken teeth and inset copper plates catch the sunlight.
        arc(angle, angle+8, 1, [(27.2, -3.04), (27.6, -3.7), (30.2, -3.7), (30.6, -3.04)],
            ("40292c", "753325", "f49333" if i % 4 else "ffda85", "ffcf77"))
        if 5 < angle < 176:
            root = [polar(angle+a, 24.6, d) for a, d in [(0, .1), (5, .1), (5, 2.2), (0, 2.2)]]
            r = rng.uniform(17.4, 21.5)
            tip = [polar(angle+a, r, d) for a, d in [(8, -1.3), (10, -1.3), (10, .5), (8, .5)]]
            metal.ring_solid(root, tip, col("497e78" if i % 3 else "b0552d"))
    for angle, length in [(37, 43), (54, 39), (73, 47), (89, 43), (135, 37), (151, 35)]:
        a = [polar(angle+da, 31, d) for da, d in [(-6, -1.5), (6, -1.5), (6, 2.6), (-6, 2.6)]]
        b = [polar(angle+da, length, d) for da, d in [(-15, 1), (-9, 1), (-9, 2.7), (-15, 2.7)]]
        metal.ring_solid(a, b, col("287277"))
        metal.ring_solid(b, [polar(angle+da, length+1.5, d) for da, d in
                            [(-16, 1.4), (-11, 1.4), (-11, 2.7), (-16, 2.7)]], col("f0b152"))
    for side in [-1, 1]:
        for k in [0, 1]:
            shoe = (6.5+side*(26.5+4*k), -9.5-2*k, 57-side*7+3*k)
            metal.chunk(shoe, (9, 12, 11), .24, k+7, col("854132"), top=.74)
            metal.chunk((shoe[0], shoe[1]+4, shoe[2]), (10, 2, 13), .24, k+5, col("b55f39"), top=.86)
    for angle in (26, 38, 113, 121, 156, 162, 171, 179):
        p = polar(angle, 30.8, -3.8)
        bush(metal, rng, p, rng.uniform(1.7, 3.3))
        for j in range(2):
            x, y, z = p
            tip = (x + 1.6*j, y - rng.uniform(3, 9), z - .4)
            metal.rope((x+j, y, z), tip, .35, .6, col("5e8426"))


def juniper(stone, rng, x, z, h):
    px, py, pz = rock_point(x, z)
    knee = (px-.2*h, py+.35*h, pz+.09*h)
    stone.rope((px, py-.4, pz), knee, .17*h, .17*h, col("583628"))
    for u, v, w in [(-.54, .68, .21), (.04, .93, .23), (.54, .81, -.14)]:
        tip = (px+u*h, py+v*h, pz+w*h)
        stone.rope(knee, tip, .082*h, .09*h, col("493129"))
        for j in range(3):
            c = (tip[0]+h*(j-1)*.16, tip[1]+rng.uniform(-.06, .06)*h, tip[2]+.04*h*j)
            bush(stone, rng, c, rng.uniform(.22, .37)*h)


def agave(stone, rng, at, h):
    x, y, z = at
    for j in range(11):
        a = math.tau*j/11
        u, v = math.sin(a), math.cos(a)
        r = h*rng.uniform(.34, .89)
        left = (x+r*.48*u-.15*h*v, y+.44*h, z+r*.48*v+.15*h*u)
        right = (x+r*.48*u+.15*h*v, y+.44*h, z+r*.48*v-.15*h*u)
        tip = (x+r*u, y+h*rng.uniform(.54, 1.32), z+r*v)
        colors = [col(k) for k in ["145250", "8ab447", "f0dd55", "3e923a"]]
        stone.poly([at, left, tip, right], colors, up=UP)


def garden(stone, grass, rng):
    for side, z, h in [(-1, 28, 4.7), (1, 45, 6.4), (-1, 78, 5.2)]:
        juniper(stone, rng, rim(z, side)*.93, z, h)
    for i, z in enumerate(STATIONS[2:-2]):
        for side in (-1, 1):
            x = rim(z, side)
            if i % 2 == 0:
                bush(stone, rng, rock_point(x*.95, z, .15), rng.uniform(.7, 1.6))
            for k in range(2):
                pos = rock_point(x*rng.uniform(.86, .99), z+rng.uniform(-.9, .9), -.11)
                grass.tuft(pos, rng.uniform(.62, 1.47), 3,
                           col(rng.choice(["e6c03b", "96b933", "c5d74a"])), i*7+k)
            if i % 2 == 1:
                agave(stone, rng, rock_point(x*.91, z, -.22), rng.uniform(1.1, 2.2))


def build(out):
    name = "sunwheel_bend"
    rng = random.Random(57287)
    stone, body, grass, inlay = [Surf(name + suffix) for suffix in ("", "-col", "_detail1", "_detail2")]
    sandstone(stone, body, inlay, rng)
    turbine(stone, rng)
    garden(stone, grass, rng)
    for key, parts, budget in [(name, [(stone, "elastomer"), (body, None)], (8000, 24000, 2)),
                               (grass.name, [(grass, "elastomer")], (1500, 3000, 1)),
                               (inlay.name, [(inlay, "elastomer")], (1500, 3000, 1))]:
        result = export(key, parts, out)
        print(key, result["meshes"])
        for metric, cap in zip(["tris", "verts", "draws"], budget):
            assert sum(part[metric] for part in result["meshes"].values()) <= cap


if __name__ == "__main__":
    build(Path(sys.argv[sys.argv.index("--")+1]) if "--" in sys.argv else MODELS)
