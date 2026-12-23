"""Layer 0 of world_three as two small tiles in the grey of our granite, for a place that has no park's scans loaded.

    python tools/granite_plain.py       writes assets/textures/surfaces/granite_plain.webp and granite_plain_n.webp
"""

from pathlib import Path

import numpy as np
from PIL import Image

SURFACES = Path(__file__).resolve().parent.parent / "assets/textures/surfaces"
GREY = np.array([0.352, 0.350, 0.344])  # HIGH_GREY of highdraft_surface.gdshaderinc, linear
KEEP = 0.4  # of the scan's own colour

Image.MAX_IMAGE_PIXELS = None


def layer(name):
    return Image.open(SURFACES / name).crop((0, 0, 2048, 2048)).convert("RGB")


scan = (np.asarray(layer("world_three_ah.webp").resize((1024, 1024), Image.LANCZOS)) / 255.0) ** 2.2
rel = scan / scan.mean((0, 1))
light = rel @ [0.33, 0.45, 0.22]
stone = GREY * (light[..., None] * (1 - KEEP) + rel * KEEP)
Image.fromarray((np.clip(stone, 0, 1) ** (1 / 2.2) * 255).round().astype(np.uint8)).save(SURFACES / "granite_plain.webp", quality=82)
layer("world_three_nr.webp").resize((512, 512), Image.LANCZOS).save(SURFACES / "granite_plain_n.webp", quality=88)
