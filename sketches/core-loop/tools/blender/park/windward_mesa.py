"""Two floating slickrock landings with eroded keels and an open run underneath.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/park/windward_mesa.py
Coordinates follow the park ride convention in skyislands.py. +Z is down the run.
"""
from collections import Counter
import math
from pathlib import Path
import random
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyislands import MODELS, Surf, col, dim, export, lerp

UP = (0, 1, 0)
# Distance down the run, left and right rim. The asymmetry leaves two pockets
# of soil beside the smooth sandstone chute.
RIM = [(0, -4.8, 4.0), (1, -6.4, 5.7), (2, -7.7, 6.6), (4, -8.5, 8.3),
       (6, -9.9, 8.7), (9, -10.4, 9.0), (12, -9.6, 10.0), (15, -10.0, 11.5),
       (18, -9.1, 11.2), (21, -8.6, 10.7), (24, -9.6, 9.4), (27, -10.7, 9.8),
       (30, -11.3, 8.5), (33, -10.0, 8.6), (36, -9.8, 7.8), (38, -8.7, 8.4),
       (40, -7.4, 7.8), (41, -6.9, 7), (42, -5.8, 5.7)]
BEDS = [(.16, .99, "efbd78"), (.48, .97, "c27645"), (.65, .97, "ffc989"),
        (1.1, .93, "a3462e"), (2.0, .89, "7e3940"), (2.25, .91, "db7952"),
        (2.9, .85, "b85533"), (3.8, .8, "7e3640"), (4.2, .81, "a74e37"),
        (4.9, .53, "603143"), (5.7, .49, "8e4241"), (6.8, .16, "412b3b")]
KEEL = (1.0, -11.6, 21.0)


def height(x, z):
    # Shallow leading edge, sloping runout, then a concave takeoff.
    return (-.173*z - .013*max(4-z, 0)**2 + .026*max(z-33, 0)**2
            + .028 * max(abs(x)-4.2, 0)**2)


def sweep(x, y, z, crossing_x):
    # Rake the leading edge across the flight path. A marginal landing can
    # glance down this edge instead of meeting the full width head-on.
    t = max(0, min(1, z/16))
    bend = (6.2*math.tanh((x-crossing_x)*.34) - .55) * (1 - t*t*(3 - 2*t))
    return x, y - .035*bend, z + bend


def point(x, z, lift=0):
    return (x, height(x, z) + lift, z)


def earth(x, z):
    strata = math.sin(x*.66 + z*.42 + .6*math.sin(z*.48)) + .3*math.sin(x*1.9-z*.72)
    return lerp(col("c05835"), col("ffe4ab"), .62 + .27*strata)


def check_closed(rock):
    # Each directed edge must have one neighbour running the other way.
    edges = Counter((rock.v[t[i-1]], rock.v[t[i]]) for t in rock.t for i in range(3))
    assert all(count == 1 and edges[b, a] == 1 for (a, b), count in edges.items()), rock.name


def ground(base, collider, rng, rim):
    rows = []
    for z, left, right in rim:
        row = [point(left, z), point(left*.68-1.3, z), point(-4.2, z),
               point(-2, z), point(0, z), point(2, z), point(4.2, z),
               point(right*.68+1.3, z), point(right, z)]
        if z == 0:
            row = [point(left + (right-left)*i/8, z) for i in range(9)]
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(8):
            pts = [a[i], b[i], b[i+1], a[i+1]]
            pigment = [earth(p[0], p[2]) for p in pts]
            if i in (0, 7) and a[0][2] > 1:
                pigment = [lerp(c, col("839b40"), .42 + .47*rng.random()) for c in pigment]
            base.poly(pts, pigment, up=UP)
            collider.poly(pts, col("sandstone"), up=UP)
    edge = rows[0][:-1] + [p[-1] for p in rows[:-1]] + rows[-1][:0:-1] + [p[0] for p in rows[:0:-1]]
    previous = edge
    flutes = [rng.uniform(.89, 1.09) for _ in edge]
    for depth, radius, pigment in BEDS:
        band = []
        for i, (x, y, z) in enumerate(edge):
            r = radius * (1 + (flutes[i]-1) * min(1, depth*.48))
            # The nose always recedes below the leading edge, even on a fluted bed.
            y -= depth*(1 + .08*math.sin(i*.91))
            y += (height(0, 21) - height(x, z)) * (1 - radius)
            band.append((x*r + .14*depth, y, 21 + (z-21)*min(r, 1 - .042*depth)))
        for i, a in enumerate(band):
            # Preserve the rim's winding all the way down. The concave beds
            # can face the centre as they turn under the overhang.
            pts = [previous[i-1], previous[i], a, band[i-1]]
            base.poly(pts, dim(col(pigment), flutes[i]**1.7))
        if depth == 3.8:
            waist = band
        previous = band
    for i, p in enumerate(previous):
        base.poly([previous[i-1], p, KEEL], col("483046"))
    # A short landing can skim the rounded edge and continue into the lower chute.
    # Keep the moving ball clear of the underside's small decorative ledges.
    for i, p in enumerate(edge):
        collider.poly([edge[i-1], p, waist[i], waist[i-1]], col("varnish"), inside=(0, -3, 21))
        collider.poly([waist[i-1], waist[i], KEEL], col("varnish"), up=(0, -1, 0))


