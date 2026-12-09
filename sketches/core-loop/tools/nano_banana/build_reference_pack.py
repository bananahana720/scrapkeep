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
import base64
import concurrent.futures
import hashlib
import json
import os
import pwd
import shutil
import struct
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
SKETCH_ROOT = HERE.parents[1]
MODELS_ROOT = SKETCH_ROOT / "assets" / "models"
GLB_STILLS_SCRIPT = SKETCH_ROOT / "tools" / "blender" / "glb_stills.py"
COMPOSE_SCRIPT = HERE / "compose_sheets.py"
DEFAULT_MANIFEST = HERE / "reference_manifest.json"
DEFAULT_OUT_DIR = Path("/home/andrew/Projects/scrapkeep/artifacts/local/nb3_references")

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
VALID_ASPECT_RATIOS = {"1:1", "4:3", "3:4", "16:9", "9:16", "3:2", "2:3"}
VALID_IMAGE_SIZES = {"512", "1K", "2K", "4K"}

NB3_API_VERSION = "v1beta"
NB3_MODEL = "gemini-nano-banana-3"
NB3_IMAGE_SIZE = "2K"
NB3_MIME_TYPE = "image/png"
NB3_THINKING_LEVEL = "high"


def find_gemini_cli() -> str:
    found = shutil.which("gemini-api")
    if found:
        return found
    fallback = Path.home() / ".local/bin/gemini-api"
    if fallback.exists():
        return str(fallback)
    try:
        real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
        cand = real_home / ".local/bin/gemini-api"
        if cand.exists():
            return str(cand)
    except KeyError:
        pass
    return "gemini-api"


def find_genai_python() -> Path | None:
    candidates = [
        Path.cwd() / ".venv/bin/python",
        Path.home() / ".local/share/genai-venv/bin/python",
    ]
    try:
        real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
        candidates.append(real_home / ".local/share/genai-venv/bin/python")
    except KeyError:
        pass
    for cand in candidates:
        if cand.exists():
            return cand
    return None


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
    glb_rel = str(item.get("glb", "")).strip()
    if not glb_rel:
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "skipped",
            "reason": "no glb field on manifest item",
            "seconds": 0.0,
        }
    glb_path = MODELS_ROOT / glb_rel
    grid_path = resolve_before_path(item, before_dir)
    if grid_path is None:
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": "item has glb but no before path",
            "seconds": 0.0,
        }
    if grid_path.exists() and grid_path.stat().st_size > 1000 and not force:
        return {
            "id": item_id,
            "slice": slice_name,
            "before": str(grid_path),
            "status": "cached",
            "seconds": 0.0,
        }

    raw_dir = grid_path.parent / "_raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    lens = float(item.get("lens", 42.0))
    front_yaw_deg = float(item.get("front_yaw_deg", 180.0))
    t0 = time.monotonic()

    lens_hook = (
        "import bpy, math\n"
        "from mathutils import Matrix, Vector\n"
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
        f"    yaw_off = math.radians({front_yaw_deg:.2f})\n"
        "    if abs(yaw_off) > 1e-4:\n"
        "        fwd = (Matrix.Rotation(yaw_off, 3, 'Z') @ fwd).normalized()\n"
        "    dist = radius * math.hypot(3.2, 0.9)\n"
        "    eye = centre - fwd * dist\n"
        "    cam.location = eye\n"
        "    cam.rotation_euler = (centre - eye).to_track_quat('-Z', 'Y').to_euler()\n"
        "    bpy.context.view_layer.update()\n"
        "bpy.app.handlers.render_pre.append(_reframe)\n"
    )
    blender_bin = shutil.which("blender") or "/home/andrew/.local/bin/blender"
    cmd = [
        "nice",
        "-n",
        "10",
        blender_bin,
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
    mount_rel = str(item.get("mount", "")).strip()
    if mount_rel:
        mount_paths = ",".join(str(MODELS_ROOT / part.strip()) for part in mount_rel.split(",") if part.strip())
        cmd.extend(["--mount", mount_paths])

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
        "status": "ok",
        "seconds": round(time.monotonic() - t0, 2),
    }


def _run_nb3_sdk(
    prompt: str,
    model: str,
    aspect_ratio: str,
    image_size: str,
    before_path: Path | None,
    dst: Path,
) -> dict:
    from google import genai

    client = genai.Client(http_options={"api_version": NB3_API_VERSION})
    if before_path is not None and before_path.exists():
        img_bytes = before_path.read_bytes()
        mime = "image/jpeg" if before_path.suffix.lower() in {".jpg", ".jpeg"} else "image/png"
        payload: object = [
            {"type": "text", "text": prompt},
            {
                "type": "image",
                "data": base64.b64encode(img_bytes).decode("ascii"),
                "mime_type": mime,
            },
        ]
    else:
        payload = prompt

    interaction = client.interactions.create(
        model=model,
        input=payload,
        response_format={
            "type": "image",
            "aspect_ratio": aspect_ratio,
            "image_size": image_size,
            "mime_type": NB3_MIME_TYPE,
        },
        generation_config={"thinking_level": NB3_THINKING_LEVEL},
    )
    out_img = getattr(interaction, "output_image", None)
    if out_img is None or getattr(out_img, "data", None) is None:
        raise RuntimeError(f"NB3 SDK returned no output_image (status={getattr(interaction, 'status', '')})")
    raw = out_img.data
    img_bytes = base64.b64decode(raw) if isinstance(raw, str) else bytes(raw)
    dst.write_bytes(img_bytes)
    return {
        "response_id": getattr(interaction, "id", ""),
        "size_bytes": len(img_bytes),
        "backend": "sdk",
    }


