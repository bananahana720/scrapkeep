"""Wind collectors, salvage kites and the ferry undercarriage, in Godot metres.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/park/highdraft_fleet.py
The tug faces +Z. The ferry cradle hangs below a 14 x 2 x 14 m moving deck.
"""
import math
from pathlib import Path
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from skyislands import MODELS, Surf, col, dim, export

DARK = col("203244")
PETROL = col("306375")
TRIM = col("f6c373")
COPPER = col("b35a35")
CLOTH = col("fff1c3")
SAFFRON = col("ff7528")
GLASS = col("6bd7d8")

# Weathered timber/cloth/iron palette for horizon wind wheels (zero pastel, zero flat disc).
TIMBER = col("84725c")
TIMBER_LT = col("a08d72")
TIMBER_DK = col("6c5e4d")
SAIL = col("d8c9aa")
SAIL_OCHRE = col("c2a778")
SAIL_DK = col("9c8664")
IRON = col("6b6259")
IRON_DK = col("5a534b")
RUST = col("9c5b37")
ROPE = col("6b5d4c")
STONE = col("8a7661")
STONE_DK = col("6c5b4b")
LAMP = col("ff9d2e")

HARP_A_HUB_Y = 38.0
HARP_B_HUB_Y = 42.0


def fan(s, at, radius):
    """Bell-mouthed engine, sunken blades and a copper rim."""
    x, y, z = at

    def point(t, r, h):
        return x + radius*r*math.cos(t), y + radius*h, z + radius*r*math.sin(t)

    for i in range(12):
        a, b = i*math.tau/12, (i+1)*math.tau/12
        lip = (point(a, .91, -.35), point(a, 1, .18), point(a, .72, .21), point(a, .64, -.24))
        rim = (point(b, .91, -.35), point(b, 1, .18), point(b, .72, .21), point(b, .64, -.24))
        for k, shade in enumerate((PETROL if i % 3 else COPPER, TRIM, DARK, DARK)):
            j = (k+1) % 4
            s.poly([lip[k], rim[k], rim[j], lip[j]], shade, inside=point((a+b)*.5, .8, -.06))
        if i % 2 == 0:
            s.poly([point(a, .06, 0), point(a+.2, .76, -.1), point(b+.4, .73, .05)], GLASS, up=(0, 1, 0))
    s.cone((x, y-radius*.25, z), radius*.24, radius*.54, 6, COPPER, r_top=radius*.15, base=True)


def ferry():
    s = Surf("Cradle")
    for side in (-1, 1):
        for a in (-1, 1):
            fan(s, (side*4.73, -1.43, a*4.76), 2.37)
            s.box((side*4.7, -.94, a*6.99), (4.54, 1.25, .18), PETROL)
            for i in (-1, 1):
                s.box((side*4.7+i*1.56, -.88, a*7.13), (.32, 1.18, .21), TRIM)
        s.box((side*6.95, -.9, 0), (.32, 1.13, 13.4), DARK)
        for z in (-4.6, 0, 4.6):
            s.box((side*7.06, -1.08, z), (.22, 1.55, 1.04), COPPER)
            s.box((side*7.2, -.7, z), (.14, .52, .67), GLASS)
        s.rope((side*6.8, -.73, 0), (side*1.6, -3.35, 0), .9, .55, COPPER)
    s.cone((0, -3.44, 0), 2.7, 2.54, 8, PETROL, r_top=4.04, base=True)
    s.cone((0, -3.8, 0), 1.55, .51, 8, TRIM, r_top=2.66, base=True)
    return s


