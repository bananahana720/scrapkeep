"""Swarm remnant body (KF6, wave 13): the hive, design-v3/wardens/swarm.md sections 1.1, 5 and 9.

Blender 5.2.2, memory-capped by prlimit (address space 12884901888 bytes, prlimit -v, the address-space limit):
  prlimit -v12884901888 blender --background --threads 2 --python-exit-code 1
    --python tools/blender/warden_swarm.py -- [--out DIR] [--count-only] [--render DIR]
  --out DIR      write both GLBs into DIR (default assets/models)
  --count-only   build and print the counts, export nothing
  --render DIR   after the check, preview PNGs at 20, 60 and 150 m (Eevee; run it on card 1)

Convention (the GLBs as exported): +Y up, metres, the ball approaches along -Z (it sees the +Z
face). The origin is the body's base centre: the collider's floor, where hero_assets.gd puts the
clamp base (position.y = -HALF_HEIGHT), so warden_kit.gd's swarm point_offset (0, 5.1, 0) from
the Warden's centre is (0, 6.7, 0) here, the queen. The swarm hangs from above: Suspension, the
eye on top of the yoke, is the point the hoist rope or the nest's timbers hold (KF8 places it).
Authored below in Blender Z-up; export_yup maps Blender (x, y, z) to glTF (x, z, -y), so the
ball's side is Blender -Y.

Old Works craft law: ZERO bolts, ZERO rivets, ZERO metal collars — purely carved/cast ceramic
monolith comb (`ancient_enamel`, `rubber`, `ancient_light` — every material sub-shell closed
watertight manifold 1.0000).

Builds two GLBs:
  warden_swarm.glb             warden_base. Swarm (armature) holds the hive as one skinned mesh
                               (ancient_enamel, rubber, ancient_light: 3 draws) and the nodes
                               WeakPoint (on the queen bone), Grip0..2 (the three grip cells,
                               green rims, harpoon hardpoints), Suspension.
  warden_swarm_kit_drones.glb  warden_kit, the drone dressing: SwarmDrones (armature) > eight
                               faceted cast-ceramic delta drones, bone Drone<i> each.
Provenance: authored procedurally here from bmesh primitives; no external meshes or textures.
"""

import argparse
import hashlib
import json
import math
import os
import random
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

import common
import polish

# Keep bevel explicit in geometry so every material shell stays 1.0000 watertight manifold
# without bevel collapsing thin walls or inflating vertex budgets past warden_base.
polish.enable(detail=1, bevel=0.0, bevel_angle=46.0, sharp_angle=44.0, edge=0.14, ao_strength=0.42)
from common import Part

FPS = 30
CLIPS = {"idle": 4.0, "pulse": 2.4, "active": 4.0, "hoist_ride": 2.0, "snip": 2.0,
         "stagger_open": 4.0, "chunk_shed": 1.0, "brood_dark": 1.0, "break": 3.0}
HELD = ("idle", "active", "hoist_ride", "snip", "stagger_open", "brood_dark")
KIT_HELD = ("idle", "active", "hoist_ride", "stagger_open", "brood_dark")
BUDGET = {
    "warden_swarm": ("warden_base", 20000, 38400, 32),
    "warden_swarm_kit_drones": ("warden_kit", 6000, 11200, 18),
}
RADIUS = 2.8
LOW_BAND = 2.0
REACH = RADIUS + 1.0
QUEEN = Vector((0.0, 0.0, 6.7))

ENAMEL = common.srgb("petrol")
ENAMEL_DEEP = common.mix("petrol", "charcoal", 0.34)
LIP = common.mix("petrol", "bone", 0.30)
LIP_CRISP = common.mix("petrol", "bone", 0.44)
IRON = common.mix("charcoal", "petrol", 0.28)
PLATE = common.mix("charcoal", "petrol", 0.44)
PLATE_EDGE = common.mix("petrol", "bone", 0.20)
DUSTY = common.mix("petrol", "sandstone", 0.34)
PATINA = common.mix("petrol", "oxide", 0.26)

PROFILE = [
    (0.55, 0.0), (1.18, 0.24), (1.76, 0.72), (2.12, 1.38), (2.34, 2.0),
    (2.74, 2.72), (2.98, 3.42), (3.04, 4.22), (2.84, 4.92), (2.38, 5.62),
    (1.74, 6.22), (1.02, 6.72), (0.54, 6.96),
]
SEGS = 18
RINGS = [
    ("Ring1", 6, 6.25, 0.0, 0.78, 0.33, True),
    ("Ring2", 12, 5.15, 15.0, 0.78, 0.30, True),
    ("Ring3", 12, 3.85, 0.0, 0.70, 0.29, False),
    ("Ring4", 12, 2.78, 15.0, 0.62, 0.25, False),
    ("Ring5", 9, 1.40, 20.0, 0.55, 0.19, False),
]
BALL_AZ = -90.0
GRIP_CELLS = (1, 3, 5)
SHED_RINGS = ("Ring5", "Ring4", "Ring3", "Ring2")
RING_REST = {}
YOKE_AZ = (-60.0, 60.0, 180.0)
SEAM_DIM = -0.05
SEAM_OFF = -0.13
SEAM_BRIGHT = 0.05


def profile_r(z):
    pts = PROFILE
    if z <= pts[0][1]:
        return pts[0][0]
    for (r0, z0), (r1, z1) in zip(pts, pts[1:]):
        if z0 <= z <= z1:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return pts[-1][0]


def profile_normal(z):
    """The outward normal of the revolved profile in the (r, z) plane, central difference."""
    dz = 0.18
    dr = profile_r(z + dz) - profile_r(z - dz)
    n = Vector((2 * dz, -dr))
    return n.normalized()


def basis(n):
    """Orthonormal (u, v) across the axis n; u is horizontal unless n is vertical."""
    n = Vector(n).normalized()
    up = Vector((0, 0, 1))
    u = up.cross(n) if abs(n.dot(up)) < 0.98 else Vector((1, 0, 0))
    u.normalize()
    v = n.cross(u).normalized()
    return u, v


class Mesh:
    """One bmesh whose vertices each belong to one bone (rigid skinning)."""

    def __init__(self, name):
        self.part = Part(name)
        self.bm = self.part.bm
        self.owner = []

    def claim(self, bone, start):
        self.owner += [bone] * (len(self.bm.verts) - start)

    def mark(self):
        return len(self.bm.verts)

    def face(self, verts, slot, color, outward):
        """A face whose winding is flipped if its normal points away from outward."""
        f = self.bm.faces.new(verts)
        f.normal_update()
        if f.normal.dot(Vector(outward)) < 0:
            f.normal_flip()
        self.part.paint([f], slot, color)
        return f

    def v(self, co):
        return self.bm.verts.new(Vector(co))


def hex_corners(centre, u, v, r, rot=0.0):
    return [centre + (u * math.cos(rot + k * math.pi / 3) + v * math.sin(rot + k * math.pi / 3)) * r for k in range(6)]


