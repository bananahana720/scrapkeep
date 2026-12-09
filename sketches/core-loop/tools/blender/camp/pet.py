"""Headless recipe for the camp pet: camp_pet.glb, camp_pet_pen.glb and the three toys camp_toy_ball.glb,
camp_toy_wrench.glb, camp_toy_tire.glb (camp kit, _camp.py header, PR-10 NB3 overhaul).

camp_pet: retired Fleet worker drone rewired by Moss as a handcrafted camp pet matching NB3 Panel 5 (`camp_pet_ref.png`):
rounded dark-iron chassis with bolted Fleet-oxide shoulder plates, riveted hammered-copper belly repair belt, big warm
amber-gold headlamp eye in a hooded copper bezel (never mint, never hazard red), friendly smile-slot jaw, tilted ear-
antennae (one charmingly bent with a copper repair splint), riveted copper collar with swinging brass Fleet tag,
articulated scrap legs with bone cloth bandage on front-right leg, and a coiled copper antenna tail capped with a chunky
hex bolt. Origin on ground under centre, facing +Z. Class enemy, 1 draw, 1.0000 watertight manifold.
Sockets preserved verbatim: head, eye, tail, mouth, paw_fl, paw_fr, paw_bl, paw_br.

camp_pet_pen: low circular timber post-and-rail pen fence with twin rails and capped entry posts, half-barrel wooden-
stave & salvage-drum kennel on timber cradle skids with iron hoops and corrugated copper roof, copper bolt-bowl packed
with hex hardware, slatted toy-bin crate, and worn earth/stone pet home patch. Class detail.

camp_toy_ball / camp_toy_wrench / camp_toy_tire: handcrafted high-craft pet toys symmetric about y = 0. Class prop each.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/pet.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk


def ell(s, c, r, color, nu=14, nv=8):
    """A closed watertight ellipsoid centred at c with radii r = (rx, ry, rz): nu around, nv latitude bands."""
    cx, cy, cz = c
    rx, ry, rz = r
    verts = [(cx, cy - ry, cz)]
    for j in range(1, nv):
        th = -math.pi / 2 + math.pi * j / nv
        for i in range(nu):
            ph = math.tau * i / nu
            verts.append((cx + rx * math.cos(th) * math.cos(ph), cy + ry * math.sin(th), cz + rz * math.cos(th) * math.sin(ph)))
    verts.append((cx, cy + ry, cz))
    top = len(verts) - 1
    faces = [(0, 1 + (i + 1) % nu, 1 + i) for i in range(nu)]
    for j in range(nv - 2):
        b = 1 + j * nu
        for i in range(nu):
            k = (i + 1) % nu
            faces.append((b + i, b + k, b + nu + k, b + nu + i))
    b = 1 + (nv - 2) * nu
    faces += [(top, b + i, b + (i + 1) % nu) for i in range(nu)]
    s.add(verts, faces, color)


def surf(c, r, d):
    m = math.sqrt(sum(v * v for v in d))
    return tuple(c[k] + r[k] * d[k] / m for k in range(3))


def patch(s, c, r, d, size, color, nu=8):
    """A bolted plate / chipped oxide patch fitted onto an ellipsoid's surface in direction d."""
    p = surf(c, r, d)
    ax = max(range(3), key=lambda k: abs(d[k]))
    rad = [size, size, size]
    rad[ax] = 0.042
    q = list(p)
    q[ax] -= 0.014 * (1 if d[ax] > 0 else -1)
    ell(s, tuple(q), tuple(rad), color, nu, 4)


def belt(s, c, r, z, half, grow, color, n=14):
    """A closed riveted copper patch band round the barrel torso at longitudinal coordinate z."""
    k = math.sqrt(max(0.0, 1.0 - ((z - c[2]) / r[2]) ** 2))
    quad = [(0.96, z - half), (1.0 + grow, z - half), (1.0 + grow, z + half), (0.96, z + half)]
    verts = [(c[0] + r[0] * k * f * math.cos(math.tau * i / n), c[1] + r[1] * k * f * math.sin(math.tau * i / n), zz)
             for i in range(n) for f, zz in quad]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        for q in range(4):
            m = (q + 1) % 4
            faces.append((i * 4 + q, i * 4 + m, j * 4 + m, j * 4 + q))
    s.add(verts, faces, color)


