---
trigger: glob
globs: "**/sketches/core-loop/**/*.gd, **/sketches/core-loop/**/*.tscn, **/sketches/core-loop/**/*.tres, **/sketches/core-loop/project.godot"
description: "Godot 4.7.2 core-loop gotchas and design guards."
---

# Godot Core-Loop Rules

- **Deep modules:** Put new behaviour inside the state-owning module behind a narrow caller interface ([DEEP-SWEEP.md](../../project-guide/handoff/DEEP-SWEEP.md)).
- **Player-facing UI & copy (`ruling cx`):** Prefer position, shape, colour, icon, motion, or sound over text; check [LEGIBILITY.md](../../sketches/core-loop/design-v3/LEGIBILITY.md) §13 before changing player-visible words or navigation.
- **World 1 maps & difficulty (`rulings ct, cu, cv`):** Read the matching audit in `project-guide/handoff/shared/world1/` first. Press slowed/stopped balls harder; never stop a rolling/turning ball.
- **Checks:** Qualify with focused Godot tests + `npm run sketch:fast -- --base main` (never browser tests). Run `node scripts/import-stamp.mjs import` before lab/band reads; keep saves in `artifacts/local/`.
