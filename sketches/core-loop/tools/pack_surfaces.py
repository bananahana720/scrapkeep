#!/usr/bin/env python3
"""Pack CC0 surface scans into one texture stack per world.

usage: pack_surfaces.py <folder with one downloaded scan per subfolder> [stack ...]

Reads assets/textures/surfaces/surfaces.json. Each layer of <stack>_ah.webp is
colour with a little contact shade and the height in alpha. Each layer of
<stack>_nr.webp is the OpenGL normal with roughness in alpha. Godot imports
both as 2D arrays, first layer top left, left to right. Needs numpy and Pillow.
"""

import json
from pathlib import Path
import sys

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parent.parent / "assets/textures/surfaces"


def pick(folder, key):
    for path in sorted(folder.iterdir()):
        if key in path.name.lower():
            return Image.open(path)
    raise SystemExit(f"{folder.name} has no {key} map")


def grey(image):
    data = np.asarray(image).astype(np.float32)
    data = data[..., 0] if data.ndim == 3 else data
    return data / (65535.0 if data.max() > 255 else 255.0)


def byte(data):
    return (np.clip(data, 0, 1) * 254 + 1).round().astype(np.uint8)


def layer(folder, size):
    def fit(image):
        if image.size == (size, size):
            return image
        if image.width != image.height or image.width % size:
            raise SystemExit(f"{folder.name} is {image.size}, the stack needs {size}")
        return image.reduce(image.width // size)

    colour = fit(pick(folder, "_diff").convert("RGB"))
    linear = (np.asarray(colour).astype(np.float32) / 255.0) ** 2.2
    linear *= (0.45 + 0.55 * grey(fit(pick(folder, "_ao"))))[..., None]
    height = grey(fit(pick(folder, "_disp")))
    low, high = np.percentile(height, [0.5, 99.5])
    ah = np.dstack([(linear ** (1 / 2.2) * 255).round().astype(np.uint8),
                    byte((height - low) / max(high - low, 1e-4))])
    nr = np.dstack([np.asarray(fit(pick(folder, "nor_gl").convert("RGB"))), byte(grey(fit(pick(folder, "_rough"))))])
    return ah, nr


def main():
    table = json.loads((HOME / "surfaces.json").read_text())
    scans = Path(sys.argv[1])
    for name in sys.argv[2:] or table["stacks"]:
        rows = table["stacks"][name]
        size = table.get("sizes", {}).get(name, table["size"])
        # Colour and normal. The game packs both again for the graphics card, so noisy scans can go lower.
        quality = table.get("quality", {}).get(name, [88, 84])
        across = table["grid"][0] if len(rows) > 4 else 2
        down = (len(rows) + across - 1) // across
        sheets = [np.zeros((down * size, across * size, 4), np.uint8) for _ in range(2)]
        licence = []
        for i, row in enumerate(rows):
            x, y = i % across * size, i // across * size
            for sheet, part in zip(sheets, layer(scans / row["scan"], size)):
                sheet[y:y + size, x:x + size] = part
            licence.append(f'Layer {i}: Poly Haven texture "{row["scan"]}", https://polyhaven.com/a/{row["scan"]}')
        Image.fromarray(sheets[0]).save(HOME / f"{name}_ah.webp", quality=quality[0], alpha_quality=86, method=5, exact=True)
        Image.fromarray(sheets[1]).save(HOME / f"{name}_nr.webp", quality=quality[1], alpha_quality=80, method=5, exact=True)
        (HOME / f"{name}.LICENSE.txt").write_text("\n".join([
            f"{name}_ah.webp and {name}_nr.webp", *licence,
            "Licence: CC0 1.0 Universal (public domain dedication), https://polyhaven.com/license",
            f"Transforms: 2K maps, {size} pixels a side, packed by tools/pack_surfaces.py. Colour times 0.45 + 0.55 ambient occlusion, "
            "height stretched to full range into alpha, roughness into the alpha of the OpenGL normal, WebP.", ""]))
        print(name, len(rows), *(f"{(HOME / f'{name}_{k}.webp').stat().st_size / 1e6:.1f} MB" for k in ("ah", "nr")))


if __name__ == "__main__":
    main()
