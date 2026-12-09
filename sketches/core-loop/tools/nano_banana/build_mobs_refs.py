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
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
SKETCH_ROOT = HERE.parents[1]
MODELS_ROOT = SKETCH_ROOT / "assets" / "models"
GLB_STILLS_SCRIPT = SKETCH_ROOT / "tools" / "blender" / "glb_stills.py"
COMPOSE_SCRIPT = HERE / "compose_sheets.py"
DEFAULT_MANIFEST = HERE / "manifests" / "mobs_manifest.json"
DEFAULT_OUT_DIR = Path("/home/andrew/Projects/scrapkeep/artifacts/local/nb3_references")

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
VALID_ASPECT_RATIOS = {"1:1", "4:3", "3:4", "16:9", "9:16", "3:2", "2:3"}
VALID_IMAGE_SIZES = {"512", "1K", "2K", "4K"}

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


def build_prompt(item: dict, shared_styles: dict) -> str:
    base = str(item["prompt"]).strip()
    style_key = str(item.get("style_key", "")).strip()
    suffix = str(shared_styles.get(style_key, "")).strip() if style_key else ""
    return f"{base} {suffix}".strip()


def resolve_before_path(item: dict, before_dir: Path) -> Path:
    rel = str(item["before"]).strip()
    p = Path(rel)
    return p if p.is_absolute() else (before_dir / rel)


def run_compose(args: list[str]) -> None:
    cmd = [sys.executable, str(COMPOSE_SCRIPT), *args]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"compose_sheets failed ({res.returncode}): {res.stderr.strip()}")


def render_one_before(
    item: dict,
    before_dir: Path,
    size: int,
    samples: int,
    force: bool,
) -> dict:
    item_id = str(item["id"])
    slice_name = str(item["slice"])
    glb_path = MODELS_ROOT / str(item["glb"])
    grid_path = resolve_before_path(item, before_dir)
    raw_dir = grid_path.parent / "_raw"
    lens = float(item.get("lens", 38.0))

    if grid_path.exists() and grid_path.stat().st_size > 1000 and not force:
        return {
            "id": item_id,
            "slice": slice_name,
            "before": str(grid_path),
            "status": "cached",
            "seconds": 0.0,
        }

    raw_dir.mkdir(parents=True, exist_ok=True)
    t0 = time.monotonic()
    lens_hook = (
        "import bpy, math\n"
        "from mathutils import Vector\n"
        "@bpy.app.handlers.persistent\n"
        "def _reframe(scene, *_):\n"
        "    if not scene.camera:\n"
        "        return\n"
        "    bpy.context.view_layer.update()\n"
        "    deps = bpy.context.evaluated_depsgraph_get()\n"
        "    lo = Vector((math.inf,) * 3)\n"
        "    hi = Vector((-math.inf,) * 3)\n"
        "    found = False\n"
        "    for o in scene.objects:\n"
        "        if o.type != 'MESH' or o.hide_render or o.name == 'Ground' or o.name.endswith('-col'):\n"
        "            continue\n"
        "        if o.name.startswith('Icosphere') and o.users_collection and all(c.name.startswith('glTF_not_exported') for c in o.users_collection):\n"
        "            continue\n"
        "        if not o.visible_get():\n"
        "            continue\n"
        "        eo = o.evaluated_get(deps)\n"
        "        me = eo.to_mesh()\n"
        "        if len(me.vertices):\n"
        "            for v in me.vertices:\n"
        "                p = eo.matrix_world @ v.co\n"
        "                lo = Vector(map(min, lo, p))\n"
        "                hi = Vector(map(max, hi, p))\n"
        "            found = True\n"
        "        eo.to_mesh_clear()\n"
        "    if not found:\n"
        "        return\n"
        "    centre = (lo + hi) / 2\n"
        "    radius = max((hi - lo).length / 2, 0.05)\n"
        "    ground = scene.objects.get('Ground')\n"
        "    if ground is not None:\n"
        "        ground.location.z = lo.z\n"
        "    cam = scene.camera\n"
        f"    cam.data.lens = {lens:.1f}\n"
        "    fwd = (cam.rotation_euler.to_matrix() @ Vector((0, 0, -1))).normalized()\n"
        "    dist = radius * math.hypot(3.2, 0.9)\n"
        "    eye = centre - fwd * dist\n"
        "    cam.location = eye\n"
        "    cam.rotation_euler = (centre - eye).to_track_quat('-Z', 'Y').to_euler()\n"
        "    bpy.context.view_layer.update()\n"
        "bpy.app.handlers.render_pre.append(_reframe)\n"
    )
    cmd = [
        "nice",
        "-n",
        "10",
        "blender",
        "-b",
        "--threads",
        "2",
        "--python-exit-code",
        "1",
        "--python-expr",
        lens_hook,
        "-P",
        str(GLB_STILLS_SCRIPT),
        "--",
        "--glb",
        str(glb_path),
        "--out",
        str(raw_dir),
        "--size",
        str(size),
        "--samples",
        str(samples),
        "--views",
        "front,three-quarter,side,rear",
        "--name",
        item_id,
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": (res.stderr or res.stdout).strip()[-500:],
            "seconds": round(time.monotonic() - t0, 2),
        }

    views = {v: raw_dir / f"{item_id}-{v}.png" for v in ("front", "three-quarter", "side", "rear")}
    missing = [str(p) for p in views.values() if not p.exists() or p.stat().st_size <= 500]
    if missing:
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": f"missing rendered stills: {', '.join(missing)}",
            "seconds": round(time.monotonic() - t0, 2),
        }

    tile_h = int(size * 0.75)
    try:
        run_compose(
            [
                "grid2x2",
                "--front",
                str(views["front"]),
                "--three-quarter",
                str(views["three-quarter"]),
                "--side",
                str(views["side"]),
                "--rear",
                str(views["rear"]),
                "--tile-w",
                str(size),
                "--tile-h",
                str(tile_h),
                "--out",
                str(grid_path),
            ]
        )
    except RuntimeError as exc:
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": str(exc)[:500],
            "seconds": round(time.monotonic() - t0, 2),
        }

    return {
        "id": item_id,
        "slice": slice_name,
        "before": str(grid_path),
        "lens": lens,
        "status": "ok",
        "seconds": round(time.monotonic() - t0, 2),
    }


