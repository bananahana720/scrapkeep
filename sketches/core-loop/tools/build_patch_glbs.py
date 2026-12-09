#!/usr/bin/env python3
"""Unified Patch (`line_splicer`) asset pipeline launcher.

Delegates to the Blender headless + `polish.bake()` + `pilot_clips.py` pipeline so all
Patch deliverables share one UV2/AO/morph/18-clip/heft-layer source of truth:
  1. `tools/blender/pilot_patch.py`: builds 25-bone PatchRig, 4 smooth/rigid meshes
     (Pilot, TailBase, TailTip, Tool), 6 standardized morphs (`pilot_morphs`), UV2/AO
     bake, and the 7 kept baseline clips into `artifacts/local/dress-preview/PPT/pilot_patch-rig.blend`.
  2. `tools/blender/pilot_clips.py -- patch`: compiles all 18/18 clips from
     `src/presentation/clips/patch.json` + baseline blend into `assets/models/pilot_patch_anim.glb`.
  3. `tools/blender/shell_patch.py`: builds `assets/models/world_one/shell_patch.glb`
     and heft layers `shell_patch_c2..c5.glb` with UV2/AO bake (`polish.bake()`).
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess

TOOLS_DIR = pathlib.Path(__file__).resolve().parent
SKETCH_DIR = TOOLS_DIR.parent
REPO_ROOT = SKETCH_DIR.parents[1]
BLENDER_DIR = TOOLS_DIR / "blender"

PILOT_GLB_PATH = SKETCH_DIR / "assets" / "models" / "pilot_patch_anim.glb"
SHELL_GLB_PATH = SKETCH_DIR / "assets" / "models" / "world_one" / "shell_patch.glb"
BLEND_RIG_PATH = REPO_ROOT / "artifacts" / "local" / "dress-preview" / "PPT" / "pilot_patch-rig.blend"
EVIDENCE_DIR = REPO_ROOT / "artifacts" / "local" / "alpha" / "push" / "w13" / "clips" / "patch"


def _blender_bin() -> str:
    return os.environ.get("BLENDER_BIN") or shutil.which("blender") or "blender"


def _run_blender(script: pathlib.Path, extra_args: list[str] | None = None, timeout: int = 180) -> str:
    cmd = [_blender_bin(), "--background", "--threads", "2", "--python-exit-code", "1", "-P", str(script)]
    if extra_args:
        cmd.append("--")
        cmd.extend(extra_args)
    res = subprocess.run(cmd, cwd=str(REPO_ROOT), capture_output=True, text=True, timeout=timeout, check=True)
    return res.stdout


def build_pilot_patch_glb() -> dict:
    _run_blender(BLENDER_DIR / "pilot_patch.py", ["--no-shell"])
    _run_blender(
        BLENDER_DIR / "pilot_clips.py",
        [
            "patch",
            "--base",
            str(BLEND_RIG_PATH),
            "--evidence",
            str(EVIDENCE_DIR),
            "--out",
            str(PILOT_GLB_PATH),
        ],
    )
    _run_blender(BLENDER_DIR / "verify_pilot_clips.py", ["patch"])
    return {
        "pilot_glb": str(PILOT_GLB_PATH.relative_to(REPO_ROOT)),
        "pilot_bytes": PILOT_GLB_PATH.stat().st_size,
        "clips": 18,
    }


def build_shell_patch_glb() -> dict:
    _run_blender(BLENDER_DIR / "shell_patch.py")
    layers = [SHELL_GLB_PATH.parent / f"shell_patch_c{c}.glb" for c in (2, 3, 4, 5)]
    return {
        "shell_glb": str(SHELL_GLB_PATH.relative_to(REPO_ROOT)),
        "shell_bytes": SHELL_GLB_PATH.stat().st_size,
        "heft_layers": {p.name: p.stat().st_size for p in layers},
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Build unified Patch pilot + shell + heft GLBs.")
    parser.add_argument("--with-husk", action="store_true", help="Also rebuild patch_husk_sticker.glb")
    args = parser.parse_args()

    p_stats = build_pilot_patch_glb()
    s_stats = build_shell_patch_glb()
    if args.with_husk:
        _run_blender(BLENDER_DIR / "pilot_patch.py", ["--husk-only"])
    print("Built Patch GLBs successfully:", json.dumps({**p_stats, **s_stats}))


if __name__ == "__main__":
    main()
