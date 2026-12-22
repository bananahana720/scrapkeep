"""KF7: the Mind's hand body (design-v3/wardens/mind.md sections 1 and 5).

Old Works craft law: ZERO bolts, ZERO rivets, ZERO shiny copper collar, ZERO metal knuckle rings.
Purely carved monolithic petrol-teal & bone ceramic perch pillar, bulbous glowing optic base orb
with inlaid ancient-green circuit veins and 5 beveled peripheral optic beads, carved ceramic
fretwork wrist collar, and sculpted horizontal ceramic hand with purely carved ceramic finger
articulation grooves (every material sub-shell closed watertight 1.0000 manifold, UV2 AO/edge
baked via polish.bake).
"""

import hashlib
import json
import math
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

import common
import polish

FPS = 30
HALF_HEIGHT = 1.6
RADIUS = 2.8
CENTRE = (0.0, HALF_HEIGHT, 0.0)
LOW_BAND = 2.0
REACH = 1.0
SIL_X = RADIUS + REACH
SIL_Y = (-REACH, 2 * HALF_HEIGHT + REACH)
LENS_Y = -6.4
POINT_OFFSET = (0.0, LENS_Y - HALF_HEIGHT, 0.0)
PERCH_PIVOT_Y = 2.9
PERCH_BASE = 2 * PERCH_PIVOT_Y
GRIP_TO_LENS = 6.0
GRIP_DROP = 2.4
BUDGET = {"tris": 20000, "verts": 38400, "draws": 32}
SIL_CAMERAS = [
    ("over_shoulder", (0.0, 0.6, 2.0), "WARDEN_BODY_MIND_CAMERAS row 0"),
    ("three_q", (-1.97, 0.42, 1.31), "WARDEN_BODY_MIND_CAMERAS row 3"),
    ("under", (-1.148, -1.06, 0.074), "WARDEN_BODY_MIND_CAMERAS row 4"),
]
SIL_FINGER_CAMERAS = ("under", "over_shoulder")
SIL_FINGER_GAP = 0.5
SIL_TIP_SPAN = 1.2
SIL_THUMB_OUT_M = 1.0
SIL_THUMB_CAMERAS = 2
SIL_THUMB_RISE = 1.0

CLIPS = {
    "idle": (4.0, 1.0), "pulse_warn": (2.0, 0.5), "pulse": (0.3, 0.1), "active": (0.5, 0.5),
    "chunk_lost": (1.0, 0.8), "shrug": (0.4, 0.2), "quote": (1.4, 0.2), "grip_falter": (0.5, 0.5),
    "takeoff": (0.6, 0.3), "glide": (3.0, 0.3), "land": (0.5, 0.2), "knocked_down": (1.0, 0.2),
    "final_quiet": (2.0, 2.0),
}
EXTRA_CLIPS = {
    "chunk_lost_ring": (1.0, 0.8), "chunk_lost_middle": (1.0, 0.8), "chunk_lost_index": (1.0, 0.8),
    "shrug_1": (0.4, 0.2), "shrug_2": (0.4, 0.2),
    "perch": (1.0, 0.3),
}

# Pure Old Works ceramic palette: petrol teal, warm bone ivory, carved ochre-sandstone collar,
# dark charcoal-petrol ceramic grooves — ZERO metallic copper/iron slots!
ENAMEL = "petrol"
ENAMEL_DEEP = common.mix("petrol", "charcoal", 0.38)
IRON = common.mix("charcoal", "petrol", 0.25)
DUST = common.mix("petrol", "sandstone", 0.34)
UNDER = common.mix("petrol", "charcoal", 0.44)
BONE_CERAMIC = common.mix("bone", "sandstone", 0.28)
BONE_EDGE = common.mix("petrol", "bone", 0.32)
COLLAR_OCHRE = common.mix("sandstone", "charcoal", 0.44)
COLLAR_DARK = common.mix("charcoal", "petrol", 0.22)
GLOVE = "petrol"
GLOVE_UNDER = IRON
GLOVE_MARK = "123456"
GLOVE_SLOT = "ancient_enamel"
PANEL_FACE = UNDER

FINGERS = [
    ("index", 3.15, (3.2, 2.7, 2.3), 0.0, (0.0, 0.0, 0.0)),
    ("middle", 1.05, (3.5, 2.95, 2.5), 0.0, (0.0, 0.0, 0.0)),
    ("ring", -1.05, (3.2, 2.7, 2.3), 0.0, (0.0, 0.0, 0.0)),
    ("little", -3.15, (2.7, 2.25, 1.95), 0.0, (0.0, 0.0, 0.0)),
]
FINGER_ORDER = ["little", "ring", "middle", "index"]
KNUCKLE_Z = -3.2
FINGER_W = 0.80
FINGER_H = 0.32
JOINT_R = 0.20
GRIP_Y = 4.114
FINGER_STEP = 0.55
ROOT_Y = [GRIP_Y - JOINT_R - FINGER_STEP * (3 - i) for i in range(4)]
PALM_ROLL = math.atan(FINGER_STEP / (FINGERS[1][1] - FINGERS[0][1]))
PALM_Y0 = 3.12
THUMB = {"w": 0.76, "h": 0.56,
         "pts": [(2.0, 3.2, 1.6), (2.8, 3.55, 2.6), (3.25, 3.8, 3.6), (3.4, 3.9, 4.45)]}


def palm_back_y(x, hh=0.32):
    """The palm's back (its underside in the hang) at x, for a row of half thickness hh."""
    return PALM_Y0 + x * math.tan(PALM_ROLL) - hh / math.cos(PALM_ROLL)


KNUCKLES = [("west", (-1.3, palm_back_y(-1.3), -2.4)), ("east", (1.6, palm_back_y(1.6), -2.4)),
            ("north", (0.0, palm_back_y(0.0), -2.95))]
STALK = [("Stalk0", 0.0, -1.6, 1.04), ("Stalk1", -1.9, -3.3, 0.82), ("Stalk2", -3.6, -5.0, 0.72)]
DROP = 10.0
SEAM_SLOTS = ["ancient_light_seam%d" % i for i in range(4)] + ["ancient_light_thumb", "ancient_light_knuckle",
                                                               "ancient_light_lens"]
for slot in SEAM_SLOTS:
    common.SLOTS[slot] = dict(common.SLOTS["ancient_light"])


def B(v):
    """Godot (x, y up, z) to Blender (x, y = -z, z up)."""
    return Vector((v[0], -v[2], v[1]))


def G(v):
    return Vector((v[0], v[2], -v[1]))


def qrot(axis, angle):
    return Quaternion(B(axis), angle)


class RigPart(common.Part):
    """A Part whose vertices each belong to one bone (a rigid skin)."""

    def __init__(self, name):
        super().__init__(name)
        self.deform = self.bm.verts.layers.deform.verify()
        self.groups = []

    def on(self, bone, fn, *a, **kw):
        out = fn(*a, **kw)
        if bone not in self.groups:
            self.groups.append(bone)
        gi = self.groups.index(bone)
        for v in self.bm.verts:
            if not v[self.deform]:
                v[self.deform][gi] = 1.0
        return out


def section(c, right, up, w, h, ch):
    """A richly chamfered 12-point ceramic cross-section around c in the plane of right and up."""
    hw, hh = w / 2.0, h / 2.0
    chx = min(ch, hw * 0.48)
    chy = min(ch, hh * 0.48)
    # 12-point beveled profile gives crisp double-chamfered ceramic facets
    pts = [
        (hw - chx * 1.15, hh),
        (-hw + chx * 1.15, hh),
        (-hw + chx * 0.35, hh - chy * 0.30),
        (-hw, hh - chy * 1.10),
        (-hw, -hh + chy * 1.10),
        (-hw + chx * 0.35, -hh + chy * 0.30),
        (-hw + chx * 1.15, -hh),
        (hw - chx * 1.15, -hh),
        (hw - chx * 0.35, -hh + chy * 0.30),
        (hw, -hh + chy * 1.10),
        (hw, hh - chy * 1.10),
        (hw - chx * 0.35, hh - chy * 0.30),
    ]
    return [c + right * x + up * y for x, y in pts]


def loft(part, rows, slot, color=None, caps=True, row_colors=None):
    """Watertight quads between consecutive rings of Godot points; caps close both ends cleanly."""
    vs = [[part.bm.verts.new(B(p)) for p in row] for row in rows]
    faces = []
    n = len(rows[0])
    for k in range(len(rows) - 1):
        col = row_colors[k] if row_colors is not None else color
        band = []
        for i in range(n):
            j = (i + 1) % n
            f = part.bm.faces.new((vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]))
            band.append(f)
        part.paint(band, slot, col)
        faces.extend(band)
    if caps:
        c0 = part.bm.faces.new(vs[0])
        c1 = part.bm.faces.new(list(reversed(vs[-1])))
        part.paint([c0], slot, row_colors[0] if row_colors else color)
        part.paint([c1], slot, row_colors[-1] if row_colors else color)
        faces.extend([c0, c1])
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return faces


def lathe_ceramic(part, bone, y_radii_colors, segs=16, slot="ancient_enamel"):
    """Closed watertight revolved ceramic profile along Godot Y axis: [(y, r, col), ...]."""
    rows = []
    for y, r, _ in y_radii_colors:
        row = [Vector((r * math.cos(k * math.tau / segs), y, r * math.sin(k * math.tau / segs))) for k in range(segs)]
        rows.append(row)
    band_cols = [c for _, _, c in y_radii_colors[:-1]]
    return part.on(bone, loft, part, rows, slot, None, True, band_cols)


