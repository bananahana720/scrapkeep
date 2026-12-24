"""Static Slag Bowl foundry details, Godot metres, no collision or animation.

blender -b --threads 2 --python-exit-code 1 --python sketches/core-loop/tools/blender/bosses/arena_bowl_dress.py
Use -- --out /tmp/arena_bowl_foundry.glb for a byte-identity rebuild.
The bowl's gameplay surfaces remain in src/boss/arena.gd.
"""
import math
from pathlib import Path
import random
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

SKETCH = HERE.parents[2]
MODEL = SKETCH / "assets/models/bosses/arena_bowl_foundry.glb"
METAL, COPPER, SLAG = "foundry_steel", "foundry_copper", "cooled_slag"


def xyz(p):
    return Vector((p[0], -p[2], p[1]))


def polar(angle, radius, y):
    return (math.cos(angle) * radius, y, math.sin(angle) * radius)


def box(part, size, at, colour, slot=METAL, yaw=0):
    part.box(slot, (size[0], size[2], size[1]), loc=xyz(at), rot=(0, 0, yaw), color=colour)


def beam(part, a, b, width, colour, height=None, slot=METAL):
    part.beam(slot, xyz(a), xyz(b), width, height, color=colour)


def ring(part, inner, outer, height, y, colour, slot=METAL, segs=36):
    part.ring(slot, inner, outer, height, segs=segs, loc=(0, 0, y), color=colour)


def pool_outline(rng, sx, sz, seed, points=40):
    """A poured edge: a few long tongues, ragged runs and smooth stretches, as wide and deep as the plate it
    replaces and reaching no farther from the middle."""
    def swell(a):
        return 1.0 + 0.095 * math.sin(a * 3 + seed) + 0.05 * math.cos(a * 5)

    tongues = [(at + rng.uniform(-0.5, 0.5), rng.uniform(0.22, 0.34), rng.uniform(0.32, 0.55))
               for at in (rng.uniform(0, math.tau),) for at in (at, at + 1.9, at + 4.0)]
    rough_at, rough_turn = rng.uniform(0, math.tau), rng.choice([2, 3])
    ragged = []
    for i in range(points):
        a = (i + rng.uniform(-0.3, 0.3)) * math.tau / points
        out = sum(length * math.exp(-((math.remainder(a - at, math.tau) / width) ** 2)) for at, width, length in tongues)
        rough = max(0.0, math.sin((a + rough_at) * rough_turn))
        r = swell(a) + out + rough * rng.uniform(-0.08, 0.05)
        ragged.append((math.cos(a) * sx * r, math.sin(a) * sz * r))
    # The footprint and the reach are those of the fourteen-sided plate.
    plate = [(math.cos(a) * sx * swell(a), math.sin(a) * sz * swell(a)) for a in (i * math.tau / 14 for i in range(14))]
    fit = []
    for axis in (0, 1):
        low, high = min(p[axis] for p in plate), max(p[axis] for p in plate)
        from_low, from_high = min(p[axis] for p in ragged), max(p[axis] for p in ragged)
        fit.append((low, (high - low) / (from_high - from_low), from_low))
    reach = max(math.hypot(*p) for p in plate)
    fitted = (tuple(low + (p[axis] - from_low) * scale for axis, (low, scale, from_low) in enumerate(fit)) for p in ragged)
    return [tuple(v * min(1.0, reach / math.hypot(*p)) for v in p) for p in fitted]


def pool(part, center, sx, sz, seed):
    """Closed 1.0000 watertight cooled-slag pour crust with broken cooling lip and fracture planes."""
    rng = random.Random(seed)
    cx, cy, cz = center
    outline = pool_outline(rng, sx, sz, seed)
    segs = len(outline)
    # The dressing stands off the floor, so the lip reaches down past that gap.
    lip_ring, top_ring = [], []
    for ox, oz in outline:
        lip_ring.append(part.bm.verts.new(xyz((cx + ox, cy - 0.034, cz + oz))))
        top_ring.append(part.bm.verts.new(xyz((cx + ox * 0.84, cy + 0.022, cz + oz * 0.84))))
    bot_hub = part.bm.verts.new(xyz((cx, cy - 0.034, cz)))
    mid_x, mid_z = (sum(p[axis] for p in outline) / segs for axis in (0, 1))
    top_hub = part.bm.verts.new(xyz((cx + mid_x - 0.08 * sx, cy + 0.032, cz + mid_z + 0.04 * sz)))
    faces_created = []
    for i in range(segs):
        j = (i + 1) % segs
        f_bevel = part.bm.faces.new((lip_ring[i], lip_ring[j], top_ring[j], top_ring[i]))
        f_top = part.bm.faces.new((top_hub, top_ring[i], top_ring[j]))
        f_bot = part.bm.faces.new((bot_hub, lip_ring[j], lip_ring[i]))
        part.paint([f_bot], SLAG, "303532")
        part.paint([f_bevel], SLAG, "454b45")
        part.paint([f_top], SLAG, common.mix("2d3431", "57594f", 0.16 + 0.1 * math.sin(i * math.tau / segs * 2 + seed)))
        faces_created.extend([f_bevel, f_top, f_bot])
    bmesh.ops.recalc_face_normals(part.bm, faces=faces_created)


