---
trigger: glob
globs: "sketches/core-loop/**"
description: "Godot 4.7.2 core-loop domain guardrails."
---

# Godot Core-Loop Guardrails

- **Momentum & camera:** Press slowed/stopped balls harder; never stop or hijack a rolling/turning ball or clamp player camera aim.
- **Ball position:** Read via `PlayerBall.shown_position()`; place via `reset_to()` (node stays at origin).
- **Deep modules & data rows:** Keep state behind narrow public methods (no cross-module `_` reach-ins or upward imports). Add stage/world/pilot rules as data-row fields (`park_defs.gd`, `alpha_defs.gd`, `shift_board.gd`), never `if map_id ==` switches.
- **UI & legibility:** Marks, shape, colour, motion, and sound outrank words; pair colour with shape; use spatial hysteresis on edge/proximity cues; keep captions `>= WordBudget.CAPTION_MIN_PX` (15 px) in plain player language.
- **Determinism & saves:** Keep save JSON backwards-compatible with missing keys; reset static/global state for warm-batched `--shuffle` runs; test clocks at `60/90/120 Hz`; sort same-tick Jolt contacts deterministically.
- **Checks:** Qualify with focused Godot tests + `npm run sketch:fast -- --base main --shuffle` (never browser tests). Stamp via `node scripts/import-stamp.mjs import` and isolate saves under `artifacts/local/`.
