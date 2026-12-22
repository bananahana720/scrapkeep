"""World 1 Flume barge yard: yard_bank_rib.glb + yard_bank_rib_detail1.glb (7 x 7 x 0.8 m).

One heavy timber buttress frame holding up a curved wooden bank wall from behind:
  - Inner wall arc radius = 7.0 m, shell thickness = 0.35 m -> outer arc radius = 7.35 m,
    rising from flat (0 deg) up to 75 deg.
  - Curved saddle touches the exact outside of that shell (r = 7.35..7.88 m).
  - Origin (0, 0, 0) on the floor line of the wall; concave wall faces +X (ball arrives from +X).
  - Two raking back props + heavy mudsill + bolted iron gusset straps.

Budget: <= 1,200 tris, 2 draws (timber + sluice_iron) + _detail1 bolts.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_bank_rib.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, gbeam, g, hex_bolt  # noqa: E402
import common  # noqa: E402

R_IN = 7.0
SHELL = 0.35
R_OUT = R_IN + SHELL  # 7.35 m
MAX_DEG = 75.0


def _bank_pt(deg, r=R_OUT):
    """Outer arc behind wall (concave side faces +X): x <= 0, y starts at -0.35 for deg=0."""
    a = math.radians(deg)
    return (-r * math.sin(a), R_IN - r * math.cos(a))


def _add_curved_saddle(part, slot, r_in, r_out, depth_z, steps=12, max_deg=MAX_DEG, color=fl.C_TIMBER_MID):
    hz = depth_z * 0.5
    front_in, front_out, back_in, back_out = [], [], [], []
    for i in range(steps + 1):
        deg = max_deg * i / float(steps)
        xi, yi = _bank_pt(deg, r_in)
        xo, yo = _bank_pt(deg, r_out)
        front_in.append(part.bm.verts.new(Vector(g(xi, yi, hz))))
        front_out.append(part.bm.verts.new(Vector(g(xo, yo, hz))))
        back_in.append(part.bm.verts.new(Vector(g(xi, yi, -hz))))
        back_out.append(part.bm.verts.new(Vector(g(xo, yo, -hz))))

    faces = []
    for i in range(steps):
        f_f = part.bm.faces.new((front_in[i], front_out[i], front_out[i + 1], front_in[i + 1]))
        f_b = part.bm.faces.new((back_in[i + 1], back_out[i + 1], back_out[i], back_in[i]))
        f_o = part.bm.faces.new((front_out[i], back_out[i], back_out[i + 1], front_out[i + 1]))
        f_i = part.bm.faces.new((back_in[i], front_in[i], front_in[i + 1], back_in[i + 1]))
        part.paint([f_f, f_b, f_o, f_i], slot, color)
        faces.extend([f_f, f_b, f_o, f_i])
    f_l = part.bm.faces.new((back_in[0], back_out[0], front_out[0], front_in[0]))
    f_r = part.bm.faces.new((front_in[-1], front_out[-1], back_out[-1], back_in[-1]))
    part.paint([f_l, f_r], slot, color)
    faces.extend([f_l, f_r])
    return faces


def build_base():
    yc.setup_yard_slots()
    root = common.empty("yard_bank_rib")
    timber = Part("RibTimber")
    iron = Part("RibIron")

    # Heavy mudsill sitting flush under the outer wall floor line (y = -0.35) and saddle bottom (y = -0.85)
    cbox(timber, "timber", (7.20, 0.50, 0.78), (-3.60, -0.60, 0.0), fl.C_TIMBER_WET, ch=0.03)
    # Curved saddle touching exact r = 7.35..7.85 m from 0 to 75 deg (bottom sits at y = -0.85, flush with mudsill!)
    _add_curved_saddle(timber, "timber", R_OUT, R_OUT + 0.50, 0.68, steps=12, max_deg=MAX_DEG, color=fl.C_TIMBER_MID)

    # Tall rear vertical cheek timber rising behind the wall rim up to y = 6.20 m to match 7 m tall buttress silhouette
    xt, yt = _bank_pt(MAX_DEG, R_OUT + 0.25)
    cbox(timber, "timber", (0.52, 6.65, 0.66), (xt, 2.86, 0.0), fl.C_TIMBER_MID, ch=0.03)
    # Upper cap tie tying cheek back into top of saddle
    cbox(timber, "timber", (0.85, 0.46, 0.72), (xt + 0.22, 5.20, 0.0), fl.C_TIMBER_DRY, ch=0.025)

    # Two heavy raking timber props from mudsill straight into the outer arc
    x1, y1 = _bank_pt(30.0, R_OUT + 0.30)
    x2, y2 = _bank_pt(56.0, R_OUT + 0.30)
    gbeam(timber, "timber", (-5.20, -0.45, 0.0), (x1, y1, 0.0), 0.42, fl.C_TIMBER_MID)
    gbeam(timber, "timber", (-6.80, -0.45, 0.0), (x2, y2, 0.0), 0.42, fl.C_TIMBER_DRY)
    # Horizontal cross-girt bracing mid-height between rear cheek post and curved saddle
    xm, ym = _bank_pt(46.0, R_OUT + 0.32)
    gbeam(timber, "timber", (xm, ym, 0.0), (xt, ym, 0.0), 0.32, fl.C_TIMBER_WET)
    # Small lower chock blocks tucked under saddle toe so no wedge gap appears
    for bx in (-1.45, -2.75):
        xb = abs(bx)
        y_outer = R_IN - math.sqrt(max(0.1, R_OUT * R_OUT - xb * xb))
        if y_outer > -0.35:
            cbox(timber, "timber", (0.46, (y_outer - (-0.42)) + 0.12, 0.64), (bx, 0.5 * (y_outer - 0.30), 0.0), fl.C_TIMBER_WET, ch=0.02)

    # Iron gusset straps clamping every load joint (sill toes, upper saddle, raking prop joints)
    for gx, gy, gw, gh, col in (
        (-5.20, -0.48, 0.66, 0.42, fl.C_IRON_DK),
        (-6.80, -0.48, 0.66, 0.42, fl.C_RUST),
        (x1, y1, 0.58, 0.42, fl.C_IRON_DK),
        (x2, y2, 0.58, 0.42, fl.C_IRON),
        (xt, 5.20, 0.68, 0.44, fl.C_RUST),
        (xt, -0.48, 0.68, 0.46, fl.C_IRON_DK),
    ):
        cbox(iron, "sluice_iron", (gw, gh, 0.78), (gx, gy, 0.0), col, ch=0.02)

    yc.finish_yard(timber, (0.0, 0.0, 0.0), parent=root, wet_y=1.1, crust=0.22, route_grain=True)
    yc.finish_yard(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.9, crust=0.05, route_grain=False)
    yc.export_yard(root, "yard_bank_rib", max_tris=1200, max_draws=2)


def build_detail1():
    yc.setup_yard_slots()
    root = common.empty("yard_bank_rib_detail1")
    iron = Part("DetailIron")
    xt, _ = _bank_pt(MAX_DEG, R_OUT + 0.25)
    x1, y1 = _bank_pt(30.0, R_OUT + 0.30)
    x2, y2 = _bank_pt(56.0, R_OUT + 0.30)
    for gx, gy in ((-5.20, -0.48), (-6.80, -0.48), (x1, y1), (x2, y2), (xt, 5.20), (xt, -0.48)):
        for sz in (-0.39, 0.39):
            hex_bolt(iron, "sluice_iron", (gx, gy, sz), (0, 0, 1 if sz > 0 else -1), r=0.055, h=0.08, color=fl.C_IRON_BRIGHT)
    yc.finish_yard(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.8, crust=0.0, route_grain=False)
    yc.export_yard(root, "yard_bank_rib_detail1", max_tris=600, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
