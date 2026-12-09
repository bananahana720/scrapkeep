"""Headless recipe for the gauge skin: gauge.glb, gauge_detail1.glb, gauge_detail2.glb (KC9, PARK.md section 4, recipe `gauge`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_gauge_ref.png`):
- Layered weathered sandstone-concrete plinth with recessed horizontal reveal seam and 4 bolted
  dark-iron corner anchor plates
- Flanged industrial dark-iron pipe stanchion with hammered-copper base flange collar, bolted
  mid-shaft pipe-coupling flange, upper cast-iron yoke cradle, and riveted copper supply conduits
- Thick beveled hammered-copper front bezel rim with 8 perimeter rivets framing a deeply recessed
  warm parchment dial face, bold dark graduations, warm amber-ochre high-pressure arc wedges
  (strictly muted out of HAZARD red), and a sculpted 3D conical copper center hub
- Sculpted dark-iron rear drum housing with recessed inspection backplate and 4 bolted diagonal
  X-clamp iron brackets at 45-degree corners (zero flat blank back!)

Origin on ground under post (y = 0), +Y up, +Z face normal, dial centre at (0, 3.4, 0).
Strict clearance: nothing inside radius 1.0 of FACE rises past z = 0.09 (runtime needle lives at z = 0.095..0.145).
Class `detail` (4,000 tris / 8,000 verts / 1 draw enamel) for base and shells.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/gauge.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _park as pk
import polish

T = {
    **pk.TONES,
    "plinth_lt": "b5ad9c",
    "plinth_mid": "948e80",
    "plinth_dk": "635f56",
    "iron": "2a2724",
    "iron_hi": "423d38",
    "iron_rim": "58524b",
    "copper": "b77843",
    "copper_hi": "ca8d58",
    "copper_dk": "85512b",
    "parchment": "ddd1b2",
    "parchment_dk": "c2b494",
    "amber_arc": "d28b34",
    "amber_hot": "b2632b",
}

FACE = (0.0, 3.4)
SWEEP = 2.1
REDLINE_FROM = 0.70
MAJORS = 13


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.025,
        bevel_angle=34.0,
        bevel_min=0.18,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.18,
        ao_strength=0.44,
        edge=0.18,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "gauge": {"bevel": 0.025, "subsurf": 0},
        "gauge_detail1": {"bevel": 0.0, "subsurf": 0},
        "gauge_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def phi(g):
    return -SWEEP + 2 * SWEEP * g


def tick(s, g, r0, r1, w, z0, z1, color):
    a = phi(g)
    rm = (r0 + r1) / 2
    pk.bar_xy(s, (FACE[0] + rm * math.sin(a), FACE[1] + rm * math.cos(a)), -a, r1 - r0, w, z0, z1, color)


def arc_wedge_z(s, r0, r1, z0, z1, a0, a1, segs, color):
    """Watertight annular arc sector in XY around FACE (a = 0 at +Y, clockwise)."""
    quad = [(r0, z0), (r1, z0), (r1, z1), (r0, z1)]
    angles = [a0 + (a1 - a0) * i / segs for i in range(segs + 1)]
    verts = [
        (FACE[0] + r * math.sin(t), FACE[1] + r * math.cos(t), z)
        for t in angles
        for r, z in quad
    ]
    faces = []
    for i in range(segs):
        for k in range(4):
            m = (k + 1) % 4
            faces.append((i * 4 + k, (i + 1) * 4 + k, (i + 1) * 4 + m, i * 4 + m))
    faces.append((0, 1, 2, 3))
    last = segs * 4
    faces.append((last + 3, last + 2, last + 1, last))
    s.add(verts, faces, color)


def base(s):
    # Layered weathered sandstone-concrete plinth with recessed reveal seam
    s.box((1.58, 0.24, 1.22), (0.0, 0.12, 0.0), T["plinth_mid"])
    s.box((1.44, 0.06, 1.08), (0.0, 0.26, 0.0), T["plinth_dk"])
    s.box((1.54, 0.24, 1.18), (0.0, 0.40, 0.0), T["plinth_lt"])
    # 4 corner iron anchor plates on plinth top
    for sx in (-1, 1):
        for sz in (-1, 1):
            s.box((0.24, 0.05, 0.24), (sx * 0.58, 0.545, sz * 0.40), T["iron_hi"])
            pk.frustum(s, 0.055, 0.048, 0.57, 0.65, 6, T["iron_rim"], at=(sx * 0.58, sz * 0.40))

    # Flanged industrial pipe stanchion column
    pk.frustum(s, 0.42, 0.34, 0.52, 0.72, 10, T["copper"], at=(0.0, 0.0))
    pk.frustum(s, 0.28, 0.25, 0.72, 0.86, 10, T["iron_hi"], at=(0.0, 0.0))
    pk.frustum(s, 0.21, 0.21, 0.84, 2.38, 10, T["iron"], at=(0.0, 0.0))
    # Bolted mid-shaft pipe coupling flange (twin rings with dark seam)
    pk.frustum(s, 0.34, 0.34, 1.44, 1.54, 10, T["iron_hi"], at=(0.0, 0.0))
    pk.frustum(s, 0.29, 0.29, 1.54, 1.58, 10, T["copper_dk"], at=(0.0, 0.0))
    pk.frustum(s, 0.34, 0.34, 1.58, 1.68, 10, T["iron_hi"], at=(0.0, 0.0))
    # Upper throat collar & cast-iron yoke cradle supporting the dial drum
    pk.frustum(s, 0.32, 0.26, 2.16, 2.34, 10, T["copper"], at=(0.0, 0.0))
    s.box((0.68, 0.92, 0.56), (0.0, 2.68, -0.34), T["iron_hi"])
    for sx in (-1, 1):
        pk.strut(s, (sx * 0.22, 2.25, -0.10), (sx * 0.65, 2.75, -0.34), 0.16, 0.22, T["iron"])

    # Twin side riveted copper supply conduits curving into back of drum
    for sx in (-1, 1):
        x_pipe = sx * 0.36
        pk.tube(s, (x_pipe, 0.52, -0.22), (x_pipe, 2.52, -0.24), 0.055, 0.055, 8, T["copper"])
        pk.tube(s, (x_pipe, 2.52, -0.24), (sx * 0.42, 2.86, -0.42), 0.055, 0.055, 8, T["copper"])
        pk.frustum(s, 0.095, 0.095, 0.52, 0.64, 6, T["copper_dk"], at=(x_pipe, -0.22))
        pk.frustum(s, 0.088, 0.088, 1.50, 1.62, 6, T["iron_hi"], at=(x_pipe, -0.23))

    # Heavy dark-iron rear drum housing + recessed inspection backplate (kills blank back!)
    pk.disc_z(s, 0.0, 1.24, -0.60, -0.12, 20, T["iron"], at=FACE)
    pk.disc_z(s, 0.96, 1.26, -0.66, -0.58, 20, T["iron_hi"], at=FACE)
    pk.disc_z(s, 0.0, 0.94, -0.64, -0.58, 16, T["iron_rim"], at=FACE)
    # Center rear pressure relief boss
    pk.disc_z(s, 0.0, 0.26, -0.74, -0.62, 10, T["copper"], at=FACE)
    pk.disc_z(s, 0.0, 0.14, -0.80, -0.74, 8, T["iron_hi"], at=FACE)
    # 4 bolted diagonal X-clamp iron brackets on the rear drum at 45-degree corners
    for k in range(4):
        ang = math.pi / 4 + k * math.pi / 2
        cx = FACE[0] + 0.78 * math.cos(ang)
        cy = FACE[1] + 0.78 * math.sin(ang)
        pk.bar_xy(s, (cx, cy), ang + math.pi / 2, 0.86, 0.22, -0.71, -0.60, T["iron_hi"])
        for rr in (0.48, 1.06):
            pk.hexstud(s, (FACE[0] + rr * math.cos(ang), FACE[1] + rr * math.sin(ang), -0.71),
                       (0, 0, -1), 0.055, 0.05, T["copper_dk"])

    # Thick stepped chamfered hammered-copper front bezel rim (r_in = 1.02 > 1.0 so needle zone stays clear!)
    pk.disc_z(s, 1.08, 1.36, -0.16, 0.06, 24, T["copper_dk"], at=FACE)
    pk.disc_z(s, 1.02, 1.32, 0.04, 0.18, 24, T["copper"], at=FACE)
    # 8 prominent perimeter bezel rivets (at r = 1.18 > 1.0)
    for k in range(8):
        a = math.tau * (k + 0.5) / 8
        pk.hexstud(s, (FACE[0] + 1.18 * math.cos(a), FACE[1] + 1.18 * math.sin(a), 0.18),
                   (0, 0, 1), 0.055, 0.05, T["copper_hi"])

    # Deeply recessed warm parchment dial face (z = 0.02, well behind needle at 0.095)
    pk.disc_z(s, 0.0, 1.04, -0.14, 0.02, 24, T["parchment"], at=FACE)
    # Inner decorative calibration ring recess (z <= 0.045)
    pk.disc_z(s, 0.62, 0.66, 0.015, 0.04, 24, T["parchment_dk"], at=FACE)

    # Warm amber-ochre high-pressure arc wedges (muted out of HAZARD red, z <= 0.055)
    arc_wedge_z(s, 0.72, 0.96, 0.015, 0.045, phi(0.66), phi(0.86), 5, T["amber_arc"])
    arc_wedge_z(s, 0.72, 0.96, 0.015, 0.052, phi(0.86), phi(1.0), 4, T["amber_hot"])

    # 13 bold dark ink major radial tick graduations (z <= 0.068)
    for k in range(MAJORS):
        g = k / (MAJORS - 1)
        hot = g >= REDLINE_FROM
        tick(s, g, 0.68, 0.97, 0.072 if hot else 0.056, 0.015, 0.068, T["iron"] if not hot else T["amber_hot"])

    # Sculpted 3D stepped conical hammered-copper center hub (tip at z = 0.084 <= 0.09!)
    pk.disc_z(s, 0.0, 0.18, 0.015, 0.055, 12, T["copper_dk"], at=FACE)
    pk.disc_z(s, 0.0, 0.11, 0.055, 0.084, 10, T["copper_hi"], at=FACE)


def detail1(s):
    # Secondary outer bezel clamping bolts
    for k in range(16):
        a = math.tau * k / 16
        pk.hexstud(s, (FACE[0] + 1.32 * math.cos(a), FACE[1] + 1.32 * math.sin(a), -0.05),
                   (math.cos(a), math.sin(a), 0), 0.045, 0.045, T["iron_rim"])
    # Mid-shaft coupling flange tie-bolts
    for k in range(6):
        a = math.tau * k / 6
        pk.hexstud(s, (0.28 * math.cos(a), 1.68, 0.28 * math.sin(a)), (0, 1, 0), 0.036, 0.04, T["copper_dk"])
        pk.hexstud(s, (0.28 * math.cos(a), 1.44, 0.28 * math.sin(a)), (0, -1, 0), 0.036, 0.04, T["copper_dk"])
    # Base collar bolts
    for k in range(6):
        a = math.tau * k / 6 + math.pi / 6
        pk.hexstud(s, (0.36 * math.cos(a), 0.72, 0.36 * math.sin(a)), (0, 1, 0), 0.036, 0.04, T["copper_dk"])
    # Plinth form-tie dimples
    for sx in (-1, 1):
        s.box((0.10, 0.10, 0.02), (sx * 0.45, 0.40, 0.595), T["charcoal"])


def detail2(s):
    # Fine minor dial ticks (staying strictly <= 0.06)
    for k in range(MAJORS - 1):
        g = (k + 0.5) / (MAJORS - 1)
        tick(s, g, 0.82, 0.96, 0.034, 0.015, 0.056, T["amber_hot"] if g >= REDLINE_FROM else T["charcoal"])
    # Front riveted copper gauge serial plate on stanchion shaft
    s.box((0.32, 0.44, 0.04), (0.0, 1.98, 0.22), T["copper"])
    for sx in (-1, 1):
        for sy in (-1, 1):
            pk.hexstud(s, (sx * 0.11, 1.98 + sy * 0.16, 0.24), (0, 0, 1), 0.024, 0.025, T["copper_dk"])
    # Subtle rust drip streaks on concrete plinth flanks
    for sx in (-1, 1):
        s.box((0.06, 0.34, 0.025), (sx * 0.55, 0.32, 0.60), T["rust"])


def check_base(s):
    lo, hi = pk.bounds(s)
    assert abs(lo[1]) < 0.05 and 4.5 < hi[1] < 4.9 and abs((lo[0] + hi[0]) / 2) < 0.1, ("gauge bounds", lo, hi)
    for x, y, z in s.verts:
        if math.hypot(x - FACE[0], y - FACE[1]) < 1.0:
            assert z <= 0.09 + 1e-6, ("something rises into the needle's reach", (x, y, z))


def main():
    _setup_polish()
    args = pk.options()
    base_s = pk.build("gauge", base, "detail")
    check_base(base_s)
    for name, fn in (("gauge_detail1", detail1), ("gauge_detail2", detail2)):
        pk.inside(pk.build(name, fn, "detail"), [base_s])
    pk.export("gauge", base, "detail", args.out_dir, args.count_only, check_base)
    pk.export("gauge_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("gauge_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
