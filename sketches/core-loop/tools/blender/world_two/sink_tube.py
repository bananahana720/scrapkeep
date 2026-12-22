"""World 2 Sinkhole piece #8: sink_tube_rib.glb and sink_tube_mouth.glb.

Exact oval cross-section from `water_tube.gd` (`origin/t3/dig-pit-sinkhole-level-plans`):
  - Full bore half sizes: (4.0, 8.0) -> 8 m wide x 16 m tall INSIDE.
  - Mouth flare half sizes: (20.0, 14.0) -> 40 m wide x 28 m tall at z = -30.0 m, tapering to
    (4.0, 8.0) at z = 0.0 m via smoothstep, floor kept level: lift(s) = half(s).y - 8.0.
  - Ball rides over the CEILING inside, so NOTHING may ever stick inward past the oval!

Origins: (0, 0, 0) on the bore middle line at z = 0.0 (narrow end of mouth; center of rib).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_tube.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, g  # noqa: E402
import common  # noqa: E402

BORE_W = 4.0   # half width (8 m wide inside)
BORE_H = 8.0   # half height (16 m tall inside)
MOUTH_W = 20.0  # half width (40 m wide at entrance)
MOUTH_H = 14.0  # half height (28 m tall at entrance)
MOUTH_L = 30.0


def _smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / max(1e-6, b - a)))
    return t * t * (3.0 - 2.0 * t)


def build_rib():
    """Closed manifold riveted iron structural rib hugging strictly OUTSIDE (4.04, 8.04) oval."""
    w2.setup_w2_slots()
    root = common.empty("SinkTubeRib")
    steel = Part("RibSteel")

    segs = 40
    in_rx, in_ry = BORE_W + 0.04, BORE_H + 0.04
    out_rx, out_ry = BORE_W + 0.86, BORE_H + 0.86
    hz = 0.36

    r_fi, r_fo, r_bi, r_bo = [], [], [], []
    for i in range(segs):
        q = 2.0 * math.pi * i / segs
        sx, cy = math.sin(q), -math.cos(q)
        r_fi.append(steel.bm.verts.new(Vector(g(sx * in_rx, cy * in_ry, hz))))
        r_fo.append(steel.bm.verts.new(Vector(g(sx * out_rx, cy * out_ry, hz))))
        r_bi.append(steel.bm.verts.new(Vector(g(sx * in_rx, cy * in_ry, -hz))))
        r_bo.append(steel.bm.verts.new(Vector(g(sx * out_rx, cy * out_ry, -hz))))

    faces = []
    for i in range(segs):
        j = (i + 1) % segs
        col = w2.C_IRON_LT if i % 4 == 0 else w2.C_IRON_DK
        f_f = steel.bm.faces.new((r_fi[i], r_fo[i], r_fo[j], r_fi[j]))
        f_b = steel.bm.faces.new((r_bi[j], r_bo[j], r_bo[i], r_bi[i]))
        f_o = steel.bm.faces.new((r_fo[i], r_bo[i], r_bo[j], r_fo[j]))
        f_i = steel.bm.faces.new((r_bi[i], r_fi[i], r_fi[j], r_bi[j]))
        steel.paint([f_f, f_b, f_o, f_i], "steel", col)
        faces.extend([f_f, f_b, f_o, f_i])

    # Outer flange stiffener tabs deeply embedded into out_rx/out_ry (zero inward protrusion, zero float!)
    for i in range(0, segs, 5):
        q = 2.0 * math.pi * i / segs
        sx, cy = math.sin(q), -math.cos(q)
        ox, oy = sx * (out_rx - 0.04), cy * (out_ry - 0.04)
        nx, ny = sx / out_rx, cy / out_ry
        nl = math.hypot(nx, ny)
        w2.hex_bolt(steel, "steel", (ox, oy, 0.0), (nx / nl, ny / nl, 0.0), r=0.16, h=0.44, color=w2.C_IRON_LT)

    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=-5.0)
    w2.export_w2_camp(root, "sink_tube_rib", max_tris=2000, max_draws=1)


def build_mouth():
    """Flared stone lip (40x28 m at z=-30 down to 8x16 m at z=0), floor kept level."""
    w2.setup_w2_slots()
    root = common.empty("SinkTubeMouth")
    rock = Part("MouthRock")
    steel = Part("MouthSteel")

    rings_z = 12
    segs = 32
    wall_t = 1.65

    in_rings = []
    out_rings = []
    for k in range(rings_z + 1):
        t = k / rings_z  # 0 at wide entrance z=-30, 1 at narrow throat z=0
        z = -MOUTH_L * (1.0 - t)
        s = _smoothstep(0.0, 1.0, 1.0 - t)
        rx = BORE_W + (MOUTH_W - BORE_W) * s
        ry = BORE_H + (MOUTH_H - BORE_H) * s
        lift = ry - BORE_H
        ri = []
        ro = []
        for i in range(segs):
            q = 2.0 * math.pi * i / segs
            sx, cy = math.sin(q), -math.cos(q)
            ri.append(rock.bm.verts.new(Vector(g(sx * rx, cy * ry + lift, z))))
            ro.append(rock.bm.verts.new(Vector(g(sx * (rx + wall_t), cy * (ry + wall_t) + lift, z))))
        in_rings.append(ri)
        out_rings.append(ro)

    for k in range(rings_z):
        col = (0.68, 0.71, 0.76) if k % 2 == 0 else (0.82, 0.85, 0.90)
        for i in range(segs):
            j = (i + 1) % segs
            fi = rock.bm.faces.new((in_rings[k][i], in_rings[k + 1][i], in_rings[k + 1][j], in_rings[k][j]))
            fo = rock.bm.faces.new((out_rings[k][j], out_rings[k + 1][j], out_rings[k + 1][i], out_rings[k][i]))
            rock.paint([fi, fo], "basalt_columns", col)

    # Cap both wide entrance (k=0) and narrow throat (k=rings_z) rims closed manifold with basalt_hex!
    for i in range(segs):
        j = (i + 1) % segs
        f0 = rock.bm.faces.new((out_rings[0][i], out_rings[0][j], in_rings[0][j], in_rings[0][i]))
        f1 = rock.bm.faces.new((in_rings[-1][i], in_rings[-1][j], out_rings[-1][j], out_rings[-1][i]))
        rock.paint([f0, f1], "basalt_hex", (0.86, 0.88, 0.92))

    # Heavy lighter-iron entrance collar band framing the 40x28 m mouth rim outside the stone edge
    s0 = 1.0
    rx0, ry0 = MOUTH_W + 0.55, MOUTH_H + 0.55
    lift0 = MOUTH_H - BORE_H
    fi_v, fo_v, bi_v, bo_v = [], [], [], []
    for i in range(segs):
        q = 2.0 * math.pi * i / segs
        sx, cy = math.sin(q), -math.cos(q)
        fi_v.append(steel.bm.verts.new(Vector(g(sx * rx0, cy * ry0 + lift0, -MOUTH_L + 0.9))))
        fo_v.append(steel.bm.verts.new(Vector(g(sx * (rx0 + 1.45), cy * (ry0 + 1.45) + lift0, -MOUTH_L + 0.9))))
        bi_v.append(steel.bm.verts.new(Vector(g(sx * rx0, cy * ry0 + lift0, -MOUTH_L - 0.1))))
        bo_v.append(steel.bm.verts.new(Vector(g(sx * (rx0 + 1.45), cy * (ry0 + 1.45) + lift0, -MOUTH_L - 0.1))))
    for i in range(segs):
        j = (i + 1) % segs
        fs = [
            steel.bm.faces.new((fi_v[i], fo_v[i], fo_v[j], fi_v[j])),
            steel.bm.faces.new((bi_v[j], bo_v[j], bo_v[i], bi_v[i])),
            steel.bm.faces.new((fo_v[i], bo_v[i], bo_v[j], fo_v[j])),
            steel.bm.faces.new((bi_v[i], fi_v[i], fi_v[j], bi_v[j])),
        ]
        steel.paint(fs, "steel", w2.C_IRON_LT if i % 4 == 0 else w2.C_IRON_DK)

    w2.finish_pivot(rock, (0.0, 0.0, 0.0), parent=root)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.0)
    w2.export_w2_camp(root, "sink_tube_mouth", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build_rib()
    build_mouth()
