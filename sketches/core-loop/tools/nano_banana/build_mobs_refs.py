#!/usr/bin/env python3
"""Build Scrapkeep's PR-01B Nano Banana 3 4-angle turnaround reference pack for mobs & wildlife.

Covers all 48 mobile cast turnaround targets:
- All 34 combat enemies (24 World 1 + 5 World 2 Dig + 5 World 3 Highdraft) grouped into silhouette
  families (rusher, artillery, tether, heavy, old_works, dig, aerial)
- Rogue Gate Crane No. 14 (`rogues/gate_crane.glb`)
- Tally Ghost Shift Ally Husk Overlay (`ally_husk/ally_husk_mast.glb`)
- Companion SPIL-9 (`companion/spil9.glb`)
- All 11 Tier-1 neutral ambient wildlife & local civilian species (`ambient/*.glb`)

Pipeline:
1. `--render-before`: renders 4-angle (`front,three-quarter,side,rear`) Cycles BEFORE stills via
   `nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/glb_stills.py`
   (with an unclipped camera-lens pre-render hook so tall/wide silhouettes retain generous headroom)
   and composes unlabelled 2x2 grids via `tools/nano_banana/compose_sheets.py grid2x2`.
2. Generation: invokes `gemini-api image -m gemini-nano-banana-3 -i <2x2_before.png>` in parallel
   (`--jobs 4`), writing outputs to gitignored `/home/andrew/Projects/scrapkeep/artifacts/local/nb3_references/`.
3. Composition: builds per-item BEFORE-vs-Reference comparison strips and 4 operator review sheets:
   - `review_enemies_fam12.png` (Rusher/Striker + Artillery/Trap + Tether)
   - `review_enemies_fam34.png` (Heavy/Elite + Old Works + W3 Aerial + Gate Crane / Ally Husk / Spil9)
   - `review_enemies_w2_dig.png` (All 5 World 2 Dig industrial enemies)
   - `review_ambient_4angle.png` (All 11 ambient wildlife & worker species)

Usage:
    python3 sketches/core-loop/tools/nano_banana/build_mobs_refs.py --validate-manifest
    python3 sketches/core-loop/tools/nano_banana/build_mobs_refs.py --render-before --before-jobs 2
    python3 sketches/core-loop/tools/nano_banana/build_mobs_refs.py --jobs 4 --review-copy-dir <dir>
    python3 sketches/core-loop/tools/nano_banana/build_mobs_refs.py --only enemy_reactor,enemy_foreman --force
"""
from __future__ import annotations

import argparse
import json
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
DEFAULT_MANIFEST = HERE / "manifests" / "mobs_manifest.json"
DEFAULT_OUT_DIR = nb3.DEFAULT_OUT_DIR

REQUIRED_SLICES = ("enemies_4angle", "ambient_4angle")
VALID_FAMILIES = {
    "rusher",
    "artillery",
    "tether",
    "heavy",
    "old_works",
    "dig",
    "aerial",
    "rogue",
    "ally",
    "companion",
    "ambient_critter",
    "ambient_local",
}
VALID_FACTIONS = {"fleet", "old_works", "rogue", "tally_ally", "keeper", "ambient"}
REQUIRED_GALLERIES = (
    "review_enemies_fam12.png",
    "review_enemies_fam34.png",
    "review_enemies_w2_dig.png",
    "review_ambient_4angle.png",
)
VALID_ASPECT_RATIOS = nb3.VALID_ASPECT_RATIOS
VALID_IMAGE_SIZES = nb3.VALID_IMAGE_SIZES

REQUIRED_W1_ENEMIES = (
    "enemy_bola_thrower",
    "enemy_boom_tender",
    "enemy_catch_trap",
    "enemy_chaser",
    "enemy_deflector",
    "enemy_dispatcher",
    "enemy_foreman",
    "enemy_gyro_jammer",
    "enemy_hooker",
    "enemy_jolt_layer",
    "enemy_linker",
    "enemy_lobber",
    "enemy_mag_trapper",
    "enemy_miniboss",
    "enemy_netcaster",
    "enemy_plated_brute",
    "enemy_ramp_flipper",
    "enemy_reactor",
    "enemy_splitter",
    "enemy_splitter_piece",
    "enemy_swarm_remnant",
    "enemy_swatter",
    "enemy_vault",
    "enemy_winch_drone",
)
REQUIRED_W2_ENEMIES = (
    "enemy_burrower",
    "enemy_drill_crew",
    "enemy_lamp_swarm",
    "enemy_pit_jaw",
    "enemy_prop_crew",
)
REQUIRED_W3_ENEMIES = (
    "enemy_anchor_crew",
    "enemy_ballast_heavy",
    "enemy_gap_net",
    "enemy_kite_drone",
    "enemy_line_cutter",
)
REQUIRED_SPECIALS = ("gate_crane", "ally_husk_overlay", "spil9")
REQUIRED_AMBIENT = (
    "ambient_bighorn_lamb",
    "ambient_canyon_wren",
    "ambient_dam_swift",
    "ambient_dusk_quail",
    "ambient_horned_lizard",
    "ambient_net_weaver",
    "ambient_pit_burro",
    "ambient_prospector",
    "ambient_puddle_toad",
    "ambient_tube_bat",
    "ambient_weir_keeper",
)
OLD_WORKS_ENEMIES = {"enemy_reactor", "enemy_swarm_remnant"}

