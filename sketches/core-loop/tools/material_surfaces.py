"""The surfaces that are not wood or plate: rope, net, sailcloth, brick, paint,
enamel, heat-tinted steel, soot, bronze and wired glass.

Same rules as material_build: every map is periodic, shape is height in metres,
and no line or light is painted on top of it.
"""

import numpy as np

from material_build import (TILES, blur, dome, iron, lerp, lum, periodic_detail,
                            smooth, srgb8, stain)


def grid(n):
    """Pixel-centre coordinates of a tile as two broadcastable rows."""
    a = (np.arange(n, dtype=np.float32) + 0.5) / n
    return a[None, :], a[:, None]


def mix(a, colour, amount):
    return lerp(a, srgb8(*colour), np.clip(amount, 0, 1))


def pick(rng, index, count, spread):
    """One gain per strand, brick or yarn, the same on both sides of the wrap."""
    table = (1.0 + spread * (rng.random(count) * 2 - 1)).astype(np.float32)
    return table[np.mod(index, count)]


def half_round(t, width=1.0):
    """Cross section of a cord centred in a unit cell: 1 on its crown, 0 outside."""
    r = (t - 0.5) / (width * 0.5)
    return np.sqrt(np.clip(1 - r * r, 0, 1))


# --- rope and net -----------------------------------------------------------

def rope(canvas, scans, spec):
    """Three strands laid up, their yarns running nearly along the rope. The tile's
    x goes round the rope and y along it."""
    n, rng = canvas.n, canvas.rng
    u, v = grid(n)
    wander = (canvas.noise(canvas.metres * 0.14) - 0.5) * 0.12
    strand = 3 * u + 2 * v + wander
    t = np.mod(strand, 1.0)
    body = half_round(t, 1.06)
    fine = (canvas.noise(canvas.metres * 0.03) - 0.5) * 0.18
    yarn = 36 * u + 7 * v + wander * 9 + fine
    cord = half_round(np.mod(yarn, 1.0), 1.1)
    width = canvas.metres / np.hypot(3, 2)
    yarn_width = canvas.metres / np.hypot(36, 7)
    fibre = noise_along(canvas, 0.006, 7.0)
    canvas.height = (body * width * 0.3 + cord * yarn_width * 0.7 * body
                     + (fibre - 0.5) * yarn_width * 0.09).astype(np.float32)

    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb = alb * pick(rng, np.floor(yarn).astype(np.int64), 36, 0.16)[..., None]
    alb = alb * pick(rng, np.floor(strand).astype(np.int64), 3, 0.05)[..., None]
    alb = alb * (0.9 + 0.2 * fibre)[..., None]
    alb = alb * (1.0 + (canvas.noise(canvas.metres * 0.3, rough=1.5) - 0.5) * 0.3)[..., None]
    # Grime packs into the lay; the crowns are handled and bleached.
    alb = mix(alb, spec.get("dirt", (74, 58, 40)), (1 - body) ** 2 * 0.75 + (1 - cord) ** 2 * 0.5)
    rubbed = smooth(0.8, 1.0, body) * smooth(0.45, 0.8, canvas.noise(canvas.metres * 0.12))
    alb = mix(alb, spec.get("worn", (208, 190, 150)), rubbed * spec.get("wear", 0.3))
    canvas.alb = alb * canvas.occlusion(0.6, depth=width * 0.12)[..., None]
    rough = spec.get("rough", 0.92) + (fibre - 0.5) * 0.08
    if spec.get("tar"):
        tar = smooth(0.42, 0.85, canvas.noise(canvas.metres * 0.08, stretch=(1.0, 2.5), rough=1.3))
        canvas.alb = mix(canvas.alb, (30, 22, 15), tar * 0.35)
        rough = rough - tar * 0.12
    canvas.rough = np.clip(rough, 0.3, 0.98).astype(np.float32)


def noise_along(canvas, cell_m, stretch):
    """Fibres: noise drawn out along the tile's y."""
    return canvas.noise(cell_m, stretch=(1.0, stretch), rough=0.8)