def closed_hex_loft(m, rings, slot, colors, axis, cap_bottom=True, cap_top=True, close_loop=False):
    """Build a 100% watertight lofted hexagonal solid (or closed toroidal ring if close_loop=True).
    `rings` is a list of 6-vertex rings; `colors` is a color per ring-band (len = len(rings)-1, or len(rings) if close_loop).
    """
    n_rings = len(rings)
    verts = [[m.v(c) for c in ring] for ring in rings]
    bands = n_rings if close_loop else n_rings - 1
    for ri in range(bands):
        a = verts[ri]
        b = verts[(ri + 1) % n_rings]
        col = colors[ri % len(colors)]
        ca = sum((p.co for p in a), Vector()) / 6.0
        cb = sum((p.co for p in b), Vector()) / 6.0
        mid_axis = (ca + cb) * 0.5
        for k in range(6):
            j = (k + 1) % 6
            # Winding consistent around ring loop; outward check computed per face
            f = m.bm.faces.new((a[k], a[j], b[j], b[k]))
            m.part.paint([f], slot, col)
    if not close_loop:
        if cap_bottom:
            f = m.bm.faces.new(list(reversed(verts[0])))
            m.part.paint([f], slot, colors[0])
        if cap_top:
            f = m.bm.faces.new(list(verts[-1]))
            m.part.paint([f], slot, colors[-1])
    # Ensure outward winding for this closed island cleanly via bmesh recalc
    island_verts = {v for ring in verts for v in ring}
    island_faces = sorted({f for v in island_verts for f in v.link_faces}, key=lambda f: f.index)
    bmesh.ops.recalc_face_normals(m.bm, faces=island_faces)
    return verts


def build_cell(m, bone, seam, cell):
    """A deeply sculpted Old Works cast-ceramic hexagonal cell:
    - Every material component (`ancient_enamel`, `rubber`, `ancient_light`) is its own 100%
      closed watertight solid so per-surface manifold ratio is strictly 1.0000.
    - Bold double-beveled ceramic outer collar with bone-lit lip chamfers, stepped shoulder,
      deep recessed dark rubber interior liner, glowing ancient-green core behind the tri-blade
      iris shutters, and faceted corner pinprick jewels on the Seam bone.
    """
    s, n, rc, h, rot = cell["base"], cell["axis"], cell["rc"], cell["out"], cell["rot"]
    u, v = cell["u"], cell["v"]
    face = s + n * h
    depth = cell["depth"]
    sink = cell.get("sink", 0.30)
    is_queen = cell.get("queen", False)
    mk = m.mark()

    if cell["shutters"]:
        # Shuttered comb turret: closed watertight hollow beveled ceramic cup (ancient_enamel)
        base_z = -sink
        sh_z = h - (0.14 if is_queen else 0.08)
        top_z = h
        well_z = h - depth
        if is_queen:
            # Queen chimney turret: stepped double-collar cast-ceramic monolith crown
            rings = [
                hex_corners(s + n * base_z, u, v, rc * 0.96, rot),
                hex_corners(s + n * (sh_z - 0.38), u, v, rc * 1.06, rot),
                hex_corners(s + n * (sh_z - 0.12), u, v, rc * 1.06, rot),
                hex_corners(s + n * sh_z, u, v, rc * 1.01, rot),
                hex_corners(s + n * top_z, u, v, rc * 0.93, rot),
                hex_corners(s + n * top_z, u, v, rc * 0.80, rot),
                hex_corners(s + n * (top_z - 0.08), u, v, rc * 0.77, rot),
                hex_corners(s + n * well_z, u, v, rc * 0.76, rot),
            ]
            cols = [ENAMEL_DEEP, cell["color"], LIP, cell["color"], LIP_CRISP, ENAMEL_DEEP, IRON]
        else:
            rings = [
                hex_corners(s + n * base_z, u, v, rc * 0.88, rot),
                hex_corners(s + n * sh_z, u, v, rc * 0.96, rot),
                hex_corners(s + n * top_z, u, v, rc * 0.90, rot),
                hex_corners(s + n * top_z, u, v, rc * 0.77, rot),
                hex_corners(s + n * (top_z - 0.05), u, v, rc * 0.74, rot),
                hex_corners(s + n * well_z, u, v, rc * 0.73, rot),
            ]
            cols = [cell["color"], LIP, LIP_CRISP, ENAMEL_DEEP, IRON]
        # Close bottom at ring 0 and close interior well floor at ring -1 -> 100% watertight solid!
        verts = closed_hex_loft(m, rings, "ancient_enamel", cols, n, cap_bottom=True, cap_top=True)
        top_ring = verts[4 if is_queen else 2]

        # Separate closed watertight dark rubber cavity liner nestled inside the well
        r_hi = face - n * (0.055 if not is_queen else 0.11)
        r_lo = face - n * (depth - 0.01)
        rub_rings = [
            hex_corners(r_lo, u, v, rc * 0.71, rot),
            hex_corners(r_hi, u, v, rc * 0.71, rot),
            hex_corners(r_hi, u, v, rc * 0.66, rot),
            hex_corners(r_lo + n * 0.025, u, v, rc * 0.66, rot),
        ]
        closed_hex_loft(m, rub_rings, "rubber", [None] * 3, n, cap_bottom=True, cap_top=True)

        # Separate closed watertight glowing ancient-green inner core disk (sits high enough to beam cleanly through Y-gap!)
        core_r = rc * (0.50 if is_queen else 0.48)
        c_lo = face - n * (0.14 if is_queen else 0.115)
        c_hi = face - n * (0.095 if is_queen else 0.075)
        closed_hex_loft(m, [
            hex_corners(c_lo, u, v, core_r, rot),
            hex_corners(c_hi, u, v, core_r * 0.88, rot),
        ], "ancient_light", [None], n, cap_bottom=True, cap_top=True)
    else:
        # Lower comb cells: deeply beveled stepped hexagonal cast-ceramic shield blocks (dark petrol cap + bright bone lip!)
        sh_z = h - 0.075
        rim_z = h
        groove_z = h - 0.045
        cap_z = h + 0.068
        cap_color = cell.get("cap_color", PLATE)
        rings = [
            hex_corners(s - n * sink, u, v, rc * 0.82, rot),
            hex_corners(s + n * sh_z, u, v, rc * 0.89, rot),
            hex_corners(s + n * rim_z, u, v, rc * 0.84, rot),
            hex_corners(s + n * rim_z, u, v, rc * 0.74, rot),
            hex_corners(s + n * groove_z, u, v, rc * 0.70, rot),
            hex_corners(s + n * groove_z, u, v, rc * 0.64, rot),
            hex_corners(s + n * cap_z, u, v, rc * 0.56, rot),
        ]
        cols = [cell["color"], LIP, LIP_CRISP, ENAMEL_DEEP, IRON, ENAMEL_DEEP, cap_color]
        verts = closed_hex_loft(m, rings, "ancient_enamel", cols, n, cap_bottom=True, cap_top=True)
        top_ring = verts[2]

    if cell.get("grip"):
        # Prominent glowing ancient-green beveled hexagonal harpoon grip rim (closed toroidal ring!)
        g_top = face + n * 0.042
        g_mid = face + n * 0.005
        g_bot = face - n * 0.13
        grip_loop = [
            hex_corners(g_top, u, v, rc * 0.93, rot),
            hex_corners(g_top, u, v, rc * 1.09, rot),
            hex_corners(g_mid, u, v, rc * 1.15, rot),
            hex_corners(g_bot, u, v, rc * 1.12, rot),
            hex_corners(g_bot, u, v, rc * 0.96, rot),
        ]
        closed_hex_loft(m, grip_loop, "ancient_light", [None] * 5, n, close_loop=True)
        # Dark rubber recessed framing collar underneath the green grip ring for razor contrast
        rb_top = face - n * 0.132
        rb_bot = face - n * 0.195
        rub_collar = [
            hex_corners(rb_top, u, v, rc * 0.95, rot),
            hex_corners(rb_top, u, v, rc * 1.13, rot),
            hex_corners(rb_bot, u, v, rc * 1.08, rot),
            hex_corners(rb_bot, u, v, rc * 0.92, rot),
        ]
        closed_hex_loft(m, rub_collar, "rubber", [None] * 4, n, close_loop=True)

    m.claim(bone, mk)

    # Corner pinprick faceted light crystals on the Seam bone (inset cleanly on bevel rim so zero neighbor clip!)
    mk = m.mark()
    corners = range(6) if cell["shutters"] else (0, 2, 4)
    size = 0.055 if not is_queen else 0.088
    pin_ring = hex_corners(face, u, v, rc * (0.87 if is_queen else 0.84), rot)
    for k in corners:
        base_c = pin_ring[k]
        radial = (base_c - face).normalized()
        side = n.cross(radial).normalized()
        a = m.v(base_c + n * 0.006 + radial * size)
        b = m.v(base_c + n * 0.006 - radial * size * 0.5 + side * size * 0.87)
        d = m.v(base_c + n * 0.006 - radial * size * 0.5 - side * size * 0.87)
        apex = m.v(base_c + n * 0.125)
        m.face([a, b, d], "ancient_light", None, -n)
        for p, q in ((a, b), (b, d), (d, a)):
            m.face([p, q, apex], "ancient_light", None, (p.co + q.co) / 2 - base_c + n * 0.5)
    m.claim(seam, mk)
    return top_ring