GALLERY_SPECS = (
    (
        "review_enemies_fam12.png",
        "Scrapkeep PR-01B — Enemies: Rusher/Striker, Artillery/Trap & Tether Families (4-Angle BEFORE vs NB3)",
        "15 Fleet combat enemies — bolted dieselpunk craft, clear mechanical wind-up cues, zero Foreman purple",
        3,
        960,
        420,
    ),
    (
        "review_enemies_fam34.png",
        "Scrapkeep PR-01B — Enemies: Heavy/Elite, Old Works, W3 Aerial & Special Cast (4-Angle BEFORE vs NB3)",
        "7 Heavy/Elite Fleet + 2 Old Works (ZERO bolts/rivets) + 5 W3 Aerial + Gate Crane No. 14 + Ally Husk Mast + Keeper SPIL-9",
        3,
        960,
        420,
    ),
    (
        "review_enemies_w2_dig.png",
        "Scrapkeep PR-01B — World 2 Dig Fleet Combat Enemies (All 5 Quarry Rigs, 4-Angle BEFORE vs NB3)",
        "Burrower, Drill Crew, Lamp Swarm, Pit Jaw, Prop Crew — bolted quarry iron/timber dieselpunk craft, zero Foreman purple",
        3,
        960,
        420,
    ),
    (
        "review_ambient_4angle.png",
        "Scrapkeep PR-01B — Tier-1 Neutral Ambient Wildlife & Local Civilians (All 11 Species, 4-Angle BEFORE vs NB3)",
        "Desaturated natural earth/sandstone/taupe/slate gouache, soft contours — ZERO lavender/purple, ZERO HAZARD red, NO combat outlines",
        3,
        960,
        420,
    ),
)


