"""World 3 built piece #1: hd_sheerlegs_40 (40 m timber sheerlegs mast).

Replaces the red-and-cream striped survey_mast_40 at wind_mooring terminals and anchor yards.
Measured from refs/ledgehouse/treadwheel-crane-medieval-00.jpg, -01.jpg and refs/rigging/ship-mast-base-00.jpg:
- Forged dark-iron tabernacle shoes with cheek plates & hinge pins bolted onto heavy timber bed sills.
- Two splayed 40 m tapered larch/spruce sheerlegs poles crossing in a lashed, riveted-plate collar at y = 37.2 m
  with horn tips rising to y = 40.0 m; iron hoops every 4 m and horizontal/diagonal X-braces at 4 tiers.
- Rear raked brace spar (or stiffback leg) and taut tarred back-stays with paired deadeyes/chainplates.
- Human-scale treadwheel (4.4 m diameter, twin felloe rims, 8 paired crossing spokes, 24 internal tread planks,
  iron axle with rope-wrapped hoist drum) mounted in a timber A-frame between the lower sills.
- Standing-height hand windlass (y = 1.25 m) with iron ratchet gear, pawl, crank handles, and wrapped hemp drum.
- Hoist line runs straight up from the treadwheel & windlass drums to a hanging wooden block-and-tackle beneath
  the crossing apex, plus one working lantern at head height (2.6 m) and one caged apex beacon.

Outputs (3 LODs, single vertex colour set):
  assets/models/world_three/hd_sheerlegs_40.glb
  assets/models/world_three/hd_sheerlegs_40_lod1.glb
  assets/models/world_three/hd_sheerlegs_40_lod2.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, rod_g  # noqa: E402
import common  # noqa: E402


def _iron_hoop(p, at_g, r, h=0.22, segs=10, bolts=4):
    ring_g(p, "worn_iron", r * 0.88, r + 0.06, h, segs=segs, at=at_g, color=w3.C_HD_IRON)
    cx, cy, cz = at_g
    # Sink bolt heads deep into hoop face so LOD1/LOD2 decimation never creates a 0.03 m gap
    for bi in range(bolts):
        ang = bi * math.tau / bolts + 0.35
        nx, nz = math.cos(ang), math.sin(ang)
        w3.hex_bolt(p, "worn_iron", (cx + nx * (r - 0.02), cy, cz + nz * (r - 0.02)),
                    (nx, 0.0, nz), r=0.06, h=0.10, color=w3.C_HD_IRON_HI)


def _shoe(p, at_g, yaw=0.0):
    """Forged iron tabernacle shoe on timber sleeper with twin cheeks & heavy hinge pin."""
    cx, cy, cz = at_g
    cbox(p, "ash_beam", (2.4, 0.44, 3.2), (cx, cy + 0.22, cz), w3.C_HD_WOOD_DK, ch=0.04, rot=(0, 0, yaw))
    cbox(p, "worn_iron", (1.65, 0.24, 1.65), (cx, cy + 0.56, cz), w3.C_HD_IRON_DK, ch=0.025, rot=(0, 0, yaw))
    for sx in (-0.68, 0.68):
        dx = sx * math.cos(yaw)
        dz = -sx * math.sin(yaw)
        cbox(p, "worn_iron", (0.20, 1.55, 1.25), (cx + dx, cy + 1.32, cz + dz), w3.C_HD_IRON, ch=0.02, rot=(0, 0, yaw))
    gcyl(p, "worn_iron", 0.14, 0.14, 1.92, segs=8, at=(cx, cy + 1.22, cz),
         rot=(0.0, math.pi / 2, yaw), color=w3.C_HD_IRON_HI)


def _deadeye_pair(p, bot_g, top_g, rot_y=0.0):
    bx, by, bz = bot_g
    tx, ty, tz = top_g
    # Round wooden deadeyes & forged iron strops (16 segs, no octagonal plates!)
    gcyl(p, "ash_beam", 0.26, 0.26, 0.18, segs=16, at=bot_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_WOOD_DK)
    ring_g(p, "worn_iron", 0.22, 0.29, 0.16, segs=16, at=bot_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_IRON)
    gcyl(p, "ash_beam", 0.26, 0.26, 0.18, segs=16, at=top_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_WOOD_DK)
    ring_g(p, "worn_iron", 0.22, 0.29, 0.16, segs=16, at=top_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_IRON)
    rx, rz = math.cos(rot_y) * 0.12, -math.sin(rot_y) * 0.12
    for off in (-1.0, 0.0, 1.0):
        w3.rope_poly(p, "tarred_rope", [
            (bx + rx * off, by + 0.06, bz + rz * off),
            (tx + rx * off, ty - 0.06, tz + rz * off),
        ], r=0.046, segs=5, color=w3.C_HD_ROPE_LT)


def _treadwheel(p, cx, hub_y, cz):
    """4.4 m medieval treadwheel crane wheel with twin rims, internal steps, crossing spokes & rope axle."""
    r_out = 2.20
    r_in = 1.94
    hw = 0.68  # half width between twin felloe rims (1.36 m wide inside -> person walks upright!)
    segs = 20

    # A-frame timber support posts seated onto bed sills (y = 0.42 -> hub_y + 0.55)
    for sx in (-hw - 0.30, hw + 0.30):
        gbeam(p, "ash_beam", (cx + sx, 0.36, cz - 1.35), (cx + sx, hub_y + 0.40, cz), 0.24, w3.C_HD_WOOD_DK)
        gbeam(p, "ash_beam", (cx + sx, 0.36, cz + 1.35), (cx + sx, hub_y + 0.40, cz), 0.24, w3.C_HD_WOOD_DK)
        cbox(p, "worn_iron", (0.36, 0.48, 0.54), (cx + sx, hub_y + 0.05, cz), w3.C_HD_IRON, ch=0.02)

    # Heavy horizontal axle beam + wound hemp hoist rope drum beside the wheel
    gcyl(p, "ash_beam", 0.24, 0.24, 2.95, segs=10, at=(cx, hub_y, cz), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD)
    ring_g(p, "worn_iron", 0.22, 0.30, 0.14, segs=10, at=(cx - hw - 0.16, hub_y, cz), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
    ring_g(p, "worn_iron", 0.22, 0.30, 0.14, segs=10, at=(cx + hw + 0.16, hub_y, cz), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
    # Rope coil wound around the projecting drum extension
    w3.rope_coil(p, "tarred_rope", (cx + hw + 0.58, hub_y, cz), r_major=0.30, r_tube=0.055, turns=6, axis="x", color=w3.C_HD_ROPE_LT)

    # Twin timber felloe rims built from short curved segments
    for sx in (-hw, hw):
        for i in range(segs):
            a0 = i * math.tau / segs
            a1 = (i + 1) * math.tau / segs
            rm = (r_in + r_out) * 0.5
            col = w3.C_HD_WOOD_LT if i % 4 == 0 else (w3.C_HD_WOOD_DK if i % 3 == 0 else w3.C_HD_WOOD)
            gbeam(p, "ash_planks",
                  (cx + sx, hub_y + math.sin(a0) * rm, cz + math.cos(a0) * rm),
                  (cx + sx, hub_y + math.sin(a1) * rm, cz + math.cos(a1) * rm),
                  0.24, col)
        # Compass crossing spokes (two orthogonal pairs straddling the axle square, just like ref -01!)
        for k in range(2):
            ang = k * math.pi * 0.5 + 0.28
            ca, sa = math.cos(ang), math.sin(ang)
            py, pz = -sa, ca
            for off in (-0.34, 0.34):
                gbeam(p, "ash_beam",
                      (cx + sx, hub_y + py * off - sa * (r_out - 0.08), cz + pz * off - ca * (r_out - 0.08)),
                      (cx + sx, hub_y + py * off + sa * (r_out - 0.08), cz + pz * off + ca * (r_out - 0.08)),
                      0.14, w3.C_HD_WOOD)

    # Internal wooden step treads (24 cleats connecting left & right rims)
    for i in range(24):
        ang = i * math.tau / 24.0
        ty = hub_y + math.sin(ang) * (r_in + 0.06)
        tz = cz + math.cos(ang) * (r_in + 0.06)
        gbeam(p, "ash_planks", (cx - hw + 0.04, ty, tz), (cx + hw - 0.04, ty, tz), 0.11,
              w3.C_HD_WOOD_NEW if i % 5 == 0 else w3.C_HD_WOOD_LT)


def _hand_windlass(p, cx, cz):
    """Standing-height hand windlass (drum y = 1.25 m) with iron ratchet wheel, pawl & twin cranks."""
    dy = 1.25
    for sx in (-1.30, 1.30):
        gbeam(p, "ash_beam", (cx + sx, 0.36, cz - 0.55), (cx + sx, dy + 0.38, cz), 0.22, w3.C_HD_WOOD_DK)
        gbeam(p, "ash_beam", (cx + sx, 0.36, cz + 0.55), (cx + sx, dy + 0.38, cz), 0.22, w3.C_HD_WOOD_DK)
        cbox(p, "worn_iron", (0.28, 0.36, 0.42), (cx + sx, dy, cz), w3.C_HD_IRON, ch=0.02)
    # Barrel & wound rope turns
    gcyl(p, "ash_beam", 0.22, 0.22, 2.38, segs=10, at=(cx, dy, cz), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)
    w3.rope_coil(p, "tarred_rope", (cx, dy, cz), r_major=0.26, r_tube=0.052, turns=9, axis="x", color=w3.C_HD_ROPE)
    # Iron ratchet wheel + pawl (seat hub solidly on 0.22 m axle)
    ring_g(p, "worn_iron", 0.18, 0.46, 0.14, segs=12, at=(cx - 1.06, dy, cz), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
    gbeam(p, "worn_iron", (cx - 1.06, dy + 0.48, cz - 0.26), (cx - 1.06, dy + 0.38, cz + 0.04), 0.06, w3.C_HD_IRON_HI)
    # Twin S-offset forged iron crank handles
    for sx, dir_z in ((-1.46, 1.0), (1.46, -1.0)):
        gbeam(p, "worn_iron", (cx + sx, dy, cz), (cx + sx, dy, cz + 0.46 * dir_z), 0.055, w3.C_HD_IRON)
        gcyl(p, "ash_spar", 0.048, 0.048, 0.42, segs=6, at=(cx + sx + (0.22 if sx > 0 else -0.22), dy, cz + 0.46 * dir_z),
             rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_NEW)


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_sheerlegs_40")
    body = Part("Sheerlegs")

    # Ground timber frame sills & cross-bed tying both sheerlegs feet, treadwheel & windlass together
    cbox(body, "ash_beam", (13.2, 0.42, 1.15), (0.0, 0.21, 0.0), w3.C_HD_WOOD_DK, ch=0.04)
    cbox(body, "ash_beam", (1.05, 0.42, 13.8), (0.0, 0.21, -5.2), w3.C_HD_WOOD_DK, ch=0.04)
    for sx in (-4.8, 4.8):
        gbeam(body, "ash_beam", (sx, 0.24, 0.0), (0.0, 0.24, -10.4), 0.34, w3.C_HD_WOOD_DK)

    # Forged iron tabernacle shoes at left & right sheerlegs feet + rear stiffback anchor
    _shoe(body, (-5.2, 0.0, 0.0))
    _shoe(body, (5.2, 0.0, 0.0))
    _shoe(body, (0.0, 0.0, -10.6), yaw=0.0)

    # Main splayed sheerlegs spars crossing at y = 36.8 m with horn ends reaching y = 40.0 m
    apex_y = 36.8
    for sx in (-1.0, 1.0):
        bot = (sx * 5.2, 1.15, sx * 0.45)
        cross = (-sx * 0.55, apex_y, -sx * 0.32)
        top = (-sx * 1.12, 40.0, -sx * 0.48)
        rod_g(body, "ash_spar", bot, cross, r=0.60, r2=0.38, segs=10, color=w3.C_HD_WOOD)
        rod_g(body, "ash_spar", cross, top, r=0.38, r2=0.28, segs=8, color=w3.C_HD_WOOD_LT)
        # Iron binding hoops along each leg
        for t in (0.12, 0.26, 0.40, 0.54, 0.68, 0.82, 0.94):
            hx = bot[0] + (cross[0] - bot[0]) * t
            hy = bot[1] + (cross[1] - bot[1]) * t
            hz = bot[2] + (cross[2] - bot[2]) * t
            hr = 0.60 + (0.38 - 0.60) * t
            _iron_hoop(body, (hx, hy, hz), hr + 0.02, h=0.22, segs=8, bolts=3)

    # Rear raked stiffback timber leg running from back shoe to crossing apex
    rod_g(body, "ash_spar", (0.0, 1.15, -10.6), (0.0, apex_y, -0.55), r=0.52, r2=0.34, segs=8, color=w3.C_HD_WOOD_DK)
    for t in (0.20, 0.42, 0.64, 0.84):
        hy = 1.15 + (apex_y - 1.15) * t
        hz = -10.6 + (-0.55 + 10.6) * t
        _iron_hoop(body, (0.0, hy, hz), 0.52 - 0.18 * t, h=0.20, segs=8, bolts=2)

    # Four tiers of horizontal girts and X-bracing between the two sheerlegs (readable past 200 m!)
    tiers = (8.5, 16.5, 24.5, 31.8)
    prev_y = 4.6
    prev_x = 4.65
    for ty in tiers:
        t = (ty - 1.15) / (apex_y - 1.15)
        wx = 5.2 * (1.0 - t)
        gbeam(body, "ash_beam", (-wx - 0.15, ty, -0.18), (wx + 0.15, ty, 0.18), 0.30, w3.C_HD_WOOD)
        gbeam(body, "ash_beam", (-prev_x, prev_y, 0.0), (wx, ty, 0.0), 0.19, w3.C_HD_WOOD_DK)
        gbeam(body, "ash_beam", (prev_x, prev_y, 0.0), (-wx, ty, 0.0), 0.19, w3.C_HD_WOOD_DK)
        # Tie tier back to rear stiffback leg for rigid tripod truss
        rz = -10.6 * (1.0 - t) - 0.55 * t
        gbeam(body, "ash_beam", (-wx, ty, 0.0), (0.0, ty, rz), 0.18, w3.C_HD_WOOD_DK)
        gbeam(body, "ash_beam", (wx, ty, 0.0), (0.0, ty, rz), 0.18, w3.C_HD_WOOD_DK)
        prev_y, prev_x = ty, wx

    # Heavy riveted-plate apex collar & heavy hemp cross-lashing where poles cross
    cbox(body, "riveted_plate", (2.15, 1.85, 1.95), (0.0, apex_y, -0.12), w3.C_HD_IRON, ch=0.06)
    w3.rope_coil(body, "tarred_rope", (0.0, apex_y, -0.05), r_major=1.18, r_tube=0.11, turns=5, axis="y", color=w3.C_HD_ROPE_DK)
    # Crossed masthead yard & weathered ochre wind burgee
    gbeam(body, "ash_beam", (-4.2, 34.4, 0.35), (4.2, 34.4, 0.35), 0.20, w3.C_HD_WOOD_LT)
    # Weathered ochre wind burgee lashed solidly straight onto the crossing horn spar
    w3.canvas_sheet(body, "canvas", (-0.55, 38.0, -0.22), (4.6, 38.5, -0.45), (4.2, 39.4, -0.38), (-0.55, 39.6, -0.22),
                    thick=0.10, sag=0.18, nx=5, nz=2, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))

    # Taut forward/rear tarred stays with deadeye lanyards anchored into bolted timber pads
    for sx, sz in ((-7.2, 5.8), (7.2, 5.8), (-6.8, -11.4), (6.8, -11.4)):
        a = math.atan2(sz, sx)
        cbox(body, "ash_beam", (1.6, 0.56, 1.25), (sx, 0.28, sz), w3.C_HD_WOOD_DK, ch=0.035, rot=(0, 0, -a))
        cbox(body, "worn_iron", (0.24, 0.88, 0.44), (sx * 0.94, 0.56, sz * 0.94), w3.C_HD_IRON, ch=0.02, rot=(0, 0, -a))
        bot_de = (sx * 0.92, 1.15, sz * 0.92)
        top_de = (sx * 0.88, 2.35, sz * 0.88)
        _deadeye_pair(body, bot_de, top_de, rot_y=a)
        w3.rope_poly(body, "tarred_rope", [
            (top_de[0], top_de[1] + 0.14, top_de[2]),
            (0.0, apex_y - 0.35, -0.10),
        ], r=0.105, segs=6, color=w3.C_HD_ROPE_DK)

    # Human-scale treadwheel (4.4 m diameter) & standing-height hand windlass at the foot!
    _treadwheel(body, -1.65, 2.65, -2.55)
    _hand_windlass(body, 2.15, 0.65)

    # Hanging block-and-tackle hoist rig suspended from apex down to y = 27.5 m + iron hook
    w3.rope_poly(body, "tarred_rope", [(0.0, apex_y - 0.75, 0.25), (0.0, 34.4, 0.45)], r=0.095, segs=6, color=w3.C_HD_ROPE_DK)
    cbox(body, "ash_beam", (0.72, 1.15, 0.54), (0.0, 33.9, 0.45), w3.C_HD_WOOD_DK, ch=0.06)
    cbox(body, "worn_iron", (0.82, 0.22, 0.62), (0.0, 34.4, 0.45), w3.C_HD_IRON, ch=0.02)
    cbox(body, "ash_beam", (0.64, 0.98, 0.48), (0.0, 27.8, 0.45), w3.C_HD_WOOD_DK, ch=0.05)
    # Multi-part hoist tackle falls
    for ox in (-0.18, 0.0, 0.18):
        w3.rope_poly(body, "tarred_rope", [(ox, 33.4, 0.45), (ox, 28.2, 0.45)], r=0.048, segs=5, color=w3.C_HD_ROPE_LT)
    # Forged iron crane hook below lower block
    gbeam(body, "worn_iron", (0.0, 27.32, 0.45), (0.0, 26.65, 0.45), 0.10, w3.C_HD_IRON_HI)
    gbeam(body, "worn_iron", (0.0, 26.65, 0.45), (0.34, 26.35, 0.45), 0.09, w3.C_HD_IRON_HI)
    gbeam(body, "worn_iron", (0.34, 26.35, 0.45), (0.28, 26.78, 0.45), 0.075, w3.C_HD_IRON_HI)

    # Hauling falls from treadwheel drum and windlass drum running cleanly up to the apex sheave
    w3.rope_poly(body, "tarred_rope", [(-0.39, 2.95, -2.55), (-0.18, 34.1, 0.45)], r=0.058, segs=5, color=w3.C_HD_ROPE_LT)
    w3.rope_poly(body, "tarred_rope", [(2.15, 1.50, 0.65), (0.18, 34.1, 0.45)], r=0.054, segs=5, color=w3.C_HD_ROPE_LT)

    # Working amber lantern beside windlass (thick cbox post seated into sill so LOD decimation never detaches!)
    lamp_p = Part("Lamp")
    cbox(body, "worn_iron", (0.14, 2.68, 0.14), (3.65, 1.38, 0.65), w3.C_HD_IRON, ch=0.015)
    cbox(body, "worn_iron", (0.62, 0.14, 0.14), (3.38, 2.68, 0.65), w3.C_HD_IRON, ch=0.015)
    cbox(body, "worn_iron", (0.18, 0.46, 0.18), (3.15, 2.48, 0.65), w3.C_HD_IRON, ch=0.015)
    w3.add_caged_lamp_w3(body, lamp_p, (3.15, 2.45, 0.65), r=0.17, depth=0.28, facing_z=False, cage_slot="worn_iron")
    w3.add_caged_lamp_w3(body, lamp_p, (0.0, apex_y + 1.15, 0.55), r=0.42, depth=0.32, facing_z=True, cage_slot="worn_iron")

    w3.finish_pivot(body, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, apex_y + 1.15, 0.55), parent=root, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_sheerlegs_40", max_tris=18000, max_draws=8)
    w3.make_lod1_copy(root, "hd_sheerlegs_40", ratio=0.38, max_tris=9000, max_draws=8)
    w3.make_lod1_copy(root, "hd_sheerlegs_40", ratio=0.38, max_tris=4000, max_draws=8, suffix="_lod2")


if __name__ == "__main__":
    main()