BODY_C, BODY_R = (0.0, 0.62, -0.05), (0.43, 0.32, 0.50)
HEAD_C, HEAD_R = (0.03, 0.92, 0.34), (0.38, 0.36, 0.36)
LEGS = {"fl": (0.24, 0.30), "fr": (-0.24, 0.30), "bl": (0.24, -0.34), "br": (-0.24, -0.34)}
TAIL = [(0.0, 0.80, -0.50), (0.0, 0.93, -0.74), (0.04, 1.14, -0.80), (0.0, 1.30, -0.72)]
EYE = (0.03, 0.95, 0.77)
MOUTH = (0.03, 0.66, 0.66)


def pet(s):
    # Rounded dark-iron barrel chassis + slightly tilted expressive head dome.
    ell(s, BODY_C, BODY_R, "iron", 16, 10)
    ell(s, HEAD_C, HEAD_R, "iron_hi", 16, 10)
    # Spine ridge seam + rear exhaust vent plate on the barrel rump.
    cp.obox(s, (0.07, 0.05, 0.64), (0.0, 0.92, -0.10), T["iron_rim"])
    pk.disc_z(s, 0.0, 0.16, -0.57, -0.51, 10, T["iron_hi"], at=(0.0, 0.64))
    pk.disc_z(s, 0.0, 0.11, -0.58, -0.55, 10, T["charcoal"], at=(0.0, 0.64))

    # Articulated scrap-metal legs: hip shoulder joint, tapered shin, copper knee cuff, paw pad + 3 iron toe claws.
    for k, (x, z) in sorted(LEGS.items()):
        ell(s, (x, 0.44, z), (0.13, 0.11, 0.13), "iron_hi", 10, 6)
        pk.frustum(s, 0.095, 0.115, 0.08, 0.44, 8, T["iron"], caps=(True, True), at=(x, z))
        pk.frustum(s, 0.125, 0.125, 0.25, 0.31, 8, T["copper_dk"], caps=(True, True), at=(x, z))
        pk.frustum(s, 0.16, 0.135, 0.0, 0.095, 8, T["charcoal"], caps=(True, True), at=(x, z))
        # Three little articulated front toe stubs on every paw.
        for toe in (-0.075, 0.0, 0.075):
            cp.obox(s, (0.048, 0.055, 0.075), (x + toe, 0.032, z + 0.135), T["iron_rim"])

    # Hero Big Warm Amber-Gold Headlamp Eye in a clean beveled round hammered-copper bezel matching camp_pet_ref.png!
    # Zero rectangular forehead plank; smooth stepped circular housing + convex glowing golden-amber ribbed glass dome.
    ex, ey, ez = EYE
    pk.disc_z(s, 0.0, 0.295, ez - 0.28, ez - 0.10, 16, T["copper_dk"], at=(ex, ey))
    pk.disc_z(s, 0.215, 0.305, ez - 0.115, ez - 0.025, 16, T["copper"], at=(ex, ey))
    pk.disc_z(s, 0.195, 0.235, ez - 0.06, ez - 0.015, 16, T["iron_hi"], at=(ex, ey))
    # Convex glowing warm amber-gold glass dome (rich golden orange -> bright amber -> sunlit gold center, never pale cream).
    ell(s, (ex, ey, ez - 0.105), (0.215, 0.215, 0.135), "amber", 16, 8)
    ell(s, (ex, ey, ez - 0.075), (0.165, 0.165, 0.115), "amber_hi", 14, 6)
    ell(s, (ex, ey, ez - 0.048), (0.105, 0.105, 0.095), "flame_core", 12, 6)
    for k in range(6):
        ang = math.tau * k / 6 + math.pi / 6
        pk.hexstud(s, (ex + 0.262 * math.cos(ang), ey + 0.262 * math.sin(ang), ez - 0.032), (0, 0, 1), 0.024, 0.022, T["brass"])

    # Friendly bolted smile-slot jaw plate & cheek bolts.
    mx, my, mz = MOUTH
    cp.obox(s, (0.36, 0.11, 0.07), (mx, my + 0.01, mz - 0.06), T["iron"], pitch=0.14)
    for dx, dy, roll in ((-0.10, -0.012, 0.36), (0.0, -0.032, 0.0), (0.10, -0.012, -0.36)):
        cp.obox(s, (0.11, 0.034, 0.042), (mx + dx, my + dy + 0.025, mz - 0.02), T["charcoal"], roll=roll)
    for sx in (-1, 1):
        pk.hexstud(s, (HEAD_C[0] + sx * 0.36, 0.90, 0.30), (sx, 0, 0), 0.048, 0.045, T["copper"])

    # Charming balanced paired metallic ear-cones matching camp_pet_ref.png (both clearly readable from front & 3/4,
    # with a subtle hammered-copper repair cuff on the right ear).
    # Left ear (+X): compact forward-canted oxide/copper cone + dark tip collar.
    pk.tube(s, (0.25, 1.13, 0.30), (0.43, 1.32, 0.35), 0.095, 0.046, 10, T["oxide"], caps=(True, True))
    pk.tube(s, (0.28, 1.16, 0.31), (0.33, 1.21, 0.32), 0.100, 0.088, 10, T["copper"], caps=(True, True))
    # Right ear (-X): slightly canted partner cone with hammered-copper repair collar!
    pk.tube(s, (-0.19, 1.15, 0.30), (-0.38, 1.30, 0.35), 0.095, 0.046, 10, T["oxide"], caps=(True, True))
    pk.tube(s, (-0.25, 1.20, 0.32), (-0.31, 1.24, 0.33), 0.092, 0.078, 10, T["copper_hi"], caps=(True, True))

    # Riveted copper collar + buckle ring + swinging hammered-brass Fleet requisition tag!
    pk.disc_z(s, 0.29, 0.39, 0.18, 0.31, 14, T["copper_dk"], at=(0.0, 0.78))
    pk.disc_z(s, 0.32, 0.405, 0.21, 0.28, 14, T["copper"], at=(0.0, 0.78))
    pk.tube(s, (0.0, 0.46, 0.30), (0.0, 0.42, 0.39), 0.028, 0.028, 6, T["copper"], caps=(True, True))
    cp.obox(s, (0.19, 0.23, 0.036), (0.0, 0.33, 0.405), T["brass"])
    cp.obox(s, (0.12, 0.04, 0.042), (0.0, 0.37, 0.415), T["iron"])
    cp.obox(s, (0.06, 0.06, 0.042), (0.0, 0.29, 0.415), T["copper_dk"], roll=math.pi / 4)

    # Coiled copper spring-antenna tail wagging upward, capped with a chunky hammered-copper hex bolt & washer!
    cp.pipe_run(s, TAIL, r=0.034, segs=6, color="iron_hi", flange_color="copper")
    for k in range(3):
        t = 0.25 + 0.25 * k
        tx = TAIL[1][0] * (1 - t) + TAIL[2][0] * t
        ty = TAIL[1][1] * (1 - t) + TAIL[2][1] * t
        tz = TAIL[1][2] * (1 - t) + TAIL[2][2] * t
        pk.frustum(s, 0.062, 0.062, ty - 0.018, ty + 0.018, 8, T["copper_hi"], caps=(True, True), at=(tx, tz))
    pk.hexstud(s, TAIL[-1], (0, 0.5, 0.2), 0.095, 0.105, T["copper"])

    # Bolted Fleet-oxide shoulder armor plates + riveted copper belly repair belt + weathered paint chips.
    patch(s, BODY_C, BODY_R, (0.55, 1.0, -0.35), 0.19, "oxide", 10)
    patch(s, BODY_C, BODY_R, (-1.0, 0.25, 0.28), 0.16, "oxide", 10)
    patch(s, BODY_C, BODY_R, (1.0, 0.25, 0.28), 0.15, "oxide", 10)
    patch(s, HEAD_C, HEAD_R, (-1.0, 0.60, -0.10), 0.13, "oxide", 8)
    patch(s, BODY_C, BODY_R, (0.88, 0.22, 0.50), 0.075, "concrete_lt", 8)
    patch(s, BODY_C, BODY_R, (-0.20, 1.0, 0.68), 0.065, "concrete_lt", 8)
    belt(s, BODY_C, BODY_R, -0.18, 0.115, 0.078, T["copper"], 14)
    belt(s, BODY_C, BODY_R, -0.18, 0.032, 0.096, T["copper_dk"], 14)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6 + 0.25
        pk.hexstud(s, (BODY_R[0] * 1.07 * math.cos(a), BODY_C[1] + BODY_R[1] * 1.07 * math.sin(a), -0.18),
                   (math.cos(a), math.sin(a), 0), 0.036, 0.032, T["brass"])

    # Moss's multi-layered bone/parchment cloth bandage wrap on front-right leg!
    x, z = LEGS["fr"]
    for k, y in enumerate((0.12, 0.19, 0.26, 0.33)):
        r_b = 0.138 + 0.008 * (k % 2)
        pk.frustum(s, r_b, r_b, y, y + 0.062, 8, T["bone"] if k % 2 == 0 else T["ledger"], caps=(True, True), at=(x, z))
    cp.obox(s, (0.08, 0.11, 0.04), (x - 0.13, 0.26, z + 0.04), T["parchment"], roll=0.35)