def bank_course_ring(part, radius, segs=36):
    """Closed 1.0000 watertight 3D cast-copper architectural trim course along the bowl sandstone bank."""
    r_in, r_out = radius - 0.095, radius + 0.095
    profile = []
    for r, dy in [(r_in, -0.022), (r_out, -0.022), (r_out, 0.032), (r_in, 0.032)]:
        step = math.floor((r - 44.0) / 1.6)
        r0, r1 = 44.0 + step * 1.6, 44.0 + (step + 1) * 1.6
        h0, h1 = 10.0 * ((r0 - 44.0) / 16.0) ** 2, 10.0 * ((r1 - 44.0) / 16.0) ** 2
        y = h0 + (h1 - h0) * (r - r0) / 1.6 + dy
        profile.append((r, y))
    rings = [
        [part.bm.verts.new(xyz(polar(i * math.tau / segs, r, y))) for i in range(segs)]
        for r, y in profile
    ]
    faces = []
    for i in range(segs):
        j = (i + 1) % segs
        for k in range(4):
            nk = (k + 1) % 4
            f = part.bm.faces.new((rings[k][i], rings[k][j], rings[nk][j], rings[nk][i]))
            part.paint([f], COPPER, "836f53" if k == 2 else ("5e4f3b" if k == 0 else "75634a"))
            faces.append(f)
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)


