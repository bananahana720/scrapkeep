"""Pilot outrigger heads: Rivet's ratchet wheel and Patch's cable spool, the bolted salvage heads that ride
the pilots' outrigger arms (src/presentation/pilot_signature_outriggers.gd).

Both heads put their origin at the hub centre with the wheel axis on Godot +Z (Blender -Y), the face
toward the chase camera, Godot +Y (Blender +Z) up. One vertex-coloured metal slot carries iron and brass;
the ratchet's second slot is satin paint (ember fins, verdigris cap), the spool's is the cyan cable glow.

blender --background --python tools/blender/pilot_outrigger_heads.py -- \
    --out-dir assets/models/world_one [--render /tmp/pilot_heads]
"""
import argparse
import contextlib
import hashlib
import json
import math
import os
import sys

import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
import polish
from mathutils import Vector
import grapple_rigs as gr
from grapple_rigs import X, Y, Z, Rig, basis, frame

METAL, SATIN, GLOW = "outrigger_metal", "outrigger_satin", "outrigger_glow"
common.SLOTS.setdefault(METAL, {"vc": True, "rough": 0.42, "metal": 0.72})
common.SLOTS.setdefault(SATIN, {"vc": True, "rough": 0.5, "metal": 0.2})
common.SLOTS.setdefault(GLOW, {"color": "%02x%02x%02x" % tuple(round(c * 255) for c in common.mix("mint", "petrol", 0.12)),
                               "emit": 0.6, "rough": 0.3, "metal": 0.1})

CAP = {"tris": 4000, "verts": 8000, "draws": 2}
POLISH = {"detail": 1, "bevel": 0.008, "sharp_angle": 20.0, "ao_strength": 0.5, "ao_reach": 0.25, "edge": 0.35}
OUT_DIR = os.path.join(common.MODELS, "world_one")

IRON = common.mix("charcoal", gr.STEEL, 0.55)
IRON_DARK = common.mix("charcoal", gr.STEEL, 0.32)
SOCKET = common.mix("charcoal", "petrol", 0.15)
BRASS = common.mix("brass", "copper", 0.12)
BRASS_DARK = common.mix("brass", "copper", 0.55)
EMBER = common.mix("amber", "oxide", 0.3)
VERDIGRIS = common.mix("petrol", "mint", 0.45)
APRICOT = common.mix("amber", "bone", 0.35)

FWD = Vector((0.0, -1.0, 0.0))
AXIS = frame((0, 0, 0), FWD)


def at(r, a, y):
    """A point r out at angle a (0 = right, 90 deg = up) and y toward the camera."""
    return Vector((r * math.cos(a), -y, r * math.sin(a)))


def radial(a):
    return Vector((math.cos(a), 0.0, math.sin(a)))


@contextlib.contextmanager
def slot(rig, name):
    prev, rig.slot = rig.slot, name
    try:
        yield
    finally:
        rig.slot = prev


def hex_bolt(rig, c, r=0.011, h=0.011, head=IRON, n=FWD):
    """A hex head proud of a dark counterbore ring; both too thin for polish to bevel."""
    rig.cyl(c - n * 0.006, c + n * 0.0015, r * 1.55, 6, SOCKET)
    rig.cyl(c, c + n * h, r, 6, head)