def run_one_nb3(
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
    if item.get("require_before", True) and not before_path.exists():
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": f"missing required BEFORE 2x2 grid: {before_path}",
            "seconds": 0.0,
        }

    if dst.exists() and dst.stat().st_size > 1000 and not force:
        return {
            "id": item_id,
            "slice": slice_name,
            "family": str(item.get("family", "")),
            "path": str(dst),
            "before": str(before_path),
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
        "-i",
        str(before_path),
    ]

    last_err = ""
    t0 = time.monotonic()
    for attempt in range(retries + 1):
        try:
            res = subprocess.run(cmd, capture_output=True, text=True, timeout=180)
        except subprocess.TimeoutExpired:
            last_err = "gemini-api image timed out after 180s"
            if attempt < retries:
                time.sleep(2.5 * (attempt + 1))
            continue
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
                "family": str(item.get("family", "")),
                "path": meta.get("path", str(dst)),
                "before": str(before_path),
                "status": "ok",
                "attempts": attempt + 1,
                "response_id": meta.get("response_id", ""),
                "size_bytes": meta.get("size_bytes", dst.stat().st_size),
                "seconds": dt,
            }
        last_err = (res.stderr or res.stdout).strip()[:500]
        if attempt < retries:
            time.sleep(2.5 * (attempt + 1))

    return {
        "id": item_id,
        "slice": slice_name,
        "family": str(item.get("family", "")),
        "status": "error",
        "stderr": last_err,
        "seconds": round(time.monotonic() - t0, 2),
    }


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
        before_results: list[dict] = []
        max_b = max(1, min(3, args.before_jobs))
        with concurrent.futures.ThreadPoolExecutor(max_workers=max_b) as pool:
            futs = [
                pool.submit(render_one_before, it, before_dir, args.before_size, args.before_samples, args.force)
                for it in selected
            ]
            for fut in concurrent.futures.as_completed(futs):
                rec = fut.result()
                before_results.append(rec)
                print(json.dumps(rec), flush=True)
        before_results.sort(key=lambda r: (r["slice"], r["id"]))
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
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
            futs = [
                pool.submit(
                    run_one_nb3,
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