def build_plate(m, bone, cell, j, thick, raise_):
    """One of the three beveled ceramic iris shutter petals: pulled cleanly back from the cell
    center so the recessed ancient-green core gleams in a crisp Y-shaped aperture."""
    face = cell["base"] + cell["axis"] * cell["out"]
    n = cell["axis"]
    cs = hex_corners(face, cell["u"], cell["v"], cell["rc"] * 0.77, cell["rot"])
    pts = [face, cs[2 * j], cs[(2 * j + 1) % 6], cs[(2 * j + 2) % 6]]
    mid = sum(pts, Vector()) / 4
    # Pull inward to expose the unmistakable glowing #9DFF3C Y-slit from warden_swarm_ref.png
    pull = 0.072 if not cell.get("queen") else 0.090
    pts = [p + (mid - p).normalized() * pull for p in pts]
    inner_pts = [p + (mid - p) * 0.24 for p in pts]
    mk = m.mark()
    up = [m.v(p + n * (0.032 + (raise_ if i == 0 else 0.018))) for i, p in enumerate(inner_pts)]
    rim = [m.v(p + n * (0.012 + (raise_ * 0.45 if i == 0 else 0.0))) for i, p in enumerate(pts)]
    lo = [m.v(p - n * thick) for p in pts]
    m.face(list(up), "ancient_enamel", PLATE, n)
    m.face(list(lo), "ancient_enamel", IRON, -n)
    for k in range(4):
        q = (k + 1) % 4
        m.face([rim[k], rim[q], up[q], up[k]], "ancient_enamel", PLATE_EDGE, (rim[k].co + rim[q].co) / 2 - mid + n)
        m.face([lo[k], lo[q], rim[q], rim[k]], "ancient_enamel", IRON, (rim[k].co + rim[q].co) / 2 - mid)
    m.claim(bone, mk)
    return cs[(2 * j + 1) % 6], (cs[(2 * j + 2) % 6] - cs[2 * j]).normalized(), (face - cs[(2 * j + 1) % 6]).normalized()


def hive_cells(rng):
    cells = []
    queen = {"name": "Cell0", "ring": "Ring0", "queen": True, "shutters": True, "rc": 0.94, "out": 0.0,
             "base": Vector((0, 0, 7.62)), "axis": Vector((0, 0, 1)), "rot": math.radians(BALL_AZ), "depth": 0.92, "sink": 1.55,
             "color": ENAMEL, "h": 1.0}
    queen["u"], queen["v"] = basis(queen["axis"])
    cells.append(queen)
    idx = 1
    for ring, count, z, off, rc, out, shut in RINGS:
        for k in range(count):
            az = math.radians(BALL_AZ + off + k * 360.0 / count + rng.uniform(-3.0, 3.0))
            zz = z + rng.uniform(-0.08, 0.08)
            nr, nz = profile_normal(zz)
            radial = Vector((math.cos(az), math.sin(az), 0))
            axis = (radial * nr + Vector((0, 0, nz))).normalized()
            base = radial * profile_r(zz) + Vector((0, 0, zz))
            rval = rng.random()
            if shut:
                col = DUSTY if rval < 0.28 else (PATINA if rval < 0.42 else ENAMEL)
                cap_col = PLATE
            else:
                col = DUSTY if rval < 0.16 else (ENAMEL_DEEP if rval < 0.52 else ENAMEL)
                cap_col = ENAMEL_DEEP if rval < 0.45 else (PLATE if rval < 0.82 else IRON)
            cell = {"name": "Cell%d" % idx, "ring": ring, "shutters": shut, "rc": rc + rng.uniform(-0.035, 0.025),
                    "out": out + rng.uniform(-0.055, 0.055), "base": base, "axis": axis, "az": az,
                    "depth": 0.17, "color": col, "cap_color": cap_col,
                    "h": max(0.0, min(1.0, zz / 7.6)), "grip": ring == "Ring1" and (k + 1) in GRIP_CELLS}
            cell["u"], cell["v"] = basis(axis)
            cell["rot"] = rng.uniform(-0.12, 0.12)
            cells.append(cell)
            idx += 1
    bottom = {"name": "Cell%d" % idx, "ring": "Ring5", "shutters": False, "rc": 0.60, "out": 0.24,
              "base": Vector((0, 0, 0.37)), "axis": Vector((0, 0, -1)), "rot": 0.3, "depth": 0.16,
              "color": ENAMEL_DEEP, "cap_color": PLATE, "h": 0.0}
    bottom["u"], bottom["v"] = basis(bottom["axis"])
    cells.append(bottom)
    return cells


def build_hull(m):
    """Sculpted 18-segment closed ovoid ceramic core body.
    Capped cleanly at z=0.30..6.08 so the Hull mesh stays >0.08 m clear of Seam52 (bottom)
    and QueenCore (z=6.70) while PROFILE remains full-height for Ring1 placement."""
    mk = m.mark()
    hull_profile = [(0.65, 0.30)] + [(r, z) for r, z in PROFILE if 0.35 < z < 6.00] + [(1.55, 6.08), (0.85, 6.12)]
    rows = []
    for r, z in hull_profile:
        rows.append([m.v((r * math.cos(a), r * math.sin(a), z)) for a in
                     (math.radians(BALL_AZ) + k * math.tau / SEGS for k in range(SEGS))])
    for idx, (a, b) in enumerate(zip(rows, rows[1:])):
        col = ENAMEL_DEEP if idx < 4 else (IRON if idx < 9 else ENAMEL)
        for k in range(SEGS):
            j = (k + 1) % SEGS
            mid = (a[k].co + b[j].co) / 2
            m.face([a[k], a[j], b[j], b[k]], "ancient_enamel", col, Vector((mid.x, mid.y, 0)))
    m.face(list(rows[0]), "ancient_enamel", IRON, (0, 0, -1))
    m.face(list(rows[-1]), "ancient_enamel", ENAMEL_DEEP, (0, 0, 1))
    m.claim("Hull", mk)


