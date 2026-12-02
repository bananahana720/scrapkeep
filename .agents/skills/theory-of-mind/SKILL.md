---
name: theory-of-mind
description: Verify cold-consumer self-containment across Scrapkeep UI, playtester docs, and test/agent hygiene. Use when adding or reviewing player prompts, Sitting Kit prompts, status transitions, tests, or handoff docs; check selection stays in scrapkeep-verify.
---

# Prevent missing-context leakage (Theory of Mind)

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Treat missing-context leakage — assuming a consumer holds context from another file, commit history, or session — as a concrete bug across all three cold boundaries (design choice).

## Procedure

1. **Cold player (`sketches/core-loop/src/`):**
   - Drive every prompt, cap, and diagram from live bindings via HUD/UI glyphs under default KB/M, rebound keys (`KEY_Q` / `KEY_G`), and gamepad (`Glyphs.device = "pad"`) while preserving the 18 Oct controller radio veto (`pad_dd` stays on active; radio next stays keyboard-only) (`sketches/core-loop/tests/tom_input_rebind_pad_test.gd`, design choice).
   - Give every blocked verb, zero-charge refill mode (`"empty"` vs `"clock"`), timed expiry (`"lost"`), full-hull refusal, waiting event banner, and first-meet mechanic a distinct legible visual/audio cue matching `sketches/core-loop/design-v3/LEGIBILITY.md` section 13 (`sketches/core-loop/tests/tom_transitions_test.gd`, design choice).
2. **Cold playtester (`project-guide/handoff/sitting-kit/`, `docs/`):**
   - Keep `"try"` and `"where"` prompts in player language — zero raw flag assignments (`--flag=value`), GDScript filenames, or internal code symbols (`scripts/check-docs.mjs` `sitting-kit` guard).
   - Keep dossiers and ledgers in present-tense integrated state matching `git log --first-parent` and keep `SITTING_SET` aligned with `ruling es` Full-Alpha defaults.
3. **Cold agent / test (`sketches/core-loop/tests/`, `scripts/`, `project-guide/`):**
   - Assert direct behavioral invariants + planted mutants instead of source-text SHA hashes or diff-history pins (`scripts/sketch-lint.mjs` `L16` guard).
   - Condense multi-date diaries in `project-guide/handoff/UI-FINDINGS.tsv` into present-state invariant + guard rows, and archive superseded World-1-only sitting cards out of active `BACKLOG.md` dispatch tables (`scripts/card-runner.mjs`).
4. **Blind falsification check:** For player-facing visuals or docs, verify zero-context blind readers infer the intended actions and catch a planted bad-glyph or CLI-jargon control (`scrapkeep-visual-review`, `scrapkeep-verify-web`).

## Host adapter

- Antigravity / Claude Code: `/theory-of-mind` (linked at `.claude/skills/theory-of-mind`).