class Ratchet:
    """Rivet: dark iron scalloped housing, brushed brass drum, six pitched ember turbine fins,
    verdigris core cap, recessed hex bolts in every scallop and round the drum face."""
    NAME, ROOT, MESH, SLOT2 = "pilot_ratchet_wheel", "PilotRatchetWheel", "RatchetWheel", SATIN
    OUTER_R, DEPTH = 0.38, 0.24
    LOBES, FINS, PITCH = 8, 6, math.radians(35)

    @classmethod
    def build(cls, rig):
        loop = [(-0.10, 0.285), (-0.10, 0.325), (-0.08, 0.338), (0.08, 0.338), (0.10, 0.325), (0.10, 0.285)]
        rig.ring_lathe(AXIS, loop, 16, IRON)
        for k in range(cls.LOBES):
            a = (k + 0.5) * math.tau / cls.LOBES
            rig.lathe(frame(at(0.335, a, 0), FWD), [(-0.105, 0.036), (-0.092, 0.046), (0.092, 0.046),
                                                      (0.105, 0.036)], 6, IRON, roll=a)
            hex_bolt(rig, at(0.335, a, 0.105), r=0.012)
            rig.cyl(at(0.31, a + math.pi / cls.LOBES, 0.098), at(0.31, a + math.pi / cls.LOBES, 0.106),
                    0.008, 6, BRASS_DARK)
        rig.lathe(AXIS, [(-0.112, 0.09), (-0.112, 0.20), (-0.10, 0.29), (-0.085, 0.29)], 16, IRON_DARK)
        rig.lathe(AXIS, [(-0.085, 0.155), (-0.02, 0.155), (-0.012, 0.162), (0.012, 0.162), (0.02, 0.155),
                         (0.058, 0.155), (0.075, 0.14), (0.075, 0.105), (0.084, 0.098)], 16,
                  [BRASS, BRASS_DARK, BRASS_DARK, BRASS_DARK, BRASS, BRASS, BRASS, BRASS])
        for k in range(6):
            hex_bolt(rig, at(0.122, k * math.tau / 6 + math.pi / 6, 0.075), r=0.0095, head=IRON_DARK)
        with slot(rig, SATIN):
            rig.lathe(AXIS, [(0.07, 0.098), (0.094, 0.098), (0.108, 0.082), (0.117, 0.05)], 12, VERDIGRIS)
            for k in range(cls.FINS):
                a = k * math.tau / cls.FINS + math.pi / 2
                d = radial(a)
                t = Vector((-math.sin(a), 0.0, math.cos(a)))
                w = (FWD * math.cos(cls.PITCH) + t * math.sin(cls.PITCH)).normalized()
                n = d.cross(w).normalized()
                blade = [(0.14, -0.07), (0.30, -0.085), (0.30, 0.07), (0.25, 0.088), (0.14, 0.068)]
                rig.prism(blade, 0.022, basis((0, 0, 0), d, w, n), EMBER)
                rig.obox(d * 0.225 + w * 0.0 + n * 0.012, (d, w, n), (0.11, 0.022, 0.006), BRASS_DARK)


class Spool:
    """Patch: dark iron flanged cheeks, glowing cyan cable wound in the recessed barrel channel, a brass
    locking pawl on the front ratchet, three apricot cable guide lugs bridging the cheeks."""
    NAME, ROOT, MESH, SLOT2 = "pilot_spool_drum", "PilotSpoolDrum", "SpoolDrum", GLOW
    OUTER_R, DEPTH = 0.36, 0.26
    RIBS, LUGS = 6, (90, 210, 330)

    @classmethod
    def front_cheek(cls, rig):
        """Rim, hub and six spokes: the windows between them show the glowing windings."""
        rim = [(0.065, 0.29), (0.065, 0.335), (0.075, 0.352), (0.095, 0.352), (0.105, 0.335), (0.105, 0.30),
               (0.095, 0.285), (0.075, 0.285)]
        rig.ring_lathe(AXIS, rim, 16, IRON)
        rig.lathe(AXIS, [(0.065, 0.175), (0.095, 0.175), (0.105, 0.16), (0.105, 0.115), (0.118, 0.105)], 16,
                  IRON)
        for k in range(cls.RIBS):
            a = k * math.tau / cls.RIBS + math.pi / 2
            d = radial(a)
            rig.obox(at(0.232, a, 0.088), (d, FWD, d.cross(FWD)), (0.15, 0.036, 0.046), IRON_DARK)
            rig.obox(at(0.232, a, 0.108), (d, FWD, d.cross(FWD)), (0.12, 0.008, 0.022), IRON)
            hex_bolt(rig, at(0.318, a + math.pi / cls.RIBS, 0.105), r=0.0105)

    @classmethod
    def back_cheek(cls, rig):
        prof = [(0.065, 0.30), (0.075, 0.352), (0.095, 0.352), (0.105, 0.33), (0.105, 0.19)]
        rig.lathe(frame((0, 0, 0), -FWD), prof, 16, IRON)
        for k in range(cls.RIBS):
            a = k * math.tau / cls.RIBS + math.pi / 2
            d = radial(a)
            rig.obox(at(0.215, a, -0.111), (d, FWD, d.cross(FWD)), (0.19, 0.014, 0.028), IRON_DARK)
        rig.lathe(frame((0, 0, 0), -FWD), [(0.10, 0.115), (0.112, 0.115), (0.118, 0.105)], 8, IRON_DARK)
        rig.lathe(frame((0, 0, 0), -FWD), [(0.112, 0.05), (0.124, 0.05), (0.13, 0.03)], 8, BRASS_DARK)

    @classmethod
    def build(cls, rig):
        cls.front_cheek(rig)
        cls.back_cheek(rig)
        rig.lathe(AXIS, [(-0.08, 0.10), (-0.07, 0.16), (0.07, 0.16), (0.08, 0.10)], 12, IRON_DARK)
        rig.gear(frame((0, -0.118, 0), FWD), 0.082, 0.104, 12, 0.014, BRASS_DARK)
        rig.lathe(AXIS, [(0.124, 0.062), (0.128, 0.05), (0.13, 0.022)], 12, BRASS)
        cls.pawl(rig)
        for deg in cls.LUGS:
            cls.lug(rig, math.radians(deg))
        with slot(rig, GLOW), rig.part.region(bevel=0.0):
            rig.lathe(AXIS, [(-0.068, 0.17), (-0.068, 0.238), (0.05, 0.238), (0.06, 0.234), (0.068, 0.224),
                             (0.062, 0.214), (0.068, 0.204), (0.062, 0.194), (0.068, 0.184), (0.06, 0.174),
                             (0.06, 0.17)], 12, "mint")
            turns, per = 3.6, 12
            wire, coil_r, y0, y1 = 0.0165, 0.245, -0.05, 0.05
            pts = []
            for i in range(int(turns * per) + 1):
                ang = math.tau * i / per + math.pi / 2
                pts.append(at(coil_r, ang, y0 + (y1 - y0) * i / (turns * per)))
            rig.sweep(pts, wire, 6, "mint", up=FWD)

    @staticmethod
    def pawl(rig):
        pivot = Vector((0.17 * math.cos(math.radians(32)), 0.17 * math.sin(math.radians(32))))
        tip = Vector((0.097 * math.cos(math.radians(74)), 0.097 * math.sin(math.radians(74))))
        d = (tip - pivot).normalized()
        p = Vector((-d.y, d.x))
        outline = [pivot - d * 0.04 - p * 0.028, tip - p * 0.01 - d * 0.006, tip + d * 0.008,
                   tip + p * 0.02 - d * 0.02, pivot - d * 0.04 + p * 0.028]
        rig.prism([tuple(v) for v in outline], 0.024, basis((0, -0.116, 0), X, Z, FWD), BRASS)
        c = at(0.17, math.radians(32), 0.104)
        rig.cyl(c, c + FWD * 0.02, 0.017, 8, BRASS_DARK)
        hex_bolt(rig, c + FWD * 0.02, r=0.008, h=0.004, head=IRON_DARK)

    @staticmethod
    def lug(rig, a):
        d = radial(a)
        t = Vector((-math.sin(a), 0.0, math.cos(a)))
        rig.obox(d * 0.318, (d, FWD, t), (0.05, 0.15, 0.062), APRICOT)
        rig.obox(d * 0.318 + FWD * 0.112, (d, FWD, t), (0.07, 0.016, 0.07), APRICOT)
        rig.cyl(d * 0.282 + FWD * 0.06, d * 0.282 - FWD * 0.06, 0.013, 6, IRON)
        for s in (-1, 1):
            hex_bolt(rig, d * 0.32 + t * s * 0.022 + FWD * 0.12, r=0.0075, h=0.006, head=IRON_DARK)