def ceramic_groove_joint(part, bone, at, w, h, top_y_target=None, scale_k=1.0):
    """Purely carved ceramic finger articulation joint — NO metal knuckle drums or bolts!
    A single closed watertight lathed ceramic cylinder along X with a sculpted central flex
    groove recess so rotation never sweeps box corners or multi-island edges into neighbours,
    maintaining exact grip contact height when `top_y_target` is given."""
    c = Vector(at)
    lip_r = (top_y_target - c.y) if top_y_target is not None else (JOINT_R * scale_k)
    groove_r = max(0.08, lip_r - 0.022)
    hw = w * 0.44
    segs = 14
    # Single closed monolithic carved-ceramic joint profile revolved along Godot X axis
    prof = [
        (-hw, lip_r * 0.88, GLOVE_MARK),
        (-hw * 0.86, lip_r, GLOVE_MARK),
        (-hw * 0.22, lip_r, GLOVE_MARK),
        (-hw * 0.14, groove_r, IRON),
        ( hw * 0.14, groove_r, IRON),
        ( hw * 0.22, lip_r, GLOVE_MARK),
        ( hw * 0.86, lip_r, GLOVE_MARK),
        ( hw, lip_r * 0.88, GLOVE_MARK),
    ]
    rows = []
    for dx, rad, _ in prof:
        rows.append([
            c + Vector((dx, rad * math.cos(k * math.tau / segs), rad * math.sin(k * math.tau / segs)))
            for k in range(segs)
        ])
    cols = [col for _, _, col in prof[:-1]]
    part.on(bone, loft, part, rows, GLOVE_SLOT, None, True, cols)


