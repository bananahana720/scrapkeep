---
name: theory-of-mind
description: Build every output for the person or model that will consume it next. Assume the consumer has only the context that ships with the output. Use when authoring or reviewing code, tests, docs, player-facing prompts, diegetic cues, Sitting Kit materials, or handoffs; check selection stays in scrapkeep-verify.
---

# Theory of Mind: build for the cold consumer

Build every output for the person or model that will consume it next. Assume the consumer has only the context that ships with the output. Missing-context leakage — writing code, tests, visuals, or docs that only make sense to someone who watched the session that produced them — is a concrete defect across every boundary.

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`.

## Before-and-after questions

Ask these four questions before authoring and again before shipping:

1. **Who is this for?** (A cold player on frame one, a cold playtester holding a Sitting Kit, a cold engineer or agent opening a file months later.)
2. **When will they see this?** (Mid-fight at 90 Hz, between stages, during a blind review, or when a test fails in CI.)
3. **What context will they have, and what will they not have?** (They have the live screen, the shipped artifact, and the current repo state — never your chat log, prior diff, or superseded design.)
4. **How do I make sure what I am creating makes sense to them when they next see it?** (Carry cause, state, and invariants directly in the output itself.)

## Core principles

1. **Build for the current state of the system, not session history.** Describe what exists and how it behaves right now in crisp present tense.
2. **Put change rationale in commits and PRs; keep code, tests, and docs focused on how things work now.** Never narrate what used to be there, what was deleted, or which refactor wave moved a line inside permanent source files or living specs.
3. **Make names, invariants, layout, and errors self-explanatory.** A failure message, HUD prompt, enemy silhouette, or function name should tell a cold consumer what is true and what to do next without consulting another file.
4. **Re-read as a cold consumer and cut edit-watcher comments and tests.** Delete comments that explain removed code (`# removed old ...`, `# used to ...`) and tests that pin source hashes or diff history instead of runtime behavior.

## Scrapkeep cold-consumer checks

Apply the four principles concretely across all three Scrapkeep cold boundaries:

1. **Cold player (`sketches/core-loop/src/`, `sketches/core-loop/design-v3/LEGIBILITY.md`, `sketches/core-loop/design-v3/SIGHT-PERSONA.md`):**
   - **Inputs:** Drive every prompt, cap, and diagram from live bindings via HUD and UI glyphs under default keyboard-and-mouse, rebound keys (`KEY_Q` and `KEY_G`), and gamepad (`Glyphs.device = "pad"`), while preserving the controller radio veto (`pad_dd` stays on active; radio next stays keyboard-only) (`sketches/core-loop/tests/tom_input_rebind_pad_test.gd`).
   - **Transitions:** Give every blocked verb, zero-charge refill mode (`"empty"` vs `"clock"`), timed expiry (`"lost"`), full-hull refusal, waiting event banner, and first-meet mechanic a distinct, legible visual and audio cue matching `sketches/core-loop/design-v3/LEGIBILITY.md` section 13 (`sketches/core-loop/tests/tom_transitions_test.gd`).
   - **Enemy and ability craft:** Read every enemy attack from its silhouette, wind-up pose, and committed floor telegraph before impact; read every pilot ability and weapon state from its diegetic reticle instrument, tube rail, and cast silhouette without consulting a tooltip.
   - **Diegetic statuses and phases:** Show persistent status transformations directly on the affected body and boss or Warden phase escalations through structural shifts, posture cracks, and distinct phase cues rather than hidden timers.
   - **Worlds and neutrals:** Distinguish makers, interactive sites, and neutral world reactivity (water, wind, terrain, hazards, ambient crews) at a glance through shape, fastener language, and consistent color law.
   - **Spatial sound:** Pair every telegraphed threat, latch, fail cue, status loop, and phase break with a distinct acoustic signature localized in space so audio reinforces sight without muddying the mix.

2. **Cold playtester (`project-guide/handoff/sitting-kit/`, `docs/`):**
   - Keep `"try"` and `"where"` prompts in plain player language — zero raw flag assignments (`--flag=value`), GDScript filenames, or internal code symbols (`scripts/check-docs.mjs` `sitting-kit` guard).
   - Keep dossiers and ledgers in present-tense integrated state matching `git log --first-parent`, and keep `SITTING_SET` aligned with `ruling es` Full-Alpha defaults.

3. **Cold agent and engineer (`sketches/core-loop/tests/`, `scripts/`, `project-guide/`):**
   - **Behavioral tests (`L16`):** Assert direct behavioral invariants and planted mutants instead of source-text SHA hashes or diff-history pins (`scripts/sketch-lint.mjs` `L16` guard).
   - **No session-residue comments (`L17`):** Keep GDScript comments focused on current invariants and design intent; cut edit-watcher comments that narrate deleted or former code (`scripts/sketch-lint.mjs` `L17` guard).
   - **Present-state ledgers:** Condense multi-date diaries in `project-guide/handoff/UI-FINDINGS.tsv` into present-state invariant and guard rows, and archive superseded World-1-only sitting cards out of active `BACKLOG.md` dispatch tables (`scripts/card-runner.mjs`).

4. **Blind falsification check:** For player-facing visuals or docs, verify zero-context blind readers infer the intended actions and catch a planted bad-glyph or CLI-jargon control (`scrapkeep-visual-review`, `scrapkeep-verify-web`).

## Host adapter

- Antigravity and Claude Code: `/theory-of-mind` (linked at `.claude/skills/theory-of-mind`).
