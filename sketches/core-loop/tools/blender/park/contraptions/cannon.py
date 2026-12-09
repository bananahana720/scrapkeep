"""Headless recipe for the cannon skin: cannon.glb, cannon_detail1.glb, cannon_detail2.glb (KC9, PARK.md section 4, recipe
`cannon`; the launcher row's style `cannon`).

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`contraption_cannon_ref.png`):
- Deep concave hollow barrel bore behind a thick beveled cast-iron muzzle reinforcement collar
- Stave-ribbed dark-iron barrel wrapped by 3 stepped riveted hammered-copper barrel hoops and
  longitudinal recoil slide rails
- Flanged dark-iron A-frame trunnion cheeks with triangular gusset webs, bolted base footplates,
  riveted elevation gear quadrant arcs, and large concentric hammered-copper trunnion axle bosses
- Coursed sandstone-concrete masonry breech abutment block with recessed mortar reveals, chamfered
  breech recoil blocks, and twin vertical riveted hammered-copper tension tie-straps
- Chipped, stepped sandstone-concrete base plinth slab staying strictly behind the launch ring (z <= -4.1)

Origin at launcher mouth point (ground y = -1.0), +Y up, +Z aim. Class `landform` base, `detail` shells.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/contraptions/cannon.py [-- --out-dir DIR] [--count-only]
"""
import math
from pathlib import Path
import sys

from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _park as pk
import polish

T = {
    **pk.TONES,
    "slab_lt": "b9ae97",
    "slab_mid": "9f9683",
    "slab_dk": "6d685c",
    "iron": "2b2825",
    "iron_hi": "433e39",
    "iron_rim": "58524b",
    "copper": "b77843",
    "copper_hi": "ca8d58",
    "copper_dk": "855029",
    "bore_soot": "0e0f0f",
    "bore_rust": "2d1a14",
}

D = Vector((0.0, 0.9, 1.0)).normalized()
U = Vector((1.0, 0.0, 0.0))
V = D.cross(U).normalized()
C = Vector((0.0, 2.0, -5.0))
GROUND = -1.0
S_BREECH, S_MUZZLE = -2.0, 4.0


def _setup_polish():
    polish.enable(
        detail=1,
        bevel=0.035,
        bevel_angle=34.0,
        bevel_min=0.22,
        subsurf=0,
        ao=True,
        ao_rays=24,
        ao_reach=0.20,
        ao_strength=0.44,
        edge=0.18,
        **pk.kit.BAKE,
    )
    pk.kit.FINISH.update({
        "cannon": {"bevel": 0.035, "subsurf": 0},
        "cannon_detail1": {"bevel": 0.0, "subsurf": 0},
        "cannon_detail2": {"bevel": 0.0, "subsurf": 0},
    })


def r_at(s_):
    return 2.4 + 0.1 * s_


def at(s_):
    return C + D * s_


