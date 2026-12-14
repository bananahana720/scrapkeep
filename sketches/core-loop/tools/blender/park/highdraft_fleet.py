"""Wind collectors, salvage kites and the ferry undercarriage, in Godot metres.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/park/highdraft_fleet.py
The tug faces +Z. The ferry cradle hangs below a 14 x 2 x 14 m moving deck.
"""
import math
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyislands import MODELS, Surf, col, dim, export

DARK = col("203244")
PETROL = col("306375")
TRIM = col("f6c373")
COPPER = col("b35a35")
CLOTH = col("fff1c3")
SAFFRON = col("ff7528")
GLASS = col("6bd7d8")


def fan(s, at, radius):
    """Bell-mouthed engine, sunken blades and a copper rim."""
    x, y, z = at

    def point(t, r, h):
        return x + radius*r*math.cos(t), y + radius*h, z + radius*r*math.sin(t)

    for i in range(12):
        a, b = i*math.tau/12, (i+1)*math.tau/12
        lip = (point(a, .91, -.35), point(a, 1, .18), point(a, .72, .21), point(a, .64, -.24))
        rim = (point(b, .91, -.35), point(b, 1, .18), point(b, .72, .21), point(b, .64, -.24))
        for k, shade in enumerate((PETROL if i % 3 else COPPER, TRIM, DARK, DARK)):
            j = (k+1) % 4
            s.poly([lip[k], rim[k], rim[j], lip[j]], shade, inside=point((a+b)*.5, .8, -.06))
        if i % 2 == 0:
            s.poly([point(a, .06, 0), point(a+.2, .76, -.1), point(b+.4, .73, .05)], GLASS, up=(0, 1, 0))
    s.cone((x, y-radius*.25, z), radius*.24, radius*.54, 6, COPPER, r_top=radius*.15, base=True)


def ferry():
    s = Surf("Cradle")
    # The high rim ends below the ride plane. The flight deck and its collision
    # stay in the moving platform, so a recovered ball always has a clear exit.
    for side in (-1, 1):
        for a in (-1, 1):
            fan(s, (side*4.73, -1.43, a*4.76), 2.37)
            s.box((side*4.7, -.94, a*6.99), (4.54, 1.25, .18), PETROL)
            for i in (-1, 1):
                s.box((side*4.7+i*1.56, -.88, a*7.13), (.32, 1.18, .21), TRIM)
        s.box((side*6.95, -.9, 0), (.32, 1.13, 13.4), DARK)
        for z in (-4.6, 0, 4.6):
            s.box((side*7.06, -1.08, z), (.22, 1.55, 1.04), COPPER)
            s.box((side*7.2, -.7, z), (.14, .52, .67), GLASS)
        s.rope((side*6.8, -.73, 0), (side*1.6, -3.35, 0), .9, .55, COPPER)
    s.cone((0, -3.44, 0), 2.7, 2.54, 8, PETROL, r_top=4.04, base=True)
    s.cone((0, -3.8, 0), 1.55, .51, 8, TRIM, r_top=2.66, base=True)
    return s


def kite():
    s = Surf("Salvager")
    # A rusted fishing hull, a glazed wheelhouse, and a scrap load slung in a net.
    previous = None
    for z, y, r, shade in [(-7, .5, .48, COPPER), (-4, 0, 1.68, PETROL),
                            (1, -.3, 2.05, DARK), (4, -.03, 1.81, COPPER),
                            (5.3, .36, 1.1, TRIM), (6.6, 1.1, .3, SAFFRON)]:
        ring = [(x*r, y+h*r, z) for x, h in [(-1, .5), (1, .5), (.86, -.2), (.34, -.88), (-.34, -.88), (-.86, -.2)]]
        if previous:
            s.ring_solid(previous, ring, shade, caps=(z == -4, z == 6.6))
        previous = ring
    s.cone((0, .2, 2.3), 1.85, 1.54, 8, GLASS, r_top=1.43)
    s.cone((0, 1.66, 2.3), 1.58, .42, 8, PETROL, r_top=1.26)
    for side in (-1, 1):
        s.rope((0, .18, .6), (side*6.5, 1.5, .1), .74, .9, PETROL)
        fan(s, (side*6.2, 1.52, .24), 2.4)
        # The canopy swells between its battens and trails back to split tips.
        prev = None
        for i, (x, y, fore, aft) in enumerate([(0, 6.4, 4.7, -5.4), (1.7, 6.5, 4.2, -5.1),
                (4, 6.1, 3.4, -5.3), (7.2, 5.7, 2.5, -6.5), (8.1, 5.3, 2.1, -6.8),
                (10.7, 4.2, .5, -7.7), (12.5, 3.1, -1, -8.2), (14.8, 1.1, -6.2, -9.8)]):
            rib = [(side*x, y-1.1, fore), (side*x, y, fore*.65+aft*.35),
                   (side*x, y-.4, fore*.25+aft*.75), (side*x, y-1.44, aft)]
            if prev:
                shade = (CLOTH, SAFFRON, SAFFRON, CLOTH, SAFFRON, COPPER, DARK)[i-1]
                for k in range(3):
                    paint = dim(shade, (1.0, .92, .76)[k])
                    s.poly([prev[k], prev[k+1], rib[k+1], rib[k]], paint, up=(0, 1, 0))
                s.rope(prev[0], rib[0], .21, .24, DARK)
            if i in (2, 4, 6):
                s.rope(rib[0], (side*1.65, .03, 1.9), .14, .16, DARK)
                s.rope(rib[-1], (side, .1, -4), .14, .16, DARK)
            prev = rib
        for z in (-2.65, 1.0):
            s.rope((side*1.63, -.31, z), (side*1.48, -4.28, z), .16, .16, TRIM)
        s.box((side*1.33, -4.73, -.85), (.32, 1.62, 4.61), COPPER)
    s.box((0, -4.92, -.82), (2.8, 1.45, 4.4), PETROL)
    s.box((0, -4.85, -.8), (2.92, 1.42, .59), TRIM)
    s.rope((0, .28, -.33), (0, 6.57, -.33), .32, .36, DARK)
    return s


