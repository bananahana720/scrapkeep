"""Shared Nano Banana 3 runner, batch executor, BEFORE grid renderer, and sheet compositor helpers.

Used by:
- build_reference_pack.py
- build_mobs_refs.py
- build_parks_refs.py
- generate_pbr_suite.py
- reimagine_heroes.py
"""
from __future__ import annotations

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
from typing import Callable, Iterable, TypeVar

T = TypeVar("T")

HERE = Path(__file__).resolve().parent
SKETCH_ROOT = HERE.parents[1]
REPO_ROOT = HERE.parents[3]
MODELS_ROOT = SKETCH_ROOT / "assets" / "models"
GLB_STILLS_SCRIPT = SKETCH_ROOT / "tools" / "blender" / "glb_stills.py"
COMPOSE_SCRIPT = HERE / "compose_sheets.py"
DEFAULT_OUT_DIR = Path(
    os.environ.get("SCRAPKEEP_NB3_OUT_DIR", str(REPO_ROOT / "artifacts" / "local" / "nb3_references"))
)

NB3_API_VERSION = "v1beta"
NB3_MODEL = "gemini-nano-banana-3"
NB3_IMAGE_SIZE = "2K"
NB3_MIME_TYPE = "image/png"
NB3_THINKING_LEVEL = "high"

VALID_ASPECT_RATIOS = {"1:1", "4:3", "3:4", "16:9", "9:16", "3:2", "2:3"}
VALID_IMAGE_SIZES = {"512", "1K", "2K", "4K"}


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


def png_info(path: Path) -> tuple[int, int, str]:
    data = path.read_bytes()
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path} is not a valid PNG")
    w, h = struct.unpack(">II", data[16:24])
    digest = hashlib.sha256(data).hexdigest()
    return w, h, digest


def is_legacy_jpeg(path: Path) -> bool:
    data = path.read_bytes()[:4]
    return len(data) >= 3 and data[:3] == b"\xff\xd8\xff"


def resolve_backend(requested: str) -> str:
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


def build_cli_command(
    cli_bin: str,
    prompt: str,
    model: str,
    aspect_ratio: str,
    image_size: str,
    before_path: Path | None,
    dst: Path,
    *,
    thinking_level: str | None = NB3_THINKING_LEVEL,
    output_mime_type: str | None = NB3_MIME_TYPE,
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
    ]
    if output_mime_type:
        cmd.extend(["--output-mime-type", output_mime_type])
    if thinking_level:
        cmd.extend(
            [
                "--body",
                json.dumps({"generation_config": {"thinking_level": thinking_level}}, separators=(",", ":")),
            ]
        )
    cmd.extend(["--out", str(dst), "-o", "json"])
    if before_path is not None and before_path.exists():
        cmd.extend(["-i", str(before_path)])
    return cmd


