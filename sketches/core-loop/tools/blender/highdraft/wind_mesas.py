"""Eroded, hanging sandstone formations for the Highdraft's distant skyline.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/highdraft/wind_mesas.py
Append -- --horizon to export wind_horizon.glb.
The close formations retain their fluting. The horizon uses a second,
coarser pair with the same silhouettes and a handful of large crowns.
"""

import math
from pathlib import Path
import random
import sys

import bmesh
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import common


# Elevation, radius and exposed bed. Flutes run up through the different beds.
SHELF = [
    (0, .18, "654052"), (.07, .32, "79434c"), (.11, .34, "513544"), (.16, .51, "9a5342"),
    (.27, .55, "7b4141"), (.30, .66, "c17a50"), (.37, .72, "a85640"), (.56, .78, "8e4a3d"),
    (.59, .87, "d89460"), (.64, .91, "c37954"), (.69, .89, "92493d"), (.70, .93, "b96643"),
    (.86, .95, "9d523a"), (.89, 1, "cf8052"), (.95, 1.02, "ecad72"), (1, .96, "dfab70"),
]
TOWER = [
    (0, .34, "5f3841"), (.12, .59, "90463b"), (.25, .64, "ad5940"), (.29, .84, "d28c62"),
    (.37, .9, "994639"), (.41, .99, "bd6748"), (.52, 1, "a95641"), (.71, .93, "bd6c4b"),
    (.76, .93, "97402e"), (.78, .89, "d48757"), (.89, .91, "b9643e"), (.91, .98, "d88852"),
    (.97, .98, "efb575"), (1, .91, "d5a766"),
]
RIB = [
    (0, .23, "50313b"), (.18, .68, "854338"), (.24, .78, "ba6649"),
    (.58, .91, "a05a3d"), (.72, 1, "c57649"), (.77, .87, "8b4d37"),
    (.95, .95, "cf814d"), (1, .79, "efb57c"),
]


def stack(part, rng, origin, radii, beds, n):
    x, y, z = origin
    rx, ry, h = radii
    lean = rng.uniform(-.23, .23)
    outline = []
    for i in range(n):
        a = math.tau * (i + rng.uniform(-.20, .20)) / n
        r = rng.uniform(.81, 1.08) / (abs(math.cos(a)) ** 4 + abs(math.sin(a)) ** 4) ** .25
        r *= 1.0 + .12 * math.sin(3 * a + lean * 7) + .08 * math.cos(5 * a)
        outline.append((math.cos(a) * r, math.sin(a) * r, rng.uniform(.81, 1.1), rng.uniform(-.026, .026)))
    rows = []
    for t, radius, _ in beds:
        row = []
        for u, v, shade, slope in outline:
            jitter = rng.uniform(-.046, .046)
            px = x + rx * (u * (radius + jitter) + lean * (1 - t))
            py = y + ry * v * (radius + jitter)
            pz = z + h * (t + slope + .044 * u - .023 * v)
            row.append(part.bm.verts.new((px, py, pz)))
        rows.append(row)
    # Replace the flat chopped bottom polygon with a fractured hanging rock keel so distant
    # floating pillars taper organically into craggy undercut roots instead of clipped slabs.
    keel_cols = ("513544", "3a2534")
    prev = rows[0]
    cx = sum(v.co.x for v in prev) / n
    cy = sum(v.co.y for v in prev) / n
    base_z = sum(v.co.z for v in prev) / n
    ring = []
    for i in range(n):
        v0 = prev[i].co
        jag = rng.uniform(0.72, 1.24)
        px = cx + (v0.x - cx) * 0.56 * jag
        py = cy + (v0.y - cy) * 0.56 * jag
        pz = base_z - h * 0.08 * rng.uniform(0.72, 1.24)
        ring.append(part.bm.verts.new((px, py, pz)))
    col = common.srgb(keel_cols[0])
    for i in range(n):
        f = part.bm.faces.new((ring[i - 1], ring[i], prev[i], prev[i - 1]))
        shade = outline[i][2] * rng.uniform(0.84, 1.0)
        part.paint([f], "paint", tuple(min(1, c * shade) for c in col))
    tip = part.bm.verts.new((cx + rng.uniform(-0.12, 0.12) * rx,
                             cy + rng.uniform(-0.12, 0.12) * ry,
                             base_z - h * 0.16))
    tip_col = common.srgb(keel_cols[1])
    for i in range(n):
        f = part.bm.faces.new((tip, ring[i], ring[i - 1]))
        shade = rng.uniform(0.78, 0.96)
        part.paint([f], "paint", tuple(min(1, c * shade) for c in tip_col))
    for j, (lo, hi) in enumerate(zip(rows, rows[1:])):
        for i in range(n):
            f = part.bm.faces.new((lo[i-1], lo[i], hi[i], hi[i-1]))
            gain = outline[i][2] * rng.uniform(.93, 1.04)
            part.paint([f], "paint", tuple(min(1, c * gain) for c in common.srgb(beds[j][2])))
    part.paint([part.bm.faces.new(rows[-1])], "paint", beds[-1][2])
    return [v.co.copy() for v in rows[-1]]