def kite():
    """Weathered timber-framed linen & ochre canvas wind-barge (no saffron, no teal, no petrol)."""
    s = Surf("Salvager")
    previous = None
    for z, y, r, shade in [(-7, .5, .48, TIMBER_DK), (-4, 0, 1.68, TIMBER),
                            (1, -.3, 2.05, TIMBER_DK), (4, -.03, 1.81, TIMBER),
                            (5.3, .36, 1.1, IRON), (6.6, 1.1, .3, IRON_DK)]:
        ring = [(x*r, y+h*r, z) for x, h in [(-1, .5), (1, .5), (.86, -.2), (.34, -.88), (-.34, -.88), (-.86, -.2)]]
        if previous:
            s.ring_solid(previous, ring, shade, caps=(z == -4, z == 6.6))
        previous = ring
    # Iron-rimmed cockpit cupola & wooden spar keel (zero teal glass!)
    s.cone((0, .2, 2.3), 1.85, 1.54, 8, IRON_DK, r_top=1.43)
    s.cone((0, 1.66, 2.3), 1.58, .42, 8, TIMBER, r_top=1.26)
    for side in (-1, 1):
        # Timber outrigger boom bracing twin wooden lift rotors
        _beam(s, (0, .18, .6), (side*6.5, 1.5, .1), .38, .46, TIMBER_DK)
        _beam(s, (side*6.2, 1.52, .24), (side*6.2, 1.52, 2.1), .28, .28, IRON)
        # Wooden four-blade pinwheel rotor inside simple iron ring
        for k in range(4):
            ang = k * math.tau / 4.0 + side * 0.25
            _beam(s, (side*6.2, 1.52, .24),
                  (side*6.2 + math.cos(ang)*2.1, 1.52, .24 + math.sin(ang)*2.1), .22, .12, SAIL_DK)
        prev = None
        for i, (x, y, fore, aft) in enumerate([(0, 6.4, 4.7, -5.4), (1.7, 6.5, 4.2, -5.1),
                (4, 6.1, 3.4, -5.3), (7.2, 5.7, 2.5, -6.5), (8.1, 5.3, 2.1, -6.8),
                (10.7, 4.2, .5, -7.7), (12.5, 3.1, -1, -8.2), (14.8, 1.1, -6.2, -9.8)]):
            rib = [(side*x, y-1.1, fore), (side*x, y, fore*.65+aft*.35),
                   (side*x, y-.4, fore*.25+aft*.75), (side*x, y-1.44, aft)]
            if prev:
                shade = (SAIL, SAIL_OCHRE, SAIL, SAIL_OCHRE, SAIL_DK, SAIL, TIMBER_LT)[i-1]
                for k in range(3):
                    paint = dim(shade, (1.0, .92, .78)[k])
                    s.poly([prev[k], prev[k+1], rib[k+1], rib[k]], paint, up=(0, 1, 0))
                _beam(s, prev[0], rib[0], .18, .20, TIMBER_DK)
            if i in (2, 4, 6):
                _beam(s, rib[0], (side*1.65, .03, 1.9), .12, .12, ROPE)
                _beam(s, rib[-1], (side, .1, -4), .12, .12, ROPE)
            prev = rib
        for z in (-2.65, 1.0):
            _beam(s, (side*1.63, -.31, z), (side*1.48, -4.28, z), .14, .14, ROPE)
        s.box((side*1.33, -4.73, -.85), (.32, 1.62, 4.61), TIMBER_LT)
    # Slung timber cargo crate under the hull with iron corner straps
    s.box((0, -4.92, -.82), (2.8, 1.45, 4.4), TIMBER)
    s.box((0, -4.85, -.8), (2.92, 1.42, .59), IRON)
    _beam(s, (0, .28, -.33), (0, 6.57, -.33), .26, .28, TIMBER_DK)
    return s


def _jitter(seed, k, amp=0.25):
    return (math.sin(seed * 12.9898 + k * 78.233) * 43758.5453 % 1.0 - 0.5) * 2.0 * amp


def _beam(s, a, b, half_w, half_d, color):
    """Square timber/iron strut from a to b with end caps."""
    ax, ay, az = a
    bx, by, bz = b
    dx, dy, dz = bx - ax, by - ay, bz - az
    ln = math.sqrt(dx * dx + dy * dy + dz * dz)
    if ln < 1e-4:
        return
    fx, fy, fz = dx / ln, dy / ln, dz / ln
    # Pick a stable perpendicular basis
    ux, uy, uz = (0.0, 0.0, 1.0) if abs(fz) < 0.85 else (1.0, 0.0, 0.0)
    rx = fy * uz - fz * uy
    ry = fz * ux - fx * uz
    rz = fx * uy - fy * ux
    rl = math.sqrt(rx * rx + ry * ry + rz * rz)
    rx, ry, rz = rx / rl, ry / rl, rz / rl
    vx = ry * fz - rz * fy
    vy = rz * fx - rx * fz
    vz = rx * fy - ry * fx
    offs = [
        (-rx * half_w - vx * half_d, -ry * half_w - vy * half_d, -rz * half_w - vz * half_d),
        (rx * half_w - vx * half_d, ry * half_w - vy * half_d, rz * half_w - vz * half_d),
        (rx * half_w + vx * half_d, ry * half_w + vy * half_d, rz * half_w + vz * half_d),
        (-rx * half_w + vx * half_d, -ry * half_w + vy * half_d, -rz * half_w + vz * half_d),
    ]
    r0 = [(ax + ox, ay + oy, az + oz) for ox, oy, oz in offs]
    r1 = [(bx + ox, by + oy, bz + oz) for ox, oy, oz in offs]
    s.ring_solid(r0, r1, color, caps=(True, True))


