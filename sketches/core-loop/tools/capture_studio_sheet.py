#!/usr/bin/env python3
"""Finishes the photographs of capture_studio.gd: thin arrows, the scale mark's length, WebP and contact sheets.

capture_studio_sheet.py PLAN.json RAW_FOLDER OUT_FOLDER

The plan: {"pictures": [{"file", "raw", "crop": [x, y, w, h], "marks": [{"at": [x, y], "text", "label": [x, y]}]}],
"sheets": [{"file", "columns", "title", "pictures": [[file, caption], ...]}]}. Places are shares of the finished
picture. "letters" is the height of the words on a picture 1600 wide: a picture that stands on a third of a page needs
54. "raw" is a name in RAW_FOLDER or an absolute path. Nothing is painted over or corrected: only arrows and
words lie on top.
"""

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

WIDE = 1600
FONT = Path(__file__).resolve().parent.parent / "assets/fonts/BarlowSemiCondensed-Bold.ttf"
INK = (33, 28, 24)
PAPER = (240, 233, 221)
SHEET = (232, 225, 214)
SMOOTH = 2


def words(size):
    return ImageFont.truetype(str(FONT), size)


def arrow(draw, start, end, size):
    """A thin line with a pale edge, so that it reads on dark steel and on pale ground, and a small open ring at its end."""
    ring = 7 * size
    way = math.atan2(end[1] - start[1], end[0] - start[0])
    stop = (end[0] - ring * math.cos(way), end[1] - ring * math.sin(way))
    for colour, more in ((PAPER, 3), (INK, 0)):
        draw.line([start, stop], fill=colour, width=int((2 + more) * size))
        reach = ring + more * size / 2
        draw.ellipse([end[0] - reach, end[1] - reach, end[0] + reach, end[1] + reach], outline=colour, width=int((2 + more) * size))


def label(draw, at, text, font, size):
    left, top, right, bottom = draw.multiline_textbbox((0, 0), text, font=font, align="center")
    wide, tall = right - left, bottom - top
    pad = 9 * size
    box = [at[0] - wide / 2 - pad, at[1] - tall / 2 - pad, at[0] + wide / 2 + pad, at[1] + tall / 2 + pad]
    draw.rounded_rectangle(box, radius=5 * size, fill=PAPER, outline=INK, width=int(1.5 * size))
    draw.multiline_text((at[0] - wide / 2 - left, at[1] - tall / 2 - top), text, font=font, fill=INK, align="center")
    return box


def rim(box, toward):
    """Where a line from the middle of a label leaves its box."""
    middle = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2)
    dx, dy = toward[0] - middle[0], toward[1] - middle[1]
    share = min((box[2] - box[0]) / 2 / max(abs(dx), 1e-6), (box[3] - box[1]) / 2 / max(abs(dy), 1e-6))
    return (middle[0] + dx * share, middle[1] + dy * share)


def length_text(metres):
    return f"{metres:g} m" if metres >= 1 else f"{metres * 100:g} cm"


def finish(row, raw_dir):
    source = Path(row["raw"]) if row["raw"].startswith("/") else raw_dir / f"{row['raw']}.png"
    image = Image.open(source).convert("RGB")
    full = image.size
    x, y, w, h = row.get("crop", [0, 0, 1, 1])
    image = image.crop((round(x * full[0]), round(y * full[1]), round((x + w) * full[0]), round((y + h) * full[1])))
    out = (WIDE, round(WIDE * image.height / image.width))
    image = image.resize((out[0] * SMOOTH, out[1] * SMOOTH), Image.LANCZOS)
    draw = ImageDraw.Draw(image)
    facts = source.with_suffix(".json")
    bar = json.loads(facts.read_text()).get("bar") if facts.exists() else None
    if bar:
        spots = [((p[0] / full[0] - x) / w * image.width, (p[1] / full[1] - y) / h * image.height) for p in (bar["from"], bar["to"])]
        font = words(row.get("letters", 34) * 0.7 * SMOOTH)
        middle = (spots[0][0] + spots[1][0]) / 2
        draw.text((middle, min(spots[0][1], spots[1][1]) - 10 * SMOOTH), length_text(bar["metres"]), font=font, fill=INK, anchor="mb")
    for mark in row.get("marks", []):
        end = (mark["at"][0] * image.width, mark["at"][1] * image.height)
        at = (mark["label"][0] * image.width, mark["label"][1] * image.height)
        box = label(draw, at, mark["text"], words(row.get("letters", 34) * SMOOTH), SMOOTH)
        arrow(draw, rim(box, end), end, SMOOTH)
    return image.resize(out, Image.LANCZOS)


def sheet(row, out_dir):
    columns, cell, gap, head = row["columns"], 760, 16, 70
    tiles = []
    for name, caption in row["pictures"]:
        tile = Image.open(out_dir / f"{name}.webp").convert("RGB")
        tiles.append((tile.resize((cell, round(cell * tile.height / tile.width)), Image.LANCZOS), caption))
    rows = [tiles[i : i + columns] for i in range(0, len(tiles), columns)]
    talls = [max(tile.height for tile, _ in line) + 44 for line in rows]
    page = Image.new("RGB", (columns * (cell + gap) + gap, head + sum(talls) + gap * len(rows)), SHEET)
    draw = ImageDraw.Draw(page)
    draw.text((gap, head / 2), row["title"], font=words(38), fill=INK, anchor="lm")
    y = head
    for line, tall in zip(rows, talls):
        for i, (tile, caption) in enumerate(line):
            x = gap + i * (cell + gap)
            page.paste(tile, (x, y))
            draw.text((x, y + tile.height + 6), caption, font=words(25), fill=INK)
        y += tall + gap
    page.save(out_dir / f"{row['file']}.webp", quality=86)


def main():
    plan = json.loads(Path(sys.argv[1]).read_text())
    raw_dir, out_dir = Path(sys.argv[2]), Path(sys.argv[3])
    out_dir.mkdir(parents=True, exist_ok=True)
    for row in plan.get("pictures", []):
        target = out_dir / f"{row['file']}.webp"
        target.parent.mkdir(parents=True, exist_ok=True)
        finish(row, raw_dir).save(target, quality=88)
    for row in plan.get("sheets", []):
        sheet(row, out_dir)


main()
