import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/iron contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Netcaster")

GROUND = -1.1
MAST_X = 1.2
MAST_Y = 0.3
MAST_H = 3.6
TOP = GROUND + MAST_H  # 2.50 (strictly above net window top z = 2.40!)
CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.16)
IRON = common.mix("charcoal", "oxide", 0.24)
WORN = common.mix("charcoal", "bone", 0.15)
HAZ = "hazard"
BRASS = "brass"
HALF_PI = math.pi / 2
CREW_Y = -0.35


def lathe_z(part, slot, profile, centre_xy=(0.0, 0.0), segs=18, color=None):
    """Watertight solid of revolution around Z: profile is [(z, r)] with r=0 at closed ends."""
    cx, cy = centre_xy
    rows = []
    for z, r in profile:
        if r <= 1e-6:
            rows.append([part.bm.verts.new(Vector((cx, cy, z)))])
        else:
            rows.append([
                part.bm.verts.new(Vector((cx + r * math.cos(math.tau * k / segs),
                                          cy + r * math.sin(math.tau * k / segs), z)))
                for k in range(segs)
            ])
    faces = []
    for r0, r1 in zip(rows, rows[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            if len(r0) == 1:
                faces.append(part.bm.faces.new((r0[0], r1[j], r1[k])))
            elif len(r1) == 1:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[0])))
            else:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[j], r1[k])))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return part.paint(faces, slot, color)


