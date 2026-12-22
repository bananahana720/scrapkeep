#!/usr/bin/env python3
"""Cut single boards out of CC0 plank scans for the Flume's trough.

usage: pack_staves.py <folder with one downloaded scan per subfolder>

Every layer is one board, 2 m long and as wide as one stave, with no gap in it: the shader draws the gaps where
the staves meet. trough_staves_ah.webp is colour with the height in alpha, trough_staves_nr.webp the OpenGL normal
(boards run up the picture) with roughness in alpha. All boards are brought to one mean brightness, so the shader
decides which is dark. The last layer is rusted sheet iron. Needs numpy and Pillow.
"""

from pathlib import Path
import sys

import numpy as np
from PIL import Image

HOME = Path(__file__).resolve().parent.parent / "assets/textures/surfaces"
LONG = 2048
WIDE = 256
LONG_M = 2.0
MEAN = 0.22
# scan, how many metres its picture spans, and where each board starts across it in metres. `short` scans are laid
# end to end, each length from another place across.
WIDTH_M = 0.2
BOARDS = [
    ("old_planks_02", 2.0, [0.377]),
    ("old_planks_02", 2.0, [0.67]),
    ("old_planks_02", 2.0, [0.952]),
    ("weathered_planks", 2.0, [0.347]),
    ("weathered_planks", 2.0, [1.02]),
    ("rough_wood", 0.5, [0.21, 0.30, 0.25, 0.36]),
    ("rough_wood", 0.5, [0.28, 0.40, 0.22, 0.33]),
    ("rusty_metal_sheet", 2.0, [0.6]),
]
FADE = 160


def load(folder, key):
    found = [p for p in sorted(folder.iterdir()) if key in p.name.lower()]
    if not found:
        raise SystemExit(f"{folder.name} has no {key} map")
    data = np.asarray(Image.open(found[0])).astype(np.float32)
    data /= 65535.0 if data.max() > 255 else 255.0
    return data if data.ndim == 3 else data[..., None].repeat(3, 2)


def cut(image, span_m, starts):
    size = image.shape[0]
    wide = round(WIDTH_M / span_m * size)
    each = LONG // len(starts)
    parts = []
    for at in starts:
        left = round(at / span_m * size)
        strip = np.take(image, range(left, left + wide), axis=1, mode="wrap")
        lay = [np.asarray(Image.fromarray(strip[..., c], "F").resize((WIDE, each), Image.LANCZOS)) for c in range(3)]
        parts.append(np.dstack(lay))
    if len(parts) == 1:
        return parts[0]
    # A short scan repeats along the board, so each length can run on into the next one while that fades in.
    out = []
    ramp = np.linspace(0, 1, FADE, dtype=np.float32)[:, None, None]
    for i, part in enumerate(parts):
        joined = part.copy()
        joined[:FADE] = parts[i - 1][:FADE] * (1 - ramp) + part[:FADE] * ramp
        out.append(joined)
    return np.concatenate(out)


def main():
    scans = Path(sys.argv[1])
    ah, nr = (np.zeros((LONG, WIDE * len(BOARDS), 4), np.float32) for _ in range(2))
    for i, (scan, span_m, starts) in enumerate(BOARDS):
        maps = {key: cut(load(scans / scan, key), span_m, starts) for key in ("_diff", "_ao", "_disp", "nor_gl", "_rough")}
        linear = np.clip(maps["_diff"], 0, 1) ** 2.2 * (0.45 + 0.55 * maps["_ao"][..., :1])
        linear *= MEAN / linear.mean()
        low, high = np.percentile(maps["_disp"], [0.5, 99.5])
        x = slice(i * WIDE, (i + 1) * WIDE)
        ah[:, x, :3] = np.clip(linear, 0, 1) ** (1 / 2.2)
        ah[:, x, 3] = (maps["_disp"][..., 0] - low) / max(high - low, 1e-4)
        nr[:, x, :3] = maps["nor_gl"]
        nr[:, x, 3] = maps["_rough"][..., 0]
    for name, sheet, quality in (("ah", ah, 88), ("nr", nr, 84)):
        data = (np.clip(sheet, 0, 1) * 254 + 1).round().astype(np.uint8)
        path = HOME / f"trough_staves_{name}.webp"
        Image.fromarray(data).save(path, quality=quality, alpha_quality=82, method=5, exact=True)
        print(path.name, data.shape, f"{path.stat().st_size / 1e6:.1f} MB")
    names = sorted({scan for scan, _, _ in BOARDS})
    (HOME / "trough_staves.LICENSE.txt").write_text("\n".join([
        "trough_staves_ah.webp and trough_staves_nr.webp",
        *(f'Poly Haven texture "{n}", https://polyhaven.com/a/{n}' for n in names),
        "Licence: CC0 1.0 Universal (public domain dedication), https://polyhaven.com/license",
        "Transforms: single boards cut from the 2K maps by tools/pack_staves.py, one mean brightness, WebP.", ""]))


if __name__ == "__main__":
    main()