def pet_sockets():
    out = {"head": HEAD_C, "eye": EYE, "tail": TAIL[0], "mouth": MOUTH}
    for k, (x, z) in sorted(LEGS.items()):
        out["paw_" + k] = (x, 0.0, z)
    return out


def check_pet(s):
    lo, hi = cp.bounds(s)
    assert abs(lo[1]) < 0.01 and 1.25 < hi[1] < 1.45, ("pet height", lo, hi)
    assert hi[2] > 0.7 and lo[2] > -0.95 and hi[0] < 0.75 and lo[0] > -0.75, ("pet footprint", lo, hi)


PEN_R = 9.0
POST_ANGLES = [a for a in range(-180, 180, 15) if abs(a) > 20]
KENNEL = (-3.5, -5.5)
BOWL = (3.4, -4.4)
BIN = (-6.0, -1.5)
HOME = (1.2, -1.8)


def pen_pt(a, r=PEN_R):
    a = math.radians(a)
    return (r * math.sin(a), r * math.cos(a))


def fence(s):
    # Sturdy timber post-and-rail pen fence with copper weather caps, twin rails, and taller gate entry posts!
    for k, a in enumerate(POST_ANGLES):
        x, z = pen_pt(a)
        is_gate = abs(a) == 30
        h = 1.28 if is_gate else 1.04
        w = 0.32 if is_gate else 0.25
        if is_gate:
            cp.chamfer_box(s, (w, h, w), (x, h / 2, z), cp.jitter_tone("timber", k, 0.10), bevel=0.025, yaw=math.radians(a))
            cp.chamfer_box(s, (w + 0.07, 0.07, w + 0.07), (x, h + 0.035, z), T["copper"], bevel=0.02, yaw=math.radians(a))
            cp.lamp(s, x, h + 0.18, z, 0.11, "glass_warm")
        else:
            cp.obox(s, (w, h, w), (x, h / 2, z), cp.jitter_tone("timber", k, 0.10), yaw=math.radians(a))
            cp.obox(s, (w + 0.06, 0.06, w + 0.06), (x, h + 0.03, z), T["copper_dk"], yaw=math.radians(a))
    for a in POST_ANGLES:
        nxt = -180 if a + 15 == 180 else a + 15
        if nxt not in POST_ANGLES:
            continue
        (x0, z0), (x1, z1) = pen_pt(a), pen_pt(a + 15)
        mid = math.radians(a + 7.5)
        ln = math.hypot(x1 - x0, z1 - z0) - 0.16
        mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
        for ry, col in ((0.38, "timber"), (0.76, "timber_lt")):
            cp.obox(s, (ln, 0.17, 0.085), (mx, ry, mz), T[col], yaw=mid)


