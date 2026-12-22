"""Dam Warden pieces #6 & #7: dw_gate_leaf.glb (18 x 21 x 1.8 m) & dw_gate_jamb.glb (1 x 21 x 1 m).

dw_gate_leaf: one massive riveted sluice gate leaf with horizontal girder ribs, vertical
edge flanges, heavy black rubber seal across the foot, twin lifting clevises on top, and
a bold painted warning stripe that says from 150 m "this one moves". Pivot: bottom centre.

dw_gate_jamb: the vertical guide channel beside a gate. Pivot: at the foot.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_gate.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_x, hex_bolt_g  # noqa: E402
import common  # noqa: E402


def build_gate_leaf():
    dw.setup_dw_slots()
    root = common.empty("dw_gate_leaf")
    iron = Part("GateIron")
    stripe = Part("GateStripe")

    # Main riveted skin plate (18 x 20.55 x 0.62 m, seated above rubber bottom seal!)
    cbox(iron, "sluice_iron", (17.6, 20.48, 0.68), (0.0, 10.68, 0.16), dw.C_IRON, ch=0.04)
    # Heavy vertical side guide flanges reaching full x = +-9.0 m (18.0 m exact!)
    for sx in (-1.0, 1.0):
        cbox(iron, "sluice_iron", (0.76, 20.68, 1.72), (sx * 8.62, 10.66, 0.04), dw.C_IRON_DK, ch=0.04)
    # Thick black rubber seal strip across the entire bottom foot (y in [0.0, 0.44] m exact!)
    cbox(iron, "sluice_iron", (18.0, 0.46, 1.38), (0.0, 0.23, 0.0), dw.C_RUBBER, ch=0.03)
    # Heavy steel clamp bar bolting the rubber seal to the foot plate
    cbox(iron, "sluice_iron", (17.4, 0.36, 1.48), (0.0, 0.62, -0.02), dw.C_IRON_DK, ch=0.02)

    # 7 horizontal box-girder stiffening ribs across the -Z face (total depth 1.80 m!)
    for i, ry in enumerate((2.6, 5.6, 8.6, 11.6, 14.6, 17.6, 20.2)):
        col = dw.C_TEAL_DK if i in (2, 3, 4) else dw.C_IRON_DK
        cbox(iron, "sluice_iron", (17.2, 0.72, 1.06), (0.0, ry, -0.37), col, ch=0.035)
    # 4 vertical cross-stiffener webs tying the horizontal ribs together
    for vx in (-5.6, -1.9, 1.9, 5.6):
        cbox(iron, "sluice_iron", (0.48, 19.6, 0.84), (vx, 10.4, -0.26), dw.C_IRON_DK, ch=0.025)
    # Twin heavy top hoist lifting clevis ears (reaching y = 21.0 m exact!)
    for lx in (-4.8, 4.8):
        cbox(iron, "sluice_iron", (1.20, 0.80, 1.05), (lx, 20.60, 0.06), dw.C_IRON_DK, ch=0.03)
        cyl_x(iron, "sluice_iron", 0.24, 0.24, 1.38, segs=10, at_g=(lx, 20.72, 0.06), color=dw.C_BRASS)

    # Bold painted diagonal hazard chevron stripe across the middle face ("this one moves" from 150 m!)
    # Uses separate `signal_orange` material (2 draws total!) with neutral white vertex color so w1_signal_orange doesn't double-multiply red!
    for k in range(5):
        cx = -6.0 + k * 3.0
        cbox(stripe, "signal_orange", (1.65, 3.20, 0.22), (cx, 10.1, -0.22), (0.96, 0.94, 0.90), ch=0.015, rot=(0.0, 0.42, 0.0))
    # Upper & lower framing painted warning bars
    cbox(stripe, "signal_orange", (16.4, 0.92, 0.16), (0.0, 13.1, -0.21), (0.96, 0.94, 0.90), ch=0.015)
    cbox(stripe, "signal_orange", (16.4, 0.92, 0.16), (0.0, 7.1, -0.21), (0.96, 0.94, 0.90), ch=0.015)

    # Subtle rivets along the foot clamp bar
    for k in range(9):
        hex_bolt_g(iron, "sluice_iron", (-7.2 + k * 1.8, 0.62, -0.77), (0.0, 0.0, -1.0), r=0.09, h=0.06, color=dw.C_IRON_BRIGHT)

    dw.finish_dw(iron, (0.0, 0.0, 0.0), parent=root, rust_strength=0.26, stain_below_y=6.0)
    dw.finish_dw(stripe, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.export_dw(root, "dw_gate_leaf", max_tris=5000, max_draws=2)


def build_gate_jamb():
    dw.setup_dw_slots()
    root = common.empty("dw_gate_jamb")
    jamb = Part("Jamb")

    # Massive vertical C-channel guide rail (1.0 x 21.0 x 1.0 m exact, pivot at foot y=0!)
    # Rear spine plate (slightly narrower & inset vertically from base/cap plates so zero coplanar edge welds!)
    cbox(jamb, "sluice_iron", (0.94, 20.60, 0.36), (0.0, 10.50, 0.30), dw.C_IRON_DK, ch=0.03)
    # Front cheek rail flanges forming the sluice slot (inset slightly from 1.00 m outer cap width)
    cbox(jamb, "sluice_iron", (0.28, 20.60, 0.78), (-0.34, 10.50, -0.09), dw.C_IRON, ch=0.025)
    cbox(jamb, "sluice_iron", (0.28, 20.60, 0.78), (0.34, 10.50, -0.09), dw.C_IRON_BRIGHT, ch=0.025)
    # Heavy bolted base anchor foot collar & top cap plate (full 1.00 x 1.00 m)
    cbox(jamb, "sluice_iron", (1.00, 0.64, 1.00), (0.0, 0.32, 0.0), dw.C_IRON_DK, ch=0.03)
    cbox(jamb, "sluice_iron", (1.00, 0.56, 1.00), (0.0, 20.72, 0.0), dw.C_RUST, ch=0.03)
    # Periodic tie straps every 5 m (slightly proud so zero coplanar faces with spine!)
    for ty in (4.0, 9.0, 14.0, 18.0):
        cbox(jamb, "sluice_iron", (0.94, 0.36, 0.64), (0.0, ty, 0.14), dw.C_TEAL_DK, ch=0.02)

    dw.finish_dw(jamb, (0.0, 0.0, 0.0), parent=root, rust_strength=0.28, stain_below_y=6.0)
    dw.export_dw(root, "dw_gate_jamb", max_tris=800, max_draws=2)


if __name__ == "__main__":
    build_gate_leaf()
    build_gate_jamb()