def _build_cli_command(
    cli_bin: str,
    prompt: str,
    model: str,
    aspect_ratio: str,
    image_size: str,
    before_path: Path | None,
    dst: Path,
) -> list[str]:
    cmd = [
        cli_bin,
        "image",
        prompt,
        "-m",
        model,
        "--aspect-ratio",
        aspect_ratio,
        "--image-size",
        image_size,
        "--output-mime-type",
        NB3_MIME_TYPE,
        "--body",
        json.dumps({"generation_config": {"thinking_level": NB3_THINKING_LEVEL}}, separators=(",", ":")),
        "--out",
        str(dst),
        "-o",
        "json",
    ]
    if before_path is not None and before_path.exists():
        cmd.extend(["-i", str(before_path)])
    return cmd


def _resolve_backend(requested: str) -> str:
    if requested in ("cli", "sdk"):
        return requested
    has_env_key = bool(os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY"))
    if has_env_key:
        try:
            import google.genai  # noqa: F401
            return "sdk"
        except ImportError:
            pass
    return "cli"


def _png_info(path: Path) -> tuple[int, int, str]:
    data = path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path} is not a valid PNG")
    w, h = struct.unpack(">II", data[16:24])
    digest = hashlib.sha256(data).hexdigest()
    return w, h, digest


def _is_legacy_jpeg(path: Path) -> bool:
    data = path.read_bytes()[:4]
    return len(data) >= 3 and data[:3] == b"\xff\xd8\xff"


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
        rec = {
            "id": item_id,
            "slice": slice_name,
            "path": str(dst),
            "before": str(before_path) if before_path and before_path.exists() else "",
            "status": "cached",
            "seconds": 0.0,
        }
        try:
            if _is_legacy_jpeg(dst):
                rec["format"] = "legacy_jpeg"
                rec["size_bytes"] = dst.stat().st_size
            else:
                w, h, sha = _png_info(dst)
                rec["format"] = "png"
                rec["width"] = w
                rec["height"] = h
                rec["sha256"] = sha
                rec["size_bytes"] = dst.stat().st_size
        except ValueError:
            pass
        return rec

    prompt = build_prompt(item, shared_styles)
    active_backend = _resolve_backend(backend)
    cli_bin = find_gemini_cli()
    cmd = _build_cli_command(
        cli_bin,
        prompt,
        model,
        str(item["aspect_ratio"]),
        str(item["image_size"]),
        before_path,
        dst,
    )

    last_err = ""
    t0 = time.monotonic()
    for attempt in range(retries + 1):
        try:
            if active_backend == "sdk":
                meta = _run_nb3_sdk(
                    prompt,
                    model,
                    str(item["aspect_ratio"]),
                    str(item["image_size"]),
                    before_path,
                    dst,
                )
            else:
                res = subprocess.run(cmd, capture_output=True, text=True, timeout=240)
                if res.returncode != 0:
                    raise RuntimeError((res.stderr or res.stdout).strip()[:500])
                meta = {}
                try:
                    meta = json.loads(res.stdout)
                except json.JSONDecodeError:
                    pass
                meta["backend"] = "cli"
            if dst.exists() and dst.stat().st_size > 1000:
                w, h, sha = _png_info(dst)
                dt = round(time.monotonic() - t0, 2)
                return {
                    "id": item_id,
                    "slice": slice_name,
                    "path": meta.get("path", str(dst)),
                    "before": str(before_path) if before_path and before_path.exists() else "",
                    "status": "ok",
                    "backend": meta.get("backend", active_backend),
                    "attempts": attempt + 1,
                    "response_id": meta.get("response_id", ""),
                    "size_bytes": meta.get("size_bytes", dst.stat().st_size),
                    "width": w,
                    "height": h,
                    "sha256": sha,
                    "seconds": dt,
                }
            last_err = f"output missing or invalid PNG: {dst}"
        except Exception as exc:  # noqa: BLE001
            last_err = str(exc).strip()[:500]
        if attempt < retries:
            time.sleep(2.0 * (attempt + 1))

    return {
        "id": item_id,
        "slice": slice_name,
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
                    args.backend,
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