def net(canvas, scans, spec):
    """Twisted cords plaited over and under on both diagonals."""
    n, rng = canvas.n, canvas.rng
    u, v = grid(n)
    count = spec.get("cords", 18)
    sway = (canvas.noise(canvas.metres * 0.09) - 0.5) * 0.16
    p = count * (u + v) + sway
    q = count * (u - v) - sway
    spacing = canvas.metres / (count * np.sqrt(2.0))
    radius = spacing * 0.38
    layers = []
    for along, across, sign in ((p, q, 1.0), (q, p, -1.0)):
        t = np.mod(across, 1.0)
        body = half_round(t, 0.76)
        over = sign * np.sin(np.pi * along + np.pi * np.floor(across))
        twist = np.mod(3 * along + 1.6 * t, 1.0)
        lay = half_round(twist, 1.04)
        z = body * radius + over * radius * 0.6 + lay * radius * 0.5 * body
        z = np.where(body > 0, z, -2.0 * radius)
        shade = pick(rng, np.floor(across).astype(np.int64), count, 0.1) * (0.66 + 0.34 * lay) * (0.82 + 0.18 * body)
        layers.append((z.astype(np.float32), shade.astype(np.float32), body > 0))
    (za, sa, ina), (zb, sb, inb) = layers
    top = za >= zb
    height = np.where(top, za, zb)
    gap = ~(ina | inb)
    fibre = canvas.noise(0.01, rough=0.9)
    canvas.height = (height + np.where(gap, 0.0, (fibre - 0.5) * radius * 0.1)).astype(np.float32)

    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb = alb * np.where(top, sa, sb)[..., None] * (0.92 + 0.16 * fibre)[..., None]
    alb = alb * (1.0 + (canvas.noise(canvas.metres * 0.12, rough=1.2) - 0.5) * 0.12)[..., None]
    low = np.clip(-height / radius, 0, 1)
    alb = mix(alb, (96, 74, 50), low * 0.55)
    alb = mix(alb, (58, 42, 28), blur(gap.astype(np.float32), 1.0))
    canvas.alb = alb * canvas.occlusion(0.5, depth=radius * 0.9)[..., None]
    canvas.rough = np.clip(0.8 + (fibre - 0.5) * 0.12 + gap * 0.08, 0.4, 0.98).astype(np.float32)


# --- sailcloth --------------------------------------------------------------

def sailcloth(canvas, scans, spec):
    """Sewn cloths a metre wide: flat-felled seams, creases, old water marks."""
    n, rng = canvas.n, canvas.rng
    u, v = grid(n)
    cloths = spec.get("cloths", 4)
    y = v * cloths * np.ones((n, n), np.float32)
    creep = (canvas.noise(0.6) - 0.5) * 0.02
    y = y + creep
    from_seam = (np.abs(np.mod(y + 0.5, 1.0) - 0.5) * canvas.metres / cloths).astype(np.float32)
    band = np.clip((0.018 - from_seam) / 0.006, 0, 1)
    stitched = np.exp(-((from_seam - 0.010) / 0.0028) ** 2)
    stitch = stitched * (np.mod(u * canvas.metres / 0.028 + np.floor(y + 0.5) * 0.37, 1.0) < 0.62)
    crease = canvas.noise(0.3, stretch=(2.6, 1.0), rough=1.1) - 0.5
    slack = canvas.noise(0.7, rough=1.0) - 0.5
    pucker = (canvas.noise(0.05, stretch=(1.0, 3.0)) - 0.5) * np.exp(-(from_seam / 0.06) ** 2)
    weave = canvas.noise(0.009, rough=0.4) - 0.5
    canvas.height = (band * 0.0028 - stitch * 0.0014 + crease * 0.009 + slack * 0.012
                     + pucker * 0.005 + weave * 0.0006).astype(np.float32)

    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb = alb * pick(rng, np.floor(y + 0.0).astype(np.int64), cloths, 0.035)[..., None]
    alb = alb * (1.0 + weave * 0.09)[..., None]
    alb = alb * (1.0 + (canvas.noise(0.9, rough=1.6) - 0.5) * 0.1)[..., None]
    # Water left a tide line where each old puddle dried.
    wet = canvas.noise(0.45, rough=1.7)
    pooled = smooth(0.62, 0.66, wet)
    tide = np.clip(1 - np.abs(wet - 0.64) / 0.012, 0, 1) * smooth(0.4, 0.7, canvas.noise(0.3))
    alb = mix(alb, (176, 156, 122), pooled * 0.05 + tide * 0.12)
    alb = mix(alb, (150, 134, 108), np.exp(-(from_seam / 0.035) ** 2) * smooth(0.4, 0.8, canvas.noise(0.2)) * 0.3)
    alb = mix(alb, (142, 126, 100), stitch * 0.7)
    canvas.alb = alb * canvas.occlusion(0.35)[..., None]
    canvas.rough = np.clip(0.85 + weave * 0.1 - band * 0.03, 0.5, 0.98).astype(np.float32)