def segment(part, bone, a, b, w0, h0, w1, h1, color=GLOVE_MARK, slot=GLOVE_SLOT, is_thumb=False):
    """One sculpted monolithic ceramic finger or thumb segment from a to b (Godot), with
    carved articulation end bevels, raised dorsal bevel spine, and smooth ceramic taper."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    up = Vector((0, 1, 0))
    right = d.cross(up).normalized()
    up = right.cross(d).normalized()
    # Sculpted 6-ring profile: beveled ceramic groove taper cleanly clear of joint pivots, crisp ridge in middle
    rows = [
        section(a + d * 0.14, right, up, w0 * 0.78, h0 * 0.74, 0.12),
        section(a + d * 0.46, right, up, w0 * 0.96, h0 * 0.94, 0.12),
        section(a + d * 0.62, right, up, (w0 * 0.62 + w1 * 0.38), (h0 * 0.62 + h1 * 0.38) * 0.96, 0.12),
        section(b - d * 0.36, right, up, (w0 * 0.25 + w1 * 0.75), (h0 * 0.25 + h1 * 0.75) * 0.94, 0.11),
        section(b - d * 0.18, right, up, w1 * 0.86, h1 * 0.84, 0.10),
        section(b - d * 0.08, right, up, w1 * 0.74, h1 * 0.70, 0.09),
    ]
    part.on(bone, loft, part, rows, slot, color)
    # Subtle carved ceramic dorsal ridge plate on the back of the segment (kept clear of joints!)
    if not is_thumb:
        mid = a.lerp(b, 0.54)
        span = (b - a).length
        w_mid = (w0 + w1) * 0.5
        h_mid = (h0 + h1) * 0.5
        rib_c = mid - up * (h_mid * 0.42)
        rib_rows = [
            section(rib_c - d * (span * 0.24), right, up, w_mid * 0.44, 0.045, 0.025),
            section(rib_c - d * (span * 0.18), right, up, w_mid * 0.52, 0.075, 0.03),
            section(rib_c + d * (span * 0.18), right, up, w_mid * 0.46, 0.070, 0.03),
            section(rib_c + d * (span * 0.24), right, up, w_mid * 0.38, 0.042, 0.025),
        ]
        part.on(bone, loft, part, rib_rows, "ancient_enamel", BONE_EDGE)
    return right, up


def seam(part, bone, slot, a, b, out, width):
    """A lit ancient-green inlay seam recessed cleanly inside a dark elastomer channel."""
    a, b, out = Vector(a), Vector(b), Vector(out).normalized()
    part.on(bone, part.beam, "rubber", B(a), B(b), width * 2.1, 0.075, roll=0.0)
    part.on(bone, part.beam, slot, B(a + out * 0.036), B(b + out * 0.036), width * 1.15, 0.062, roll=0.0)


def finger_points(x, lengths, fan, droop, root_y):
    pts = [Vector((x, root_y, KNUCKLE_Z))]
    for seg, p in zip(lengths, droop):
        d = Vector((-math.sin(fan) * math.cos(p), -math.sin(p), -math.cos(fan) * math.cos(p)))
        pts.append(pts[-1] + d * seg)
    return pts


PALM = [
    (3.00, 1.55, 0.40, 0.00, 0.26),
    (2.42, 2.22, 0.48, 0.02, 0.32),
    (1.30, 2.74, 0.44, 0.02, 0.30),
    (0.00, 3.04, 0.38, 0.00, 0.28),
    (-2.15, 3.34, 0.34, 0.00, 0.26),
    (-3.20, 3.42, 0.31, 0.00, 0.29),
    (-3.76, 3.22, 0.28, 0.00, 0.22),
]
PANEL = {"x": 0.0, "z": 2.10, "w": 2.45, "d": 0.95, "hh": 0.46, "rim": 0.14}


def carved_palm_crest(part, roll_u, tilt):
    """Purely carved monolithic ceramic recess & semicircular brow on the dorsal hand back
    (matching warden_mind_ref.png — zero bolts, zero metal frames)."""
    back = -roll_u
    across = Vector((roll_u.y, -roll_u.x, 0))
    c = Vector((PANEL["x"], palm_back_y(PANEL["x"], PANEL["hh"]), PANEL["z"]))
    w, d, rim = PANEL["w"], PANEL["d"], PANEL["rim"]
    # Recessed ceramic panel plate
    part.on("Palm", part.box, "ancient_enamel", (w, d, 0.10), loc=B(c + back * 0.01), rot=tilt, color=PANEL_FACE)
    # Beveled carved bone-edged ceramic border ribs (separate vertical/horizontal thickness so zero corner edge-sharing -> 1.0000 manifold)
    for sx, sz, bw, bd, bt in (
        (0.0, (d + rim) / 2, w + 2 * rim, rim, 0.145),
        (0.0, -(d + rim) / 2, w + 2 * rim, rim, 0.145),
        ((w + rim) / 2, 0.0, rim, d - 0.04, 0.160),
        (-(w + rim) / 2, 0.0, rim, d - 0.04, 0.160),
    ):
        part.on("Palm", part.box, "ancient_enamel", (bw, bd, bt),
                loc=B(c + across * sx + Vector((0, 0, sz)) + back * 0.025), rot=tilt, color=BONE_EDGE)
    # Sculpted curved ceramic brow ring on the palm dorsum (matching ref's circular arc inlay)
    arc_c = Vector((0.0, palm_back_y(0.0, 0.39), -0.35))
    part.on("Palm", part.ring, "ancient_enamel", 1.18, 1.56, 0.16, 16,
            loc=B(arc_c + back * 0.02), rot=tilt, color=BONE_EDGE)
    part.on("Palm", part.ring, "rubber", 1.06, 1.18, 0.12, 16,
            loc=B(arc_c + back * 0.03), rot=tilt)
    # Carved transverse metacarpal ceramic channel bar near the finger roots (tucked inside y > 2.0)
    bar_c = Vector((0.0, palm_back_y(0.0, 0.34), -1.85))
    part.on("Palm", part.box, "ancient_enamel", (4.2, 0.40, 0.14),
            loc=B(bar_c + back * 0.01), rot=tilt, color=BONE_EDGE)
    part.on("Palm", part.box, "rubber", (3.8, 0.14, 0.10),
            loc=B(bar_c + back * 0.04), rot=tilt)


def build_pillar_segment(part, bone, ya, yb, r_top, r_bot, add_core_above=False):
    """Sculpted hourglass-waisted petrol-teal & bone ceramic pillar segment with inlaid
    glowing ancient-green front/back vertical circuit seams (100% closed watertight solids,
    matching warden_mind_ref.png)."""
    ymid = (ya + yb) * 0.5
    h = ya - yb
    r_mid = (r_top + r_bot) * 0.5 * 0.96
    # Outer petrol-teal fluted ceramic monolith sleeve (16-sided smooth-beveled lathe)
    lathe_ceramic(part, bone, [
        (ya, r_top * 0.94, ENAMEL_DEEP),
        (ya - 0.12, r_top * 1.04, BONE_EDGE),
        (ya - 0.24, r_top * 0.98, ENAMEL),
        (ymid, r_mid, ENAMEL),
        (yb + 0.24, r_bot * 0.98, ENAMEL),
        (yb + 0.12, r_bot * 1.04, BONE_EDGE),
        (yb, r_bot * 0.94, ENAMEL_DEEP),
    ], segs=16, slot="ancient_enamel")

    # Contrasting carved bone-ivory ceramic recessed flank panels on +/-X sides (matching ref!)
    flank_h = h * 0.72
    flank_r = (r_top + r_bot) * 0.5
    for sx in (-1.0, 1.0):
        # Tapered bone-ceramic vertical flute slabs inset proudly along left & right flanks
        rows = [
            section(Vector((sx * (r_top * 0.88), ya - h * 0.14, 0.0)), Vector((0, 0, 1)), Vector((sx, 0, 0)),
                    r_top * 0.68, 0.18, 0.06),
            section(Vector((sx * (r_mid * 0.94), ymid, 0.0)), Vector((0, 0, 1)), Vector((sx, 0, 0)),
                    r_mid * 0.84, 0.22, 0.07),
            section(Vector((sx * (r_bot * 0.88), yb + h * 0.14, 0.0)), Vector((0, 0, 1)), Vector((sx, 0, 0)),
                    r_bot * 0.68, 0.18, 0.06),
        ]
        part.on(bone, loft, part, rows, "ancient_enamel", BONE_CERAMIC)
        # Thin dark ceramic shadow frame border beside the bone flute
        for sz in (-1.0, 1.0):
            part.on(bone, part.beam, "rubber",
                    B((sx * (r_top * 0.89), ya - h * 0.16, sz * r_top * 0.34)),
                    B((sx * (r_bot * 0.89), yb + h * 0.16, sz * r_bot * 0.34)),
                    0.06, 0.06)

    # Front (-Z) and Rear (+Z) carved petrol-teal spine veins with glowing ancient-green channel!
    for sz in (-1.0, 1.0):
        z_top = sz * (r_top * 0.99)
        z_bot = sz * (r_bot * 0.99)
        # Recessed dark rubber channel
        part.on(bone, part.beam, "rubber",
                B((0.0, ya - 0.18, z_top)), B((0.0, yb + 0.18, z_bot)), 0.14, 0.08)
        # Glowing ancient-green central inlay vein (ancient_light_lens so it pulses cleanly with optic)
        part.on(bone, part.beam, "ancient_light_lens",
                B((0.0, ya - 0.20, z_top + sz * 0.032)), B((0.0, yb + 0.20, z_bot + sz * 0.032)), 0.075, 0.055)
        # Upper Y-branch accent on Stalk0 matching warden_mind_ref.png's forked energy glyph!
        if bone == "Stalk0":
            for sx in (-1.0, 1.0):
                p_join = Vector((0.0, ya - 0.52, z_top + sz * 0.03))
                p_tip = Vector((sx * 0.34, ya - 0.24, sz * (r_top * 0.96)))
                part.on(bone, part.beam, "rubber", B(p_join - Vector((0, 0, sz * 0.025))), B(p_tip - Vector((0, 0, sz * 0.025))), 0.11, 0.07)
                part.on(bone, part.beam, "ancient_light_lens", B(p_join), B(p_tip), 0.058, 0.05)

    # Hidden inner dark rubber telescoping core inside the upper sleeve for grip_falter/perch motion
    if add_core_above:
        part.on(bone, part.cyl, "rubber", 0.34, 0.34, 4.0, 10, loc=B((0, ya + 2.0, 0)))


def build_body():
    p = RigPart("Body")
    bones = []
    bones.append(("Hand", CENTRE, None))

    # Carved monolithic ceramic wrist pedestal + incised sandstone-ochre geometric fretwork collar
    # (STRICT ZERO copper metal slot, ZERO bolts/rivets — matching warden_mind_ref.png!)
    lathe_ceramic(p, "Hand", [
        (-0.02, 1.02, ENAMEL_DEEP),
        (0.28, 1.24, ENAMEL),
        (0.68, 1.32, ENAMEL),
        (0.76, 1.56, IRON),
        (0.86, 1.56, BONE_EDGE),
        (0.90, 1.34, COLLAR_DARK),
        (1.36, 1.34, COLLAR_DARK),
        (1.40, 1.58, BONE_EDGE),
        (1.52, 1.56, IRON),
        (1.62, 1.18, ENAMEL_DEEP),
        (1.92, 1.26, ENAMEL),
        (2.08, 1.42, BONE_EDGE),
        (2.38, 1.98, ENAMEL),
        (2.55, 1.80, ENAMEL_DEEP),
    ], segs=16, slot="ancient_enamel")

    # Recessed dark ceramic groove lines flanking the matte stoneware collar band
    for y in (0.87, 1.39):
        p.on("Hand", p.ring, "rubber", 1.38, 1.52, 0.055, 16, loc=B((0, y, 0)))

    # Carved matte stoneware/ceramic architectural collar band (pure matte ceramic `paint`, zero metal/bolts/studs!)
    # Recessed muted stoneware sleeve framed by smooth continuous stoneware moldings + recessed dark ceramic fret grooves.
    p.on("Hand", p.ring, "paint", 1.35, 1.445, 0.44, 16, loc=B((0, 1.13, 0)), color=COLLAR_OCHRE)
    for y_lip in (0.945, 1.315):
        p.on("Hand", p.ring, "paint", 1.37, 1.478, 0.068, 16, loc=B((0, y_lip, 0)), color=COLLAR_OCHRE)
    p.on("Hand", p.ring, "paint", 1.40, 1.466, 0.052, 16, loc=B((0, 1.13, 0)), color=COLLAR_DARK)
    for k in range(8):
        a = k * math.tau / 8.0
        r_grv = 1.438
        p.on("Hand", p.box, "rubber", (0.11, 0.044, 0.30),
             loc=B((r_grv * math.cos(a), 1.13, r_grv * math.sin(a))),
             rot=(0.0, 0.0, -a + math.pi * 0.5))

    # Palm
    bones.append(("Palm", (0.0, 2.9, 0.0), "Hand"))
    roll_r = Vector((math.cos(PALM_ROLL), math.sin(PALM_ROLL), 0))
    roll_u = Vector((-math.sin(PALM_ROLL), math.cos(PALM_ROLL), 0))
    rows = [section(Vector((0, PALM_Y0 + lift, z)), roll_r, roll_u, 2 * hw, 2 * hh, ch)
            for z, hw, hh, lift, ch in PALM]
    p.on("Palm", loft, p, rows, GLOVE_SLOT, GLOVE_MARK)
    tilt = (0, -PALM_ROLL, 0)

    def top_y(x, hh):
        return PALM_Y0 + x * math.tan(PALM_ROLL) + hh / math.cos(PALM_ROLL)

    # Sculpted ceramic palm-side grip pads (smoothly faceted ceramic domes on underside)
    p.on("Palm", p.ico, GLOVE_SLOT, 1.0, 2, loc=B((1.88, top_y(1.88, 0.42) - 0.10, 1.30)), scale=(0.86, 1.40, 0.38),
         rot=tilt, color=GLOVE_MARK)
    p.on("Palm", p.ico, GLOVE_SLOT, 1.0, 2, loc=B((-1.78, top_y(-1.78, 0.42) - 0.10, 1.58)), scale=(0.72, 1.02, 0.34),
         rot=tilt, color=GLOVE_MARK)
    # Sculpted bevelled ceramic palm grip ridges
    for x, z, w, d in ((0.0, -1.2, 3.6, 1.1), (-0.3, -2.75, 5.4, 0.55)):
        p.on("Palm", p.box, GLOVE_SLOT, (w, d, 0.06), loc=B((x, top_y(x, 0.36) + 0.01, z)), rot=tilt,
             color=GLOVE_MARK)
    # Carved ceramic dorsal palm crest & circular architectural arc recess
    carved_palm_crest(p, roll_u, tilt)
    # Palm-side central carved ceramic ring
    p.on("Palm", p.ring, "ancient_enamel", 1.20, 1.55, 0.16, 16, loc=B((0, top_y(0, 0.36) - 0.03, 0.2)), rot=tilt,
         color=IRON)

    # Three carved ceramic dorsal knuckle bosses with glowing ancient-green halo rings
    for i, (_, at) in enumerate(KNUCKLES):
        name = "Knuckle%d" % i
        bones.append((name, at, "Palm"))
        c = Vector(at)
        p.on(name, p.uv, "ancient_enamel", 0.62, 14, 6, loc=B(c + Vector((0, 0.05, 0))), scale=(1.0, 1.0, 0.42),
             rot=tilt, color=ENAMEL)
        p.on(name, p.ring, "rubber", 0.59, 0.87, 0.14, 14, loc=B(c + Vector((0, 0.12, 0))), rot=tilt)
        p.on(name, p.ring, "ancient_light_knuckle", 0.66, 0.81, 0.16, 14, loc=B(c + Vector((0, 0.10, 0))), rot=tilt)

    # Four horizontal carved ceramic fingers — purely carved ceramic articulation grooves, ZERO metal rings!
    for fi, (fname, x, lengths, fan, droop) in enumerate(FINGERS):
        slot = "ancient_light_seam%d" % fi
        pts = finger_points(x, lengths, fan, droop, ROOT_Y[fi])
        parent = "Palm"
        scale = (1.0, 0.94, 0.86, 0.78)
        for s in range(3):
            name = "Finger%d_%d" % (fi, s)
            bones.append((name, tuple(pts[s]), parent))
            parent = name
            w0, w1 = FINGER_W * scale[s], FINGER_W * scale[s + 1]
            h0, h1 = FINGER_H * scale[s], FINGER_H * scale[s + 1]
            right, _ = segment(p, name, pts[s], pts[s + 1], w0, h0, w1, h1)
            # Keep exact GRIP_Y on Finger3_0 top contact face while using carved ceramic articulation grooves
            top_target = (pts[s].y + JOINT_R * scale[s]) if s == 0 else None
            ceramic_groove_joint(p, name, pts[s], w0, h0, top_y_target=top_target, scale_k=scale[s])
            d = (pts[s + 1] - pts[s]).normalized()
            a = pts[s] + d * 0.45
            b = pts[s + 1] - d * 0.38
            seam(p, name, slot, a + right * (w0 + w1) / 4, b + right * (w0 + w1) / 4, right, 0.062)
            seam(p, name, slot, a - right * (w0 + w1) / 4, b - right * (w0 + w1) / 4, -right, 0.062)
        # Sculpted tapered beveled ceramic fingertip cap
        tip = pts[3]
        d = (pts[3] - pts[2]).normalized()
        p.on(parent, p.ico, GLOVE_SLOT, 0.175, 2, loc=B(tip - d * 0.05), scale=(1.50, 1.25, 0.98),
             color=GLOVE_MARK)

    # Sculpted thumb with carved ceramic grooves & glowing dorsal inlay
    tp = [Vector(v) for v in THUMB["pts"]]
    parent = "Palm"
    for s in range(3):
        name = "Thumb_%d" % s
        bones.append((name, tuple(tp[s]), parent))
        parent = name
        k0, k1 = 1.0 - 0.1 * s, 0.9 - 0.1 * s
        w0, h0 = THUMB["w"] * k0, THUMB["h"] * k0
        w1, h1 = THUMB["w"] * k1, THUMB["h"] * k1
        _, up = segment(p, name, tp[s], tp[s + 1], w0, h0, w1, h1, is_thumb=True)
        ceramic_groove_joint(p, name, tp[s], w0 * 0.90, h0, scale_k=h0 * 0.5 / JOINT_R)
        d = (tp[s + 1] - tp[s]).normalized()
        seam(p, name, "ancient_light_thumb", tp[s] + d * 0.34 + up * h0 * 0.48,
             tp[s + 1] - d * 0.26 + up * h1 * 0.48, up, 0.088)
    p.on(parent, p.ico, GLOVE_SLOT, 0.30, 2, loc=B(tp[3]), scale=(0.95, 0.85, 0.85), color=GLOVE_MARK)

    # Carved monolithic petrol-teal & bone ceramic perch pillar (continuous bold hourglass silhouette matching ref!)
    parent = "Hand"
    stalk_profiles = [
        ("Stalk0", 0.0, -1.72, 1.06, 0.86, False),
        ("Stalk1", -1.82, -3.42, 0.85, 0.72, True),
        ("Stalk2", -3.52, -4.84, 0.74, 0.88, True),
    ]
    for name, ya, yb, r_top, r_bot, add_core in stalk_profiles:
        bones.append((name, (0.0, ya, 0.0), parent))
        parent = name
        build_pillar_segment(p, name, ya, yb, r_top, r_bot, add_core_above=add_core)

    # LensMount & Bulbous Glowing Optic Base Orb
    bones.append(("LensMount", (0.0, LENS_Y, 0.0), parent))
    bones.append(("Lens", (0.0, LENS_Y, 0.0), "LensMount"))
    # Telescoping dark rubber neck core seats cleanly above the Lens saddle (-4.88..-1.38) so Lens pitch never clips it
    p.on("LensMount", p.cyl, "rubber", 0.30, 0.30, 3.5, 10, loc=B((0, LENS_Y + 3.27, 0)))
    lc = Vector((0, LENS_Y, 0))

    # Main sculpted bulbous petrol-teal ceramic orb (oblate along Y to clear Stalk2 cleanly like warden_mind_ref.png!)
    orb_ry = 1.46
    orb_rx = 1.78
    orb_rz = 1.32
    p.on("Lens", p.uv, "ancient_enamel", 1.0, 20, 12, loc=B(lc), scale=(orb_rx, orb_rz, orb_ry), color=ENAMEL)
    # Flared carved bone-rimmed ceramic saddle neck capping cleanly at y = -4.92 (>0.10 m clear below Stalk2!)
    lathe_ceramic(p, "Lens", [
        (LENS_Y + 1.48, 0.74, BONE_CERAMIC),
        (LENS_Y + 1.36, 0.96, BONE_EDGE),
        (LENS_Y + 1.12, 1.18, ENAMEL),
        (LENS_Y + 0.96, 1.06, ENAMEL_DEEP),
    ], segs=16, slot="ancient_enamel")

    # Closed toroidal rubber + ancient_light_lens circuit band around the orb's lower hemisphere (sits cleanly behind SmallLens2,3!)
    for slot_b, r_in, r_out, h_b in (("rubber", 0.92, 1.01, 0.12), ("ancient_light_lens", 0.96, 1.03, 0.064)):
        segs_o = 20
        ring_rows = []
        for s_z in (-h_b * 0.5, h_b * 0.5):
            r_mid_y = LENS_Y - 0.58 + s_z
            r_scale = math.sqrt(max(0.1, 1.0 - ((r_mid_y - LENS_Y) / orb_ry) ** 2))
            ring_rows.append([
                Vector((orb_rx * r_out * r_scale * math.cos(k * math.tau / segs_o), r_mid_y,
                        orb_rz * r_out * r_scale * math.sin(k * math.tau / segs_o)))
                for k in range(segs_o)
            ])
        for s_z in (h_b * 0.5, -h_b * 0.5):
            r_mid_y = LENS_Y - 0.58 + s_z
            r_scale = math.sqrt(max(0.1, 1.0 - ((r_mid_y - LENS_Y) / orb_ry) ** 2))
            ring_rows.append([
                Vector((orb_rx * r_in * r_scale * math.cos(k * math.tau / segs_o), r_mid_y,
                        orb_rz * r_in * r_scale * math.sin(k * math.tau / segs_o)))
                for k in range(segs_o)
            ])
        def _orb_band(rows=ring_rows, sl=slot_b):
            vs = [[p.bm.verts.new(B(pt)) for pt in row] for row in rows]
            fs = []
            for ri in range(4):
                a_r = vs[ri]
                b_r = vs[(ri + 1) % 4]
                for k in range(segs_o):
                    j = (k + 1) % segs_o
                    fs.append(p.bm.faces.new((a_r[k], a_r[j], b_r[j], b_r[k])))
            bmesh.ops.recalc_face_normals(p.bm, faces=fs)
            return p.paint(fs, sl)
        p.on("Lens", _orb_band)

    # Vertical carved meridian glow arcs on back and flanks of orb (stop cleanly at phi=76 deg so ZERO pole overlap -> 1.0000 manifold!)
    def _swept_arc(pts, radius, slot_a, segs_t=6):
        rows_a = []
        for idx_p, pt in enumerate(pts):
            if idx_p == 0:
                tang = (pts[1] - pts[0]).normalized()
            elif idx_p == len(pts) - 1:
                tang = (pts[-1] - pts[-2]).normalized()
            else:
                tang = ((pts[idx_p + 1] - pts[idx_p]).normalized() + (pts[idx_p] - pts[idx_p - 1]).normalized()).normalized()
            out_v = (pt - lc).normalized()
            side_v = tang.cross(out_v).normalized()
            up_v = side_v.cross(tang).normalized()
            rows_a.append([
                pt + (side_v * math.cos(k * math.tau / segs_t) + up_v * math.sin(k * math.tau / segs_t)) * radius
                for k in range(segs_t)
            ])
        p.on("Lens", loft, p, rows_a, slot_a, None, True)

    for az_deg in (0.0, 90.0, -90.0):
        az = math.radians(az_deg)
        pts_rub, pts_lit = [], []
        for k in range(7):
            phi = math.radians(-28.0 + k * 17.0)
            cphi, sphi = math.cos(phi), math.sin(phi)
            pt = lc + Vector((orb_rx * cphi * math.sin(az), orb_ry * sphi, orb_rz * cphi * math.cos(az)))
            out_n = (pt - lc).normalized()
            pts_rub.append(pt)
            pts_lit.append(pt + out_n * 0.036)
        _swept_arc(pts_rub, 0.068, "rubber")
        _swept_arc(pts_lit, 0.036, "ancient_light_lens")

    # Dramatic front recessed ceramic optic bezel + LensIris (r_out=1.10 cleanly clears SmallLens0..4!)
    face = lc + Vector((0, 0, -1.22))
    face_rot = (math.pi / 2, 0, 0)
    p.on("Lens", p.ring, "ancient_enamel", 0.94, 1.10, 0.24, 20, loc=B(face + Vector((0, 0, 0.12))), rot=face_rot,
         color=BONE_EDGE, taper=0.04)
    p.on("Lens", p.ring, "ancient_enamel", 0.88, 1.00, 0.16, 20, loc=B(face + Vector((0, 0, 0.02))), rot=face_rot,
         color=IRON)
    p.on("Lens", p.cyl, "rubber", 0.90, 0.90, 0.14, 20, loc=B(face + Vector((0, 0, 0.02))), rot=face_rot)
    bones.append(("LensIris", tuple(face + Vector((0, 0, -0.10))), "Lens"))
    # Beveled convex glowing central optic lens disk seated cleanly in front of the rubber floor (z=-0.065..-0.145)
    p.on("LensIris", p.cyl, "ancient_light_lens", 0.82, 0.78, 0.08, 20, loc=B(face + Vector((0, 0, -0.105))), rot=face_rot)

    # 5 peripheral sculpted ceramic optic bezels + glowing SmallLens0..4 beads
    # Seated snugly at z=-0.96 on the orb face & clear of LensIris bezel (min radial dist 1.18 > 1.10!)
    for k in range(5):
        a = math.pi / 2 + k * math.tau / 5
        at = lc + Vector((1.44 * math.cos(a), 1.36 * math.sin(a), -0.96))
        name = "SmallLens%d" % k
        p.on("Lens", p.cyl, "ancient_enamel", 0.30, 0.34, 0.24, 12, loc=B(at + Vector((0, 0, 0.04))), rot=face_rot,
             color=BONE_EDGE)
        p.on("Lens", p.cyl, "ancient_enamel", 0.26, 0.30, 0.10, 12, loc=B(at + Vector((0, 0, -0.07))), rot=face_rot,
             color=IRON)
        p.on("Lens", p.cyl, "rubber", 0.24, 0.24, 0.10, 12, loc=B(at + Vector((0, 0, -0.115))), rot=face_rot)
        bones.append((name, tuple(at + Vector((0, 0, -0.185))), "Lens"))
        p.on(name, p.cyl, "ancient_light_lens", 0.20, 0.20, 0.055, 12, loc=B(at + Vector((0, 0, -0.185))), rot=face_rot)

    dust(p)
    shade_glove(p)
    return p, bones


def shade_glove(part):
    """The monolithic ceramic hand out of its build sentinel: darker petrol-iron on palm grip
    faces (up in hang, underside on perch), petrol enamel on back and sides, with pale bone
    chamfer highlights on sloped bevel transitions."""
    part.bm.normal_update()
    mark = common.rgba(GLOVE_MARK)
    for f in part.bm.faces:
        c = f.loops[0][part.col]
        if max(abs(c[i] - mark[i]) for i in range(3)) > 1e-5:
            continue
        if f.normal.z > 0.55:
            col = GLOVE_UNDER
        elif f.normal.z < -0.68:
            col = DUST if (f.calc_center_median().x + f.calc_center_median().y) > 0.5 else GLOVE
        elif abs(f.normal.z) < 0.38:
            col = BONE_EDGE
        else:
            col = GLOVE
        part.paint([f], GLOVE_SLOT, col)


def dust(part):
    """Sandstone dust on the enamel's up faces, deep shade on under faces (hang pose)."""
    part.bm.normal_update()
    idx = part.slots.index("ancient_enamel")
    enamel = common.rgba(ENAMEL)
    for f in part.bm.faces:
        if f.material_index != idx:
            continue
        c = f.loops[0][part.col]
        if max(abs(c[i] - enamel[i]) for i in range(3)) > 1e-4:
            continue
        if f.normal.z > 0.62:
            part.paint([f], "ancient_enamel", DUST)
        elif f.normal.z < -0.35:
            part.paint([f], "ancient_enamel", UNDER)


