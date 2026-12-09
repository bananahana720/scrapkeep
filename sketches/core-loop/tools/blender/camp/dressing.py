"""Headless recipe for the camp dressing kit: nine handcrafted Southwest-salvage GLBs that dress the ring between
stations (camp kit, _camp.py header). Warm timber, canvas, dressed sandstone, iron, hammered copper and warm lantern
glow. All are ball-scaled (the ball is 2 m across), origin on the ground at the footprint centre, local +Z facing the
plaza, watertight 1.0000 manifold, one enamel draw with 24-ray AO + UV2 bake.

Class prop (<= 2000 tris / 4600 verts): camp_lamp_post, camp_signpost, camp_bench, camp_crate_stack, camp_barrel, camp_fence.
Class detail (<= 4000 tris / 8000 verts): camp_fire_pit, camp_tool_rack, camp_tarp.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/dressing.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk


def lh(s, x0, x1, y0, y1, z0, z1, color):
    s.box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color)


def plank(s, k, x0, x1, y0, y1, z0, z1, name="timber"):
    lh(s, x0, x1, y0, y1, z0, z1, cp.jitter_tone(name, k, 0.12))


def col_box(s, x0, x1, y0, y1, z0, z1):
    lh(s, x0, x1, y0, y1, z0, z1, "iron")


def lathe(s, prof, n, color, at=(0.0, 0.0)):
    """A closed welded solid of revolution about +Y: prof is a list of (radius, y) from the bottom up; radius 0 closes ends."""
    verts, rings = [], []
    for r, y in prof:
        if r <= 0.0:
            rings.append([len(verts)] * n)
            verts.append((at[0], y, at[1]))
        else:
            rings.append([len(verts) + k for k in range(n)])
            verts += [(at[0] + r * math.sin(a), y, at[1] + r * math.cos(a)) for a in pk.around(n, math.pi / n)]
    faces = []
    for ra, rb in zip(rings, rings[1:]):
        for k in range(n):
            q = [ra[k], ra[(k + 1) % n], rb[(k + 1) % n], rb[k]]
            q = [v for m, v in enumerate(q) if v != q[m - 1]]
            if len(set(q)) >= 3:
                faces.append(tuple(q))
    s.add(verts, faces, color)


def height_check(lo_h, hi_h):
    def check(s):
        lo, hi = cp.bounds(s)
        assert abs(lo[1]) < 0.06 and lo_h < hi[1] < hi_h, ("height", lo, hi)
    return check


BULB = (0.0, 3.8, 1.0)


def lamp_post(s):
    # Stepped chamfered concrete pedestal with bolted dark-iron anchor base plate.
    cp.chamfer_box(s, (0.76, 0.28, 0.76), (0.0, 0.14, 0.0), T["stone_mid"], bevel=0.06)
    cp.chamfer_box(s, (0.56, 0.18, 0.56), (0.0, 0.36, 0.0), T["concrete_dk"], bevel=0.05)
    for sx in (-1, 1):
        for sz in (-1, 1):
            pk.hexstud(s, (sx * 0.22, 0.45, sz * 0.22), (0, 1, 0), 0.04, 0.035, T["copper_dk"])

    # Tapered octagonal timber/iron workshop pole with hammered-copper strapping bands.
    pk.frustum(s, 0.20, 0.15, 0.42, 4.46, 8, T["timber"], caps=(True, True))
    for y, r, col in ((0.62, 0.215, "iron_hi"), (1.85, 0.195, "copper_dk"), (3.15, 0.180, "copper_dk"),
                      (4.02, 0.185, "copper")):
        pk.frustum(s, r, r, y - 0.07, y + 0.07, 8, T[col], caps=(True, True))
        for a in pk.around(4, math.pi / 4):
            pk.hexstud(s, (r * math.sin(a), y, r * math.cos(a)), (math.sin(a), 0, math.cos(a)), 0.028, 0.024, T["iron"])

    # Side iron junction switchbox + thin vertical copper conduit running up the post.
    lh(s, -0.25, -0.14, 1.45, 1.88, -0.11, 0.11, "iron_hi")
    lh(s, -0.27, -0.24, 1.50, 1.83, -0.09, 0.09, "copper_dk")
    pk.tube(s, (-0.17, 1.88, 0.0), (-0.17, 4.02, 0.0), 0.028, 0.028, 6, T["copper"], caps=(True, True))

    # Finial cap at top of post (stays <= 4.72 m so Dam Night Shift floodlight reuse stays exact).
    lathe(s, [(0.0, 4.44), (0.20, 4.44), (0.18, 4.54), (0.06, 4.68), (0.0, 4.72)], 8, T["copper_dk"])

    # Cantilever wrought-iron arm + diagonal scrolled knee brace + hanging workshop lantern cage.
    cp.pipe_run(s, [(0.0, 4.06, 0.10), (0.0, 4.24, 0.52), (0.0, 4.22, 1.00), (0.0, 4.04, 1.00)],
                r=0.048, segs=6, color="iron_hi", flange_color="copper")
    pk.strut(s, (0.0, 3.38, 0.14), (0.0, 4.18, 0.72), 0.065, 0.065, T["iron"])
    pk.strut(s, (0.0, 3.74, 0.14), (0.0, 3.92, 0.48), 0.045, 0.045, T["copper"])
    cp.lantern_cage(s, BULB[0], BULB[1], BULB[2], r=0.19, h=0.48, hood_col="copper", bar_col="iron_hi", bulb_col="glass_warm")


def lamp_col(s):
    col_box(s, -0.3, 0.3, 0.0, 4.5, -0.3, 0.3)


def arrow_board(s, base, yaw, flip, length, h, thick, color):
    """A closed pentagon arrow board standing on the post with copper edge-collar; u points along arrow."""
    f = -1.0 if flip else 1.0
    ca, sa = math.cos(yaw), math.sin(yaw)
    hd = 0.44

    def w(u, v, t):
        u *= f
        return (base[0] + u * ca + t * sa, base[1] + v, base[2] - u * sa + t * ca)

    outline = [(-0.22, -h / 2), (length - hd, -h / 2), (length, 0.0), (length - hd, h / 2), (-0.22, h / 2)]
    pts = [w(u, v, t) for t in (-thick / 2, thick / 2) for u, v in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    s.add(pts, faces, color)
    # Hammered-copper mounting strap + bolt heads clamping the board to the post.
    for dv in (-h * 0.32, h * 0.32):
        c0 = w(0.0, dv, thick / 2 + 0.015)
        cp.obox(s, (0.28, 0.06, 0.03), c0, T["copper_dk"], yaw=yaw)
    return w


def signpost(s):
    cp.chamfer_box(s, (0.88, 0.28, 0.88), (0.0, 0.14, 0.0), T["stone_dk"], bevel=0.06)
    for k, (sx, sz) in enumerate(((-1, -1), (1, 1), (1, -1), (-1, 1))):
        cp.chamfer_box(s, (0.30, 0.20 + 0.04 * (k % 2), 0.26), (sx * 0.32, 0.34, sz * 0.28),
                       cp.jitter_tone("stone_lt", k, 0.12), bevel=0.04, yaw=k * 0.4)
    pk.frustum(s, 0.16, 0.13, 0.26, 3.60, 8, T["timber"], caps=(True, True))
    for y in (0.85, 1.55, 3.45):
        pk.frustum(s, 0.175, 0.175, y - 0.05, y + 0.05, 8, T["copper_dk"], caps=(True, True))
    lathe(s, [(0.0, 3.58), (0.20, 3.58), (0.16, 3.68), (0.05, 3.80), (0.0, 3.84)], 8, T["copper"])

    boards = [
        (3.15, 0.30, False, "timber_lt", "dial"),
        (2.55, -0.25, True, "petrol", "star"),
        (1.95, -0.85, False, "oxide", "ball"),
    ]
    for y, yaw, flip, col, icon in boards:
        w = arrow_board(s, (0.0, y, 0.0), yaw, flip, 1.56, 0.52, 0.10, col)
        ca, sa = math.cos(yaw), math.sin(yaw)
        # Raised copper point accent on arrow tip.
        tip = w(1.22, 0.0, 0.0)
        cp.obox(s, (0.06, 0.26, 0.13), tip, T["copper"], yaw=yaw)
        t = 0.058
        if icon == "dial":
            c = w(0.58, 0.0, t)
            pk.tube(s, c, (c[0] + sa * 0.045, c[1], c[2] + ca * 0.045), 0.18, 0.18, 8, T["copper"], caps=(True, True))
            pk.tube(s, (c[0] + sa * 0.03, c[1], c[2] + ca * 0.03), (c[0] + sa * 0.065, c[1], c[2] + ca * 0.065),
                    0.13, 0.13, 8, T["bone"], caps=(True, True))
            cp.obox(s, (0.04, 0.19, 0.03), (c[0] + sa * 0.075, c[1] + 0.03, c[2] + ca * 0.075), T["iron"], yaw=yaw, roll=-0.45)
        elif icon == "star":
            c = w(0.58, 0.0, t + 0.015)
            for k in range(4):
                cp.obox(s, (0.34, 0.07, 0.04), c, T["brass"] if k % 2 == 0 else T["bone"], yaw=yaw, roll=k * math.pi / 4)
        else:
            c = w(0.58, 0.0, t)
            pk.tube(s, c, (c[0] + sa * 0.05, c[1], c[2] + ca * 0.05), 0.17, 0.15, 8, T["amber"], caps=(True, True))
            pk.tube(s, (c[0] + sa * 0.04, c[1], c[2] + ca * 0.04), (c[0] + sa * 0.065, c[1], c[2] + ca * 0.065),
                    0.18, 0.18, 8, T["copper_dk"], caps=(True, True))


def post_col(s):
    col_box(s, -0.2, 0.2, 0.0, 3.6, -0.2, 0.2)


def fire_pit(s):
    # Double-course chamfered Southwest sandstone & terracotta hearth masonry ring.
    R_LO = 1.40
    for i in range(12):
        a = math.tau * i / 12
        h = 0.36 + 0.05 * (i % 3)
        tone_name = "terracotta" if i % 4 == 2 else ("stone_lt" if i % 2 == 0 else "stone_mid")
        cp.chamfer_box(s, (0.64, h, 0.52), (R_LO * math.sin(a), h / 2, R_LO * math.cos(a)),
                       cp.jitter_tone(tone_name, i * 5 + 1, 0.12), bevel=0.06, yaw=-a + 0.08 * ((i % 3) - 1))
    R_HI = 1.32
    for i in range(12):
        a = math.tau * (i + 0.5) / 12
        h = 0.22 + 0.04 * ((i + 1) % 2)
        cp.chamfer_box(s, (0.52, h, 0.42), (R_HI * math.sin(a), 0.36 + h / 2, R_HI * math.cos(a)),
                       cp.jitter_tone("sandstone" if i % 2 == 0 else "stone_lt", i * 7 + 2, 0.10), bevel=0.05, yaw=-a)

    # Recessed charred ash bed + glowing hot ember coals.
    pk.frustum(s, 1.24, 1.18, 0.0, 0.20, 12, T["charcoal"], caps=(True, True))
    pk.frustum(s, 0.96, 0.84, 0.18, 0.27, 10, T["ember"], caps=(True, True))
    for k in range(10):
        a = math.tau * k / 10 + 0.2
        r = 0.42 + 0.34 * ((k * 3) % 3) / 2.0
        col = T["ember_hi"] if k % 2 == 0 else T["amber"]
        cp.chamfer_box(s, (0.22, 0.11, 0.18), (r * math.sin(a), 0.27, r * math.cos(a)), col, bevel=0.03, yaw=a * 1.7)

    # Split seasoned firewood logs stacked across the coals.
    for k, (yaw, y, tilt) in enumerate(((0.25, 0.30, 0.14), (1.52, 0.34, 0.16), (2.78, 0.32, 0.15),
                                        (4.02, 0.36, 0.18), (5.25, 0.31, 0.12))):
        d = (math.sin(yaw), math.cos(yaw))
        pk.tube(s, (-d[0] * 0.92, y, -d[1] * 0.92), (d[0] * 0.88, y + tilt, d[1] * 0.88),
                0.11, 0.095, 6, T["timber"] if k % 2 == 0 else T["timber_lt"], caps=(True, True))
        pk.tube(s, (-d[0] * 0.22, y + tilt * 0.38, -d[1] * 0.22), (d[0] * 0.26, y + tilt * 0.62, d[1] * 0.26),
                0.118, 0.112, 6, T["charcoal"], caps=(True, True))

    # Multi-tongue sculpted campfire flames (rich fire-orange & glowing golden-amber, never pale sage).
    lathe(s, [(0.0, 0.34), (0.28, 0.40), (0.34, 0.56), (0.20, 0.84), (0.06, 1.06), (0.0, 1.16)], 7, T["amber_hi"])
    for k, (ang, rad, h_top, col) in enumerate((
        (0.4, 0.30, 1.04, "ember_hi"),
        (2.4, 0.34, 0.94, "ember"),
        (4.5, 0.28, 1.12, "flame_core"),
        (1.4, 0.42, 0.78, "ember"),
        (3.5, 0.40, 0.82, "ember_hi"),
    )):
        fx, fz = rad * math.sin(ang), rad * math.cos(ang)
        lathe(s, [(0.0, 0.36), (0.18, 0.44), (0.21, 0.58), (0.11, h_top * 0.82), (0.0, h_top)], 6, T[col], at=(fx, fz))

    # Forged iron tripod legs with hammered ground shoes, apex collar ring, chain, and swinging grill grate.
    top = (0.0, 2.74, -0.12)
    for k in range(3):
        a = math.tau * k / 3 + 0.88
        foot = (1.92 * math.sin(a), 0.0, -0.12 + 1.92 * math.cos(a))
        pk.tube(s, foot, top, 0.068, 0.048, 6, T["iron_hi"], caps=(True, True))
        cp.chamfer_box(s, (0.26, 0.14, 0.26), (foot[0], 0.07, foot[2]), T["iron"], bevel=0.03, yaw=-a)
        # Decorative collar clamp partway up each tripod leg.
        mid = tuple(foot[j] * 0.32 + top[j] * 0.68 for j in range(3))
        pk.frustum(s, 0.082, 0.082, mid[1] - 0.04, mid[1] + 0.04, 6, T["copper_dk"], caps=(True, True), at=(mid[0], mid[2]))
    pk.frustum(s, 0.16, 0.14, 2.66, 2.82, 8, T["copper"], caps=(True, True), at=(0.0, -0.12))
    lathe(s, [(0.0, 2.80), (0.09, 2.80), (0.04, 2.90), (0.0, 2.94)], 6, T["copper_dk"], at=(0.0, -0.12))

    # Forged iron suspension chain links from apex down to kettle bail.
    for link_y in (2.56, 2.40, 2.24, 2.08, 1.92):
        cp.obox(s, (0.055, 0.14, 0.035), (0.0, link_y, -0.12), T["iron"], yaw=0.0 if int(link_y * 10) % 2 else math.pi / 2)

    # Low iron cooking grill ring clamped beside the flames.
    pk.ring_y(s, 0.56, 0.65, 0.72, 0.77, 12, T["iron_hi"], at=(0.56, 0.42))
    for gx in (-0.36, -0.18, 0.0, 0.18, 0.36):
        hlen = math.sqrt(max(0.56 * 0.56 - gx * gx, 0.04))
        cp.obox(s, (0.035, 0.03, hlen * 1.95), (0.56 + gx, 0.745, 0.42), T["iron"])
    pk.tube(s, (1.16, 0.0, 0.80), (1.16, 0.88, 0.80), 0.05, 0.045, 6, T["iron_hi"], caps=(True, True))

    # Cast-iron camp kettle with hammered-copper lid, riveted waist band, spout, and arched bail handle.
    ky = 1.18
    kc = (0.0, -0.12)
    lathe(s, [(0.0, ky), (0.34, ky), (0.46, ky + 0.14), (0.45, ky + 0.38), (0.36, ky + 0.52), (0.0, ky + 0.52)],
          12, T["iron"], at=kc)
    pk.frustum(s, 0.47, 0.47, ky + 0.24, ky + 0.31, 12, T["copper_dk"], caps=(True, True), at=kc)
    lathe(s, [(0.0, ky + 0.50), (0.36, ky + 0.50), (0.28, ky + 0.60), (0.08, ky + 0.66), (0.0, ky + 0.72)],
          10, T["copper"], at=kc)
    pk.tube(s, (0.34, ky + 0.24, kc[1]), (0.68, ky + 0.46, kc[1]), 0.095, 0.052, 6, T["iron_hi"], caps=(True, True))
    cp.pipe_run(s, [(-0.42, ky + 0.42, kc[1]), (-0.34, ky + 0.72, kc[1]), (0.0, ky + 0.84, kc[1]),
                    (0.34, ky + 0.72, kc[1]), (0.42, ky + 0.42, kc[1])], r=0.032, segs=6, color="iron_hi", flange_color="copper")

    # Stacked spare firewood + tin camp mug resting beside the hearth.
    for k, (lx, ly, lz, yaw) in enumerate(((1.92, 0.09, 0.92, 0.48), (2.06, 0.09, 0.78, 0.52), (1.99, 0.24, 0.85, 0.50),
                                          (-1.86, 0.09, 0.98, -0.42), (-1.72, 0.09, 1.10, -0.35))):
        pk.tube(s, (lx - 0.36 * math.sin(yaw), ly, lz - 0.36 * math.cos(yaw)),
                (lx + 0.36 * math.sin(yaw), ly, lz + 0.36 * math.cos(yaw)),
                0.085, 0.080, 6, T["timber_lt"] if k % 2 == 0 else T["timber"], caps=(True, True))
    pk.frustum(s, 0.11, 0.11, 0.0, 0.18, 8, T["copper"], caps=(True, True), at=(-1.12, 1.62))


def fire_col(s):
    pk.frustum(s, 1.7, 1.7, 0.0, 0.5, 10, "iron", caps=(True, True))


def bench(s):
    # Heavy bolted dark-iron A-frame end trestles with diagonal knee-braces and stretcher beam.
    for k, cx in enumerate((-1.04, 1.04)):
        # Ground foot plates + splayed iron legs.
        cp.chamfer_box(s, (0.28, 0.08, 0.76), (cx, 0.04, 0.0), T["iron"], bevel=0.02)
        for sz in (-1, 1):
            pk.strut(s, (cx, 0.06, sz * 0.30), (cx, 0.62, sz * 0.19), 0.11, 0.11, T["iron_hi"])
            pk.hexstud(s, (cx, 0.08, sz * 0.33), (0, 1, 0), 0.035, 0.025, T["copper_dk"])
        lh(s, cx - 0.09, cx + 0.09, 0.54, 0.64, -0.34, 0.34, "iron")
        lh(s, cx - 0.11, cx + 0.11, 0.24, 0.33, -0.25, 0.25, "iron_hi")
        # Diagonal knee-brace tying leg into seat underside.
        pk.strut(s, (cx, 0.28, 0.0), (cx - (0.36 if cx > 0 else -0.36), 0.60, 0.0), 0.08, 0.08, T["copper_dk"])

    # Lower iron stretcher rail & under-seat timber storage slat.
    lh(s, -1.04, 1.04, 0.25, 0.32, -0.05, 0.05, "iron")
    plank(s, 7, -0.92, 0.92, 0.33, 0.39, -0.14, 0.14, "timber")

    # Three thick chamfered weathered timber seat planks with crisp seam gaps + hammered-copper end straps & carriage bolts.
    for k, zc in enumerate((-0.24, 0.0, 0.24)):
        cp.chamfer_box(s, (2.84, 0.13, 0.20), (0.0, 0.705, zc), cp.jitter_tone("timber_lt", k + 3, 0.11), bevel=0.025)
    for sx in (-1, 1):
        # End steel-and-copper binding caps.
        lh(s, sx * 1.38 - 0.04, sx * 1.38 + 0.04, 0.62, 0.78, -0.35, 0.35, "copper_dk")
        for zc in (-0.24, 0.0, 0.24):
            pk.hexstud(s, (sx * 1.04, 0.77, zc), (0, 1, 0), 0.036, 0.026, T["copper"])


def bench_col(s):
    col_box(s, -1.4, 1.4, 0.0, 0.76, -0.35, 0.35)


def crate(s, cx, cy, cz, size, yaw, k):
    """A handcrafted slatted timber salvage crate with recessed panels, diagonal batten, and riveted iron corner brackets."""
    h = size / 2
    ca, sa = math.cos(yaw), math.sin(yaw)

    def pt(lx, ly, lz):
        return (cx + lx * ca + lz * sa, cy + ly, cz - lx * sa + lz * ca)

    # Recessed core crate body.
    cp.obox(s, (size - 0.08, size - 0.06, size - 0.08), (cx, cy + h, cz), cp.jitter_tone("timber", k, 0.10), yaw=yaw)
    # Horizontal timber slat boards on all 4 vertical faces.
    for row in range(3):
        ry = (row + 0.5) * (size - 0.18) / 3 + 0.09
        col = cp.jitter_tone("timber_lt", k * 7 + row, 0.11)
        for sz in (-1, 1):
            cp.obox(s, (size - 0.16, (size - 0.28) / 3, 0.045), pt(0.0, ry, sz * (h - 0.035)), col, yaw=yaw)
        for sx in (-1, 1):
            cp.obox(s, (0.045, (size - 0.28) / 3, size - 0.16), pt(sx * (h - 0.035), ry, 0.0), col, yaw=yaw)
    # Top & bottom outer timber frame rails + corner posts.
    for sx in (-1, 1):
        for sz in (-1, 1):
            ox, oz = sx * (h - 0.055), sz * (h - 0.055)
            cp.obox(s, (0.11, size, 0.11), pt(ox, h, oz), cp.jitter_tone("timber_dk", k + 2, 0.08), yaw=yaw)
            # Riveted dark-iron corner brackets top & bottom.
            for ey in (0.09, size - 0.09):
                cp.obox(s, (0.15, 0.14, 0.15), pt(ox, ey, oz), T["iron_hi"], yaw=yaw)
    for ey in (0.055, size - 0.055):
        for sz in (-1, 1):
            cp.obox(s, (size - 0.22, 0.11, 0.09), pt(0.0, ey, sz * (h - 0.045)), cp.jitter_tone("timber", k + 4, 0.08), yaw=yaw)
        for sx in (-1, 1):
            cp.obox(s, (0.09, 0.11, size - 0.22), pt(sx * (h - 0.045), ey, 0.0), cp.jitter_tone("timber", k + 5, 0.08), yaw=yaw)
    # Diagonal front & back bracing battens.
    cp.obox(s, (size * 1.02, 0.095, 0.038), pt(0.0, h, h - 0.015), cp.jitter_tone("timber_hi", k + 5, 0.08), yaw=yaw, roll=math.pi / 4)
    cp.obox(s, (size * 1.02, 0.095, 0.038), pt(0.0, h, -h + 0.015), cp.jitter_tone("timber_hi", k + 6, 0.08), yaw=yaw, roll=-math.pi / 4)
    return ca, sa


def crate_stack(s):
    crate(s, -0.55, 0.0, 0.0, 1.20, 0.05, 1)
    crate(s, -0.50, 1.20, -0.05, 1.00, -0.25, 4)
    crate(s, 0.85, 0.0, 0.25, 0.95, 0.35, 7)
    # Hammered-brass Fleet requisition tag with dark iron backing & 4 corner copper rivets on front crate.
    yaw = 0.35
    ca, sa = math.cos(yaw), math.sin(yaw)
    fx, fz = 0.85 + 0.495 * sa, 0.25 + 0.495 * ca
    cp.obox(s, (0.42, 0.28, 0.024), (fx, 0.56, fz), T["iron"], yaw=yaw)
    cp.obox(s, (0.36, 0.22, 0.034), (fx + sa * 0.014, 0.56, fz + ca * 0.014), T["brass"], yaw=yaw)
    cp.obox(s, (0.22, 0.045, 0.026), (fx + sa * 0.030, 0.56, fz + ca * 0.030), T["iron_hi"], yaw=yaw)
    for sx in (-1, 1):
        for sy in (-1, 1):
            rx = fx + sa * 0.025 + sx * 0.14 * ca
            rz = fz + ca * 0.025 - sx * 0.14 * sa
            pk.hexstud(s, (rx, 0.56 + sy * 0.075, rz), (sa, 0, ca), 0.022, 0.02, T["copper_dk"])


def crate_col(s):
    cp.obox(s, (1.15, 2.2, 1.15), (-0.55, 1.1, -0.02), "iron", yaw=-0.1)
    cp.obox(s, (0.95, 0.95, 0.95), (0.85, 0.475, 0.25), "iron", yaw=0.35)


def barrel(s):
    R, H = 0.46, 1.12
    n = 16
    # Welded drum body with slightly recessed top deck & rolled top/bottom chimes.
    pk.frustum(s, R, R, 0.02, H - 0.04, n, T["petrol"], caps=(True, True))
    pk.ring_y(s, R - 0.055, R + 0.032, 0.0, 0.085, n, T["iron_hi"])
    pk.ring_y(s, R - 0.055, R + 0.032, H - 0.085, H, n, T["iron_hi"])
    # Twin raised rolling swage ribs + wide hammered-copper waist band with riveted seam.
    pk.frustum(s, R + 0.024, R + 0.024, 0.36, 0.56, n, T["copper"], caps=(True, True))
    for y in (0.31, 0.61, 0.84):
        pk.frustum(s, R + 0.034, R + 0.034, y, y + 0.045, n, T["iron_rim"], caps=(True, True))
    # Riveted vertical drum seam strip.
    cp.obox(s, (0.06, H - 0.16, 0.04), (0.0, H / 2, -R - 0.01), T["petrol_dk"])
    for y in (0.20, 0.46, 0.72, 0.94):
        pk.hexstud(s, (0.0, y, -R - 0.03), (0, 0, -1), 0.026, 0.024, T["copper_dk"])
    # Top fill bung cap & copper vent plug (closed caps).
    pk.frustum(s, 0.105, 0.095, H - 0.05, H + 0.035, 8, T["iron"], caps=(True, True), at=(0.17, 0.12))
    pk.hexstud(s, (0.17, H + 0.032, 0.12), (0, 1, 0), 0.045, 0.022, T["copper"])
    pk.frustum(s, 0.062, 0.058, H - 0.05, H + 0.028, 6, T["copper_dk"], caps=(True, True), at=(-0.19, -0.11))
    # Weathered dent relief & Fleet oxide stencil stripe on front belly.
    cp.obox(s, (0.28, 0.18, 0.036), (-0.09, 0.74, R - 0.008), T["petrol_dk"], roll=0.22)
    cp.obox(s, (0.34, 0.06, 0.036), (0.0, 0.19, R - 0.004), T["oxide"], roll=0.06)
    cp.obox(s, (0.18, 0.12, 0.030), (0.14, 0.46, R + 0.018), T["brass"], yaw=0.28)


def barrel_col(s):
    pk.frustum(s, 0.47, 0.47, 0.0, 1.1, 8, "iron", caps=(True, True))


def fence(s):
    for k, x in enumerate((-1.90, 1.90)):
        cp.chamfer_box(s, (0.32, 0.22, 0.32), (x, 0.11, 0.0), T["stone_dk"], bevel=0.04)
        cp.chamfer_box(s, (0.21, 1.12, 0.21), (x, 0.76, 0.0), cp.jitter_tone("timber", k + 5, 0.10), bevel=0.025)
        # Stepped hammered-copper weather cap.
        cp.chamfer_box(s, (0.27, 0.07, 0.27), (x, 1.35, 0.0), T["copper"], bevel=0.02)
        cp.chamfer_box(s, (0.17, 0.05, 0.17), (x, 1.40, 0.0), T["copper_dk"], bevel=0.015)
    # Twin weathered timber horizontal rails with bolted dark-iron clamping straps.
    for k, (y0, y1) in enumerate(((0.40, 0.58), (0.90, 1.08))):
        plank(s, k, -1.94, 1.94, y0, y1, 0.10, 0.17, "timber_lt")
        for x in (-1.90, 0.0, 1.90):
            lh(s, x - 0.12, x + 0.12, y0 - 0.02, y1 + 0.02, 0.07, 0.20, "iron_hi")
            pk.hexstud(s, (x, (y0 + y1) / 2, 0.20), (0, 0, 1), 0.032, 0.026, T["copper"])
    # Center vertical support picket + diagonal timber cross-brace.
    cp.chamfer_box(s, (0.14, 1.06, 0.11), (0.0, 0.72, 0.02), T["timber"], bevel=0.02)
    pk.strut(s, (-1.80, 0.48, 0.02), (0.0, 0.98, 0.02), 0.09, 0.08, T["timber_dk"])
    pk.strut(s, (0.0, 0.98, 0.02), (1.80, 0.48, 0.02), 0.09, 0.08, T["timber_dk"])


def fence_col(s):
    col_box(s, -2.0, -1.8, 0.0, 1.36, -0.12, 0.12)
    col_box(s, 1.8, 2.0, 0.0, 1.36, -0.12, 0.12)
    col_box(s, -1.8, 1.8, 0.4, 1.06, 0.0, 0.16)


def wrench(s, x, y, length, z, color, jaw=0.11):
    """A forged open-end workshop wrench, shaft down, U-head up, with riveted handle collar."""
    lh(s, x - 0.042, x + 0.042, y - length, y + 0.02, z, z + 0.042, color)
    lh(s, x - jaw, x + jaw, y, y + 0.078, z - 0.005, z + 0.047, color)
    lh(s, x - jaw + 0.004, x - jaw * 0.50, y + 0.055, y + 0.21, z - 0.002, z + 0.044, color)
    lh(s, x + jaw * 0.50, x + jaw - 0.004, y + 0.055, y + 0.21, z - 0.002, z + 0.044, color)
    pk.disc_z(s, 0.025, 0.068, z - 0.004, z + 0.046, 8, T["copper_dk"], at=(x, y - length))


def tool_rack(s):
    # Bolted timber A-frame trestles on concrete skids with copper gusset caps.
    for sx in (-1, 1):
        x = sx * 1.15
        cp.chamfer_box(s, (0.24, 0.10, 1.24), (x, 0.05, 0.0), T["iron"], bevel=0.02)
        for sz in (-1, 1):
            pk.strut(s, (x, 0.08, sz * 0.52), (x, 2.04, 0.0), 0.12, 0.12, cp.jitter_tone("timber", 2 + sx + sz, 0.10))
        pk.strut(s, (x, 0.48, -0.40), (x, 0.48, 0.40), 0.10, 0.09, T["timber_lt"])
        cp.chamfer_box(s, (0.24, 0.14, 0.26), (x, 2.08, 0.0), T["copper"], bevel=0.025)
        pk.hexstud(s, (x + sx * 0.12, 2.08, 0.0), (sx, 0, 0), 0.042, 0.03, T["iron"])

    # Lower wooden spare-parts tray stocked with gears, canisters, and bolts.
    lh(s, -1.10, 1.10, 0.46, 0.54, -0.34, 0.34, "timber")
    for sz in (-1, 1):
        lh(s, -1.07, 1.07, 0.52, 0.68, sz * 0.30 - 0.03, sz * 0.30 + 0.03, "timber_lt")
    # Spare copper gear & oil canisters sitting on tray.
    pk.ring_y(s, 0.10, 0.22, 0.54, 0.62, 10, T["copper"], at=(-0.55, 0.0))
    for k in range(6):
        a = math.tau * k / 6
        cp.obox(s, (0.06, 0.07, 0.07), (-0.55 + 0.23 * math.sin(a), 0.58, 0.23 * math.cos(a)), T["copper"], yaw=-a)
    pk.frustum(s, 0.11, 0.09, 0.54, 0.80, 8, T["oxide"], caps=(True, True), at=(0.05, -0.06))
    pk.frustum(s, 0.09, 0.08, 0.54, 0.74, 8, T["petrol"], caps=(True, True), at=(0.30, 0.08))
    pk.frustum(s, 0.04, 0.02, 0.80, 0.94, 6, T["brass"], caps=(True, True), at=(0.05, -0.06))

    # Tool rail bars and timber pegboard hanging plank.
    for y in (1.76, 0.98):
        pk.tube(s, (-1.26, y, 0.0), (1.26, y, 0.0), 0.048, 0.048, 8, T["iron_hi"], caps=(True, True))
    cp.chamfer_box(s, (2.36, 0.36, 0.07), (0.0, 1.76, -0.05), T["timber_dk"], bevel=0.015)

    # Four hanging forged wrenches (graduated workshop sizes).
    for k, (x, ln, jaw) in enumerate(((-0.96, 0.78, 0.12), (-0.64, 0.66, 0.11), (-0.34, 0.86, 0.13), (-0.06, 0.56, 0.095))):
        wrench(s, x, 1.72, ln, 0.035, "copper" if k % 2 == 0 else "iron_hi", jaw)

    # Heavy ball-peen workshop hammer.
    lh(s, 0.20, 0.26, 0.96, 1.70, 0.04, 0.095, "timber_lt")
    cp.chamfer_box(s, (0.34, 0.15, 0.12), (0.24, 1.62, 0.07), T["iron"], bevel=0.02)
    pk.frustum(s, 0.06, 0.055, 1.56, 1.68, 6, T["copper_dk"], caps=(True, True), at=(0.40, 0.07))

    # Coiled salvage rope hung on copper peg.
    pk.disc_z(s, 0.10, 0.21, 0.04, 0.15, 10, T["canvas_dk"], at=(0.56, 1.56))
    pk.tube(s, (0.56, 1.68, -0.02), (0.56, 1.68, 0.18), 0.032, 0.032, 6, T["copper"], caps=(True, True))

    # Barbed salvage harpoon tip with wooden haft and watertight lathe spearhead.
    pk.tube(s, (0.86, 0.92, 0.08), (0.86, 0.26, 0.08), 0.035, 0.038, 6, T["timber_lt"], caps=(True, True))
    pk.frustum(s, 0.075, 0.075, 0.84, 0.95, 8, T["copper"], caps=(True, True), at=(0.86, 0.08))
    lathe(s, [(0.0, 0.95), (0.11, 0.95), (0.07, 1.14), (0.0, 1.38)], 6, T["iron_hi"], at=(0.86, 0.08))
    for sx in (-1, 1):
        cp.obox(s, (0.05, 0.24, 0.042), (0.86 + sx * 0.10, 0.92, 0.08), T["iron_hi"], roll=-sx * 0.55)


NX, NZ = 8, 6
TW, TD = 5.0, 4.0
BACK_Y, FRONT_Y = 3.3, 2.3
SAG = 0.32


def tarp_y(x, z):
    t = (TD / 2 - z) / TD
    base = FRONT_Y + (BACK_Y - FRONT_Y) * t
    return base - SAG * (1 - (2 * x / TW) ** 2) * math.sin(math.pi * min(max(t, 0.0), 1.0) ** 0.9) * 0.8 - 0.1 * (1 - (2 * x / TW) ** 2)


def tarp(s):
    # Thick closed sagging striped canvas awning with scalloped valance skirt.
    top = {}
    for i in range(NX + 1):
        for j in range(NZ + 1):
            x = -TW / 2 + TW * i / NX
            z = TD / 2 - TD * j / NZ
            top[(i, j)] = (x, tarp_y(x, z), z)
    thick = 0.055
    verts, cols, hi, lo = [], [], {}, {}
    for i in range(NX + 1):
        for j in range(NZ + 1):
            p = top[(i, j)]
            band = min(i, NX - 1) // 2
            name = "canvas_lt" if band % 2 == 0 else ("canvas_dk" if band % 4 == 3 else "canvas")
            hi[i, j] = len(verts)
            verts.append(p)
            cols.append(cp.jitter_tone(name, i * 5 + j, 0.05))
            lo[i, j] = len(verts)
            verts.append((p[0], p[1] - thick, p[2]))
            cols.append(cp.jitter_tone(name, i * 5 + j + 3, 0.05))
    faces = []
    for i in range(NX):
        for j in range(NZ):
            faces.append((hi[i, j], hi[i, j + 1], hi[i + 1, j + 1], hi[i + 1, j]))
            faces.append((lo[i, j], lo[i + 1, j], lo[i + 1, j + 1], lo[i, j + 1]))
    for i in range(NX):
        faces.append((hi[i, 0], hi[i + 1, 0], lo[i + 1, 0], lo[i, 0]))
        faces.append((hi[i, NZ], lo[i, NZ], lo[i + 1, NZ], hi[i + 1, NZ]))
    for j in range(NZ):
        faces.append((hi[0, j], lo[0, j], lo[0, j + 1], hi[0, j + 1]))
        faces.append((hi[NX, j], hi[NX, j + 1], lo[NX, j + 1], lo[NX, j]))
    s.add(verts, faces, colors=cols)

    # Ridge cross-pole under back edge + front copper grommet collars.
    pk.tube(s, (-TW / 2 - 0.14, BACK_Y - 0.02, -TD / 2 - 0.02), (TW / 2 + 0.14, BACK_Y - 0.02, -TD / 2 - 0.02),
            0.065, 0.065, 8, T["timber_dk"], caps=(True, True))

    for sx in (-1, 1):
        px = sx * (TW / 2 + 0.10)
        # Tall rear mast on chamfered stone pad with copper collar & finial.
        cp.chamfer_box(s, (0.52, 0.16, 0.52), (px, 0.08, -TD / 2 - 0.05), T["stone_mid"], bevel=0.04)
        pk.tube(s, (px, 0.14, -TD / 2 - 0.05), (px, BACK_Y + 0.36, -TD / 2 - 0.05), 0.105, 0.075, 8, T["timber"], caps=(True, True))
        for ry in (0.95, 2.25, BACK_Y + 0.02):
            pk.frustum(s, 0.115, 0.115, ry - 0.05, ry + 0.05, 8, T["copper_dk"], caps=(True, True), at=(px, -TD / 2 - 0.05))
        lathe(s, [(0.0, BACK_Y + 0.35), (0.12, BACK_Y + 0.35), (0.04, BACK_Y + 0.52), (0.0, BACK_Y + 0.56)],
              8, T["copper"], at=(px, -TD / 2 - 0.05))

        # Front & back braided guy ropes tied to copper-ringed stakes.
        fx = sx * (TW / 2)
        fy = tarp_y(fx, TD / 2)
        pk.frustum(s, 0.09, 0.09, fy - 0.07, fy + 0.02, 8, T["copper"], caps=(True, True), at=(fx, TD / 2))
        pk.strut(s, (fx, fy - 0.04, TD / 2), (sx * (TW / 2 + 0.54), 0.14, TD / 2 + 0.92), 0.042, 0.042, T["canvas_dk"])
        cp.obox(s, (0.11, 0.44, 0.11), (sx * (TW / 2 + 0.54), 0.18, TD / 2 + 0.92), T["timber_lt"], pitch=-0.35)
        pk.frustum(s, 0.08, 0.08, 0.30, 0.36, 6, T["iron_hi"], caps=(True, True), at=(sx * (TW / 2 + 0.54), TD / 2 + 0.85))
        pk.strut(s, (px, BACK_Y + 0.28, -TD / 2 - 0.05), (sx * (TW / 2 + 0.92), 0.14, -TD / 2 - 1.52), 0.038, 0.038, T["canvas_dk"])
        cp.obox(s, (0.11, 0.44, 0.11), (sx * (TW / 2 + 0.92), 0.18, -TD / 2 - 1.52), T["timber_lt"], pitch=0.35)

    # Hanging hammered-copper workshop lantern under canopy.
    pk.strut(s, (0.0, tarp_y(0.0, -1.45) - 0.04, -1.45), (0.0, 2.66, -1.45), 0.032, 0.032, T["iron"])
    cp.lantern_cage(s, 0.0, 2.34, -1.45, r=0.16, h=0.44, hood_col="copper", bar_col="iron_hi", bulb_col="glass_warm")

    # Field salvage crate desk tucked under rear canopy holding an open ledger & lantern oil tin.
    crate(s, -0.35, 0.0, -1.42, 0.92, 0.08, 3)
    cp.obox(s, (0.58, 0.045, 0.42), (-0.32, 0.945, -1.40), T["parchment"], yaw=0.18)
    cp.obox(s, (0.035, 0.055, 0.40), (-0.32, 0.955, -1.40), T["timber_dk"], yaw=0.18)
    pk.frustum(s, 0.09, 0.08, 0.92, 1.14, 8, T["copper"], caps=(True, True), at=(0.55, -1.35))
    cp.chamfer_box(s, (0.64, 0.48, 0.56), (0.62, 0.24, -1.38), T["timber_lt"], bevel=0.03, yaw=-0.22)


def main():
    args = cp.options()
    cp.export("camp_lamp_post", lamp_post, "prop", args, col=lamp_col, sockets={"light_0": BULB}, check=height_check(4.2, 4.8))
    cp.export("camp_signpost", signpost, "prop", args, col=post_col, check=height_check(3.4, 3.9))
    cp.export("camp_fire_pit", fire_pit, "detail", args, col=fire_col, sockets={"light_0": (0.0, 0.8, 0.0)}, check=height_check(2.6, 3.0))
    cp.export("camp_bench", bench, "prop", args, col=bench_col, check=height_check(0.7, 0.9))
    cp.export("camp_crate_stack", crate_stack, "prop", args, col=crate_col, check=height_check(2.0, 2.5))
    cp.export("camp_barrel", barrel, "prop", args, col=barrel_col, check=height_check(1.1, 1.3))
    cp.export("camp_fence", fence, "prop", args, col=fence_col, check=height_check(1.2, 1.5))
    cp.export("camp_tool_rack", tool_rack, "detail", args, check=height_check(1.9, 2.3))
    cp.export("camp_tarp", tarp, "detail", args, check=height_check(3.4, 4.0))


if __name__ == "__main__":
    main()