def _sail_quad(s, p0, p1, p2, p3, sag, color, double=False):
    """Slightly bellied sailcloth panel (single thin shell with wind_fleet cull_disabled)."""
    def mid(a, b, t):
        return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)
    # Two-quad sag for readable belly against horizon light
    m01 = mid(p0, p1, 0.5)
    m32 = mid(p3, p2, 0.5)
    m01 = (m01[0], m01[1], m01[2] - sag)
    m32 = (m32[0], m32[1], m32[2] - sag)
    s.poly([p0, m01, m32, p3], color, up=(0, 0, 1))
    s.poly([m01, p1, p2, m32], dim(color, 0.90), up=(0, 0, 1))
    if double:
        s.poly([p0, p3, m32, m01], dim(color, 0.85), up=(0, 0, -1))


def _lamp_box(s, at, r=1.05):
    """Single warm amber caged beacon lamp."""
    x, y, z = at
    s.box((x, y - r * 0.7, z), (r * 1.4, r * 0.35, r * 1.4), IRON_DK)
    s.box((x, y + r * 0.9, z), (r * 1.6, r * 0.32, r * 1.6), IRON)
    s.box((x, y - r * 0.35, z), (r * 1.05, r * 1.25, r * 1.05), LAMP)


def _drum_and_cable(s, at, r, length, cable_end, stay_end=None):
    """Winding rope drum with wound cable coil and diagonal load cable heading away."""
    x, y, z = at
    _beam(s, (x - length * 0.55, y, z), (x + length * 0.55, y, z), r * 0.24, r * 0.24, IRON)
    s.cone((x - length * 0.44, y, z), r * 1.15, length * 0.14, 8, TIMBER_DK, r_top=r * 1.15, base=True)
    # Build horizontal drum cylinder with ring_solid
    segs = 8
    r0 = [(x - length * 0.38, y + math.cos(i * math.tau / segs) * r, z + math.sin(i * math.tau / segs) * r) for i in range(segs)]
    r1 = [(x + length * 0.38, y + math.cos(i * math.tau / segs) * r, z + math.sin(i * math.tau / segs) * r) for i in range(segs)]
    s.ring_solid(r0, r1, ROPE, caps=(True, True))
    for sx in (-1, 1):
        fl0 = [(x + sx * length * 0.38, y + math.cos(i * math.tau / segs) * (r * 1.26), z + math.sin(i * math.tau / segs) * (r * 1.26)) for i in range(segs)]
        fl1 = [(x + sx * length * 0.48, y + math.cos(i * math.tau / segs) * (r * 1.26), z + math.sin(i * math.tau / segs) * (r * 1.26)) for i in range(segs)]
        s.ring_solid(fl0, fl1, TIMBER, caps=(True, True))
    # Load cable leaving the drum tangentially into the valley/rock anchor
    _beam(s, (x, y + r * 0.72, z - r * 0.55), cable_end, 0.26, 0.26, ROPE)
    if stay_end is not None:
        _beam(s, (x, y - r * 0.4, z + r * 0.6), stay_end, 0.22, 0.22, ROPE)