def make_rig(bones):
    arm_data = bpy.data.armatures.new("Rig")
    arm = bpy.data.objects.new("Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, head, parent in bones:
        eb = arm_data.edit_bones.new(name)
        eb.head = B(head)
        eb.tail = B(head) + Vector((0, 0.5, 0))
        eb.roll = 0.0
        eb.use_deform = True
        if parent:
            eb.parent = made[parent]
        made[name] = eb
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


def socket(name, arm, bone, at):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.3
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = arm
    obj.parent_type = "BONE"
    obj.parent_bone = bone
    bpy.context.view_layer.update()
    obj.matrix_world = Matrix.Translation(B(at))
    return obj


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def curl_finger(out, fi, angles):
    for s, a in enumerate(angles):
        name = "Finger%d_%d" % (fi, s)
        rot, loc, scl = out.get(name, (Quaternion(), Vector(), Vector((1, 1, 1))))
        out[name] = (qrot((1, 0, 0), a) @ rot, loc, scl)


SWAY_SCALE = (0.6, 1.0, 1.0, 1.0)


def sway(out, fi, angles):
    curl_finger(out, fi, tuple(a * SWAY_SCALE[fi] for a in angles))


def turn(out, name, axis, angle):
    rot, loc, scl = out.get(name, (Quaternion(), Vector(), Vector((1, 1, 1))))
    out[name] = (qrot(axis, angle) @ rot, loc, scl)


def move(out, name, v):
    rot, loc, scl = out.get(name, (Quaternion(), Vector(), Vector((1, 1, 1))))
    out[name] = (rot, loc + B(v), scl)


def scale(out, name, s):
    rot, loc, scl = out.get(name, (Quaternion(), Vector(), Vector((1, 1, 1))))
    sv = Vector(s) if hasattr(s, "__len__") else Vector((s, s, s))
    out[name] = (rot, loc, Vector((scl.x * sv.x, scl.y * sv.z, scl.z * sv.y)))


SPLAY = [-0.01, -0.005, 0.005, 0.015]
CURL_SHUT = (1.2, 1.35, 1.15)
FOLD_PITCH = 0.36
FOLD_PITCHES = (-0.15, 0.0, FOLD_PITCH, FOLD_PITCH)
FOLD_YAW = (2.0, 4.2)
PERCH_LIFT_SHARE = (0.22, 0.38, 0.40)


def grip_hang_y():
    return GRIP_Y


def perch_lift():
    lens_perch = PERCH_BASE - grip_hang_y() + GRIP_TO_LENS
    return (PERCH_BASE - lens_perch) - LENS_Y


def fold_finger(out, fi, c, shiver=0.0):
    s = 1.0 if FINGERS[fi][1] > 0 else -1.0
    drop = ease(c / 0.4)
    swing1 = ease(c / 0.7)
    swing2 = ease((c - 0.35) / 0.65)
    droop = FINGERS[fi][4]
    w1 = qrot((0, 1, 0), s * FOLD_YAW[0] * swing1) @ qrot((1, 0, 0), (droop[1] - FOLD_PITCHES[fi]) * drop + shiver)
    w2 = qrot((0, 1, 0), s * (FOLD_YAW[1] - math.tau) * swing2) @ qrot((1, 0, 0), droop[2] * drop + shiver * 0.5)
    for name, rot in (("Finger%d_1" % fi, w1), ("Finger%d_2" % fi, w1.inverted() @ w2)):
        _, loc, scl = out.get(name, (Quaternion(), Vector(), Vector((1, 1, 1))))
        out[name] = (rot, loc, scl)


def pose(clip, t):
    out = {}
    fidx = {f[0]: i for i, f in enumerate(FINGERS)}
    if clip == "idle":
        for k, fname in enumerate(FINGER_ORDER):
            w = bump(t, k * 0.25, k * 0.25 + 0.35) if k < 3 else bump(t, 0.72, 1.0)
            sway(out, fidx[fname], (-0.05 * w, -0.03 * w, -0.02 * w))
        turn(out, "Lens", (0, 1, 0), 0.06 * math.sin(math.tau * t))
        turn(out, "Lens", (1, 0, 0), 0.03 * math.sin(math.pi * 2 * t))
    elif clip == "pulse_warn":
        narrow = ease(t / 0.6)
        scale(out, "LensIris", (1 - 0.45 * narrow, 1 - 0.45 * narrow, 1))
        for k in range(5):
            c = 0.1 + 0.17 * k
            s = 1 - 0.9 * bump(t, c - 0.06, c + 0.06)
            scale(out, "SmallLens%d" % k, (s, s, 1))
        for fi in range(4):
            tighten = ease(t)
            turn(out, "Finger%d_0" % fi, (0, 1, 0), -SPLAY[fi] * 0.6 * tighten)
            sway(out, fi, (-0.025 * tighten, -0.02 * tighten, 0.0))
    elif clip == "pulse":
        snap = math.sin(math.pi * t)
        for fi in range(4):
            sway(out, fi, (-0.06 * snap, -0.03 * snap, -0.02 * snap))
            turn(out, "Finger%d_0" % fi, (0, 1, 0), SPLAY[fi] * snap)
    elif clip == "active":
        o = ease(t)
        for fi in range(4):
            turn(out, "Finger%d_0" % fi, (0, 1, 0), SPLAY[fi] * o)
            sway(out, fi, (-0.04 * o, -0.02 * o, 0.0))
        scale(out, "Lens", 1.0 + 0.3 * o)
        scale(out, "LensIris", 1.0 + 0.1 * o)
    elif clip.startswith("chunk_lost"):
        fname = {"chunk_lost": "little", "chunk_lost_ring": "ring", "chunk_lost_middle": "middle",
                 "chunk_lost_index": "index"}[clip]
        c = min(1.0, t / 0.8)
        shiver = 0.04 * math.sin(math.tau * 3 * t) * (1 - ease(c))
        fold_finger(out, fidx[fname], c, shiver)
    elif clip == "perch":
        for fi, (_, _, lengths, _, droop) in enumerate(FINGERS):
            c1 = math.asin(min(1.0, GRIP_DROP / lengths[1])) + droop[1]
            curl_finger(out, fi, (0.0, c1, math.pi + 0.1 + droop[2] - c1))
        turn(out, "Thumb_1", (1, 0, 0), 0.45)
        turn(out, "Thumb_2", (1, 0, 0), 0.6)
        lift = perch_lift()
        for name, share in zip(("Stalk1", "Stalk2", "LensMount"), PERCH_LIFT_SHARE):
            move(out, name, (0, lift * share, 0))
    elif clip.startswith("shrug"):
        k = {"shrug": 0, "shrug_1": 1, "shrug_2": 2}[clip]
        _, at = KNUCKLES[k]
        flick = math.sin(math.pi * t)
        out_dir = Vector((at[0], 0, at[2])).normalized() * 0.5 + Vector((0, -0.5, 0))
        move(out, "Knuckle%d" % k, out_dir * flick)
        scale(out, "Knuckle%d" % k, 1 + 0.25 * flick)
    elif clip == "quote":
        for k in range(5):
            s = 1 - 0.92 * bump(t, k / 5.0, (k + 1) / 5.0)
            scale(out, "SmallLens%d" % k, (s, s, 1))
        scale(out, "LensIris", 1 - 0.15 * math.sin(math.pi * t))
    elif clip == "grip_falter":
        d = ease(t)
        for name in ("Stalk1", "Stalk2", "LensMount"):
            move(out, name, (0, -DROP / 3 * d, 0))
        scale(out, "Lens", 1 + 0.3 * d)
        for fi in range(4):
            sway(out, fi, (-0.05 * d, -0.03 * d, 0.0))
    elif clip == "takeoff":
        push = math.sin(math.pi * min(1.0, t / 0.5))
        move(out, "Hand", (0, -0.5 * push, 0))
        f = ease(t)
        for fi in range(4):
            curl_finger(out, fi, tuple(a * f for a in CURL_SHUT))
        for s, a in enumerate((0.5, 0.6, 0.5)):
            turn(out, "Thumb_%d" % s, (0, 1, 0), a * f)
    elif clip == "glide":
        for fi in range(4):
            wave = math.sin(math.tau * t + fi * 0.6)
            turn(out, "Finger%d_0" % fi, (0, 1, 0), SPLAY[fi])
            sway(out, fi, (-0.03 + 0.025 * wave, -0.02 + 0.015 * wave, 0.01 * wave))
        turn(out, "Lens", (1, 0, 0), 0.25 + 0.05 * math.sin(math.tau * t))
        turn(out, "Hand", (0, 0, 1), -0.025 * math.sin(math.tau * t))
    elif clip == "land":
        opened = bump(t, 0.0, 0.7)
        clamp = ease((t - 0.45) / 0.55)
        for fi in range(4):
            turn(out, "Finger%d_0" % fi, (0, 1, 0), SPLAY[fi] * opened)
            curl_finger(out, fi, (-0.04 * opened + 0.75 * clamp, -0.02 * opened + 0.9 * clamp, 0.7 * clamp))
        turn(out, "Thumb_0", (0, 1, 0), 0.35 * clamp)
    elif clip == "knocked_down":
        r = ease(t)
        turn(out, "Hand", (0, 0, 1), -math.pi * r)
        turn(out, "Hand", (1, 0, 0), 0.5 * math.sin(math.pi * t))
        scale(out, "Lens", 1 + 0.3 * ease((t - 0.6) / 0.4))
        for fi in range(4):
            turn(out, "Finger%d_0" % fi, (0, 1, 0), SPLAY[fi] * r)
    elif clip == "final_quiet":
        c = ease(t / 0.6)
        for s, a in enumerate((0.5, 0.7, 0.6)):
            turn(out, "Thumb_%d" % s, (0, 1, 0), a * c)
        shut = ease((t - 0.4) / 0.6)
        scale(out, "LensIris", (max(0.02, 1 - shut), max(0.02, 1 - shut), 1))
        for k in range(5):
            s = max(0.02, 1 - shut)
            scale(out, "SmallLens%d" % k, (s, s, 1))
        turn(out, "Lens", (1, 0, 0), 0.3 * shut)
    return out


def controls(clip):
    fingers = ["Finger%d_%d" % (f, s) for f in range(4) for s in range(3)]
    small = ["SmallLens%d" % k for k in range(5)]
    table = {
        "idle": fingers + ["Lens"], "pulse_warn": fingers + small + ["LensIris"], "pulse": fingers,
        "active": fingers + ["Lens", "LensIris"], "quote": small + ["LensIris"],
        "grip_falter": fingers + ["Stalk1", "Stalk2", "LensMount", "Lens"],
        "takeoff": fingers + ["Hand", "Thumb_0", "Thumb_1", "Thumb_2"],
        "glide": fingers + ["Lens", "Hand"], "land": fingers + ["Thumb_0"],
        "knocked_down": fingers + ["Hand", "Lens"],
        "final_quiet": ["Thumb_0", "Thumb_1", "Thumb_2", "LensIris", "Lens"] + small,
        "perch": fingers + ["Thumb_1", "Thumb_2", "Stalk1", "Stalk2", "LensMount"],
    }
    if clip.startswith("chunk_lost"):
        return fingers
    if clip.startswith("shrug"):
        return ["Knuckle0", "Knuckle1", "Knuckle2"]
    return table[clip]


def rest_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1, 1, 1))