def copse(base, rng, x, z, h, hand):
    y = height(x, z)
    elbow = (x-.09*h, y+.29*h, z+.07*h)
    knee = (x+.26*h*hand, y+.55*h, z+.20*h)
    base.rope((x, y-.2, z), elbow, .13*h, .11*h, col("673b28"))
    base.rope(elbow, knee, .10*h, .11*h, col("432b26"))
    for dx, dy, dz in [(-.48, .79, -.12), (.13, 1, .21), (.6, .65, .15), (.21, .68, -.24)]:
        tip = (knee[0] + dx*h, y+dy*h, z+dz*h)
        base.rope(knee, tip, h*.09, h*.065, col("663a29"))
        for _ in range(4):
            c = (tip[0]+rng.uniform(-.16, .16)*h, tip[1]+rng.uniform(-.08, .07)*h, tip[2]+rng.uniform(-.12, .12)*h)
            bush(base, rng, c, h*rng.uniform(.18, .35))


def bush(s, rng, c, size):
    tier = []
    for y, k in ((-.45, .48), (-.13, 1), (.32, .78), (.48, .36)):
        ring = []
        for i in range(6):
            a = math.tau*i/6
            r = k * size * rng.uniform(.77, 1.21)
            ring.append((c[0] + math.cos(a)*r, c[1] + (y+rng.uniform(-.08,.08))*size, c[2]+math.sin(a)*r))
        tier.append(ring)
    for i, color in enumerate(["16484b", "55974c", "bcd848"]):
        s.ring_solid(tier[i], tier[i+1], dim(col(color), rng.uniform(.88, 1.16)), caps=(i == 0, i == 2))


def wind_harvester(base, rng):
    # A salvaged turbine housing hangs from the outboard rock. Its open centre
    # and broken teeth sit entirely outside the path, with creepers overhead.
    hub = (-15.4, 1.1, 14.3)

    def arc(angle, radius, depth):
        x = radius*math.cos(angle)
        return (hub[0] + x + .28*depth, hub[1] + radius*math.sin(angle), hub[2] + depth - .28*x)

    cross = [(4.35, -.82), (4.65, -1.22), (5.48, -1.22), (5.81, -.82), (5.81, .92), (5.31, 1.24), (4.35, .77)]
    for i in range(32):
        if i in (16, 17, 18):
            continue
        angle = i * math.tau/32
        a = [arc(angle, *p) for p in cross]
        b = [arc(angle + math.tau/32, *p) for p in cross]
        if i in (15, 19):
            base.poly(b if i == 15 else a, col("804633"), inside=arc(angle+.1, 5.05, 0))
        for k, tone in enumerate(["805135", "f4b44d", "ffe3a7", "25606a", "428e89", "3e453f", "18383f"]):
            if k == 1 and i % 8 in (0, 1):
                tone = "a34225"
            base.poly([a[k-1], a[k], b[k], b[k-1]], col(tone), inside=arc(angle+.1, 5.05, 0))
        if i % 2 == 0:
            base.chunk(arc(angle, 5, -1.38), (.28, .25, .24), .25, i, col("54332a"), jitter=.1)
            root = arc(angle, 4.41, -.22)
            tip = arc(angle + .25, rng.uniform(2.4, 3.7), .44)
            base.rope(root, tip, .65, .53, col("3d8581"))
        if 5 <= i <= 11:
            bush(base, rng, arc(angle, 5.63, -.32), rng.uniform(.75, 1.24))
            x, y, z = arc(angle, 5.17, -1.32)
            for k in range(rng.randint(3, 9)):
                base.chunk((x+.09*k, y-.47*k, z), (.47, .66, .52), .48*k, i*23+k, col("739d36"), top=.61)


