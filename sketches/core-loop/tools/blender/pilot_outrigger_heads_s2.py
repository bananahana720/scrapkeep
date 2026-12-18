"""Sprint 2 pilot outrigger heads: Kest's pinion wing, Tally's semaphore flag, and Cannon's mirror fin.
Matches pilot_outrigger_heads.py origin/axis/slot conventions: origin at hub centre, wheel axis on Godot +Z
(Blender -Y) facing the chase camera, Godot +Y (Blender +Z) up, <=2 draws, `detail` class cap
(4000 tris / 8000 verts / 2 draws), closed manifold, zero lights/cameras/extras/`-col`.

blender --background --python tools/blender/pilot_outrigger_heads_s2.py -- \
    --out-dir assets/models/world_one [--render /tmp/modeler/pilot_s2]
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
common.SLOTS.setdefault(GLOW, {"color": "7ef0bd", "emit": 0.72, "rough": 0.24, "metal": 0.12})

CAP = {"tris": 4000, "verts": 8000, "draws": 2}
POLISH = {"detail": 1, "bevel": 0.008, "sharp_angle": 24.0, "ao_strength": 0.48, "ao_reach": 0.25, "edge": 0.30}
OUT_DIR = os.path.join(common.MODELS, "world_one")

IRON = common.mix("charcoal", gr.STEEL, 0.50)
IRON_DARK = common.mix("charcoal", gr.STEEL, 0.28)
SOCKET = common.mix("charcoal", "petrol", 0.16)
BRASS = common.mix("brass", "copper", 0.12)
BRASS_DARK = common.mix("brass", "copper", 0.50)
COPPER = "copper"
BONE = "bone"
EMBER = common.mix("amber", "oxide", 0.28)
OXIDE = "oxide"
MINT = common.mix("mint", "ice", 0.14)
HAZARD = "hazard"

FWD = Vector((0.0, -1.0, 0.0))
AXIS = frame((0, 0, 0), FWD)


def at(r, a, y):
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


def hex_bolt(rig, c, r=0.011, h=0.011, head=BRASS, n=FWD):
    rig.cyl(c - n * 0.006, c + n * 0.0015, r * 1.5, 6, SOCKET)
    rig.cyl(c, c + n * h, r, 6, head)


class PinionWing:
    """Kest: swept 3-feather mechanical wing-fan assembly, dark iron riveted hub collar, brass pivot bolt,
    three layered beveled feathers in bone-cream, ember-orange, and oxide-red."""
    NAME, ROOT, MESH = "pilot_pinion_wing", "PilotPinionWing", "PinionWing"
    MAX_W, MAX_H, DEPTH = 0.74, 0.74, 0.24

    @classmethod
    def build(cls, rig):
        # Riveted dark iron hub collar + rear housing drum + brass pivot bolt
        rig.lathe(AXIS, [(-0.085, 0.08), (-0.085, 0.14), (-0.03, 0.155), (0.04, 0.155), (0.055, 0.135),
                         (0.055, 0.09)], 12, [IRON_DARK, IRON, IRON, IRON_DARK, IRON])
        # Scalloped brass inner bearing ring & raised center hex pivot bolt
        rig.lathe(AXIS, [(0.05, 0.095), (0.072, 0.095), (0.082, 0.076), (0.082, 0.045)], 10, BRASS)
        rig.cyl(FWD * 0.075, FWD * 0.105, 0.044, 6, BRASS_DARK)
        # Hub collar rivets around the face
        for k in range(6):
            a = k * math.tau / 6 + math.pi / 6
            hex_bolt(rig, at(0.118, a, 0.055), r=0.009, h=0.009, head=BRASS)
        # Curved brass retaining arc spanning the feather roots
        rig.part.ring(METAL, 0.155, 0.195, 0.04, 12, loc=(0, -0.02, 0), rot=(math.pi / 2, 0, 0),
                      color=BRASS, arc=(math.radians(15), math.radians(165)))
        # Swept 3-feather mechanical wing-fan (layered in Y depth so zero z-fighting / crisp shadow overlap)
        feathers = [
            (math.radians(130), 0.37, 0.125, 0.026, -0.028, OXIDE),
            (math.radians(84),  0.40, 0.135, 0.028,  0.002, EMBER),
            (math.radians(34),  0.35, 0.120, 0.026,  0.032, BONE),
        ]
        for ang, length, width, thick, y_off, color in feathers:
            d = radial(ang)
            t = Vector((-math.sin(ang), 0.0, math.cos(ang)))
            m_f = basis((0.0, -y_off, 0.0), d, t, FWD)
            # Swept tapered aerofoil feather blade
            outline = [
                (0.08, -width * 0.42),
                (length * 0.62, -width * 0.56),
                (length, -width * 0.18),
                (length * 0.94, width * 0.28),
                (length * 0.42, width * 0.52),
                (0.08, width * 0.38),
            ]
            with slot(rig, SATIN):
                rig.prism(outline, thick, m_f, color)
            # Metal root clamp bracket + center stiffening spine + tip cap rivets
            rig.obox(at(0.155, ang, y_off), (d, t, FWD), (0.11, width * 0.72, thick + 0.012), IRON)
            rig.obox(at(length * 0.54, ang, y_off + thick * 0.52), (d, t, FWD), (length * 0.68, 0.022, 0.010),
                     BRASS_DARK)
            hex_bolt(rig, at(0.145, ang, y_off + thick * 0.5 + 0.006), r=0.0085, h=0.008, head=BRASS)
        # Rear counterweight fin opposing the wing fan for dynamic asymmetric balance
        for s in (-1, 1):
            a = math.radians(245 + s * 22)
            d = radial(a)
            t = Vector((-math.sin(a), 0.0, math.cos(a)))
            rig.obox(at(0.20, a, -0.02), (d, t, FWD), (0.17, 0.055, 0.036), IRON_DARK)
            hex_bolt(rig, at(0.25, a, 0.0), r=0.008, h=0.008, head=COPPER)
        rig.part.ring(METAL, 0.21, 0.255, 0.03, 10, loc=(0, 0.02, 0), rot=(math.pi / 2, 0, 0),
                      color=COPPER, arc=(math.radians(205), math.radians(285)))


class SemaphoreFlag:
    """Tally: brass-and-copper signal mast rotor, riveted iron hub, bone indicator arm, angled mint enamel
    semaphore paddle capped with a hazard-red octagonal lens jewel."""
    NAME, ROOT, MESH = "pilot_semaphore_flag", "PilotSemaphoreFlag", "SemaphoreFlag"
    MAX_W, MAX_H, DEPTH = 0.66, 0.82, 0.24

    @classmethod
    def build(cls, rig):
        # Riveted iron base rotor hub with copper bevel flange & brass spindle cap
        rig.lathe(AXIS, [(-0.085, 0.08), (-0.085, 0.145), (-0.02, 0.16), (0.04, 0.16), (0.058, 0.135),
                         (0.058, 0.095)], 12, [IRON_DARK, IRON, IRON, IRON_DARK, IRON])
        rig.lathe(AXIS, [(0.05, 0.10), (0.072, 0.10), (0.082, 0.08), (0.082, 0.048)], 10, COPPER)
        rig.cyl(FWD * 0.076, FWD * 0.102, 0.042, 6, BRASS)
        for k in range(6):
            hex_bolt(rig, at(0.122, k * math.tau / 6, 0.058), r=0.009, h=0.008, head=BRASS)
        # Main vertical brass-and-copper signal mast rising to y=+0.38
        rig.beam((0, 0.0, -0.26), (0, 0.0, 0.36), 0.068, 0.052, BRASS, up=FWD)
        rig.box((0, 0.0, -0.26), (0.14, 0.076, 0.075), IRON_DARK)
        hex_bolt(rig, Vector((0, -0.038, -0.26)), r=0.010, h=0.009, head=COPPER)
        # Copper cross-strap collars along mast
        for cz in (-0.17, 0.17):
            rig.box((0, 0.0, cz), (0.094, 0.072, 0.046), COPPER)
        # Secondary bone indicator arm angled out to the right-upper quadrant
        ang_b = math.radians(32)
        d_b = radial(ang_b)
        t_b = Vector((-math.sin(ang_b), 0.0, math.cos(ang_b)))
        with slot(rig, SATIN):
            rig.prism([(0.06, -0.036), (0.25, -0.026), (0.28, 0.0), (0.25, 0.026), (0.06, 0.036)],
                      0.026, basis((0, -0.022, 0.0), d_b, t_b, FWD), BONE)
        rig.obox(at(0.14, ang_b, 0.022), (d_b, t_b, FWD), (0.05, 0.088, 0.036), IRON)
        # Angled mint/arc enamel semaphore paddle rising from mast shoulder
        p_ctr = Vector((-0.09, -0.01, 0.23))
        p_ang = math.radians(108)
        pd = radial(p_ang)
        pt = Vector((-math.sin(p_ang), 0.0, math.cos(p_ang)))
        with slot(rig, SATIN):
            paddle = [(-0.12, -0.095), (0.14, -0.105), (0.17, -0.055), (0.17, 0.055),
                      (0.14, 0.105), (-0.12, 0.095)]
            rig.prism(paddle, 0.032, basis(p_ctr, pd, pt, FWD), MINT)
        # Brass perimeter frame bars gripping the paddle edges
        for s in (-1, 1):
            rig.obox(p_ctr + pt * s * 0.108, (pd, pt, FWD), (0.26, 0.022, 0.044), BRASS)
        rig.obox(p_ctr - pd * 0.125, (pd, pt, FWD), (0.028, 0.22, 0.048), COPPER)
        rig.obox(p_ctr + pd * 0.15, (pd, pt, FWD), (0.03, 0.19, 0.048), BRASS)
        # Hazard-red octagonal lens jewel capping the top of the mast & semaphore signal
        jewel_c = Vector((0.0, -0.02, 0.365))
        rig.lathe(frame(jewel_c, FWD), [(-0.046, 0.055), (-0.042, 0.068), (0.038, 0.068), (0.048, 0.052)],
                  8, [IRON_DARK, BRASS, COPPER])
        with slot(rig, SATIN):
            rig.lathe(frame(jewel_c, FWD), [(0.04, 0.048), (0.062, 0.048), (0.072, 0.032)], 8, HAZARD)


class MirrorFin:
    """Cannon: rebuilt ancient reflector vane — chamfered dark steel frame, recessed glowing ancient-mint/lime
    prism lens (`outrigger_glow` slot), and brass alignment tabs."""
    NAME, ROOT, MESH = "pilot_mirror_fin", "PilotMirrorFin", "MirrorFin"
    MAX_W, MAX_H, DEPTH = 0.68, 0.80, 0.24

    @classmethod
    def build(cls, rig):
        # Rear hub mounting drum & riveted yoke collar
        rig.lathe(AXIS, [(-0.095, 0.085), (-0.095, 0.145), (-0.045, 0.155), (-0.015, 0.13)], 10, IRON_DARK)
        for k in range(4):
            a = k * math.pi / 2 + math.pi / 4
            rig.obox(at(0.16, a, -0.05), (radial(a), FWD, radial(a).cross(FWD)), (0.08, 0.05, 0.04), IRON)
        # Chamfered octagonal dark steel reflector frame (vertical diamond-vane silhouette)
        outer = [
            (0.0,  0.375), (0.21,  0.275), (0.285,  0.085), (0.285, -0.095),
            (0.20, -0.265), (0.0, -0.355), (-0.20, -0.265), (-0.285, -0.095),
            (-0.285,  0.085), (-0.21,  0.275),
        ]
        rig.prism(outer, 0.085, basis((0, 0.0, 0.0), X, Z, FWD), IRON_DARK)
        # Front raised bevelled armor border bars framing the recessed prism cavity
        segs = len(outer)
        for i in range(segs):
            a = Vector((outer[i][0], 0.0, outer[i][1]))
            b = Vector((outer[(i + 1) % segs][0], 0.0, outer[(i + 1) % segs][1]))
            d = (b - a).normalized()
            inward = FWD.cross(d).normalized()
            if inward.dot(-a) < 0:
                inward = -inward
            mid = (a + b) * 0.5 + inward * 0.032 + FWD * 0.055
            rig.obox(mid, (d, inward, FWD), ((b - a).length * 0.94, 0.068, 0.048), IRON)
        # Brass alignment tabs at N, S, E, W around the outer steel rim
        tabs = [
            (Vector((0.0, -0.015, 0.365)), Z, X, (0.075, 0.085, 0.115)),
            (Vector((0.0, -0.015, -0.345)), -Z, X, (0.075, 0.085, 0.115)),
            (Vector((0.285, -0.015, 0.0)), X, Z, (0.085, 0.095, 0.115)),
            (Vector((-0.285, -0.015, 0.0)), -X, Z, (0.085, 0.095, 0.115)),
        ]
        for ctr, ax, ay, sz in tabs:
            rig.obox(ctr, (ax, ay, FWD), sz, BRASS)
            hex_bolt(rig, ctr + FWD * (sz[2] * 0.5 + 0.004), r=0.0095, h=0.009, head=IRON_DARK)
        # Corner copper gusset rivets on the frame
        for x, z in ((0.20, 0.26), (-0.20, 0.26), (0.19, -0.25), (-0.19, -0.25)):
            hex_bolt(rig, Vector((x, -0.078, z)), r=0.010, h=0.010, head=COPPER)
        # Thin chamfered brass prism retainer ribs splitting the ancient lens into crisp reflector facets
        for ang in (0.0, math.pi / 2):
            d = radial(ang)
            t = Vector((-math.sin(ang), 0.0, math.cos(ang)))
            ln = 0.42 if ang == 0.0 else 0.56
            rig.obox(Vector((0.0, -0.056, 0.0)), (d, t, FWD), (ln, 0.022, 0.020), BRASS_DARK)
        # Central raised octagonal brass sighting jewel bezel over the reticle intersection
        rig.lathe(frame(Vector((0.0, -0.062, 0.0)), FWD), [(-0.012, 0.052), (0.012, 0.052), (0.020, 0.038)], 8, BRASS)
        # Recessed glowing ancient-mint/lime prism lens inside the chamfered frame
        with slot(rig, GLOW), rig.part.region(bevel=0.0):
            inner = [(x * 0.72, z * 0.74) for x, z in outer]
            rig.prism(inner, 0.034, basis((0, -0.036, 0.0), X, Z, FWD), "mint")
            # Faceted concentric stepped prism bevel
            core = [(0.0, 0.18), (0.125, 0.0), (0.0, -0.18), (-0.125, 0.0)]
            rig.prism(core, 0.024, basis((0, -0.052, 0.0), X, Z, FWD), "mint")


HEADS = (PinionWing, SemaphoreFlag, MirrorFin)


def build(head, out_dir, render):
    common.reset()
    polish.enable(**POLISH)
    rig = Rig(head.MESH, METAL)
    head.build(rig)
    bmesh.ops.recalc_face_normals(rig.bm, faces=rig.bm.faces[:])
    root = common.empty(head.ROOT)
    obj = rig.part.to_object((0, 0, 0), root)
    closed = gr.closed_report(obj)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    w, h, d = max(xs) - min(xs), max(zs) - min(zs), max(ys) - min(ys)
    path = os.path.join(out_dir, head.NAME + ".glb")
    common.export(root, path)
    m = gr.gltf_metrics(path)
    m.update({"file": os.path.basename(path), "sha256": hashlib.sha256(open(path, "rb").read()).hexdigest(),
              "closed": closed, "w": round(w, 4), "h": round(h, 4), "depth": round(d, 4)})
    print("OUTRIGGER_S2_EXPORT", head.NAME, json.dumps(m, sort_keys=True))
    fits = w <= head.MAX_W + 0.02 and h <= head.MAX_H + 0.02 and d <= head.DEPTH + 0.02
    ok = closed and fits and all(m[k] <= CAP[k] for k in CAP)
    if render:
        views = [("front", 1.85, math.radians(10), 30.0, (420, 420)),
                 ("iso", 1.85, math.radians(30), 30.0, (420, 420))]
        common.render_turntable(root, head.NAME, render, views, ground_z=-0.46, target=(0, 0, 0),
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
        raise SystemExit("pilot_outrigger_heads_s2: a head is over budget, open, or outside its bounds")


if __name__ == "__main__":
    main()