def profile_r(profile, z):
    pts = [(pz, pr) for pz, pr in profile if pr > 0.0]
    if z <= pts[0][0]:
        return pts[0][1]
    if z >= pts[-1][0]:
        return pts[-1][1]
    for (z0, r0), (z1, r1) in zip(pts, pts[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / max(z1 - z0, 1e-6)
            return r0 + (r1 - r0) * t
    return pts[-1][1]


def add_contoured_stave(part, profile, ang, half_w, embed, proud, z_lo, z_hi, color, centre_xy=(0.0, 0.0)):
    """Watertight 4-sided iron stave rib contoured tightly along profile r(z) with zero overhang."""
    cx, cy = centre_xy
    nx, ny = math.cos(ang), math.sin(ang)
    tx, ty = -ny, nx
    zs = [z_lo] + [pz for pz, pr in profile if pr > 0.0 and z_lo < pz < z_hi] + [z_hi]
    rings = []
    for z in zs:
        r = profile_r(profile, z)
        ri, ro = r - embed, r + proud
        rings.append([
            part.bm.verts.new(Vector((cx + nx * ri - tx * half_w, cy + ny * ri - ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ro - tx * half_w, cy + ny * ro - ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ro + tx * half_w, cy + ny * ro + ty * half_w, z))),
            part.bm.verts.new(Vector((cx + nx * ri + tx * half_w, cy + ny * ri + ty * half_w, z))),
        ])
    faces = [
        part.bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0])),
        part.bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3])),
    ]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(4):
            kn = (k + 1) % 4
            faces.append(part.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return part.paint(faces, "paint", color)


b = Part("NetcasterBody")

# ---------------------------------------------------------------------------
# 1. SLENDER RIVETED OXIDE BOILER CREW (x=0, y=-0.35, strictly clear of net window y in [0.2, 0.4] & z in [0.8, 2.4]!)
# ---------------------------------------------------------------------------
CREW_PROFILE = [
    (-1.06, 0.0),
    (-1.06, 0.37),
    (-0.96, 0.41),
    (-0.52, 0.45),
    (-0.08, 0.465),
    (0.14, 0.465),
    (0.56, 0.43),
    (0.76, 0.38),
    (0.80, 0.28),
    (0.80, 0.0),
]
with b.region(bevel=0.0, subsurf=0):
    lathe_z(b, "fleet_paint", CREW_PROFILE, centre_xy=(0.0, CREW_Y), segs=18)
    # Cast-iron foot skirt & three riveted boiler hoops
    b.ring("paint", 0.36, 0.43, 0.08, segs=18, loc=(0, CREW_Y, GROUND + 0.04), color=CHAR)
    b.ring("paint", 0.43, 0.47, 0.065, segs=18, loc=(0, CREW_Y, -0.62), color=DARK_IRON)
    b.ring("paint", 0.45, 0.495, 0.09, segs=18, loc=(0, CREW_Y, -0.05), color=CHAR)
    b.ring("paint", 0.38, 0.42, 0.065, segs=18, loc=(0, CREW_Y, 0.68), color=DARK_IRON)
    # Profile-contoured vertical boiler stave ribs hugging CREW_PROFILE between lower & upper hoops (zero shoulder spikes!)
    for k in range(6):
        add_contoured_stave(b, CREW_PROFILE, k * math.tau / 6.0, 0.019, 0.022, 0.016, -0.62, 0.68, DARK_IRON, centre_xy=(0.0, CREW_Y))

# Upgraded Intake-Screen Grille Head (at y = -0.35, well clear of net window y in [0.2, 0.4]!)
crew.screen_head(b, (0, CREW_Y, 1.00), 0.32)

with b.region(bevel=0.010, subsurf=0):
    # Brass chest nameplate and compact rear power-drum pack (z <= 0.36)
    b.box("paint", (0.32, 0.048, 0.21), loc=(0, CREW_Y - 0.46, 0.06), color=CHAR)
    b.box("paint", (0.26, 0.045, 0.15), loc=(0, CREW_Y - 0.48, 0.06), color=BRASS)
    b.cyl("paint", 0.20, 0.20, 0.28, segs=12, loc=(0, CREW_Y + 0.48, 0.08), rot=(0, HALF_PI, 0), color=DARK_IRON)
    b.cyl("paint", 0.23, 0.23, 0.04, segs=12, loc=(-0.15, CREW_Y + 0.48, 0.08), rot=(0, HALF_PI, 0), color=CHAR)
    b.cyl("paint", 0.23, 0.23, 0.04, segs=12, loc=(0.15, CREW_Y + 0.48, 0.08), rot=(0, HALF_PI, 0), color=CHAR)

    # ---------------------------------------------------------------------------
    # 2. TOWERING RIVETED DUAL-GANTRY HIGH-VOLTAGE NET LAUNCHER (x = +-1.2, y = 0.30)
    # Window clear span: ZERO geometry in x in (-1.09, 1.09), y in (0.2, 0.4), z in (0.8, 2.4)!
    # ---------------------------------------------------------------------------
    for sx in (-1, 1):
        x = sx * MAST_X
        # Heavy bolted steel baseplate & anchor shoe (grounded at GROUND = -1.1)
        b.box("paint", (0.62, 0.62, 0.09), loc=(x, MAST_Y, GROUND + 0.045), color=CHAR)
        b.box("paint", (0.36, 0.36, 0.09), loc=(x, MAST_Y, GROUND + 0.13), color=DARK_IRON)
        # Main vertical steel lattice mast post (x = +-1.2, r <= 0.095 -> |x| >= 1.105, outside 1.09 window!)
        b.cyl("paint", 0.095, 0.072, MAST_H, segs=12, loc=(x, MAST_Y, GROUND + MAST_H / 2), color=CHAR)
        # Bolted horizontal mast splice collars along height (r = 0.096 -> |x| >= 1.104 > 1.09!)
        for cz in (-0.35, 0.55, 1.45, 2.25):
            b.cyl("paint", 0.096, 0.096, 0.10, segs=10, loc=(x, MAST_Y, cz), color=DARK_IRON)
        # Outward diagonal steel A-frame stay + bolted gusset rungs + ground pad (strictly |x| >= 1.15!)
        b.rod("paint", (x + sx * 0.04, MAST_Y, GROUND + 1.95), (sx * 1.60, MAST_Y, GROUND + 0.09),
              0.046, segs=8, color=CHAR)
        b.rod("paint", (x + sx * 0.04, MAST_Y, GROUND + 1.15), (sx * 1.38, MAST_Y, GROUND + 1.15),
              0.034, segs=6, color=CHAR)
        b.rod("paint", (x + sx * 0.04, MAST_Y, GROUND + 0.55), (sx * 1.50, MAST_Y, GROUND + 0.55),
              0.034, segs=6, color=CHAR)
        b.box("paint", (0.20, 0.24, 0.075), loc=(sx * 1.56, MAST_Y, GROUND + 0.04), color=CHAR)
        # Compact junction capacitor box & conduit collar on outer mast base (|x| >= 1.24)
        b.box("paint", (0.12, 0.20, 0.28), loc=(x + sx * 0.14, MAST_Y, GROUND + 0.34), color=CHAR)
        b.cyl("paint", 0.038, 0.038, 0.20, segs=8, loc=(x + sx * 0.14, MAST_Y, GROUND + 0.58), color=CHAR)
        # Fore & aft diagonal stabilizer guy struts + ground anchor pads (keep max y <= 0.87 <= 0.90!)
        for sy in (-1, 1):
            b.rod("paint", (x, MAST_Y + sy * 0.04, GROUND + 1.60), (x, MAST_Y + sy * 0.46, GROUND + 0.09),
                  0.040, segs=6, color=CHAR)
            b.box("paint", (0.18, 0.16, 0.065), loc=(x, MAST_Y + sy * 0.46, GROUND + 0.035), color=CHAR)
        # Top corner mast-to-girder gusset brackets & corner pulley sheaves (z_min >= 2.43 > 2.40 -> strictly clear of net window!)
        b.box("paint", (0.16, 0.18, 0.18), loc=(x, MAST_Y, TOP + 0.08), color=CHAR)
        b.cyl("paint", 0.085, 0.085, 0.075, segs=12, loc=(sx * 1.13, MAST_Y, TOP + 0.07),
              rot=(HALF_PI, 0, 0), color=BRASS)
        b.cyl("paint", 0.042, 0.042, 0.11, segs=8, loc=(sx * 1.13, MAST_Y, TOP + 0.07),
              rot=(HALF_PI, 0, 0), color=CHAR)

    # Overhead riveted steel truss crossbeam girder (z in [2.43, 2.66] -> bottom strictly > 2.40!)
    b.box("paint", (2.64, 0.13, 0.055), loc=(0, MAST_Y, TOP + 0.01), color=CHAR)
    b.box("paint", (2.64, 0.13, 0.055), loc=(0, MAST_Y, TOP + 0.16), color=CHAR)
    b.box("paint", (2.44, 0.07, 0.11), loc=(0, MAST_Y, TOP + 0.085), color=CHAR)
    # Ground-level bolted sill rail linking both mast bases (z = GROUND + 0.05, well below 0.8!)
    b.box("paint", (2.40, 0.14, 0.09), loc=(0, MAST_Y, GROUND + 0.045), color=CHAR)

# High-voltage 4-tier ribbed ceramic/iron insulator stacks, corona emitter orbs, truss web struts, & rivets
with b.region(bevel=0.0, subsurf=0):
    # Diagonal truss web struts inside the overhead girder (z in [2.46, 2.62] -> strictly above 2.40!)
    for k in range(8):
        x0 = -1.12 + k * 0.28
        x1 = x0 + 0.28
        z0 = TOP + (0.02 if k % 2 == 0 else 0.16)
        z1 = TOP + (0.16 if k % 2 == 0 else 0.02)
        b.beam("paint", (x0, MAST_Y, z0), (x1, MAST_Y, z1), 0.045, 0.10, color=CHAR)

    for sx in (-1, 1):
        x = sx * MAST_X
        # Stepped 4-tier ribbed insulator stack atop each mast (z = 2.60..3.04)
        b.cyl("paint", 0.065, 0.05, 0.50, segs=12, loc=(x, MAST_Y, TOP + 0.34), color=CHAR)
        for i, r in enumerate((0.22, 0.195, 0.17, 0.14)):
            cz = TOP + 0.22 + i * 0.095
            b.cyl("paint", r, r * 0.82, 0.048, segs=14, loc=(x, MAST_Y, cz), color=DARK_IRON if i % 2 == 0 else CHAR)
            b.ring("paint", r * 0.70, r * 0.92, 0.022, segs=14, loc=(x, MAST_Y, cz + 0.03), color=IRON)
        # Crown terminal spire & hazard-orange spherical corona emitter (z_max <= 3.19 <= 3.20!)
        b.rod("paint", (x, MAST_Y, TOP + 0.54), (x, MAST_Y, TOP + 0.62), 0.036, segs=10, color=CHAR, r2=0.018)
        b.uv("paint", 0.072, u=12, v=8, loc=(x, MAST_Y, TOP + 0.62), color=HAZ)
        # Side mast splice bolts ONLY on outer/fore/aft faces (never facing inward into net window |x| < 1.09!)
        for cz in (-0.35, 0.55, 1.45, 2.25):
            for nx, ny in ((sx, 0.0), (0.0, 1.0), (0.0, -1.0)):
                b.paint(b.bolt((x + 0.095 * nx, MAST_Y + 0.095 * ny, cz),
                               (nx, ny, 0), r=0.016, h=0.015, segs=5, slot="paint"), "paint", CHAR)

        # Baseplate anchor bolts & overhead girder corner rivets
        for dx in (-0.23, 0.23):
            for dy in (-0.23, 0.23):
                b.paint(b.bolt((x + dx, MAST_Y + dy, GROUND + 0.09), (0, 0, 1),
                               r=0.028, h=0.025, segs=6, slot="paint"), "paint", CHAR)
        for rz in (TOP + 0.02, TOP + 0.16):
            b.paint(b.bolt((x, MAST_Y - 0.11, rz), (0, -1, 0), r=0.022, h=0.02, segs=5, slot="paint"), "paint", CHAR)
            b.paint(b.bolt((x, MAST_Y + 0.11, rz), (0, 1, 0), r=0.022, h=0.02, segs=5, slot="paint"), "paint", CHAR)

    # Rivets along crew boiler waist hoop & bottom sill rail
    for k in range(10):
        a = k * math.tau / 10.0
        nx, ny = math.cos(a), math.sin(a)
        b.paint(b.bolt((nx * 0.49, CREW_Y + ny * 0.49, -0.05), (nx, ny, 0),
                       r=0.016, h=0.015, segs=5, slot="paint"), "paint", CHAR)
    for rx in (-0.90, -0.45, 0.0, 0.45, 0.90):
        b.paint(b.bolt((rx, MAST_Y - 0.09, GROUND + 0.05), (0, -1, 0),
                       r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)
        b.paint(b.bolt((rx, MAST_Y - 0.08, TOP + 0.09), (0, -1, 0),
                       r=0.02, h=0.018, segs=5, slot="paint"), "paint", CHAR)

    crew.cast_number(b, "paint", "19", (0, CREW_Y - 0.425, 0.44), (0, -1, 0), 0.18)
    crew.hired(b, "paint", (0, CREW_Y + 0.435, -0.50), (0, 1, 0), 0.08)

body = b.to_object(parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
xs = [v.co.x for v in body.data.vertices]
ys = [v.co.y for v in body.data.vertices]
zs = [v.co.z for v in body.data.vertices]
surfaces = len(body.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3))
if tris > 7600 or surfaces > 2 or max(abs(x) for x in xs) > 1.7 or min(ys) < -0.9 or max(ys) > 0.9 \
        or min(zs) < GROUND - 0.001 or max(zs) > 3.2:
    raise SystemExit("C16 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_netcaster.glb"))
