"""One atlas for every made part, from the project's own surfaces: python3 atlas.py OUT_DIR

Four by four tiles in the order of kit.METALS. The colour picture is grey detail that multiplies the vertex colour, so a part
keeps its colours where the atlas is not drawn. ORM: shade, roughness, metal.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
# The share of a tile that shows the band beside an edge, as in kit.STRIP.
STRIP = 0.2
PBR = os.path.join(HERE, "..", "..", "..", "assets", "textures", "pbr")
TILE = 512
# Metal in kit.METALS order: colour detail, its contrast, pits in the casting, brush marks, metal, roughness.
# The sources are cut where no wall seam runs through them.
ROWS = [
    ("iron", "steel", 0.7, 1.0, 0.0, 0.55, 0.68),
    ("green", "chips", 0.9, 0.35, 0.0, 0.10, 0.58),
    ("steel", "steel", 0.5, 0.15, 0.6, 0.85, 0.42),
    ("brass", "steel", 0.5, 0.12, 0.4, 0.90, 0.36),
    ("copper", "steel", 0.5, 0.15, 0.5, 0.85, 0.38),
    ("rubber", "soot", 0.5, 0.35, 0.0, 0.0, 0.85),
    ("rope", "rope", 0.8, 0.0, 0.0, 0.0, 0.92),
    ("ceramic", "steel", 0.15, 0.05, 0.0, 0.0, 0.22),
    ("cream", "chips", 0.9, 0.2, 0.0, 0.05, 0.40),
    ("dark", "soot", 0.4, 0.3, 0.0, 0.2, 0.80),
    ("stamp", "steel", 0.3, 0.05, 0.0, 0.90, 0.40),
    ("gunmetal", "steel", 0.5, 0.4, 0.3, 0.75, 0.48),
    ("blue", "chips", 0.9, 0.3, 0.0, 0.10, 0.52),
    ("violet", "chips", 0.9, 0.3, 0.0, 0.10, 0.52),
    ("glass", "steel", 0.1, 0.0, 0.0, 0.0, 0.12),
    ("number", "chips", 0.3, 0.0, 0.0, 0.05, 0.45),
]
# Enamel is knocked off in flakes: the colour under it, over the enamel's own, since the picture multiplies the vertex colour.
FLAKES = {"green": ("5e3a24", "76835f"), "cream": ("5b3a26", "ddd2b4"), "blue": ("33251d", "3f5d86"), "violet": ("4a3020", "776a8a")}
# Bare metal rusts in stains.
STAINS = {"iron": 0.9, "steel": 0.55, "gunmetal": 0.8, "copper": 0.2, "brass": 0.25, "number": 0.25}
NUMBERS = ("04", "20", "29", "26", "45", "58", "64", "90")
FACE = os.path.join(HERE, "..", "..", "..", "assets", "fonts", "BarlowSemiCondensed-Bold.ttf")
SOURCES = {"steel": "nb3_w1_hot_steel", "chips": "w1_signal_orange", "soot": "nb3_w1_soot", "rope": "w1_mooring_rope"}


def grey(name):
    picture = Image.open(os.path.join(PBR, name + ".png")).convert("L").resize((TILE, TILE), Image.LANCZOS)
    data = np.asarray(picture, dtype=np.float32) / 255.0
    return data - data.mean()


def bumps(height):
    dy, dx = np.gradient(height)
    way = np.dstack([-dx, dy, np.full_like(dx, 1.0)])
    return way / np.linalg.norm(way, axis=2, keepdims=True) * 0.5 + 0.5


def clouds(rng, coarse, fine):
    """Even noise from 0 to 1, tile by tile without a seam that matters."""
    total = np.zeros((TILE, TILE), np.float32)
    for size, share in ((coarse, 1.0), (fine, 0.55)):
        n = TILE // size
        small = Image.fromarray((rng.random((n + 1, n + 1)) * 255).astype(np.uint8)).resize((TILE, TILE), Image.BICUBIC)
        total += np.asarray(small, np.float32) / 255.0 * share
    ranks = total.ravel().argsort().argsort().reshape(TILE, TILE)
    return ranks.astype(np.float32) / ranks.size


def ratio(under, over):
    def linear(name):
        c = np.array([int(name[i:i + 2], 16) / 255.0 for i in (0, 2, 4)])
        return ((c + 0.055) / 1.055) ** 2.4
    share = np.clip(linear(under) / linear(over), 0.0, 1.0)
    return (1.055 * share ** (1 / 2.4) - 0.055).astype(np.float32)


def numbers():
    """Eight stencilled numbers, two across and four up, dark on light."""
    sheet = Image.new("L", (TILE, TILE), 255)
    pen, face = ImageDraw.Draw(sheet), ImageFont.truetype(FACE, 112)
    for i, text in enumerate(NUMBERS):
        x, y = (i % 2 + 0.5) * TILE / 2, TILE - (i // 2 + 0.5) * TILE / 4
        pen.text((x, y), text, font=face, fill=30, anchor="mm")
        for part in (-1, 1):
            middle = x + part * pen.textlength(text, font=face) / 4
            pen.rectangle((middle - 4, y - 60, middle + 4, y + 60), fill=255)
    return np.asarray(sheet, np.float32) / 255.0


def plate():
    """The maker's mark in relief: a dam of three arches in a cog wheel, a star on each side, a rivet in each corner."""
    big = Image.new("L", (TILE * 2, TILE * 2), 0)
    pen = ImageDraw.Draw(big)
    u, mid = TILE / 256.0, TILE

    def cog(x, y, r, teeth, depth, fill):
        turns = [(k + s) / teeth * 2 * np.pi for k in range(teeth) for s in (0.0, 0.45, 0.55, 0.95)]
        pen.polygon([(x + (r if i % 4 < 2 else r - depth) * np.cos(a), y + (r if i % 4 < 2 else r - depth) * np.sin(a)) for i, a in enumerate(turns)], fill=fill)

    pen.rounded_rectangle((12 * u, mid - 116 * u, TILE * 2 - 12 * u, mid + 116 * u), 18 * u, outline=255, width=int(8 * u))
    cog(mid, mid, 98 * u, 16, 14 * u, 255)
    pen.ellipse((mid - 72 * u, mid - 72 * u, mid + 72 * u, mid + 72 * u), fill=0)
    pen.rectangle((mid - 58 * u, mid - 30 * u, mid + 58 * u, mid + 34 * u), fill=255)
    for k in (-1, 0, 1):
        x = mid + k * 37 * u
        pen.rounded_rectangle((x - 13 * u, mid - 14 * u, x + 13 * u, mid + 60 * u), 13 * u, fill=0)
    for side in (-1, 1):
        x = mid + side * 162 * u
        pen.polygon([(x + (40 if i % 2 == 0 else 17) * u * np.sin(i * np.pi / 5), mid - (40 if i % 2 == 0 else 17) * u * np.cos(i * np.pi / 5)) for i in range(10)], fill=255)
        for y in (-88, 88):
            pen.ellipse((mid + side * 222 * u - 12 * u, mid + y * u - 12 * u, mid + side * 222 * u + 12 * u, mid + y * u + 12 * u), fill=255)
    return np.asarray(big.filter(ImageFilter.GaussianBlur(3 * u)).resize((TILE, TILE), Image.LANCZOS), dtype=np.float32) / 255.0


