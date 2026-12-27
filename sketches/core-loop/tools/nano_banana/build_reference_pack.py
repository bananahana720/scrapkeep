#!/usr/bin/env python3
"""Build Scrapkeep's Nano Banana 3 visual reference pack and operator review galleries.

Follows R3 NB3 API & Visual Perception Contract:
- Reads tools/nano_banana/reference_manifest.json
- Calls Gemini Interactions API (v1beta) with model `gemini-nano-banana-3`,
  `2K` PNG output (`image/png`), and `generation_config={"thinking_level": "high"}`
  via either `google-genai` Python SDK or `/home/andrew/.local/bin/gemini-api` CLI.
- Renders 4-angle Cycles BEFORE 2x2 grids for GLB items (`--render-before`) using
  `tools/blender/glb_stills.py` + `compose_sheets.py grid2x2 --front ... --three-quarter ... --side ... --rear ... --out ...`
- Writes generated PNGs, BEFORE-vs-Reference comparison strips, and SHA256 receipts under
  /home/andrew/Projects/scrapkeep/artifacts/local/nb3_references/
- Builds operator-review gallery sheets:
  review_worlds.png, review_models_4angle.png, review_models_pilots_4angle.png,
  review_vfx.png, review_ui_4hands.png

Usage:
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --validate-manifest
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --verify
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --render-before --only models_pilots_4angle
    python3 sketches/core-loop/tools/nano_banana/build_reference_pack.py --jobs 4
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import _nb3_runner as nb3  # noqa: E402

SKETCH_ROOT = nb3.SKETCH_ROOT
MODELS_ROOT = nb3.MODELS_ROOT
GLB_STILLS_SCRIPT = nb3.GLB_STILLS_SCRIPT
COMPOSE_SCRIPT = nb3.COMPOSE_SCRIPT
DEFAULT_MANIFEST = HERE / "reference_manifest.json"
DEFAULT_OUT_DIR = nb3.DEFAULT_OUT_DIR

REQUIRED_SLICES = ("worlds", "models_4angle", "models_pilots_4angle", "vfx", "ui")
REQUIRED_MODELS = (
    "shell_kest",
    "shell_tarn",
    "shell_tally",
    "shell_cannon",
    "shell_patch",
    "boss_waking_base",
    "boss_mind_base",
    "mind_hand",
    "warden_clamp_base",
    "warden_reactor",
    "warden_swarm",
    "warden_mind",
    "rogue_crane",
    "rogue_skip",
    "rogue_tender",
    "splitter_pod",
)
REQUIRED_PILOTS = (
    "pilot_rivet",
    "pilot_sable",
    "pilot_kest",
    "pilot_tarn",
    "pilot_tally",
    "pilot_cannon",
    "pilot_patch",
)
REQUIRED_PILOT_PLATES = (
    "pilot_expressions_sheet",
    "pilot_cockpit_yoke_sheet",
)
REQUIRED_WORLDS = (
    "w1_spillway_vista",
    "w1_spillway_combat",
    "w2_dig_vista",
    "w2_dig_sinkhole",
    "w2_dig_quarry_lighting",
    "w3_highdraft_vista",
    "camp_hub_plaza",
)
OLD_WORKS_NO_RIVETS = (
    "boss_mind_base",
    "mind_hand",
    "warden_clamp_base",
    "warden_reactor",
    "warden_swarm",
    "warden_mind",
    "pilot_cannon",
)
REQUIRED_HANDS = ("KEEPER", "FLEET", "OLD_WORKS", "ROGUE")
VALID_ASPECT_RATIOS = nb3.VALID_ASPECT_RATIOS
VALID_IMAGE_SIZES = nb3.VALID_IMAGE_SIZES

NB3_API_VERSION = nb3.NB3_API_VERSION
NB3_MODEL = nb3.NB3_MODEL
NB3_IMAGE_SIZE = nb3.NB3_IMAGE_SIZE
NB3_MIME_TYPE = nb3.NB3_MIME_TYPE
NB3_THINKING_LEVEL = nb3.NB3_THINKING_LEVEL

find_gemini_cli = nb3.find_gemini_cli
find_genai_python = nb3.find_genai_python
load_manifest = nb3.load_manifest


def validate_manifest(data: dict, manifest_path: Path) -> list[str]:
    errors: list[str] = []
    model = data.get("model", "")
    if model != NB3_MODEL:
        errors.append(f"model must be {NB3_MODEL!r}, got {model!r}")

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
        glb_rel = str(item.get("glb", "")).strip()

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
        elif img_size != NB3_IMAGE_SIZE:
            errors.append(f"item {item_id!r} must specify image_size={NB3_IMAGE_SIZE!r}, got {img_size!r}")

        if glb_rel:
            glb_path = MODELS_ROOT / glb_rel
            if not glb_path.exists():
                errors.append(f"item {item_id!r} glb not found: {glb_path}")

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

    world_ids = {str(it.get("id", "")) for it in by_slice["worlds"]}
    for req_world in REQUIRED_WORLDS:
        if req_world not in world_ids:
            errors.append(f"worlds missing required target {req_world!r}")

    model_ids = {str(it.get("id", "")) for it in by_slice["models_4angle"]}
    for req_model in REQUIRED_MODELS:
        if req_model not in model_ids:
            errors.append(f"models_4angle missing required target {req_model!r}")

    pilot_ids = {str(it.get("id", "")) for it in by_slice["models_pilots_4angle"]}
    for req_pilot in REQUIRED_PILOTS + REQUIRED_PILOT_PLATES:
        if req_pilot not in pilot_ids:
            errors.append(f"models_pilots_4angle missing required target {req_pilot!r}")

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


build_prompt = nb3.build_prompt
resolve_before_path = nb3.resolve_before_path
run_compose = nb3.run_compose
_run_nb3_sdk = nb3.run_nb3_sdk
_build_cli_command = nb3.build_cli_command
_resolve_backend = nb3.resolve_backend
_png_info = nb3.png_info
_is_legacy_jpeg = nb3.is_legacy_jpeg


def render_one_before(
    item: dict,
    before_dir: Path,
    size: int,
    samples: int,
    force: bool,
) -> dict:
    return nb3.render_one_before(
        item,
        before_dir,
        size,
        samples,
        force,
        default_lens=42.0,
        default_front_yaw_deg=180.0,
        skip_missing_glb=True,
    )


def run_one(
    item: dict,
    shared_styles: dict,
    model: str,
    before_dir: Path,
    out_dir: Path,
    force: bool,
    retries: int,
    backend: str = "auto",
) -> dict:
    return nb3.run_nb3_ref_item(
        item,
        shared_styles,
        model,
        before_dir,
        out_dir,
        force,
        retries,
        backend=backend,
        include_png_meta=True,
        retry_backoff=2.0,
    )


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
            needs_cmp = (
                not cmp_path.exists()
                or cmp_path.stat().st_size <= 1000
                or cmp_path.stat().st_mtime < ref_path.stat().st_mtime
                or cmp_path.stat().st_mtime < before_path.stat().st_mtime
            )
            if needs_cmp:
                tile_w, tile_h = (
                    (768, 576) if slice_name in ("models_4angle", "models_pilots_4angle") else (960, 540)
                )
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
            "Scrapkeep Phase 2 — Worlds, W2 Dig Quarry Lighting & Camp Hub Lookdev Boards",
            "Spillway, The Dig (incl. quarry-cavern contrast), The Highdraft, and Camp Hub — cool shadows, warm keys, HAZARD red & Foreman purple preserved",
            2,
            1200,
            400,
            True,
        ),
        (
            "models_4angle",
            "review_models_4angle.png",
            "Scrapkeep Phase 2 — 4-Angle Shells, Bosses, Wardens & Enemy Pose-Staging",
            "Shells (Kest, Tarn, Tally, Cannon, Patch), Bosses/Mind Hand, Wardens, Rogues, Splitter Pod — Old Works ZERO bolts/rivets",
            3,
            1020,
            460,
            True,
        ),
        (
            "models_pilots_4angle",
            "review_models_pilots_4angle.png",
            "Scrapkeep Phase 2 — All 7 Pilots 4-Angle Turnarounds, Expressions & Cockpit Yoke",
            "Rivet, Sable, Kest, Tarn, Tally, Cannon, Patch (line_splicer) — smooth organic skinning, rigid gear/goggles, A9 morph targets & CraftCockpitRig yoke",
            2,
            1142,
            500,
            True,
        ),
        (
            "vfx",
            "review_vfx.png",
            "Scrapkeep Phase 2 — Alpha-Erosion & Faction VFX Concept Boards",
            "Fleet brass/steam/oil vs Old Works monolithic ceramic/cyan arc, plus Spillway spray, Dig slag/embers, Highdraft wind ribbons",
            2,
            960,
            540,
            False,
        ),
        (
            "ui",
            "review_ui_4hands.png",
            "Scrapkeep Phase 2 — Illustrated Nine-Patch UI Mockups Across All 4 UiTokens.Hand Voices",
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
        nb3.compose_gallery(
            review_dir / filename,
            filename,
            title,
            subtitle,
            cols,
            tile_w,
            tile_h,
            cmd_items,
            review_copy_dir,
            built_galleries,
        )
    return built_galleries


def verify_setup(data: dict, manifest_path: Path, out_dir: Path) -> int:
    errors = validate_manifest(data, manifest_path)

    # 1. Verify google-genai Python SDK (v1beta + client.interactions.create)
    sdk_ok = False
    sdk_info = ""
    try:
        from google import genai

        c = genai.Client(api_key="verify-only", http_options={"api_version": NB3_API_VERSION})
        sdk_ok = callable(getattr(getattr(c, "interactions", None), "create", None))
        sdk_info = f"active python ({sys.executable}): google-genai v1beta interactions.create ok"
    except ImportError:
        py = find_genai_python()
        if py is not None:
            probe = subprocess.run(
                [
                    str(py),
                    "-c",
                    (
                        "from google import genai; "
                        f"c = genai.Client(api_key='verify-only', http_options={{'api_version': {NB3_API_VERSION!r}}}); "
                        "assert callable(c.interactions.create); "
                        "print(getattr(genai, '__version__', 'ok'))"
                    ),
                ],
                capture_output=True,
                text=True,
            )
            if probe.returncode == 0:
                sdk_ok = True
                sdk_info = f"{py}: google-genai {probe.stdout.strip()} v1beta interactions.create ok"
            else:
                errors.append(f"google-genai SDK probe failed in {py}: {probe.stderr.strip()}")
        else:
            errors.append("google-genai SDK not found in active interpreter, .venv, or ~/.local/share/genai-venv")

    # 2. Verify gemini-api CLI dry-run parity (v1beta/interactions, 2K, image/png, thinking_level=high)
    cli_bin = find_gemini_cli()
    dry_cmd = _build_cli_command(
        cli_bin,
        "verify nb3 dry-run",
        NB3_MODEL,
        "16:9",
        NB3_IMAGE_SIZE,
        None,
        out_dir / "_dry_run_unused.png",
    )
    dry_cmd.append("--dry-run")
    dry_res = subprocess.run(dry_cmd, capture_output=True, text=True)
    if dry_res.returncode != 0:
        errors.append(f"gemini-api --dry-run failed: {(dry_res.stderr or dry_res.stdout).strip()}")
    else:
        try:
            dry_json = json.loads(dry_res.stdout)
            req = dry_json.get("request", {})
            body = req.get("body", {})
            url = str(req.get("url", ""))
            if f"/{NB3_API_VERSION}/interactions" not in url:
                errors.append(f"gemini-api --dry-run unexpected url {url!r}")
            if body.get("model") != NB3_MODEL:
                errors.append(f"gemini-api --dry-run model={body.get('model')!r}")
            rf = body.get("response_format", {})
            if rf.get("image_size") != NB3_IMAGE_SIZE or rf.get("mime_type") != NB3_MIME_TYPE:
                errors.append(f"gemini-api --dry-run response_format={rf!r}")
            gc = body.get("generation_config", {})
            if gc.get("thinking_level") != NB3_THINKING_LEVEL:
                errors.append(f"gemini-api --dry-run generation_config={gc!r}")
        except json.JSONDecodeError as exc:
            errors.append(f"gemini-api --dry-run invalid JSON output: {exc}")

    # 3. Verify any generated plates on disk in out_dir
    png_count = 0
    legacy_jpeg_count = 0
    invalid_plates: list[str] = []
    for item in data.get("items", []):
        p = out_dir / str(item["slice"]) / f"{item['id']}_ref.png"
        if p.exists():
            if _is_legacy_jpeg(p):
                legacy_jpeg_count += 1
                continue
            try:
                _png_info(p)
                png_count += 1
            except ValueError as exc:
                invalid_plates.append(str(exc))
    errors.extend(invalid_plates)

    if errors:
        for err in errors:
            print(f"VERIFY ERROR: {err}", file=sys.stderr)
        return 1

    print(
        f"VERIFY OK: {sdk_info}; cli={cli_bin} ({NB3_API_VERSION}/interactions, {NB3_MODEL}, "
        f"{NB3_IMAGE_SIZE}, {NB3_MIME_TYPE}, thinking_level={NB3_THINKING_LEVEL}); "
        f"png_plates={png_count}, legacy_jpeg_plates={legacy_jpeg_count}, total_items={len(data['items'])}"
    )
    if not sdk_ok:
        return 1
    return 0


def select_items(all_items: list[dict], only_csv: str) -> list[dict]:
    wanted = {tok.strip() for tok in only_csv.split(",") if tok.strip()}
    if not wanted:
        return list(all_items)
    return [
        it
        for it in all_items
        if it["id"] in wanted or it["slice"] in wanted
    ]


def main() -> int:
    ap = argparse.ArgumentParser(description="Build Scrapkeep Nano Banana 3 reference pack.")
    ap.add_argument("--manifest", default=str(DEFAULT_MANIFEST), help="Path to reference_manifest.json")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="Shared absolute output root")
    ap.add_argument("--before-dir", default="", help="Root directory of BEFORE captures (default <out-dir>/before)")
    ap.add_argument("--only", default="", help="Comma-separated slice names or item IDs to run")
    ap.add_argument("--jobs", type=int, default=4, help="Parallel NB3 image requests")
    ap.add_argument("--before-jobs", type=int, default=2, help="Parallel Blender render procs")
    ap.add_argument("--before-size", type=int, default=768, help="Per-view BEFORE Cycles render width in px")
    ap.add_argument("--before-samples", type=int, default=16, help="Cycles samples per BEFORE view")
    ap.add_argument("--retries", type=int, default=2, help="Retries per failed image request")
    ap.add_argument("--backend", choices=("auto", "cli", "sdk"), default="auto", help="NB3 transport backend")
    ap.add_argument("--force", action="store_true", help="Regenerate cached images or BEFORE renders")
    ap.add_argument("--validate-manifest", action="store_true", help="Validate manifest and exit")
    ap.add_argument("--verify", action="store_true", help="Verify manifest, SDK, CLI dry-run, and generated plates")
    ap.add_argument("--render-before", action="store_true", help="Render 4-angle BEFORE grids for GLB items and exit")
    ap.add_argument("--compose-only", action="store_true", help="Skip generation and rebuild contact sheets")
    ap.add_argument("--review-copy-dir", default="", help="Copy review gallery PNGs into this directory")
    args = ap.parse_args()

    manifest_path = Path(args.manifest)
    data = load_manifest(manifest_path)
    out_dir = Path(args.out_dir)

    if args.verify:
        return verify_setup(data, manifest_path, out_dir)

    errors = validate_manifest(data, manifest_path)
    if errors:
        for err in errors:
            print(f"MANIFEST ERROR: {err}", file=sys.stderr)
        return 1
    if args.validate_manifest:
        return 0

    before_dir = Path(args.before_dir) if args.before_dir else (out_dir / "before")
    out_dir.mkdir(parents=True, exist_ok=True)
    shared_styles = data.get("shared_styles", {})
    model = str(data["model"])
    all_items: list[dict] = list(data["items"])

    selected = select_items(all_items, args.only)
    if not selected:
        print(f"No manifest items match --only {args.only!r}", file=sys.stderr)
        return 2

    if args.render_before:
        before_results = nb3.run_batch(
            selected,
            lambda it: render_one_before(it, before_dir, args.before_size, args.before_samples, args.force),
            jobs=min(3, args.before_jobs),
            sort_key=lambda r: (r["slice"], r["id"]),
        )
        failed_b = [r for r in before_results if r["status"] == "error"]
        report_b = {
            "manifest": str(manifest_path),
            "before_dir": str(before_dir),
            "rendered_count": len([r for r in before_results if r["status"] == "ok"]),
            "cached_count": len([r for r in before_results if r["status"] == "cached"]),
            "skipped_count": len([r for r in before_results if r["status"] == "skipped"]),
            "failed_count": len(failed_b),
            "results": before_results,
        }
        (before_dir / "reference_before_report.json").write_text(json.dumps(report_b, indent=2) + "\n", encoding="utf-8")
        if failed_b:
            print(f"FAILED {len(failed_b)}/{len(before_results)} BEFORE renders", file=sys.stderr)
            return 1
        print(f"OK BEFORE 2x2 grids ready ({len(before_results)} items)")
        return 0

    results: list[dict] = []
    if not args.compose_only:
        results = nb3.run_batch(
            selected,
            lambda it: run_one(
                it,
                shared_styles,
                model,
                before_dir,
                out_dir,
                args.force,
                args.retries,
                args.backend,
            ),
            jobs=args.jobs,
            sort_key=lambda r: (r["slice"], r["id"]),
        )

    failed = [r for r in results if r["status"] == "error"]
    review_copy = Path(args.review_copy_dir) if args.review_copy_dir else None
    galleries = compose_outputs(all_items, before_dir, out_dir, review_copy)

    report = {
        "model": model,
        "api_version": NB3_API_VERSION,
        "image_size": NB3_IMAGE_SIZE,
        "mime_type": NB3_MIME_TYPE,
        "thinking_level": NB3_THINKING_LEVEL,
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