def gardens(base, grasses, rng, rim_rows, leeward):
    if leeward:
        wind_harvester(base, rng)
        copse(base, rng, 8.9, 28.3, 6.2, 1)
        copse(base, rng, -8.4, 7.4, 2.7, -1)
    else:
        copse(base, rng, 9.4, 15.5, 5.1, 1)
        copse(base, rng, -9.6, 29.6, 3.7, -1)
        copse(base, rng, 8.6, 18.2, 2.6, 1)
    for i, (z, left, right) in enumerate(rim_rows[2:-2]):
        for hand, rim in ((-1, left), (1, right)):
            bush(base, rng, point(.965*rim, z, .12), rng.uniform(.53, 1.39))
            for k in range(2):
                x = rim - hand*rng.uniform(1.2, 2.9)
                p = point(x, z + rng.uniform(-.4, .4), -.07)
                base.chunk(p, (.64, rng.uniform(.07, .29), .42), .6*k, 42*i+k,
                           col(rng.choice(["953f29","e7994c","efd8a1"])), top=.69)
            for k in range(3):
                x = rim - hand*rng.uniform(.2, 1.8)
                p = point(x, z+rng.uniform(-.55, .55), -.1)
                grasses.tuft(p, rng.uniform(.5, 1.06), 3, col(rng.choice(["aec648","decc59","8aaa39"])), i*11+k)
            if i%3 == 0:
                for k in range(6):
                    x = rim + hand*(.12 + .04*k)
                    base.chunk((x, height(rim,z)-.47*k, z+.11*k), (.64-.045*k,.72,.65), .3*k, i*12+k,
                               col("9cac37" if k%2 else "537331"), jitter=.7, top=.76)


def inlay(s, leeward):
    # Inlaid copper pins and two long, split feathers on the worn top stone.
    for hand in [-1, 1]:
        for k in range(2 if leeward else 3):
            z = 27.2 + k*1.4
            a, b = hand*.34, hand*3.4
            s.poly([point(a,z,.014), point(b,z-1.4,.014), point(b,z-.93,.014), point(a,z+.43,.014)],
                   col("fff2b1" if k else "793d2f"), up=UP)
        for i in range(5, 34, 4 if leeward else 3):
            a = hand*3.92
            b = hand*4.08
            s.poly([point(a,i,.012), point(a,i+1.2,.012), point(b,i+1.2,.012), point(b,i,.012)], col("c86b32"), up=UP)
        for z in [5, 12, 19, 26, 33]:
            for r, tone in [(.31, "694031"), (.2, "fab652")]:
                p = point(hand*3.9, z, .009 if r > .25 else .015)
                s.poly([(p[0]+r*math.cos(i*.785), p[1]-.173*r*math.sin(i*.785), z+r*math.sin(i*.785)) for i in range(8)], col(tone), up=UP)


def build(out, recipe, leeward):
    rng = random.Random(722 if leeward else 572)
    rim = [(z, -r-1.0, -l) for z, l, r in RIM] if leeward else RIM
    base, collider, grasses, trims = [Surf(recipe + end) for end in ["", "-col", "_detail1", "_detail2"]]
    ground(base, collider, rng, rim)
    check_closed(base)
    check_closed(collider)
    gardens(base, grasses, rng, rim, leeward)
    inlay(trims, leeward)
    for surface in (base, collider, grasses, trims):
        surface.v = [sweep(*p, -1.8 if leeward else 0) for p in surface.v]
    for name, surfaces, budget in [(recipe, [(base, "elastomer"), (collider, None)], (8000,24000)),
                                  (grasses.name, [(grasses,"elastomer")], (1500,3000)),
                                  (trims.name, [(trims,"elastomer")], (1500,3000))]:
        row = export(name, surfaces, out)
        print(recipe, row["meshes"])
        for key, cap in zip(["tris", "verts"], budget):
            assert sum(part[key] for part in row["meshes"].values()) <= cap


if __name__ == "__main__":
    target = Path(sys.argv[sys.argv.index("--")+1]) if "--" in sys.argv else MODELS
    build(target, "windward_mesa", False)
    build(target, "leeward_mesa", True)