def kennel_box(s):
    s.box((1.9, 2.0, 2.0), (KENNEL[0], 1.0, KENNEL[1]), T["iron"])


def pen(s):
    fence(s)
    # Half-barrel wooden-stave & salvage-drum kennel on timber cradle skids with iron hoops & corrugated copper roof!
    kx, kz = KENNEL
    for dz in (-0.64, 0.64):
        cp.chamfer_box(s, (1.92, 0.20, 0.24), (kx, 0.10, kz + dz), T["timber_dk"], bevel=0.03)
    pk.tube(s, (kx, 0.90, kz - 0.94), (kx, 0.90, kz + 0.94), 0.86, 0.86, 14, T["timber"], caps=(True, True))
    # Individual wood barrel staves around the upper half of the kennel drum.
    for i in range(9):
        ang = math.radians(-80 + i * 20)
        sx = kx + 0.86 * math.sin(ang)
        sy = 0.90 + 0.86 * math.cos(ang)
        cp.obox(s, (0.24, 0.06, 1.88), (sx, sy, kz), cp.jitter_tone("timber_lt" if i % 2 == 0 else "oxide", i, 0.10), roll=-ang)
    # Three heavy riveted forged-iron barrel hoops binding the kennel staves.
    for dz in (-0.68, 0.0, 0.68):
        pk.tube(s, (kx, 0.90, kz + dz - 0.045), (kx, 0.90, kz + dz + 0.045), 0.91, 0.91, 14, T["iron_hi"], caps=(True, True))
    # Recessed dark-charcoal arched entrance doorway + iron frame collar + brass pet nameplate above!
    pk.disc_z(s, 0.0, 0.52, kz + 0.92, kz + 0.97, 12, T["charcoal"], at=(kx, 0.66))
    s.box((1.00, 0.66, 0.044), (kx, 0.33, kz + 0.944), T["charcoal"])
    pk.disc_z(s, 0.50, 0.62, kz + 0.93, kz + 1.00, 12, T["iron_hi"], at=(kx, 0.66))
    s.box((0.54, 0.20, 0.05), (kx, 1.38, kz + 0.98), T["brass"])
    # Ribbed corrugated hammered-copper pitched roof with ridge cap & gable fascia boards.
    for sx in (-1, 1):
        cp.obox(s, (1.06, 0.075, 2.38), (kx + sx * 0.64, 1.98, kz + 0.06), T["copper"], roll=-sx * math.radians(30))
        for k in range(5):
            rz = kz - 0.88 + k * 0.46
            cp.obox(s, (1.04, 0.05, 0.08), (kx + sx * 0.66, 2.02, rz), T["copper_dk"], roll=-sx * math.radians(30))
    s.box((0.16, 0.16, 2.44), (kx, 2.28, kz + 0.06), T["copper_dk"])

    # Flared double-walled copper bolt-bowl overflowing with hex hardware.
    bx, bz = BOWL
    pk.frustum(s, 0.36, 0.54, 0.0, 0.26, 12, T["copper"], caps=(True, True), at=(bx, bz))
    pk.ring_y(s, 0.44, 0.56, 0.25, 0.33, 12, T["copper_dk"], at=(bx, bz))
    for k, (dx, dz, dy) in enumerate(((0, 0, 0.44), (0.20, 0.10, 0.38), (-0.18, 0.12, 0.37), (0.10, -0.20, 0.37),
                                       (-0.15, -0.14, 0.38), (0.28, -0.10, 0.35), (-0.30, 0.0, 0.35), (0.04, 0.24, 0.36))):
        pk.hexstud(s, (bx + dx, 0.25, bz + dz), (0.3 * (k % 3 - 1), 1, 0.2 * (k % 2 - 0.5)), 0.072, dy - 0.20,
                   T["brass"] if k % 3 == 0 else (T["iron_hi"] if k % 2 else T["concrete_lt"]))

    # Banded wooden open-top toy bin holding a striped toy ball and protruding copper wrench.
    tx, tz = BIN
    s.box((1.32, 0.10, 0.92), (tx, 0.05, tz), T["timber_dk"])
    for sx in (-1, 1):
        s.box((0.10, 0.66, 0.86), (tx + sx * 0.60, 0.42, tz), T["timber"])
        s.box((0.13, 0.06, 0.94), (tx + sx * 0.60, 0.77, tz), T["iron_hi"])
    for sz in (-1, 1):
        s.box((1.12, 0.66, 0.10), (tx, 0.42, tz + sz * 0.40), T["timber_lt"])
        s.box((1.16, 0.06, 0.13), (tx, 0.77, tz + sz * 0.40), T["iron_hi"])
    s.box((0.36, 0.18, 0.04), (tx, 0.44, tz + 0.47), T["brass"])
    ell(s, (tx - 0.24, 0.66, tz - 0.05), (0.26, 0.26, 0.26), "petrol", 10, 6)
    cp.obox(s, (0.72, 0.10, 0.14), (tx + 0.26, 0.80, tz - 0.04), T["copper"], yaw=0.5, roll=0.4)

    # Worn earth patch, scattered cobblestone pavers, and chew bone around pet_home,
    # rising cleanly proud of the 8 cm ring-walk slab so the full circular earth patch reads above the stone walk.
    hx, hz = HOME
    cp.disc_y(s, 0.0, 3.05, 0.0, 0.098, 16, T["plaza_dk"], at=(hx, hz))
    cp.disc_y(s, 0.0, 2.15, 0.094, 0.112, 14, T["varnish"], at=(hx, hz))
    for k, (dx, dz) in enumerate(((-0.8, 0.4), (0.9, -0.5), (0.2, 0.9), (-1.4, -0.3), (1.3, 0.6))):
        cp.chamfer_box(s, (0.42, 0.092, 0.34), (hx + dx, 0.086, hz + dz), cp.jitter_tone("stone_mid", k, 0.12), bevel=0.02, yaw=k * 0.6)
    cp.obox(s, (0.50, 0.10, 0.14), (hx - 1.28, 0.148, hz - 0.60), T["bone"], yaw=0.7)
    for end in (-0.24, 0.24):
        ell(s, (hx - 1.28 + end * math.cos(0.7), 0.156, hz - 0.60 - end * math.sin(0.7)), (0.09, 0.08, 0.11), "bone", 8, 5)


