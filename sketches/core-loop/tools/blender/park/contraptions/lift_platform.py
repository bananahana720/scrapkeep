"""Headless recipe for the lift platform skin: lift_platform.glb, lift_platform_detail1.glb, lift_platform_detail2.glb (KC9,
PARK.md section 4, recipe `lift_platform`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_lift_platform_ref.png`):
- 12 individually seamed, chamfered radial metal deck plates (6 hammered copper, 6 dark forged iron)
  with real 3D recessed dark radial joint grooves
- Multi-tiered circular hammered-copper center hub with dark-iron retaining flange, recessed
  warm-amber/brass concentric seal groove, and stepped center boss
- Thick vertical stepped dark-iron outer perimeter rim collar down to y = 0.10 with 8 evenly spaced
  sculpted armored bumper lugs giving unmistakable radial silhouette height from every angle
- Strictly conforms to LIFT_PROFILE collider outline (top y = 0.50 flat to r = 2.7, 1:6 slope to r = 4.5,
  y >= 0.10, every base vertex strictly <= deck_y(r) and r <= 4.50). Class `detail`, one enamel draw.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/lift_platform.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _park as pk
import polish

T = {
    **pk.TONES,
    "iron": "262928",
    "iron_plate": "343837",
    "iron_hi": "4a4e4c",
    "iron_rim": "585c59",
    "groove": "1b1e1d",
    "copper": "b77843",
    "copper_hi": "ca8d57",
    "copper_dk": "85512b",
    "amber": "dca040",
}

R = 4.5
TOP = 0.5
STRIPES = 12
FLAT = 2.7
RIM_Y = 0.2
SLOPE = (TOP - RIM_Y) / (R - FLAT)
assert abs(SLOPE - 1.0 / 6.0) < 1e-9, SLOPE


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.014,
        bevel_angle=38.0,
        bevel_min=0.24,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.14,
        ao_strength=0.40,
        edge=0.16,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "lift_platform": {"bevel": 0.014, "subsurf": 0},
        "lift_platform_detail1": {"bevel": 0.0, "subsurf": 0},
        "lift_platform_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def deck_y(r):
    """The deck top at radius r: flat to FLAT, then the 1 in 6 bevel to the rim."""
    return TOP if r <= FLAT else TOP - (r - FLAT) * SLOPE


def bevel_normal(a):
    n = (SLOPE * math.cos(a), 1.0, SLOPE * math.sin(a))
    m = math.sqrt(sum(c * c for c in n))
    return tuple(c / m for c in n)


def lathe(s, outline, n, color, arc=None):
    """Closed convex outline of (radius, y) points revolved over full circle or arc."""
    k_n = len(outline)
    closed = arc is None
    a0, a1 = (0.0, math.tau) if closed else arc
    steps = n if closed else n + 1
    angles = [a0 + (a1 - a0) * i / n for i in range(steps)]
    verts = [(r * math.cos(t), y, r * math.sin(t)) for t in angles for r, y in outline]
    faces = []
    for i in range(steps if closed else steps - 1):
        j = (i + 1) % steps
        for k in range(k_n):
            m = (k + 1) % k_n
            faces.append((i * k_n + k, i * k_n + m, j * k_n + m, j * k_n + k))
    if not closed:
        faces.append(tuple(reversed(range(k_n))))
        last = (steps - 1) * k_n
        faces.append(tuple(last + k for k in range(k_n)))
    s.add(verts, faces, color)


def base(s):
    # Solid dark recessed sub-deck beneath the 12 radial seam grooves (deeply shadowed)
    lathe(
        s,
        [
            (1.48, 0.10),
            (4.20, 0.10),
            (4.20, deck_y(4.20) - 0.072),
            (FLAT, TOP - 0.072),
            (1.48, TOP - 0.072),
        ],
        16,
        T["groove"],
    )

    # 12 individually seamed, recessed-panel radial plates (6 hammered copper, 6 dark iron)
    # Recessed 0.032 m below deck_y so raised radial seam ribs & rim bolts stand proudly visible
    # while EVERY SINGLE VERTEX stays strictly <= deck_y(r)!
    gap = 0.028
    for k in range(STRIPES):
        a0 = math.tau * k / STRIPES + gap
        a1 = math.tau * (k + 1) / STRIPES - gap
        tone = T["copper"] if k % 2 == 0 else T["iron_plate"]
        outline = [
            (1.68, 0.12),
            (3.96, 0.12),
            (3.98, deck_y(3.98) - 0.055),
            (3.92, deck_y(3.92) - 0.030),
            (FLAT, TOP - 0.030),
            (1.74, TOP - 0.030),
            (1.68, TOP - 0.055),
        ]
        lathe(s, outline, 1, tone, arc=(a0, a1))

    # 12 proud radial forged-iron seam ribs sitting flush at deck_y(r) framing every plate joint!
    for k in range(STRIPES):
        a = math.tau * k / STRIPES
        half_rib = 0.018
        rib_outline = [
            (1.66, 0.12),
            (3.98, 0.12),
            (3.98, deck_y(3.98) - 0.002),
            (FLAT, TOP - 0.002),
            (1.66, TOP - 0.002),
        ]
        lathe(s, rib_outline, 1, T["iron_hi"], arc=(a - half_rib, a + half_rib))

    # Deep multi-tiered circular hammered-copper center hub (every vertex <= TOP = 0.50)
    # Outer dark-iron bolted retaining collar ring (r = 1.46..1.70, proud at 0.496)
    lathe(
        s,
        [
            (1.44, 0.10),
            (1.70, 0.10),
            (1.70, TOP - 0.035),
            (1.64, TOP - 0.004),
            (1.49, TOP - 0.004),
            (1.44, TOP - 0.042),
        ],
        18,
        T["iron"],
    )
    # Deeply recessed warm-amber/brass concentric inner seal trench (r = 1.22..1.46, sunk to TOP - 0.068)
    lathe(
        s,
        [
            (1.20, 0.10),
            (1.46, 0.10),
            (1.46, TOP - 0.068),
            (1.20, TOP - 0.068),
        ],
        18,
        T["amber"],
    )
    # Bold stepped hammered-copper hub crown (r = 0.80..1.24, proud at TOP - 0.004)
    lathe(
        s,
        [
            (0.78, 0.10),
            (1.24, 0.10),
            (1.24, TOP - 0.048),
            (1.17, TOP - 0.004),
            (0.84, TOP - 0.004),
            (0.78, TOP - 0.042),
        ],
        18,
        T["copper"],
    )
    # Deep recessed dark center bolt trench + raised hammered-copper center cap boss (top exactly TOP = 0.50)
    pk.frustum(s, 0.80, 0.80, 0.10, TOP - 0.052, 16, T["iron"])
    pk.frustum(s, 0.64, 0.56, TOP - 0.054, TOP, 16, T["copper_hi"])

    # Wide chunky beveled dark-iron outer perimeter rim collar (r = 3.92..4.28, y = 0.10..deck_y)
    # Stepping the main collar back to r = 4.28 makes the 8 outer armored bumper lugs protrude a bold 0.22 m!
    lathe(
        s,
        [
            (3.92, 0.10),
            (4.28, 0.10),
            (4.28, deck_y(4.28) - 0.002),
            (3.98, deck_y(3.98) - 0.002),
            (3.92, deck_y(3.92) - 0.036),
        ],
        24,
        T["iron"],
    )
    # Hammered-copper vertical armor trim band around the outer perimeter cheek
    lathe(
        s,
        [
            (4.24, 0.13),
            (4.31, 0.13),
            (4.31, 0.20),
            (4.24, 0.20),
        ],
        18,
        T["copper"],
    )

    # 8 chunky protruding armored bumper cleats/lugs wrapping over rim out to r = 4.50 & strictly <= deck_y(r)
    for k in range(8):
        a = math.tau * k / 8
        half_arc = 0.185
        lathe(
            s,
            [
                (3.96, 0.10),
                (R - 0.001, 0.10),
                (R - 0.001, deck_y(R) - 0.001),
                (4.02, deck_y(4.02) - 0.001),
                (3.96, deck_y(3.96) - 0.032),
            ],
            1,
            T["iron_hi"],
            arc=(a - half_arc, a + half_arc),
        )
        # Center copper clamp saddle inset on each bumper lug (strictly <= deck_y)
        lathe(
            s,
            [
                (4.08, 0.12),
                (4.48, 0.12),
                (4.48, deck_y(4.48) - 0.001),
                (4.12, deck_y(4.12) - 0.001),
            ],
            1,
            T["copper_dk"],
            arc=(a - 0.065, a + 0.065),
        )


def detail1(s):
    # Perimeter rim collar hex bolts
    for k in range(24):
        a = math.tau * (k + 0.5) / 24
        r = 4.26
        pk.hexstud(s, (r * math.cos(a), deck_y(r), r * math.sin(a)), bevel_normal(a), 0.07, 0.034, T["iron_rim"])
    # 8 armored bumper lug clamping bolts
    for k in range(8):
        a = math.tau * k / 8
        for da in (-0.075, 0.075):
            r = 4.38
            pk.hexstud(s, (r * math.cos(a + da), deck_y(r), r * math.sin(a + da)),
                       bevel_normal(a + da), 0.055, 0.032, T["copper"])
    # Center hub retaining bolts (strictly <= TOP + 0.038)
    for k in range(8):
        a = math.tau * k / 8 + math.pi / 8
        pk.hexstud(s, (1.55 * math.cos(a), TOP - 0.004, 1.55 * math.sin(a)), (0, 1, 0), 0.06, 0.034, T["iron_rim"])
        pk.hexstud(s, (1.04 * math.cos(a), TOP - 0.004, 1.04 * math.sin(a)), (0, 1, 0), 0.055, 0.034, T["copper_dk"])
    # Radial seam border rivets on each of the 12 plates
    for k in range(STRIPES):
        a = math.tau * k / STRIPES
        for da in (-0.06, 0.06):
            r = 2.15
            pk.hexstud(s, (r * math.cos(a + da), TOP, r * math.sin(a + da)), (0, 1, 0), 0.045, 0.026, T["iron_hi"])


def detail2(s):
    # Outer sloped plate border rivets & approach tread studs (all <= TOP + 0.035)
    for ring, count, radius in ((0, 24, 2.95), (1, 24, 3.75)):
        for k in range(count):
            a = math.tau * (k + 0.5 * ring) / count
            pk.hexstud(
                s,
                (radius * math.cos(a), deck_y(radius), radius * math.sin(a)),
                bevel_normal(a) if radius > FLAT else (0, 1, 0),
                0.048,
                0.028,
                T["iron_hi"] if (k + ring) % 2 else T["copper_dk"],
            )


def check_base(s):
    lo, hi = pk.bounds(s)
    assert abs(hi[1] - TOP) < 0.02, ("deck top is not the collider top", hi[1])
    assert abs((hi[0] - lo[0]) - 2 * R) < 0.3 and abs((hi[2] - lo[2]) - 2 * R) < 0.3, ("lift plan", lo, hi)
    assert lo[1] >= 0.1 - 1e-6, ("the skin hangs under the cap, into the drum", lo[1])
    out = [v for v in s.verts if v[1] > deck_y(math.hypot(v[0], v[2])) + 0.002 or math.hypot(v[0], v[2]) > R + 0.002]
    assert not out, ("the skin leaves the collider outline", len(out), out[:3])


def main():
    _setup_polish()
    args = pk.options()
    base_s = pk.build("lift_platform", base, "detail")
    check_base(base_s)
    for name, fn in (("lift_platform_detail1", detail1), ("lift_platform_detail2", detail2)):
        shell = pk.build(name, fn, "detail")
        pk.inside(shell, [base_s], 0.1)
        assert pk.bounds(shell)[1][1] <= TOP + 0.04 + 1e-6, "a shell stands more than 0.04 over the deck top"
    pk.export("lift_platform", base, "detail", args.out_dir, args.count_only, check_base)
    pk.export("lift_platform_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("lift_platform_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
