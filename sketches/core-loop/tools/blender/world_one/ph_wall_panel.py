"""Powerhouse door-height brick wall panel (6 x 4 x 0.6 m), with and without the brown flood line.

Environmental storytelling centerpiece (slice-powerhouse.md):
  A brown flood line runs round all four walls at ~3.85 m. It stops on one panel behind
  the boiler. Those bricks were laid AFTER the flood to brick up the control room.

Outputs:
  assets/models/world_one/ph_wall_panel_tide.glb   (park_large, 1 draw `brick`)
  assets/models/world_one/ph_wall_panel_clean.glb  (park_large, 1 draw `brick`)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_wall_panel.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, hn, mix3, mul3, tide_tint  # noqa: E402
import common  # noqa: E402

W = 6.0
H = 4.0
D = 0.60
MORTAR_D = 0.50
COURSE_H = 0.262
BRICK_H = 0.218
BRICK_GAP = 0.042


def build_panel(out_name, with_tide):
    ph.setup_slots()
    root = common.empty("WallPanelTide" if with_tide else "WallPanelClean")
    p = Part("WallPanelTideMesh" if with_tide else "WallPanelCleanMesh")

    # Recessed mortar core (split vertically when with_tide so the 3.85 m flood line is crisp!)
    if with_tide:
        for lo, hi in ((0.0, 1.3), (1.3, 3.55), (3.55, 3.98), (3.98, H)):
            cy = 0.5 * (lo + hi)
            gbox(p, "brick", (W - 0.06, hi - lo, MORTAR_D), (0.0, cy, 0.0), tide_tint(ph.C_MORTAR, cy, strength=1.0))
    else:
        gbox(p, "brick", (W - 0.06, H, MORTAR_D), (0.0, H * 0.5, 0.0), ph.C_MORTAR_FRESH)

    # A couple missing/chipped bricks on the aged tide panel; clean panel has hastily squeezed top mortar
    missing = {(6, 2), (10, 8), (11, 8)} if with_tide else set()

    rows = int(H / COURSE_H)
    for r in range(rows):
        y = r * COURSE_H + BRICK_H * 0.5 + 0.02
        if y + BRICK_H * 0.5 > H:
            break
        is_header = (r % 6) == 3
        bw_nom = 0.28 if is_header else 0.54
        step = bw_nom + BRICK_GAP
        shift = (step * 0.5) if (r % 2 == 1 and not is_header) else 0.0
        x = -W * 0.5 - shift
        c_idx = 0
        while x < W * 0.5:
            x0 = max(-W * 0.5, x)
            x1 = min(W * 0.5, x + bw_nom)
            bw = x1 - x0
            if bw > 0.10:
                cx = 0.5 * (x0 + x1)
                if (r, c_idx) in missing:
                    gbox(p, "brick", (bw * 0.92, BRICK_H * 0.92, MORTAR_D + 0.012), (cx, y, 0.0), mul3(ph.C_MORTAR, 0.42))
                else:
                    tag = "pt" if with_tide else "pc"
                    r1 = hn(tag, r, c_idx, "c1")
                    r2 = hn(tag, r, c_idx, "c2")
                    if with_tide:
                        col = mix3(ph.C_BRICK_A, ph.C_BRICK_B, r1)
                        if r2 > 0.78:
                            col = mix3(col, ph.C_BRICK_CLINK, 0.52)
                        col = tide_tint(mul3(col, 0.92 + 0.14 * hn(tag, r, c_idx, "v")), y, strength=1.0,
                                        wobble=(hn(tag, r, c_idx, "w") - 0.5) * 0.12)
                    else:
                        # Freshly laid post-flood batch: noticeably warmer terracotta, ZERO flood mark!
                        col = mix3(ph.C_BRICK_FRESH, ph.C_BRICK_A, r1 * 0.55)
                        col = mul3(col, 0.96 + 0.08 * hn(tag, r, c_idx, "v"))
                    dz_jit = (hn(tag, r, c_idx, "z") - 0.5) * (0.028 if with_tide else 0.042)
                    rot_y = (hn(tag, r, c_idx, "ry") - 0.5) * (0.028 if with_tide else 0.045)
                    cbox(p, "brick", (bw, BRICK_H, D + dz_jit), (cx, y, dz_jit * 0.4), col, ch=0.018, rot=(0.0, rot_y, 0.0))
            x += step
            c_idx += 1

    if not with_tide:
        # Sloppy hand-troweled mortar blobs squeezed along top seam where post-flood crew sealed the panel!
        for k in range(7):
            mx = -2.4 + k * 0.8 + (hn("blob", k) - 0.5) * 0.25
            gbox(p, "brick", (0.42, 0.08, D + 0.03), (mx, H - 0.05, 0.0), ph.C_MORTAR_FRESH)

    ph.finish_part(p, parent=root)
    ph.check_and_export(root, out_name, max_tris=16000, max_draws=3)


if __name__ == "__main__":
    build_panel("ph_wall_panel_tide", with_tide=True)
    build_panel("ph_wall_panel_clean", with_tide=False)