def leaves(part, rng, p, width, height):
    faces = part.ico("paint", 1, loc=p, scale=(width, .84 * width, height),
                     rot=(0, rng.uniform(-.24, .24), rng.random() * 2),
                     color=rng.choice(["628141", "4b7142", "527343", "37594a"]))
    part.jitter(faces, rng, height * .21)
    part.paint([f for f in faces if f.calc_center_median().z > p[2] + height * .26],
               "paint", rng.choice(["b2bd51", "98ad4f", "819f46"]))


def juniper(part, rng, x, y, z, size):
    def at(u, v, w):
        return Vector((x + u * size, y + v * size, z + w * size))
    joint = at(.25, 0, .57)
    part.rod("paint", at(0, 0, -.14), joint, .095 * size, 6, "453536", r2=.063 * size)
    for u, v, w in ((-.19, 0, .81), (.51, 0, 1.15), (.84, .19, .74)):
        tip = at(u, v, w)
        part.rod("paint", joint, tip, .06 * size, 5, "574039", r2=.03 * size)
        for k in range(4):
            leaves(part, rng, at(u + rng.uniform(-.25, .25), v + rng.uniform(-.19, .19),
                                 w + rng.uniform(-.11, .1)), size * rng.uniform(.22, .37), size * .16)


def cap(part, rng, rim, groups):
    for i in groups:
        p = rim[i].copy()
        for k in range(4):
            leaves(part, rng, p.lerp(rim[i-1], k * .25), rng.uniform(3, 6), rng.uniform(2.2, 4.0))
        for k in range(rng.randint(2, 6)):
            p += Vector((rng.uniform(-.5, .8), .1, -3.7))
            leaves(part, rng, p, rng.uniform(1.3, 3.1), 3.5)


def build(part, rng, large):
    if large:
        rim = stack(part, rng, (0, 0, 0), (65, 46, 87), SHELF, 32)
        stack(part, rng, (-22, 11, 48), (26, 23, 94), TOWER, 18)
        stack(part, rng, (-40, 1, 55), (11, 20, 70), TOWER, 12)
        stack(part, rng, (14, 13, 73), (12, 18, 30), TOWER, 12)
        stack(part, rng, (54, -1, 23), (19, 25, 52), TOWER, 13)
        cap(part, rng, rim, [3, 9, 13, 21, 24, 29])
        juniper(part, rng, 34, -17, 87, 24)
        juniper(part, rng, -31, 10, 137, 14)
        stack(part, rng, (34, 25, -16), (16, 14, 94), RIB, 11)
        stack(part, rng, (-35, -28, -5), (15, 14, 103), RIB, 9)
        stack(part, rng, (-49, 31, 25), (9, 12, 83), RIB, 9)
        stack(part, rng, (22, -35, 13), (13, 14, 54), RIB, 9)
        stack(part, rng, (-4, 27, 26), (10, 13, 101), RIB, 8)
    else:
        rim = stack(part, rng, (0, 0, 0), (25, 28, 124), TOWER, 20)
        stack(part, rng, (20, 2, 16), (14, 17, 63), SHELF, 12)
        stack(part, rng, (-18, 3, 31), (11, 15, 79), TOWER, 10)
        cap(part, rng, rim, [0, 9, 14])
        stack(part, rng, (-3, 19, -13), (14, 12, 99), RIB, 10)
        stack(part, rng, (22, -12, 20), (9, 13, 91), RIB, 9)
        stack(part, rng, (-18, -20, 2), (12, 11, 62), RIB, 10)
        stack(part, rng, (32, 7, 35), (8, 9, 59), RIB, 8)
    for k in range(8):
        rad = (72 if large else 34) * rng.uniform(.55, 1.3)
        theta = rng.random() * math.tau
        pos = (math.cos(theta) * rad, math.sin(theta) * rad, rng.uniform(-7, 45))
        r = rng.uniform(1, 5)
        faces = part.ico("paint", r, loc=pos, scale=(.86, .72, rng.uniform(.95, 2.5)), color="9c5741")
        part.jitter(faces, rng, .3 * r)
    bmesh.ops.recalc_face_normals(part.bm, faces=list(part.bm.faces))


