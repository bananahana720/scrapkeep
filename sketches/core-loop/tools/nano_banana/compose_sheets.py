#!/usr/bin/env python3
"""Contact-sheet and 4-angle grid compositor for Nano Banana 3 reference and verification sheets.

Supports:
  grid2x2  --front F --three-quarter TQ --side S --rear R --out OUT [--labelled]
  compare  --before B --ref R [--after A] --title T --out OUT
  gallery  --title T --cols N --item "Label=path.png" ... --out OUT

Automatically re-execs with ~/.local/share/hy3d-venv/bin/python if Pillow is not
installed in the active interpreter.
"""
from __future__ import annotations

import argparse
import os
import pwd
import sys
from pathlib import Path


def _find_pillow_python() -> Path | None:
    candidates = [
        Path.cwd() / ".venv/bin/python",
        Path.home() / ".local/share/genai-venv/bin/python",
        Path.home() / ".local/share/hy3d-venv/bin/python",
    ]
    try:
        real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
        candidates.append(real_home / ".local/share/genai-venv/bin/python")
        candidates.append(real_home / ".local/share/hy3d-venv/bin/python")
    except KeyError:
        pass
    for c in candidates:
        if c.exists():
            return c
    return None


def _ensure_pillow() -> None:
    try:
        import PIL  # noqa: F401
    except ImportError:
        py = _find_pillow_python()
        if py is not None and Path(sys.executable).resolve() != py.resolve():
            os.execv(str(py), [str(py), *sys.argv])
        raise SystemExit(
            "compose_sheets.py requires Pillow (install PIL or use ~/.local/share/hy3d-venv/bin/python)"
        )


_ensure_pillow()

from PIL import Image, ImageDraw, ImageFont, ImageOps  # noqa: E402

BG = (22, 26, 28)
PANEL_BG = (34, 40, 42)
DIVIDER = (58, 68, 72)
HEADER_BG = (18, 22, 24)
TEXT_MAIN = (242, 236, 222)
TEXT_SUB = (182, 198, 200)
ACCENT = (229, 160, 68)

FONT_CANDIDATES = [
    "/usr/share/fonts/TTF/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/liberation/LiberationSans-Bold.ttf",
    "/usr/share/fonts/noto/NotoSans-Bold.ttf",
]


def load_font(size: int) -> ImageFont.ImageFont:
    for candidate in FONT_CANDIDATES:
        if Path(candidate).exists():
            try:
                return ImageFont.truetype(candidate, size=size)
            except OSError:
                pass
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def fit_tile(path: Path, target_w: int, target_h: int) -> Image.Image:
    im = Image.open(path).convert("RGB")
    return ImageOps.pad(im, (target_w, target_h), method=Image.Resampling.LANCZOS, color=PANEL_BG)


def compose_grid2x2(
    front: Path,
    three_quarter: Path,
    side: Path,
    rear: Path,
    out_path: Path,
    tile_w: int = 768,
    tile_h: int = 576,
    gap: int = 6,
    labelled: bool = False,
    title: str = "",
) -> Path:
    """Compose 4 views into a 2x2 turnaround grid.

    Unlabelled by default so Nano Banana 3 `-i` receives pure geometry without text artifacts.
    """
    header_h = 46 if title else 0
    label_h = 28 if labelled else 0
    cell_h = tile_h + label_h
    total_w = tile_w * 2 + gap * 3
    total_h = header_h + cell_h * 2 + gap * 3
    canvas = Image.new("RGB", (total_w, total_h), BG if labelled or title else (92, 98, 104))
    draw = ImageDraw.Draw(canvas)

    if title:
        draw.rectangle([0, 0, total_w, header_h], fill=HEADER_BG)
        draw.line([(0, header_h - 1), (total_w, header_h - 1)], fill=ACCENT, width=2)
        draw.text((16, 11), title, fill=TEXT_MAIN, font=load_font(22))

    cells = [
        ("FRONT", front, 0, 0),
        ("THREE-QUARTER", three_quarter, 1, 0),
        ("SIDE", side, 0, 1),
        ("REAR", rear, 1, 1),
    ]
    font_lbl = load_font(16)
    for label, p, col, row in cells:
        x = gap + col * (tile_w + gap)
        y = header_h + gap + row * (cell_h + gap)
        if labelled:
            draw.rectangle([x, y, x + tile_w, y + label_h], fill=HEADER_BG)
            draw.text((x + 10, y + 5), label, fill=TEXT_SUB, font=font_lbl)
        tile = fit_tile(p, tile_w, tile_h)
        canvas.paste(tile, (x, y + label_h))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)
    return out_path


def compose_compare(
    before: Path | None,
    ref: Path | None,
    after: Path | None,
    title: str,
    out_path: Path,
    tile_w: int = 960,
    tile_h: int = 540,
    gap: int = 12,
) -> Path:
    panels: list[tuple[str, Path]] = []
    if before is not None and before.exists():
        panels.append(("BEFORE (Live Capture)", before))
    if ref is not None and ref.exists():
        panels.append(("NANO BANANA 3 REFERENCE", ref))
    if after is not None and after.exists():
        panels.append(("AFTER (Implemented)", after))
    if not panels:
        raise SystemExit("compose_compare: at least one existing image is required")

    header_h = 54
    sub_h = 34
    total_w = len(panels) * tile_w + (len(panels) + 1) * gap
    total_h = header_h + sub_h + tile_h + gap * 2
    canvas = Image.new("RGB", (total_w, total_h), BG)
    draw = ImageDraw.Draw(canvas)

    draw.rectangle([0, 0, total_w, header_h], fill=HEADER_BG)
    draw.line([(0, header_h - 1), (total_w, header_h - 1)], fill=ACCENT, width=2)
    draw.text((18, 13), title, fill=TEXT_MAIN, font=load_font(24))

    sub_font = load_font(18)
    for idx, (heading, img_path) in enumerate(panels):
        x = gap + idx * (tile_w + gap)
        y = header_h + gap
        draw.rectangle([x, y, x + tile_w, y + sub_h], fill=HEADER_BG)
        draw.text((x + 12, y + 7), heading, fill=ACCENT if "NANO BANANA" in heading else TEXT_SUB, font=sub_font)
        tile = fit_tile(img_path, tile_w, tile_h)
        canvas.paste(tile, (x, y + sub_h))
        draw.rectangle([x, y, x + tile_w - 1, y + sub_h + tile_h - 1], outline=DIVIDER, width=1)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)
    return out_path