def pen_sockets():
    return {"kennel": (KENNEL[0], 1.0, KENNEL[1] + 1.8), "bowl": (BOWL[0], 0.3, BOWL[1]), "toy_bin": (BIN[0], 0.7, BIN[1]),
            "pet_home": (HOME[0], 0.112, HOME[1])}


def pen_col(s):
    n, lo, hi = 8, 30.0, 330.0
    step = math.radians((hi - lo) / n)
    half = step / 2
    sag = PEN_R * (1 - math.cos(half))
    for i in range(n):
        mid = math.radians(lo) + step * (i + 0.5)
        ln = 2 * PEN_R * math.sin(half) + 0.35
        rc = PEN_R * math.cos(half) + sag / 2
        cp.obox(s, (ln, 1.0, 0.35 + sag), (rc * math.sin(mid), 0.5, rc * math.cos(mid)), T["timber"], yaw=mid)
    kennel_box(s)


def check_pen(s):
    lo, hi = cp.bounds(s)
    assert max(hi[0], -lo[0], hi[2], -lo[2]) < PEN_R + 0.4 and -PEN_R - 0.4 < lo[2], ("pen extent", lo, hi)
    assert all(abs(a) > 20 for a in POST_ANGLES), "the gap faces +Z"
    assert 2 * PEN_R * math.sin(math.radians(15)) > 4.0, "the gap must clear the ball"