def run_nb3_sdk(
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


def run_cli_image(
    item_id: str,
    prompt: str,
    dst: Path,
    *,
    model: str = NB3_MODEL,
    aspect_ratio: str = "1:1",
    image_size: str = "1K",
    before_path: Path | None = None,
    force: bool = False,
    timeout: int = 240,
    thinking_level: str | None = None,
    output_mime_type: str | None = None,
    include_returncode: bool = False,
) -> dict:
    """Single-shot gemini-api image invocation for texture/hero plate generators."""
    if dst.exists() and not force:
        return {"id": item_id, "path": str(dst), "status": "cached", "seconds": 0.0}
    if before_path is not None and not before_path.exists():
        return {"id": item_id, "status": "error", "stderr": f"missing input {before_path}", "seconds": 0.0}

    t0 = time.monotonic()
    cmd = build_cli_command(
        find_gemini_cli(),
        prompt,
        model,
        aspect_ratio,
        image_size,
        before_path,
        dst,
        thinking_level=thinking_level,
        output_mime_type=output_mime_type,
    )
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return {
            "id": item_id,
            "status": "error",
            "stderr": f"gemini-api image timed out after {timeout}s",
            "seconds": round(time.monotonic() - t0, 2),
        }
    dt = round(time.monotonic() - t0, 2)
    if res.returncode != 0:
        err: dict = {
            "id": item_id,
            "status": "error",
            "stderr": res.stderr.strip()[:500],
            "seconds": dt,
        }
        if include_returncode:
            err["returncode"] = res.returncode
        return err
    meta: dict = {}
    try:
        meta = json.loads(res.stdout)
    except json.JSONDecodeError:
        meta = {"raw_stdout": res.stdout.strip()[:200]}
    return {
        "id": item_id,
        "path": meta.get("path", str(dst)),
        "status": "ok",
        "response_id": meta.get("response_id", ""),
        "size_bytes": meta.get("size_bytes", 0),
        "seconds": dt,
    }


def run_nb3_ref_item(
    item: dict,
    shared_styles: dict,
    model: str,
    before_dir: Path,
    out_dir: Path,
    force: bool,
    retries: int,
    *,
    backend: str = "cli",
    default_require_before: bool = False,
    missing_before_label: str = "BEFORE input",
    include_family: bool = False,
    include_png_meta: bool = False,
    timeout: int = 240,
    retry_backoff: float = 2.0,
) -> dict:
    """Run one manifest reference item via NB3 CLI or SDK with retries, timeout, and high thinking."""
    item_id = str(item["id"])
    slice_name = str(item["slice"])
    dst_dir = out_dir / slice_name
    dst_dir.mkdir(parents=True, exist_ok=True)
    dst = dst_dir / f"{item_id}_ref.png"

    before_path = resolve_before_path(item, before_dir)
    if item.get("require_before", default_require_before) and (before_path is None or not before_path.exists()):
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": f"missing required {missing_before_label}: {before_path}",
            "seconds": 0.0,
        }

    before_str = str(before_path) if before_path and before_path.exists() else ""
    if dst.exists() and dst.stat().st_size > 1000 and not force:
        rec: dict = {
            "id": item_id,
            "slice": slice_name,
            "path": str(dst),
            "before": before_str,
            "status": "cached",
            "seconds": 0.0,
        }
        if include_family:
            rec["family"] = str(item.get("family", ""))
        if include_png_meta:
            try:
                if is_legacy_jpeg(dst):
                    rec["format"] = "legacy_jpeg"
                    rec["size_bytes"] = dst.stat().st_size
                else:
                    w, h, sha = png_info(dst)
                    rec["format"] = "png"
                    rec["width"] = w
                    rec["height"] = h
                    rec["sha256"] = sha
                    rec["size_bytes"] = dst.stat().st_size
            except ValueError:
                pass
        return rec

    prompt = build_prompt(item, shared_styles)
    active_backend = resolve_backend(backend)
    cli_bin = find_gemini_cli()
    cmd = build_cli_command(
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
                meta = run_nb3_sdk(
                    prompt,
                    model,
                    str(item["aspect_ratio"]),
                    str(item["image_size"]),
                    before_path,
                    dst,
                )
            else:
                try:
                    res = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
                except subprocess.TimeoutExpired as exc:
                    raise RuntimeError(f"gemini-api image timed out after {timeout}s") from exc
                if res.returncode != 0:
                    raise RuntimeError((res.stderr or res.stdout).strip()[:500])
                meta = {}
                try:
                    meta = json.loads(res.stdout)
                except json.JSONDecodeError:
                    pass
                meta["backend"] = "cli"

            if dst.exists() and dst.stat().st_size > 1000:
                dt = round(time.monotonic() - t0, 2)
                rec = {
                    "id": item_id,
                    "slice": slice_name,
                    "path": meta.get("path", str(dst)),
                    "before": before_str,
                    "status": "ok",
                    "attempts": attempt + 1,
                    "response_id": meta.get("response_id", ""),
                    "size_bytes": meta.get("size_bytes", dst.stat().st_size),
                    "seconds": dt,
                }
                if include_family:
                    rec["family"] = str(item.get("family", ""))
                if include_png_meta:
                    w, h, sha = png_info(dst)
                    rec["backend"] = meta.get("backend", active_backend)
                    rec["width"] = w
                    rec["height"] = h
                    rec["sha256"] = sha
                return rec
            last_err = f"output missing or invalid PNG: {dst}"
        except Exception as exc:  # noqa: BLE001
            last_err = str(exc).strip()[:500]
        if attempt < retries:
            time.sleep(retry_backoff * (attempt + 1))

    err_rec: dict = {
        "id": item_id,
        "slice": slice_name,
        "status": "error",
        "stderr": last_err,
        "seconds": round(time.monotonic() - t0, 2),
    }
    if include_family:
        err_rec["family"] = str(item.get("family", ""))
    return err_rec


def render_one_before(
    item: dict,
    before_dir: Path,
    size: int,
    samples: int,
    force: bool,
    *,
    default_lens: float = 42.0,
    default_front_yaw_deg: float = 180.0,
    skip_missing_glb: bool = False,
    filter_gltf_icosphere: bool = False,
    include_lens: bool = False,
) -> dict:
    """Render 4-angle Cycles BEFORE stills for a GLB item and stitch an unlabelled 2x2 grid."""
    item_id = str(item["id"])
    slice_name = str(item["slice"])
    glb_rel = str(item.get("glb", "")).strip()
    if not glb_rel:
        if skip_missing_glb:
            return {
                "id": item_id,
                "slice": slice_name,
                "status": "skipped",
                "reason": "no glb field on manifest item",
                "seconds": 0.0,
            }
        return {
            "id": item_id,
            "slice": slice_name,
            "status": "error",
            "stderr": "item missing glb field",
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
    lens = float(item.get("lens", default_lens))
    front_yaw_deg = float(item.get("front_yaw_deg", default_front_yaw_deg))
    t0 = time.monotonic()

    ico_filter = (
        "        if o.name.startswith('Icosphere') and o.users_collection and all(c.name.startswith('glTF_not_exported') for c in o.users_collection):\n"
        "            continue\n"
        if filter_gltf_icosphere
        else ""
    )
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
        f"{ico_filter}"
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
    blender_bin = shutil.which("blender") or str(Path.home() / ".local/bin/blender")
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

    out: dict = {
        "id": item_id,
        "slice": slice_name,
        "before": str(grid_path),
        "status": "ok",
        "seconds": round(time.monotonic() - t0, 2),
    }
    if include_lens:
        out["lens"] = lens
    return out


def run_batch(
    items: Iterable[T],
    worker: Callable[[T], dict],
    *,
    jobs: int,
    sort_key: Callable[[dict], object] | None = None,
) -> list[dict]:
    """Run `worker(item)` across a ThreadPoolExecutor, streaming JSON records as they finish."""
    results: list[dict] = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, jobs)) as pool:
        futs = [pool.submit(worker, item) for item in items]
        for fut in concurrent.futures.as_completed(futs):
            rec = fut.result()
            results.append(rec)
            print(json.dumps(rec), flush=True)
    if sort_key is not None:
        results.sort(key=sort_key)
    return results


def compose_gallery(
    dst: Path,
    filename: str,
    title: str,
    subtitle: str,
    cols: int,
    tile_w: int,
    tile_h: int,
    cmd_items: list[str],
    review_copy_dir: Path | None,
    built_galleries: dict[str, str],
) -> None:
    if not cmd_items:
        return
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