load_manifest = nb3.load_manifest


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
    by_gallery: dict[str, list[dict]] = {g: [] for g in REQUIRED_GALLERIES}
    by_family: dict[str, int] = {}

    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            errors.append(f"items[{idx}] must be an object")
            continue

        item_id = str(item.get("id", "")).strip()
        slice_name = str(item.get("slice", "")).strip()
        family = str(item.get("family", "")).strip()
        faction = str(item.get("faction", "")).strip()
        gallery = str(item.get("gallery", "")).strip()
        title = str(item.get("title", "")).strip()
        glb_rel = str(item.get("glb", "")).strip()
        before_rel = str(item.get("before", "")).strip()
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

        if family not in VALID_FAMILIES:
            errors.append(f"item {item_id!r} invalid family {family!r}")
        else:
            by_family[family] = by_family.get(family, 0) + 1

        if faction not in VALID_FACTIONS:
            errors.append(f"item {item_id!r} invalid faction {faction!r}")

        if gallery not in REQUIRED_GALLERIES:
            errors.append(f"item {item_id!r} invalid gallery {gallery!r}")
        else:
            by_gallery[gallery].append(item)

        if not title:
            errors.append(f"item {item_id!r} missing title")
        if not glb_rel:
            errors.append(f"item {item_id!r} missing glb path")
        else:
            glb_path = MODELS_ROOT / glb_rel
            if not glb_path.exists():
                errors.append(f"item {item_id!r} glb not found: {glb_path}")

        if not before_rel or not item.get("require_before", False):
            errors.append(f"item {item_id!r} must specify before path and require_before=true")
        if len(prompt) < 60:
            errors.append(f"item {item_id!r} prompt too short ({len(prompt)} chars)")
        if not style_key or style_key not in shared_styles:
            errors.append(f"item {item_id!r} unknown style_key {style_key!r}")
        if ar not in VALID_ASPECT_RATIOS:
            errors.append(f"item {item_id!r} invalid aspect_ratio {ar!r}")
        if img_size not in VALID_IMAGE_SIZES:
            errors.append(f"item {item_id!r} invalid image_size {img_size!r}")

        full_prompt = (prompt + " " + str(shared_styles.get(style_key, ""))).lower()

        if item_id in OLD_WORKS_ENEMIES or faction == "old_works":
            if faction != "old_works":
                errors.append(f"item {item_id!r} must have faction='old_works'")
            if "zero bolts" not in full_prompt or "zero rivets" not in full_prompt:
                errors.append(f"item {item_id!r} must enforce ZERO bolts and ZERO rivets")
            if "zero weld" not in full_prompt:
                errors.append(f"item {item_id!r} must enforce ZERO weld seams")
            if "ceramic" not in full_prompt:
                errors.append(f"item {item_id!r} must specify carved cast ceramic material")
            if "#9dff3c" not in full_prompt:
                errors.append(f"item {item_id!r} must specify ancient-green #9DFF3C rune seams")

        if faction == "ambient":
            if slice_name != "ambient_4angle":
                errors.append(f"ambient item {item_id!r} must be in slice 'ambient_4angle'")
            if "desaturated" not in full_prompt:
                errors.append(f"ambient item {item_id!r} must enforce desaturated earth/sandstone/slate palette")
            if "no heavy black combat outlines" not in full_prompt:
                errors.append(f"ambient item {item_id!r} must forbid heavy black combat outlines")
            if "zero purple" not in full_prompt and "zero foreman purple" not in full_prompt:
                errors.append(f"ambient item {item_id!r} must forbid Foreman purple/lavender")
            if "hazard red" not in full_prompt:
                errors.append(f"ambient item {item_id!r} must forbid HAZARD red")

        if faction == "fleet":
            if "rivet" not in full_prompt or "bolt" not in full_prompt:
                errors.append(f"fleet item {item_id!r} must specify riveted/bolted dieselpunk craft")
            if "purple" not in full_prompt:
                errors.append(f"fleet item {item_id!r} must enforce Foreman purple exclusion")

        if item_id == "ally_husk_overlay":
            if "#e5a044" not in full_prompt or "zero hazard red" not in full_prompt:
                errors.append("ally_husk_overlay must enforce B6 amber #E5A044 and zero HAZARD red")

        if item_id == "spil9":
            if "#8bf0d3" not in full_prompt or "brass" not in full_prompt:
                errors.append("spil9 must specify warm Keeper brass and friendly mint #8BF0D3")

    required_all = REQUIRED_W1_ENEMIES + REQUIRED_W2_ENEMIES + REQUIRED_W3_ENEMIES + REQUIRED_SPECIALS + REQUIRED_AMBIENT
    missing = [req for req in required_all if req not in seen_ids]
    if missing:
        errors.append(f"manifest missing required targets ({len(missing)}): {', '.join(missing)}")

    for g in REQUIRED_GALLERIES:
        if not by_gallery[g]:
            errors.append(f"gallery {g!r} has zero items")

    if not GLB_STILLS_SCRIPT.exists():
        errors.append(f"missing Blender stills script: {GLB_STILLS_SCRIPT}")
    if not COMPOSE_SCRIPT.exists():
        errors.append(f"missing compositor script: {COMPOSE_SCRIPT}")

    if not errors:
        fam_summary = ", ".join(f"{k}={v}" for k, v in sorted(by_family.items()))
        gal_summary = ", ".join(f"{g}={len(by_gallery[g])}" for g in REQUIRED_GALLERIES)
        print(
            f"VALID {manifest_path}: {len(items)} items "
            f"(enemies_4angle={len(by_slice['enemies_4angle'])}, "
            f"ambient_4angle={len(by_slice['ambient_4angle'])}; {fam_summary}; {gal_summary})"
        )
    return errors


build_prompt = nb3.build_prompt
run_compose = nb3.run_compose


def resolve_before_path(item: dict, before_dir: Path) -> Path:
    path = nb3.resolve_before_path(item, before_dir)
    assert path is not None
    return path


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
        default_lens=38.0,
        default_front_yaw_deg=0.0,
        filter_gltf_icosphere=True,
        include_lens=True,
    )