def build():
    common.reset()
    for slot, roughness, metallic in [(METAL, .87, .18), (COPPER, .76, .28), (SLAG, .97, .04)]:
        common.SLOTS[slot] = {"vc": True, "rough": roughness, "metal": metallic}
    root = common.empty("FoundryKit")

    # --- 1. RimRepairs: bolted vertical boiler splice ribs, flanged top coping clamps & patch plates ---
    repairs = common.Part("RimRepairs")
    for k in range(24):
        a = k * math.tau / 24
        box(repairs, (.12, 5.65, .64), polar(a, 59.97, 13.05), "674f3e", yaw=-a)
        if k % 2 == 0:
            box(repairs, (.18, .28, .92), polar(a, 59.93, 15.86), "7a604b", yaw=-a)
        for y in [10.6, 13.1, 15.5]:
            repairs.rod(METAL, xyz(polar(a, 59.86, y)), xyz(polar(a, 59.71, y)),
                        .13, 5, color="85745e")
        box(repairs, (.09, 1.32, 2.55), polar(a + .045, 59.98, 12.8),
            "755344" if k % 3 else "535951", yaw=-a - .045)
    ring(repairs, 59.86, 62.05, .18, 16.01, "715643", segs=36)
    repairs.to_object(parent=root)

    # --- 2. CraneRails: twin overhead crane I-beam rails, knee-braced gantries & detailed winch trolleys ---
    rails = common.Part("CraneRails")
    for r in [63.0, 65.0]:
        ring(rails, r - .30, r + .30, .20, 19.8, "726758", segs=36)
        ring(rails, r - .09, r + .09, .48, 19.49, "3c4540", segs=36)
    for k in range(12):
        a = k * math.tau / 12
        beam(rails, polar(a, 61.1, 16), polar(a, 64, 19.75), .42, "5d5143", .54)
        beam(rails, polar(a, 62.1, 10), polar(a, 64, 19.75), .34, "484e45")
        beam(rails, polar(a, 62.5, 19.56), polar(a, 65.5, 19.56), .28, "686354", .34)
        box(rails, (1.05, .20, 1.05), polar(a, 61.3, 16.1), "866851", yaw=-a)
        box(rails, (.65, .75, .18), polar(a, 61.6, 16.55), "565249", yaw=-a)
    # 2 Overhead Foundry Winch Trolleys (bogie chassis, hoist winch drum & flanged rail wheels)
    for a in [math.radians(35), math.radians(200)]:
        box(rails, (3.6, .68, 4.0), polar(a, 64.0, 20.42), "405751", yaw=-a)
        box(rails, (2.2, .45, 2.8), polar(a, 64.2, 20.98), "5a6158", yaw=-a)
        rails.rod(METAL, xyz(polar(a - .014, 63.7, 21.15)), xyz(polar(a + .014, 63.7, 21.15)),
                  .44, 8, color="7c654d")
        for da in [-.022, .022]:
            beam(rails, polar(a + da, 62.9, 20.1), polar(a + da, 65.1, 20.1), .26, "494d43")
            for rw in (63.0, 65.0):
                rails.rod(METAL, xyz(polar(a + da, rw - .14, 20.08)), xyz(polar(a + da, rw + .14, 20.08)),
                          .32, 6, color="343935")
    rails.to_object(parent=root)

    # --- 3. PourSpouts: copper-lined molten launders, flanged nozzle collars & under-spout knee braces ---
    spouts = common.Part("PourSpouts")
    for degrees in [15, 165, 255]:
        a = math.radians(degrees)
        # Copper trough floor + raised side launder walls
        beam(spouts, polar(a, 68, 19.1), polar(a, 60.25, 16.8), 2.5, "775c43", .26, COPPER)
        for side in [-1, 1]:
            da = side * .018
            beam(spouts, polar(a + da, 68, 19.55), polar(a + da, 60.25, 17.25), .24, "6b5a45", .92, COPPER)
            # Triangulated structural steel knee brace supporting the cantilevered pour spout
            beam(spouts, polar(a + da * 0.9, 66.8, 15.65), polar(a + da * 0.9, 62.8, 17.45), .24, "484d45", .28, METAL)
        # Heavy forged iron nozzle lip collar at the bowl rim discharge end
        box(spouts, (.42, 1.08, 2.75), polar(a, 60.6, 17.2), "52564e", yaw=-a)
        box(spouts, (2.6, 1.0, 4.0), polar(a, 69, 19.3), "4d5c53", yaw=-a)
        box(spouts, (2.95, .20, 4.35), polar(a, 69, 19.9), "766a56", yaw=-a)
        for da in [-.020, .020]:
            beam(spouts, polar(a + da, 69, 16), polar(a + da, 69, 19.2), .30, "4b5149")
        # Catch pan floor slab + raised lip curb
        box(spouts, (8.0, .25, 8.0), polar(a, 70.5, 15.43), "4c5148", yaw=-a)
        for side in (-1, 1):
            box(spouts, (8.0, .34, .28), polar(a + side * .055, 70.5, 15.62), "5f584c", yaw=-a)
    spouts.to_object(parent=root)

    # --- 4. CooledSlagPools: 100% closed watertight 3D slag pour crusts ---
    slag = common.Part("CooledSlagPools")
    for at, sx, sz, seed in [((-7, .009, -5), 5.2, 3.5, 19), ((9, .009, 7), 3.6, 4.4, 27),
                             ((-24, .009, 5), 2.3, 3.2, 36), ((5, .009, -25), 3.2, 2.1, 41)]:
        pool(slag, at, sx, sz, seed)
    for k, degrees in enumerate([15, 165, 255]):
        pool(slag, polar(math.radians(degrees), 70.5, 15.6), 3.45, 2.95, 100 + k)
    slag.to_object(parent=root)

    # --- 5. CastFloorSeams: radial cast-iron expansion seam rails ---
    seams = common.Part("CastFloorSeams")
    for k in range(12):
        a = k * math.tau / 12
        for lo, hi in [(2, 15.5), (21.5, 29.5), (36.5, 43.8)]:
            beam(seams, polar(a, lo, .012), polar(a, hi, .012), .058, "484c43", .014)
    seams.to_object(parent=root)

    # --- 6. MastCollars: heavy clamped copper crane-mast bands with bolted flange lugs ---
    collars = common.Part("MastCollars")
    for degrees in [45, 135, 225, 315]:
        a = math.radians(degrees)
        at = polar(a, 27, 0)
        for y in [.18, 6, 13, 19.1]:
            r_out = 1.25 if y < 1 else 1.15
            collars.ring(COPPER, 1.015, r_out, .24, 12,
                         loc=xyz((at[0], y, at[2])), color="776448")
            for lug in (0, 2):
                la = a + lug * math.pi * 0.5 + math.pi * 0.25
                lx = at[0] + math.cos(la) * (r_out + 0.04)
                lz = at[2] + math.sin(la) * (r_out + 0.04)
                box(collars, (.16, .28, .22), (lx, y, lz), "8a7254", slot=COPPER, yaw=-la)
    collars.to_object(parent=root)

    # --- 7. BankCopperCourses: closed 1.0000 watertight 3D cast-copper architectural trim bands ---
    courses = common.Part("BankCopperCourses")
    for radius in [54.1, 58.7]:
        bank_course_ring(courses, radius, segs=36)
    courses.to_object(parent=root)
    return root


if __name__ == "__main__":
    options = common.args()
    root = build()
    common.export(root, str(options["out"] or MODEL))
    print("ARB triangles:", common.tri_total(root))