def harp_a_wheel(far=False):
    """Variant A (Hama noria): 48 m timber wheel, paired crossing spokes offset near the hub,
    short-plank rim slightly out of true, canvas vanes half-reefed on some arms."""
    s = Surf("WindHarpA_Far_Rotor" if far else "WindHarpA_Rotor")
    hy = HARP_A_HUB_Y
    r_out = 24.0
    r_in = 22.0
    r_hub = 2.7
    segs = 12 if far else 20

    # Massive iron-banded timber hub
    hr0 = [(math.cos(i * math.tau / 8) * r_hub, hy + math.sin(i * math.tau / 8) * r_hub, -3.2) for i in range(8)]
    hr1 = [(math.cos(i * math.tau / 8) * r_hub, hy + math.sin(i * math.tau / 8) * r_hub, 3.2) for i in range(8)]
    s.ring_solid(hr0, hr1, IRON, caps=(True, True))

    # Double rim built of short staggered planks (front + back planes)
    z_planes = (0.0,) if far else (-1.85, 1.85)
    for zp in z_planes:
        for i in range(segs):
            a = i * math.tau / segs
            b = (i + 1) * math.tau / segs
            # Hand-built radial wobble ("a little out of true")
            dr0 = _jitter(i, 1 + int(zp), 0.28)
            dr1 = _jitter(i + 1, 1 + int(zp), 0.28)
            ri = r_in + dr0
            ro = r_out + dr1
            rim_col = TIMBER_LT if i % 4 == 0 else (TIMBER_DK if i % 3 == 0 else TIMBER)
            p_a = (math.cos(a) * (ri + ro) * 0.5, hy + math.sin(a) * (ri + ro) * 0.5, zp)
            p_b = (math.cos(b) * (ri + ro) * 0.5, hy + math.sin(b) * (ri + ro) * 0.5, zp)
            _beam(s, p_a, p_b, 1.85 if not far else 2.15, 1.25 if not far else 1.45, rim_col)
            if not far and i % 2 == 0:
                # Radial iron splice strap hugging adjacent short planks cleanly
                p_m0 = (math.cos(a) * (ri - 0.35), hy + math.sin(a) * (ri - 0.35), zp + (1.35 if zp > 0 else -1.35))
                p_m1 = (math.cos(a) * (ro + 0.35), hy + math.sin(a) * (ro + 0.35), zp + (1.35 if zp > 0 else -1.35))
                _beam(s, p_m0, p_m1, 0.52, 0.28, RUST if i % 6 == 0 else IRON)
            if not far and i % 2 == 1:
                # Transverse rim strut joining front & back wooden rims
                _beam(s, (math.cos(a) * r_in, hy + math.sin(a) * r_in, -1.85),
                      (math.cos(a) * r_in, hy + math.sin(a) * r_in, 1.85), 0.62, 0.62, TIMBER_DK)

    # Hama paired crossing timber spokes: parallel pairs straddling the hub on front & back planes
    pair_angles = (0.0, math.pi * 0.5) if far else (0.0, math.pi * 0.5, math.pi * 0.25, math.pi * 0.75)
    for k, ang in enumerate(pair_angles):
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        zp = 0.0 if far else (1.55 if k < 2 else -1.55)
        for off_s in (-1.0, 1.0):
            # Offset chords pass on either side of the axle like norias of Hama
            off = off_s * (1.85 + _jitter(k, int(off_s) + 3, 0.16))
            a0 = (px * off - ca * r_out, hy + py * off - sa * r_out, zp)
            a1 = (px * off + ca * r_out, hy + py * off + sa * r_out, zp)
            _beam(s, a0, a1, 1.12 if far else 0.92, 0.85 if far else 0.68, TIMBER if k % 2 == 0 else TIMBER_LT)
        # Short rung ties between the twin beams near rim & mid-span
        if not far:
            for frac in (-0.72, -0.38, 0.38, 0.72):
                d = r_out * frac
                r0 = (ca * d - px * 1.9, hy + sa * d - py * 1.9, zp)
                r1 = (ca * d + px * 1.9, hy + sa * d + py * 1.9, zp)
                _beam(s, r0, r1, 0.48, 0.44, TIMBER_DK)

    # Canvas vanes: mix of full, half-reefed (rolled bundle + short strip), and bare frame
    vane_states = (0, 2, 1, 0, 1, 0, 2, 1)  # 0=full, 1=half-reefed, 2=bare lattice
    step_n = 2 if far else 1
    for i in range(0, 8, step_n):
        state = vane_states[i]
        a0 = i * math.tau / 8.0 + 0.05
        a1 = a0 + (0.34 if state == 0 else 0.20)
        if state == 2 and not far:
            # Bare timber wind-vane batten frame (sky visible straight through), tied to paired spoke & outer rail
            _beam(s, (math.cos(a0) * 11.5, hy + math.sin(a0) * 11.5, 0.0),
                  (math.cos(a0) * 23.0, hy + math.sin(a0) * 23.0, 0.0), 0.28, 1.55, TIMBER_DK)
            _beam(s, (math.cos(a0 + 0.30) * 12.8, hy + math.sin(a0 + 0.30) * 12.8, 1.4),
                  (math.cos(a0 + 0.30) * 22.8, hy + math.sin(a0 + 0.30) * 22.8, 1.4), 0.22, 0.22, TIMBER)
            for rr in (13.5, 18.0, 22.4):
                _beam(s, (math.cos(a0) * rr, hy + math.sin(a0) * rr, 0.0),
                      (math.cos(a0 + 0.30) * rr, hy + math.sin(a0 + 0.30) * rr, 1.4), 0.24, 0.24, TIMBER_DK)
            continue
        r_start = 11.5 if state == 0 else 15.5
        r_end = 22.8
        p0 = (math.cos(a0) * r_start, hy + math.sin(a0) * r_start, 0.0)
        p1 = (math.cos(a0) * r_end, hy + math.sin(a0) * r_end, 0.0)
        p2 = (math.cos(a1) * r_end, hy + math.sin(a1) * r_end, 2.0)
        p3 = (math.cos(a1) * r_start, hy + math.sin(a1) * r_start, 1.5)
        _beam(s, (math.cos(a0) * (r_start - 1.0), hy + math.sin(a0) * (r_start - 1.0), 0.0),
              (math.cos(a0) * r_end, hy + math.sin(a0) * r_end, 0.0), 0.26, 1.65, TIMBER_DK)
        _sail_quad(s, p0, p1, p2, p3, sag=0.85, color=SAIL_OCHRE if i % 3 == 0 else SAIL)
        if not far and state == 1:
            # Rolled reefed canvas bundle lashed along the leading edge
            _beam(s, (math.cos(a0) * 11.0, hy + math.sin(a0) * 11.0, 0.45),
                  (math.cos(a0) * 22.6, hy + math.sin(a0) * 22.6, 0.45), 0.58, 0.58, SAIL_DK)
    return s