def run_one_nb3(
    item: dict,
    shared_styles: dict,
    model: str,
    before_dir: Path,
    out_dir: Path,
    force: bool,
    retries: int,
) -> dict:
    return nb3.run_nb3_ref_item(
        item,
        shared_styles,
        model,
        before_dir,
        out_dir,
        force,
        retries,
        default_require_before=True,
        missing_before_label="BEFORE 2x2 grid",
        include_family=True,
        timeout=180,
        retry_backoff=2.5,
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
        if before_path.exists():
            cmp_path = out_dir / slice_name / f"compare_{item_id}.png"
            needs_cmp = (
                not cmp_path.exists()
                or cmp_path.stat().st_size <= 1000
                or cmp_path.stat().st_mtime < ref_path.stat().st_mtime
                or cmp_path.stat().st_mtime < before_path.stat().st_mtime
            )
            if needs_cmp:
                run_compose(
                    [
                        "compare",
                        "--before",
                        str(before_path),
                        "--ref",
                        str(ref_path),
                        "--title",
                        f"{item['title']}  —  BEFORE 2x2 vs Nano Banana 3",
                        "--tile-w",
                        "768",
                        "--tile-h",
                        "576",
                        "--out",
                        str(cmp_path),
                    ]
                )
            compare_paths[item_id] = cmp_path

    built_galleries: dict[str, str] = {}
    for filename, title, subtitle, cols, tile_w, tile_h in GALLERY_SPECS:
        gal_items = [it for it in items if it["gallery"] == filename]
        cmd_items: list[str] = []
        for it in gal_items:
            item_id = str(it["id"])
            ref_png = out_dir / str(it["slice"]) / f"{item_id}_ref.png"
            src = compare_paths.get(item_id) or ref_png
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


def select_items(all_items: list[dict], only_csv: str) -> list[dict]:
    wanted = {tok.strip() for tok in only_csv.split(",") if tok.strip()}
    if not wanted:
        return list(all_items)
    return [
        it
        for it in all_items
        if it["id"] in wanted
        or it["slice"] in wanted
        or it.get("family", "") in wanted
        or it.get("faction", "") in wanted
        or it.get("gallery", "") in wanted
    ]


def main() -> int:
    ap = argparse.ArgumentParser(description="Build Scrapkeep PR-01B 4-angle mobs & wildlife NB3 reference pack.")
    ap.add_argument("--manifest", default=str(DEFAULT_MANIFEST), help="Path to mobs_manifest.json")
    ap.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="Shared absolute output root")
    ap.add_argument("--before-dir", default="", help="Root directory of BEFORE renders (default <out-dir>/before)")
    ap.add_argument("--only", default="", help="Comma-separated item IDs, slices, families, factions, or galleries")
    ap.add_argument("--jobs", type=int, default=4, help="Parallel gemini-api image requests (default 4)")
    ap.add_argument("--before-jobs", type=int, default=2, help="Parallel Blender render procs (default 2)")
    ap.add_argument("--before-size", type=int, default=640, help="Per-view BEFORE Cycles render width in px")
    ap.add_argument("--before-samples", type=int, default=16, help="Cycles samples per BEFORE view")
    ap.add_argument("--retries", type=int, default=2, help="Retries per failed image request")
    ap.add_argument("--force", action="store_true", help="Regenerate cached images or BEFORE renders")
    ap.add_argument("--validate-manifest", action="store_true", help="Validate manifest and exit")
    ap.add_argument("--render-before", action="store_true", help="Render 4-angle BEFORE grids and exit")
    ap.add_argument("--compose-only", action="store_true", help="Skip generation and rebuild contact sheets")
    ap.add_argument("--review-copy-dir", default="", help="Copy the 3 review gallery PNGs into this directory")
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
            "failed_count": len(failed_b),
            "results": before_results,
        }
        (before_dir / "mobs_before_report.json").write_text(json.dumps(report_b, indent=2) + "\n", encoding="utf-8")
        if failed_b:
            print(f"FAILED {len(failed_b)}/{len(before_results)} BEFORE renders", file=sys.stderr)
            return 1
        print(f"OK BEFORE 2x2 grids ready ({len(before_results)} items)")
        return 0

    results: list[dict] = []
    if not args.compose_only:
        results = nb3.run_batch(
            selected,
            lambda it: run_one_nb3(it, shared_styles, model, before_dir, out_dir, args.force, args.retries),
            jobs=args.jobs,
            sort_key=lambda r: (r["slice"], r["id"]),
        )

    failed = [r for r in results if r["status"] == "error"]
    review_copy = Path(args.review_copy_dir) if args.review_copy_dir else None
    galleries = compose_outputs(all_items, before_dir, out_dir, review_copy)

    report = {
        "model": model,
        "manifest": str(manifest_path),
        "out_dir": str(out_dir),
        "before_dir": str(before_dir),
        "total_manifest_items": len(all_items),
        "generated_count": len([r for r in results if r["status"] == "ok"]),
        "cached_count": len([r for r in results if r["status"] == "cached"]),
        "failed_count": len(failed),
        "results": results,
        "galleries": galleries,
    }
    (out_dir / "mobs_refs_report.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    if failed:
        print(f"FAILED {len(failed)}/{len(results)} reference items", file=sys.stderr)
        return 1
    print(f"OK PR-01B mobs reference pack ready in {out_dir} ({len(galleries)} gallery outputs)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