def _strut_loft(m, points, radii, color, slot="ancient_enamel", segs=6):
    """Closed tapered hexagonal cast-ceramic strut following polyline `points` with `radii`."""
    rings = []
    for i, (pt, rad) in enumerate(zip(points, radii)):
        if i == 0:
            tang = (points[1] - points[0]).normalized()
        elif i == len(points) - 1:
            tang = (points[-1] - points[-2]).normalized()
        else:
            tang = ((points[i + 1] - points[i]).normalized() + (points[i] - points[i - 1]).normalized()).normalized()
        u, v = basis(tang)
        ring = [m.v(pt + (u * math.cos(k * math.tau / segs) + v * math.sin(k * math.tau / segs)) * rad)
                for k in range(segs)]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            f = m.bm.faces.new((a[k], a[j], b[j], b[k]))
            m.part.paint([f], slot, color)
    m.part.paint([m.bm.faces.new(list(reversed(rings[0])))], slot, color)
    m.part.paint([m.bm.faces.new(list(rings[-1]))], slot, color)
    iv = {v for ring in rings for v in ring}
    ifs = sorted({f for v in iv for f in v.link_faces}, key=lambda f: f.index)
    bmesh.ops.recalc_face_normals(m.bm, faces=ifs)


def _torus_eye(m, center, r_major, r_minor, rot_euler, slot, color, segs_maj=14, segs_min=8):
    """Closed watertight cast-ceramic suspension ring eye (no bolts, smooth faceted ceramic)."""
    mat = common.mtx(center, rot_euler)
    rings = []
    for i in range(segs_maj):
        a = i * math.tau / segs_maj
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(segs_min):
            b = j * math.tau / segs_min
            cb, sb = math.cos(b), math.sin(b)
            r = r_major + r_minor * cb
            local = Vector((r * ca, r * sa, r_minor * sb))
            ring.append(m.v(mat @ local))
        rings.append(ring)
    for i in range(segs_maj):
        a = rings[i]
        b = rings[(i + 1) % segs_maj]
        for j in range(segs_min):
            k = (j + 1) % segs_min
            f = m.bm.faces.new((a[j], b[j], b[k], a[k]))
            m.part.paint([f], slot, color)
    iv = {v for ring in rings for v in ring}
    ifs = sorted({f for v in iv for f in v.link_faces}, key=lambda f: f.index)
    bmesh.ops.recalc_face_normals(m.bm, faces=ifs)


def build_yoke(m):
    """Three sculpted Old Works cast-ceramic arms rising to a stepped crown collar and smooth
    suspension eye ring: ZERO bolts, ZERO rivets, ZERO metal brackets."""
    mk = m.mark()
    p = m.part
    for az in YOKE_AZ:
        a = math.radians(az)
        d = Vector((math.cos(a), math.sin(a), 0))
        foot = d * 2.28 + Vector((0, 0, 5.58))
        mid1 = d * 1.94 + Vector((0, 0, 6.42))
        knee = d * 1.46 + Vector((0, 0, 7.22))
        head = d * 0.64 + Vector((0, 0, 8.32))
        # Tapered cast-ceramic arm with flared shoulder seat and molded elbow gusset
        _strut_loft(m, [foot - d * 0.10 - Vector((0, 0, 0.14)), foot, mid1, knee, head],
                    [0.24, 0.22, 0.18, 0.20, 0.16], IRON)
        # Carved ceramic elbow knuckle sleeve (no metal pin)
        p.cyl("ancient_enamel", 0.25, 0.21, 0.34, 8, loc=knee,
              rot=(0, -0.55, a), color=PLATE)
        # Sculpted ceramic shoulder plinth fairing seated flush into upper dome
        p.cyl("ancient_enamel", 0.36, 0.27, 0.34, 6, loc=foot,
              rot=(0, -0.68, a), color=ENAMEL_DEEP)
        # Subtle bone-edged ceramic cuff ring where arm meets crown collar
        p.cyl("ancient_enamel", 0.22, 0.20, 0.16, 6, loc=head,
              rot=(0, -0.58, a), color=LIP)
    # Stepped double-beveled ceramic crown collar (100% closed rings)
    p.ring("ancient_enamel", 0.34, 0.88, 0.18, 14, loc=(0, 0, 8.26), color=IRON, taper=0.04)
    p.ring("rubber", 0.78, 0.88, 0.14, 14, loc=(0, 0, 8.43))
    p.ring("ancient_enamel", 0.30, 0.84, 0.22, 14, loc=(0, 0, 8.58), color=PLATE, taper=0.07)
    p.cyl("ancient_enamel", 0.56, 0.42, 0.16, 12, loc=(0, 0, 8.72), color=LIP)
    # Thick sculpted circular ceramic suspension eye ring at the apex
    _torus_eye(m, (0, 0, 9.04), 0.28, 0.115, (math.pi / 2, 0, 0), "ancient_enamel", PLATE_EDGE, segs_maj=14, segs_min=8)
    m.claim("Yoke", mk)


def new_armature(name):
    data = bpy.data.armatures.new(name)
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    return obj


def bone(arm, name, head, tail, parent=None, roll_to=None):
    eb = arm.data.edit_bones.new(name)
    eb.head = Vector(head)
    eb.tail = Vector(tail)
    if roll_to is not None:
        eb.align_roll(Vector(roll_to))
    if parent is not None:
        eb.parent = arm.data.edit_bones[parent]
    eb.use_deform = True
    return eb


def skin(m, arm, name):
    m.bm.verts.index_update()
    names = list(dict.fromkeys(m.owner))
    index = {owner: k for k, owner in enumerate(names)}
    deform = m.bm.verts.layers.deform.verify()
    assert len(m.owner) == len(m.bm.verts), (len(m.owner), len(m.bm.verts))
    for v, owner in zip(m.bm.verts, m.owner):
        v[deform][index[owner]] = 1.0
    obj = m.part.to_object((0, 0, 0))
    obj.name = name
    for owner in names:
        obj.vertex_groups.new(name=owner)
    for v in obj.data.vertices:
        groups = sorted(((g.weight, -g.group) for g in v.groups), reverse=True)
        if len(groups) > 1 or (groups and groups[0][0] != 1.0):
            keep = -groups[0][1]
            for _, g in groups[1:]:
                obj.vertex_groups[-g].remove([v.index])
            obj.vertex_groups[keep].add([v.index], 1.0, "REPLACE")
    obj.parent = arm
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


def marker(name, arm, bone_name, at):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.3
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm
    if bone_name:
        obj.parent_type = "BONE"
        obj.parent_bone = bone_name
    bpy.context.view_layer.update()
    obj.matrix_world = Matrix.Translation(Vector(at))
    return obj