BALL_R = 0.3
BALL_COLS = ["petrol", "canvas_lt", "amber", "petrol", "amber", "canvas_lt", "petrol"]


def ball(s):
    # Smooth 16-sided stitched salvage play ball with copper air-valve stud (symmetric about y = 0).
    angles = [math.radians(-78 + 156 * i / 7) for i in range(8)]
    for k in range(len(angles) - 1):
        a0, a1 = angles[k], angles[k + 1]
        # 2 mm separation along Y so stacked frustum bands stay 100% manifold.
        y0 = BALL_R * math.sin(a0) + 0.002
        y1 = BALL_R * math.sin(a1) - 0.002
        pk.frustum(s, BALL_R * math.cos(a0), BALL_R * math.cos(a1), y0, y1, 14, T[BALL_COLS[k]], caps=(True, True))
    pk.frustum(s, BALL_R * 1.02, BALL_R * 1.02, -0.025, 0.025, 14, T["copper_dk"], caps=(True, True))
    pk.hexstud(s, (0.0, BALL_R * 0.94, 0.0), (0, 1, 0), 0.036, 0.042, T["copper"])


def ball_col(s):
    s.box((2 * BALL_R, 2 * BALL_R, 2 * BALL_R), (0.0, 0.0, 0.0), T["iron"])


