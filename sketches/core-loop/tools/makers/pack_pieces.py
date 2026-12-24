# /// script
# dependencies = ["numpy", "pillow"]
# ///
"""Turns the rendered pieces into the game's pictures: the shadow fades out before the edge, then lossless-ish webp.

  uv run tools/makers/pack_pieces.py BAKE_DIR sketches/core-loop/assets/ui/makers
"""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

PAD = 24 * 2
# Style boxes draw a picture pixel for pixel, so what pages are built from also comes at one to one.
BOXES = {"board", "glass", "switch"}
BARE = {"well", "flap", "post"}

for path in sorted(Path(sys.argv[1]).glob("*.png")):
    pic = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)
    h, w = pic.shape[:2]
    if path.stem not in BARE:
        x = np.minimum(np.arange(w), np.arange(w)[::-1])
        y = np.minimum(np.arange(h), np.arange(h)[::-1])
        near = np.minimum(x[None, :], y[:, None])
        pic[..., 3] *= np.clip(near / (PAD * 0.8), 0, 1) ** 1.2
    out = Image.fromarray(pic.astype(np.uint8), "RGBA")
    out.save(Path(sys.argv[2]) / (path.stem + ".webp"), quality=92, method=6, exact=False)
    if path.stem in BOXES:
        half = out.resize((out.width // 2, out.height // 2), Image.LANCZOS)
        half.save(Path(sys.argv[2]) / (path.stem + "_box.webp"), quality=92, method=6, exact=False)
    print(path.stem, out.size)

ART = Path(sys.argv[2]).resolve()
if ART.name == "makers":
    rows = [{
        "id": "makers_" + f.name, "path": "res://assets/ui/makers/" + f.name, "class": "texture", "ships": True,
        "loader": "res://src/ui/makers.gd",
        "provenance": {"recipe": "tools/makers/bake_pieces.py, tools/makers/pack_pieces.py", "note": "A lit piece the signs, cards and pages are put together from"},
    } for f in sorted(ART.glob("*.webp"))]
    (ART.parents[1] / "registry.d" / "makers.json").write_text(json.dumps({"assets": rows}, indent=2) + "\n")