# --- brick ------------------------------------------------------------------

def brick(canvas, scans, spec):
    """Old fired brick in running bond, lime mortar raked back by weather."""
    n, rng = canvas.n, canvas.rng
    down = canvas.down
    u, v = grid(n)
    courses, across = spec.get("courses", 74), spec.get("across", 27)
    course_h, brick_w = canvas.metres / courses, canvas.metres / across
    wobble_x = (canvas.noise(0.12) - 0.5) * 0.006
    wobble_y = (canvas.noise(0.2) - 0.5) * 0.005
    fy = v * courses + wobble_y / course_h
    row = np.floor(fy).astype(np.int64)
    fx = u * across + np.mod(row, 2) * 0.5 + wobble_x / brick_w
    col = np.floor(fx).astype(np.int64)
    ident = np.mod(row, courses) * across + np.mod(col, across)
    total = courses * across
    # Distance inside each brick from its nearest edge, in metres, ragged.
    dx = (0.5 - np.abs(np.mod(fx, 1.0) - 0.5)) * brick_w
    dy = (0.5 - np.abs(np.mod(fy, 1.0) - 0.5)) * course_h
    chip = (canvas.noise(0.022, rough=1.4) - 0.5) * 0.012
    broken = smooth(0.66, 0.84, canvas.noise(0.06, rough=1.3)) * 0.014
    edge = (np.minimum(dx, dy) - 0.006 + chip - broken).astype(np.float32)
    face = smooth(0.0, 0.009, edge)
    offset = (rng.random(total) * 2 - 1).astype(np.float32)[ident]
    tip = (rng.random(total) * 2 - 1).astype(np.float32)[ident]
    lean = (np.mod(fy, 1.0) - 0.5) * tip * 0.0022
    pits = smooth(0.7, 0.85, canvas.noise(0.012, rough=0.8))
    grain = canvas.noise(0.008, rough=1.2) - 0.5
    lumpy = canvas.noise(0.05, rough=1.2) - 0.5
    sand = canvas.noise(0.007, rough=0.6) - 0.5
    canvas.height = (face * (0.006 + offset * 0.0022 + lean + lumpy * 0.003 - pits * 0.0016 + grain * 0.0009)
                     + (1 - face) * sand * 0.0016).astype(np.float32)

    clay = np.array([(150, 104, 82), (164, 116, 90), (138, 96, 78), (172, 130, 100), (146, 110, 92)], np.float32)
    kind = rng.integers(len(clay), size=total)
    colour = np.stack([srgb8(*c) for c in clay])[kind]
    fired = rng.random(total)
    colour[fired < 0.04] = srgb8(108, 80, 70)  # burnt headers
    colour[fired > 0.97] = srgb8(176, 142, 116)  # underfired
    colour = colour * (1 + 0.1 * (rng.random(total) * 2 - 1))[:, None]
    alb = colour.astype(np.float32)[ident]
    blush = canvas.noise(0.07, rough=1.3) - 0.5
    alb = alb * (1.0 + blush * 0.24 + grain * 0.22)[..., None]
    alb = mix(alb, (84, 62, 52), pits * 0.55)
    mortar = np.ones((n, n, 3), np.float32) * srgb8(156, 142, 124)
    mortar = mortar * (1.0 + sand * 0.3 + (canvas.noise(0.3) - 0.5) * 0.2)[..., None]
    alb = lerp(mortar, alb, face)
    # Weather: broad tone, a little lime bloom, soot and dust in the joints.
    alb = alb * (1.0 + (canvas.noise(0.6, rough=1.2) - 0.5) * 0.12)[..., None]
    bloom = smooth(0.66, 0.86, canvas.noise(0.4, rough=1.8)) * smooth(0.35, 0.75, canvas.noise(0.03))
    alb = mix(alb, (196, 182, 166), bloom * 0.35)
    runs = np.zeros((n, n), np.float32)
    for _ in range(int(canvas.metres ** 2 * 0.7)):
        stain(canvas, runs, rng.random() * n, rng.integers(courses) * n / courses,
              canvas.px(rng.uniform(0.12, 0.7)), canvas.px(rng.uniform(0.03, 0.12)), rng.uniform(0.3, 0.7))
    runs = blur(runs, canvas.px(0.008)) * (0.4 + canvas.noise(0.05, stretch=(1.0, 4.0)))
    alb = mix(alb, (78, 62, 52), runs * 0.55)
    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(0.45)[..., None]
    canvas.rough = np.clip(0.86 + grain * 0.1 + (1 - face) * 0.08 - (fired < 0.04)[ident] * face * 0.2,
                           0.4, 0.98).astype(np.float32)
    canvas.down = down


