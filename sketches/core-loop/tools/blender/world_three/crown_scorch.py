"""Crown breakable #8: crown_scorch (2.0 m wide x 0.05 m thick x 12.0 m long, tiles along Z).

The burnt line one ball wide that somebody left on the canvas deck: flat closed-manifold
strip with charred black core, feathered soot-brown shoulder, and faint toasted edge that
tiles cleanly end to end from z = -6.0 to +6.0.

Outputs:
  assets/models/world_three/crown_scorch.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, hn, mix3  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("crown_scorch")
    base = Part("Base")

    nx, nz = 10, 18
    hw, hl = 1.0, 6.0
    h_top, h_bot = 0.048, 0.0
    top_g, bot_g = [], []
    for j in range(nz + 1):
        tv = j / float(nz)
        zg = -hl + tv * (hl * 2.0)
        # Periodic wobble along Z so z=-6 and z=+6 match identically when tiled!
        wob = math.sin(tv * math.tau * 2.0) * 0.08 + math.sin(tv * math.tau * 3.0 + 0.7) * 0.04
        row_t, row_b = [], []
        for i in range(nx + 1):
            tu = i / float(nx)
            xg = -hw + tu * (hw * 2.0) + wob * (1.0 - abs(tu - 0.5) * 1.4)
            # Subtle crown thickness tapering cleanly toward side edges
            arch = math.sin(tu * math.pi)
            yt = h_bot + 0.008 + (h_top - 0.008) * arch
            row_t.append(base.bm.verts.new(w3.g(xg, yt, zg)))
            row_b.append(base.bm.verts.new(w3.g(xg, h_bot, zg)))
        top_g.append(row_t)
        bot_g.append(row_b)

    c_core = (0.09, 0.08, 0.08)
    c_soot = (0.24, 0.19, 0.15)
    c_toast = (0.58, 0.44, 0.28)
    c_violet = (0.30, 0.22, 0.36)

    for j in range(nz):
        tv = (j + 0.5) / float(nz)
        for i in range(nx):
            tu = (i + 0.5) / float(nx)
            dist = abs(tu - 0.5) * 2.0
            n = hn(i, int(round(tv * 8)) % 8, 91)
            if dist < 0.36:
                col = mix3(c_core, c_violet, 0.22 * n)
            elif dist < 0.72:
                col = mix3(c_core, c_soot, (dist - 0.36) / 0.36)
            else:
                col = mix3(c_soot, c_toast, (dist - 0.72) / 0.28)
            ft = base.bm.faces.new((top_g[j][i], top_g[j][i + 1], top_g[j + 1][i + 1], top_g[j + 1][i]))
            fb = base.bm.faces.new((bot_g[j][i + 1], bot_g[j][i], bot_g[j + 1][i], bot_g[j + 1][i + 1]))
            base.paint([ft, fb], "scorch", col)

    # Stitch all outer edges closed (manifold flat tile)
    for i in range(nx):
        f0 = base.bm.faces.new((bot_g[0][i], bot_g[0][i + 1], top_g[0][i + 1], top_g[0][i]))
        f1 = base.bm.faces.new((top_g[nz][i], top_g[nz][i + 1], bot_g[nz][i + 1], bot_g[nz][i]))
        base.paint([f0, f1], "scorch", c_soot)
    for j in range(nz):
        fl = base.bm.faces.new((top_g[j][0], top_g[j + 1][0], bot_g[j + 1][0], bot_g[j][0]))
        fr = base.bm.faces.new((bot_g[j][nx], bot_g[j + 1][nx], top_g[j + 1][nx], top_g[j][nx]))
        base.paint([fl, fr], "scorch", c_toast)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, weather=False)
    return root


def main():
    w3.export_w3(build(), "crown_scorch", max_tris=2000, max_draws=2)


if __name__ == "__main__":
    main()
