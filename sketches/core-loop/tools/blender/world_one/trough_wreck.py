"""World 1 Flume fallen canyon wreck piles: trough_wreck_{a,b,c}.glb.

What lies on the canyon floor after a 12 m span dropped 30 m: crushed half-pipes,
crossed trestle legs, bent iron bands, and spilled loose staves.
Size: ~18 x 7 x 14 m. Origin on ground (y_min = 0.00).
Safety rule: NO thin vertical spears sticking up at ball height (1..2 m).
Budget: <= 3,500 tris each, 2 draws (`trough_staves` + `sluice_iron` — note timber beams
share `trough_staves` UV/wood material so total draws stay strictly 2!).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_wreck.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbeam, hn  # noqa: E402
import common  # noqa: E402


def _add_arc_shell_slab(part, slot, center_g, length_z, deg0, deg1, steps, yaw=0.0, tilt_x=0.0, roll_y=0.0, color=fl.C_TIMBER_WET):
    """Build a flattened/curved broken trough shell section shifted cleanly onto the ground."""
    # Place staves individually along local curve then transform manually so manifold & solid
    cx, cy, cz = center_g
    cy_cos, cy_sin = math.cos(yaw), math.sin(yaw)
    rx_cos, rx_sin = math.cos(tilt_x), math.sin(tilt_x)
    ry_cos, ry_sin = math.cos(roll_y), math.sin(roll_y)

    def xform(px, py, pz):
        # roll Z(xy), tilt X(yz), yaw Y(xz)
        x1 = px * ry_cos - py * ry_sin
        y1 = px * ry_sin + py * ry_cos
        z1 = pz
        y2 = y1 * rx_cos - z1 * rx_sin
        z2 = y1 * rx_sin + z1 * rx_cos
        x2 = x1
        x3 = x2 * cy_cos + z2 * cy_sin
        z3 = -x2 * cy_sin + z2 * cy_cos
        return (x3 + cx, y2 + cy, z3 + cz)

    # First compute all vertices in Godot space, then lift this slab so its lowest point sits EXACTLY at y = 0.0!
    staves_pts = []
    hz = length_z * 0.5
    min_y = 1e9
    for i in range(steps):
        d0 = deg0 + (deg1 - deg0) * i / steps
        d1 = deg0 + (deg1 - deg0) * (i + 1) / steps
        p0i = fl.arc_pt(d0, 1.0, fl.R_IN)
        p0o = fl.arc_pt(d0, 1.0, fl.R_OUT)
        p1i = fl.arc_pt(d1, 1.0, fl.R_IN)
        p1o = fl.arc_pt(d1, 1.0, fl.R_OUT)
        dz_a = -hz + (hn(i, 2, 11) - 0.5) * 1.4
        dz_b = hz + (hn(i, 5, 19) - 0.5) * 1.6
        pts = [
            xform(p0i[0], p0i[1], dz_a),
            xform(p0o[0], p0o[1], dz_a),
            xform(p1o[0], p1o[1], dz_a),
            xform(p1i[0], p1i[1], dz_a),
            xform(p0i[0], p0i[1], dz_b),
            xform(p0o[0], p0o[1], dz_b),
            xform(p1o[0], p1o[1], dz_b),
            xform(p1i[0], p1i[1], dz_b),
        ]
        for p in pts:
            if p[1] < min_y:
                min_y = p[1]
        staves_pts.append((i, pts))

    lift = -min_y
    quads = ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (3, 0, 4, 7))
    for i, pts in staves_pts:
        vs = [part.bm.verts.new(fl.Vector(fl.g(p[0], p[1] + lift, p[2]))) for p in pts]
        col = fl.C_TIMBER_WET if i % 3 != 0 else fl.C_TIMBER_MID
        faces = [part.bm.faces.new(tuple(vs[j] for j in q)) for q in quads]
        part.paint(faces, slot, col)


def _ground_mesh_root(root):
    """Shift all child mesh geometry up/down so world min Y is EXACTLY 0.00 m."""
    import bpy
    bpy.context.view_layer.update()
    min_y = min(
        (o.matrix_world @ fl.Vector(c)).z
        for o in common.tree(root) if o.type == "MESH"
        for c in o.bound_box
    )
    for o in common.tree(root):
        if o.type == "MESH":
            o.location.z -= min_y
    bpy.context.view_layer.update()


def build_wreck_a():
    """Crushed half-pipe rolled onto its side with crossed legs & bent band strapped around."""
    fl.setup_flume_slots()
    root = common.empty("TroughWreckA")
    wood = Part("WreckWood")
    iron = Part("WreckIron")

    # Main collapsed curved wall lying on ground like an overturned ribcage (max ~6.2 m tall!)
    _add_arc_shell_slab(wood, "trough_staves", (-2.2, 0.2, 0.0), 11.4, -10.0, 74.0, 11,
                        yaw=0.14, tilt_x=0.04, roll_y=-0.38)
    # Broken second shell shard resting solidly inside/beside it
    _add_arc_shell_slab(wood, "trough_staves", (3.6, 0.0, -1.8), 8.2, 18.0, 68.0, 8,
                        yaw=-2.45, tilt_x=0.04, roll_y=0.45)
    # Fallen heavy raking trestle posts crossed flat over the top & resting to ground (low angles!)
    gbeam(wood, "trough_staves", (-7.6, 0.35, -4.8), (6.4, 3.85, 2.2), 0.62, fl.C_TIMBER_MID)
    gbeam(wood, "trough_staves", (7.4, 0.35, -5.2), (-5.8, 2.65, 3.8), 0.58, fl.C_TIMBER_WET)
    gbeam(wood, "trough_staves", (-6.2, 0.30, 4.6), (5.5, 0.35, 5.4), 0.52, fl.C_TIMBER_WET)
    # Spilled loose staves flat on canyon floor overlapping cleanly
    for i in range(6):
        ang = -0.35 + 0.14 * i
        z0 = -3.8 + i * 1.45
        cbox(wood, "trough_staves", (4.8 + hn(i, 1, 7) * 2.4, 0.32, 0.48), (-1.2 + hn(i, 2, 13) * 3.8, 0.18, z0),
             fl.C_TIMBER_DRY if i % 2 == 0 else fl.C_TIMBER_WET, rot=(0.0, 0.0, ang), ch=0.02)

    # Crushed bent iron strap wrapping over the main fallen timbers
    gbeam(iron, "sluice_iron", (-6.2, 0.32, -1.5), (-1.0, 1.85, -1.4), 0.24, fl.C_IRON_DK)
    gbeam(iron, "sluice_iron", (-1.0, 1.85, -1.4), (3.8, 2.65, -0.6), 0.24, fl.C_RUST)
    gbeam(iron, "sluice_iron", (3.8, 2.65, -0.6), (6.6, 0.30, 0.8), 0.22, fl.C_IRON_BRIGHT)
    # Iron splice collars clamping the crossed leg posts
    cbox(iron, "sluice_iron", (0.85, 0.78, 0.82), (0.0, 2.15, -0.6), fl.C_IRON_DK, ch=0.02)
    cbox(iron, "sluice_iron", (0.76, 0.74, 0.78), (-6.8, 0.45, -4.4), fl.C_RUST, ch=0.02)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=2.2, crust=0.35)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=1.8, crust=0.10)
    _ground_mesh_root(root)
    fl.export_flume(root, "trough_wreck_a", max_tris=3500, max_draws=2)


def build_wreck_b():
    """Flattened broken deck-like ramp slab + collapsed X-braced bay lying sideways."""
    fl.setup_flume_slots()
    root = common.empty("TroughWreckB")
    wood = Part("WreckWood")
    iron = Part("WreckIron")

    # Wide shallow crushed bottom trough section lying almost flat (driveable bump!)
    _add_arc_shell_slab(wood, "trough_staves", (-0.8, 0.0, 0.4), 12.2, -15.0, 62.0, 10,
                        yaw=0.22, tilt_x=0.04, roll_y=-0.18)
    # Crossed mudsill & diagonal X-brace timbers collapsed neatly across one end
    gbeam(wood, "trough_staves", (-8.0, 0.36, -3.6), (7.8, 0.36, -1.2), 0.64, fl.C_TIMBER_WET)
    gbeam(wood, "trough_staves", (-6.4, 0.38, -2.8), (4.6, 2.35, 3.6), 0.48, fl.C_TIMBER_MID)
    gbeam(wood, "trough_staves", (6.2, 0.38, -1.6), (-4.2, 2.15, 3.4), 0.46, fl.C_TIMBER_DRY)
    # Side curb stack
    gbeam(wood, "trough_staves", (-7.2, 0.34, 4.6), (6.5, 0.34, 4.1), 0.56, fl.C_TIMBER_WET)
    for i in range(5):
        cbox(wood, "trough_staves", (5.6, 0.30, 0.50), (-2.0 + i * 1.45, 0.18, -3.6 + (i % 2) * 1.8),
             fl.C_TIMBER_MID if i != 2 else fl.C_TIMBER_DRY, rot=(0.0, 0.0, 0.18 * (i - 2)), ch=0.02)

    # Flattened iron straps bolted along mudsill and broken joints
    for px in (-5.2, 0.2, 5.0):
        cbox(iron, "sluice_iron", (0.76, 0.72, 0.86), (px, 0.38, -2.6 + px * 0.12), fl.C_IRON_DK, ch=0.02)
    gbeam(iron, "sluice_iron", (-6.8, 0.32, 0.8), (5.8, 1.45, 2.4), 0.24, fl.C_RUST)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=1.8, crust=0.30)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=1.6, crust=0.10)
    _ground_mesh_root(root)
    fl.export_flume(root, "trough_wreck_b", max_tris=3500, max_draws=2)


def build_wreck_c():
    """Shattered cradle ribs & stacked loose staves over crossed heavy bent posts."""
    fl.setup_flume_slots()
    root = common.empty("TroughWreckC")
    wood = Part("WreckWood")
    iron = Part("WreckIron")

    # Collapsed cradle saddle resting low on ground (~5.5 m peak, zero spears!)
    _add_arc_shell_slab(wood, "trough_staves", (1.2, 0.2, -1.0), 9.6, 5.0, 64.0, 9,
                        yaw=-1.15, tilt_x=0.03, roll_y=0.22)
    # Two heavy broken square-trunk bent legs lying flat in a V
    gbeam(wood, "trough_staves", (-7.8, 0.38, -5.2), (2.4, 2.25, 0.8), 0.66, fl.C_TIMBER_MID)
    gbeam(wood, "trough_staves", (-7.4, 0.38, 5.0), (5.2, 1.85, -0.4), 0.62, fl.C_TIMBER_WET)
    # Broken girt & cap beam leaning low onto legs
    gbeam(wood, "trough_staves", (-3.5, 0.32, -4.8), (6.8, 0.35, 3.8), 0.50, fl.C_TIMBER_WET)
    gbeam(wood, "trough_staves", (0.5, 2.15, 0.5), (7.2, 0.34, 4.2), 0.44, fl.C_TIMBER_DRY)
    # Dense pile of fallen staves fanning across the center floor
    for i in range(7):
        ang = -0.6 + i * 0.22
        x = -3.6 + i * 1.15
        z = -2.2 + hn(i, 4, 31) * 5.2
        cbox(wood, "trough_staves", (5.2, 0.28, 0.46), (x, 0.16, z),
             fl.C_TIMBER_DRY if i % 3 == 0 else fl.C_TIMBER_WET, rot=(0.0, 0.0, ang), ch=0.02)

    # Iron gusset collars & bent strap curled cleanly around timber pile
    cbox(iron, "sluice_iron", (0.86, 0.80, 0.86), (-0.8, 1.65, -0.8), fl.C_IRON_DK, ch=0.02)
    cbox(iron, "sluice_iron", (0.78, 0.72, 0.82), (4.6, 0.42, 2.6), fl.C_RUST, ch=0.02)
    gbeam(iron, "sluice_iron", (-6.2, 0.26, -3.5), (0.8, 1.45, -1.6), 0.22, fl.C_IRON_BRIGHT)
    gbeam(iron, "sluice_iron", (0.8, 1.45, -1.6), (6.0, 0.26, 0.8), 0.22, fl.C_IRON_DK)

    fl.finish_flume(wood, (0.0, 0.0, 0.0), parent=root, wet_y=1.9, crust=0.35)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=1.6, crust=0.10)
    _ground_mesh_root(root)
    fl.export_flume(root, "trough_wreck_c", max_tris=3500, max_draws=2)


if __name__ == "__main__":
    build_wreck_a()
    build_wreck_b()
    build_wreck_c()