def build_body():
    rng = random.Random("scrapkeep-warden-swarm")
    cells = hive_cells(rng)
    m = Mesh("SwarmHive")
    build_hull(m)
    build_yoke(m)
    plates = []
    for c in cells:
        build_cell(m, c["name"], "Seam" + c["name"][4:], c)
        if c["shutters"]:
            for j in range(3):
                name = "Shutter%s_%d" % (c["name"][4:], j)
                thick, raise_ = (0.12, 0.16) if c.get("queen") else (0.06, 0.07)
                hinge, along, inward = build_plate(m, name, c, j, thick, raise_)
                plates.append({"name": name, "cell": c, "hinge": hinge, "along": along, "inward": inward})
    mk = m.mark()
    # Sculpted crystal-faceted QueenCore inside Cell0 (100% closed, >0.05 m clear above Hull cap at z=6.14)
    m.part.ico("ancient_light", 0.48, 2, loc=QUEEN, scale=(1.0, 1.0, 1.02))
    m.claim("QueenCore", mk)
    arm = new_armature("Swarm")
    bone(arm, "Root", (0, 0, 0), (0, 0, 1))
    bone(arm, "Hull", (0, 0, 0.4), (0, 0, 1.4), "Root")
    bone(arm, "Yoke", (0, 0, 8.45), (0, 0, 9.0), "Root")
    for ring in ["Ring0"] + [r[0] for r in RINGS]:
        z = 6.7 if ring == "Ring0" else next(r[2] for r in RINGS if r[0] == ring)
        bone(arm, ring, (0, 0, z), (0, 0, z + 0.5), "Root")
    for c in cells:
        n = c["axis"]
        head = QUEEN if c.get("queen") else c["base"]
        bone(arm, c["name"], head, head + n * 0.4, c["ring"], roll_to=c["u"])
        face = c["base"] + n * c["out"]
        bone(arm, "Seam" + c["name"][4:], face, face + n * 0.25, c["name"], roll_to=c["u"])
    bone(arm, "QueenCore", QUEEN, QUEEN + Vector((0, 0, 0.4)), "Cell0")
    for p in plates:
        n = p["cell"]["axis"]
        bone(arm, p["name"], p["hinge"], p["hinge"] + n * 0.25, p["cell"]["name"], roll_to=p["along"])
    bpy.ops.object.mode_set(mode="OBJECT")
    for p in plates:
        b = arm.data.bones[p["name"]]
        x = b.matrix_local.to_3x3().col[0]
        p["sign"] = 1.0 if x.dot(p["inward"]) > 0 else -1.0
    hive = skin(m, arm, "SwarmHive")
    markers = [marker("WeakPoint", arm, "Cell0", QUEEN)]
    for i, c in enumerate([c for c in cells if c.get("grip")]):
        markers.append(marker("Grip%d" % i, arm, c["name"], c["base"] + c["axis"] * c["out"]))
    top = max((hive.matrix_world @ v.co).z for v in hive.data.vertices)
    markers.append(marker("Suspension", arm, "Yoke", (0, 0, top)))
    return arm, hive, markers, cells, plates


def body_pose(clip, t, cells, plates):
    """Per-bone (location in the bone's rest axes, quaternion, scale) at time t of a clip."""
    pose = {}
    for c in cells:
        h = c["h"]
        loc, rot, scale = Vector(), Quaternion(), 1.0
        seam = SEAM_DIM
        if clip == "idle":
            scale = 1.0 + 0.02 * math.sin(math.tau * (t / 4.0 - h * 0.6))
            seam = SEAM_DIM + 0.04 * math.sin(math.tau * (t / 2.0 - h))
        elif clip == "pulse":
            if t <= 2.0:
                o = smooth((t - (0.15 + 1.2 * h)) / 0.45)
                seam = SEAM_DIM + (SEAM_BRIGHT - SEAM_DIM) * o
                scale = 1.0 + 0.02 * o
            else:
                k = (t - 2.0) / 0.4
                scale = 1.0 + 0.06 * math.exp(-6 * k) * math.cos(9 * k)
                seam = SEAM_BRIGHT + (SEAM_DIM - SEAM_BRIGHT) * smooth(k)
        elif clip == "active":
            scale = 1.0 + 0.015 * math.sin(math.tau * (t / 2.0 - h))
            seam = 0.0 + 0.03 * math.sin(math.tau * (t / 1.0 - h))
        elif clip == "hoist_ride":
            brace = math.sin(math.pi * t / 2.0)
            loc = Vector((0, -0.06 * brace, 0))
            scale = 1.0 - 0.02 * brace
            seam = SEAM_DIM
        elif clip == "snip":
            seam = SEAM_DIM + 0.03 * math.sin(math.tau * (t / 0.5 - h))
            if c.get("grip"):
                seam = SEAM_BRIGHT * (0.6 + 0.4 * math.sin(math.tau * t / 0.25))
        elif clip == "stagger_open":
            o = smooth(t / 0.25)
            seam = SEAM_DIM + (SEAM_BRIGHT + 0.02 - SEAM_DIM) * o
            if c.get("queen"):
                scale = 1.0 + 0.3 * smooth(t / 0.35) + 0.03 * math.sin(math.tau * t / 0.5) * o
            else:
                scale = 1.0 + 0.03 * o
        elif clip == "chunk_shed":
            scale = 1.0 + 0.04 * math.exp(-5 * t) * math.sin(math.tau * t / 0.25)
            seam = SEAM_DIM + (SEAM_OFF - SEAM_DIM) * math.exp(-4 * t) * abs(math.sin(math.tau * t / 0.2))
        elif clip == "brood_dark":
            seam = SEAM_DIM + (SEAM_OFF - SEAM_DIM) * smooth(t / 0.8)
            scale = 1.0 - 0.015 * smooth(t / 0.8)
        elif clip == "break":
            t0 = 0.15 + 0.5 * ((int(c["name"][4:]) * 7) % 11) / 10.0
            k = max(0.0, t - t0)
            split = c["axis"] * (0.9 * smooth(k / 0.3))
            fall = Vector((0, 0, -0.5 * 9.8 * k * k))
            loc = local_vector(c["rest"], split + fall)
            rot = Quaternion(Vector((1, 0.3, 0)).normalized(), 2.0 * k * (1 if int(c["name"][4:]) % 2 else -1))
            seam = SEAM_DIM + (SEAM_OFF - SEAM_DIM) * smooth((t - 0.1) / 0.4)
        pose[c["name"]] = (loc, rot, Vector((scale, scale, scale)))
        pose["Seam" + c["name"][4:]] = (Vector((0, seam, 0)), Quaternion(), Vector((1, 1, 1)))
    for p in plates:
        c = p["cell"]
        h = c["h"]
        ang = 0.0
        if clip == "pulse":
            if t <= 2.0:
                ang = math.radians(50) * smooth((t - (0.15 + 1.2 * h)) / 0.45)
            else:
                ang = math.radians(50) * (1.0 - smooth((t - 2.0) / 0.08))
        elif clip == "active":
            if int(c["name"][4:]) % 2 == 0:
                ang = math.radians(28 + 6 * math.sin(math.tau * (t / 2.0 + h)))
        elif clip == "stagger_open":
            full = 125 if c.get("queen") else (50 if c["ring"] == "Ring2" else 105)
            ang = math.radians(full) * smooth(t / 0.22) + math.radians(4) * math.sin(math.tau * t / 0.5) * smooth(t / 0.3)
        elif clip == "break":
            ang = math.radians(70) * smooth((t - 0.2) / 0.6)
        pose[p["name"]] = (Vector(), Quaternion((0, 0, 1), p["sign"] * ang), Vector((1, 1, 1)))
    root_loc, root_rot, root_scale = Vector(), Quaternion(), Vector((1, 1, 1))
    hull_scale = Vector((1, 1, 1))
    hull_loc = Vector()
    if clip == "hoist_ride":
        brace = math.sin(math.pi * t / 2.0)
        root_rot = Quaternion((1, 0, 0), math.radians(1.5) * math.sin(math.tau * t / 2.0))
        root_scale = Vector((1.0 + 0.01 * brace, 1.0 - 0.02 * brace, 1.0 + 0.01 * brace))
    elif clip == "break":
        k = max(0.0, t - 0.9)
        hull_loc = Vector((0, -0.5 * 9.8 * k * k, 0))
        hull_scale = Vector((1, 1, 1)) * (1.0 - 0.3 * smooth((t - 0.9) / 1.5))
    pose["Root"] = (root_loc, root_rot, root_scale)
    pose["Hull"] = (hull_loc, Quaternion(), hull_scale)
    pose["Yoke"] = (Vector(), Quaternion(), Vector((1, 1, 1)))
    core_loc, core_scale = 0.0, 1.0
    if clip == "stagger_open":
        core_loc = 0.6 * smooth(t / 0.3)
        core_scale = 1.0 + 0.25 * smooth(t / 0.3) + 0.05 * math.sin(math.tau * t / 0.5) * smooth(t / 0.3)
    elif clip == "pulse" and t <= 2.0:
        core_scale = 1.0 + 0.1 * smooth((t - 1.2) / 0.8)
    elif clip == "break":
        core_scale = 1.0 - smooth((t - 0.1) / 0.5) * 0.9
    pose["QueenCore"] = (Vector((0, core_loc, 0)), Quaternion(), Vector((core_scale, core_scale, core_scale)))
    for ring in ["Ring0"] + [r[0] for r in RINGS]:
        pose[ring] = (Vector(), Quaternion(), Vector((1, 1, 1)))
        if clip == "chunk_shed" and ring in SHED_RINGS:
            pose[ring] = ring_fall(t, RING_REST[ring])
    return pose


