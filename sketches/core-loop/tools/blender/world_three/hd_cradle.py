"""Highdraft kit piece: hd_cradle (28.0 m across X, 10.0 m high Y).

The Crown thrower built so one look tells that it throws:
- Copper lightning collector mast & corona crown atop the overhead arch (scorch marks
  below), thick braided copper cable stepping down across ribbed brown glass insulator
  stacks into a wound side drum with hand crank & brake lever.
- Twin wide splayed laminated timber spring-towers with bolted iron gussets, cross-bracing,
  and tension stays anchored to sled skids (flush roll-in deck apron at y = 0, ZERO step!).
- Big toothed cast-iron ratchet quadrant gear & hinged pawl locking the cocked arm back.
- Twin thick twisted rope torsion bundles wrapping the trunnion bearing cheeks.
- Arm node (pivoted EXACTLY at (0.0, 2.85, 0.0), axis +X): laminated timber throwing arms
  carrying a deep stitched leather & rope sling pocket cradling the ball.
- Human scale: climbing ladder (rungs every 0.30 m) on left tower, crank/brake lever at
  ~1.2 m, coiled reserve hawser on sled deck, timber chocks.
- Preserves exact node names (`Base`, `Arm`, `Lamp`) and 8-draw budget:
  Base (4: ash_beam, canvas, cast_bronze, tarred_rope), Arm (3: ash_beam, canvas, cast_bronze), Lamp (1).

Outputs:
  assets/models/world_three/hd_cradle.glb
  assets/models/world_three/hd_cradle_lod1.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def _toothed_quadrant(p, cx, cy, cz, r_in=2.85, r_out=3.35, teeth=9, thick=0.26):
    """Big cast-iron toothed ratchet quadrant arc built in exact Godot coordinates so teeth weld flush."""
    a0, a1 = 0.08, math.pi * 0.56
    segs = 12
    hx = thick * 0.5
    # Build closed curved arc bar directly in Godot (x, y, z) -> Blender g(x, y, z)
    rings = []
    for i in range(segs + 1):
        ang = a0 + (a1 - a0) * i / float(segs)
        ca, sa = math.cos(ang), math.sin(ang)
        # Quadrant arcs UP and FORWARD (+Y, +Z) above y = 0.4 m
        rings.append([
            p.bm.verts.new(w3.g(cx - hx, cy + sa * r_in,  cz + ca * r_in)),
            p.bm.verts.new(w3.g(cx + hx, cy + sa * r_in,  cz + ca * r_in)),
            p.bm.verts.new(w3.g(cx + hx, cy + sa * r_out, cz + ca * r_out)),
            p.bm.verts.new(w3.g(cx - hx, cy + sa * r_out, cz + ca * r_out)),
        ])
    faces = [p.bm.faces.new(list(reversed(rings[0]))), p.bm.faces.new(rings[-1])]
    for i in range(segs):
        ra, rb = rings[i], rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            faces.append(p.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k])))
    p.paint(faces, "cast_bronze", w3.C_HD_IRON_DK)
    # Inner hub spoke ties anchoring quadrant cleanly to bearing axle
    for af in (0.04, 0.50, 0.96):
        ang = a0 + (a1 - a0) * af
        p_end = (cx, cy + math.sin(ang) * (r_in + 0.12), cz + math.cos(ang) * (r_in + 0.12))
        gbeam(p, "cast_bronze", (cx, cy, cz), p_end, 0.22, w3.C_HD_IRON)
    # Ratchet teeth welded directly along outer circumference (rot around Blender X matches Godot YZ plane!)
    for ti in range(teeth):
        ang = a0 + (a1 - a0) * (ti + 0.5) / float(teeth)
        ty = cy + math.sin(ang) * (r_out + 0.06)
        tz = cz + math.cos(ang) * (r_out + 0.06)
        cbox(p, "cast_bronze", (thick * 0.90, 0.36, 0.34), (cx, ty, tz), w3.C_HD_IRON_HI, ch=0.02, rot=(-ang, 0, 0))
    # Hinged pawl dog engaging a mid-upper tooth + solid anchor strut down to sled deck
    p_ang = a0 + (a1 - a0) * 0.58
    py = cy + math.sin(p_ang) * (r_out + 0.16)
    pz = cz + math.cos(p_ang) * (r_out + 0.16)
    pawl_pivot = (cx, py + 0.65, pz + 1.05)
    gbeam(p, "cast_bronze", pawl_pivot, (cx, py + 0.02, pz + 0.02), 0.16, w3.C_HD_IRON_HI)
    gcyl(p, "cast_bronze", 0.15, 0.15, 0.44, segs=8, at=pawl_pivot, rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)
    gbeam(p, "cast_bronze", (cx, 0.06, pz + 0.95), pawl_pivot, 0.22, w3.C_HD_IRON)


def _insulator_stack(p, at_g, rot=(0, 0, 0), sheds=4, s=1.0):
    """Stack of ribbed brown glass lightning insulators."""
    cx, cy, cz = at_g
    for i in range(sheds):
        sy = cy + i * 0.24 * s
        ring_g(p, "cast_bronze", 0.09 * s, 0.28 * s, 0.11 * s, segs=10, at=(cx, sy, cz), rot=rot, color=w3.C_HD_GLASS_BRN)
    gcyl(p, "cast_bronze", 0.10 * s, 0.10 * s, sheds * 0.24 * s + 0.12 * s, segs=8,
         at=(cx, cy + (sheds - 1) * 0.12 * s, cz), rot=rot, color=w3.C_HD_IRON_DK)


def _deep_leather_sling(arm_p):
    """Deep cupped leather-and-rope sling pocket hanging between the twin laminated arms."""
    nx, nz = 6, 6
    x0, x1 = -1.92, 1.92
    z0, z1 = 1.45, 4.65
    ht = 0.075
    top_g, bot_g = [], []
    for j in range(nz + 1):
        tv = j / float(nz)
        zz = z0 + (z1 - z0) * tv
        row_t, row_b = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            xx = x0 + (x1 - x0) * tu
            # Deep parabolic cup cradling a 2 m diameter ball cleanly above y = 0.35
            ux = (tu - 0.5) * 2.0
            uz = (tv - 0.5) * 2.0
            rim_y = 2.68 + 0.34 * tv
            cup = (1.0 - ux * ux) * (1.0 - uz * uz * 0.72)
            yy = rim_y - 1.72 * cup
            v = Vector(w3.g(xx, yy, zz))
            row_t.append(arm_p.bm.verts.new(v + Vector((0, 0, ht))))
            row_b.append(arm_p.bm.verts.new(v - Vector((0, 0, ht))))
        top_g.append(row_t)
        bot_g.append(row_b)
    for j in range(nz):
        for i in range(nx):
            # Dark worn stitched leather inside pocket, slightly lighter patched rim
            col = w3.C_HD_LEATHER if (0 < i < nx - 1 and 0 < j < nz - 1) else w3.mix3(w3.C_HD_LEATHER, w3.C_HD_CANVAS_OCHRE, 0.25)
            ft = arm_p.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = arm_p.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            ft.smooth = True
            fb.smooth = True
            arm_p.paint([ft, fb], "canvas", col)
    for i in range(nx):
        f0 = arm_p.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i]))
        f1 = arm_p.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i]))
        arm_p.paint([f0, f1], "canvas", w3.C_HD_LEATHER)
    for j in range(nz):
        fl = arm_p.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0]))
        fr = arm_p.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx]))
        arm_p.paint([fl, fr], "canvas", w3.C_HD_LEATHER)


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_cradle")

    base = Part("Base")
    # Wide twin sprung wing frames spanning X = -14.0 .. +14.0 (28 m across)
    for sx in (-1.0, 1.0):
        # Outer ground sled deck & anchor pad (sits flush at y = 0, never blocks central roll-in!)
        cbox(base, "ash_beam", (9.2, 0.56, 6.4), (sx * 9.3, 0.28, 0.0), w3.C_HD_WOOD_DK, ch=0.05)
        for pz in (-2.4, 0.0, 2.4):
            cbox(base, "ash_beam", (8.9, 0.14, 0.52), (sx * 9.3, 0.62, pz), w3.C_HD_WOOD, ch=0.025)
        # Iron anchor straps across outer sled feet
        cbox(base, "cast_bronze", (0.28, 0.64, 6.6), (sx * 12.6, 0.32, 0.0), w3.C_HD_IRON, ch=0.02)

        # Tall outer laminated timber spring-tower A-frame reaching y = 8.4 m
        gbeam(base, "ash_beam", (sx * 13.0, 0.62, -2.15), (sx * 8.4, 8.2, -0.55), 0.68, w3.C_HD_WOOD)
        gbeam(base, "ash_beam", (sx * 13.0, 0.62, 2.15), (sx * 8.4, 8.2, 0.55), 0.68, w3.C_HD_WOOD_LT)
        # Cross-rungs / bracing timbers linking front & back tower legs
        for frac in (0.30, 0.58, 0.84):
            px = sx * (13.0 * (1.0 - frac) + 8.4 * frac)
            py = 0.62 * (1.0 - frac) + 8.2 * frac
            pz = 2.15 * (1.0 - frac) + 0.55 * frac
            gbeam(base, "ash_beam", (px, py, -pz), (px, py, pz), 0.30, w3.C_HD_WOOD_DK)
        # Heavy angled knee-struts bracing the central axle pillow-block bearings
        gbeam(base, "ash_beam", (sx * 8.4, 8.1, 0.0), (sx * 4.4, 2.85, 0.0), 0.52, w3.C_HD_WOOD_DK)
        gbeam(base, "ash_beam", (sx * 7.8, 0.60, -1.8), (sx * 4.4, 2.65, -0.85), 0.42, w3.C_HD_WOOD)
        gbeam(base, "ash_beam", (sx * 7.8, 0.60, 1.8), (sx * 4.4, 2.65, 0.85), 0.42, w3.C_HD_WOOD)

        # Heavy forged iron pillow-block trunnion bearing + bolts
        cbox(base, "cast_bronze", (1.45, 2.35, 2.45), (sx * 4.35, 1.78, 0.0), w3.C_HD_IRON_DK, ch=0.06)
        ring_g(base, "cast_bronze", 0.48, 0.92, 1.38, segs=12, at=(sx * 4.35, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)
        for bz in (-0.85, 0.85):
            w3.hex_bolt(base, "cast_bronze", (sx * 4.35, 2.95, bz), (0, 1, 0), r=0.11, h=0.08, color=w3.C_HD_IRON_HI)

        # FAT TWISTED ROPE TORSION BUNDLES wrapping a solid iron drum core on the outer axle cheeks
        gcyl(base, "cast_bronze", 0.92, 0.92, 3.2, segs=10, at=(sx * 6.75, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
        for bx_off in (5.65, 6.75, 7.85):
            w3.rope_coil(base, "tarred_rope", (sx * bx_off, 2.85, 0.0), r_major=1.08, r_tube=0.14, turns=5, axis="x", color=w3.C_HD_ROPE_DK)
        # Iron clamping rings capping the torsion skeins
        for cx_cap in (5.25, 8.25):
            ring_g(base, "cast_bronze", 0.85, 1.24, 0.22, segs=12, at=(sx * cx_cap, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)
        # Outer torsion anchor bar tying the bundle into the tower leg + iron knee-post brackets down to sled deck
        for az_bar in (-1.35, 1.35):
            gbeam(base, "ash_beam", (sx * 5.2, 2.85, az_bar), (sx * 8.6, 2.85, az_bar), 0.34, w3.C_HD_WOOD)
            gbeam(base, "cast_bronze", (sx * 5.5, 0.56, az_bar), (sx * 5.5, 2.85, az_bar), 0.26, w3.C_HD_IRON)
            gbeam(base, "cast_bronze", (sx * 8.4, 0.56, az_bar), (sx * 8.4, 2.85, az_bar), 0.26, w3.C_HD_IRON)

        # Tension cables anchoring wing tower cap down to outer sled iron straps
        w3.shackle(base, (sx * 12.6, 0.62, 0.0), s=1.45, slot="cast_bronze", color=w3.C_HD_IRON_HI)
        w3.rope_poly(base, "tarred_rope", [(sx * 8.4, 8.15, 0.0), (sx * 12.6, 0.70, 0.0)], r=0.13, segs=6, color=w3.C_HD_ROPE_DK)

        # Big toothed cast-iron ratchet quadrant & engaged pawl on inner cheeks!
        _toothed_quadrant(base, sx * 3.25, 2.85, 0.0, r_in=2.75, r_out=3.28, teeth=9, thick=0.26)

    # Central FLUSH roll-in deck apron beneath the cradle arm (y top = 0.14 m, beveled front ramp — zero step!)
    cbox(base, "ash_beam", (9.2, 0.22, 8.2), (0.0, 0.06, 0.2), w3.C_HD_WOOD, ch=0.05)

    # Overhead rear gantry arch tying both spring towers together (scorch/burn darkening around apex!)
    gbeam(base, "ash_beam", (-8.4, 8.2, 0.0), (0.0, 9.35, -1.55), 0.62, w3.C_HD_IRON_DK)
    gbeam(base, "ash_beam", (8.4, 8.2, 0.0), (0.0, 9.35, -1.55), 0.62, w3.C_HD_IRON_DK)
    cbox(base, "cast_bronze", (2.6, 0.95, 1.25), (0.0, 9.25, -1.55), w3.C_HD_GREASE, ch=0.05)  # scorched apex cap

    # Copper lightning collector mast & corona crown atop arch (4 radial spokes tie ring solidly!)
    gcyl(base, "cast_bronze", 0.20, 0.08, 2.65, segs=8, at=(0.0, 10.65, -1.55), color=w3.C_HD_COPPER_SCAR)
    ring_g(base, "cast_bronze", 0.72, 0.92, 0.16, segs=10, at=(0.0, 10.85, -1.55), color=w3.C_HD_COPPER_GRN)
    for k in range(4):
        ang = k * math.pi * 0.5
        gbeam(base, "cast_bronze", (0.0, 10.85, -1.55),
              (math.cos(ang) * 0.84, 10.85, -1.55 + math.sin(ang) * 0.84), 0.10, w3.C_HD_COPPER_SCAR)
    # Brown glass insulator stacks along the right arch down-path
    _insulator_stack(base, (4.2, 8.75, -0.78), rot=(0, 0, -0.22), sheds=4, s=0.95)
    _insulator_stack(base, (7.6, 6.25, -1.05), rot=(0, 0, -0.55), sheds=4, s=0.95)
    # Thick copper/tarred lightning down-cable from collector crown -> insulators -> winding drum!
    w3.rope_poly(base, "tarred_rope", [
        (0.0, 10.4, -1.55),
        (4.2, 9.15, -0.78),
        (7.6, 6.55, -1.05),
        (6.4, 2.15, -2.15),
    ], r=0.11, segs=6, color=w3.C_HD_COPPER_SCAR)

    # Side winding drum on right sled deck (y = 1.55 m) with wound cable, crank handle & brake lever!
    gcyl(base, "cast_bronze", 0.78, 0.78, 2.15, segs=12, at=(6.4, 1.52, -2.15), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)
    w3.rope_cyl_uv(base, "tarred_rope", 0.88, 1.75, 12, (6.4, 1.52, -2.15), rot=(0, math.pi / 2, 0), color=w3.C_HD_ROPE_DK)
    for dx in (5.3, 7.5):
        cbox(base, "ash_beam", (0.28, 1.65, 0.95), (dx, 1.25, -2.15), w3.C_HD_WOOD_DK, ch=0.025)
    # Hand crank & brake lever at human standing height (~1.2 m)
    gbeam(base, "cast_bronze", (7.65, 1.52, -2.15), (7.65, 2.05, -2.55), 0.10, w3.C_HD_IRON_HI)
    gbeam(base, "ash_beam", (7.65, 2.05, -2.55), (8.25, 2.05, -2.55), 0.08, w3.C_HD_WOOD_NEW)

    # Weathered sailcloth wind-guide banner laced between rear gantry struts (smooth shaded, no facets!)
    banner_fs = w3.canvas_sheet(base, "canvas", (-6.2, 5.9, -1.78), (6.2, 5.9, -1.78), (6.2, 8.15, -1.48), (-6.2, 8.15, -1.48),
                                thick=0.14, sag=-0.26, nx=8, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))
    for bf in banner_fs:
        bf.smooth = True
    for sx in (-1.0, 1.0):
        w3.rope_poly(base, "tarred_rope", [(sx * 6.2, 8.15, -1.48), (sx * 8.1, 8.1, -0.55)], r=0.06, segs=5, color=w3.C_HD_ROPE_DK)
        w3.rope_poly(base, "tarred_rope", [(sx * 6.2, 5.9, -1.78), (sx * 9.5, 5.9, -1.15)], r=0.06, segs=5, color=w3.C_HD_ROPE_DK)

    # Human-scale details: forged iron access ladder on left tower (rungs every 0.30 m!) + coiled reserve rope on sled
    for sx_off in (-0.28, 0.28):
        gbeam(base, "cast_bronze", (-10.8 + sx_off, 0.55, 1.85), (-8.85 + sx_off, 7.85, 0.58), 0.085, w3.C_HD_IRON)
    for ri in range(22):
        ft = (ri * 0.30) / 7.25
        if ft > 0.96:
            break
        rx = -10.8 * (1.0 - ft) + (-8.85) * ft
        ry = 0.72 * (1.0 - ft) + 7.75 * ft
        rz = 1.85 * (1.0 - ft) + 0.58 * ft
        gbeam(base, "ash_beam", (rx - 0.28, ry, rz), (rx + 0.28, ry, rz), 0.048, w3.C_HD_WOOD_NEW)
    w3.rope_coil(base, "tarred_rope", (-9.4, 0.68, 2.25), r_major=0.52, r_tube=0.08, turns=3, axis="y", color=w3.C_HD_ROPE)

    # Big iconic amber thrower Lamp beacon right at the apex of the arch (KEEP NAME `Lamp`!)
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 9.32, -0.78), r=0.88, depth=0.58, facing_z=True, cage_slot="cast_bronze")

    # Arm: pivoted EXACTLY at (0.0, 2.85, 0.0), axis +X!
    arm = Part("Arm")
    gcyl(arm, "cast_bronze", 0.42, 0.42, 9.4, segs=12, at=(0.0, 2.85, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
    # Twin long curved laminated timber throwing booms holding the deep leather sling forward (+Z)
    for sx in (-1.95, 1.95):
        gbeam(arm, "ash_beam", (sx, 2.85, 0.0), (sx, 2.45, 2.65), 0.44, w3.C_HD_WOOD)
        gbeam(arm, "ash_beam", (sx, 2.45, 2.65), (sx, 3.18, 4.95), 0.36, w3.C_HD_WOOD_LT)
        # Iron strap clamps on laminated arm
        cbox(arm, "cast_bronze", (0.52, 0.50, 0.24), (sx, 2.62, 1.45), w3.C_HD_IRON, ch=0.02)
        cbox(arm, "cast_bronze", (0.48, 0.44, 0.24), (sx, 2.75, 3.65), w3.C_HD_IRON, ch=0.02)
        # Rear counterweight strut back into the axle
        gbeam(arm, "ash_beam", (sx * 0.72, 2.85, 0.0), (sx * 0.72, 3.45, -2.15), 0.38, w3.C_HD_WOOD_DK)
    # Deep stitched leather & woven-rope sling pocket cradling the ball!
    _deep_leather_sling(arm)
    # Cross spreader bar connecting rear counterweight timbers
    cbox(arm, "cast_bronze", (3.6, 0.88, 1.38), (0.0, 3.45, -2.15), w3.C_HD_IRON_DK, ch=0.05)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(arm, (0.0, 2.85, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 9.32, -0.78), parent=root, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_cradle", max_tris=16000, max_draws=8)
    w3.make_lod1_copy(root, "hd_cradle", ratio=0.52, max_tris=7500, max_draws=8)


if __name__ == "__main__":
    main()
