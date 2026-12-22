"""Render with shade_sheet.py OUT [cases ...]. Add --before DIR to compare two runs."""
import argparse
from itertools import accumulate
from math import fsum
import os
from pathlib import Path
import subprocess
import sys
import signal
import tempfile

from PIL import Image, ImageChops, ImageDraw, ImageFont

CASES = {"1": "park_dam", "2": "park_flume", "2boss": "brindle",
         "3": "park_pit", "4": "park_sinkhole", "4boss": "waking",
         "5": "park_islands", "6": "park_crown", "6boss": "mind",
         "camp": "camp", "6lap": "crater"}


def capture(folder, case):
    # Separate processes keep stage loads, random streams and saved games independent.
    with tempfile.TemporaryDirectory() as home:
        env = dict(os.environ, HOME=home, XDG_DATA_HOME=home + "/data",
                   XDG_CACHE_HOME=home + "/cache", XDG_CONFIG_HOME=home + "/config")
        flags = ["--embedded", "--rendering-driver", "metal", "--debug",
                 "--skip-breakpoints", "--ignore-error-breaks"] if sys.platform == "darwin" else []
        cmd = [env.get("GODOT_BIN", "godot"), *flags, "--audio-driver", "Dummy",
               "--fixed-fps", "60", "--path", str(Path(__file__).resolve().parents[1]),
               "--script", "res://tools/shade_capture.gd", "--", case, f"--out={home}"]
        subprocess.run(cmd, check=True, env=env)
        for key in keys(case):
            name = key + ".png"
            (folder / name).write_bytes((Path(home) / name).read_bytes())


def keys(case):
    shots = ["open", "shade", "effects"] if case in ("1", "3", "5") else ["open", "shade"]
    return [CASES[case] + "-" + shot for shot in shots]


def linear(channel):
    c = channel / 255
    return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4


def caption(frame):
    # Central half in each dimension. Exclude most sky without selecting by brightness.
    w, h = frame.size
    crop = frame.crop((w // 4, h // 4, 3 * w // 4, 3 * h // 4)).resize((160, 90))
    table = [linear(i) for i in range(256)]
    values = sorted(.2126 * table[r] + .7152 * table[g] + .0722 * table[b]
                    for r, g, b in crop.getdata())
    return f"linear Y    p10 {values[len(values)//10]:.4f}    median {values[len(values)//2]:.4f}"


def picture_stats(frame):
    # Whole image, before resizing or adding labels. Brightness is display
    # luma in 8-bit steps, distinct from the linear-light crop in the caption.
    count = frame.width * frame.height
    luma = frame.convert("L", (.2126, .7152, .0722, 0))
    cumulative = list(accumulate(luma.histogram()))
    levels = [next(i for i, n in enumerate(cumulative) if n * 100 >= p * count)
              for p in (2, 50, 90, 98)]
    # Mean HSV saturation without quantizing each pixel's S to eight bits.
    r, g, b = frame.split()
    low = ImageChops.darker(ImageChops.darker(r, g), b)
    high = ImageChops.lighter(ImageChops.lighter(r, g), b)
    pairs = Image.merge("LA", (low, high)).getcolors(256 * 256)
    saturation = fsum(n * (hi - lo) / hi for n, (lo, hi) in pairs if hi) / count
    return (*levels, saturation)


def comparison(key, before, after):
    notes = []
    if key.endswith("-shade") and after[0] < 20:
        notes.append(f"p02 short {20 - after[0]}")
    if after[1] * 100 > 115 * before[1]:
        notes.append(f"median over by {after[1] - 1.15 * before[1]:.1f}")
    for index, label in ((2, "p90"), (3, "p98")):
        if after[index] < before[index] - 1:
            notes.append(f"{label} short {before[index] - 1 - after[index]}")
    if after[4] < .95 * before[4]:
        notes.append(f"saturation down {1 - after[4] / before[4]:.1%}")
    levels = "  ".join(f"{a:3}>{b:3}" for a, b in zip(before[:4], after[:4]))
    return f"{key:<23} {levels}  {before[4]:.3f}>{after[4]:.3f}  {', '.join(notes) or 'ok'}"


def sheet(out, before, cases):
    rows = [key for case in cases for key in keys(case)]
    folders = [before, out] if before else [out]
    page = Image.new("RGB", (768 * len(folders), 470 * len(rows)), "#10141c")
    ink = ImageDraw.Draw(page)
    try:
        font = ImageFont.truetype("DejaVuSans.ttf", 18)
    except OSError:
        try:
            font = ImageFont.load_default(size=18)
        except TypeError:
            font = ImageFont.load_default()
    if before:
        print("Full frame, before > after. Review only.")
        print(f"{'view':<23}     p02      p50      p90      p98   mean HSV S   review")
    for j, key in enumerate(rows):
        stats = []
        for i, folder in enumerate(folders):
            x, y = i * 768, j * 470
            with Image.open(folder / (key + ".png")) as image:
                frame = image.convert("RGB")
            if before:
                stats.append(picture_stats(frame))
            page.paste(frame.resize((768, 432), Image.Resampling.LANCZOS), (x, y))
            tag = ("before" if i == 0 else "after") if before else ""
            ink.text((x + 12, y + 440), f"{key}   {tag}     {caption(frame)}", font=font)
        if before:
            print(comparison(key, *stats))
    page.save(out / "sheet.png")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("cases", nargs="*")
    parser.add_argument("--before", type=Path)
    parser.add_argument("--assemble", action="store_true")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    cases = args.cases or list(CASES)
    if not args.assemble:
        for case in cases:
            try:
                capture(args.out.resolve(), case)
            except subprocess.CalledProcessError as error:
                if sys.platform != "darwin" or error.returncode != -signal.SIGABRT:
                    raise
                print(f"Metal aborted during {case}, retrying with fresh state", file=sys.stderr)
                capture(args.out.resolve(), case)
    sheet(args.out, args.before, cases)
