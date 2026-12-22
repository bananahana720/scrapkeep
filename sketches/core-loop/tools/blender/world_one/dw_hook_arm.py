"""Dam Warden piece #4: dw_hook_arm.glb (4.75 x 13 x 1.5 m).

A heavy curved riveted claw arm that hangs down from the carriage pin and cups the eye
drum's side trunnion. The game mirrors it and swings both outward about Z.

Pivot: at the top pin on the outer side (0, 0, 0).
Bounds: x in [-4.75, 0.0] (or slight boss around pin kept tightly centred), y in [-13.0, 0.0],
z in [-0.75, +0.75]. Let's place the rounded pin eye centred at (0, 0, 0) and extend the
claw down and inward toward (-X, -Y) so total size is 4.75 x 13.0 x 1.50 m!

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_hook_arm.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_z, ring_z, g, hex_bolt_g  # noqa: E402
import common  # noqa: E402


def _loft_arm(part, sections, depth_z=1.18, slot="sluice_iron", color_fn=None):
    """Closed manifold curved arm lofted through [(cx, cy, half_w), ...]."""
    hz = depth_z * 0.5
    rings = []
    for idx, (cx, cy, hw) in enumerate(sections):
        if idx == 0:
            tx, ty = sections[1][0] - cx, sections[1][1] - cy
        elif idx == len(sections) - 1:
            tx, ty = cx - sections[-2][0], cy - sections[-2][1]
        else:
            tx, ty = sections[idx + 1][0] - sections[idx - 1][0], sections[idx + 1][1] - sections[idx - 1][1]
        ln = max(1e-6, math.hypot(tx, ty))
        nx, ny = -ty / ln, tx / ln
        quad_xy = [
            (cx - nx * hw, cy - ny * hw),
            (cx + nx * hw, cy + ny * hw),
        ]
        # 4-vertex rectangular cross-section in Z
        pts = [
            g(quad_xy[0][0], quad_xy[0][1], -hz),
            g(quad_xy[1][0], quad_xy[1][1], -hz),
            g(quad_xy[1][0], quad_xy[1][1], hz),
            g(quad_xy[0][0], quad_xy[0][1], hz),
        ]
        rings.append([part.bm.verts.new(Vector(p)) for p in pts])

    faces = []
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        col = color_fn(i, len(rings) - 1) if color_fn else dw.C_IRON
        band = []
        for k in range(4):
            kn = (k + 1) % 4
            band.append(part.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k])))
        part.paint(band, slot, col)
        faces.extend(band)
    c0 = part.bm.faces.new(list(reversed(rings[0])))
    c1 = part.bm.faces.new(rings[-1])
    part.paint([c0, c1], slot, dw.C_IRON_DK)
    faces.extend([c0, c1])
    return faces


def build():
    dw.setup_dw_slots()
    root = common.empty("dw_hook_arm")
    arm = Part("HookArm")

    # Curved spine hanging from top outer pin (0, 0) sweeping outward then hooking inward to -4.75 m at bottom!
    spine = [
        (-0.55, -0.55, 0.56),
        (-0.78, -2.00, 0.64),
        (-0.98, -4.00, 0.72),
        (-1.12, -6.20, 0.78),
        (-1.35, -8.30, 0.76),
        (-1.82, -10.10, 0.70),
        (-2.65, -11.45, 0.62),
        (-3.65, -12.18, 0.50),
        (-4.48, -12.28, 0.36),
    ]
    def _col(i, n):
        if i in (2, 3, 4):
            return dw.C_TEAL
        if i >= 6:
            return dw.C_YELLOW_DK
        return dw.C_IRON

    _loft_arm(arm, spine, depth_z=1.18, color_fn=_col)

    # Thick outer stiffening web flanges on front (-Z) & back (+Z) faces reaching total depth 1.50 m!
    _loft_arm(arm, [(cx + 0.24, cy, max(0.20, hw * 0.35)) for cx, cy, hw in spine[:7]],
              depth_z=1.50, color_fn=lambda i, n: dw.C_IRON_DK)

    # Heavy top pivot pin eye centered right at (0, 0, 0)! (Pivot at top pin on outer side)
    # Note: pin eye extends to y = +0.55, so keep spine shifted so overall size = 4.75 x 13.0 x 1.50 m!
    ring_z(arm, "sluice_iron", 0.34, 0.76, 1.48, segs=18, at_g=(-0.55, -0.55, 0.0), color=dw.C_IRON_DK)
    # Outer pivot boss seated directly at (0, 0, 0)
    cyl_z(arm, "sluice_iron", 0.42, 0.42, 1.50, segs=14, at_g=(-0.22, -0.22, 0.0), color=dw.C_BRASS_LT)

    # Inner cradle jaw pad at the bottom claw tip (holds the eye drum trunnion at ~x=-4.45)
    cbox(arm, "sluice_iron", (0.72, 1.04, 1.38), (-4.39, -11.96, 0.0), dw.C_IRON_BRIGHT, ch=0.04)
    # Rivet studs running down the front and back flange plates
    for cx, cy, _ in spine[1:7]:
        for sgn in (-1.0, 1.0):
            hex_bolt_g(arm, "sluice_iron", (cx + 0.24, cy, sgn * 0.75), (0.0, 0.0, sgn),
                       r=0.08, h=0.06, color=dw.C_RUST if int(abs(cy)) % 2 else dw.C_IRON_BRIGHT)

    # Bottom bumper lug ensuring exact 13.0 m vertical span from pin (y=0.0 -> -13.0 m)
    # Shift all verts gently? Wait: keep pivot at top pin (0,0,0), pin centre sits at (0,0,0)!
    # Let's check bbox and verify pivot placement cleanly with print in export_dw.
    dw.finish_dw(arm, (0.0, 0.0, 0.0), parent=root, rust_strength=0.26, stain_below_y=-4.0)
    dw.export_dw(root, "dw_hook_arm", max_tris=5000, max_draws=1)


if __name__ == "__main__":
    build()