def harp():
    """Broken tidal wind collector. The missing arc leaves two frayed guy-lines."""
    s = Surf("WindHarp")

    def hub(a, r, z):
        # The displaced upper rim leans against the prevailing wind.
        return math.cos(a)*r, 72 + math.sin(a)*r, z - math.sin(a)*r*.21

    for r, width, depth, start, end in [(36, 3.3, 7, 3.4, 8.91), (29, 1.12, 3, 4.05, 9.1)]:
        for i in range(32):
            a, b = start+(end-start)*i/32, start+(end-start)*(i+1)/32
            if i in (10, 11, 12) and r < 32:
                continue
            rings = [[hub(t, rr, z) for rr, z in [(r, -depth/2), (r+width, -depth/2),
                     (r+width, depth/2), (r, depth/2)]] for t in (a, b)]
            s.ring_solid(*rings, TRIM if i % 8 == 6 else (COPPER if i % 8 == 5 else PETROL),
                         caps=(i == 0, i == 31))
            if i % 4 == 1 and r > 32:
                s.rope(hub(a, 28, 0), hub(a, 43, 0), 3.6, 2.45, COPPER)
    # Tattered fabric stays stretched between the surviving vanes.
    for i in (0, 1, 3, 4, 5, 7, 9):
        a = math.tau*i/10 + .08
        s.rope(hub(a, 0, 0), hub(a, 28, 0), 2.3, 1.8, DARK)
        s.poly([hub(a, 5, 0), hub(a, 26, 0), hub(a+.29, 24, 2.8), hub(a+.36, 18, 4.1)],
               SAFFRON if i in (3, 7) else CLOTH, up=(0, 0, 1))
    s.sphere((0, 72, 0), 6.7, 4, 8, [PETROL, TRIM, COPPER, PETROL])
    for sign in (-1, 1):
        s.cone((sign*8, 7, 6), 5.9, 37, 7, DARK, r_top=3.4, base=True)
        s.rope((sign*8, 36, 6), (sign*29, 52, 3.8), 4.8, 2.9, PETROL)
        s.rope((sign*11, 13, 9), (sign*4, 72, 8), 1.26, .86, COPPER)
        for i in (0, 1):
            tip = hub(8.91 if i == 0 else 3.4, 37, sign*2.8)
            s.rope(tip, (tip[0]-2.2, tip[1]-8-sign*3.1-i*3, tip[2]+.7), .64, .76, DARK)
    # Broken red keels and the remaining pressure drums.
    for x, z, h, radius in ((0, 0, 53, 17), (12, -3, 30, 10), (-13, 4, 42, 8)):
        s.cone((x-2, 14-h, z), radius*.16, h*.68, 7, col("733839"), x*.18, radius*.86, True)
        s.cone((x, 14-h*.32, z), radius*.86, h*.32, 7, col("b25135"), x*.18, radius)
        s.cone((x, 14, z), radius*1.06, 2.7, 7, col("f5934f"), x*.18, radius)
    s.cone((0, 15, 0), 17, 5.4, 12, PETROL, r_top=14)
    s.cone((0, 20, 0), 13.8, 2.3, 12, TRIM, r_top=14)
    return s


if __name__ == "__main__":
    out = Path(sys.argv[sys.argv.index("--")+1]) if "--" in sys.argv else MODELS.parent / "highdraft"
    for file, shapes, limit in (("wind_fleet", (kite, harp), 2400), ("ferry_cradle", (ferry,), 1000)):
        row = export(file, [(shape(), "windwork") for shape in shapes], out)
        print(row["meshes"])
        assert sum(mesh["tris"] for mesh in row["meshes"].values()) <= limit