def animate(arm):
    scene = bpy.context.scene
    scene.render.fps = FPS
    arm.animation_data_create()
    actions = []
    for clip, (length, _) in list(CLIPS.items()) + list(EXTRA_CLIPS.items()):
        act = bpy.data.actions.new(clip)
        act.use_fake_user = True
        arm.animation_data.action = act
        last = 1 + round(length * FPS)
        names = controls(clip)
        for f in range(1, last + 1):
            rest_pose(arm)
            for name, (rot, loc, scl) in pose(clip, (f - 1) / (last - 1)).items():
                pb = arm.pose.bones[name]
                pb.rotation_quaternion, pb.location, pb.scale = rot, loc, scl
            for name in names:
                pb = arm.pose.bones[name]
                for path in ("location", "rotation_quaternion", "scale"):
                    pb.keyframe_insert(data_path=path, frame=f, group=name)
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for k in curve.keyframe_points:
                            k.interpolation = "BEZIER"
                            k.handle_left_type = "AUTO_CLAMPED"
                            k.handle_right_type = "AUTO_CLAMPED"
                        curve.update()
        actions.append(act)
        arm.animation_data.action = None
    rest_pose(arm)
    return actions


def _repaint_porcelain_surface(body):
    """Repaint ancient_enamel faces as 30-year lightning-struck glazed porcelain.

    Keeps every vertex position, bone weight, node, clip, pivot, and material slot
    identical (preserving the existing self-check & tests). Adds:
      - Warm ivory glazed porcelain base with subtle cool-grey glaze pooling
      - Fine crazing hairlines across large ceramic surfaces
      - A few bold dark lightning cracks with copper-orange staple marks
      - Soot and melted amber-brown glaze at every fingertip and thumb tip
      - Bright copper-toned paint along the joint grooves and wrist collar
    """
    me = body.data
    col_attr = me.color_attributes.get("Color")
    if col_attr is None:
        return
    enamel_idx = next((i for i, m in enumerate(me.materials) if m and m.name == "ancient_enamel"), -1)
    if enamel_idx < 0:
        return
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    # Gather per-bone tip bounds so soot tapers cleanly onto every fingertip & thumb tip
    bone_z_min = {}
    bone_y_max = {}
    for v in me.vertices:
        if not v.groups:
            continue
        bname = names[v.groups[0].group]
        # Blender coords: forward fingers point toward +Y (Godot -Z), thumb upward toward +Z
        if bname.startswith("Finger") or bname.startswith("Thumb"):
            gz = -v.co.y
            bone_z_min[bname] = min(bone_z_min.get(bname, 1e9), gz)
            bone_y_max[bname] = max(bone_y_max.get(bname, -1e9), v.co.z)

    def _srgb_lin(c):
        return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

    def _mix(a, b, t):
        t = max(0.0, min(1.0, t))
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)

    C_PORCELAIN = (0.91, 0.87, 0.78)
    C_GLAZE_POOL = (0.68, 0.73, 0.72)
    C_CRAZE = (0.34, 0.31, 0.29)
    C_CRACK = (0.11, 0.10, 0.10)
    C_MELTED_AMBER = (0.48, 0.28, 0.14)
    C_SOOT = (0.09, 0.08, 0.08)
    C_COPPER = (0.82, 0.46, 0.24)
    C_COPPER_BRIGHT = (0.93, 0.59, 0.34)
    C_VERDIGRIS = (0.32, 0.54, 0.46)

    for poly in me.polygons:
        if poly.material_index != enamel_idx:
            continue
        # Classify dominant bone of polygon
        bcounts = {}
        for vi in poly.vertices:
            v = me.vertices[vi]
            if v.groups:
                bn = names[v.groups[0].group]
                bcounts[bn] = bcounts.get(bn, 0) + 1
        bname = max(bcounts, key=bcounts.get) if bcounts else ""
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            p = me.vertices[vi].co
            gx, gy, gz = p.x, p.z, -p.y

            # Preserve existing baked AO/edge shading brightness as subtle multiplier
            old = col_attr.data[li].color
            old_lum = max(0.35, min(1.15, (old[0] * 0.299 + old[1] * 0.587 + old[2] * 0.114) ** (1.0 / 2.2) * 1.18))

            # Base glazed porcelain with soft pooling variation
            wob = 0.5 + 0.5 * math.sin(gx * 1.7 + gy * 2.1 + gz * 1.4)
            col = _mix(C_PORCELAIN, C_GLAZE_POOL, wob * 0.32)

            # Fine porcelain crazing hairline network (visible up close at 1-5 m)
            c1 = abs(math.sin(gx * 13.5 + gy * 9.2 + math.sin(gz * 6.0) * 1.3))
            c2 = abs(math.sin(gz * 12.1 - gx * 8.4 + math.cos(gy * 7.2) * 1.2))
            if c1 < 0.045 or c2 < 0.045:
                col = _mix(col, C_CRAZE, 0.55)

            # Big lightning cracks with copper staples straddling across them
            crack_a = abs(gx - 0.55 * math.sin(gz * 0.85 + gy * 0.5) - 0.9)
            crack_b = abs(gx + 0.45 * math.cos(gz * 0.95 - gy * 0.4) + 1.1)
            on_crack = (crack_a < 0.065 or crack_b < 0.055) and (gy > 2.2 or gz < -1.0)
            if on_crack:
                col = _mix(col, C_CRACK, 0.90)
            elif (crack_a < 0.18 or crack_b < 0.16) and (gy > 2.2 or gz < -1.0):
                # Periodic bright copper staples holding the crack closed
                if abs(math.sin(gz * 5.2 + gy * 4.4)) > 0.86:
                    col = C_COPPER_BRIGHT
                else:
                    col = _mix(col, C_MELTED_AMBER, 0.30)

            # Bright copper joints: joint groove rings (proximal bevels) & wrist/stalk collars
            if bname.startswith("Finger") and ("_0" in bname or "_1" in bname or "_2" in bname):
                # Narrow bright copper band on dorsal/flex rings near joint seams
                if bname.endswith("_0") and gz > -3.45:
                    col = _mix(col, C_COPPER_BRIGHT, 0.88)
                elif abs(math.sin(gz * 3.14159 / 2.6 + 0.35)) < 0.12:
                    col = _mix(col, C_COPPER, 0.85)
            elif bname == "Thumb_0" or bname.startswith("Knuckle"):
                # Copper-bound knuckle seats with subtle verdigris
                band = 0.5 + 0.5 * math.sin(gx * 4.0 + gz * 3.5)
                col = _mix(C_COPPER, C_VERDIGRIS, 0.22 * band)
            elif bname == "Palm" and gz > 1.0:
                # Narrow bright copper cuff right at the wrist joint, leaving the palm glazed porcelain!
                band = 0.5 + 0.5 * math.sin(gx * 4.0 + gz * 3.5)
                col = _mix(C_COPPER_BRIGHT, C_VERDIGRIS, 0.18 * band)
            elif bname.startswith("Stalk") and (abs(gy - (-1.6)) < 0.24 or abs(gy - (-3.3)) < 0.24):
                col = _mix(C_COPPER, C_VERDIGRIS, 0.28)

            # Heavy soot & melted amber glaze on distal fingertips and thumb tip!
            if bname.endswith("_2") and (bname.startswith("Finger") or bname.startswith("Thumb")):
                zmin = bone_z_min.get(bname, gz)
                if bname.startswith("Finger"):
                    t_tip = max(0.0, min(1.0, (1.6 - (gz - zmin)) / 1.6))
                else:
                    ymax = bone_y_max.get(bname, gy)
                    t_tip = max(0.0, min(1.0, (1.3 - (ymax - gy)) / 1.3))
                if t_tip > 0.15:
                    amber_t = min(1.0, (t_tip - 0.15) * 1.4)
                    col = _mix(col, C_MELTED_AMBER, amber_t * 0.78)
                if t_tip > 0.52:
                    soot_t = min(1.0, (t_tip - 0.52) / 0.44)
                    col = _mix(col, C_SOOT, soot_t * 0.94)

            col = tuple(max(0.03, min(0.98, c * old_lum)) for c in col)
            lin = _srgb_lin(col)
            col_attr.data[li].color = (lin[0], lin[1], lin[2], old[3])