def main(out):
    rng = np.random.default_rng(7)
    side = TILE * 4
    colour = np.full((side, side, 3), 0.92, np.float32)
    normal = np.tile(np.array([0.5, 0.5, 1.0], np.float32), (side, side, 1))
    orm = np.tile(np.array([1.0, 0.7, 0.0], np.float32), (side, side, 1))
    pitted = np.asarray(Image.open(os.path.join(PBR, "salvage_pitted_iron_mask.png")).convert("RGB").resize((TILE, TILE), Image.LANCZOS), dtype=np.float32)[..., 1] / 255.0
    pitted -= pitted.mean()
    lines = np.repeat(rng.random((TILE, 1), dtype=np.float32), TILE, axis=1) * 0.6 + rng.random((TILE, TILE), dtype=np.float32) * 0.4
    lines = (lines + np.roll(lines, 1, 1) + np.roll(lines, 2, 1)) / 3.0 - 0.5
    for i, (metal_name, source, contrast, pits, brushed, metal, rough) in enumerate(ROWS):
        # UV runs upward, pictures run downward.
        x, y = i % 4 * TILE, side - (i // 4 + 1) * TILE
        spot = np.s_[y:y + TILE, x:x + TILE]
        detail = grey(SOURCES[source] + "_albedo")
        grain = 0.35 if metal_name in FLAKES else 1.0
        colour[spot] = np.clip(0.92 + detail * contrast * grain + pitted * pits * 0.25 + lines * brushed * 0.12, 0.3, 1.0)[..., None]
        relief = plate() if metal_name == "stamp" else 0.0
        colour[spot] *= (0.45 + 0.55 * relief)[..., None] if metal_name == "stamp" else 1.0
        if metal_name == "number":
            colour[spot] *= numbers()[..., None]
        bare = np.zeros((TILE, TILE), np.float32)
        if metal_name in FLAKES:
            # The strip beside an edge, the edge at its foot: bare there, whole at the top.
            deep = round(TILE * STRIP)
            flakes = np.asarray(Image.fromarray((clouds(rng, 32, 8) * 255).astype(np.uint8)).resize((TILE * 2, TILE), Image.BICUBIC), np.float32)[-deep:, :TILE] / 255.0
            reach = np.linspace(1.0, 0.0, deep, dtype=np.float32)[:, None]
            bare[-deep:] = np.clip((flakes - 0.35 - 0.75 * reach ** 0.8) * 30.0, 0.0, 1.0)
            # On the faces the paint holds, but rust has run down it. Down the picture is down the part.
            for _ in range(9):
                x, y, long, wide = rng.integers(20, TILE - 20), rng.integers(0, TILE - deep - 180), rng.integers(60, 170), rng.uniform(2.5, 5.5)
                fall = np.linspace(1.0, 0.0, long, dtype=np.float32)[:, None]
                across = np.abs(np.arange(-12, 13, dtype=np.float32))[None, :]
                run = np.clip(1.4 - across / (wide * (0.45 + 0.55 * fall)), 0.0, 1.0) * fall * 0.6
                bare[y:y + long, x - 12:x + 13] = np.maximum(bare[y:y + long, x - 12:x + 13], run)
            colour[spot] *= 1.0 - bare[..., None] * (1.0 - ratio(*FLAKES[metal_name]))
        if metal_name in STAINS:
            stain = np.clip((clouds(rng, 64, 8) - 0.6) * 2.5, 0.0, 1.0) * STAINS[metal_name]
            colour[spot] *= 1.0 - stain[..., None] * (1.0 - np.array([0.92, 0.70, 0.52], np.float32))
        height = relief * 14.0 + pitted * pits * 2.2 + lines * brushed * 0.5 + (detail * 3.0 * grain if source != "steel" else 0.0) - bare * 2.5
        normal[spot] = bumps(height)
        orm[spot][..., 1] = np.clip(rough + bare * 0.3 - detail * contrast * 0.6 * grain + lines * brushed * 0.2, 0.15, 1.0)
        orm[spot][..., 2] = metal
    os.makedirs(out, exist_ok=True)
    for name, data in (("albedo", colour), ("normal", normal), ("orm", orm)):
        Image.fromarray((data * 255.0 + 0.5).astype(np.uint8)).convert("RGB").save(os.path.join(out, "made_parts_%s.png" % name))


main(sys.argv[1])
