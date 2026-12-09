"""Headless recipe for the geyser vent skin: geyser_vent.glb, geyser_vent_detail1.glb, geyser_vent_detail2.glb (KC9, PARK.md
section 4, recipe `geyser_vent`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_geyser_vent_ref.png`):
- 12 individually segmented beveled cut-stone ashlar inner curb blocks around a deep soot-lined steam pit
- Heavy crossed forged-iron grate bars resting on an inner pit ledge (strictly below y = -0.70)
- Stepped weathered sandstone-concrete outer curb cinched by a riveted hammered-copper outer tension hoop
- 6 bolted L-shaped forged-iron perimeter hold-down anchor brackets + bolted curb inspection lug
- Low-profile grounded sandstone rubble rock clusters tucked between perimeter brackets
- Flanged industrial iron relief standpipe at -Z with bolted base flange, mid-shaft coupling collar,
  side relief valve & copper bypass pipe, and bolted hammered-copper exhaust cap lid

Origin at launcher mouth point (ground y = -1.0), +Y up, +Z aim. Stays strictly inside r <= 2.9,
height <= 3.0, and open inside r < 1.5 above y = -0.7. Class `detail`, one enamel draw.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/geyser_vent.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _park as pk
import polish

T = {
    **pk.TONES,
    "stone_lt": "b8ab96",
    "stone_mid": "a2947f",
    "stone_dk": "756a5a",
    "ashlar_a": "b3a38c",
    "ashlar_b": "9e8e78",
    "ashlar_dk": "63594c",
    "soot": "1c1d1c",
    "iron": "2a2724",
    "iron_hi": "433e39",
    "iron_rim": "554f48",
    "copper": "b77843",
    "copper_hi": "c98c57",
    "copper_dk": "85512b",
    "sand_lt": "b39b78",
    "sand_dk": "8c7355",
}

MOUTH_R = 1.66
COLLAR_R = 2.80
GROUND = -1.0
LIP_TOP = -0.18
STACK_Z = -2.32
STACK_TOP = 2.62


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.02,
        bevel_angle=38.0,
        bevel_min=0.32,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.14,
        ao_strength=0.42,
        edge=0.16,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "geyser_vent": {"bevel": 0.02, "subsurf": 0},
        "geyser_vent_detail1": {"bevel": 0.0, "subsurf": 0},
        "geyser_vent_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def arc_block(s, r0, r1, y0, y1, a0, a1, segs, color, top_inset=0.03):
    """Watertight beveled curved ashlar block spanning [a0, a1]."""
    angles = [a0 + (a1 - a0) * i / segs for i in range(segs + 1)]
    prof = [
        (r0, y0),
        (r1, y0),
        (r1, y1 - top_inset),
        (r1 - top_inset, y1),
        (r0 + top_inset, y1),
        (r0, y1 - top_inset),
    ]
    kn = len(prof)
    verts = [(r * math.cos(a), y, r * math.sin(a)) for a in angles for r, y in prof]
    faces = []
    for i in range(segs):
        for k in range(kn):
            m = (k + 1) % kn
            faces.append((i * kn + k, i * kn + m, (i + 1) * kn + m, (i + 1) * kn + k))
    faces.append(tuple(reversed(range(kn))))
    last = segs * kn
    faces.append(tuple(last + k for k in range(kn)))
    s.add(verts, faces, color)


def radial_bracket(s, angle, r_in, r_out, y0, y1, half_w, color):
    """Watertight L-shaped forged-iron perimeter hold-down anchor bracket (built from 2 convex solids)."""
    ca, sa = math.cos(angle), math.sin(angle)
    tx, tz = -sa, ca

    def add_prism(prof):
        kn = len(prof)
        verts = [(r * ca - half_w * tx, y, r * sa - half_w * tz) for r, y in prof] + [
            (r * ca + half_w * tx, y, r * sa + half_w * tz) for r, y in prof
        ]
        faces = [(k, (k + 1) % kn, kn + (k + 1) % kn, kn + k) for k in range(kn)]
        faces.append(tuple(reversed(range(kn))))
        faces.append(tuple(kn + k for k in range(kn)))
        s.add(verts, faces, color)

    # Continuous solid vertical iron strap wrapping cleanly OVER the copper hoop (r_out=2.87 > copper 2.84!)
    add_prism([(r_in, y0), (r_out, y0), (r_out, y0 + 0.12), (r_in, y0 + 0.15)])
    add_prism([(r_in - 0.05, y0 + 0.11), (r_out - 0.01, y0 + 0.11), (r_out - 0.03, y1 - 0.04), (r_in - 0.06, y1)])


def base(s):
    # Stepped weathered sandstone-concrete outer curb plinth (grounded at y = -1.0; staggered radii avoid coincident edges)
    pk.ring_y(s, MOUTH_R, 2.82, GROUND, GROUND + 0.22, 18, T["stone_mid"])
    pk.ring_y(s, MOUTH_R + 0.012, 2.75, GROUND + 0.215, GROUND + 0.44, 18, T["stone_lt"])
    pk.ring_y(s, MOUTH_R + 0.024, 2.56, GROUND + 0.435, GROUND + 0.56, 18, T["stone_mid"])

    # Deep dark soot-lined inner pit liner + inner grate shelf (all outside r >= 1.56)
    pk.ring_y(s, 1.56, MOUTH_R + 0.04, GROUND, -0.46, 18, T["soot"])
    pk.ring_y(s, 1.52, 1.72, -0.96, -0.82, 12, T["iron"])

    # 12 segmented beveled cut-stone ashlar inner curb blocks with mortar shadow gaps
    n_blocks = 12
    gap = 0.024
    for k in range(n_blocks):
        a0 = math.tau * k / n_blocks + gap
        a1 = math.tau * (k + 1) / n_blocks - gap
        tone = T["ashlar_a"] if k % 2 == 0 else T["ashlar_b"]
        arc_block(s, MOUTH_R - 0.04, 2.38, -0.46, LIP_TOP, a0, a1, 1, tone, top_inset=0.035)
    # Recessed mortar bed ring under the ashlar gaps
    pk.ring_y(s, MOUTH_R + 0.02, 2.30, -0.48, -0.26, 18, T["ashlar_dk"])

    # Heavy crossed forged-iron grate bars across the open mouth (all strictly <= -0.74 < -0.70)
    for i in range(-3, 4):
        x = i * 0.44
        half = math.sqrt(max((MOUTH_R - 0.02) ** 2 - x ** 2, 0.0))
        pk.strut(s, (x, -0.82, -half), (x, -0.82, half), 0.12, 0.11, T["iron_hi"])
    for z in (-0.82, 0.0, 0.82):
        half = math.sqrt(max((MOUTH_R - 0.02) ** 2 - z ** 2, 0.0))
        pk.strut(s, (-half, -0.91, z), (half, -0.91, z), 0.11, 0.09, T["iron"])

    # Riveted hammered-copper outer tension hoop cinching the concrete plinth
    pk.ring_y(s, 2.66, 2.84, -0.76, -0.58, 18, T["copper"])

    # 6 continuous bolted L-shaped forged-iron perimeter hold-down straps wrapping OVER the copper hoop
    bracket_angles = [math.radians(a) for a in (0, 56, 120, 180, 236, 304)]
    for a in bracket_angles:
        radial_bracket(s, a, 2.58, 2.87, GROUND, -0.40, 0.14, T["iron"])
        # Upper strap bolt above copper hoop
        pk.hexstud(s, (2.72 * math.cos(a), -0.40, 2.72 * math.sin(a)), (0, 1, 0), 0.05, 0.045, T["iron_rim"])

    # Grounded chunky sandstone rubble rock clusters tucked between perimeter brackets (strictly r <= 2.86)
    rubble_specs = [
        (26, 2.54, 0.34, 0.36, "sand_lt"),
        (84, 2.52, 0.36, 0.42, "sand_dk"),
        (96, 2.56, 0.28, 0.28, "sand_lt"),
        (148, 2.53, 0.34, 0.38, "sand_lt"),
        (206, 2.52, 0.36, 0.40, "sand_dk"),
        (216, 2.58, 0.25, 0.26, "sand_lt"),
        (334, 2.54, 0.34, 0.34, "sand_lt"),
    ]
    for deg, rad, w, h, tone in rubble_specs:
        a = math.radians(deg)
        pk.frustum(s, w, w * 0.58, GROUND, GROUND + h, 5, T[tone], at=(rad * math.cos(a), rad * math.sin(a)))

    # Flanged industrial relief standpipe at (0, y, -2.32) (max radius 2.32 + 0.44 = 2.76 <= 2.90)
    # Bolted octagonal base mounting flange & concrete collar footing
    pk.frustum(s, 0.44, 0.40, GROUND, -0.44, 8, T["stone_dk"], at=(0.0, STACK_Z))
    pk.frustum(s, 0.38, 0.36, -0.46, -0.34, 8, T["iron_hi"], at=(0.0, STACK_Z))
    # Lower dark-iron standpipe shaft
    pk.tube(s, (0, -0.36, STACK_Z), (0, 0.98, STACK_Z), 0.26, 0.24, 8, T["iron"])
    # Bolted mid-shaft pipe-coupling flange with copper center gasket
    pk.ring_y(s, 0.20, 0.36, 0.94, 1.04, 8, T["iron_hi"], at=(0.0, STACK_Z))
    pk.ring_y(s, 0.21, 0.34, 1.04, 1.09, 8, T["copper"], at=(0.0, STACK_Z))
    pk.ring_y(s, 0.20, 0.36, 1.09, 1.19, 8, T["iron_hi"], at=(0.0, STACK_Z))
    # Upper dark-iron standpipe shaft
    pk.tube(s, (0, 1.18, STACK_Z), (0, STACK_TOP - 0.24, STACK_Z), 0.24, 0.22, 8, T["iron"])
    # Upper neck flange & heavy bolted hammered-copper exhaust cap lid
    pk.ring_y(s, 0.18, 0.34, STACK_TOP - 0.26, STACK_TOP - 0.16, 8, T["iron_hi"], at=(0.0, STACK_Z))
    pk.frustum(s, 0.36, 0.34, STACK_TOP - 0.16, STACK_TOP - 0.04, 8, T["copper"], at=(0.0, STACK_Z))
    pk.frustum(s, 0.24, 0.18, STACK_TOP - 0.04, STACK_TOP, 8, T["copper_hi"], at=(0.0, STACK_Z))
    # Copper tie-in bypass pipe tying standpipe cleanly into vent curb
    pk.tube(s, (0, -0.34, STACK_Z), (0, -0.34, -1.78), 0.11, 0.11, 6, T["copper"])


def detail1(s):
    # Ashlar curb top clamping bolts
    for k in range(12):
        a = math.tau * (k + 0.5) / 12
        pk.hexstud(s, (2.02 * math.cos(a), LIP_TOP, 2.02 * math.sin(a)), (0, 1, 0), 0.06, 0.045, T["iron_rim"])
    # Outer copper tension hoop perimeter rivets
    for k in range(24):
        a = math.tau * k / 24
        pk.hexstud(s, (2.83 * math.cos(a), -0.67, 2.83 * math.sin(a)), (math.cos(a), 0, math.sin(a)), 0.04, 0.04, T["copper_dk"])
    # Standpipe mid-coupling & top-cap flange bolts
    for y_bolt in (1.19, STACK_TOP - 0.04):
        for k in range(6):
            a = math.tau * k / 6
            pk.hexstud(s, (0.29 * math.cos(a), y_bolt, STACK_Z + 0.29 * math.sin(a)), (0, 1, 0), 0.04, 0.035, T["copper_dk"])
    # Standpipe base flange anchor bolts
    for k in range(6):
        a = math.tau * k / 6 + 0.3
        pk.hexstud(s, (0.31 * math.cos(a), -0.34, STACK_Z + 0.31 * math.sin(a)), (0, 1, 0), 0.042, 0.04, T["iron_rim"])


def detail2(s):
    # Vertical concrete weathering varnish streaks
    for k in range(8):
        a = math.tau * k / 8 + 0.42
        x, z = 2.75 * math.cos(a), 2.75 * math.sin(a)
        pk.tube(s, (x, -0.52, z), (x, -0.96, z), 0.065, 0.035, 4, T["varnish"])
    # Grate edge retaining bolts inside pit rim
    for k in range(8):
        a = math.tau * k / 8
        pk.hexstud(s, (1.60 * math.cos(a), -0.82, 1.60 * math.sin(a)), (0, 1, 0), 0.05, 0.04, T["iron_hi"])
    # Rust scale chunks along grate rim
    for k in range(5):
        a = math.tau * k / 5 + 0.7
        pk.frustum(s, 0.14, 0.09, -0.92, -0.82, 5, T["oxide"], at=(1.05 * math.cos(a), 1.05 * math.sin(a)))


def check_base(s):
    lo, hi = pk.bounds(s)
    rmax = max(math.hypot(x, z) for x, y, z in s.verts)
    assert abs(lo[1] - GROUND) < 0.05 and hi[1] <= 3.0, ("vent height", lo, hi)
    assert rmax <= 2.9, ("vent leaves the ring's inner radius", rmax)
    for x, y, z in s.verts:
        assert not (math.hypot(x, z) < 1.5 and y > -0.7), ("the steam mouth is capped", (x, y, z))


def main():
    _setup_polish()
    args = pk.options()
    base_s = pk.build("geyser_vent", base, "detail")
    check_base(base_s)
    for name, fn in (("geyser_vent_detail1", detail1), ("geyser_vent_detail2", detail2)):
        pk.inside(pk.build(name, fn, "detail"), [base_s])
    pk.export("geyser_vent", base, "detail", args.out_dir, args.count_only, check_base)
    pk.export("geyser_vent_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("geyser_vent_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
