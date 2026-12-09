#!/usr/bin/env python3
"""Build Scrapkeep's PR-01C expanded Nano Banana 3 reference pack & 4 review galleries.

Covers:
- parks_contraptions: 6 park flow/level-design boards (park_dam, park_flume, park_pit,
  park_sinkhole, park_islands, park_crown) + 4-angle BEFORE -> NB3 turnarounds for the
  6 kinetic park contraptions (barge, cannon, gauge, geyser_vent, lift_platform, trebuchet)
  and 4 key risk-site interactables (ambush_altar, bet_crate, cracked_cache, reward_gate).
- actives_pickups: grounded 2x2 concept boards for all 8 active weapons, pickups/cartridges/
  boss pickup, and c2..c5 class heft armor plates.
- camp_full: 6 grounded Camp Hub yard concept boards (plaza, stations, practice, skee, pet,
  gate_lockers).
- full_loop_ui: 4 illustrated 4-Hand nine-patch UI mockups (Title Screen, Reward/Tree Pick,
  Victory/Summary, Codex/Logbook) holding clean opaque dark fills for WCAG 2.2 AA (>= 4.5:1).

Usage:
    python3 sketches/core-loop/tools/nano_banana/build_parks_refs.py --validate-manifest
    python3 sketches/core-loop/tools/nano_banana/build_parks_refs.py --jobs 4
    python3 sketches/core-loop/tools/nano_banana/build_parks_refs.py --only parks_contraptions --jobs 4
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
DEFAULT_MANIFEST = HERE / "manifests" / "parks_full_loop_manifest.json"
DEFAULT_OUT_DIR = Path("/home/andrew/Projects/scrapkeep/artifacts/local/nb3_references")
COMPOSE_SCRIPT = HERE / "compose_sheets.py"

REQUIRED_SLICES = ("parks_contraptions", "actives_pickups", "camp_full", "full_loop_ui")
REQUIRED_PARKS = (
    "park_dam",
    "park_flume",
    "park_pit",
    "park_sinkhole",
    "park_islands",
    "park_crown",
)
REQUIRED_CONTRAPTIONS = (
    "contraption_barge",
    "contraption_cannon",
    "contraption_gauge",
    "contraption_geyser_vent",
    "contraption_lift_platform",
    "contraption_trebuchet",
)
REQUIRED_INTERACTABLES = (
    "interactable_ambush_altar",
    "interactable_bet_crate",
    "interactable_cracked_cache",
    "interactable_reward_gate",
)
REQUIRED_ACTIVES_AND_PICKUPS = (
    "cutting_torch",
    "glass_lance",
    "lift_pulse",
    "magnet_sling",
    "quake_knock",
    "scrap_rockets",
    "silo_battery",
    "slag_mortar",
    "scrap_pickups",
    "boss_pickup",
    "consumable_cartridges",
    "c2",
    "c3",
    "c4",
    "c5",
)
REQUIRED_CAMP = (
    "camp_plaza",
    "camp_stations",
    "camp_practice",
    "camp_skee",
    "camp_pet",
    "camp_gate_lockers",
)
REQUIRED_UI = (
    "ui_title_screen",
    "ui_reward_tree_pick",
    "ui_victory_summary",
    "ui_codex_logbook",
)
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
    targets_seen: set[str] = set()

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
        if len(prompt) < 60:
            errors.append(f"item {item_id!r} prompt too short ({len(prompt)} chars)")
        if style_key and style_key not in shared_styles:
            errors.append(f"item {item_id!r} unknown style_key {style_key!r}")
        if ar not in VALID_ASPECT_RATIOS:
            errors.append(f"item {item_id!r} invalid aspect_ratio {ar!r}")
        if img_size not in VALID_IMAGE_SIZES:
            errors.append(f"item {item_id!r} invalid image_size {img_size!r}")

        full_prompt = (prompt + " " + str(shared_styles.get(style_key, ""))).lower()
        if item_id in REQUIRED_PARKS:
            if "hazard" not in full_prompt:
                errors.append(f"park item {item_id!r} must enforce zero ambient HAZARD red")
            if "purple" not in full_prompt and "violet" not in full_prompt:
                errors.append(f"park item {item_id!r} must enforce zero purple sky/terrain")

        if item_id in ("actives_relics_4", "ui_codex_logbook"):
            if "zero bolts" not in full_prompt:
                errors.append(f"Old Works item {item_id!r} must enforce ZERO bolts/rivets rule")

        if slice_name == "full_loop_ui":
            if "wcag" not in full_prompt and "4.5:1" not in full_prompt:
                errors.append(f"UI item {item_id!r} must enforce WCAG 2.2 AA >= 4.5:1 contrast")
            for h in item.get("hands", []):
                hands_seen.add(str(h))

        if slice_name == "actives_pickups":
            for t in item.get("targets", []):
                targets_seen.add(str(t))

    for s in REQUIRED_SLICES:
        if not by_slice[s]:
            errors.append(f"required slice {s!r} has zero items")

    for req_id in REQUIRED_PARKS + REQUIRED_CONTRAPTIONS + REQUIRED_INTERACTABLES + REQUIRED_CAMP + REQUIRED_UI:
        if req_id not in seen_ids:
            errors.append(f"manifest missing required item {req_id!r}")

    for req_target in REQUIRED_ACTIVES_AND_PICKUPS:
        if req_target not in targets_seen:
            errors.append(f"actives_pickups slice missing required target {req_target!r}")

    for req_hand in REQUIRED_HANDS:
        if req_hand not in hands_seen:
            errors.append(f"full_loop_ui slice missing required UiTokens.Hand {req_hand!r}")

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


def resolve_before_path(item: dict, out_dir: Path) -> Path | None:
    rel = str(item.get("before", "")).strip()
    if not rel:
        return None
    p = Path(rel)
    return p if p.is_absolute() else (out_dir / rel)


def run_one(
    item: dict,
    shared_styles: dict,
    model: str,
    out_dir: Path,
    force: bool,
    retries: int,
) -> dict:
    item_id = str(item["id"])
    slice_name = str(item["slice"])
    dst_dir = out_dir / slice_name
    dst_dir.mkdir(parents=True, exist_ok=True)
    dst = dst_dir / f"{item_id}_ref.png"

    before_path = resolve_before_path(item, out_dir)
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
    out_dir: Path,
    review_copy_dir: Path | None,
) -> dict[str, str]:
    compare_paths: dict[str, Path] = {}

    for item in items:
        item_id = str(item["id"])
        slice_name = str(item["slice"])
        subslice = str(item.get("subslice", ""))
        ref_path = out_dir / slice_name / f"{item_id}_ref.png"
        if not ref_path.exists():
            continue
        if slice_name == "full_loop_ui":
            continue
        before_path = resolve_before_path(item, out_dir)
        if before_path is not None and before_path.exists():
            cmp_path = out_dir / slice_name / f"compare_{item_id}.png"
            tile_w, tile_h = (768, 576) if subslice in ("contraptions", "actives", "pickups", "heft_plates") else (960, 540)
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

    park_items = [it for it in items if it["slice"] == "parks_contraptions" and it.get("subslice") == "parks"]
    contraption_and_active_items = [
        it
        for it in items
        if (it["slice"] == "parks_contraptions" and it.get("subslice") == "contraptions")
        or it["slice"] == "actives_pickups"
    ]
    camp_items = [it for it in items if it["slice"] == "camp_full"]
    ui_items = [it for it in items if it["slice"] == "full_loop_ui"]

    gallery_specs = [
        (
            out_dir / "parks_contraptions" / "review_parks_6.png",
            "review_parks_6.png",
            park_items,
            "Scrapkeep PR-01C — All 6 Parks Flow & Level-Design Boards (BEFORE vs NB3 Reference)",
            "Dam, Flume, Pit, Sinkhole, Islands, Crown — 35 m/s flow lines, curb sightlines, zero ambient HAZARD red, zero purple sky",
            2,
            1200,
            400,
            True,
        ),
        (
            out_dir / "actives_pickups" / "review_contraptions_actives.png",
            "review_contraptions_actives.png",
            contraption_and_active_items,
            "Scrapkeep PR-01C — 6 Contraptions, 4 Interactables, 8 Actives, Pickups & c2..c5 Heft Plates",
            "4-angle BEFORE vs NB3 turnarounds + grounded 2x2 weapon/pickup/heft concept boards (Old Works zero-bolt enforced)",
            2,
            1142,
            470,
            True,
        ),
        (
            out_dir / "camp_full" / "review_camp_full.png",
            "review_camp_full.png",
            camp_items,
            "Scrapkeep PR-01C — Full Camp Hub Yard Lookdev Boards (BEFORE vs NB3 Reference)",
            "Plaza, Stations (Moss/Trophy/Radio), Practice Track, Skee-Lane, Camp Pet & Pen, Launch Gate & Pilot Lockers",
            2,
            1200,
            400,
            True,
        ),
        (
            out_dir / "full_loop_ui" / "review_full_loop_ui.png",
            "review_full_loop_ui.png",
            ui_items,
            "Scrapkeep PR-01C — Full-Loop Illustrated 4-Hand UI Mockups (WCAG 2.2 AA >= 4.5:1)",
            "Title Screen, Reward/Tree Pick, Victory/Summary Ledger, Codex/Logbook — KEEPER, FLEET, OLD_WORKS (zero bolts), ROGUE",
            2,
            960,
            540,
            False,
        ),
    ]

    built_galleries: dict[str, str] = {}
    for dst, filename, slice_items, title, subtitle, cols, tile_w, tile_h, prefer_compare in gallery_specs:
        cmd_items: list[str] = []
        for it in slice_items:
            item_id = str(it["id"])
            slice_name = str(it["slice"])
            ref_png = out_dir / slice_name / f"{item_id}_ref.png"
            src = (compare_paths.get(item_id) or ref_png) if prefer_compare else ref_png
            if src.exists():
                cmd_items.extend(["--item", f"{it['title']}={src}"])
        if not cmd_items:
            continue
        dst.parent.mkdir(parents=True, exist_ok=True)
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
    ap = argparse.ArgumentParser(description="Build Scrapkeep PR-01C expanded Nano Banana 3 reference pack.")
    ap.add_argument("--manifest", default=str(DEFAULT_MANIFEST), help="Path to parks_full_loop_manifest.json")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="Shared absolute output root")
    ap.add_argument("--only", default="", help="Comma-separated slice names, subslices, or item IDs to run")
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
    out_dir.mkdir(parents=True, exist_ok=True)
    shared_styles = data.get("shared_styles", {})
    model = str(data["model"])
    all_items: list[dict] = list(data["items"])

    wanted = {tok.strip() for tok in args.only.split(",") if tok.strip()}
    selected = [
        it
        for it in all_items
        if not wanted or it["id"] in wanted or it["slice"] in wanted or it.get("subslice", "") in wanted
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
    galleries = compose_outputs(all_items, out_dir, review_copy)

    report = {
        "model": model,
        "manifest": str(manifest_path),
        "out_dir": str(out_dir),
        "generated_count": len([r for r in results if r["status"] == "ok"]),
        "cached_count": len([r for r in results if r["status"] == "cached"]),
        "failed_count": len(failed),
        "results": results,
        "galleries": galleries,
    }
    report_path = out_dir / "parks_contraptions" / "parks_full_loop_report.json"
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    if failed:
        print(f"FAILED {len(failed)}/{len(results)} reference items", file=sys.stderr)
        return 1
    print(f"OK PR-01C reference pack ready in {out_dir} ({len(galleries)} gallery outputs)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