# --- paint ------------------------------------------------------------------

def flake(canvas, scans, spec, proud):
    """Paint chalks, then lets go where the metal is exposed. `proud` is how much
    each pixel stands out to be knocked, 0 to 1."""
    n, rng = canvas.n, canvas.rng
    chalk = smooth(0.48, 0.82, canvas.noise(0.45, rough=1.6))
    y = lum(canvas.alb)[..., None]
    pale = lerp(canvas.alb, np.ones_like(canvas.alb) * y * 1.45 + 0.03, 0.45)
    canvas.alb = lerp(canvas.alb, pale, chalk * spec.get("chalk", 0.35))
    peel = canvas.noise(0.014, rough=0.9) - 0.5
    canvas.height += peel * 0.00012

    broken = canvas.noise(0.09, rough=1.2)
    broken = 0.62 * broken + 0.16 * canvas.noise(0.014, rough=1.0) + 0.22 * canvas.noise(0.3, rough=1.1)
    reach = broken + proud * spec.get("edge_bias", 0.3)
    cut = float(np.quantile(reach[::3, ::3], 1.0 - spec.get("chips", 0.05)))
    bare = smooth(cut, cut + 0.012, reach)
    halo = np.clip(blur(bare, canvas.px(0.007)) * 2.2, 0, 1) * (1 - bare)
    canvas.height -= bare * 0.0007
    rust_scan = scans.get("rust_coarse_01", canvas.ppm * 1.4)
    ox, oy = rng.integers(rust_scan["size"], size=2)
    ix = (np.arange(n) + ox) % rust_scan["size"]
    iy = (np.arange(n) + oy) % rust_scan["size"]
    ry = lum(rust_scan["alb"][np.ix_(iy, ix)])
    shade = np.clip(ry / max(float(ry.mean()), 1e-4), 0.55, 1.5)[..., None]
    rust = lerp(srgb8(104, 68, 48) * shade, srgb8(154, 98, 62) * shade, smooth(0.4, 0.75, canvas.noise(0.05)))
    canvas.alb = mix(canvas.alb, spec.get("primer", (150, 116, 96)), halo * 0.55)
    canvas.alb = lerp(canvas.alb, rust, bare * 0.94)

    runs = np.zeros((n, n), np.float32)
    ys, xs = np.nonzero((bare > 0.6) & (np.roll(bare, -canvas.down, 0) < 0.3))
    for i in rng.permutation(len(ys))[: int(canvas.metres ** 2 * spec.get("runs", 2.5))]:
        stain(canvas, runs, xs[i], ys[i], canvas.px(rng.uniform(0.05, 0.3)),
              canvas.px(rng.uniform(0.012, 0.035)), rng.uniform(0.35, 0.8))
    runs = blur(runs, canvas.px(0.003)) * (0.45 + canvas.noise(0.02, stretch=(1.0, 5.0)))
    canvas.alb = mix(canvas.alb, (128, 84, 54), np.clip(runs, 0, 0.6))

    for _ in range(int(canvas.metres ** 2 * spec.get("scratches", 1.2))):
        x0, y0, turn = rng.random() * n, rng.random() * n, rng.uniform(-0.5, 0.5)
        length = int(canvas.px(rng.uniform(0.05, 0.35)))
        k = np.arange(length)
        xs_, ys_ = (x0 + k * np.cos(turn)).astype(int) % n, (y0 + k * np.sin(turn)).astype(int) % n
        canvas.alb[ys_, xs_] = lerp(canvas.alb[ys_, xs_], canvas.alb[ys_, xs_] * 1.3 + 0.03, 0.6)

    canvas.alb = np.clip(canvas.alb, 0, 1)
    rough = spec.get("rough", 0.55) + chalk * 0.16 + peel * 0.05
    canvas.rough = np.clip(lerp(rough, 0.86, np.clip(bare + runs * 0.6, 0, 1)), 0.25, 0.95).astype(np.float32)


