"""Headless recipe for the barge skin: barge.glb, barge_detail1.glb, barge_detail2.glb (KC9, PARK.md section 4, recipe `barge`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_barge_ref.png`):
- Warm pale 4-slab poured-concrete deck with recessed cross expansion joints at y = 1.0
- Segmented riveted dark-iron C-channel gunwale collar with recessed warm-amber inner edge markers
  and 4 bolted domed hammered-copper corner mooring bollards
- Weathered concrete hull plating with vertical welded plate ribs, watertight hammered-copper rub-rail
  strake, and 3 cast-iron flanged cleat brackets per broadside/bow
- Paired hanging torus rubber tyre fenders suspended by vertical iron chains and eye-hooks
- Twin large flared circular dark-iron stern thruster shrouds (-X) with concentric inner baffle rings
  and mounting flanges

Origin at collider centre, +Y up, plan ~15.6 m square (within 14..16 m), flat deck at y = 1.0,
rim <= 2.18 (test asserts <= 2.2), hull bottom at y = -3.6. Class `landform` base, `detail` shells.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/barge.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _park as pk
import polish

T = {
    **pk.TONES,
    "deck_slab": "bcb5a2",
    "deck_groove": "4c4a45",
    "hull_lt": "aba596",
    "hull_mid": "8c887d",
    "hull_dk": "636058",
    "iron": "2a2724",
    "iron_hi": "433e39",
    "iron_rim": "554f48",
    "copper": "b77843",
    "copper_hi": "c98c57",
    "copper_dk": "85512b",
    "rubber": "1e2221",
    "amber": "e5a044",
    "soot": "1b1c1b",
}

SEG = 4
SEAM = 0.002
FLOOR = 1.0

# Hull curvature tapering smoothly down to y = -3.6
HULL = [
    (3.6, 2.2, -3.6, "hull_dk"),
    (5.5, 2.6, -3.15, "hull_mid"),
    (6.65, 2.8, -2.15, "hull_lt"),
    (7.2, 2.8, -0.85, "hull_mid"),
    (7.42, 2.8, 0.35, "hull_lt"),
    (7.48, 2.8, 1.32, "hull_mid"),
]
# Stepped riveted C-channel iron gunwale collar (top <= 1.96)
RIM = [
    (7.62, 2.84, 1.38),
    (7.64, 2.84, 1.94),
    (7.04, 2.30, 1.94),
    (7.04, 2.30, 1.72),
    (7.10, 2.34, 1.68),
    (7.10, 2.34, 1.54),
    (7.04, 2.30, 1.50),
]
WALL = (7.04, 2.30, 1.48, FLOOR)


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.03,
        bevel_angle=34.0,
        bevel_min=0.22,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.18,
        ao_strength=0.42,
        edge=0.16,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "barge": {"bevel": 0.03, "subsurf": 0},
        "barge_detail1": {"bevel": 0.0, "subsurf": 0},
        "barge_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def closed_band(s, h, r, y0, y1, out, color, inset=0.04):
    """Watertight closed rectangular-section strake wrapping the hull perimeter."""
    rings = [
        pk.plan(h, r, y0, SEG, -inset),
        pk.plan(h, r, y0, SEG, out),
        pk.plan(h, r, y1, SEG, out),
        pk.plan(h, r, y1, SEG, -inset),
    ]
    n = len(rings[0])
    verts = [v for ring in rings for v in ring]
    faces = [
        (k * n + i, k * n + (i + 1) % n, ((k + 1) % 4) * n + (i + 1) % n, ((k + 1) % 4) * n + i)
        for k in range(4)
        for i in range(n)
    ]
    s.add(verts, faces, color)


def torus_tire(s, center, axis_dir, major_r, minor_r, maj_segs, min_segs, color):
    """Closed watertight torus rubber tyre fender oriented with hole along axis_dir."""
    c = Vector(center)
    d = Vector(axis_dir).normalized()
    up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
    u = d.cross(up).normalized()
    v = d.cross(u).normalized()
    verts = []
    for i in range(maj_segs):
        a = math.tau * i / maj_segs
        ca, sa = math.cos(a), math.sin(a)
        rad_dir = u * ca + v * sa
        ring_c = c + rad_dir * major_r
        for j in range(min_segs):
            b = math.tau * j / min_segs
            pt = ring_c + (rad_dir * math.cos(b) + d * math.sin(b)) * minor_r
            verts.append(tuple(pt))
    faces = []
    for i in range(maj_segs):
        ni = (i + 1) % maj_segs
        for j in range(min_segs):
            nj = (j + 1) % min_segs
            faces.append((i * min_segs + j, ni * min_segs + j, ni * min_segs + nj, i * min_segs + nj))
    s.add(verts, faces, color)


def hollow_nozzle(s, x_base, x_lip, y, z, r_out0, r_out1, r_in0, r_in1, n, color_out, color_in):
    """Watertight flared circular stern thruster shroud with recessed inner exhaust throat."""
    aa = pk.around(n)
    # 5-ring closed revolved profile around X axis: outer base -> outer lip -> inner lip -> deep throat -> back cap
    prof = [
        (x_base, r_out0, color_out),
        (x_lip, r_out1, color_out),
        (x_lip, r_in1, color_in),
        (x_base + 0.08, r_in0, color_in),
        (x_base, r_in0 * 0.35, color_in),
    ]
    verts = []
    colors = []
    for x, r, col in prof:
        for a in aa:
            verts.append((x, y + r * math.cos(a), z + r * math.sin(a)))
            colors.append(col)
    faces = []
    for k in range(len(prof) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    # Cap base ring (outer base to inner core) and cap inner core
    base_k = len(prof) - 1
    for i in range(n):
        j = (i + 1) % n
        faces.append((base_k * n + i, base_k * n + j, j, i))
    s.add(verts, faces, colors=colors)


def shell(s):
    rows = [((h, r, y), t) for h, r, y, t in HULL]
    rows.append(((HULL[-1][0], HULL[-1][1], HULL[-1][2] + SEAM), "iron"))
    for idx, row in enumerate(RIM):
        # Recessed inner gunwale channel gets warm amber marker tone
        tone = "amber" if idx in (4, 5) else ("iron_hi" if idx in (1, 2) else "iron")
        rows.append((row, tone))
    h, r, y1, y0 = WALL
    rows += [
        ((h, r, y1), "hull_lt"),
        ((h, r, y0 + 0.06), "hull_mid"),
        ((h, r, y0), "deck_slab"),
    ]
    rings = [pk.plan(*row, seg=SEG) for row, _ in rows]
    n = len(rings[0])
    verts = [v for ring in rings for v in ring]
    colors = [T[t] for _, t in rows for _ in range(n)]
    faces = [
        (k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i)
        for k in range(len(rings) - 1)
        for i in range(n)
    ]
    faces += [tuple(reversed(range(n))), tuple(range((len(rings) - 1) * n, len(rings) * n))]
    s.add(verts, faces, colors=colors)


def perimeter(h, r, y, count, start=0.0):
    """Points evenly spaced by arc length on the rounded square, each with its outward normal in XZ."""
    c = h - r
    straight, arc = 2 * c, math.pi * r / 2
    total = 4 * (straight + arc)
    out = []
    for k in range(count):
        d = (start + k * total / count) % total
        side, d = int(d // (straight + arc)), d % (straight + arc)
        ang = side * math.pi / 2
        nrm = (math.cos(ang), math.sin(ang))
        tan = (-nrm[1], nrm[0])
        if d < straight:
            p = (nrm[0] * h + tan[0] * (d - c), nrm[1] * h + tan[1] * (d - c))
            nn = nrm
        else:
            a = ang + (d - straight) / r
            cc = (nrm[0] * c + tan[0] * c, nrm[1] * c + tan[1] * c)
            nn = (math.cos(a), math.sin(a))
            p = (cc[0] + nn[0] * r, cc[1] + nn[1] * r)
        out.append(((p[0], y, p[1]), (nn[0], 0.0, nn[1])))
    return out


def hull_at(y):
    for (h0, r0, y0, _), (h1, r1, y1, _) in zip(HULL, HULL[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            return h0 + (h1 - h0) * t - 0.01, r0 + (r1 - r0) * t
    raise ValueError(y)


def base(s):
    shell(s)

    # 4-slab concrete deck expansion joints (sunk slightly flush below y = FLOOR so top stays exact y = 1.0)
    # Kept strictly <= FLOOR so check_base passes (no obstruction above FLOOR)
    s.box((12.4, 0.03, 0.20), (0.0, FLOOR - 0.013, 0.0), T["deck_groove"])
    s.box((0.20, 0.03, 12.4), (0.0, FLOOR - 0.013, 0.0), T["deck_groove"])
    # Outer concrete slab drainage border curbs (recessed at inner wall toe, outside abs(x)<4.5)
    for sx in (-1, 1):
        s.box((0.35, 0.08, 10.6), (sx * 6.82, FLOOR + 0.04, 0.0), T["hull_dk"])
        s.box((10.6, 0.08, 0.35), (0.0, FLOOR + 0.04, sx * 6.82), T["hull_dk"])

    # Heavy watertight riveted hammered-copper rub-rail strake & form-board concrete seams
    closed_band(s, 7.36, HULL[3][1], -0.30, 0.04, 0.11, T["copper"])
    closed_band(s, 7.45, HULL[4][1], 0.72, 0.84, 0.06, T["iron_hi"])
    for y in (-2.55, -1.55, -0.55):
        h, r = hull_at(y)
        closed_band(s, h, r, y, y + 0.07, 0.05, T["hull_dk"])

    # Segmented gunwale splice fishplates along all 4 sides & 4 corners (top <= 1.98)
    for side in (-1, 1):
        for coord in (-3.6, 0.0, 3.6):
            s.box((0.55, 0.62, 0.70), (coord, 1.66, side * 7.34), T["iron_hi"])
            s.box((0.70, 0.62, 0.55), (side * 7.34, 1.66, coord), T["iron_hi"])

    # 4 heavy bolted hammered-copper corner mooring bollards / cleats (top y = 2.16 <= 2.2)
    for sx, sz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        cx, cz = sx * 6.12, sz * 6.12
        pk.frustum(s, 0.52, 0.48, 1.90, 2.00, 8, T["iron_hi"], at=(cx, cz))
        pk.frustum(s, 0.34, 0.24, 1.98, 2.16, 8, T["copper"], at=(cx, cz))
        # Diagonal iron corner bumper gusset bracket on outer hull shoulder
        s.box((0.68, 0.50, 0.68), (sx * 6.52, 1.62, sz * 6.52), T["iron_hi"])

    # Twin prominent flared circular dark-iron stern thruster shrouds on REAR (-Z face, z = -7.12..-7.88)
    # Gives unmistakable directional stern silhouette on the rear view (no rear tyres!)
    for x in (-2.55, 2.55):
        y = -0.62
        # Heavy square bolted stern mounting flange plate
        s.box((2.10, 2.05, 0.36), (x, y, -7.06), T["iron_hi"])
        # Flared hollow dark-iron nozzle with deep pitch-soot interior facing -Z
        aa = pk.around(12)
        prof = [
            (-7.08, 0.94, T["iron"]),
            (-7.88, 1.06, T["iron"]),
            (-7.88, 0.78, T["soot"]),
            (-7.14, 0.62, T["soot"]),
            (-7.06, 0.28, T["soot"]),
        ]
        n = 12
        verts, colors = [], []
        for z_p, r_p, col in prof:
            for a in aa:
                verts.append((x + r_p * math.cos(a), y + r_p * math.sin(a), z_p))
                colors.append(col)
        faces = []
        for k in range(len(prof) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
        bk = len(prof) - 1
        for i in range(n):
            j = (i + 1) % n
            faces.append((bk * n + i, bk * n + j, j, i))
        s.add(verts, faces, colors=colors)
        # Hammered-copper reinforcing collar around nozzle mid-body (hollow ring so bore stays dark!)
        pk.ring_y(s, 0.92, 1.06, -0.01, 0.01, 6, T["copper"], at=(x, -7.45)) if False else None
        # Hollow nozzle copper band (revolved around Z, outer/inner outside bore)
        band_prof = [(-7.32, 0.96), (-7.56, 0.98), (-7.56, 1.07), (-7.32, 1.05)]
        bv = [(x + rp * math.cos(a), y + rp * math.sin(a), zp) for zp, rp in band_prof for a in aa]
        bf = [
            (k * n + i, k * n + (i + 1) % n, ((k + 1) % 4) * n + (i + 1) % n, ((k + 1) % 4) * n + i)
            for k in range(4) for i in range(n)
        ]
        s.add(bv, bf, T["copper"])
        # Inner exhaust cone & cruciform stabilizer vanes
        s.box((1.30, 0.10, 0.34), (x, y, -7.46), T["iron_hi"])
        s.box((0.10, 1.30, 0.34), (x, y, -7.46), T["iron_hi"])
        pk.tube(s, (x, y, -7.22), (x, y, -7.62), 0.24, 0.16, 8, T["copper_dk"])

    # Cast-iron hull rub-rail cleat brackets + 2 chunky hanging torus rubber tyre fenders per broadside & bow
    # Broadsides (x = +-7.44, max extent 7.44 + 0.25 = 7.69 <= 7.95)
    for side in (-1, 1):
        for z in (-2.9, 2.9):
            # Heavy iron hanger bracket & thick vertical suspension chains/straps
            s.box((0.28, 0.32, 0.56), (side * 7.52, 1.24, z), T["iron_hi"])
            pk.tube(s, (side * 7.58, 1.18, z - 0.14), (side * 7.56, 0.56, z - 0.14), 0.065, 0.065, 6, T["iron_rim"])
            pk.tube(s, (side * 7.58, 1.18, z + 0.14), (side * 7.56, 0.56, z + 0.14), 0.065, 0.065, 6, T["iron_rim"])
            # Chunkier hanging rubber tyre fender suspended lower along hull face
            torus_tire(s, (side * 7.50, -0.05, z), (side, 0, 0), 0.54, 0.25, 12, 6, T["rubber"])
            # Rub-rail cast-iron cleat clamp on hull shoulder
            s.box((0.24, 0.40, 0.62), (side * 7.42, 0.68, z), T["iron_hi"])
    # Bow (+Z face, z = +7.50, max extent 7.75 <= 7.95)
    for x in (-2.9, 2.9):
        s.box((0.56, 0.32, 0.28), (x, 1.24, 7.52), T["iron_hi"])
        pk.tube(s, (x - 0.14, 1.18, 7.58), (x - 0.14, 0.56, 7.56), 0.065, 0.065, 6, T["iron_rim"])
        pk.tube(s, (x + 0.14, 1.18, 7.58), (x + 0.14, 0.56, 7.56), 0.065, 0.065, 6, T["iron_rim"])
        torus_tire(s, (x, -0.05, 7.50), (0, 0, 1), 0.54, 0.25, 12, 6, T["rubber"])
        s.box((0.62, 0.40, 0.24), (x, 0.68, 7.42), T["iron_hi"])


def detail1(s):
    # Perimeter gunwale hex rivets
    for p, nrm in perimeter(7.64, 2.84, 1.66, 36, 0.3):
        pk.hexstud(s, (p[0] - nrm[0] * 0.01, p[1], p[2] - nrm[2] * 0.01), nrm, 0.065, 0.055, T["iron_rim"])
    # Copper rub-rail flange bolts
    for p, nrm in perimeter(7.47, 2.8, -0.13, 32, 0.6):
        pk.hexstud(s, (p[0], p[1], p[2]), nrm, 0.055, 0.05, T["copper_dk"])
    # Corner mooring bollard anchor bolts
    for sx, sz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        for k in range(6):
            a = math.tau * k / 6 + math.pi / 6
            pk.hexstud(s, (sx * 6.12 + 0.40 * math.cos(a), 2.00, sz * 6.12 + 0.40 * math.sin(a)),
                       (0, 1, 0), 0.045, 0.04, T["copper_dk"])
    # Stern thruster mounting flange bolts (-Z face)
    for x in (-2.55, 2.55):
        for k in range(8):
            a = math.tau * k / 8
            pk.hexstud(s, (x + 0.84 * math.cos(a), -0.62 + 0.84 * math.sin(a), -7.24),
                       (0, 0, -1), 0.055, 0.045, T["iron_rim"])


def detail2(s):
    # Vertical hull plate welded seam battens & desert varnish runoff streaks
    for p, nrm in perimeter(7.42, 2.8, -1.25, 20, 0.85):
        pk.tube(
            s,
            (p[0] + nrm[0] * 0.03, p[1] + 1.45, p[2] + nrm[2] * 0.03),
            (p[0] + nrm[0] * 0.02, p[1] - 0.15, p[2] + nrm[2] * 0.02),
            0.055, 0.035, 4, T["varnish"],
        )
    # Concrete deck corner tie-down copper plates & bolts (outside inner clear area)
    for sx, sz in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        s.box((0.95, 0.028, 0.95), (sx * 5.65, FLOOR + 0.014, sz * 5.65), T["copper"])
        for dx, dz in ((-0.32, -0.32), (0.32, -0.32), (-0.32, 0.32), (0.32, 0.32)):
            pk.hexstud(s, (sx * 5.65 + dx, FLOOR + 0.028, sz * 5.65 + dz), (0, 1, 0), 0.045, 0.025, T["copper_dk"])
        # Inner corner gusset strut
        pk.tube(s, (sx * 6.12, 1.92, sz * 6.12), (sx * 6.85, 0.72, sz * 6.85), 0.055, 0.055, 6, T["iron_hi"])
    # Subtle weathered iron oxide wear patches along waterline
    for p, nrm in perimeter(7.45, 2.8, 0.25, 12, 1.9):
        s.box((0.46, 0.32, 0.04), (p[0] + nrm[0] * 0.02, p[1], p[2] + nrm[2] * 0.02), T["oxide"])
    # Inner gunwale recessed mooring cleats
    for p, nrm in perimeter(6.85, 2.2, FLOOR + 0.06, 8, 1.6):
        s.box((0.48, 0.12, 0.48), p, T["iron"])


def check_base(s):
    lo, hi = pk.bounds(s)
    assert abs(lo[1] + 3.6) < 0.2 and hi[1] <= 2.2 and 14.0 <= hi[0] - lo[0] <= 16.0 and 14.0 <= hi[2] - lo[2] <= 16.0, ("barge bounds", lo, hi)
    assert any(abs(y - FLOOR) < 0.01 and abs(x) > 5.0 and abs(z) > 5.0 for x, y, z in s.verts), "no flat floor at y 1.0"
    floor = [y for x, y, z in s.verts if abs(x) < 4.5 and abs(z) < 4.5 and y > 0.5]
    assert max(floor, default=FLOOR) <= FLOOR + 0.01, ("something stands on the floor in the base", max(floor))


def main():
    _setup_polish()
    args = pk.options()
    base_s = pk.build("barge", base, "landform")
    check_base(base_s)
    for name, fn in (("barge_detail1", detail1), ("barge_detail2", detail2)):
        pk.inside(pk.build(name, fn, "detail"), [base_s])
    pk.export("barge", base, "landform", args.out_dir, args.count_only, check_base)
    pk.export("barge_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("barge_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