def compose_gallery(
    items: list[tuple[str, Path]],
    title: str,
    out_path: Path,
    cols: int = 2,
    tile_w: int = 960,
    tile_h: int = 540,
    gap: int = 16,
    subtitle: str = "",
) -> Path:
    if not items:
        raise SystemExit("compose_gallery: no items provided")
    cols = max(1, min(cols, len(items)))
    rows = (len(items) + cols - 1) // cols
    header_h = 74 if subtitle else 56
    label_h = 34
    cell_h = tile_h + label_h
    total_w = cols * tile_w + (cols + 1) * gap
    total_h = header_h + rows * cell_h + (rows + 1) * gap

    canvas = Image.new("RGB", (total_w, total_h), BG)
    draw = ImageDraw.Draw(canvas)
    draw.rectangle([0, 0, total_w, header_h], fill=HEADER_BG)
    draw.line([(0, header_h - 1), (total_w, header_h - 1)], fill=ACCENT, width=3)
    draw.text((20, 12), title, fill=TEXT_MAIN, font=load_font(26))
    if subtitle:
        draw.text((20, 44), subtitle, fill=TEXT_SUB, font=load_font(16))

    lbl_font = load_font(18)
    for idx, (label, img_path) in enumerate(items):
        col = idx % cols
        row = idx // cols
        x = gap + col * (tile_w + gap)
        y = header_h + gap + row * (cell_h + gap)
        draw.rectangle([x, y, x + tile_w, y + label_h], fill=HEADER_BG)
        draw.text((x + 12, y + 7), label, fill=TEXT_MAIN, font=lbl_font)
        tile = fit_tile(img_path, tile_w, tile_h)
        canvas.paste(tile, (x, y + label_h))
        draw.rectangle([x, y, x + tile_w - 1, y + cell_h - 1], outline=DIVIDER, width=1)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)
    return out_path


def main() -> int:
    ap = argparse.ArgumentParser(description="Compose Scrapkeep Nano Banana 3 reference and verification sheets.")
    sub = ap.add_subparsers(dest="cmd", required=True)

    g = sub.add_parser("grid2x2")
    g.add_argument("--front", required=True)
    g.add_argument("--three-quarter", required=True)
    g.add_argument("--side", required=True)
    g.add_argument("--rear", required=True)
    g.add_argument("--out", required=True)
    g.add_argument("--tile-w", type=int, default=768)
    g.add_argument("--tile-h", type=int, default=576)
    g.add_argument("--labelled", action="store_true")
    g.add_argument("--title", default="")

    c = sub.add_parser("compare")
    c.add_argument("--before", default="")
    c.add_argument("--ref", default="")
    c.add_argument("--after", default="")
    c.add_argument("--title", required=True)
    c.add_argument("--out", required=True)
    c.add_argument("--tile-w", type=int, default=960)
    c.add_argument("--tile-h", type=int, default=540)

    gal = sub.add_parser("gallery")
    gal.add_argument("--title", required=True)
    gal.add_argument("--subtitle", default="")
    gal.add_argument("--cols", type=int, default=2)
    gal.add_argument("--tile-w", type=int, default=960)
    gal.add_argument("--tile-h", type=int, default=540)
    gal.add_argument("--item", action="append", default=[], help="Label=path/to/image.png")
    gal.add_argument("--out", required=True)

    args = ap.parse_args()
    if args.cmd == "grid2x2":
        out = compose_grid2x2(
            Path(args.front),
            Path(args.three_quarter),
            Path(args.side),
            Path(args.rear),
            Path(args.out),
            tile_w=args.tile_w,
            tile_h=args.tile_h,
            labelled=args.labelled,
            title=args.title,
        )
        print(f"GRID {out}")
        return 0
    if args.cmd == "compare":
        out = compose_compare(
            Path(args.before) if args.before else None,
            Path(args.ref) if args.ref else None,
            Path(args.after) if args.after else None,
            args.title,
            Path(args.out),
            tile_w=args.tile_w,
            tile_h=args.tile_h,
        )
        print(f"COMPARE {out}")
        return 0
    if args.cmd == "gallery":
        parsed: list[tuple[str, Path]] = []
        for raw in args.item:
            if "=" not in raw:
                raise SystemExit(f"Bad --item '{raw}', expected Label=path")
            label, path_str = raw.split("=", 1)
            parsed.append((label, Path(path_str)))
        out = compose_gallery(
            parsed,
            args.title,
            Path(args.out),
            cols=args.cols,
            tile_w=args.tile_w,
            tile_h=args.tile_h,
            subtitle=args.subtitle,
        )
        print(f"GALLERY {out}")
        return 0
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