def painted_plate(canvas, scans, spec):
    """Riveted plate under one colour of paint, chipped at rivets and lap edges."""
    iron(canvas, scans, dict(spec, rust=0.0, scale=0.15, wear=0.0, mottle=0.2, tone=0.06))
    canvas.share_rusted = None
    relief = canvas.height - blur(canvas.height, canvas.px(0.015))
    proud = smooth(0.0007, 0.004, relief)
    flake(canvas, scans, spec, proud)
    canvas.alb = canvas.alb * canvas.occlusion(0.2)[..., None]


def painted(canvas, scans, spec):
    """Painted sheet with no seam: orange peel, chalk, a few dents and chips."""
    n = canvas.n
    canvas.alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    canvas.alb *= (1.0 + (canvas.noise(0.9, rough=1.6) - 0.5) * 0.08)[..., None]
    mottle, _ = periodic_detail(canvas, scans, "rusty_metal_sheet", 1.0, 0.09)
    canvas.alb *= (1.0 + (mottle - 1.0) * 0.08)[..., None]
    dents = smooth(0.68, 0.9, canvas.noise(0.16, rough=1.0))
    canvas.height = (-dents * 0.0022 + (canvas.noise(0.8) - 0.5) * 0.004).astype(np.float32)
    flake(canvas, scans, spec, smooth(0.1, 0.8, dents))


def enamel(canvas, scans, spec):
    """Glazed steel panels: rounded edges, a screw in each corner, black where chipped."""
    n, rng = canvas.n, canvas.rng
    u, v = grid(n)
    cells = spec.get("panels", 2)
    size = canvas.metres / cells
    fx, fy = u * cells * np.ones((n, n), np.float32), v * cells * np.ones((n, n), np.float32)
    ident = (np.floor(fy).astype(np.int64) % cells) * cells + np.floor(fx).astype(np.int64) % cells
    dx = (0.5 - np.abs(np.mod(fx, 1.0) - 0.5)) * size
    dy = (0.5 - np.abs(np.mod(fy, 1.0) - 0.5)) * size
    edge = (np.minimum(dx, dy) - 0.0025).astype(np.float32)
    shoulder = np.sqrt(np.clip(1 - (1 - np.clip(edge / 0.016, 0, 1)) ** 2, 0, 1))
    wave = canvas.noise(0.25, rough=1.0) - 0.5
    canvas.height = (shoulder * 0.0045 + wave * 0.0012).astype(np.float32)
    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb *= pick(rng, ident, cells * cells, 0.025)[..., None]
    alb *= (1.0 + (canvas.noise(0.3, rough=1.6) - 0.5) * 0.07)[..., None]
    gasket = smooth(0.0015, -0.0005, edge)
    grime = np.exp(-np.clip(edge, 0, None) / 0.018) * smooth(0.35, 0.8, canvas.noise(0.1))
    alb = mix(alb, (128, 112, 90), grime * 0.45)
    alb = mix(alb, (52, 46, 40), gasket)
    screw = np.zeros((n, n), np.float32)
    seat = np.zeros((n, n), np.float32)
    for gy in range(cells):
        for gx in range(cells):
            for sx in (0.032, size - 0.032):
                for sy in (0.032, size - 0.032):
                    cx, cy = canvas.px(gx * size + sx), canvas.px(gy * size + sy)
                    at, cover, _ = dome(canvas, cx, cy, 0.009, 0.0032, flat=0.35)
                    screw[at] = np.maximum(screw[at], cover)
                    at, cover, _ = dome(canvas, cx, cy, 0.0135, 0.0)
                    seat[at] = np.maximum(seat[at], cover)
    alb = mix(alb, (116, 108, 96), np.clip(seat - screw, 0, 1) * 0.7)
    alb = mix(alb, (168, 164, 154), screw)
    # Glaze breaks where it is struck: mostly at edges and round screws.
    reach = canvas.noise(0.03, rough=1.4) + np.exp(-np.clip(edge, 0, None) / 0.012) * 0.28 + seat * 0.12
    cut = float(np.quantile(reach[::3, ::3], 1.0 - spec.get("chips", 0.012)))
    bare = smooth(cut, cut + 0.008, reach) * (1 - gasket) * (1 - screw)
    halo = np.clip(blur(bare, canvas.px(0.005)) * 2.5, 0, 1) * (1 - bare)
    canvas.height -= bare * 0.0008
    alb = mix(alb, (150, 108, 72), halo * 0.55)
    ground = lerp(srgb8(46, 38, 34), srgb8(112, 72, 48), smooth(0.45, 0.75, canvas.noise(0.02)))
    alb = lerp(alb, np.broadcast_to(ground, alb.shape), bare)
    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(0.3)[..., None]
    dull = smooth(0.55, 0.85, canvas.noise(0.2, rough=1.5))
    rough = 0.45 + dull * 0.2 + grime * 0.2
    canvas.rough = np.clip(lerp(rough, 0.9, np.clip(bare + gasket, 0, 1)), 0.2, 0.95).astype(np.float32)