def harp_a_tower(far=False):
    """Standing slim braced timber tower on a stone pier, with rope drum, load cable, and one warm lamp."""
    s = Surf("WindHarpA_Far_Tower" if far else "WindHarpA_Tower")
    hy = HARP_A_HUB_Y
    # Stepped rough masonry pier footing on a deep sandstone crag plunging into the clouds (never floats!)
    s.cone((0.0, -96.0, 0.0), 6.2, 82.0, 7, STONE_DK, r_top=14.0, base=True)
    s.cone((0.0, -14.0, 0.0), 14.2, 10.5, 7, STONE, r_top=12.6, base=True)
    s.box((0.0, -3.5, 0.0), (19.6, 8.2, 13.8), STONE, yaw=0.04)
    s.box((0.0, 3.2, 0.0), (17.2, 6.2, 12.2), STONE_DK, yaw=-0.03)
    s.box((0.0, 7.6, 0.0), (18.4, 2.8, 13.0), STONE, yaw=0.0)
    if not far:
        for sx in (-1.0, 1.0):
            s.box((sx * 8.6, 1.0, 3.6), (3.8, 14.5, 5.2), STONE_DK, yaw=0.0)

    # Four slim battered timber legs rising to the twin axle pillow-blocks (z = +-4.3)
    legs = [
        ((-8.8, 9.2, -5.8), (-2.2, hy, -4.4)),
        ((8.8, 9.2, -5.8), (2.2, hy, -4.4)),
        ((-8.8, 9.2, 5.8), (-2.2, hy, 4.4)),
        ((8.8, 9.2, 5.8), (2.2, hy, 4.4)),
    ]
    for bot, top in legs:
        _beam(s, bot, top, 1.05 if far else 0.88, 1.05 if far else 0.88, TIMBER)
    # Axle cradle sill beams & iron pillow blocks
    for zs in (-4.4, 4.4):
        _beam(s, (-3.6, hy - 1.2, zs), (3.6, hy - 1.2, zs), 0.92, 0.92, TIMBER_DK)
        s.box((0.0, hy - 0.8, zs), (3.8, 2.6, 2.2), IRON)
    # Horizontal girts & X-bracing
    tiers = (17.0, 27.5) if far else (16.5, 25.0, 32.5)
    for ty in tiers:
        t = (ty - 9.2) / (hy - 9.2)
        wx = 8.8 * (1.0 - t) + 2.2 * t
        wz = 5.8 * (1.0 - t) + 4.4 * t
        _beam(s, (-wx, ty, -wz), (wx, ty, -wz), 0.62, 0.62, TIMBER_DK)
        _beam(s, (-wx, ty, wz), (wx, ty, wz), 0.62, 0.62, TIMBER_DK)
        _beam(s, (-wx, ty, -wz), (-wx, ty, wz), 0.58, 0.58, TIMBER_DK)
        _beam(s, (wx, ty, -wz), (wx, ty, wz), 0.58, 0.58, TIMBER_DK)
    if not far:
        # Diagonal X braces between lower & mid tiers
        _beam(s, (-8.5, 10.0, 5.6), (6.5, 25.0, 4.9), 0.48, 0.48, TIMBER_LT)
        _beam(s, (8.5, 10.0, 5.6), (-6.5, 25.0, 4.9), 0.48, 0.48, TIMBER_LT)
        _beam(s, (-8.5, 10.0, -5.6), (6.5, 25.0, -4.9), 0.48, 0.48, TIMBER_LT)
        _beam(s, (8.5, 10.0, -5.6), (-6.5, 25.0, -4.9), 0.48, 0.48, TIMBER_LT)
        # Rear raked timber back-leg buttress
        _beam(s, (0.0, 8.0, -14.5), (0.0, hy - 2.0, -4.6), 0.85, 0.85, TIMBER)

    # Winding drum with load cable dropping outward into rock/sky anchor (clear of stone pier)
    _drum_and_cable(s, (0.0, 14.5, 7.6), 1.65, 5.2, (-2.5, -14.0, 38.0), (18.0, -10.0, 22.0))
    # Tie drum axle solidly straight back through the front tower legs
    for sx in (-2.9, 2.9):
        _beam(s, (sx * 2.55, 14.5, 4.8), (sx, 14.5, 7.6), 0.42, 0.42, IRON)
    _beam(s, (-7.4, 14.5, 5.0), (7.4, 14.5, 5.0), 0.46, 0.46, TIMBER_DK)
    # One warm amber lamp on the front bearing head
    _lamp_box(s, (0.0, hy + 3.4, 4.6), r=1.15)
    _beam(s, (0.0, hy, 4.4), (0.0, hy + 2.8, 4.6), 0.24, 0.24, IRON)
    return s


