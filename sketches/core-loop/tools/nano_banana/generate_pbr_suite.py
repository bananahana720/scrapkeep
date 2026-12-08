#!/usr/bin/env python3
"""Generate Scrapkeep's Bold Illustrated Dieselpunk PBR texture suite via Nano Banana 3.

Uses the Gemini API (`gemini-api image -m gemini-nano-banana-3`) to author 12 seamless
hand-painted Arcane/Borderlands-style albedo tiles, then derives mathematically seamless
edges plus paired tangent-space normal and roughness maps via `process_pbr_suite.py`.

Usage:
    python3 sketches/core-loop/tools/nano_banana/generate_pbr_suite.py \
        --raw-dir <dir> [--only name1,name2] [--jobs 4]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import subprocess
import sys
import time
from pathlib import Path

MODEL = "gemini-nano-banana-3"

STYLE_BASE = (
    "Seamless tileable flat top-down orthographic 2D game PBR albedo texture. "
    "Bold illustrated stylized dieselpunk art direction inspired by Arcane and Borderlands: "
    "confident hand-painted gouache and oil brushstrokes, crisp dark graphic ink seam lines, "
    "stylized bevel highlights, tactile weathered workshop patina, graphic cross-hatched grime. "
    "Completely flat orthogonal projection, perfectly even diffuse lighting with zero directional "
    "cast shadows and zero perspective distortion. Seamlessly repeatable on all four edges. "
    "No text, no letters, no numbers, no watermarks, no borders, no frames."
)

TEXTURES: list[dict[str, str]] = [
    {
        "id": "rusted-salvaged-plate",
        "prompt": (
            "Hand-painted patchwork welded salvage armor plates in warm weathered parchment-tan, "
            "dusty iron-grey, and rich oxidized rust-sienna accents (medium-bright neutral value so "
            "color tinting stays vibrant). Bold dark graphic inked weld beads, irregular overlapping "
            "bolted scrap panels, prominent stylized rivets, chipped paint edges revealing bare steel, "
            "expressive Arcane/Borderlands gouache brushstrokes, and warm burnt-rust corrosion streaks "
            "along seams and bolts. " + STYLE_BASE
        ),
    },
    {
        "id": "rusted-salvaged-plate-worn",
        "prompt": (
            "Heavy battle-scarred military workshop armor plating in neutral warm weathered "
            "stone-grey base (medium-bright value for clean red-oxide tinting). Bold graphic dark "
            "ink scratches and diagonal cross-hatch wear marks, heavy riveted seam straps, chipped "
            "primer edges, hammered dents, and stylized dark grease drip streaks below bolt heads. "
            + STYLE_BASE
        ),
    },
    {
        "id": "riveted-gyro-metal",
        "prompt": (
            "Hand-painted machined dieselpunk industrial steel plating in cool silver-slate metallic "
            "tones. Bold beveled dark ink panel joints, double rows of crisp stylized dome rivets, "
            "directional brushed-steel gouache highlight strokes, subtle heat-blued tool marks, and "
            "graphic cross-hatched oil smudges in corner recesses. " + STYLE_BASE
        ),
    },
    {
        "id": "ancient-enamel-ceramic",
        "prompt": (
            "Smooth monolithic cast ancient ceramic-enamel surface with ZERO bolts, ZERO rivets, "
            "and ZERO weld beads. Bright neutral cool-stone-jade base (medium-high value for clean "
            "teal tinting) featuring bold illustrated hairline ceramic crazing cracks, crisp thin "
            "geometric cast seam grooves, subtle dusty sandstone mineral wash, and painterly "
            "gouache sheen shifts. " + STYLE_BASE
        ),
    },
    {
        "id": "pilot-illustrated-fabric",
        "prompt": (
            "Stylized hand-painted character surface texture in bright warm ivory-white neutral "
            "tone (high luminance so character vertex colors shine vividly). Subtle expressive "
            "Arcane-style gouache brushwork, fine woven heavy canvas and stitched workshop leather "
            "grain, delicate graphic ink cross-hatch shading strokes, and soft tactile fabric folds. "
            + STYLE_BASE
        ),
    },
    {
        "id": "workshop-enamel-painted",
        "prompt": (
            "Hand-painted satin industrial workshop enamel panels in bright neutral cream-grey "
            "(high value for clean vertex-color tinting). Expressive chunky gouache brushstrokes, "
            "crisp dark hand-inked panel joints and subtle corner bolts, gentle chipped-edge wear "
            "highlights, and warm workshop dust patina in seams. " + STYLE_BASE
        ),
    },
    {
        "id": "sandstone-strata",
        "prompt": (
            "Bold illustrated American Southwest canyon sandstone cliff strata in rich warm "
            "terracotta, burnt ochre, dusty tan, and pale mineral cream horizontal layers. "
            "Crisp dark hand-inked horizontal bedding fissures, chunky angular painted rock facets, "
            "stylized gouache rock-face brush strokes, and weathered desert iron-oxide streaks. "
            + STYLE_BASE
        ),
    },
    {
        "id": "packed-sand-floor",
        "prompt": (
            "Hand-painted American Southwest desert packed sand ground floor in warm golden-ochre "
            "sandstone tan (warm sandy hue, calm moderate saturation, clear combat readability). "
            "Stylized wind-swept painterly sand ripples, sparse small inked desert pebble clusters, "
            "subtle packed-earth grit brush strokes, and gentle warm-cool gouache ground variation. "
            + STYLE_BASE
        ),
    },
    {
        "id": "wet-spill-stone",
        "prompt": (
            "Bold illustrated monolithic poured dam and spillway concrete masonry in cool weathered "
            "stone-grey and warm dusty concrete tones. Crisp hand-inked horizontal formwork plank "
            "seams, stylized circular tie-rod pockets, dramatic painted vertical dark mineral runoff "
            "streaks, chipped concrete edges, and chunky gouache aggregate brushwork. " + STYLE_BASE
        ),
    },
    {
        "id": "craft_oxidized_iron_detail",
        "prompt": (
            "Heavy oxidized cast-iron salvage hull plating in rich rusted sienna, dark gunmetal "
            "charcoal, and worn copper patina. Bold dark inked weld seams, chunky painted paint-flake "
            "blisters, graphic diagonal scratch hatching, and heavy bolted seam plates. " + STYLE_BASE
        ),
    },
    {
        "id": "craft_scorched_concrete_detail",
        "prompt": (
            "Sun-baked and furnace-scorched industrial foundry concrete slabs in dusty warm ash-grey "
            "and charcoal soot tones. Bold hand-inked expansion joints and hairline fractures, "
            "expressive painterly soot clouds, chalky mineral dabs, and graphic spalled corners. "
            + STYLE_BASE
        ),
    },
    {
        "id": "craft_combat_floor_apron_detail",
        "prompt": (
            "Low-saturation dark charcoal-slate industrial foundry combat apron floor slabs. "
            "Clean bold hand-inked steel plate seam lines, subtle stylized dark oil-slick blotches, "
            "quiet brushed concrete gouache grain, low visual clutter for high-speed action readability. "
            + STYLE_BASE
        ),
    },
]


def generate_one(spec: dict[str, str], raw_dir: Path, force: bool) -> dict:
    tid = spec["id"]
    out_path = raw_dir / f"{tid}.png"
    if out_path.exists() and not force:
        return {"id": tid, "path": str(out_path), "status": "cached", "seconds": 0.0}
    t0 = time.monotonic()
    cmd = [
        "gemini-api",
        "image",
        spec["prompt"],
        "-m",
        MODEL,
        "--aspect-ratio",
        "1:1",
        "--image-size",
        "1K",
        "--out",
        str(out_path),
        "-o",
        "json",
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    dt = round(time.monotonic() - t0, 2)
    if res.returncode != 0:
        return {
            "id": tid,
            "status": "error",
            "returncode": res.returncode,
            "stderr": res.stderr.strip()[:500],
            "seconds": dt,
        }
    meta = {}
    try:
        meta = json.loads(res.stdout)
    except json.JSONDecodeError:
        meta = {"raw_stdout": res.stdout.strip()[:200]}
    actual_path = meta.get("path", str(out_path))
    return {
        "id": tid,
        "path": actual_path,
        "status": "ok",
        "response_id": meta.get("response_id", ""),
        "size_bytes": meta.get("size_bytes", 0),
        "seconds": dt,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw-dir", required=True, help="Directory for raw Nano Banana 3 PNG outputs")
    ap.add_argument("--only", default="", help="Comma-separated subset of texture IDs")
    ap.add_argument("--jobs", type=int, default=4, help="Parallel API requests")
    ap.add_argument("--force", action="store_true", help="Regenerate even if output exists")
    args = ap.parse_args()

    raw_dir = Path(args.raw_dir)
    raw_dir.mkdir(parents=True, exist_ok=True)
    wanted = {x.strip() for x in args.only.split(",") if x.strip()}
    specs = [s for s in TEXTURES if not wanted or s["id"] in wanted]
    if not specs:
        print("No matching texture IDs.", file=sys.stderr)
        return 2

    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futs = [pool.submit(generate_one, spec, raw_dir, args.force) for spec in specs]
        for fut in concurrent.futures.as_completed(futs):
            rec = fut.result()
            results.append(rec)
            print(json.dumps(rec), flush=True)

    results.sort(key=lambda r: r["id"])
    (raw_dir / "manifest.json").write_text(json.dumps({"model": MODEL, "textures": results}, indent=2))
    failed = [r for r in results if r["status"] == "error"]
    if failed:
        print(f"FAILED {len(failed)}/{len(results)} textures", file=sys.stderr)
        return 1
    print(f"OK {len(results)}/{len(results)} textures generated with {MODEL}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
