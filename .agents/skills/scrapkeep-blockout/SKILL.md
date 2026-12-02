---
name: scrapkeep-blockout
description: "Build Scrapkeep blockout pieces and landmark heroes as mojulo recipes, export them as glb for Godot and Blender, prove them with the ball in headless Godot, and run mojulo in a cloud session. Use for mojulo greybox, blockout, hero landmark, detail-pass or cloud mojulo setup work; mojulo's own vocabulary stays in the mojulo:mojulo plugin skill, which checks qualify a change stay in scrapkeep-verify, and admission in scrapkeep-task."
---

# Build blockout with mojulo

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Mojulo (`mojulo@3.0.0`) is the go-forward base for map/gameplay blockout (BLK-01). Read [references/gotchas.md](references/gotchas.md) before the first call and [references/cloud-setup.md](references/cloud-setup.md) in cloud boxes.

## 1. Setup

1. Node 22.14+. Run `npx -y mojulo@3.0.0 orient` once; cloud boxes use CLI only (BLK-02).
2. Drive via `npx -y mojulo@3.0.0 call <tool> --json @<absolute args file>` (always absolute path, BLK-03) and set `MOJULO_MCP_TOOL_TIMEOUT_MS=600000` for exports (BLK-04).
3. Read vocab before authoring (`call get_solid_vocab --json '{"id":"workbench"}'` / `code` / `scad`, or `get_view_vocab` for `terrain`). Keep work under `artifacts/` at `nice -n 10`; isolate GPU captures per `project-guide/handoff/DEVICES.md` (design choice).

## 2. Input & layers (cm, z up, floor z = 0)

| Need | Kind | Notes |
| --- | --- | --- |
| Pocket, ramp, bowl, arena | `workbench` (`fields`, `exact: true`) | Sharp booleans; `blend`/`displace`/`round` refused (BLK-05) |
| Hero with repeated parts | `code` (JS returning workbench spec) | Seeded `Math.random`, <= 64 KB, split into sections (BLK-06) |
| Machined part with holes | `scad` (OpenSCAD) | Precise, slow at high `$fn` (BLK-07) |
| Wide landscape | `compose_world` (`base: 'terrain'`) | Mood/layout only; skip `plants` for game use (BLK-08) |

One-shot first, then <= 3 revisions keeping each still (BLK-09). Budget < 50k tris (pocket) / < 300k (hero). Shape detail in mojulo, surface look in Blender bake, moving effects in Godot (BLK-10).

## 3. Export & ball proof

1. Export with `export_model { ref, format: 'glb', lit: true }` (BLK-11) and decode `COLOR_0` with gamma 2.2 in Blender/Godot (BLK-12).
2. Hash geometry only via `artifacts/mojulo-lab/inputs/geomhash.py` (BLK-13). Never ship mojulo's Godot pack or treat its traversal audit as a gate (BLK-14).
3. Copy `artifacts/mojulo-lab/inputs/ball_proof.gd` + `project.godot` next to the glb and run `godot --headless --path <dir> --script res://ball_proof.gd -- <spec file>` (`--path` required, BLK-15).
4. Ball spec: radius 0.92 m, gravity 26 m/s², damping 0, speeds 14 / 26.6 / 37 m/s (BLK-16). Pair every pass run with a failing control (BLK-17). Record import ms, nodes, tris, and verdicts.
5. Render board-camera + top-down CPU Cycles stills (`artifacts/mojulo-lab/local/C/hero_stills.py` template; JPEG < 500 KB, keep > 50 MB glbs out of git) and inspect stills directly with `read_file` (design choice).

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`BLK-01` onward).
- Antigravity (`/scrapkeep-blockout`): use `blender_blender` MCP + headless Godot; inspect stills with `read_file`. Claude Code: `/scrapkeep-blockout`.
