"""Headless recipe for camp_moss_stall.glb (+ _detail1, _detail2): Moss's station on the hub ring (camp kit, _camp.py header,
PR-10 NB3 overhaul).

Moss is the provisioner who packs what you forgot, so the stall is a handcrafted salvage workshop counter with a spare of
everything: a long timber-topped workbench with pilasters and iron drawer pulls, a handcrafted Moss provisioner figure
behind the counter (sandstone apron, petrol shirt, brass goggles, forged wrench), a corrugated copper canopy on braced
iron posts with rain gutter and caged workshop lanterns, a framed pegboard back wall hung with tools and parts shelves,
riveted spare crates stacked at one end, and a braced jib crane over a companion bench where SPIL-9 is serviced between
runs. The shipped jukebox stands at the `jukebox` socket beside the counter.

Origin on the ground at the counter's front centre line; +Z faces the plaza.
Footprint <= 14.5 x 9.0 m, canopy <= 6.2 m. Class gate (base) / detail (detail1, detail2). 1.0000 watertight manifold.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/camp/moss.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _camp as cp

T = cp.T
pk = cp.pk
W = 12.0
BACK_Z = -5.0
COUNTER_Z = -1.0
CANOPY_Y = 5.4
LAMPS = [(-4.0, 4.7, -1.4), (0.0, 4.7, -1.4), (4.0, 4.7, -1.4)]
BENCH = (5.0, 1.0, -3.2)


def moss_figure(s):
    """Handcrafted Moss provisioner figure standing on a timber duckboard behind the counter at moss (-1.4, 0.0, -2.6)."""
    mx, mz = -1.4, -2.36
    dy = 0.24
    # Grounded wooden workshop duckboard riser behind the counter so Moss stands clearly above the 1.14 m workbench.
    cp.chamfer_box(s, (1.16, dy, 0.84), (mx, dy / 2, mz), T["timber"], bevel=0.025)
    # Grounded heavy salvage work boots & sturdy trousers.
    for sx in (-1, 1):
        cp.chamfer_box(s, (0.28, 0.22, 0.42), (mx + sx * 0.20, dy + 0.11, mz + 0.04), T["iron"], bevel=0.03)
        pk.frustum(s, 0.14, 0.16, dy + 0.20, dy + 0.88, 8, T["timber_dk"], caps=(True, True), at=(mx + sx * 0.20, mz))
    # Stocky petrol-teal mechanic torso & warm sandstone workshop apron with strapped brass pockets.
    cp.chamfer_box(s, (0.80, 0.74, 0.48), (mx, dy + 1.24, mz), T["petrol"], bevel=0.07)
    cp.chamfer_box(s, (0.60, 0.88, 0.09), (mx, dy + 1.08, mz + 0.24), T["sandstone"], bevel=0.025)
    cp.obox(s, (0.64, 0.08, 0.10), (mx, dy + 1.14, mz + 0.27), T["timber_dk"])
    cp.obox(s, (0.16, 0.12, 0.11), (mx, dy + 1.14, mz + 0.29), T["brass"])
    for sx in (-1, 1):
        cp.obox(s, (0.09, 0.34, 0.07), (mx + sx * 0.21, dy + 1.46, mz + 0.23), T["timber"])
        cp.obox(s, (0.20, 0.18, 0.06), (mx + sx * 0.17, dy + 0.96, mz + 0.29), T["canvas_dk"])
    # Sturdy shoulders and bent working arms: left resting toward ledger, right raised with copper wrench.
    pk.tube(s, (mx - 0.44, dy + 1.48, mz), (mx - 0.58, dy + 1.28, mz + 0.28), 0.12, 0.10, 8, T["petrol_lt"], caps=(True, True))
    pk.tube(s, (mx - 0.56, dy + 1.28, mz + 0.26), (mx - 0.48, dy + 1.22, mz + 0.58), 0.10, 0.09, 8, T["timber_hi"], caps=(True, True))
    cp.chamfer_box(s, (0.15, 0.13, 0.15), (mx - 0.46, dy + 1.21, mz + 0.64), T["sandstone"], bevel=0.025)
    pk.tube(s, (mx + 0.44, dy + 1.48, mz), (mx + 0.60, dy + 1.34, mz + 0.26), 0.12, 0.10, 8, T["petrol_lt"], caps=(True, True))
    pk.tube(s, (mx + 0.58, dy + 1.34, mz + 0.24), (mx + 0.52, dy + 1.54, mz + 0.54), 0.10, 0.09, 8, T["timber_hi"], caps=(True, True))
    cp.chamfer_box(s, (0.15, 0.13, 0.15), (mx + 0.51, dy + 1.56, mz + 0.58), T["sandstone"], bevel=0.025)
    # Forged copper wrench gripped in Moss's raised right hand.
    cp.obox(s, (0.075, 0.48, 0.05), (mx + 0.52, dy + 1.70, mz + 0.62), T["copper"], roll=-0.22)
    cp.obox(s, (0.22, 0.13, 0.06), (mx + 0.57, dy + 1.93, mz + 0.62), T["copper_hi"], roll=-0.22)

    # Neck collar, rounded sculpted head with friendly dark eyes, warm beard, billed mechanic cap & brass twin-lens goggles.
    pk.frustum(s, 0.16, 0.15, dy + 1.56, dy + 1.70, 8, T["canvas"], caps=(True, True), at=(mx, mz))
    cp.chamfer_box(s, (0.44, 0.44, 0.42), (mx, dy + 1.90, mz + 0.02), T["sandstone"], bevel=0.095)
    cp.chamfer_box(s, (0.40, 0.22, 0.19), (mx, dy + 1.75, mz + 0.19), T["timber_dk"], bevel=0.055)
    cp.obox(s, (0.26, 0.075, 0.10), (mx, dy + 1.84, mz + 0.25), T["timber"])
    cp.obox(s, (0.09, 0.10, 0.10), (mx, dy + 1.92, mz + 0.25), T["terracotta"])
    for sx in (-1, 1):
        pk.disc_z(s, 0.0, 0.042, mz + 0.22, mz + 0.25, 6, T["charcoal"], at=(mx + sx * 0.11, dy + 1.97))
    cp.chamfer_box(s, (0.48, 0.18, 0.46), (mx, dy + 2.14, mz + 0.01), T["petrol_dk"], bevel=0.065)
    cp.obox(s, (0.44, 0.055, 0.24), (mx, dy + 2.06, mz + 0.27), T["petrol"])
    for sx in (-1, 1):
        pk.disc_z(s, 0.0, 0.11, mz + 0.21, mz + 0.28, 8, T["brass"], at=(mx + sx * 0.125, dy + 2.14))
        pk.disc_z(s, 0.0, 0.075, mz + 0.27, mz + 0.30, 8, T["amber_hi"], at=(mx + sx * 0.125, dy + 2.14))


def counter(s):
    cp.obox(s, (8.4, 1.0, 1.4), (-1.4, 0.5, COUNTER_Z), T["timber"])
    cp.obox(s, (8.8, 0.14, 1.7), (-1.4, 1.07, COUNTER_Z), T["timber_lt"])
    cp.obox(s, (8.86, 0.12, 0.08), (-1.4, 1.07, COUNTER_Z + 0.86), T["copper"])
    for k in range(6):
        cp.obox(s, (1.34, 0.86, 0.06), (-5.0 + k * 1.44, 0.5, COUNTER_Z + 0.73), cp.jitter_tone("timber", k, 0.12))
        # Vertical counter pilasters and iron/copper drawer pull bars (preserved from f459845fd).
        cp.obox(s, (0.10, 0.96, 0.10), (-5.68 + k * 1.44, 0.5, COUNTER_Z + 0.75), T["iron"])
        cp.obox(s, (0.42, 0.05, 0.07), (-5.0 + k * 1.44, 0.74, COUNTER_Z + 0.79), T["copper"])
    cp.obox(s, (0.10, 0.96, 0.10), (2.96, 0.5, COUNTER_Z + 0.75), T["iron"])
    # Countertop workshop clutter: riveted toolbox, open ledger, copper oil can, camp mug, and corner bench vise!
    cp.chamfer_box(s, (0.94, 0.52, 0.62), (-4.6, 1.40, COUNTER_Z - 0.2), T["iron"], bevel=0.03)
    cp.obox(s, (0.96, 0.07, 0.64), (-4.6, 1.54, COUNTER_Z - 0.2), T["oxide"])
    pk.tube(s, (-4.12, 1.45, COUNTER_Z - 0.2), (-3.85, 1.45, COUNTER_Z - 0.2), 0.05, 0.05, 6, T["copper"], caps=(True, True))
    cp.obox(s, (1.02, 0.06, 0.72), (-2.6, 1.17, COUNTER_Z - 0.1), T["ledger"], yaw=0.12)
    cp.obox(s, (0.04, 0.07, 0.66), (-2.6, 1.18, COUNTER_Z - 0.1), T["charcoal"], yaw=0.12)
    pk.frustum(s, 0.32, 0.22, 1.14, 1.60, 10, T["copper"], caps=(True, True), at=(1.6, COUNTER_Z - 0.2))
    pk.frustum(s, 0.08, 0.05, 1.58, 1.72, 8, T["iron"], caps=(True, True), at=(1.6, COUNTER_Z - 0.2))
    pk.tube(s, (1.88, 1.35, COUNTER_Z - 0.2), (2.22, 1.62, COUNTER_Z - 0.2), 0.07, 0.04, 6, T["copper"], caps=(True, True))
    pk.frustum(s, 0.12, 0.12, 1.14, 1.36, 8, T["terracotta"], caps=(True, True), at=(2.4, COUNTER_Z + 0.25))
    # Bolted iron bench vise clamped onto the counter's right front corner.
    cp.chamfer_box(s, (0.44, 0.26, 0.34), (2.62, 1.27, COUNTER_Z + 0.56), T["iron_hi"], bevel=0.025)
    cp.obox(s, (0.46, 0.22, 0.11), (2.62, 1.34, COUNTER_Z + 0.76), T["copper_dk"])
    pk.tube(s, (2.36, 1.24, COUNTER_Z + 0.88), (2.88, 1.24, COUNTER_Z + 0.88), 0.032, 0.032, 6, T["brass"], caps=(True, True))


def back_wall(s):
    cp.obox(s, (W, 3.6, 0.3), (0, 1.8, BACK_Z), T["petrol"])
    cp.obox(s, (W - 0.6, 2.4, 0.06), (0.0, 2.3, BACK_Z + 0.18), T["canvas_dk"])
    for k, x in enumerate((-4.8, -3.6, -2.4)):
        cp.obox(s, (0.18, 1.1 - 0.15 * k, 0.05), (x, 2.4, BACK_Z + 0.24), T["iron_hi"])
        pk.disc_z(s, 0.12, 0.26, BACK_Z + 0.22, BACK_Z + 0.27, 8, T["iron_hi"], at=(x, 2.95 - 0.07 * k))
    cp.obox(s, (1.6, 0.5, 0.05), (-0.6, 3.0, BACK_Z + 0.24), T["iron_hi"], roll=0.08)
    pk.disc_z(s, 0.35, 0.55, BACK_Z + 0.22, BACK_Z + 0.32, 12, T["copper"], at=(1.6, 2.6))
    for cx, r in ((3.5, -0.43), (4.1, 0.43)):
        cp.obox(s, (0.3, 1.43, 0.05), (cx, 2.65, BACK_Z + 0.24), T["copper"], roll=r)
    for k in range(5):
        x = -5.0 + k * 1.5
        cp.obox(s, (1.3, 0.8, 1.0), (x, 0.4, BACK_Z + 0.75), T["iron"])
        cp.obox(s, (1.1, 0.12, 0.8), (x, 0.82, BACK_Z + 0.75), cp.jitter_tone("oxide", k, 0.18))
        cp.obox(s, (0.38, 0.14, 0.04), (x, 0.54, BACK_Z + 1.26), T["brass"])


def crates(s):
    stack = [((-6.4, 0.0, -2.4), 1.6, 0.1), ((-6.4, 1.6, -2.5), 1.5, -0.12), ((-6.3, 3.1, -2.4), 1.3, 0.2),
             ((-6.5, 0.0, -0.4), 1.4, -0.06), ((-6.4, 1.4, -0.5), 1.2, 0.15)]
    for k, ((x, y, z), size, yaw) in enumerate(stack):
        cp.obox(s, (size, size, size), (x, y + size / 2, z), cp.jitter_tone("timber_lt", k, 0.14), yaw=yaw)
        cp.obox(s, (size + 0.05, 0.14, size + 0.05), (x, y + size * 0.82, z), T["iron"], yaw=yaw)
        cp.obox(s, (size + 0.05, 0.12, size + 0.05), (x, y + size * 0.18, z), T["iron"], yaw=yaw)
        cp.obox(s, (size * 0.92, 0.10, 0.05), (x + math.sin(yaw) * (size / 2 + 0.01), y + size / 2,
                                               z + math.cos(yaw) * (size / 2 + 0.01)), T["timber_dk"], yaw=yaw, roll=0.68)
    cp.obox(s, (0.42, 0.28, 0.045), (-6.4, 0.9, -1.58), T["brass"], yaw=0.1)


def canopy(s):
    for x in (-W / 2, W / 2):
        for z in (0.6, BACK_Z + 0.1):
            pk.frustum(s, 0.16, 0.16, 0.36, CANOPY_Y, 8, T["iron"], caps=(True, True), at=(x, z))
            cp.chamfer_box(s, (0.56, 0.42, 0.56), (x, 0.21, z), T["stone_mid"], bevel=0.05)
    n = 9
    for k in range(n):
        x0 = -W / 2 - 0.4 + k * (W + 0.8) / n
        x1 = x0 + (W + 0.8) / n + 0.02
        col = cp.jitter_tone("copper" if k % 3 else "oxide", k, 0.1)
        up = 0.018 * (k % 2)
        top = [(x0, CANOPY_Y + 0.6 + up, BACK_Z - 0.4), (x1, CANOPY_Y + 0.6 + up, BACK_Z - 0.4),
               (x1, CANOPY_Y - 0.2 + up, 1.4), (x0, CANOPY_Y - 0.2 + up, 1.4)]
        s.add(top + [(x, y - 0.06, z) for x, y, z in top],
              [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], col)
    slope = math.atan2(0.8, 1.4 - (BACK_Z - 0.4))
    run = math.hypot(0.8, 1.4 - (BACK_Z - 0.4))
    for k in range(18):
        x = -W / 2 + 0.1 + k * (W - 0.2) / 17
        cp.obox(s, (0.12, 0.08, run), (x, CANOPY_Y + 0.24, (1.4 + BACK_Z - 0.4) / 2), T["copper_dk"], pitch=slope)
    sy = CANOPY_Y - 1.15
    for x in (-0.5, 0.5):
        pk.tube(s, (x, CANOPY_Y - 0.3, 1.4), (x, sy + 0.5, 1.4), 0.03, 0.03, 6, T["iron_hi"], caps=(True, True))
    pk.disc_z(s, 0.0, 0.62, 1.34, 1.46, 12, T["petrol"], at=(0.0, sy))
    for k in range(10):
        a = math.tau * k / 10
        cp.obox(s, (0.24, 0.20, 0.12), (0.7 * math.sin(a), sy + 0.7 * math.cos(a), 1.4), T["petrol"], roll=-a)
    cp.obox(s, (0.18, 0.95, 0.06), (0.0, sy, 1.49), T["bone"], roll=0.75)
    pk.disc_z(s, 0.10, 0.24, 1.46, 1.52, 8, T["bone"], at=(0.33, sy + 0.33))
    cp.obox(s, (W + 1.0, 0.25, 0.25), (0, CANOPY_Y - 0.2, 1.4), T["iron"])
    cp.obox(s, (W + 1.0, 0.25, 0.25), (0, CANOPY_Y + 0.55, BACK_Z - 0.4), T["iron"])
    # Structural iron knee-braces on canopy posts plus front copper rain gutter and downspout (preserved from f459845fd).
    for sx in (-1, 1):
        px = sx * (W / 2)
        pk.strut(s, (px, CANOPY_Y - 1.35, 0.6), (px - sx * 1.15, CANOPY_Y - 0.22, 0.6), 0.12, 0.12, T["iron"])
        pk.strut(s, (px, CANOPY_Y - 1.25, 0.6), (px, CANOPY_Y - 0.22, 1.38), 0.11, 0.11, T["iron"])
    cp.obox(s, (W + 1.1, 0.14, 0.18), (0.0, CANOPY_Y - 0.34, 1.50), T["copper_dk"])
    # Run the copper downspout cleanly vertically behind the right canopy post so it never cuts across the jukebox.
    pk.tube(s, (W / 2 + 0.18, CANOPY_Y - 0.36, 1.42), (W / 2 + 0.18, CANOPY_Y - 0.56, 0.62), 0.072, 0.072, 6, T["copper"], caps=(True, True))
    pk.tube(s, (W / 2 + 0.18, CANOPY_Y - 0.52, 0.62), (W / 2 + 0.18, 0.28, 0.62), 0.072, 0.072, 6, T["copper"], caps=(True, True))
    # Hanging caged hammered-copper workshop lanterns right at LAMPS.
    for x, y, z in LAMPS:
        pk.tube(s, (x, CANOPY_Y - 0.05, z), (x, y + 0.34, z), 0.032, 0.032, 6, T["iron"], caps=(True, True))
        cp.lantern_cage(s, x, y, z, r=0.22, h=0.46, hood_col="copper", bar_col="iron_hi", bulb_col="glass_warm")


def companion_bench(s):
    x, y, z = BENCH
    cp.obox(s, (2.6, 0.12, 1.6), (x, y - 0.06, z), T["iron_hi"])
    cp.obox(s, (2.36, 0.08, 1.36), (x, 0.32, z), T["timber"])
    for dx in (-1.1, 1.1):
        for dz in (-0.65, 0.65):
            cp.obox(s, (0.12, y - 0.12, 0.12), (x + dx, (y - 0.12) / 2, z + dz), T["iron"])
    cp.chamfer_box(s, (0.56, 0.32, 0.56), (x + 1.3, 0.16, z - 1.0), T["stone_dk"], bevel=0.05)
    pk.frustum(s, 0.15, 0.14, 0.30, 4.22, 8, T["petrol"], caps=(True, True), at=(x + 1.3, z - 1.0))
    pk.strut(s, (x + 1.3, 4.10, z - 1.0), (x - 0.62, 4.10, z + 0.20), 0.22, 0.28, T["petrol"])
    pk.strut(s, (x + 1.3, 3.20, z - 1.0), (x + 0.20, 4.02, z - 0.30), 0.12, 0.12, T["copper_dk"])
    cp.obox(s, (0.34, 0.24, 0.34), (x - 0.48, 4.06, z + 0.14), T["iron_hi"])
    pk.tube(s, (x - 0.5, 4.0, z + 0.15), (x - 0.5, 2.2, z + 0.15), 0.028, 0.028, 6, T["iron_hi"], caps=(True, True))
    pk.tube(s, (x - 0.5, 2.2, z + 0.15), (x - 0.35, 1.95, z + 0.15), 0.075, 0.042, 6, T["copper"], caps=(True, True))
    pk.ring_y(s, 0.45, 0.64, y + 0.35, y + 0.50, 14, T["copper"], at=(x, z))
    pk.frustum(s, 0.14, 0.12, y, y + 0.36, 8, T["iron"], caps=(True, True), at=(x, z))


def base(s):
    counter(s)
    moss_figure(s)
    back_wall(s)
    crates(s)
    canopy(s)
    companion_bench(s)
    # Grounded terracotta work mat proud of the 8 cm ring-walk slab (0.098 m top) yet cleanly below the 0.112 m mint
    # station threshold bar so both the mat and threshold bar read cleanly with zero z-fighting.
    cp.obox(s, (7.0, 0.098, 2.8), (-1.4, 0.049, 1.6), T["oxide"])
    cp.obox(s, (7.1, 0.100, 0.2), (-1.4, 0.050, 3.0), T["mint"])
    # Grounded beveled iron border framing the front work mat (preserved from f459845fd).
    cp.obox(s, (7.28, 0.102, 0.14), (-1.4, 0.051, 0.18), T["iron"])
    for sx in (-1, 1):
        cp.obox(s, (0.14, 0.102, 2.94), (-1.4 + sx * 3.57, 0.051, 1.62), T["iron"])


def col(s):
    cp.obox(s, (8.8, 1.13, 1.7), (-1.4, 0.565, COUNTER_Z), T["iron"])
    cp.obox(s, (W, 3.6, 0.6), (0, 1.8, BACK_Z), T["iron"])
    cp.obox(s, (1.8, 4.5, 3.6), (-6.4, 2.25, -1.5), T["iron"])
    cp.obox(s, (2.6, 1.0, 1.6), (BENCH[0], 0.5, BENCH[2]), T["iron"])
    for x in (-W / 2, W / 2):
        for z in (0.6, BACK_Z + 0.1):
            cp.obox(s, (0.4, CANOPY_Y, 0.4), (x, CANOPY_Y / 2, z), T["iron"])


def detail1(s):
    for x in (-W / 2, W / 2):
        for z in (0.6, BACK_Z + 0.1):
            for y in (0.9, 2.2, 3.5, 4.8):
                pk.frustum(s, 0.21, 0.21, y, y + 0.085, 8, T["copper_dk"], caps=(True, True), at=(x, z))
    for k in range(9):
        x = -5.6 + k * 1.4
        pk.hexstud(s, (x, 3.45, BACK_Z + 0.16), (0, 0, 1), 0.065, 0.05, T["copper_dk"])
        pk.hexstud(s, (x, 0.15, BACK_Z + 0.16), (0, 0, 1), 0.065, 0.05, T["copper_dk"])
    cp.pipe_run(s, [(-5.8, 3.75, BACK_Z + 0.25), (5.8, 3.75, BACK_Z + 0.25), (5.8, 0.30, BACK_Z + 0.25)],
                r=0.09, segs=6, color="copper", flange_color="copper_dk")
    # Shutoff handwheel valve on the right vertical copper riser.
    pk.disc_z(s, 0.12, 0.22, BACK_Z + 0.36, BACK_Z + 0.44, 10, T["oxide"], at=(5.8, 2.1))
    pk.tube(s, (5.8, 2.1, BACK_Z + 0.25), (5.8, 2.1, BACK_Z + 0.44), 0.04, 0.04, 6, T["brass"], caps=(True, True))
    for x in (-5.2, -1.4, 2.4):
        cp.obox(s, (0.10, 0.50, 0.50), (x, 0.82, COUNTER_Z + 0.55), T["iron_hi"])
    # Framed pegboard trim + shallow parts shelves stocked with coils and canisters on the back wall.
    cp.obox(s, (W - 0.5, 0.10, 0.14), (0.0, 3.52, BACK_Z + 0.22), T["iron"])
    cp.obox(s, (W - 0.5, 0.10, 0.14), (0.0, 1.12, BACK_Z + 0.22), T["iron"])
    cp.obox(s, (4.8, 0.08, 0.42), (-2.4, 1.56, BACK_Z + 0.36), T["timber_lt"])
    for k, sx in enumerate((-4.2, -3.3, -2.5, -1.6, -0.7)):
        pk.frustum(s, 0.14, 0.13, 1.60, 1.98 + (k % 2) * 0.12, 8, cp.jitter_tone("copper" if k % 2 else "bone", k),
                   caps=(True, True), at=(sx, BACK_Z + 0.38))
    # Secondary right-side pegboard shelf with brass coils & spare gauges.
    cp.obox(s, (3.2, 0.08, 0.40), (2.4, 1.56, BACK_Z + 0.36), T["timber_lt"])
    for k, sx in enumerate((1.3, 2.2, 3.1)):
        pk.ring_y(s, 0.08, 0.18, 1.60, 1.80, 8, T["copper_hi"] if k % 2 == 0 else T["brass"], at=(sx, BACK_Z + 0.38))


def detail2(s):
    # Countertop spare bolts, calipers, brass gear stack, and oil tin.
    for k in range(7):
        a = k * 0.9
        pk.hexstud(s, (-0.6 + 0.25 * math.cos(a), 1.14, COUNTER_Z - 0.3 + 0.22 * math.sin(a)), (0, 1, 0), 0.05, 0.05,
                   T["iron_hi"])
    pk.disc_z(s, 0.0, 0.24, COUNTER_Z + 0.20, COUNTER_Z + 0.32, 10, T["bone"], at=(0.4, 1.38))
    pk.disc_z(s, 0.24, 0.30, COUNTER_Z + 0.18, COUNTER_Z + 0.34, 10, T["copper"], at=(0.4, 1.38))
    # Stacked spare copper gears on counter front-left & brass wrench caliper near ledger.
    pk.ring_y(s, 0.09, 0.21, 1.14, 1.22, 10, T["copper"], at=(-3.45, COUNTER_Z + 0.28))
    pk.ring_y(s, 0.07, 0.16, 1.22, 1.28, 10, T["brass"], at=(-3.45, COUNTER_Z + 0.28))
    cp.obox(s, (0.52, 0.04, 0.07), (-1.55, 1.16, COUNTER_Z + 0.38), T["brass"], yaw=-0.35)
    # Parts-bin hardware scatter & pinned blueprint schematic notes on back pegboard.
    for k in range(5):
        x = -5.0 + k * 1.5
        pk.hexstud(s, (x - 0.3, 0.9, BACK_Z + 0.7), (0, 1, 0), 0.08, 0.06, cp.jitter_tone("copper", k, 0.2))
        pk.hexstud(s, (x + 0.25, 0.9, BACK_Z + 0.9), (0, 1, 0), 0.07, 0.06, T["iron_hi"])
    for nx, ny, roll_n in ((-1.8, 3.2, -0.1), (0.6, 2.5, 0.08), (2.8, 3.1, -0.05)):
        cp.obox(s, (0.54, 0.38, 0.03), (nx, ny, BACK_Z + 0.25), T["parchment"], roll=roll_n)
        cp.obox(s, (0.42, 0.26, 0.035), (nx, ny, BACK_Z + 0.26), T["petrol_dk"], roll=roll_n)
        pk.hexstud(s, (nx, ny + 0.15, BACK_Z + 0.27), (0, 0, 1), 0.03, 0.02, T["brass"])
    # Companion bench underside spare crate & coiled copper cable.
    cp.obox(s, (0.68, 0.42, 0.56), (BENCH[0] - 0.55, 0.58, BENCH[2]), T["timber_lt"], yaw=0.14)
    pk.ring_y(s, 0.16, 0.28, 0.36, 0.52, 10, T["copper_dk"], at=(BENCH[0] + 0.48, BENCH[2] + 0.12))


def sockets():
    out = {"interact": (-1.4, 1.0, 1.8), "moss": (-1.4, 0.0, -2.6), "companion_bench": BENCH, "jukebox": (7.6, 0.0, -1.2)}
    for k, p in enumerate(LAMPS):
        out["light_%d" % k] = p
    return out


def check(s):
    lo, hi = cp.bounds(s)
    assert hi[0] - lo[0] <= 14.5 and hi[2] - lo[2] <= 9.0 and hi[1] <= 6.2, ("moss stall footprint", lo, hi)


def main():
    args = cp.options()
    b = cp.surface("camp_moss_stall", base)
    for name, fn in (("camp_moss_stall_detail1", detail1), ("camp_moss_stall_detail2", detail2)):
        cp.inside(cp.surface(name, fn), b)
    cp.export("camp_moss_stall", base, "gate", args, col=col, sockets=sockets(), check=check)
    cp.export("camp_moss_stall_detail1", detail1, "detail", args)
    cp.export("camp_moss_stall_detail2", detail2, "detail", args)


if __name__ == "__main__":
    main()