def harp_b_wheel(far=False):
    """Variant B (Consuegra lattice windmill): 56 m wheel, 6 pitched lattice arms,
    outer tension ring, uneven half-reefed canvas sails."""
    s = Surf("WindHarpB_Far_Rotor" if far else "WindHarpB_Rotor")
    hy = HARP_B_HUB_Y
    r_tip = 28.0
    r_mid = 14.5

    # Iron hub drum & tail cap
    hr0 = [(math.cos(i * math.tau / 8) * 3.0, hy + math.sin(i * math.tau / 8) * 3.0, -2.6) for i in range(8)]
    hr1 = [(math.cos(i * math.tau / 8) * 3.0, hy + math.sin(i * math.tau / 8) * 3.0, 2.6) for i in range(8)]
    s.ring_solid(hr0, hr1, IRON_DK, caps=(True, True))

    arm_n = 6
    sail_states = (0, 1, 2, 0, 1, 2)  # 2 full, 2 half-reefed, 2 bare lattice
    # Main tapered timber stock
    stock_w = 1.85 if far else 1.25
    stock_d = 1.45 if far else 1.05
    str_w = 1.15 if far else 0.72
    str_d = 0.95 if far else 0.58
    rung_w = 0.92 if far else 0.56
    rung_d = 0.78 if far else 0.50
    for i in range(arm_n):
        ang = i * math.tau / arm_n + _jitter(i, 7, 0.04)
        ca, sa = math.cos(ang), math.sin(ang)
        px, py = -sa, ca
        # Main tapered timber stock
        _beam(s, (ca * 2.2, hy + sa * 2.2, 0.0), (ca * r_tip, hy + sa * r_tip, 0.0), stock_w, stock_d, TIMBER)
        # Side lattice stringers (pitched slightly into the wind like Consuegra!)
        half_w = 3.25
        for side_s in (-1.0, 1.0):
            z_off = side_s * 0.85
            p_in = (ca * 7.5 + px * side_s * half_w, hy + sa * 7.5 + py * side_s * half_w, z_off)
            p_out = (ca * r_tip + px * side_s * half_w, hy + sa * r_tip + py * side_s * half_w, z_off)
            _beam(s, p_in, p_out, str_w, str_d, TIMBER_LT if side_s > 0 else TIMBER_DK)
        # Transverse lattice rungs (sky shows through!)
        rungs = (10.5, 19.0, 27.2) if far else (8.0, 12.2, 16.4, 20.6, 24.4, 27.6)
        for rr in rungs:
            _beam(s, (ca * rr - px * half_w, hy + sa * rr - py * half_w, -0.85),
                  (ca * rr + px * half_w, hy + sa * rr + py * half_w, 0.85), rung_w, rung_d, TIMBER_DK)
        # Canvas sail cloth: full / half-reefed / bare open lattice
        st = sail_states[i]
        if st == 0:
            r0, r1 = 8.4, 27.4
            _sail_quad(s,
                       (ca * r0 - px * 2.7, hy + sa * r0 - py * 2.7, -0.58),
                       (ca * r1 - px * 2.7, hy + sa * r1 - py * 2.7, -0.58),
                       (ca * r1 + px * 2.6, hy + sa * r1 + py * 2.6, 0.58),
                       (ca * r0 + px * 2.6, hy + sa * r0 + py * 2.6, 0.58),
                       sag=0.95, color=SAIL if i == 0 else SAIL_OCHRE)
        elif st == 1:
            r0, r1 = 14.5, 27.4
            _sail_quad(s,
                       (ca * r0 - px * 2.7, hy + sa * r0 - py * 2.7, -0.58),
                       (ca * r1 - px * 2.7, hy + sa * r1 - py * 2.7, -0.58),
                       (ca * r1 + px * 0.9, hy + sa * r1 + py * 0.9, 0.25),
                       (ca * r0 + px * 0.9, hy + sa * r0 + py * 0.9, 0.25),
                       sag=0.65, color=SAIL)
            # Reefed roll bundle lashed tightly to stock
            bundle_r = 0.88 if far else 0.58
            _beam(s, (ca * 8.0 + px * 0.6, hy + sa * 8.0 + py * 0.6, 0.55),
                  (ca * 27.0 + px * 0.6, hy + sa * 27.0 + py * 0.6, 0.55), bundle_r, bundle_r, SAIL_DK)

    # Outer & inner polygonal guy-wire tension rings linking arm tips (keep both thick at >600 m!)
    ring_specs = ((r_tip - 0.6, 1.32, ROPE), (r_mid, 0.92, ROPE)) if far else ((r_tip - 0.6, 0.88, ROPE), (r_mid, 0.62, ROPE))
    for rr, thick, rcol in ring_specs:
        for i in range(arm_n):
            a0 = i * math.tau / arm_n + _jitter(i, 7, 0.04)
            a1 = (i + 1) * math.tau / arm_n + _jitter((i + 1) % arm_n, 7, 0.04)
            _beam(s, (math.cos(a0) * rr, hy + math.sin(a0) * rr, 0.0),
                  (math.cos(a1) * rr, hy + math.sin(a1) * rr, 0.0), thick, thick, rcol)
    return s