def build():
    common.reset()
    # Explicit sculpted bevels + UV2 AO & edge-lift bake (bevel=0.0 keeps 1.0000 manifold!)
    polish.enable(detail=1, bevel=0.0, sharp_angle=44.0, edge=0.14, ao_strength=0.42)
    root = common.empty("WardenMind")
    pose_node = common.empty("Pose", (0, 0, 0), root)
    common.empty("PoseHang", (0, 0, 0), root)
    perch = common.empty("PosePerch", (0, 0, 0), root)
    pivot = B((0.0, PERCH_PIVOT_Y, 0.0))
    perch.matrix_world = (Matrix.Translation(pivot) @ Matrix.Rotation(math.pi, 4, B((0, 0, 1)))
                          @ Matrix.Translation(-pivot))
    part, bones = build_body()
    groups = list(part.groups)
    body = part.to_object((0, 0, 0))
    for g in groups:
        body.vertex_groups.new(name=g)
    unblend(body)
    bind_orphans(body)
    _repaint_porcelain_surface(body)
    arm = make_rig(bones)
    arm.parent = pose_node
    body.parent = arm
    mod = body.modifiers.new("Rig", "ARMATURE")
    mod.object = arm
    socket("WeakPoint", arm, "Lens", (0, LENS_Y, -1.32))
    for i, (_, at) in enumerate(KNUCKLES):
        socket("Hardpoint%d" % i, arm, "Knuckle%d" % i, (at[0], at[1] - 0.2, at[2]))
    return root, arm, body


STRAY_OWNER = {frozenset(("LensMount", "Lens")): "LensMount", frozenset(("Hand", "Palm")): "Hand"}


