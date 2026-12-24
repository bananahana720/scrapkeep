"""Can the parts be told apart by outline alone? python3 outlines.py FLAT.json SHEET.png [PIXELS]

Draws each part as the driving player sees it, black and in its colours, and names the pairs whose outlines are most alike.
FLAT.json comes from parts_made.py --flat.
"""
import json
import sys

import numpy as np
from PIL import Image, ImageDraw

FINE, SPAN = 480, 23.4
# A working limit that says which pairs to look at, not a rule for the player. rivet_plating reaches 0.75 with focus_lens and
# 0.73 with spare_cell, and strangers who were shown all three named each of them.
SAME = 0.72


def later(node):
    return node.startswith("Grow") or node == "Spark"


def draw(faces, grown, colour):
    picture = Image.new("RGB", (FINE, FINE), "white")
    pen = ImageDraw.Draw(picture)
    for node, base, light, corners in sorted(faces, key=lambda f: -sum(c[1] for c in f[3]) / len(f[3])):
        if later(node) and not (grown and node.startswith("Grow")):
            continue
        fill = (0, 0, 0)
        if colour:
            fill = tuple(min(255, int(int(base[i:i + 2], 16) * (0.72 + 0.4 * max(0.0, light)))) for i in (0, 2, 4))
        pen.polygon([((c[0] / SPAN + 0.5) * FINE, (1.0 - (c[2] + 0.2) / SPAN) * FINE) for c in corners], fill=fill)
    return picture


def main(source, target, pixels=24):
    parts = json.load(open(source))
    cell, zoom = 150, 5
    across = 7
    rows = -(-len(parts) // across)
    sheet = Image.new("RGB", (across * (cell * 2 + 20), rows * (cell + pixels + 44)), "white")
    pen = ImageDraw.Draw(sheet)
    masks = {}
    for i, (name, faces) in enumerate(parts.items()):
        x, y = i % across * (cell * 2 + 20) + 8, i // across * (cell + pixels + 44) + 6
        black, tint, grown = draw(faces, False, False), draw(faces, False, True), draw(faces, True, False)
        masks[name] = np.asarray(black.convert("L").resize((96, 96), Image.BOX)) < 128
        small = [p.resize((pixels, pixels), Image.LANCZOS) for p in (black, tint)]
        for k, p in enumerate(small):
            sheet.paste(p.resize((pixels * zoom, pixels * zoom), Image.NEAREST), (x + k * cell, y))
        # At true size: upright as on the rack, then lying as on the ball's right side, then with both growth steps.
        for k, p in enumerate((small[0], small[1], small[0].rotate(-90), small[1].rotate(-90), grown.resize((pixels, pixels), Image.LANCZOS),
                               draw(faces, True, True).resize((pixels, pixels), Image.LANCZOS))):
            sheet.paste(p, (x + k * (pixels + 10), y + pixels * zoom + 8))
        pen.text((x, y + pixels * zoom + pixels + 14), name, fill="black")
    sheet.save(target)
    names, pairs = list(masks), []
    for i, one in enumerate(names):
        for other in names[:i]:
            a, b = masks[one], masks[other]
            best = max(np.logical_and(a, s).sum() / np.logical_or(a, s).sum() for s in (b, b[:, ::-1]))
            pairs.append((best, one, other))
    for share, one, other in sorted(pairs, reverse=True)[:14]:
        print("%.2f %s %s%s" % (share, one, other, "  TOO ALIKE" if share > SAME else ""))


main(sys.argv[1], sys.argv[2], *[int(a) for a in sys.argv[3:]])