# --- heat, soot, bronze, glass ----------------------------------------------

def hot_steel(canvas, scans, spec):
    """Mill scale over steel that has been hot: straw, bronze and slate temper
    colours ring the places that were hottest, and scale has flaked there."""
    n = canvas.n
    mottle, scan_rough = periodic_detail(canvas, scans, "rusty_metal_sheet", 1.0, 0.09)
    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb *= (1.0 + (mottle - 1.0) * 0.18)[..., None]
    heat = canvas.noise(0.5, rough=1.1) + (canvas.noise(0.14, rough=1.2) - 0.5) * 0.12
    lo, hi = float(np.quantile(heat[::4, ::4], 0.45)), float(np.quantile(heat[::4, ::4], 0.97))
    t = np.clip((heat - lo) / (hi - lo), 0, 1.2)
    for at, width, colour, amount in ((0.2, 0.2, (196, 174, 130), 0.3), (0.45, 0.19, (166, 132, 110), 0.26),
                                      (0.68, 0.2, (132, 138, 156), 0.28), (0.98, 0.3, (122, 128, 134), 0.3)):
        alb = mix(alb, colour, np.exp(-((t - at) / width) ** 2) * amount)
    scale = smooth(0.62, 0.72, canvas.noise(0.035, rough=1.6)) * smooth(0.45, 0.9, t)
    alb = mix(alb, (98, 94, 92), scale * 0.22)
    pits = smooth(0.82, 0.92, canvas.noise(0.012, rough=0.9))
    alb = mix(alb, (110, 92, 80), pits * 0.35)
    dust = smooth(0.55, 0.85, canvas.noise(0.3, rough=1.4))
    alb = mix(alb, (188, 168, 142), dust * 0.2)
    canvas.alb = alb
    canvas.height = (scale * 0.0009 - pits * 0.0006 + (mottle - 1.0) * 0.0006
                     + (canvas.noise(0.5) - 0.5) * 0.003).astype(np.float32)
    canvas.rough = np.clip(0.48 + scan_rough * 0.04 + scale * 0.22 + dust * 0.15 - np.exp(-((t - 0.5) / 0.3) ** 2) * 0.08,
                           0.25, 0.9).astype(np.float32)


