"""Overtime yard props for world one (overtime.gd): bell, salvage pot, and sluice wheel.

blender --background --python tools/blender/overtime_props.py -- [--out-dir DIR] [--preview DIR] [--only NAME]

Exports to sketches/core-loop/assets/models/world_one/:
1. overtime_bell.glb: base centre (0, 0, 0), Godot +Y up, height ~4.8 m.
   Flared bolted iron plinth (~1.3 m wide), arched steel stanchion with gusset fins,
   curved forged gooseneck bracket arm, flared burnished brass yard bell dome at y~3.6 m
   with cast clapper and bronze collar rings.
   Slots (2 draws): ot_iron (r=0.68 m=0.55), ot_brass (r=0.32 m=0.84).

2. overtime_pot.glb: base centre (0, 0, 0), Godot +Y up, height ~4.3 m.
   Bolted iron tripod stand with cross-bracing, riveted cradle ring, stout riveted
   brass-and-canvas salvage pot/hopper basket at y~3.4 m (outer radius ~0.8 m,
   proportioned to scale cleanly 1.0x -> 2.35x as rings stack).
   Slots (2 draws): ot_brass (r=0.32 m=0.84), ot_canvas_iron (r=0.48 m=0.22).

3. overtime_sluice_wheel.glb: base centre (0, 0, 0), Godot +Y up, height ~4.2 m.
   Bolted iron pedestal stand, cast valve gearbox housing at y~3.0 m, 6-spoke
   hazard-red/oxide cast-iron sluice handwheel facing Godot +Z (Blender -Y),
   outer radius ~1.25 m, central brass hub cap.
   Slots (2 draws): ot_metal (r=0.34 m=0.82), ot_oxide (r=0.48 m=0.22).
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import subprocess
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
import grapple_rigs as gr
import polish
from grapple_rigs import X, Y, Z, Rig, basis, frame

OUT_DIR = os.path.join(common.MODELS, "world_one")
CAP = {"tris": 4000, "verts": 8000, "draws": 2}

common.SLOTS.setdefault("ot_iron", {"vc": True, "rough": 0.68, "metal": 0.55})
common.SLOTS.setdefault("ot_brass", {"vc": True, "rough": 0.32, "metal": 0.84})
common.SLOTS.setdefault("ot_canvas_iron", {"vc": True, "rough": 0.48, "metal": 0.22})
common.SLOTS.setdefault("ot_metal", {"vc": True, "rough": 0.34, "metal": 0.82})
common.SLOTS.setdefault("ot_oxide", {"vc": True, "rough": 0.48, "metal": 0.22})

IRON_DARK = common.mix("charcoal", gr.STEEL, 0.16)
IRON = common.mix("charcoal", gr.STEEL, 0.30)
IRON_EDGE = common.mix("charcoal", gr.STEEL, 0.50)
STEEL = common.mix(gr.STEEL, "bone", 0.14)

BRASS = common.mix("brass", "amber", 0.16)
BRASS_BRIGHT = common.mix("brass", "bone", 0.26)
BRONZE = common.mix("copper", "brass", 0.42)
BRONZE_DARK = common.mix("copper", "charcoal", 0.34)

CANVAS = common.mix("sandstone", "bone", 0.40)
CANVAS_MID = common.mix("sandstone", "oxide", 0.18)
CANVAS_DARK = common.mix("sandstone", "charcoal", 0.28)

OXIDE_RED = common.mix("hazard", "oxide", 0.42)
OXIDE_DARK = common.mix("oxide", "charcoal", 0.34)
OXIDE_TRIM = common.mix("hazard", "oxide", 0.18)


class Kit(Rig):
    @contextlib.contextmanager
    def using(self, slot):
        prev, self.slot = self.slot, slot
        try:
            yield
        finally:
            self.slot = prev


def bolt(k, at, normal, r=0.04, h=0.045, sides=6, color=IRON_EDGE):
    n = Vector(normal).normalized()
    p = Vector(at)
    k.cyl(p - n * (h * 0.35), p + n * h, r, sides, color)


def rivet_ring(k, center, axis, radius, count, r=0.032, h=0.032, start=0.0, color=BRASS_BRIGHT):
    a = Vector(axis).normalized()
    u = a.orthogonal().normalized()
    w = a.cross(u)
    c = Vector(center)
    for i in range(count):
        ang = start + i * math.tau / count
        n = math.cos(ang) * u + math.sin(ang) * w
        bolt(k, c + n * radius, n, r=r, h=h, sides=6, color=color)


def face_bolts(k, center, normal, radius, count, r=0.036, h=0.038, start=0.0, color=IRON_EDGE):
    n = Vector(normal).normalized()
    u = n.orthogonal().normalized()
    w = n.cross(u)
    c = Vector(center)
    for i in range(count):
        ang = start + i * math.tau / count
        d = math.cos(ang) * u + math.sin(ang) * w
        bolt(k, c + d * radius, n, r=r, h=h, sides=6, color=color)


def build_bell(k):
    """Overtime yard bell: plinth at (0,0,0) ~1.36 m wide, rear canted stanchion, curved
    gooseneck arm, hollow flared brass yard bell hanging over (0, 0) at z~3.56, total ~4.80 m."""
    # --- Flared bolted iron plinth (centered on 0, 0, 0) ---
    with k.using("ot_iron"):
        # Base octagonal slab (width ~1.36 m).
        k.lathe(frame((0, 0, 0.0), Z), [
            (0.0, 0.68), (0.14, 0.68), (0.20, 0.62), (0.48, 0.48), (0.58, 0.44)
        ], 8, [IRON_DARK, IRON_DARK, IRON, IRON])
        # Heavy forged gusset buttresses anchoring the plinth.
        for ang_deg in (0, 90, 180, 270):
            a = math.radians(ang_deg)
            rad = Vector((math.cos(a), math.sin(a), 0.0))
            tg = Vector((-math.sin(a), math.cos(a), 0.0))
            m = basis((0, 0, 0), rad, Z, tg)
            k.prism([(0.20, 0.14), (0.64, 0.14), (0.64, 0.24), (0.34, 0.66), (0.20, 0.66)],
                    0.13, m, IRON_DARK)
        # Rear heel shoe supporting the stanchion base cleanly on the ground.
        k.box((0.0, 0.56, 0.11), (0.58, 0.54, 0.22), IRON_DARK)
        # Bolted plinth cap collar.
        k.lathe(frame((0, 0, 0.56), Z), [(0.0, 0.46), (0.12, 0.46)], 8, IRON_EDGE)
        # 8 anchor bolts around the plinth deck.
        face_bolts(k, (0, 0, 0.14), Z, 0.57, 8, r=0.042, h=0.055, start=math.pi / 8, color=IRON_EDGE)
        # Rear stanchion spine sweeping gently back so the 0.76 m bell clears it cleanly.
        spine = [
            Vector((0.0, 0.30, 0.56)),
            Vector((0.0, 0.54, 1.00)),
            Vector((0.0, 0.76, 1.50)),
            Vector((0.0, 0.94, 2.05)),
            Vector((0.0, 1.05, 2.60)),
            Vector((0.0, 1.09, 3.16)),
            Vector((0.0, 1.04, 3.72)),
            Vector((0.0, 0.87, 4.18)),
            Vector((0.0, 0.62, 4.48)),
            Vector((0.0, 0.32, 4.58)),
            Vector((0.0, 0.0, 4.46)),
        ]
        radii = [0.22, 0.195, 0.175, 0.16, 0.15, 0.145, 0.14, 0.13, 0.12, 0.11, 0.10]
        k.sweep(spine, radii, 8, IRON, up=X)
        # Side gusset plates stiffening the knee where the gooseneck starts.
        m_side = basis((0, 0, 0), Y, Z, X)
        k.prism([(0.20, 0.58), (0.72, 0.58), (0.86, 1.48), (0.54, 1.56), (0.16, 0.90)],
                0.28, m_side, IRON_DARK)
        # Lower diagonal brace strut tying the rear plinth heel into the curving spine.
        k.beam((0.0, 0.74, 0.22), (0.0, 1.04, 2.15), 0.13, 0.16, IRON_DARK, up=X)
        # Upper gooseneck curved support brace tucked cleanly above the bell crown.
        k.beam((0.0, 0.98, 3.84), (0.0, 0.24, 4.50), 0.10, 0.12, IRON_DARK, up=X)
        # Forged bell hanger yoke & clevis pin at the tip of the gooseneck.
        k.box((0.0, 0.0, 4.34), (0.28, 0.26, 0.22), IRON_DARK)
        k.cyl((-0.18, 0.0, 4.30), (0.18, 0.0, 4.30), 0.06, 6, IRON_EDGE)
        # Interior clapper rod.
        k.cyl((0.0, 0.0, 4.02), (0.0, 0.0, 2.94), 0.036, 6, IRON_DARK)

    # --- Brass collar rings, rivets, gooseneck trim & flared yard bell ---
    with k.using("ot_brass"):
        # Stanchion collar bands along the spine (matching overtime.gd bell-ring readability).
        for p_idx, r_band, h_band in ((2, 0.22, 0.11), (4, 0.20, 0.11), (6, 0.185, 0.10)):
            p = spine[p_idx]
            tangent = (spine[p_idx + 1] - spine[p_idx - 1]).normalized()
            k.lathe(frame(p - tangent * (h_band * 0.5), tangent),
                    [(0.0, r_band), (h_band, r_band)], 10, BRONZE)
        # Riveted bronze cap boss at the peak of the gooseneck (~4.78 m total height).
        k.lathe(frame((0.0, 0.34, 4.62), Z),
                [(0.0, 0.12), (0.06, 0.125), (0.12, 0.095), (0.16, 0.045)], 8, BRASS_BRIGHT)
        # Bronze plinth rim ring & rivets.
        k.lathe(frame((0, 0, 0.58), Z), [(0.0, 0.49), (0.07, 0.49)], 8, BRONZE)
        rivet_ring(k, (0, 0, 0.615), Z, 0.49, 8, r=0.028, h=0.028, start=math.pi / 8, color=BRASS_BRIGHT)
        # Hollow flared brass yard bell (lip r=0.76 at z=2.96, waist r=0.46 at z=3.56, crown z=4.18).
        bell_loop = [
            # Outer wall bottom-to-top
            (2.96, 0.76),
            (3.04, 0.74),
            (3.18, 0.62),
            (3.40, 0.50),
            (3.66, 0.45),
            (3.92, 0.42),
            (4.09, 0.34),
            (4.18, 0.18),
            # Inner ceiling & wall top-to-bottom (real hollow thickness)
            (4.06, 0.15),
            (3.98, 0.28),
            (3.84, 0.34),
            (3.56, 0.38),
            (3.26, 0.49),
            (3.04, 0.64),
            (2.96, 0.68),
        ]
        bell_cols = [
            BRONZE, BRASS_BRIGHT, BRASS, BRASS, BRONZE, BRASS, BRONZE, BRONZE_DARK,
            BRONZE_DARK, BRONZE_DARK, BRONZE_DARK, BRONZE_DARK, BRONZE, BRASS, BRONZE,
        ]
        k.ring_lathe(frame((0, 0, 0), Z), bell_loop, 16, bell_cols)
        # Top cap closing the bell crown cleanly.
        k.lathe(frame((0, 0, 4.06), Z), [(0.0, 0.19), (0.14, 0.19), (0.20, 0.14)], 10, BRONZE)
        # Raised soundbow & shoulder collar bands on the exterior.
        k.torus((0, 0, 3.04), Z, 0.745, 0.036, 16, 6, BRONZE)
        k.torus((0, 0, 3.74), Z, 0.455, 0.032, 16, 6, BRONZE)
        k.torus((0, 0, 4.01), Z, 0.405, 0.030, 16, 6, BRONZE)
        rivet_ring(k, (0, 0, 3.90), Z, 0.43, 8, r=0.025, h=0.025, color=BRASS_BRIGHT)
        # Cast bronze clapper ball hanging just below the bell rim.
        k.lathe(frame((0, 0, 2.74), Z),
                [(0.0, 0.045), (0.05, 0.12), (0.14, 0.135), (0.22, 0.06)], 10, BRASS_BRIGHT)


def build_pot(k):
    """Overtime salvage pot/hopper basket on bolted tripod stand: height ~4.30 m,
    pot outer radius ~0.80 m at z~3.40, proportioned to scale cleanly 1.0x -> 2.35x."""
    legs = []
    for i in range(3):
        ang = math.radians(90 + i * 120)
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        tg = Vector((-math.sin(ang), math.cos(ang), 0.0))
        foot = d * 1.00 + Vector((0, 0, 0.09))
        top = d * 0.76 + Vector((0, 0, 2.94))
        legs.append((ang, d, tg, foot, top))

    # --- Bolted tripod stand + canvas sack body (ot_canvas_iron, r=0.48 m=0.22) ---
    with k.using("ot_canvas_iron"):
        for ang, d, tg, foot, top in legs:
            # Hex foot pad bolted flat on ground.
            k.lathe(frame((foot.x, foot.y, 0.0), Z),
                    [(0.0, 0.25), (0.10, 0.25), (0.14, 0.18)], 6, IRON_DARK)
            # Chunky tapered tripod strut.
            k.beam(foot, top, 0.14, 0.16, IRON, up=tg)
            # Small outer gusset fin at the base of each leg.
            k.beam(d * 1.12 + Z * 0.10, d * 0.94 + Z * 0.62, 0.10, 0.12, IRON_DARK, up=tg)
            # Upper lug bracket clasping the cradle ring, aligned radially with the leg.
            k.obox((top.x, top.y, top.z - 0.02), (d, tg, Z), (0.20, 0.20, 0.28), IRON_DARK)

        # Two tiers of perimeter cross-bracing linking the 3 tripod legs.
        for z_brace, r_frac, thick in ((0.95, 0.92, 0.095), (2.00, 0.83, 0.090)):
            pts = [d * r_frac + Z * z_brace for _, d, _, _, _ in legs]
            for i in range(3):
                p0, p1 = pts[i], pts[(i + 1) % 3]
                k.beam(p0, p1, thick, thick * 1.15, IRON_DARK, up=Z)
        # Subtle lower cross-tie struts meeting at a central hub ring for rock-solid silhouette.
        for _, d, tg, _, _ in legs:
            k.beam(d * 0.90 + Z * 0.95, Z * 0.95, 0.075, 0.075, IRON, up=Z)
        k.lathe(frame((0, 0, 0.86), Z), [(0.0, 0.20), (0.18, 0.20)], 8, IRON_DARK)

        # Bulging canvas salvage pot / hopper belly (warm sandstone-canvas tones).
        sack_prof = [
            (2.96, 0.60),
            (3.06, 0.72),
            (3.26, 0.78),
            (3.52, 0.78),
            (3.78, 0.73),
            (3.98, 0.65),
        ]
        sack_cols = [CANVAS_DARK, CANVAS_MID, CANVAS, CANVAS, CANVAS_MID]
        k.lathe(frame((0, 0, 0), Z), sack_prof, 12, sack_cols)

    # --- Burnished brass cradle ring, hopper bottom, straps, rivets & rolled mouth (ot_brass) ---
    with k.using("ot_brass"):
        # Foot anchor bolts (3 per foot pad).
        for _, d, tg, foot, _ in legs:
            face_bolts(k, Vector((foot.x, foot.y, 0.10)), Z, 0.17, 3, r=0.032, h=0.04,
                       start=math.atan2(d.y, d.x), color=BRASS)
            # Brass collar cuffs where cross-braces join each leg.
            for z_c, r_c in ((0.95, 0.92), (2.00, 0.83)):
                c = d * r_c + Z * z_c
                k.lathe(frame(c - Z * 0.09, Z), [(0.0, 0.125), (0.18, 0.125)], 8, BRONZE)
        # Central hub cap on the lower cross-brace.
        k.lathe(frame((0, 0, 0.83), Z), [(0.0, 0.15), (0.04, 0.15)], 8, BRASS_BRIGHT)
        k.lathe(frame((0, 0, 1.04), Z), [(0.0, 0.15), (0.05, 0.15)], 8, BRASS_BRIGHT)

        # Riveted brass cradle ring supporting the hopper basket (outer radius ~0.82 m).
        cradle_loop = [
            (2.80, 0.68), (2.80, 0.82), (3.08, 0.82), (3.08, 0.68),
        ]
        k.ring_lathe(frame((0, 0, 0), Z), cradle_loop, 12, [BRONZE, BRASS, BRONZE, BRONZE_DARK])
        rivet_ring(k, (0, 0, 2.94), Z, 0.82, 9, r=0.030, h=0.028, color=BRASS_BRIGHT)

        # Lower conical brass hopper belly & dump cap.
        k.lathe(frame((0, 0, 0), Z), [
            (2.50, 0.14), (2.60, 0.28), (2.78, 0.56), (2.94, 0.68),
        ], 12, [BRONZE_DARK, BRONZE, BRASS])

        # Two riveted brass hoop bands cinching the canvas salvage pot.
        for z_band, r_band in ((3.36, 0.795), (3.70, 0.765)):
            k.torus((0, 0, z_band), Z, r_band, 0.036, 12, 5, BRASS)
            rivet_ring(k, (0, 0, z_band), Z, r_band + 0.032, 6, r=0.026, h=0.026, color=BRASS_BRIGHT)

        # 6 vertical riveted brass staves cradling the canvas sack.
        for i in range(6):
            a = math.radians(30 + i * 60)
            rad = Vector((math.cos(a), math.sin(a), 0.0))
            pts = [
                rad * 0.72 + Z * 3.04,
                rad * 0.80 + Z * 3.36,
                rad * 0.79 + Z * 3.60,
                rad * 0.68 + Z * 4.02,
            ]
            k.sweep(pts, 0.036, 5, BRONZE, up=rad)

        # Thick rolled brass mouth rim with recessed dark hopper interior (top at z=4.30 m).
        rim_loop = [
            (3.96, 0.62),
            (4.02, 0.72),
            (4.18, 0.80),
            (4.28, 0.79),
            (4.30, 0.73),
            (4.22, 0.64),
            (4.06, 0.58),
            (3.96, 0.54),
        ]
        rim_cols = [BRONZE, BRASS, BRASS_BRIGHT, BRASS_BRIGHT, BRASS, BRONZE, BRONZE_DARK, BRONZE_DARK]
        k.ring_lathe(frame((0, 0, 0), Z), rim_loop, 12, rim_cols)
        # Interior bottom plate closing off the mouth cleanly inside the basket.
        k.lathe(frame((0, 0, 3.88), Z), [(0.0, 0.58), (0.08, 0.58)], 12, BRONZE_DARK)
        # 3 small bail/hoist lugs aligned over the tripod legs.
        for _, d, tg, _, _ in legs:
            lug = d * 0.82 + Z * 4.20
            k.torus(lug, tg, 0.09, 0.028, 8, 4, BRASS_BRIGHT)


def build_sluice_wheel(k):
    """Overtime sluice valve wheel: bolted iron stand, gearbox at z~2.95, 6-spoke
    hazard-red/oxide handwheel facing Godot +Z (Blender -Y), outer radius 1.25 m,
    brass hub cap, total height ~4.20 m."""
    wheel_y = -0.58
    wheel_z = 2.95
    rim_R = 1.14
    rim_r = 0.11  # outer radius = 1.25 m -> top = 2.95 + 1.25 = 4.20 m exact

    # --- Bolted iron stand, gearbox housing, shaft & brass hub cap (ot_metal, r=0.34 m=0.82) ---
    with k.using("ot_metal"):
        # Stepped bolted base plate (~1.42 m x 1.24 m).
        k.box((0.0, 0.16, 0.12), (1.42, 1.24, 0.24), IRON_DARK)
        k.box((0.0, 0.16, 0.29), (1.16, 1.00, 0.10), IRON)
        # 8 anchor bolts around the base plate flange.
        for sx in (-0.55, -0.20, 0.20, 0.55):
            for sy in (-0.32, 0.64):
                bolt(k, (sx, sy, 0.24), Z, r=0.042, h=0.055, color=IRON_EDGE)
        # 4 heavy gusset buttresses bracing the pedestal column.
        for sx in (-1, 1):
            m = basis((0, 0.16, 0), X * sx, Z, Y * sx)
            k.prism([(0.20, 0.34), (0.58, 0.34), (0.58, 0.44), (0.30, 1.28), (0.20, 1.28)],
                    0.12, m, IRON_DARK)
        for sy in (-1, 1):
            m = basis((0, 0.16, 0), Y * sy, Z, -X * sy)
            k.prism([(0.20, 0.34), (0.50, 0.34), (0.50, 0.44), (0.28, 1.22), (0.20, 1.22)],
                    0.12, m, IRON_DARK)
        # Heavy flanged sluice pedestal column.
        k.lathe(frame((0.0, 0.16, 0.34), Z), [
            (0.0, 0.32), (0.22, 0.29), (0.95, 0.24), (1.02, 0.34), (1.18, 0.34),
            (1.24, 0.24), (1.92, 0.23), (2.00, 0.36), (2.14, 0.36),
        ], 10, [IRON_DARK, IRON, IRON, IRON_EDGE, IRON_EDGE, IRON, IRON, IRON_EDGE])
        rivet_ring(k, (0.0, 0.16, 1.44), Z, 0.34, 8, r=0.026, h=0.026, color=BRASS)
        rivet_ring(k, (0.0, 0.16, 2.41), Z, 0.36, 8, r=0.028, h=0.028, color=BRASS)

        # Heavy cast valve gearbox housing centered at (0, 0.16, 2.95).
        k.box((0.0, 0.16, wheel_z), (0.98, 0.72, 0.94), IRON)
        # Side bearing bosses.
        for sx in (-1, 1):
            k.cyl((sx * 0.49, 0.16, wheel_z), (sx * 0.58, 0.16, wheel_z), 0.24, 10, IRON_DARK)
            face_bolts(k, (sx * 0.58, 0.16, wheel_z), X * sx, 0.16, 4, r=0.028, h=0.032,
                       start=math.pi / 4, color=BRASS)
        # Rear bolted inspection plate (+Y side).
        k.box((0.0, 0.54, wheel_z), (0.70, 0.08, 0.66), IRON_DARK)
        for sx in (-0.27, 0.27):
            for sz in (-0.25, 0.25):
                bolt(k, (sx, 0.58, wheel_z + sz), Y, r=0.032, h=0.038, color=BRASS)
        # Top chamfered lid & brass breather cap.
        k.box((0.0, 0.16, wheel_z + 0.51), (0.84, 0.58, 0.10), IRON_DARK)
        k.lathe(frame((0.0, 0.16, wheel_z + 0.56), Z),
                [(0.0, 0.12), (0.08, 0.12), (0.14, 0.07)], 8, BRASS_BRIGHT)

        # Front stuffing-box gland flange & steel output shaft extending to the handwheel.
        k.lathe(frame((0.0, -0.20, wheel_z), -Y),
                [(0.0, 0.28), (0.09, 0.28), (0.12, 0.19), (0.20, 0.19)], 10, BRONZE)
        face_bolts(k, (0.0, -0.29, wheel_z), -Y, 0.22, 6, r=0.028, h=0.035, color=BRASS_BRIGHT)
        k.cyl((0.0, -0.26, wheel_z), (0.0, wheel_y - 0.02, wheel_z), 0.11, 10, STEEL)

        # Central burnished brass hub cap facing Godot +Z (Blender -Y).
        k.lathe(frame((0.0, wheel_y - 0.02, wheel_z), -Y), [
            (0.0, 0.24), (0.08, 0.24), (0.13, 0.21), (0.20, 0.15), (0.23, 0.09),
        ], 12, [BRONZE, BRASS, BRASS_BRIGHT, BRASS_BRIGHT])
        face_bolts(k, (0.0, wheel_y - 0.10, wheel_z), -Y, 0.175, 6, r=0.024, h=0.034, color=BRONZE_DARK)
        # Spinner handle brass collar & shaft on the 210° spoke end.
        gh_ang = math.radians(210)
        g = Vector((math.cos(gh_ang) * rim_R, wheel_y - 0.08, wheel_z + math.sin(gh_ang) * rim_R))
        k.lathe(frame(g, -Y), [(0.0, 0.065), (0.08, 0.065), (0.28, 0.078), (0.34, 0.055)], 8, BRASS_BRIGHT)

    # --- 6-spoke hazard-red/oxide cast-iron handwheel & trim collars (ot_oxide, r=0.48 m=0.22) ---
    with k.using("ot_oxide"):
        # Hazard-oxide warning bands on the stand column & gearbox face bezel.
        k.lathe(frame((0.0, 0.16, 0.78), Z), [(0.0, 0.295), (0.16, 0.295)], 10, OXIDE_RED)
        k.lathe(frame((0.0, 0.16, 1.98), Z), [(0.0, 0.255), (0.16, 0.255)], 10, OXIDE_RED)
        k.box((0.0, -0.20, wheel_z), (0.84, 0.06, 0.80), OXIDE_DARK)

        # Chunky 6-spoke cast-iron sluice handwheel (facing Blender -Y / Godot +Z).
        k.torus((0.0, wheel_y, wheel_z), Y, rim_R, rim_r, 24, 8, OXIDE_RED)
        # Central oxide hub sleeve.
        k.lathe(frame((0.0, wheel_y + 0.09, wheel_z), -Y), [(0.0, 0.28), (0.18, 0.28)], 12, OXIDE_DARK)
        # 6 tapered spoked arms with raised grip lugs on the outer rim.
        for i in range(6):
            a = math.radians(30 + i * 60)
            d = Vector((math.cos(a), 0.0, math.sin(a)))
            side = Vector((-math.sin(a), 0.0, math.cos(a)))
            p0 = Vector((0.0, wheel_y, wheel_z)) + d * 0.23
            p1 = Vector((0.0, wheel_y, wheel_z)) + d * (rim_R - 0.04)
            k.beam(p0, p1, 0.115, 0.095, OXIDE_RED, up=side)
            # Subtle cast-iron lug knuckle where each spoke hits the rim.
            k.obox(Vector((0.0, wheel_y, wheel_z)) + d * (rim_R + 0.015),
                   (d, side, Y), (0.20, 0.14, 0.20), OXIDE_DARK)


SPECS = {
    "bell": ("overtime_bell", "OvertimeBell", "Bell", build_bell,
             dict(bevel=0.025, bevel_min=0.22, detail=1), (0.0, 0.25, 2.35), 9.6),
    "pot": ("overtime_pot", "OvertimePot", "Pot", build_pot,
            dict(bevel=0.022, bevel_min=0.35, detail=1), (0.0, 0.0, 2.15), 8.6),
    "wheel": ("overtime_sluice_wheel", "OvertimeSluiceWheel", "Wheel", build_sluice_wheel,
              dict(bevel=0.025, bevel_min=0.22, detail=1), (0.0, -0.1, 2.15), 8.8),
}


def build_one(key, out_dir):
    name, root_name, mesh_name, fn, opts, _target, _dist = SPECS[key]
    common.reset()
    polish.enable(**opts)
    k = Kit(mesh_name, "ot_iron" if key == "bell" else ("ot_brass" if key == "pot" else "ot_metal"))
    fn(k)
    bmesh.ops.recalc_face_normals(k.bm, faces=k.bm.faces[:])
    root = common.empty(root_name)
    obj = k.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    path = os.path.join(out_dir, name + ".glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    lo, hi = [9e9] * 3, [-9e9] * 3
    import struct
    data = open(path, "rb").read()
    g = json.loads(data[20:20 + struct.unpack("<I", data[12:16])[0]])
    for mesh in g["meshes"]:
        for p in mesh["primitives"]:
            acc = g["accessors"][p["attributes"]["POSITION"]]
            lo = [min(a, b) for a, b in zip(lo, acc["min"])]
            hi = [max(a, b) for a, b in zip(hi, acc["max"])]
    m.update({
        "file": os.path.basename(path),
        "sha256": hashlib.sha256(data).hexdigest(),
        "closed": closed,
        "bounds_min": [round(v, 4) for v in lo],
        "bounds_max": [round(v, 4) for v in hi],
    })
    print("OVERTIME_EXPORT", name, json.dumps(m, sort_keys=True))
    return root, closed and all(m[c] <= CAP[c] for c in ("tris", "verts", "draws"))


def preview(root, name, outdir, target, dist):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 20
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("preview")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "ice", 0.52))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, 0.0))
    bpy.context.active_object.data.materials.append(common._flat("ground", "sandstone"))
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.6
    sun_obj = bpy.data.objects.new("sun", sun)
    sun_obj.rotation_euler = (math.radians(48), math.radians(10), math.radians(-38))
    scene.collection.objects.link(sun_obj)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.angle_y = math.radians(34)
    cam.data.sensor_fit = "VERTICAL"
    scene.render.resolution_x, scene.render.resolution_y = 512, 640
    os.makedirs(outdir, exist_ok=True)
    paths = []
    t = Vector(target)
    for yaw in (0, 65, 165, 270):
        a = math.radians(yaw)
        cam.location = t + Vector((math.sin(a) * dist, -math.cos(a) * dist, dist * 0.28))
        common._look(cam, t)
        path = os.path.join(outdir, "%s_%03d.png" % (name, yaw))
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        paths.append(path)
    sheet = os.path.join(outdir, "%s_sheet.png" % name)
    subprocess.run(["montage", *paths, "-tile", "4x", "-geometry", "+4+4", "-background", "#242a28", sheet], check=True)
    print("SHEET", sheet)
    return sheet


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=OUT_DIR)
    ap.add_argument("--preview")
    ap.add_argument("--only", choices=tuple(SPECS))
    args = ap.parse_args(argv)
    ok = True
    sheets = []
    for key in ([args.only] if args.only else list(SPECS)):
        root, good = build_one(key, args.out_dir)
        ok = ok and good
        if args.preview:
            name, _, _, _, _, target, dist = SPECS[key]
            sheets.append(preview(root, name, args.preview, target, dist))
    if args.preview and len(sheets) > 1:
        combined = os.path.join(args.preview, "overtime_all_sheet.png")
        subprocess.run(["montage", *sheets, "-tile", "1x", "-geometry", "+0+6", "-background", "#242a28", combined],
                       check=True)
        print("COMBINED_SHEET", combined)
    if not ok:
        raise SystemExit("overtime_props: a file is over its class cap or open")


if __name__ == "__main__":
    main()
