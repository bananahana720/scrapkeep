"""Story prop #4: rota_board.glb (400..1,500 tris)

Wall-hung framed slate board (0.76 x 0.56 x 0.06 m) with chalk lines, forged iron
hooks, and brass crew tags (zero readable words):
  - Mitered weathered timber frame + narrow chalk ledge along bottom
  - 1K dusty blue-grey chalk slate (`rota_slate.png`)
  - 2 rows x 5 forged iron nail hooks holding slightly askew round brass tags
    (one hook empty, one tag hung with a small round punch hole near its top!)

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/rota_board.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _story_common as sc  # noqa: E402

TEX_SLATE = os.path.join(sc.TEX_DIR, "rota_slate.png")
TEX_OAK = os.path.join(sc.TEX_DIR, "oak_wood.png")


def build():
    sc.reset()
    root = sc.make_root("rota_board")
    b = sc.Builder("rota_board_body", (0.0, 0.0, 0.0))

    w, h = 0.76, 0.56
    # Dark backing + beveled timber outer frame + bottom chalk ledge!
    b.box("oak_dark", (w, h, 0.024), (0.0, 0.0, -0.012))
    b.box("oak_wood", (w, 0.044, 0.042), (0.0, h * 0.5 - 0.022, 0.008), ch=0.005)
    b.box("oak_wood", (w, 0.044, 0.060), (0.0, -h * 0.5 + 0.022, 0.016), ch=0.005)  # ledge
    for sx in (-1.0, 1.0):
        b.box("oak_wood", (0.044, h - 0.08, 0.042), (sx * (w * 0.5 - 0.022), 0.0, 0.008), ch=0.005)
    # Two rows x 5 forged iron hooks holding brass tags (one hook left empty!)
    for r, hy in enumerate((0.105, -0.095)):
        for c in range(5):
            hx = -0.24 + c * 0.12
            # Forged hook peg
            b.cyl("cast_iron", (hx, hy, -0.002), (hx, hy, 0.032), 0.006, 0.005, segs=8)
            b.cyl("cast_iron", (hx, hy, 0.032), (hx, hy + 0.010, 0.038), 0.005, 0.004, segs=6)
            if r == 1 and c == 3:
                continue  # one empty hook!
            # Round brass crew tag dangling slightly askew from the hook
            skew = (sc.hn(13 + r * 5, c) - 0.5) * 0.16
            b.cyl("brass_aged", (hx + math.sin(skew) * 0.006, hy - 0.036, 0.018),
                  (hx + math.sin(skew) * 0.006, hy - 0.036, 0.023), 0.028, 0.028, segs=14, smooth=True)
            # Tiny top hole eyelet on tag
            b.cyl("cast_iron", (hx, hy - 0.015, 0.017), (hx, hy - 0.015, 0.025), 0.0045, 0.0045, segs=8)

    b.to_object(parent=root, image_map={"oak_wood": TEX_OAK, "oak_dark": TEX_OAK}, uv_scale=2.2)

    # UV-mapped dusty chalk slate panel inset inside frame
    sb = sc.Builder("rota_slate", (0.0, 0.0, 0.002))
    sb.uv_quad("rota_slate", w - 0.088, h - 0.088, (0.0, 0.0, 0.002))
    sb.to_object(parent=root, image_map={"rota_slate": TEX_SLATE})

    print(f"BUDGET rota_board near={sc.tri_count(root)} (400..1500)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "rota_board.glb"))


if __name__ == "__main__":
    build()
