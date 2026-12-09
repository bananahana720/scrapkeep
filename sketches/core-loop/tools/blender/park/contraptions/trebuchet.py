"""Headless recipe for the trebuchet skin: trebuchet.glb (the frame), trebuchet_arm.glb (the throwing arm), trebuchet_detail1.glb
and trebuchet_detail2.glb (frame shells) (KC9, PARK.md section 4, recipe `trebuchet`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_trebuchet_ref.png`):
- Coursed sandstone-concrete base piers & ground tie-beams with bolted dark-iron post shoes
- Flanged riveted dark-iron I-beam vertical towers & raked rear A-frame struts with horizontal
  ladder rungs, diagonal cross-trusses, and forward foot buttress gussets
- Heavy bolted rectangular iron pillow-block top bearing caps cradling a collared hammered-copper
  main pivot axle
- Flanged dark-iron throwing girder with central iron/copper pivot yoke, king-post pulley bracket
  with twin copper tension tie-rods, 3-course copper-strapped sandstone counterweight on forged iron
  clevis, and a curved riveted hammered-copper hemispherical throwing scoop

Origin at launcher mouth point (ground y = -1.0), +Y up, +Z aim. Arm origin at pivot (0, 10.5, -6),
lying along Z from -10 to +10 (throwing scoop at -Z, counterweight at +Z). Frame strictly clears
arm swing (abs(x) < 1.4 and 1.4 < d < 10.3) and launch ring (z > -4.5 and y < -0.45).
Class `landform` for frame, `detail` for arm and shells. One enamel draw each.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/trebuchet.py [-- --out-dir DIR] [--count-only]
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
    "iron": "2a2724",
    "iron_hi": "433e39",
    "iron_rim": "554f48",
    "copper": "b77843",
    "copper_hi": "ca8d57",
    "copper_dk": "85512b",
}

GROUND = -1.0
PIVOT = (0.0, 10.5, -6.0)
POST_X = 3.0
POST_Z = -6.0
POST_TOP = 11.0
FOOT_Z = -11.4


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.025,
        bevel_angle=34.0,
        bevel_min=0.16,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.16,
        ao_strength=0.42,
        edge=0.16,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "trebuchet": {"bevel": 0.025, "subsurf": 0},
        "trebuchet_arm": {"bevel": 0.022, "subsurf": 0},
        "trebuchet_detail1": {"bevel": 0.0, "subsurf": 0},
        "trebuchet_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def leg_at(x, y):
    """The rear raking leg centre line at height y."""
    t = (9.6 - y) / (9.6 - (GROUND + 0.9))
    return (x * (1.0 + 0.08 * t), y, POST_Z - 0.45 + (FOOT_Z - (POST_Z - 0.45)) * t)


def curved_scoop(s, z0, z1, y_top, r_out, r_in, segs, color_out, color_in):
    """Watertight curved hemispherical hammered-copper throwing scoop along Z."""
    # Semi-circular arc below y_top (angle from -pi to 0 around bottom)
    angles = [-math.pi + math.pi * i / segs for i in range(segs + 1)]
    prof_pts = (
        [(r_out * math.cos(a), y_top + r_out * math.sin(a)) for a in angles]
        + [(r_in * math.cos(a), y_top + r_in * math.sin(a)) for a in reversed(angles)]
    )
    kn = len(prof_pts)
    verts = [(x, y, z0) for x, y in prof_pts] + [(x, y, z1) for x, y in prof_pts]
    colors = (
        ([color_out] * (segs + 1) + [color_in] * (segs + 1)) * 2
    )
    faces = []
    for k in range(kn):
        m = (k + 1) % kn
        faces.append((k, m, kn + m, kn + k))
    # Cap front & back rim rings (pair outer i with inner segs-i)
    for i in range(segs):
        o0, o1 = i, i + 1
        i0, i1 = kn - 1 - i, kn - 2 - i
        faces.append((o0, i0, i1, o1))
        faces.append((kn + o0, kn + o1, kn + i1, kn + i0))
    s.add(verts, faces, colors=colors)
    # Closed rear end-baffle plate slightly inset from z0 to stay 100% manifold (no shared outer curve edges)
    b_r = r_out - 0.015
    b_pts = [(b_r * math.cos(a), y_top + b_r * math.sin(a)) for a in angles]
    baffle_verts = [(x, y, z0 + 0.015) for x, y in b_pts] + [(x, y, z0 + 0.15) for x, y in b_pts]
    n = segs + 1
    bfaces = []
    for i in range(segs):
        bfaces.append((i, i + 1, n + i + 1, n + i))
    bfaces.append((0, n - 1, 2 * n - 1, n))
    bfaces.append(tuple(reversed(range(n))))
    bfaces.append(tuple(n + i for i in range(n)))
    s.add(baffle_verts, bfaces, color_out)


def base(s):
    for sx in (-1, 1):
        x = sx * POST_X
        # Coursed sandstone-concrete front pier (2 stepped courses + mortar joint; z in [-7.0, -5.0] < -4.5)
        s.box((1.92, 0.65, 1.92), (x, GROUND + 0.325, POST_Z), T["stone_mid"])
        s.box((1.84, 0.06, 1.84), (x, GROUND + 0.66, POST_Z), T["stone_dk"])
        s.box((1.70, 0.90, 1.70), (x, GROUND + 1.12, POST_Z), T["stone_lt"])
        s.box((1.62, 0.06, 1.62), (x, GROUND + 1.58, POST_Z), T["stone_dk"])
        # Bolted forged-iron post shoe pedestal
        s.box((1.44, 0.28, 1.44), (x, GROUND + 1.74, POST_Z), T["iron_hi"])

        # Coursed sandstone-concrete rear pier at FOOT_Z (stays strictly within abs(x) <= 3.96)
        rx = x * 1.08
        s.box((1.44, 0.56, 1.44), (rx, GROUND + 0.28, FOOT_Z), T["stone_mid"])
        s.box((1.38, 0.05, 1.38), (rx, GROUND + 0.58, FOOT_Z), T["stone_dk"])
        s.box((1.24, 0.44, 1.24), (rx, GROUND + 0.80, FOOT_Z), T["stone_lt"])
        s.box((1.08, 0.22, 1.08), (rx, GROUND + 1.10, FOOT_Z), T["iron_hi"])

        # Longitudinal concrete side curb tying front and rear piers (outside abs(x) < 1.4)
        s.box((0.92, 0.58, 4.4), (x * 1.04, GROUND + 0.29, (POST_Z + FOOT_Z) * 0.5), T["stone_mid"])

        # Flanged dark-iron I-beam vertical tower (front/rear flanges + recessed web + stiffener plates)
        y_bot, y_top = GROUND + 1.84, 9.85
        h_col = y_top - y_bot
        yc = (y_bot + y_top) * 0.5
        s.box((1.08, h_col, 0.22), (x, yc, POST_Z + 0.44), T["iron"])
        s.box((1.08, h_col, 0.22), (x, yc, POST_Z - 0.44), T["iron"])
        s.box((0.36, h_col, 0.70), (x, yc, POST_Z), T["iron_hi"])
        # Horizontal I-beam web stiffener plates
        for sy in (2.2, 3.8, 5.4, 7.0, 8.6):
            s.box((1.02, 0.12, 0.72), (x, sy, POST_Z), T["iron_rim"])

        # Forward buttress knee-brace on front pier (strictly z <= -4.85 < -4.5)
        pk.strut(s, (x, 2.75, POST_Z + 0.46), (x, GROUND + 1.55, POST_Z + 0.92), 0.34, 0.30, T["iron_hi"])

        # Flanged raked dark-iron rear A-frame strut (twin flange rails + central web)
        p_top = (x, 9.65, POST_Z - 0.45)
        p_bot = (rx, GROUND + 1.08, FOOT_Z)
        pk.strut(s, (p_top[0], p_top[1] + 0.20, p_top[2]), (p_bot[0], p_bot[1] + 0.20, p_bot[2]), 0.68, 0.16, T["iron"])
        pk.strut(s, (p_top[0], p_top[1] - 0.20, p_top[2]), (p_bot[0], p_bot[1] - 0.20, p_bot[2]), 0.68, 0.16, T["iron"])
        pk.strut(s, p_top, p_bot, 0.30, 0.42, T["iron_hi"])

        # Internal horizontal ladder rungs & diagonal X-truss bracing (all abs(x) >= 2.6, clear of arm!)
        ys = (2.1, 4.3, 6.5, 8.5)
        for y in ys:
            pk.strut(s, (x, y, POST_Z - 0.42), leg_at(x, y), 0.30, 0.26, T["iron"])
        for y0, y1 in zip(ys, ys[1:]):
            pk.strut(s, (x, y0, POST_Z - 0.42), leg_at(x, y1), 0.22, 0.22, T["iron_hi"])
            pk.strut(s, leg_at(x, y0), (x, y1, POST_Z - 0.42), 0.18, 0.18, T["iron_hi"])

        # Heavy bolted rectangular cast-iron pillow-block top bearing housing & copper bearing collar
        s.box((1.38, 1.18, 1.56), (x, 10.42, POST_Z), T["iron_hi"])
        # Split pillow-block bolted cap (top y = 11.24, within POST_TOP +- 0.4)
        s.box((1.46, 0.26, 1.48), (x, 11.11, POST_Z), T["iron"])
        s.box((1.24, 0.10, 1.24), (x, 11.28, POST_Z), T["copper"])
        # Side copper bearing bushing cheek rings
        pk.tube(s, (x - sx * 0.78, PIVOT[1], POST_Z), (x + sx * 0.78, PIVOT[1], POST_Z), 0.56, 0.56, 12, T["copper_dk"])

    # Ground concrete tie-beams (kept low: top y = -0.35 so d = 10.85 > 10.3, clear of swing!)
    s.box((6.8, 0.60, 0.92), (0.0, GROUND + 0.30, FOOT_Z), T["stone_lt"])
    s.box((6.2, 0.60, 0.96), (0.0, GROUND + 0.30, POST_Z), T["stone_lt"])
    s.box((6.24, 0.06, 1.00), (0.0, GROUND + 0.56, POST_Z), T["stone_dk"])

    # Thick hammered-copper main pivot axle with outer iron retaining caps & inner thrust collars
    pk.tube(s, (-3.88, PIVOT[1], PIVOT[2]), (3.88, PIVOT[1], PIVOT[2]), 0.34, 0.34, 12, T["copper"])
    for sx in (-1, 1):
        pk.tube(s, (sx * 3.84, PIVOT[1], PIVOT[2]), (sx * 3.96, PIVOT[1], PIVOT[2]), 0.42, 0.38, 12, T["iron_hi"])
        pk.tube(s, (sx * 1.12, PIVOT[1], PIVOT[2]), (sx * 1.32, PIVOT[1], PIVOT[2]), 0.46, 0.46, 12, T["copper_hi"])


def arm(s):
    # Flanged dark-iron I-beam throwing girder (z = -9.90..+6.60)
    s.box((0.68, 0.16, 16.5), (0.0, 0.28, -1.65), T["iron"])
    s.box((0.68, 0.16, 16.5), (0.0, -0.28, -1.65), T["iron"])
    s.box((0.30, 0.44, 16.5), (0.0, 0.0, -1.65), T["iron_hi"])

    # Bolted vertical web stiffener collars along the girder
    for z in (-7.6, -5.6, -3.6, -1.6, 1.6, 3.6, 5.4):
        s.box((0.76, 0.78, 0.18), (0.0, 0.0, z), T["iron_rim"])

    # Heavy central forged-iron pivot yoke & hammered-copper journal barrel at z = 0
    pk.tube(s, (-0.86, 0.0, 0.0), (0.86, 0.0, 0.0), 0.56, 0.56, 12, T["copper"])
    for sx in (-1, 1):
        s.box((0.18, 1.06, 1.24), (sx * 0.54, 0.0, 0.0), T["iron_hi"])
        pk.tube(s, (sx * 0.84, 0.0, 0.0), (sx * 0.94, 0.0, 0.0), 0.62, 0.62, 12, T["copper_dk"])

    # King-post pulley bracket & twin angled hammered-copper tension tie-rods (y <= +1.42)
    for sx in (-1, 1):
        pk.strut(s, (sx * 0.26, 0.34, -1.05), (sx * 0.16, 1.28, -1.05), 0.16, 0.16, T["iron_hi"])
    # Circular copper pulley sheave at king-post apex
    pk.tube(s, (-0.18, 1.24, -1.05), (0.18, 1.24, -1.05), 0.24, 0.24, 10, T["copper"])
    for sx in (-1, 1):
        pk.tube(s, (sx * 0.14, 1.24, -1.05), (sx * 0.22, 0.34, -9.20), 0.055, 0.055, 6, T["copper_dk"])
        pk.tube(s, (sx * 0.14, 1.24, -1.05), (sx * 0.22, 0.34, 6.45), 0.055, 0.055, 6, T["copper_dk"])

    # 3-course stacked sandstone-concrete counterweight (z = 6.55..10.05, y = -1.32..+0.42, total y-span <= 2.8 < 3.0)
    for idx, (yc, h, tone) in enumerate((
        (-1.04, 0.54, "stone_mid"),
        (-0.46, 0.54, "stone_lt"),
        (0.12, 0.54, "stone_mid"),
    )):
        w = 1.98 - 0.04 * idx
        l = 3.46 - 0.04 * idx
        s.box((w, h, l), (0.0, yc, 8.30), T[tone])
    # Recessed dark mortar joints between counterweight courses
    for yj in (-0.75, -0.17):
        s.box((1.88, 0.06, 3.36), (0.0, yj, 8.30), T["stone_dk"])
    # Twin riveted hammered-copper counterweight binding straps + longitudinal copper tie-bars
    for z in (7.02, 9.58):
        s.box((2.10, 1.84, 0.24), (0.0, -0.45, z), T["copper"])
        s.box((2.14, 0.22, 0.30), (0.0, 0.42, z), T["copper_hi"])
    for sx in (-1, 1):
        s.box((0.12, 0.22, 3.58), (sx * 1.02, -0.45, 8.30), T["copper_dk"])
        # Forged-iron clevis hanger cheeks linking beam tail to counterweight top
        s.box((0.16, 0.56, 0.56), (sx * 0.52, 0.28, 7.02), T["iron_hi"])
        s.box((0.16, 0.56, 0.56), (sx * 0.52, 0.28, 9.58), T["iron_hi"])

    # Curved riveted hammered-copper hemispherical throwing scoop at -Z tip (z = -10.05..-8.10)
    curved_scoop(s, -10.05, -8.10, -0.10, 0.86, 0.72, 8, T["copper"], T["copper_dk"])
    # Heavy forged-iron dorsal scoop mounting saddle & tip reinforcement band
    s.box((1.78, 0.16, 0.34), (0.0, -0.08, -8.35), T["iron_hi"])
    s.box((1.78, 0.16, 0.34), (0.0, -0.08, -9.80), T["iron_hi"])
    s.box((0.80, 0.38, 1.92), (0.0, 0.12, -9.08), T["iron"])


def detail1(s):
    for sx in (-1, 1):
        x = sx * POST_X
        # Vertical I-beam flange rivets (front & outer cheeks)
        for row in range(9):
            y = 1.4 + row * 0.96
            pk.hexstud(s, (x - sx * 0.28, y, POST_Z + 0.55), (0, 0, 1), 0.06, 0.05, T["iron_rim"])
            pk.hexstud(s, (x + sx * 0.28, y, POST_Z + 0.55), (0, 0, 1), 0.06, 0.05, T["iron_rim"])
        # Pillow-block cap heavy anchor bolts
        for dx in (-0.48, 0.48):
            for dz in (-0.48, 0.48):
                pk.hexstud(s, (x + dx, 11.24, POST_Z + dz), (0, 1, 0), 0.075, 0.06, T["copper_dk"])
        # Bearing journal side bolts
        for dz in (-0.52, 0.52):
            pk.hexstud(s, (x + sx * 0.70, 10.42, POST_Z + dz), (sx, 0, 0), 0.08, 0.06, T["iron_rim"])
        # Concrete pier post-shoe anchor bolts
        for dx in (-0.56, 0.56):
            for dz in (-0.56, 0.56):
                pk.hexstud(s, (x + dx, GROUND + 1.88, POST_Z + dz), (0, 1, 0), 0.065, 0.055, T["iron_rim"])


def detail2(s):
    for sx in (-1, 1):
        x = sx * POST_X
        # Maintenance climbing ladder rungs along front face of each tower
        for k in range(8):
            s.box((0.64, 0.07, 0.08), (x, 2.0 + k * 0.96, POST_Z + 0.58), T["iron_rim"])
        # Riveted copper builder's nameplate on tower front
        s.box((0.56, 0.36, 0.04), (x, 5.4, POST_Z + 0.56), T["copper"])
        # Rear pier anchor bolts
        for dz in (-0.42, 0.42):
            pk.hexstud(s, (x * 1.08 + dz, GROUND + 1.21, FOOT_Z), (0, 1, 0), 0.07, 0.055, T["iron_rim"])
        # Rust runoff streaks on front concrete pier
        for k in range(3):
            s.box((0.045, 0.95, 0.04), (x + (k - 1) * 0.34, GROUND + 0.95, POST_Z + 0.87), T["rust"])


def check_frame(s):
    lo, hi = pk.bounds(s)
    assert abs(lo[1] - GROUND) < 0.06 and abs(hi[1] - POST_TOP) < 0.4 and 6.0 <= hi[0] - lo[0] <= 8.0, ("frame bounds", lo, hi)
    for x, y, z in s.verts:
        d = math.hypot(y - PIVOT[1], z - PIVOT[2])
        assert not (abs(x) < 1.4 and 1.4 < d < 10.3), ("frame stands in the arm's swing", (x, y, z), d)
        assert not (z > -4.5 and y < -0.45), ("frame stands in the launch ring", (x, y, z))


def check_arm(s):
    lo, hi = pk.bounds(s)
    assert abs(lo[2] + 10.0) < 0.3 and abs(hi[2] - 10.0) < 0.3 and hi[0] - lo[0] < 3.0 and hi[1] - lo[1] < 3.0, ("arm bounds", lo, hi)
    assert abs(lo[0] + hi[0]) < 0.1, "arm is not centred in x"
    for x, y, z in s.verts:
        assert abs(x) < POST_X - 0.55 - 0.3, ("arm too wide for the towers", x)


def main():
    _setup_polish()
    args = pk.options()
    frame_s = pk.build("trebuchet", base, "landform")
    check_frame(frame_s)
    arm_s = pk.build("trebuchet_arm", arm, "detail")
    check_arm(arm_s)
    for name, fn in (("trebuchet_detail1", detail1), ("trebuchet_detail2", detail2)):
        pk.inside(pk.build(name, fn, "detail"), [frame_s])
    pk.export("trebuchet", base, "landform", args.out_dir, args.count_only, check_frame)
    pk.export("trebuchet_arm", arm, "detail", args.out_dir, args.count_only, check_arm)
    pk.export("trebuchet_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("trebuchet_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