def wrench(s):
    # Chunky chamfered forged-copper squeaky wrench with recessed web, open jaws, and bone squeaker bulb.
    cp.chamfer_box(s, (0.48, 0.14, 0.16), (-0.04, 0.0, 0.0), T["copper"], bevel=0.02)
    s.box((0.36, 0.16, 0.065), (-0.04, 0.0, 0.0), T["copper_dk"])
    cp.chamfer_box(s, (0.14, 0.15, 0.36), (0.26, 0.0, 0.0), T["copper"], bevel=0.02)
    for sz in (-1, 1):
        cp.chamfer_box(s, (0.20, 0.14, 0.11), (0.39, 0.0, sz * 0.12), T["copper_hi"], bevel=0.018)
    ell(s, (-0.35, 0.0, 0.0), (0.13, 0.105, 0.105), "ledger", 10, 6)
    pk.tube(s, (-0.28, 0.0, 0.0), (-0.22, 0.0, 0.0), 0.09, 0.09, 10, T["brass_dk"], caps=(True, True))
    for x in (-0.12, 0.08):
        pk.hexstud(s, (x, 0.072, 0.0), (0, 1, 0), 0.042, 0.032, T["brass"])


def wrench_col(s):
    s.box((0.92, 0.14, 0.34), (0.0, 0.0, 0.0), T["iron"])


TIRE_R, TIRE_T = 0.36, 0.15


def tire(s):
    # 16-sided deeply sculpted salvage tire with raised chevron tread lugs & brass valve stem.
    prof = [(1.0, 0.0), (0.5, 0.87), (-0.5, 0.87), (-1.0, 0.0), (-0.5, -0.87), (0.5, -0.87)]
    n = 16
    verts = [(math.sin(math.tau * i / n) * (TIRE_R + TIRE_T * pr), TIRE_T * py, math.cos(math.tau * i / n) * (TIRE_R + TIRE_T * pr))
             for i in range(n) for pr, py in prof]
    m = len(prof)
    faces = []
    for i in range(n):
        j = (i + 1) % n
        for q in range(m):
            r = (q + 1) % m
            faces.append((i * m + q, i * m + r, j * m + r, j * m + q))
    s.add(verts, faces, T["charcoal"])
    for i in range(10):
        a = math.tau * (i + 0.5) / 10
        cp.obox(s, (0.08, 0.045, 0.22), (math.sin(a) * TIRE_R, TIRE_T * 0.88, math.cos(a) * TIRE_R), T["iron_hi"], yaw=a)
        cp.obox(s, (0.14, 0.18, 0.055), (math.sin(a) * (TIRE_R + TIRE_T * 0.96), 0.0, math.cos(a) * (TIRE_R + TIRE_T * 0.96)),
                T["iron"], yaw=-a, roll=0.22)
    pk.tube(s, (TIRE_R - TIRE_T * 0.8, 0.0, 0.0), (TIRE_R - TIRE_T * 1.15, 0.04, 0.0), 0.025, 0.025, 6, T["brass"], caps=(True, True))


def tire_col(s):
    s.box((1.0, 2 * TIRE_T, 1.0), (0.0, 0.0, 0.0), T["iron"])


def main():
    args = cp.options()
    cp.export("camp_pet", pet, "enemy", args, sockets=pet_sockets(), check=check_pet)
    cp.export("camp_pet_pen", pen, "detail", args, col=pen_col, sockets=pen_sockets(), check=check_pen)
    cp.export("camp_toy_ball", ball, "prop", args, col=ball_col)
    cp.export("camp_toy_wrench", wrench, "prop", args, col=wrench_col)
    cp.export("camp_toy_tire", tire, "prop", args, col=tire_col)


if __name__ == "__main__":
    main()
