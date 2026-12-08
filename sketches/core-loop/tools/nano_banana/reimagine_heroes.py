#!/usr/bin/env python3
"""Reimagine Scrapkeep's hero 3D models via Nano Banana 3 image-to-image editing.

Feeds BEFORE Blender Cycles renders (`-i`) into `gemini-nano-banana-3` to produce
Bold Illustrated Dieselpunk (Arcane / Borderlands) reimagined concept plates that
guide sculptural Blender geometry upgrades and material craft.

Usage:
    python3 sketches/core-loop/tools/nano_banana/reimagine_heroes.py \
        --before-dir <dir> --out-dir <dir> [--jobs 4]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import subprocess
import sys
import time
from pathlib import Path

MODEL = "gemini-nano-banana-3"

SHARED_DIR = (
    "Reimagine this 3D game asset render in a bold illustrated dieselpunk art style "
    "inspired by Arcane and Borderlands. Keep the exact overall silhouette, proportions, "
    "camera angle, and functional parts from the input render, but significantly elevate "
    "the 3D sculptural detail and surface craft: add layered beveled armor trim, gusseted "
    "structural ribs, bold hand-painted gouache brushwork, crisp graphic black ink panel "
    "lines and cross-hatched crevice shading, worn bare-metal bevel highlights, and rich "
    "tactile material contrast. Clean studio 3D asset presentation on neutral warm grey "
    "background. No text, no labels, no UI, no watermarks."
)

HEROES = [
    {
        "id": "boss_brindle",
        "before": "boss_brindle-three-quarter.png",
        "prompt": (
            "Reimagine Admiral Brindle's armored Fleet fortress war-crawler from the input render. "
            "Preserve the twin magnet crane masts, faceted petrol-teal & rust-oxide hull, hazard-striped "
            "bow ram, armored side drums, and triple deck capacitor turrets. Elevate the 3D craft with "
            "heavy bolted prow armor ribs, reinforced diagonal crane boom trusses, recessed furnace "
            "exhaust louvers with warm amber glow hints, riveted side fender guards, copper manifold "
            "pipes, and bold hand-painted Arcane/Borderlands chipped enamel & graphic ink edge lines. "
            + SHARED_DIR
        ),
    },
    {
        "id": "warden_reactor",
        "before": "warden_reactor-three-quarter.png",
        "prompt": (
            "Reimagine the ancient Reactor Warden relic from the input render. Preserve its squat ribbed "
            "drum body, twin massive C-shaped clamping jaws with teeth, three tall vertical control-rod "
            "stacks, caged glowing uranium-green core dome on top, and seamless monolithic cast aesthetic "
            "(ZERO bolts, ZERO welds on the ancient teal ceramic body). Elevate the 3D sculptural detail "
            "with dramatic stepped cast-ceramic armor shrouds, sculpted fluted heat-sink fins on the "
            "three stacks, bold inked ceramic fracture fissures glowing electric uranium-green, beveled "
            "monolithic jaw flanges, and tactile Arcane/Borderlands painterly patina and desert dust. "
            + SHARED_DIR
        ),
    },
    {
        "id": "shell_sable",
        "before": "shell_sable-three-quarter.png",
        "prompt": (
            "Reimagine Sable's rolling salvage mech ball from the input render. Preserve the spherical "
            "open-lattice rolling cage, clear cockpit dome, twin vertical copper coil masts (mint tip "
            "on left), and flank winch spool. Elevate the 3D sculptural craft with chunky beveled armor "
            "collar plates, sculpted copper cooling rings around the coil masts, bolted mechanical "
            "knuckle gussets at the lattice hubs, riveted winch fairlead guard, and bold Arcane/Borderlands "
            "hand-painted bone-and-petrol enamel with crisp ink edge wear. " + SHARED_DIR
        ),
    },
    {
        "id": "shell_rivet",
        "before": "shell_rivet-three-quarter.png",
        "prompt": (
            "Reimagine Rivet's rolling salvage mech ball from the input render. Preserve the spherical "
            "dark charcoal & bone rolling cage, raked copper cooling fins, forward stepped optical drill "
            "barrel, and angled twin exhaust stacks. Elevate the 3D sculptural detail with layered riveted "
            "exhaust heat shields, beveled copper intake cowls, crisp bolted stabilizer brackets, and bold "
            "Arcane/Borderlands hand-painted chipped metal brushwork and graphic ink panel lines. "
            + SHARED_DIR
        ),
    },
    {
        "id": "camp_launch_gate",
        "before": "camp_launch_gate-three-quarter.png",
        "prompt": (
            "Reimagine the Camp Hub Launch Gate architecture from the input render. Preserve the two "
            "chunky petrol pylons on iron plinths, wide clear opening, header beam with copper cog emblem "
            "and mint chevron, marquee bulbs, drag-race start tree on top, and mint-chevron launch pad. "
            "Elevate the 3D sculptural detail with heavy riveted steel corner gusset braces, diagonal "
            "cross-braced pylon steel ribs, industrial copper steam conduits wrapping the pylons, "
            "protective bulb wire cages, and bold Arcane/Borderlands painted workshop patina and crisp "
            "graphic ink edges. " + SHARED_DIR
        ),
    },
    {
        "id": "camp_moss_stall",
        "before": "camp_moss_stall-three-quarter.png",
        "prompt": (
            "Reimagine Moss's salvage workshop stall from the input render. Preserve the timber workbench "
            "counter, corrugated copper-and-oxide slanted canopy on iron posts, hanging gear-and-wrench "
            "sign, pegboard tool back wall, stacked wooden crates on the left, and jib crane companion "
            "bench on the right. Elevate the 3D architectural craft with sculpted iron knee-braces under "
            "the canopy beams, bold corrugated roof trim & gutter pipes, banded iron reinforcement straps "
            "and corner brackets on the counter and crates, detailed hanging work-lamp shades, and bold "
            "Arcane/Borderlands hand-painted wood/metal brushwork with crisp ink linework. " + SHARED_DIR
        ),
    },
]


def run_one(spec: dict[str, str], before_dir: Path, out_dir: Path, force: bool) -> dict:
    hid = spec["id"]
    src = before_dir / spec["before"]
    dst = out_dir / f"{hid}_reimagined.png"
    if dst.exists() and not force:
        return {"id": hid, "path": str(dst), "status": "cached", "seconds": 0.0}
    if not src.exists():
        return {"id": hid, "status": "error", "stderr": f"missing input {src}", "seconds": 0.0}
    t0 = time.monotonic()
    cmd = [
        "gemini-api",
        "image",
        spec["prompt"],
        "-m",
        MODEL,
        "-i",
        str(src),
        "--aspect-ratio",
        "4:3",
        "--image-size",
        "1K",
        "--out",
        str(dst),
        "-o",
        "json",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    dt = round(time.monotonic() - t0, 2)
    if res.returncode != 0:
        return {"id": hid, "status": "error", "stderr": res.stderr.strip()[:500], "seconds": dt}
    meta = {}
    try:
        meta = json.loads(res.stdout)
    except json.JSONDecodeError:
        pass
    return {
        "id": hid,
        "path": meta.get("path", str(dst)),
        "status": "ok",
        "response_id": meta.get("response_id", ""),
        "size_bytes": meta.get("size_bytes", 0),
        "seconds": dt,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--before-dir", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--only", default="")
    ap.add_argument("--jobs", type=int, default=4)
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    before_dir = Path(args.before_dir)
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    wanted = {x.strip() for x in args.only.split(",") if x.strip()}
    specs = [h for h in HEROES if not wanted or h["id"] in wanted]

    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futs = [pool.submit(run_one, h, before_dir, out_dir, args.force) for h in specs]
        for fut in concurrent.futures.as_completed(futs):
            rec = fut.result()
            results.append(rec)
            print(json.dumps(rec), flush=True)

    results.sort(key=lambda r: r["id"])
    (out_dir / "manifest.json").write_text(json.dumps({"model": MODEL, "heroes": results}, indent=2))
    failed = [r for r in results if r["status"] == "error"]
    if failed:
        print(f"FAILED {len(failed)}/{len(results)} heroes", file=sys.stderr)
        return 1
    print(f"OK {len(results)}/{len(results)} hero reimaginings generated with {MODEL}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