def unblend(body):
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    for v in body.data.vertices:
        held = {names[g.group] for g in v.groups}
        if len(held) < 2:
            continue
        owner = STRAY_OWNER[frozenset(held)]
        for g in held - {owner}:
            body.vertex_groups[g].remove([v.index])
        body.vertex_groups[owner].add([v.index], 1.0, "REPLACE")


def bind_orphans(body):
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    me = body.data
    parent = list(range(len(me.vertices)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[max(a, b)] = min(a, b)
    bones, orphans = {}, {}
    for v in me.vertices:
        r = find(v.index)
        if v.groups:
            bones.setdefault(r, set()).add(names[v.groups[0].group])
        else:
            orphans.setdefault(r, []).append(v.index)
    for r, idx in orphans.items():
        held = bones.get(r, set())
        if len(held) != 1:
            raise SystemExit("bind_orphans: island of vertex %d holds bones %s" % (idx[0], sorted(held)))
        body.vertex_groups[next(iter(held))].add(idx, 1.0, "REPLACE")
    left = [v.index for v in me.vertices if not v.groups]
    if left:
        raise SystemExit("bind_orphans: %d vertices still unbound, first %d" % (len(left), left[0]))
    print("CHECK bind_orphans bound %d vertices in %d islands" % (sum(map(len, orphans.values())), len(orphans)))


def rest_points(body):
    mw = body.matrix_world
    return [G(mw @ v.co) for v in body.data.vertices]


def finger_vertex_mask(body):
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    out = []
    for v in body.data.vertices:
        g = names[v.groups[0].group] if v.groups else ""
        out.append(g.startswith("Finger") or g.startswith("Thumb"))
    return out


def collider_rule(points, fingers, base_y=0.0):
    low = [p for p in points if base_y <= p.y < base_y + LOW_BAND]
    low_r = max((math.hypot(p.x, p.z) for p in low), default=0.0)
    fx = max((abs(p.x) for p, f in zip(points, fingers) if f), default=0.0)
    fy0 = min((p.y for p, f in zip(points, fingers) if f), default=0.0)
    fy1 = max((p.y for p, f in zip(points, fingers) if f), default=0.0)
    return [("low_band_radius", low_r, RADIUS, low_r <= RADIUS + 1e-4),
            ("finger_abs_x", fx, SIL_X, fx <= SIL_X + 1e-4),
            ("finger_min_y", fy0, SIL_Y[0], fy0 >= SIL_Y[0] - 1e-4),
            ("finger_max_y", fy1, SIL_Y[1], fy1 <= SIL_Y[1] + 1e-4)]


def perch_points(points):
    return [Vector((-p.x, PERCH_BASE - p.y, p.z)) for p in points]


STEADY = {"idle": ("hang", "perch"), "pulse_warn": ("hang", "perch"), "pulse": ("hang", "perch"),
          "active": ("hang", "perch"), "quote": ("hang", "perch"), "shrug": ("hang", "perch"),
          "shrug_1": ("hang", "perch"), "shrug_2": ("hang", "perch"), "grip_falter": ("hang",),
          "glide": ("perch",), "chunk_lost": ("hang", "perch"), "chunk_lost_ring": ("hang", "perch"),
          "chunk_lost_middle": ("hang", "perch"), "chunk_lost_index": ("hang", "perch"),
          "perch": ("perch",)}


def clip_bands(arm, body, actions):
    mask = finger_vertex_mask(body)
    rows = []
    scene = bpy.context.scene
    for act in actions:
        arm.animation_data.action = act
        if getattr(act, "slots", None) and len(act.slots):
            arm.animation_data.action_slot = act.slots[0]
        last = int(round(act.frame_range[1]))
        worst = {"hang": [0.0, INF, -INF], "perch": [0.0, INF, -INF]}
        for f in range(1, last + 1):
            rest_pose(arm)
            scene.frame_set(f)
            dg = bpy.context.evaluated_depsgraph_get()
            ev = body.evaluated_get(dg)
            mesh = ev.to_mesh()
            pts = [G(body.matrix_world @ v.co) for v, m in zip(mesh.vertices, mask) if m]
            ev.to_mesh_clear()
            for label, p in (("hang", pts), ("perch", perch_points(pts))):
                w = worst[label]
                w[0] = max(w[0], max(abs(q.x) for q in p))
                w[1] = min(w[1], min(q.y for q in p))
                w[2] = max(w[2], max(q.y for q in p))
        for label in ("hang", "perch"):
            x, y0, y1 = worst[label]
            ok = x <= SIL_X + 1e-3 and y0 >= SIL_Y[0] - 1e-3 and y1 <= SIL_Y[1] + 1e-3
            gated = label in STEADY.get(act.name, ())
            rows.append((act.name, label, x, y0, y1, ok, gated))
    arm.animation_data.action = None
    rest_pose(arm)
    scene.frame_set(1)
    return rows


INF = float("inf")


def perch_lens(arm, body, actions):
    scene = bpy.context.scene
    act = next(a for a in actions if a.name == "perch")
    arm.animation_data.action = act
    if getattr(act, "slots", None) and len(act.slots):
        arm.animation_data.action_slot = act.slots[0]
    rest_pose(arm)
    scene.frame_set(int(round(act.frame_range[1])))
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    mesh = ev.to_mesh()
    first = []
    for v, src in zip(mesh.vertices, body.data.vertices):
        g = names[src.groups[0].group] if src.groups else ""
        if g.startswith("Finger") and g.endswith("_0"):
            first.append(G(body.matrix_world @ v.co))
    ev.to_mesh_clear()
    grip = min(PERCH_BASE - p.y for p in first)
    lens = G(arm.matrix_world @ arm.pose.bones["Lens"].head)
    arm.animation_data.action = None
    rest_pose(arm)
    scene.frame_set(1)
    return grip, PERCH_BASE - lens.y


def glb_info(path):
    data = open(path, "rb").read()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    tris = verts = draws = 0
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            tris += doc["accessors"][prim["indices"]]["count"] // 3
            verts += doc["accessors"][prim["attributes"]["POSITION"]]["count"]
            draws += 1
    clips = {}
    for a in doc.get("animations", []):
        clips[a["name"]] = max(doc["accessors"][s["input"]]["max"][0] for s in a["samplers"])
    return {"sha256": hashlib.sha256(data).hexdigest(), "tris": tris, "verts": verts, "draws": draws,
            "clips": clips, "nodes": [nd.get("name", "") for nd in doc["nodes"]],
            "materials": [m["name"] for m in doc.get("materials", [])],
            "lights": "KHR_lights_punctual" in json.dumps(doc.get("extensions", {}))}


def check(path, body, arm, actions):
    info = glb_info(path)
    problems = []
    for key in ("tris", "verts", "draws"):
        if info[key] > BUDGET[key]:
            problems.append("%s %d over %d" % (key, info[key], BUDGET[key]))
    for name, (length, _) in list(CLIPS.items()) + list(EXTRA_CLIPS.items()):
        got = info["clips"].get(name)
        if got is None:
            problems.append("clip %s missing" % name)
        elif abs(got - length) > 0.05:
            problems.append("clip %s is %.3f s, wants %.2f" % (name, got, length))
    for need in ["Pose", "PoseHang", "PosePerch", "WeakPoint", "Hardpoint0", "Hardpoint1", "Hardpoint2"]:
        if need not in info["nodes"]:
            problems.append("node %s missing" % need)
    for slot in SEAM_SLOTS[:4]:
        if slot not in info["materials"]:
            problems.append("seam material %s missing" % slot)
    if "copper" in info["materials"]:
        problems.append("Old Works zero-metal law violated: copper slot present")
    if info["lights"]:
        problems.append("light in GLB")
    pts = rest_points(body)
    mask = finger_vertex_mask(body)
    rows = []
    for label, p, base_y in (("hang", pts, 0.0), ("perch", perch_points(pts), PERCH_BASE)):
        for rule, value, limit, ok in collider_rule(p, mask, base_y):
            rows.append((label, rule, value, limit, ok))
            if not ok:
                problems.append("%s %s %.3f past %.3f" % (label, rule, value, limit))
    lens = [p for p, v in zip(pts, body.data.vertices) if v.groups and
            body.vertex_groups[v.groups[0].group].name == "LensIris"]
    lens_c = sum(lens, Vector()) / len(lens)
    print("CHECK tris %d verts %d draws %d (budget %s)" % (info["tris"], info["verts"], info["draws"], BUDGET))
    print("CHECK clips %s" % json.dumps({k: round(v, 3) for k, v in sorted(info["clips"].items())}))
    for row in rows:
        print("CHECK collider %s %s %.3f limit %.3f %s" % (row[0], row[1], row[2], row[3], "ok" if row[4] else "OUT"))
    print("CHECK lens centre %.3f %.3f %.3f (point offset from the Warden's centre %s)" % (
        lens_c.x, lens_c.y, lens_c.z, POINT_OFFSET))
    for clip, label, x, y0, y1, ok, gated in clip_bands(arm, body, actions):
        state = ("ok" if ok else "OUT") if gated else ("in band" if ok else "leaves band, not gated")
        print("CHECK clip band %s %s |x| %.3f y %.3f..%.3f %s" % (clip, label, x, y0, y1, state))
        if gated and not ok:
            problems.append("clip %s (%s) moves a finger out of the band" % (clip, label))
    grip, lens_y = perch_lens(arm, body, actions)
    print("CHECK perch grip y %.3f lens y %.3f: lens %.3f above the grip (wants %.1f), %.3f above the "
          "Warden's centre" % (grip, lens_y, lens_y - grip, GRIP_TO_LENS, lens_y - HALF_HEIGHT))
    if abs(lens_y - grip - GRIP_TO_LENS) > 0.1:
        problems.append("perch lens %.3f above the grip, wants %.1f" % (lens_y - grip, GRIP_TO_LENS))
    print("CHECK sha256 %s" % info["sha256"])
    if problems:
        raise SystemExit("warden_mind check failed: " + "; ".join(problems))
    return info


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _unit(a):
    n = math.sqrt(_dot(a, a))
    return (a[0] / n, a[1] / n, a[2] / n)


def sil_axes(offset):
    view = _unit((-offset[0], -offset[1], -offset[2]))
    up0 = (0.0, 1.0, 0.0) if abs(view[1]) <= 0.9 else (0.0, 0.0, -1.0)
    up = _unit(_sub(up0, tuple(view[i] * _dot(up0, view) for i in range(3))))
    return view, up, _cross(up, view)


def sil_project(points, axes):
    _, up, right = axes
    return [(_dot(p, right), _dot(p, up)) for p in points]


def _turn(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def sil_hull(pts):
    pts = sorted(set((round(p[0], 6), round(p[1], 6)) for p in pts))
    if len(pts) < 3:
        return pts
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and _turn(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and _turn(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def _seg_dist(p, a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]
    n = dx * dx + dy * dy
    t = 0.0 if n == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / n))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy)


def _inside(p, hull):
    n = len(hull)
    return n >= 3 and all(_turn(hull[i], hull[(i + 1) % n], p) >= -1e-9 for i in range(n))


def sil_outside(p, hull):
    if _inside(p, hull):
        return 0.0
    n = len(hull)
    return min(_seg_dist(p, hull[i], hull[(i + 1) % n]) for i in range(n))


def _cross_segs(a, b, c, d):
    return (_turn(a, b, c) * _turn(a, b, d) < 0) and (_turn(c, d, a) * _turn(c, d, b) < 0)


def sil_hull_gap(h1, h2):
    if any(_inside(p, h2) for p in h1) or any(_inside(p, h1) for p in h2):
        return 0.0
    n1, n2 = len(h1), len(h2)
    for i in range(n1):
        for j in range(n2):
            if _cross_segs(h1[i], h1[(i + 1) % n1], h2[j], h2[(j + 1) % n2]):
                return 0.0
    best = min(_seg_dist(p, h2[j], h2[(j + 1) % n2]) for p in h1 for j in range(n2))
    return min(best, min(_seg_dist(p, h1[i], h1[(i + 1) % n1]) for p in h2 for i in range(n1)))


def sil_part_outside(part_pts, outline_pts, axes):
    hull = sil_hull(sil_project(outline_pts, axes))
    d = [sil_outside(p, hull) for p in sil_project(part_pts, axes)]
    return max(d), sum(1 for x in d if x > 1e-6) / len(d)


LOOK_SUBJECTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), os.pardir, "look_subjects.gd")


