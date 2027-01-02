"""A small climbing kiln seen across the park: far_kiln.glb. Five chambers, each a step over the last, rows of holes that glow and
a chimney at the upper end. 40 m along x, both long sides alike. It stands on y = 0, its feet reach 12 m down.

Run: python3 far_kiln.py --out <glb_dir>
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import _kilns_common as kc  # noqa: E402

LONG, HALF, UNDER = 7.0, 4.2, -12.0


def build(to):
    kc.reset()
    root = kc.make_root("far_kiln")
    part = kc.Part("FarKiln")
    n = 8
    for i in range(5):
        x0, x1, up = -20.0 + i * LONG, -20.0 + (i + 1) * LONG, i * 1.9
        arc = [(math.cos(math.pi * k / n) * HALF, 2.6 + up + math.sin(math.pi * k / n) * 3.4) for k in range(n + 1)]
        line = [(HALF, UNDER)] + arc + [(-HALF, UNDER)]
        long = 0.0
        for (z0, y0), (z1, y1) in zip(line, line[1:]):
            step = math.hypot(z1 - z0, y1 - y0)
            out = (0.0, z0 - z1, y1 - y0)
            soot = [min(1.0, 0.25 + 0.5 * max(0.0, (y - up) / 6.0)) for y in (y0, y0, y1, y1)]
            part.face("fired_brick", [(x0, y0, z0), (x1, y0, z0), (x1, y1, z1), (x0, y1, z1)], out, [(x0, long), (x1, long), (x1, long + step), (x0, long + step)],
                      [(0.4 if out[1] > 2.0 else 0.0, 0.0, s) for s in soot])
            long += step
        for x, way in ((x0, -1.0), (x1, 1.0)):
            for (z0, y0), (z1, y1) in zip(line, line[1:]):
                part.face("fired_brick", [(x, 2.6 + up, 0.0), (x, y0, z0), (x, y1, z1)], (way, 0.0, 0.0), None, (0.0, 0.0, 0.5))
        for side in (-1.0, 1.0):
            for k in range(4):
                part.block("ember_hole", (x0 + 1.0 + k * 1.7, 2.0 + up, side * HALF), (0.62, 0.62, 0.24))
            # A small stoking door in every chamber.
            part.block("soot_brick", (x0 + LONG * 0.5, up - 0.4, side * HALF), (1.7, 2.6, 0.5), 0.0, 0.0, (0, 0, 0.9))
            part.block("ember_hole", (x0 + LONG * 0.5, up - 0.9, side * (HALF + 0.1)), (0.9, 1.2, 0.36))
        part.block("fired_brick", (x0 + 0.2, 3.0 + up, 0.0), (0.6, 4.6, HALF * 2.0 + 0.7), 0.0, 0.0, (0.2, 0.0, 0.4))
    part.block("fired_brick", (17.0, 3.0, 0.0), (4.2, 30.0, 5.0), 0.0, 0.0, (0.1, 0.0, 0.4))
    segs, rings = 10, [(17.5, 1.75), (27.0, 1.2), (27.0, 1.5), (27.8, 1.5), (27.8, 0.9)]
    for (y0, r0), (y1, r1) in zip(rings, rings[1:]):
        for k in range(segs):
            a = [math.tau * (k + e) / segs for e in (0, 1)]
            m = (a[0] + a[1]) * 0.5
            out = (0.0, 1.0 if r1 < r0 else -1.0, 0.0) if y0 == y1 else (math.cos(m), 0.0, math.sin(m))
            part.face("fired_brick", [(17.0 + math.cos(t) * r, y, math.sin(t) * r) for t, y, r in ((a[0], y0, r0), (a[1], y0, r0), (a[1], y1, r1), (a[0], y1, r1))], out,
                      [(a[0] * 1.5, y0), (a[1] * 1.5, y0), (a[1] * 1.5, y1), (a[0] * 1.5, y1)], [(0.0, 0.0, min(1.0, 0.3 + (y - 17.5) / 12.0)) for y in (y0, y0, y1, y1)])
    part.block("ember_hole", (17.0, 27.77, 0.0), (1.8, 0.1, 1.8))
    part.build(root)
    kc.save(root, "far_kiln", to)


if __name__ == "__main__":
    build(sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None)
