#!/usr/bin/env python3
"""Build the material maps of built things from CC0 scans.

    python3 -I tools/build_materials.py fetch --cache DIR
    python3 -I tools/build_materials.py build --cache DIR [--only NAME ...]

`fetch` downloads each scan map once, one request at a time, each into its own
folder. `build` reads the cache and writes albedo, normal and roughness under the
names the models already load. Needs numpy and Pillow. Every random choice is
seeded by the output name, so a rebuild gives the same images.

The scans are all CC0 (Poly Haven); the licence texts beside the outputs name them.
"""

import argparse
import json
import sys
import time
import urllib.request
from pathlib import Path

# Python's isolated mode leaves the script's own folder off the path.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from material_build import TILES, build_tile  # noqa: E402
import material_surfaces  # noqa: E402,F401  (adds its tiles to TILES)

MAPS = {"diff": "Diffuse", "nor": "nor_gl", "rough": "Rough", "disp": "Displacement"}
# Scan id -> real width of the scanned patch in metres (Poly Haven "dimensions").
SCANS = {
    "old_planks_02": 2.0,
    "wood_planks_grey": 1.5,
    "rough_wood": 0.5,
    "weathered_brown_planks": 1.8,
    "rusty_metal_sheet": 2.0,
    "rust_coarse_01": 2.2,
}
AGENT = "asset-fetch/1.0"


def scan_path(cache, scan, name):
    return cache / scan / name / f"{name}.jpg"


def request(url):
    with urllib.request.urlopen(
        urllib.request.Request(url, headers={"User-Agent": AGENT}), timeout=120
    ) as reply:
        return reply.read()


def fetch(cache):
    for scan in SCANS:
        missing = [n for n in MAPS if not scan_path(cache, scan, n).is_file()]
        if not missing:
            continue
        files = json.loads(request(f"https://api.polyhaven.com/files/{scan}"))
        time.sleep(1.0)
        for name in missing:
            url = files[MAPS[name]]["2k"]["jpg"]["url"]
            if not url.startswith("https://dl.polyhaven.org/"):
                raise SystemExit(f"unexpected download host for {scan}: {url}")
            target = scan_path(cache, scan, name)
            target.parent.mkdir(parents=True, exist_ok=False)
            target.write_bytes(request(url))
            print(f"{scan} {name}: {target.stat().st_size // 1024} KiB")
            time.sleep(1.0)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("action", choices=["fetch", "build"])
    parser.add_argument("--cache", type=Path, required=True)
    parser.add_argument("--only", nargs="*", default=None)
    parser.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[1] / "assets/textures")
    parser.add_argument("--shrink", type=int, default=1, help="divide every size, for a quick look")
    args = parser.parse_args()
    if args.action == "fetch":
        fetch(args.cache)
        return
    names = args.only or list(TILES)
    unknown = [n for n in names if n not in TILES]
    if unknown:
        raise SystemExit(f"unknown tiles: {', '.join(unknown)}")
    for name in names:
        build_tile(name, args.cache, args.out, SCANS, scan_path, args.shrink)


if __name__ == "__main__":
    main()