def horizon(part, rng, large):
    # Keep the sharp breaks of the major beds, the split spires and the
    # hanging groves. Smaller flutes would occupy less than a pixel out here.
    tower = [TOWER[i] for i in (0, 2, 3, 6, 10, 12, 13)]
    shelf = [SHELF[i] for i in (0, 3, 5, 7, 8, 12, 14, 15)]
    rib = [RIB[i] for i in (0, 2, 3, 4, 6, 7)]
    if large:
        rim = stack(part, rng, (0, 0, 0), (65, 46, 87), shelf, 15)
        peak = stack(part, rng, (-22, 11, 48), (26, 23, 94), tower, 10)
        stack(part, rng, (-40, 1, 55), (11, 20, 70), tower, 6)
        stack(part, rng, (14, 13, 73), (12, 18, 30), rib, 6)
        stack(part, rng, (54, -1, 23), (19, 25, 52), rib, 7)
        stack(part, rng, (34, 25, -16), (16, 14, 94), rib, 6)
        stack(part, rng, (-35, -28, -5), (15, 14, 103), rib, 6)
        stack(part, rng, (22, -35, 13), (13, 14, 54), rib, 6)
        for p in (rim[1], rim[5], rim[8], rim[10], rim[14], peak[4]):
            leaves(part, rng, p, 7, 4)
            leaves(part, rng, p - Vector((0, 0, 4)), 4, 7)
        joint = Vector((36, -17, 99))
        part.rod("paint", (34, -17, 81), joint, 2.8, 4, "453536", r2=1.8)
        for d in [(-7, 1, 5), (1, 0, 10), (10, 2, 3)]:
            tip = joint + Vector(d)
            part.rod("paint", joint, tip, 1.8, 3, "574039", r2=1)
            leaves(part, rng, tip, 9, 4.8)
    else:
        rim = stack(part, rng, (0, 0, 0), (25, 28, 124), tower, 10)
        stack(part, rng, (20, 2, 16), (14, 17, 63), shelf, 7)
        stack(part, rng, (-18, 3, 31), (11, 15, 79), tower, 6)
        stack(part, rng, (-3, 19, -13), (14, 12, 99), rib, 6)
        stack(part, rng, (-18, -20, 2), (12, 11, 62), rib, 6)
        for p in (rim[0], rim[4], rim[7]):
            leaves(part, rng, p, 5, 4.6)
    bmesh.ops.recalc_face_normals(part.bm, faces=list(part.bm.faces))


def main():
    common.reset()
    distant = "--horizon" in sys.argv
    root = common.empty("WindHorizon" if distant else "WindMesas")
    for name, seed in (("Mesa", 6138), ("Needle", 9203)):
        part = common.Part(name)
        make = horizon if distant else build
        make(part, random.Random(seed), name == "Mesa")
        obj = part.to_object(parent=root)
        print(name, "triangles", len(obj.data.polygons))
    filename = "wind_horizon.glb" if distant else "wind_mesas.glb"
    path = common.args()["out"] or str(Path(common.MODELS) / "highdraft" / filename)
    common.export(root, path)


if __name__ == "__main__":
    main()