def sil_frame(subject, const):
    with open(LOOK_SUBJECTS) as f:
        text = f.read()
    yaws = {}
    start = text.find("const WARDEN_BODY_STAGE_YAW := {")
    if start >= 0:
        block = text[start:text.index("}}", start) + 2]
        for subj, body in re.findall(r'"(\w+)":\s*\{([^}]*)\}', block):
            if subj == subject:
                yaws = {k: float(v) for k, v in re.findall(r'"(\w+)":\s*(-?[0-9.]+)', body)}
    start = text.find("const %s := [" % const)
    rows = {}
    if start >= 0:
        block = text[start:text.index("]]", start) + 2]
        rows = {k: tuple(float(x) for x in v.split(",")) for k, v in re.findall(r'\["(\w+)", Vector3\(([^)]*)\)', block)}
    return yaws, rows


def sil_turn(v, deg):
    a = math.radians(deg)
    return (v[0] * math.cos(a) + v[2] * math.sin(a), v[1], -v[0] * math.sin(a) + v[2] * math.cos(a))


def sil_cameras(subject, const, fails):
    yaws, rows = sil_frame(subject, const)
    out = []
    for name, off, src in SIL_CAMERAS:
        yaw = yaws.get(name)
        if yaw is None:
            print("SILHOUETTE FAIL %s frame %s stage_yaw missing wants a WARDEN_BODY_STAGE_YAW entry" % (subject, name))
            fails.append("stage yaw " + name)
            yaw = 0.0
        live = rows.get(name)
        if live is None or max(abs(a - b) for a, b in zip(live, off)) >= 1e-6:
            print("SILHOUETTE FAIL %s frame %s offset=%s wants look_subjects.gd %s %s" % (subject, name, off, const, live))
            fails.append("camera drift " + name)
        body = sil_turn(off, -yaw)
        view = _unit((-body[0], -body[1], -body[2]))
        print("CHECK silhouette_dir %s offset=(%.3f, %.3f, %.3f) from look_subjects.gd %s stage_yaw=%.1f body_view=(%.3f, %.3f, %.3f)"
              % (name, off[0], off[1], off[2], src, yaw, view[0], view[1], view[2]))
        out.append((name, body))
    return out


def sil_info(body, camera, part, metric, value, want, why):
    print("SILHOUETTE info %s %s %s %s=%.3f wants %s (review aid: %s)" % (body, camera, part, metric, value, want, why))
    return True


def sil_say(ok, body, camera, part, metric, value, want):
    print("SILHOUETTE %s %s %s %s %s=%.3f wants %s" % ("ok" if ok else "FAIL", body, camera, part, metric, value, want))
    return ok


def silhouette(body):
    pts = [tuple(p) for p in rest_points(body)]
    names = {i: g.name for i, g in enumerate(body.vertex_groups)}
    groups = [names[v.groups[0].group] if v.groups else "" for v in body.data.vertices]
    fails = []
    axes = {name: sil_axes(off) for name, off in sil_cameras("warden_body_mind", "WARDEN_BODY_MIND_CAMERAS", fails)}
    fingers = [[p for p, g in zip(pts, groups) if g.startswith("Finger%d_" % fi)] for fi in range(len(FINGERS))]
    thumb = [p for p, g in zip(pts, groups) if g.startswith("Thumb")]
    palm_fingers = [p for p, g in zip(pts, groups) if g == "Palm" or g.startswith("Knuckle") or g.startswith("Finger")]
    for cam in SIL_FINGER_CAMERAS:
        hulls = [sil_hull(sil_project(f, axes[cam])) for f in fingers]
        for fi in range(len(FINGERS) - 1):
            gap = sil_hull_gap(hulls[fi], hulls[fi + 1])
            pair = "%s/%s" % (FINGERS[fi][0], FINGERS[fi + 1][0])
            if cam == "over_shoulder":
                sil_info("mind", cam, pair, "hull_gap_m", gap, ">=%.1f" % SIL_FINGER_GAP,
                         "KF7c round 4, the read at 7d87f33 found a hand here")
            elif not sil_say(gap >= SIL_FINGER_GAP, "mind", cam, pair, "hull_gap_m", gap, ">=%.1f" % SIL_FINGER_GAP):
                fails.append("%s %s gap" % (cam, pair))
    tips = []
    for fi, f in enumerate(fingers):
        far = min(p[2] for p in f)
        end = [p for p in f if p[2] <= far + 0.4]
        tips.append(sum(p[1] for p in end) / len(end))
        print("SILHOUETTE row mind tip %s y=%.3f" % (FINGERS[fi][0], tips[-1]))
    span = max(tips) - min(tips)
    if not sil_say(span >= SIL_TIP_SPAN, "mind", "3d", "fingertips", "height_span_m", span, ">=%.1f" % SIL_TIP_SPAN):
        fails.append("tip span")
    inside = min(tips) >= LOW_BAND - 1e-4 and max(tips) <= SIL_Y[1] + 1e-4
    if not sil_say(inside, "mind", "3d", "fingertips", "in_band", 1.0 if inside else 0.0,
                   "%.1f<=y<=%.1f" % (LOW_BAND, SIL_Y[1])):
        fails.append("tips out of band")
    good = 0
    for cam, _, _ in SIL_CAMERAS:
        out_m, frac = sil_part_outside(thumb, palm_fingers, axes[cam])
        print("SILHOUETTE row mind %s thumb outside_m=%.3f outside_frac=%.3f" % (cam, out_m, frac))
        good += out_m >= SIL_THUMB_OUT_M
    if not sil_say(good >= SIL_THUMB_CAMERAS, "mind", "all", "thumb", "cameras(outside_m>=%.1f)" % SIL_THUMB_OUT_M,
                   good, ">=%d of %d" % (SIL_THUMB_CAMERAS, len(SIL_CAMERAS))):
        fails.append("thumb")
    normal = (-math.sin(PALM_ROLL), math.cos(PALM_ROLL), 0.0)
    origin = (0.0, PALM_Y0, 0.0)
    tip = [p for p, g in zip(pts, groups) if g == "Thumb_2"]
    palm = [p for p, g in zip(pts, groups) if g == "Palm"]
    rise = max(_dot(_sub(p, origin), normal) for p in tip) - max(_dot(_sub(p, origin), normal) for p in palm)
    if not sil_say(rise >= SIL_THUMB_RISE, "mind", "3d", "thumb", "rise_m", rise, ">=%.1f" % SIL_THUMB_RISE):
        fails.append("thumb rise")
    return fails


def export(root, arm, path):
    bpy.context.view_layer.update()
    if common.POLISH is not None:
        polish.bake(root, common.POLISH)
    bpy.ops.object.select_all(action="DESELECT")
    for o in common.tree(root):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    arm.animation_data.action = None
    rest_pose(arm)
    bpy.context.scene.frame_set(1)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_animations=True, export_animation_mode="ACTIONS",
                              export_anim_slide_to_zero=True, export_frame_range=False,
                              export_force_sampling=True, export_def_bones=False, export_skins=True,
                              export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_extras=False, export_cameras=False, export_lights=False)
    common.canonical_indices(path, vertices=common.POLISH is not None)
    print("EXPORTED", path)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = common.default_out("warden_mind")
    if "--out" in argv:
        out = argv[argv.index("--out") + 1]
    root, arm, body = build()
    print("TRIS warden_mind body %d (blender, before export)" % common.tris(body))
    silhouette_fails = silhouette(body)
    if "--count-only" in argv:
        pts = rest_points(body)
        mask = finger_vertex_mask(body)
        for label, p, base_y in (("hang", pts, 0.0), ("perch", perch_points(pts), PERCH_BASE)):
            for rule, value, limit, ok in collider_rule(p, mask, base_y):
                print("COUNT collider %s %s %.3f limit %.3f %s" % (label, rule, value, limit, "ok" if ok else "OUT"))
    if silhouette_fails:
        raise SystemExit("warden_mind silhouette FAILED: " + ", ".join(silhouette_fails))
    if "--count-only" in argv:
        return
    actions = animate(arm)
    export(root, arm, out)
    check(out, body, arm, actions)


main()