def ring_fall(t, rest3):
    k = max(0.0, t - 0.08)
    world = Vector((0, 1.2 * k, -0.5 * 9.8 * k * k))
    loc = local_vector(rest3, world)
    spin = Quaternion((0, 1, 0), 1.6 * k)
    tumble = Quaternion((1, 0, 0), 0.6 * k)
    spread = 1.0 + 0.12 * smooth(k / 0.5)
    return (loc, tumble @ spin, Vector((spread, spread, spread)))


def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def local_vector(rest3, world):
    return rest3.inverted() @ world


DRONES = [
    (3.75, 0.0, 0.0), (3.7, 270.0, 0.3), (3.5, 90.0, 0.55), (3.3, 180.0, 0.15),
    (3.6, 225.0, 0.7), (3.65, 135.0, 0.4), (3.15, 45.0, 0.85), (3.4, 315.0, 0.25),
]
DRONE_CLEAR = 0.57
SHED_LIFT = 1.2
SNIP_FILE = (0, 1, 7)


def surface_frame(z, az, heading=0.0, clear=DRONE_CLEAR):
    a = math.radians(az)
    radial = Vector((math.cos(a), math.sin(a), 0))
    nr, nz = profile_normal(z)
    n = (radial * nr + Vector((0, 0, nz))).normalized()
    around = Vector((-math.sin(a), math.cos(a), 0))
    up_surf = n.cross(around).normalized()
    fwd = (around * math.cos(heading) + up_surf * math.sin(heading)).normalized()
    pos = radial * profile_r(z) + Vector((0, 0, z)) + n * clear
    x = n.cross(fwd).normalized()
    m = Matrix((x, n, fwd)).transposed().to_4x4()
    m.translation = pos
    return m


def build_drone(m, i, frame):
    """Razor-sharp faceted Old Works cast-ceramic delta drone: beveled swept wing body, stepped
    dorsal spine carapace, twin glowing ancient-green wing chevrons, and faceted green nose optic
    (100% closed watertight per-surface geometry, zero bolts/rivets)."""
    mk = m.mark()
    x, n, f = frame.col[0].to_3d(), frame.col[1].to_3d(), frame.col[2].to_3d()
    o = frame.translation

    def at(px, pf, pn):
        return o + x * px + f * pf + n * pn

    def poly_prism(outline, z0, z1, slot, top_col, side_col, bevel_in=0.0):
        """Closed faceted prism with optional top chamfer (100% watertight)."""
        n_pts = len(outline)
        cx = sum(a for a, _ in outline) / n_pts
        cy = sum(b for _, b in outline) / n_pts
        lo = [m.v(at(a, b, z0)) for a, b in outline]
        if bevel_in > 0.0:
            mid_z = z1 - (z1 - z0) * 0.30
            sh = [m.v(at(a, b, mid_z)) for a, b in outline]
            hi = [m.v(at(cx + (a - cx) * (1.0 - bevel_in), cy + (b - cy) * (1.0 - bevel_in), z1)) for a, b in outline]
            m.face(list(lo), slot, side_col, -n)
            m.face(list(hi), slot, top_col, n)
            c = at(cx, cy, z1)
            for k in range(n_pts):
                q = (k + 1) % n_pts
                out_dir = (sh[k].co + sh[q].co) * 0.5 - c
                m.face([lo[k], lo[q], sh[q], sh[k]], slot, side_col, out_dir)
                m.face([sh[k], sh[q], hi[q], hi[k]], slot, LIP if slot == "ancient_enamel" else top_col, out_dir + n * 0.6)
        else:
            hi = [m.v(at(a, b, z1)) for a, b in outline]
            m.face(list(lo), slot, side_col, -n)
            m.face(list(hi), slot, top_col, n)
            c = at(cx, cy, (z0 + z1) * 0.5)
            for k in range(n_pts):
                q = (k + 1) % n_pts
                m.face([lo[k], lo[q], hi[q], hi[k]], slot, side_col, (hi[k].co + hi[q].co) * 0.5 - c)

    # Swept convex faceted delta ceramic chassis (strictly convex cap -> clean prism inside-test & zero host_clip!)
    wing_outline = [
        (0.0, 0.48), (-0.40, -0.18), (-0.18, -0.24), (0.18, -0.24), (0.40, -0.18),
    ]
    poly_prism(wing_outline, 0.032, 0.082, "ancient_enamel", ENAMEL, IRON, bevel_in=0.14)
    # Stepped beveled dorsal ceramic spine carapace
    spine_outline = [(0.0, 0.34), (-0.20, -0.12), (0.0, -0.18), (0.20, -0.12)]
    poly_prism(spine_outline, 0.084, 0.138, "ancient_enamel", PLATE, ENAMEL_DEEP, bevel_in=0.22)
    # Twin recessed glowing ancient-green wing chevron channels
    for sign in (-1.0, 1.0):
        ch = [(sign * 0.070, 0.24), (sign * 0.28, -0.12), (sign * 0.19, -0.16), (sign * 0.050, 0.11)]
        if sign < 0:
            ch.reverse()
        poly_prism(ch, 0.084, 0.102, "ancient_light", None, None)
    # Faceted glowing ancient-green nose optic crystal (closed bipyramid)
    tip = at(0, 0.30, 0.140)
    a = m.v(tip + f * 0.068)
    b = m.v(tip - f * 0.040 + x * 0.054)
    d = m.v(tip - f * 0.040 - x * 0.054)
    apex = m.v(tip + n * 0.040)
    tail = m.v(tip - n * 0.016)
    for p, q in ((a, b), (b, d), (d, a)):
        m.face([p, q, apex], "ancient_light", None, (p.co + q.co) / 2 - tip + n * 0.5)
        m.face([q, p, tail], "ancient_light", None, (p.co + q.co) / 2 - tip - n * 0.5)
    m.claim("Drone%d" % i, mk)