def soot(canvas, scans, spec):
    """A stained wall or flue: soot licks up from where the smoke came and lies
    velvet-black at the root."""
    n, rng = canvas.n, canvas.rng
    x = np.arange(n, dtype=np.float32)[None, :] + 0.5
    y = np.arange(n, dtype=np.float32)[:, None] + 0.5
    mottle, _ = periodic_detail(canvas, scans, "rusty_metal_sheet", 1.0, 0.09)
    alb = np.ones((n, n, 3), np.float32) * srgb8(162, 154, 146)
    alb *= (1.0 + (mottle - 1.0) * 0.12 + (canvas.noise(1.4, rough=1.6) - 0.5) * 0.14)[..., None]
    smoke = np.zeros((n, n), np.float32)
    bend = (canvas.noise(0.9, rough=0.8) - 0.5) * canvas.px(0.1)
    for _ in range(int(canvas.metres ** 2 * spec.get("licks", 8.0))):
        cx, cy = rng.random() * n, rng.random() * n
        rise = canvas.px(rng.uniform(0.25, 1.1))
        half = canvas.px(rng.uniform(0.035, 0.13))
        above = np.mod(-canvas.down * (y - cy), n).astype(np.float32)
        t = above / rise
        wide = half * (0.55 + 1.1 * t)
        dx = np.mod(x - cx + bend + n / 2, n) - n / 2
        lick = np.exp(-(dx / wide) ** 2) * np.clip(1 - t, 0, 1) * smooth(0.0, 0.08, t) * rng.uniform(0.15, 0.5)
        smoke = 1 - (1 - smoke) * (1 - lick)
    ragged = canvas.noise(0.09, stretch=(1.0, 3.0), rough=1.4)
    smoke = np.clip(smoke * (0.6 + 0.8 * ragged), 0, 1).astype(np.float32)
    alb = mix(alb, (58, 52, 48), smoke * 0.9)
    specks = smooth(0.86, 0.95, canvas.noise(0.02, rough=0.7))
    alb = mix(alb, (66, 60, 56), specks * 0.3)
    canvas.alb = alb
    grain = canvas.noise(0.012, rough=1.1) - 0.5
    canvas.height = ((mottle - 1.0) * 0.0012 + grain * 0.0006 + smoke * grain * 0.0008).astype(np.float32)
    canvas.rough = np.clip(0.88 + smoke * 0.09 + grain * 0.05, 0.6, 0.98).astype(np.float32)


def bronze(canvas, scans, spec):
    """Sand-cast bronze: green where water stays in the hollows, gold where hands go."""
    n = canvas.n
    swell = canvas.noise(0.12, rough=1.1)
    fine = canvas.noise(0.05, rough=1.5)
    sand = canvas.noise(0.006, rough=0.6) - 0.5
    pits = smooth(0.82, 0.92, canvas.noise(0.014, rough=0.8))
    canvas.height = ((swell - 0.5) * 0.009 + (fine - 0.5) * 0.003 + sand * 0.0005 - pits * 0.0012).astype(np.float32)
    mottle, scan_rough = periodic_detail(canvas, scans, "rusty_metal_sheet", 1.0, 0.07)
    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb *= (1.0 + (mottle - 1.0) * 0.08 + sand * 0.1)[..., None]
    alb = mix(alb, (104, 80, 52), smooth(0.45, 0.75, canvas.noise(0.16, rough=1.2)) * 0.25)
    hollow = 0.65 * smooth(0.52, 0.3, swell) + 0.35 * smooth(0.55, 0.3, fine)
    green = smooth(0.45, 0.95, hollow + (canvas.noise(0.06, rough=1.2) - 0.5) * 0.3)
    verdigris = lerp(srgb8(92, 122, 102), srgb8(132, 160, 138), smooth(0.3, 0.8, canvas.noise(0.1, rough=1.4)))
    alb = lerp(alb, verdigris * np.ones_like(alb), green * 0.7)
    alb = mix(alb, (84, 64, 42), pits * 0.2)
    high = smooth(0.6, 0.8, swell) * smooth(0.4, 0.7, fine)
    alb = mix(alb, (174, 142, 98), high * 0.2)
    canvas.alb = np.clip(alb, 0, 1) * canvas.occlusion(0.3)[..., None]
    canvas.rough = np.clip(0.52 + scan_rough * 0.015 + green * 0.2 - high * 0.14 + sand * 0.04, 0.3, 0.85).astype(np.float32)


