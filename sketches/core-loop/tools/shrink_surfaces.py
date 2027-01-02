#!/usr/bin/env python3
"""Bring a packed texture stack down to the size surfaces.json gives it, without the scans it was made from.

usage: shrink_surfaces.py <stack> [folder to write to]

Colour is averaged as light. Normals are averaged as directions, and where they disagreed the roughness goes up, so that
relief too fine for the smaller layer still scatters the light. Each layer is done alone and wraps, so no neighbour
bleeds in at its edge. Set the stack's size in surfaces.json first. Needs numpy and Pillow.
"""

import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parent.parent / "assets/textures/surfaces"
Image.MAX_IMAGE_PIXELS = None


def halved(a):
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def byte(a):
    return (np.clip(a, 0, 1) * 255).round().astype(np.uint8)


def colour(layer):
    light = np.where(layer <= 0.04045, layer / 12.92, ((layer + 0.055) / 1.055) ** 2.4)
    light[..., 3] = layer[..., 3]
    small = halved(light)
    out = np.where(small <= 0.0031308, small * 12.92, 1.055 * np.maximum(small, 1e-9) ** (1 / 2.4) - 0.055)
    out[..., 3] = small[..., 3]
    return out


def relief(layer):
    n = layer[..., :3] * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    mean = halved(n)
    length = np.clip(np.linalg.norm(mean, axis=2, keepdims=True), 1e-3, 1)
    spread = (1 - length) / length
    rough = np.clip(np.sqrt(np.sqrt(halved(layer[..., 3:] ** 4) + spread)), 0, 1)
    return np.concatenate([mean / length * 0.5 + 0.5, rough], 2)


def main():
    stack = sys.argv[1]
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else HOME
    book = json.loads((HOME / "surfaces.json").read_text())
    quality = book.get("quality", {}).get(stack, [88, 84])
    size = book.get("sizes", {}).get(stack, book["size"])
    for kind, made, q in (("ah", colour, (quality[0], 86)), ("nr", relief, (quality[1], 80))):
        name = f"{stack}_{kind}.webp"
        whole = np.asarray(Image.open(HOME / name).convert("RGBA"))
        cols, rows = book["grid"] if len(book["stacks"][stack]) > 4 else (2, 2)
        h, w = whole.shape[0] // rows, whole.shape[1] // cols
        if w != size * 2:
            raise SystemExit(f"{name} has layers of {w} pixels, this halves {size * 2} to the {size} of surfaces.json")
        small = np.empty((whole.shape[0] // 2, whole.shape[1] // 2, 4), np.uint8)
        for r in range(rows):
            for c in range(cols):
                layer = whole[r * h:(r + 1) * h, c * w:(c + 1) * w].astype(np.float32) / 255
                small[r * h // 2:(r + 1) * h // 2, c * w // 2:(c + 1) * w // 2] = byte(made(layer))
        Image.fromarray(small).save(out / name, quality=q[0], alpha_quality=q[1], exact=True, method=5)
        print(name, whole.shape[1::-1], "->", small.shape[1::-1], (out / name).stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