def harp_b_tower(far=False):
    """Suspended slim timber gantry hung in visible taut cables, ballast box, drum, and one warm lamp."""
    s = Surf("WindHarpB_Far_Tower" if far else "WindHarpB_Tower")
    hy = HARP_B_HUB_Y
    leg_r = 1.05 if far else 0.76
    girt_r = 0.74 if far else 0.48
    yard_r = 1.18 if far else 0.74
    cab_hi = 1.06 if far else 0.66
    cab_lo = 0.96 if far else 0.58
    # Narrow vertical spine frame extending above hub for suspension yard and below for ballast
    for zs in (-3.6, 3.6):
        _beam(s, (-2.6, 10.0, zs), (-2.6, 54.0, zs), leg_r, leg_r, TIMBER)
        _beam(s, (2.6, 10.0, zs), (2.6, 54.0, zs), leg_r, leg_r, TIMBER)
        _beam(s, (-3.4, hy - 0.8, zs), (3.4, hy - 0.8, zs), 0.92 if far else 0.72, 0.92 if far else 0.72, IRON)
        for ty in (16.0, 28.0, 48.0):
            _beam(s, (-2.6, ty, zs), (2.6, ty, zs), girt_r, girt_r, TIMBER_DK)
    if not far:
        for ty in (16.0, 28.0):
            _beam(s, (-2.6, ty, -3.6), (-2.6, ty, 3.6), 0.40, 0.40, TIMBER_DK)
            _beam(s, (2.6, ty, -3.6), (2.6, ty, 3.6), 0.40, 0.40, TIMBER_DK)
    # Top suspension cross-yard set clear behind the turning wheel plane (z = -6.2)
    _beam(s, (-9.4, 53.5, -5.2), (9.4, 53.5, -5.2), yard_r, yard_r, TIMBER_LT)
    for sx in (-2.6, 2.6):
        _beam(s, (sx, 53.5, -3.6), (sx, 53.5, -5.2), 0.66 if far else 0.48, 0.66 if far else 0.48, IRON)
    # Four visible taut suspension cables flaring deep into clouds behind the wheel plane (zero blade collision!)
    for sx in (-1.0, 1.0):
        _beam(s, (sx * 8.8, 53.5, -5.2), (sx * 38.0, -55.0, -28.0), cab_hi, cab_hi, ROPE)
        _beam(s, (sx * 8.8, 53.5, -5.2), (sx * 44.0, -42.0, -14.0), cab_lo, cab_lo, ROPE)
        # Lower front/back anchor cables below the wheel sweep (wheel bottom is y=14)
        _beam(s, (sx * 2.6, 12.0, -3.6), (sx * 28.0, -58.0, -24.0), cab_lo, cab_lo, ROPE)
        _beam(s, (sx * 2.6, 12.0, 3.6), (sx * 28.0, -58.0, 24.0), cab_lo, cab_lo, ROPE)
    # Suspended timber-and-stone ballast counterweight box underneath
    s.box((0.0, 5.5, 0.0), (6.4, 6.2, 5.8), TIMBER_DK)
    s.box((0.0, 9.2, 0.0), (6.8, 0.85, 6.2), IRON)
    # Drum + diagonal haul cable leading away
    _drum_and_cable(s, (0.0, 22.0, 5.2), 1.85, 5.8, (36.0, -8.0, -16.0), (-26.0, -10.0, 18.0))
    # Tie drum bracket straight back into the spine frame so nothing floats
    for sx in (-2.6, 2.6):
        _beam(s, (sx, 22.0, 3.6), (sx, 22.0, 5.2), 0.36, 0.36, IRON)
    # One warm amber beacon lamp at the gantry crown
    _lamp_box(s, (0.0, 55.6, 1.8), r=1.20)
    _beam(s, (0.0, 53.5, 0.0), (0.0, 55.0, 1.8), 0.24, 0.24, IRON)
    return s


if __name__ == "__main__":
    out = Path(sys.argv[sys.argv.index("--")+1]) if "--" in sys.argv else MODELS.parent / "highdraft"
    exports = [
        ("wind_fleet", [(kite(), "windwork")], 4000),
        ("wind_harp_a", [(harp_a_tower(False), "windwork"), (harp_a_wheel(False), "windwork")], 4000),
        ("wind_harp_a_far", [(harp_a_tower(True), "windwork"), (harp_a_wheel(True), "windwork")], 4000),
        ("wind_harp_b", [(harp_b_tower(False), "windwork"), (harp_b_wheel(False), "windwork")], 4000),
        ("wind_harp_b_far", [(harp_b_tower(True), "windwork"), (harp_b_wheel(True), "windwork")], 4000),
        ("ferry_cradle", [(ferry(), "windwork")], 1000),
    ]
    for file, shapes, limit in exports:
        row = export(file, shapes, out)
        print(row["meshes"])
        assert sum(mesh["tris"] for mesh in row["meshes"].values()) <= limit
        assert sum(mesh["draws"] for mesh in row["meshes"].values()) <= 2
