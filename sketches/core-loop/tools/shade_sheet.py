"""Render with shade_sheet.py OUT [cases ...]. Add --before DIR to compare two runs."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import signal
import tempfile

from PIL import Image, ImageDraw, ImageFont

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
    for j, key in enumerate(rows):
        for i, folder in enumerate(folders):
            x, y = i * 768, j * 470
            with Image.open(folder / (key + ".png")) as image:
                frame = image.convert("RGB")
            page.paste(frame.resize((768, 432), Image.Resampling.LANCZOS), (x, y))
            tag = ("before" if i == 0 else "after") if before else ""
            ink.text((x + 12, y + 440), f"{key}   {tag}     {caption(frame)}", font=font)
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