HEADS = (Ratchet, Spool)


def build(head, out_dir, render):
    common.reset()
    polish.enable(**POLISH)
    rig = Rig(head.MESH, METAL)
    head.build(rig)
    bmesh.ops.recalc_face_normals(rig.bm, faces=rig.bm.faces[:])
    root = common.empty(head.ROOT)
    obj = rig.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    reach = max(Vector((v.co.x, 0.0, v.co.z)).length for v in obj.data.vertices)
    depth = max(v.co.y for v in obj.data.vertices) - min(v.co.y for v in obj.data.vertices)
    path = os.path.join(out_dir, head.NAME + ".glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    m.update({"file": os.path.basename(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest(),
              "closed": closed, "outer_r": round(reach, 4), "depth": round(depth, 4)})
    print("OUTRIGGER_HEAD_EXPORT", head.NAME, json.dumps(m, sort_keys=True))
    fits = reach <= head.OUTER_R + 1e-3 and depth <= head.DEPTH + 1e-3
    ok = closed and fits and all(m[k] <= CAP[k] for k in CAP)
    if render:
        views = [("front", 1.7, math.radians(12), 30.0, (420, 420)),
                 ("iso", 1.7, math.radians(32), 30.0, (420, 420))]
        common.render_turntable(root, head.NAME, render, views, ground_z=-0.42, target=(0, 0, 0),
                                yaws=(0, 35, 90, 180))
    return ok


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=OUT_DIR)
    ap.add_argument("--render", default=None)
    args = ap.parse_args(argv)
    ok = True
    for head in HEADS:
        ok = build(head, args.out_dir, args.render) and ok
    if not ok:
        raise SystemExit("pilot_outrigger_heads: a head is over the detail class, open, or outside its size")


if __name__ == "__main__":
    main()