def wired_glass(canvas, scans, spec):
    """Old wired glass: a diamond mesh inside the pane, grime, rain tracks."""
    n, rng = canvas.n, canvas.rng
    u, v = grid(n)
    count = spec.get("diamonds", 48)
    sag = (canvas.noise(0.35) - 0.5) * 0.14
    wire = np.zeros((n, n), np.float32)
    for line in (count * (u + v) + sag, count * (u - v) + sag):
        away = np.abs(np.mod(line, 1.0) - 0.5) * canvas.metres / (count * np.sqrt(2.0))
        wire = np.maximum(wire, np.clip((0.0022 - away) * canvas.ppm, 0, 1))
    alb = np.ones((n, n, 3), np.float32) * srgb8(*spec["mean"])
    alb *= (1.0 + (canvas.noise(1.0, rough=1.5) - 0.5) * 0.1)[..., None]
    film = smooth(0.4, 0.85, canvas.noise(0.5, rough=1.8))
    alb = mix(alb, (170, 160, 140), film * 0.45)
    tracks = np.zeros((n, n), np.float32)
    for _ in range(int(canvas.metres ** 2 * 7)):
        stain(canvas, tracks, rng.random() * n, rng.random() * n, canvas.px(rng.uniform(0.1, 0.8)),
              canvas.px(rng.uniform(0.008, 0.03)), rng.uniform(0.35, 0.9))
    tracks = blur(tracks, canvas.px(0.0025))
    alb = mix(alb, (186, 180, 164), tracks * 0.4)
    spots = smooth(0.88, 0.96, canvas.noise(0.02, rough=0.6)) * film
    alb = mix(alb, (196, 190, 176), spots * 0.5)
    alb = mix(alb, (82, 88, 86), wire * 0.6)
    canvas.alb = alb
    canvas.height = ((canvas.noise(0.22, rough=0.6) - 0.5) * 0.0022 + tracks * 0.0002).astype(np.float32)
    canvas.rough = np.clip(0.1 + film * 0.3 + tracks * 0.2 + spots * 0.3, 0.05, 0.8).astype(np.float32)


# --- tiles ------------------------------------------------------------------

def tile(kind, size, metres, down, mean, spread, **more):
    return dict(kind=kind, size=size, metres=metres, down=down, mean=mean, spread=spread, **more)


TILES.update({
    "w1_teal_paint": tile(painted_plate, 1024, 4.2, -1, (98, 123, 113), 12.0, strakes=3, butts=(1, 0, 1),
                          chips=0.04, chalk=0.3, rough=0.55, edge_bias=0.42),
    "w1_signal_orange": tile(painted, 1024, 4.2, -1, (232, 86, 21), 5.5, chips=0.012, chalk=0.14,
                             rough=0.52, primer=(172, 120, 96)),
    "workshop-enamel-painted": tile(enamel, 1024, 1.2, 1, (218, 213, 200), 10.0),
    "w1_brick": tile(brick, 2048, 6.38, -1, (148, 114, 95), 11.0),
    "nb3_w1_hot_steel": tile(hot_steel, 1024, 4.2, -1, (184, 178, 177), 5.0),
    "nb3_w1_soot": tile(soot, 1024, 5.0, -1, (148, 143, 140), 11.0),
    "w3_cast_bronze": tile(bronze, 1024, 2.4, 1, (147, 116, 74), 7.5),
    "w1_window_glass": tile(wired_glass, 1024, 3.0, 1, (132, 157, 159), 9.0),
    "nb3_w3_sailcloth_canopy": tile(sailcloth, 1024, 4.0, 1, (229, 224, 206), 6.0),
    "nb3_w3_braided_net": tile(net, 1024, 2.4, 1, (196, 172, 128), 19.0),
    "w1_mooring_rope": tile(rope, 512, 1.2, 1, (181, 160, 121), 17.0),
    "w3_tarred_rope": tile(rope, 1024, 1.0, 1, (61, 43, 27), 11.0, tar=True, dirt=(22, 15, 10),
                           worn=(104, 80, 54), wear=0.2, rough=0.9),
})
