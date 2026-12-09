#!/usr/bin/env python3
"""Build Scrapkeep's Nano Banana 3 visual reference pack and operator review galleries.

Follows tools/nano_banana/reimagine_heroes.py and generate_pbr_suite.py:
- Reads tools/nano_banana/reference_manifest.json
- Invokes `gemini-api image -m gemini-nano-banana-3` grounded with `-i <before_image>`
  where BEFORE live Godot captures or 4-angle Cycles 2x2 grids exist
- Writes generated PNGs and BEFORE-vs-Reference comparison strips under
  /home/andrew/Projects/scrapkeep/artifacts/local/nb3_references/
- Builds 4 operator-review gallery sheets:
  review_worlds.png, review_models_4angle.png, review_vfx.png, review_ui_4hands.png

Usage:
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --validate-manifest
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --jobs 4
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --only worlds --jobs 4
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_MANIFEST = HERE / "reference_manifest.json"
DEFAULT_OUT_DIR = Path("/home/andrew/Projects/scrapkeep/artifacts/local/nb3_references")
COMPOSE_SCRIPT = HERE / "compose_sheets.py"
REQUIRED_SLICES = ("worlds", "models_4angle", "vfx", "ui")
REQUIRED_MODELS = (
    "shell_kest",
    "shell_tarn",
    "shell_tally",
    "shell_cannon",
    "boss_waking_base",
    "boss_mind_base",
    "warden_swarm",
    "warden_mind",
)
OLD_WORKS_NO_RIVETS = ("boss_mind_base", "warden_mind")
REQUIRED_HANDS = ("KEEPER", "FLEET", "OLD_WORKS", "ROGUE")
VALID_ASPECT_RATIOS = {"1:1", "4:3", "3:4", "16:9", "9:16", "3:2", "2:3"}
VALID_IMAGE_SIZES = {"512", "1K", "2K", "4K"}


def load_manifest(path: Path) -> dict:
    if not path.exists():
        raise ValueError(f"Manifest does not exist: {path}")
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        raise ValueError("Manifest root must be a JSON object")
    return data


def validate_manifest(data: dict, manifest_path: Path) -> list[str]:
    errors: list[str] = []
    model = data.get("model", "")
    if model != "gemini-nano-banana-3":
        errors.append(f"model must be 'gemini-nano-banana-3', got {model!r}")

    shared_styles = data.get("shared_styles")
    if not isinstance(shared_styles, dict):
        errors.append("shared_styles must be a JSON object")
        shared_styles = {}

    items = data.get("items")
    if not isinstance(items, list) or not items:
        errors.append("items must be a non-empty list")
        return errors

    seen_ids: set[str] = set()
    by_slice: dict[str, list[dict]] = {s: [] for s in REQUIRED_SLICES}
    hands_seen: set[str] = set()

    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            errors.append(f"items[{idx}] must be an object")
            continue
        item_id = str(item.get("id", "")).strip()
        slice_name = str(item.get("slice", "")).strip()
        title = str(item.get("title", "")).strip()
        prompt = str(item.get("prompt", "")).strip()
        ar = str(item.get("aspect_ratio", "")).strip()
        img_size = str(item.get("image_size", "")).strip()
        style_key = str(item.get("style_key", "")).strip()

        if not item_id:
            errors.append(f"items[{idx}] missing id")
        elif item_id in seen_ids:
            errors.append(f"duplicate item id: {item_id}")
        else:
            seen_ids.add(item_id)

        if slice_name not in REQUIRED_SLICES:
            errors.append(f"item {item_id!r} invalid slice {slice_name!r}")
        else:
            by_slice[slice_name].append(item)

        if not title:
            errors.append(f"item {item_id!r} missing title")
        if len(prompt) < 40:
            errors.append(f"item {item_id!r} prompt too short ({len(prompt)} chars)")
        if style_key and style_key not in shared_styles:
            errors.append(f"item {item_id!r} unknown style_key {style_key!r}")
        if ar not in VALID_ASPECT_RATIOS:
            errors.append(f"item {item_id!r} invalid aspect_ratio {ar!r}")
        if img_size not in VALID_IMAGE_SIZES:
            errors.append(f"item {item_id!r} invalid image_size {img_size!r}")

        full_prompt = (prompt + " " + str(shared_styles.get(style_key, ""))).lower()
        if item_id in OLD_WORKS_NO_RIVETS:
            if "zero bolts" not in full_prompt and "no bolts" not in full_prompt:
                errors.append(f"item {item_id!r} must enforce ZERO bolts/rivets Old Works rule")
            if "ceramic" not in full_prompt and "monolith" not in full_prompt:
                errors.append(f"item {item_id!r} must specify carved ceramic monolith material")

        if slice_name == "ui":
            for h in item.get("hands", []):
                hands_seen.add(str(h))

    for s in REQUIRED_SLICES:
        if not by_slice[s]:
            errors.append(f"required slice {s!r} has zero items")

    model_ids = {str(it.get("id", "")) for it in by_slice["models_4angle"]}
    for req_model in REQUIRED_MODELS:
        if req_model not in model_ids:
            errors.append(f"models_4angle missing required target {req_model!r}")

    for req_hand in REQUIRED_HANDS:
        if req_hand not in hands_seen:
            errors.append(f"ui slice missing required UiTokens.Hand {req_hand!r}")

    worlds_blob = " ".join(
        str(it.get("prompt", "")) + " " + str(shared_styles.get(it.get("style_key", ""), ""))
        for it in by_slice["worlds"]
    ).lower()
    if "hazard" not in worlds_blob:
        errors.append("worlds slice must enforce HAZARD red exclusivity")
    if "purple" not in worlds_blob and "violet" not in worlds_blob:
        errors.append("worlds slice must enforce Foreman purple hue exclusivity")

    if not COMPOSE_SCRIPT.exists():
        errors.append(f"missing compositor script: {COMPOSE_SCRIPT}")

    if not errors:
        print(
            f"VALID {manifest_path}: {len(items)} items across "
            + ", ".join(f"{s}={len(by_slice[s])}" for s in REQUIRED_SLICES)
        )
    return errors


def build_prompt(item: dict, shared_styles: dict) -> str:
    base = str(item["prompt"]).strip()
    style_key = str(item.get("style_key", "")).strip()
    suffix = str(shared_styles.get(style_key, "")).strip() if style_key else ""
    return f"{base} {suffix}".strip()


def resolve_before_path(item: dict, before_dir: Path) -> Path | None:
    rel = str(item.get("before", "")).strip()
    if not rel:
        return None
    p = Path(rel)
    return p if p.is_absolute() else (before_dir / rel)


def run_one(
    item: dict,
    shared_styles: dict,
    model: str,
    before_dir: Path,
    out_dir: Path,
    force: bool,
    retries: int,
) -> dict:
    item_id = str(item["id"])
    slice_name = str(item["slice"])
    dst_dir = out_dir / slice_name
    dst_dir.mkdir(parents=True, exist_ok=True)
    dst = dst_dir / f"{item_id}_ref.png"

    before_path = resolve_before_path(item, before_dir)
    if item.get("require_before", False) and (before_path is None or not before_path.exists()):
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": f"missing required BEFORE input: {before_path}",
            "seconds": 0.0,
        }

    if dst.exists() and dst.stat().st_size > 1000 and not force:
        return {
            "id": item_id,
            "slice": slice_name,
            "path": str(dst),
            "before": str(before_path) if before_path and before_path.exists() else "",
            "status": "cached",
            "seconds": 0.0,
        }

    prompt = build_prompt(item, shared_styles)
    cmd = [
        "gemini-api",
        "image",
        prompt,
        "-m",
        model,
        "--aspect-ratio",
        str(item["aspect_ratio"]),
        "--image-size",
        str(item["image_size"]),
        "--out",
        str(dst),
        "-o",
        "json",
    ]
    if before_path is not None and before_path.exists():
        cmd.extend(["-i", str(before_path)])

    last_err = ""
    t0 = time.monotonic()
    for attempt in range(retries + 1):
        res = subprocess.run(cmd, capture_output=True, text=True)
        if res.returncode == 0 and dst.exists() and dst.stat().st_size > 1000:
            dt = round(time.monotonic() - t0, 2)
            meta = {}
            try:
                meta = json.loads(res.stdout)
            except json.JSONDecodeError:
                pass
            return {
                "id": item_id,
                "slice": slice_name,
                "path": meta.get("path", str(dst)),
                "before": str(before_path) if before_path and before_path.exists() else "",
                "status": "ok",
                "attempts": attempt + 1,
                "response_id": meta.get("response_id", ""),
                "size_bytes": meta.get("size_bytes", dst.stat().st_size),
                "seconds": dt,
            }
        last_err = (res.stderr or res.stdout).strip()[:500]
        if attempt < retries:
            time.sleep(2.0 * (attempt + 1))

    return {
        "id": item_id,
        "slice": slice_name,
        "status": "error",
        "stderr": last_err,
        "seconds": round(time.monotonic() - t0, 2),
    }


def run_compose(args: list[str]) -> None:
    cmd = [sys.executable, str(COMPOSE_SCRIPT), *args]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"compose_sheets failed ({res.returncode}): {res.stderr.strip()}")


def compose_outputs(
    items: list[dict],
    before_dir: Path,
    out_dir: Path,
    review_copy_dir: Path | None,
) -> dict[str, str]:
    review_dir = out_dir / "review"
    review_dir.mkdir(parents=True, exist_ok=True)
    compare_paths: dict[str, Path] = {}

    for item in items:
        item_id = str(item["id"])
        slice_name = str(item["slice"])
        ref_path = out_dir / slice_name / f"{item_id}_ref.png"
        if not ref_path.exists():
            continue
        before_path = resolve_before_path(item, before_dir)
        if before_path is not None and before_path.exists():
            cmp_path = out_dir / slice_name / f"compare_{item_id}.png"
            tile_w, tile_h = (768, 576) if slice_name == "models_4angle" else (960, 540)
            run_compose(
                [
                    "compare",
                    "--before",
                    str(before_path),
                    "--ref",
                    str(ref_path),
                    "--title",
                    f"{item['title']}  —  BEFORE vs Nano Banana 3 Reference",
                    "--tile-w",
                    str(tile_w),
                    "--tile-h",
                    str(tile_h),
                    "--out",
                    str(cmp_path),
                ]
            )
            compare_paths[item_id] = cmp_path

    gallery_specs = [
        (
            "worlds",
            "review_worlds.png",
            "Scrapkeep PR-01 — 3-World & Camp Hub Lookdev Boards (BEFORE vs NB3 Reference)",
            "Spillway, The Dig, The Highdraft, and Camp Hub — cool shadows, warm keys, HAZARD red & Foreman purple preserved",
            2,
            1200,
            400,
            True,
        ),
        (
            "models_4angle",
            "review_models_4angle.png",
            "Scrapkeep PR-01 — 4-Angle 3D Turnarounds (BEFORE 2x2 vs NB3 Reference 2x2)",
            "Shells (Kest, Tarn, Tally, Cannon), Bosses (Waking, Mind, Mind Hand), Wardens (Swarm, Mind) — Old Works ZERO bolts/rivets",
            2,
            1142,
            500,
            True,
        ),
        (
            "vfx",
            "review_vfx.png",
            "Scrapkeep PR-01 — Alpha-Erosion & Faction VFX Concept Boards",
            "Fleet brass/steam/oil vs Old Works monolithic ceramic/cyan arc, plus Spillway spray, Dig slag/embers, Highdraft wind ribbons",
            2,
            960,
            540,
            False,
        ),
        (
            "ui",
            "review_ui_4hands.png",
            "Scrapkeep PR-01 — Illustrated Nine-Patch UI Mockups Across All 4 UiTokens.Hand Voices",
            "KEEPER (paper/brass), FLEET (riveted enamel), OLD_WORKS (recessed stone/ceramic), ROGUE (taped chalk) — WCAG 2.2 AA center zones",
            2,
            960,
            540,
            False,
        ),
    ]

    built_galleries: dict[str, str] = {}
    for slice_name, filename, title, subtitle, cols, tile_w, tile_h, prefer_compare in gallery_specs:
        slice_items = [it for it in items if it["slice"] == slice_name]
        cmd_items: list[str] = []
        for it in slice_items:
            item_id = str(it["id"])
            ref_png = out_dir / slice_name / f"{item_id}_ref.png"
            src = (compare_paths.get(item_id) or ref_png) if prefer_compare else ref_png
            if src.exists():
                cmd_items.extend(["--item", f"{it['title']}={src}"])
        if not cmd_items:
            continue
        dst = review_dir / filename
        run_compose(
            [
                "gallery",
                "--title",
                title,
                "--subtitle",
                subtitle,
                "--cols",
                str(cols),
                "--tile-w",
                str(tile_w),
                "--tile-h",
                str(tile_h),
                *cmd_items,
                "--out",
                str(dst),
            ]
        )
        built_galleries[filename] = str(dst)
        if review_copy_dir is not None:
            review_copy_dir.mkdir(parents=True, exist_ok=True)
            copied = review_copy_dir / filename
            shutil.copy2(dst, copied)
            built_galleries[f"copied:{filename}"] = str(copied)
    return built_galleries


def main() -> int:
    ap = argparse.ArgumentParser(description="Build Scrapkeep Nano Banana 3 reference pack.")
    ap.add_argument("--manifest", default=str(DEFAULT_MANIFEST), help="Path to reference_manifest.json")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="Shared absolute output root")
    ap.add_argument("--before-dir", default="", help="Root directory of BEFORE captures (default <out-dir>/before)")
    ap.add_argument("--only", default="", help="Comma-separated slice names or item IDs to run")
    ap.add_argument("--jobs", type=int, default=4, help="Parallel gemini-api image requests")
    ap.add_argument("--retries", type=int, default=2, help="Retries per failed image request")
    ap.add_argument("--force", action="store_true", help="Regenerate cached images")
    ap.add_argument("--validate-manifest", action="store_true", help="Validate manifest and exit")
    ap.add_argument("--compose-only", action="store_true", help="Skip generation and rebuild contact sheets")
    ap.add_argument("--review-copy-dir", default="", help="Copy 4 review gallery PNGs into this directory")
    args = ap.parse_args()

    manifest_path = Path(args.manifest)
    data = load_manifest(manifest_path)
    errors = validate_manifest(data, manifest_path)
    if errors:
        for err in errors:
            print(f"MANIFEST ERROR: {err}", file=sys.stderr)
        return 1
    if args.validate_manifest:
        return 0

    out_dir = Path(args.out_dir)
    before_dir = Path(args.before_dir) if args.before_dir else (out_dir / "before")
    out_dir.mkdir(parents=True, exist_ok=True)
    shared_styles = data.get("shared_styles", {})
    model = str(data["model"])
    all_items: list[dict] = list(data["items"])

    wanted = {tok.strip() for tok in args.only.split(",") if tok.strip()}
    selected = [
        it for it in all_items if not wanted or it["id"] in wanted or it["slice"] in wanted
    ]
    if not selected:
        print(f"No manifest items match --only {args.only!r}", file=sys.stderr)
        return 2

    results: list[dict] = []
    if not args.compose_only:
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
            futs = [
                pool.submit(
                    run_one,
                    it,
                    shared_styles,
                    model,
                    before_dir,
                    out_dir,
                    args.force,
                    args.retries,
                )
                for it in selected
            ]
            for fut in concurrent.futures.as_completed(futs):
                rec = fut.result()
                results.append(rec)
                print(json.dumps(rec), flush=True)
        results.sort(key=lambda r: (r["slice"], r["id"]))

    failed = [r for r in results if r["status"] == "error"]
    review_copy = Path(args.review_copy_dir) if args.review_copy_dir else None
    galleries = compose_outputs(all_items, before_dir, out_dir, review_copy)

    report = {
        "model": model,
        "manifest": str(manifest_path),
        "out_dir": str(out_dir),
        "before_dir": str(before_dir),
        "generated_count": len([r for r in results if r["status"] == "ok"]),
        "cached_count": len([r for r in results if r["status"] == "cached"]),
        "failed_count": len(failed),
        "results": results,
        "galleries": galleries,
    }
    (out_dir / "reference_pack_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    if failed:
        print(f"FAILED {len(failed)}/{len(results)} reference items", file=sys.stderr)
        return 1
    print(f"OK reference pack ready in {out_dir} ({len(galleries)} gallery outputs)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
