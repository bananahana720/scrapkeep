---
name: scrapkeep-visual-review
description: "Review Scrapkeep screenshots, UI audits, player's-eye films, 3D renders, and art reference turnarounds with Gemini multimodal vision, Antigravity image generation, and Blender or Godot MCP tools. Use for visual QA, LEGIBILITY section 13 UI audits, blind player's-eye film reads, and generating Gemini art reference sheets; driving the game from step files stays in scrapkeep-verify-game, mojulo geometry recipes stay in scrapkeep-blockout, and check selection stays in scrapkeep-verify."
---

# Review Scrapkeep Visuals with Gemini & MCP

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Owns multimodal screenshot/UI/film/3D review and Gemini art reference sheets; step-file driving stays in `scrapkeep-verify-game`, mojulo blockouts in `scrapkeep-blockout`, and check selection in `scrapkeep-verify`.

## Procedure

1. Read `sketches/core-loop/design-v3/STORY-MAP.md` and `project-guide/handoff/shared/tone/TONE-BIBLE.md` before any creative judgement, and attach reference screenshots or short recordings when comparing against a target look. (design choice)
2. Inspect every rendered PNG/JPG directly via `read_file` before finishing; never infer a visual pass from logs or exit codes alone. (SVR-01)
3. For HUD, cards, tips, menus, or prompts, run `npm run sketch:ui-audit` (when Godot is present) and audit against `sketches/core-loop/design-v3/LEGIBILITY.md` §13 (`ruling cx`), `sketches/core-loop/design-v3/SIGHT-PERSONA.md`, and `project-guide/handoff/ART-MISTAKES.md`; log new defects in `project-guide/handoff/UI-FINDINGS.tsv` and add a mechanical guard in the same PR on a second hit in any class. (SVR-02)
4. For `scripts/redteam/eye.mjs` films, run `scripts/eye_read_workflow.py` via `run_workflow` so the cold Reader sees only `<eye_dir>/reader/` frames and `<eye_dir>/reader/BRIEF.md` (blind to `film.ndjson` and `<eye_dir>/judge/`), then a separate Judge compares against `<eye_dir>/judge/SHEET.md`. (SVR-03)
5. For multi-angle art turnarounds, follow [references/refsheets-gemini.md](references/refsheets-gemini.md) (`tools/refsheets/split.py` + `image-generator` or `gemini-api-cli`, keeping the 1.84 m scale ball in every orthographic panel). (SVR-04)
6. For live scene checks, use `blender_blender` (`render_viewport_to_path`, `get_objects_summary`) or `godot_godot` (`take_screenshot`, `get_ui_elements`, and `stop_project` before committing). (design choice)

## Lessons and updates

[references/lessons.md](references/lessons.md) holds SVR-01 onward (`established`, `provisional`, `retracted`).

## Host adapter

- Antigravity: `/scrapkeep-visual-review` (multimodal `read_file`, `run_workflow`, `image-generator`, `blender_blender`, `godot_godot`).
- Claude Code: `/scrapkeep-visual-review` (`Read` on images, `scripts/redteam/eye.mjs` directly).