def hollow_barrel(s, n=20):
    """Watertight thick-walled inclined cannon barrel with beveled muzzle collar and deep hollow bore."""
    aa = pk.around(n)
    # Profile as (axial s_, radius, color): closed outer breech -> barrel -> stepped muzzle lip -> deep soot bore -> breech plug
    r_m = r_at(S_MUZZLE)
    r_b = r_at(S_BREECH)
    prof = [
        (S_BREECH, 0.45, T["iron"]),
        (S_BREECH, r_b, T["iron"]),
        (S_MUZZLE - 0.56, r_at(S_MUZZLE - 0.56), T["iron"]),
        (S_MUZZLE - 0.48, r_m + 0.14, T["iron_hi"]),
        (S_MUZZLE - 0.06, r_m + 0.16, T["iron_hi"]),
        (S_MUZZLE, r_m + 0.04, T["iron_rim"]),
        (S_MUZZLE, 2.16, T["iron_rim"]),
        (S_MUZZLE - 0.18, 2.04, T["bore_rust"]),
        (S_MUZZLE - 3.35, 1.78, T["bore_soot"]),
        (S_MUZZLE - 3.42, 0.25, T["bore_soot"]),
    ]
    verts = []
    colors = []
    for s_, r, col in prof:
        centre = at(s_)
        for a in aa:
            p = centre + (U * math.cos(a) + V * math.sin(a)) * r
            verts.append(tuple(p))
            colors.append(col)
    faces = []
    k_n = len(prof)
    for k in range(k_n - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    # Cap both inner breech core ends cleanly
    faces.append(tuple(reversed(range(n))))
    faces.append(tuple(range((k_n - 1) * n, k_n * n)))
    s.add(verts, faces, colors=colors)


def gear_quadrant(s, x, r_in, r_out, thick, a0, a1, teeth, color):
    """Watertight elevation gear quadrant sector in the YZ plane about trunnion pivot C."""
    steps = teeth * 2
    pts = []
    for k in range(steps + 1):
        a = a0 + (a1 - a0) * k / steps
        # Alternate outer radius for crisp gear teeth
        ro = r_out + (0.14 if k % 2 == 1 and k < steps else 0.0)
        ca, sa = math.cos(a), math.sin(a)
        pts.append((C.y + r_in * sa, C.z + r_in * ca, C.y + ro * sa, C.z + ro * ca))
    verts = []
    for yi, zi, yo, zo in pts:
        for lx, ly, lz in (
            (x - thick / 2, yi, zi),
            (x - thick / 2, yo, zo),
            (x + thick / 2, yo, zo),
            (x + thick / 2, yi, zi),
        ):
            verts.append((lx, ly, lz))
    faces = []
    for k in range(steps):
        for m in range(4):
            nm = (m + 1) % 4
            faces.append((k * 4 + m, k * 4 + nm, (k + 1) * 4 + nm, (k + 1) * 4 + m))
    faces.append((3, 2, 1, 0))
    last = steps * 4
    faces.append((last, last + 1, last + 2, last + 3))
    s.add(verts, faces, color)


def base(s):
    # Stepped sandstone-concrete base plinth slab (stays strictly behind z = -4.15)
    s.box((9.2, 0.56, 7.9), (0.0, GROUND + 0.28, -8.15), T["slab_lt"])
    s.box((8.6, 0.28, 7.3), (0.0, GROUND + 0.68, -8.15), T["slab_mid"])
    # Subtle stone relief edge joints on base plinth
    for x in (-2.4, 2.4):
        s.box((0.08, 0.58, 7.94), (x, GROUND + 0.29, -8.15), T["slab_dk"])

    # Coursed sandstone-concrete breech abutment block (3 stepped masonry courses)
    courses = [
        (GROUND + 0.82, 1.05, 4.75, 4.75, T["slab_mid"]),
        (GROUND + 1.92, 1.05, 4.58, 4.60, T["slab_lt"]),
        (GROUND + 3.02, 0.96, 4.42, 4.44, T["slab_mid"]),
    ]
    for y0, h, w, d, col in courses:
        s.box((w, h, d), (0.0, y0 + h * 0.5, -7.35), col)
        s.box((w - 0.16, 0.08, d - 0.16), (0.0, y0 + h + 0.03, -7.35), T["slab_dk"])

    # Chamfered dark-iron breech recoil abutment cheek blocks on rear corners
    for sx in (-1, 1):
        s.box((0.75, 2.85, 1.05), (sx * 2.15, 0.85, -9.28), T["iron"])
        s.box((0.55, 0.45, 4.78), (sx * 1.95, 2.55, -7.35), T["iron_hi"])

    # Twin heavy vertical hammered-copper tension tie-straps wrapping the breech abutment
    for z in (-8.85, -5.95):
        s.box((4.90, 3.38, 0.36), (0.0, 0.92, z), T["copper_dk"])
        s.box((4.96, 0.24, 0.44), (0.0, 2.66, z), T["copper"])
        for sx in (-1, 1):
            s.box((0.46, 0.42, 0.66), (sx * 2.55, GROUND + 0.95, z), T["iron_hi"])

    # Hollow beveled cast-iron cannon barrel with deep bore
    hollow_barrel(s, n=20)

    # 3 stepped HOLLOW riveted hammered-copper reinforcing hoops (inner radius strictly outside bore!)
    aa = pk.around(20)
    n_h = 20

    def hollow_hoop(s0, s1, r_in_off, r_out_off, col):
        prof_h = [
            (s0, r_at(s0) + r_in_off),
            (s1, r_at(s1) + r_in_off),
            (s1, r_at(s1) + r_out_off),
            (s0, r_at(s0) + r_out_off),
        ]
        hv = [tuple(at(sp) + (U * math.cos(a) + V * math.sin(a)) * rp) for sp, rp in prof_h for a in aa]
        hf = [
            (k * n_h + i, k * n_h + (i + 1) % n_h, ((k + 1) % 4) * n_h + (i + 1) % n_h, ((k + 1) % 4) * n_h + i)
            for k in range(4) for i in range(n_h)
        ]
        s.add(hv, hf, col)

    for s_ in (-1.05, 0.95, 2.85):
        hollow_hoop(s_ - 0.28, s_ + 0.28, -0.06, 0.16, T["copper"])
        hollow_hoop(s_ - 0.36, s_ - 0.29, -0.06, 0.10, T["iron_hi"])
        hollow_hoop(s_ + 0.29, s_ + 0.36, -0.06, 0.10, T["iron_hi"])
        # Rivet studs baked right on each copper hoop so they read at all distances
        for k in range(8):
            a = math.tau * k / 8
            nrm = U * math.cos(a) + V * math.sin(a)
            pk.hexstud(s, tuple(at(s_) + nrm * (r_at(s_) + 0.15)), tuple(nrm), 0.08, 0.07, T["copper_dk"])

    # Longitudinal dark-iron barrel recoil stave ribs (top and upper diagonals)
    for ang_deg in (45, 90, 135):
        a = math.radians(ang_deg)
        rad_dir = U * math.cos(a) + V * math.sin(a)
        p0 = at(S_BREECH + 0.4) + rad_dir * (r_at(S_BREECH + 0.4) + 0.05)
        p1 = at(S_MUZZLE - 0.6) + rad_dir * (r_at(S_MUZZLE - 0.6) + 0.05)
        pk.strut(s, p0, p1, 0.26, 0.22, T["iron_hi"])

    # Flanged dark-iron A-frame trunnion cheeks, bolted baseplates, gussets & elevation gear quadrants
    for sx in (-1, 1):
        x = sx * 3.12
        # Heavy bolted baseplate sitting cleanly on upper plinth (z stops at -4.25, clear of launch ring!)
        s.box((1.35, 0.44, 4.10), (x, GROUND + 0.98, -6.30), T["iron_hi"])
        # Front & rear raked A-frame girder legs (flanged)
        pk.strut(s, (x, GROUND + 1.15, -7.65), (x, 2.05, -5.00), 0.72, 0.82, T["iron"])
        pk.strut(s, (x, GROUND + 1.15, -4.45), (x, 2.05, -5.00), 0.72, 0.82, T["iron"])
        # Side gusset stiffener plate bridging the A-frame throat
        s.box((0.26, 1.55, 2.15), (x + sx * 0.22, 0.78, -5.82), T["iron_hi"])
        # Heavy bolted trunnion pillow-block bearing housing + cap
        s.box((1.05, 1.72, 1.72), (x, 2.02, -5.00), T["iron_hi"])
        s.box((1.16, 0.34, 1.88), (x, 2.90, -5.00), T["iron_rim"])
        # Elevation gear quadrant arc linking trunnion mount to underside barrel recoil lug
        gear_quadrant(s, sx * 2.52, 1.75, 2.38, 0.24, math.radians(-150), math.radians(-85), 6, T["iron_hi"])

    # Split exterior hammered-copper trunnion axle stub pins (stay strictly outside barrel wall so bore stays 100% unobstructed!)
    for sx in (-1, 1):
        pk.tube(s, (sx * 2.28, C.y, C.z), (sx * 3.92, C.y, C.z), 0.48, 0.48, 12, T["copper"])
        pk.tube(s, (sx * 3.65, C.y, C.z), (sx * 4.02, C.y, C.z), 0.64, 0.56, 12, T["copper_hi"])
        pk.tube(s, (sx * 4.00, C.y, C.z), (sx * 4.10, C.y, C.z), 0.30, 0.26, 8, T["iron_hi"])


def detail1(s):
    # Trunnion cheek plate & pillow-block bolts
    for sx in (-1, 1):
        for row in range(3):
            for col in range(2):
                pk.hexstud(s, (sx * 3.64, 1.45 + row * 0.55, -5.0 + (col - 0.5) * 0.9), (sx, 0, 0), 0.085, 0.075, T["copper_dk"])
        for col in (-0.55, 0.55):
            pk.hexstud(s, (sx * 3.12, 3.07, -5.0 + col), (0, 1, 0), 0.09, 0.08, T["copper"])
        # Base footplate anchor bolts
        for k in range(5):
            for dx in (-0.42, 0.42):
                pk.hexstud(s, (sx * 3.12 + dx, GROUND + 1.20, -7.95 + k * 0.82), (0, 1, 0), 0.075, 0.065, T["iron_rim"])
    # Barrel copper hoop perimeter rivets (3 hoops x 10 rivets)
    for s_ in (-1.05, 0.95, 2.85):
        for k in range(10):
            a = math.tau * k / 10
            n = U * math.cos(a) + V * math.sin(a)
            pk.hexstud(s, tuple(at(s_) + n * (r_at(s_) + 0.15)), tuple(n), 0.075, 0.065, T["copper_dk"])
    # Breech tie-strap flange bolts
    for sx in (-1, 1):
        for z in (-8.85, -5.95):
            for y in (0.35, 1.35, 2.25):
                pk.hexstud(s, (sx * 2.45, y, z), (sx, 0, 0), 0.075, 0.065, T["copper"])


def detail2(s):
    # Rear masonry form-tie sockets & rust runoff streaks
    for k in range(10):
        s.box((0.15, 0.15, 0.03), (-1.65 + (k % 5) * 0.825, 0.25 + (k // 5) * 1.45, -9.66), T["charcoal"])
    for sx in (-1, 1):
        pk.ring_y(s, 0.14, 0.34, 2.86, 3.00, 8, T["iron"], at=(sx * 1.35, -7.35))
        s.box((1.15, 0.18, 0.72), (sx * 3.45, GROUND + 0.76, -4.65), T["slab_dk"])
    # Muzzle soot patina collar & top iron sight post
    pk.tube(s, at(S_MUZZLE - 0.82), at(S_MUZZLE - 0.58), r_at(S_MUZZLE - 0.7) + 0.03, r_at(S_MUZZLE - 0.58) + 0.03, 16, T["varnish"])
    pk.tube(s, (0.0, 2.65, -6.2), (0.0, 3.05, -6.2), 0.20, 0.16, 8, T["copper"])
    for k in range(5):
        s.box((0.11, 1.0 - 0.1 * k, 0.04), (-1.8 + k * 0.9, 1.05, -9.67), T["rust"])


def check_base(s):
    lo, hi = pk.bounds(s)
    assert abs(lo[1] - GROUND) < 0.06, ("cannon does not stand on the ground", lo[1])
    assert hi[1] > 4.0 and abs((lo[0] + hi[0]) / 2) < 0.2 and hi[2] > -4.0 and lo[2] < -6.0, ("cannon bounds", lo, hi)
    for x, y, z in s.verts:
        assert y >= GROUND - 0.06, ("part below the ground", (x, y, z))
        assert not (z > -4.05 and y < -0.45), ("something stands inside the launch ring", (x, y, z))


def main():
    _setup_polish()
    args = pk.options()
    base_s = pk.build("cannon", base, "landform")
    check_base(base_s)
    for name, fn in (("cannon_detail1", detail1), ("cannon_detail2", detail2)):
        pk.inside(pk.build(name, fn, "detail"), [base_s])
    pk.export("cannon", base, "landform", args.out_dir, args.count_only, check_base)
    pk.export("cannon_detail1", detail1, "detail", args.out_dir, args.count_only)
    pk.export("cannon_detail2", detail2, "detail", args.out_dir, args.count_only)


if __name__ == "__main__":
    main()