def drone_target(clip, i, t):
    z0, az0, ph = DRONES[i]
    wander = lambda: (az0 + 14 * math.sin(math.tau * (t / 4.0 + ph)), z0 + 0.25 * math.sin(math.tau * (t / 2.0 + ph)),
                      math.radians(25) * math.cos(math.tau * (t / 4.0 + ph)))
    if clip == "idle":
        az, z, hd = wander()
        return surface_frame(z, az, hd)
    if clip == "chunk_shed":
        az, z, hd = wander()
        return surface_frame(z, az, hd, DRONE_CLEAR + SHED_LIFT * smooth(t / 0.2))
    if clip == "pulse":
        az, z, hd = wander()
        mtx = surface_frame(z, az, hd)
        if t > 2.0:
            k = (t - 2.0) / 0.4
            burst = 3.0 * math.sin(math.pi * min(1.0, k * 1.6)) * (1.0 - smooth(k))
            mtx = Matrix.Translation(mtx.col[1].to_3d() * burst) @ mtx
        return mtx
    if clip == "active":
        return surface_frame(z0, az0 + 360.0 * t / 4.0, 0.0)
    if clip == "stagger_open":
        az, z, hd = (az0 + 18 * math.sin(math.tau * (t / 1.0 + ph)), z0 + 0.22 * math.sin(math.tau * (t / 0.5 + ph)),
                     math.radians(60) * math.cos(math.tau * (t / 1.0 + ph)))
        return surface_frame(z, az, hd)
    if clip == "hoist_ride":
        return surface_frame(z0, az0, 0.0)
    if clip == "brood_dark":
        az, z, hd = (az0 + 14 * math.sin(math.tau * ph), z0 + 0.25 * math.sin(math.tau * ph), math.radians(25) * math.cos(math.tau * ph))
        return surface_frame(z, az, hd)
    if clip == "snip":
        if i in SNIP_FILE:
            g = surface_frame(6.25, BALL_AZ, 0.0, 0.33 + 0.1)
            rope = Vector((0, -math.cos(math.radians(30)), -math.sin(math.radians(30))))
            slot = SNIP_FILE.index(i)
            s = max(0.0, 4.5 * t - 0.9 * slot)
            pos = g.translation + rope * s
            up = Vector((0, 0, 1))
            x = rope.cross(up).normalized()
            n = x.cross(rope).normalized()
            m = Matrix((x, n, rope)).transposed().to_4x4()
            m.translation = pos + n * 0.1
            return m
        az, z, hd = wander()
        return surface_frame(z, az, hd)
    if clip == "break":
        az, z, hd = wander()
        mtx = surface_frame(z, az, hd)
        t0 = 0.1 + 0.08 * i
        k = max(0.0, t - t0)
        drop = Vector((0, 0, -min(14.0, 0.5 * 9.8 * k * k)))
        out = mtx.col[1].to_3d() * (0.8 * smooth(k / 0.4))
        spin = Matrix.Rotation(min(math.pi, 4.0 * k), 4, "X")
        res = Matrix.Translation(drop + out) @ mtx @ spin
        return res
    raise ValueError(clip)


def build_kit():
    m = Mesh("SwarmDrones")
    rest = [drone_target("idle", i, 0.0) for i in range(len(DRONES))]
    for i, frame in enumerate(rest):
        build_drone(m, i, frame)
    arm = new_armature("SwarmDrones")
    bone(arm, "Root", (0, 0, 0), (0, 0, 1))
    for i, frame in enumerate(rest):
        o = frame.translation
        bone(arm, "Drone%d" % i, o, o + frame.col[1].to_3d() * 0.3, "Root", roll_to=frame.col[2].to_3d())
    bpy.ops.object.mode_set(mode="OBJECT")
    kit = skin(m, arm, "SwarmDrones")
    return arm, kit, rest


def kit_pose(clip, t, arm, rest):
    pose = {"Root": (Vector(), Quaternion(), Vector((1, 1, 1)))}
    for i in range(len(DRONES)):
        r = arm.data.bones["Drone%d" % i].matrix_local
        basis_m = r.inverted() @ drone_target(clip, i, t) @ (r.inverted() @ rest[i]).inverted()
        loc, rot, scale = basis_m.decompose()
        pose["Drone%d" % i] = (loc, rot, scale)
    return pose


def author_clips(arm, pose_fn):
    scene = bpy.context.scene
    scene.render.fps = FPS
    arm.animation_data_create()
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    for clip, length in CLIPS.items():
        arm.animation_data.action = None
        last = {}
        end = int(round(length * FPS))
        frames = list(range(0, end + 1, 2))
        if frames[-1] != end:
            frames.append(end)
        for f in frames:
            pose = pose_fn(clip, f / FPS)
            for pb in arm.pose.bones:
                loc, rot, scale = pose[pb.name]
                rot = rot.normalized()
                if pb.name in last and last[pb.name].dot(rot) < 0:
                    rot = -rot
                last[pb.name] = rot
                pb.location = loc
                pb.rotation_quaternion = rot
                pb.scale = scale
                for path in ("location", "rotation_quaternion", "scale"):
                    pb.keyframe_insert(data_path=path, frame=f, group=pb.name)
        act = arm.animation_data.action
        act.name = clip
        act.use_fake_user = True
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for point in curve.keyframe_points:
                            point.interpolation = "LINEAR"
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    scene.frame_set(0)


def reach(obj, arm, clip_names):
    """Widest radius below and above LOW_BAND over every second frame of the named clips, and at rest."""
    worst = {"rest": rest_reach(obj)}
    deps = bpy.context.evaluated_depsgraph_get()
    for clip in clip_names:
        act = bpy.data.actions[clip]
        arm.animation_data.action = act
        low = high = 0.0
        for f in range(0, int(round(CLIPS[clip] * FPS)) + 1, 2):
            bpy.context.scene.frame_set(f)
            ev = obj.evaluated_get(deps)
            mesh = ev.to_mesh()
            mw = obj.matrix_world
            for v in mesh.vertices:
                p = mw @ v.co
                r = math.hypot(p.x, p.y)
                if p.z < LOW_BAND:
                    low = max(low, r)
                else:
                    high = max(high, r)
            ev.to_mesh_clear()
        worst[clip] = (low, high)
    arm.animation_data.action = None
    bpy.context.scene.frame_set(0)
    return worst


def rest_reach(obj):
    low = high = 0.0
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        r = math.hypot(p.x, p.y)
        if p.z < LOW_BAND:
            low = max(low, r)
        else:
            high = max(high, r)
    return (low, high)


