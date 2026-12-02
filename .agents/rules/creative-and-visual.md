---
trigger: model_decision
description: "Apply when creating, reviewing, or auditing Scrapkeep art, 3D assets, UI screens, player's-eye films, VFX, audio, or tone."
---

# Creative, Visual & Tone Rules

- **Story, tone & sight first:** Read [STORY-MAP.md](../../sketches/core-loop/design-v3/STORY-MAP.md), [TONE-BIBLE.md](../../project-guide/handoff/shared/tone/TONE-BIBLE.md), [ART-MISTAKES.md](../../project-guide/handoff/ART-MISTAKES.md), and [SIGHT-PERSONA.md](../../sketches/core-loop/design-v3/SIGHT-PERSONA.md) before authoring or judging visual/creative work.
- **Visual references & direct inspection:** Pass reference screenshots or short screen recordings for visual work, and inspect every rendered PNG/JPG directly with `read_file` before claiming a pass. Use `scrapkeep-visual-review` for UI legibility audits (`LEGIBILITY.md` §13), blind `eye.mjs` film reads, and Gemini reference sheets (1.84 m scale ball in every orthographic panel).
- **Blockout geometry:** Use `scrapkeep-blockout` for mojulo recipes, glb exports, and ball proofs; use `blender_blender` MCP for viewport inspection and Cycles stills.