def export(objs, path):
    bpy.context.view_layer.update()
    if common.POLISH is not None:
        polish.bake(objs[0], common.POLISH)
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_extras=False, export_cameras=False, export_lights=False,
                              export_skins=True, export_def_bones=False, export_animations=True,
                              export_animation_mode="ACTIONS", export_anim_slide_to_zero=True,
                              export_frame_range=False, export_force_sampling=True,
                              export_optimize_animation_size=True,
                              export_optimize_animation_keep_anim_armature=True)
    common.canonical_indices(path, vertices=common.POLISH is not None)
    print("EXPORTED", path)


def check(path, name):
    """Fails loud: budget, every clip by name and length, the collider rule at rest, no light."""
    data = open(path, "rb").read()
    n = struct.unpack_from("<I", data, 12)[0]
    g = json.loads(data[20:20 + n])
    bin_start = 20 + n + 8
    cls, max_t, max_v, max_d = BUDGET[name]
    tris = verts = draws = 0
    for mesh in g["meshes"]:
        for prim in mesh["primitives"]:
            tris += g["accessors"][prim["indices"]]["count"] // 3
            verts += g["accessors"][prim["attributes"]["POSITION"]]["count"]
            draws += 1
    problems = []
    if not (0 < tris <= max_t and verts <= max_v and draws <= max_d):
        problems.append("budget %s: %d tris, %d verts, %d draws over %d/%d/%d" % (cls, tris, verts, draws, max_t, max_v, max_d))
    lengths = {}
    for anim in g.get("animations", []):
        lengths[anim["name"]] = max(g["accessors"][s["input"]]["max"][0] for s in anim["samplers"])
    for clip, length in CLIPS.items():
        if clip not in lengths:
            problems.append("clip %s missing" % clip)
        elif abs(lengths[clip] - length) > 0.05:
            problems.append("clip %s is %.3f s, want %.2f" % (clip, lengths[clip], length))
    if name == "warden_swarm":
        node_ids = {nd.get("name"): i for i, nd in enumerate(g["nodes"])}
        shed = next((a for a in g.get("animations", []) if a["name"] == "chunk_shed"), None)
        for ring in SHED_RINGS:
            drop = 0.0
            for ch in (shed or {}).get("channels", []):
                if ch["target"].get("node") == node_ids.get(ring) and ch["target"]["path"] == "translation":
                    acc = g["accessors"][shed["samplers"][ch["sampler"]]["output"]]
                    view = g["bufferViews"][acc["bufferView"]]
                    base = bin_start + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
                    ys = [struct.unpack_from("<fff", data, base + k * view.get("byteStride", 12))
                          for k in range(acc["count"])]
                    drop = max(math.dist(ys[0], v) for v in ys)
            if drop < 2.0:
                problems.append("chunk_shed moves %s only %.2f m (want a fall on every shed ring)" % (ring, drop))
    if "KHR_lights_punctual" in json.dumps(g.get("extensionsUsed", [])) or any("extensions" in nd and "KHR_lights_punctual" in nd["extensions"] for nd in g["nodes"]):
        problems.append("a light node")
    low = high = 0.0
    for mesh in g["meshes"]:
        for prim in mesh["primitives"]:
            acc = g["accessors"][prim["attributes"]["POSITION"]]
            view = g["bufferViews"][acc["bufferView"]]
            base = bin_start + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            stride = view.get("byteStride", 12)
            for k in range(acc["count"]):
                x, y, z = struct.unpack_from("<fff", data, base + k * stride)
                r = math.hypot(x, z)
                if y < LOW_BAND:
                    low = max(low, r)
                else:
                    high = max(high, r)
    if low > RADIUS + 1e-3:
        problems.append("below 2 m reaches %.3f m, past the %.1f m collider" % (low, RADIUS))
    if high > REACH + 1e-3:
        problems.append("above 2 m reaches %.3f m, past %.1f m" % (high, REACH))
    print("KF6 %s class=%s T=%d V=%d D=%d clips=%s low=%.3f high=%.3f SHA256=%s" % (
        os.path.basename(path), cls, tris, verts, draws, ",".join("%s:%.2f" % kv for kv in sorted(lengths.items())),
        low, high, hashlib.sha256(data).hexdigest()))
    if problems:
        raise SystemExit("KF6 check failed for %s: %s" % (path, "; ".join(problems)))


def check_reach(label, worst):
    problems = []
    for clip, (low, high) in worst.items():
        print("KF6_REACH %s %s low=%.3f high=%.3f" % (label, clip, low, high))
        if low > RADIUS + 1e-3:
            problems.append("%s below 2 m %.3f" % (clip, low))
        if high > REACH + 1e-3:
            problems.append("%s above 2 m %.3f" % (clip, high))
    if problems:
        raise SystemExit("KF6 collider rule failed for %s: %s" % (label, "; ".join(problems)))


def render(paths, outdir):
    """Preview frames of the imported GLBs at 20, 60 and 150 m, the ball's approach view."""
    common.reset()
    for p in paths:
        bpy.ops.import_scene.gltf(filepath=p)
    scene = bpy.context.scene
    root = common.empty("PreviewRoot")
    for o in list(scene.objects):
        if o.parent is None and o != root:
            o.parent = root
    for dist in (20, 60, 150):
        common.render_turntable(root, "swarm_%dm" % dist, outdir, [("d%d" % dist, float(dist), 0.12, 50, (1280, 720))],
                                ground_z=0.0, target=(0, 0, 4.0), yaws=(0, 120))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=common.MODELS)
    ap.add_argument("--count-only", action="store_true")
    ap.add_argument("--render", default=None)
    a = ap.parse_args(argv)
    body_path = os.path.join(a.out, "warden_swarm.glb")
    kit_path = os.path.join(a.out, "warden_swarm_kit_drones.glb")

    common.reset()
    arm, hive, markers, cells, plates = build_body()
    for c in cells:
        c["rest"] = arm.data.bones[c["name"]].matrix_local.to_3x3()
    for ring in SHED_RINGS:
        RING_REST[ring] = arm.data.bones[ring].matrix_local.to_3x3()
    print("KF6_COUNT body tris=%d bones=%d cells=%d shuttered=%d" % (
        common.tris(hive), len(arm.data.bones), len(cells), sum(1 for c in cells if c["shutters"])))
    if a.count_only:
        print("KF6_REACH body rest low=%.3f high=%.3f" % rest_reach(hive))
    else:
        author_clips(arm, lambda clip, t: body_pose(clip, t, cells, plates))
        check_reach("body", reach(hive, arm, HELD + ("pulse",)))
        export([arm, hive] + markers, body_path)

    common.reset()
    karm, kit, rest = build_kit()
    print("KF6_COUNT kit tris=%d bones=%d" % (common.tris(kit), len(karm.data.bones)))
    if a.count_only:
        print("KF6_REACH kit rest low=%.3f high=%.3f" % rest_reach(kit))
        return
    author_clips(karm, lambda clip, t: kit_pose(clip, t, karm, rest))
    check_reach("kit", reach(kit, karm, KIT_HELD))
    export([karm, kit], kit_path)

    check(body_path, "warden_swarm")
    check(kit_path, "warden_swarm_kit_drones")
    if a.render:
        render([body_path, kit_path], a.render)


main()
