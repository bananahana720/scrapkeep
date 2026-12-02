---
name: scrapkeep-dev-console
description: "Run Scrapkeep's developer console and agent CLI lever (`scripts/dev-console.mjs`, `npm run dev:console`, and `sketches/core-loop/src/dev/`) for headless state probes, combat/boss checks, warm multi-turn sessions, and silent offscreen visual sheets. Use when inspecting live game state, spawning encounters, comparing look/camera/quality renders, or running fast deterministic dev scenarios; real-input player-path proofs stay in scrapkeep-verify-game, packed Linux builds stay in scrapkeep-verify-build, and release/wave gate selection stays in scrapkeep-verify."
---

# Run Scrapkeep Dev Console & Agent CLI Lever

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Owns `scripts/dev-console.mjs` (`npm run dev:console`) and `sketches/core-loop/src/dev/`. Real-input proofs stay in `scrapkeep-verify-game`, packed builds in `scrapkeep-verify-build`, visual QA in `scrapkeep-visual-review`, and gate selection in `scrapkeep-verify`.

## Procedure

1. Use headless default (`npm run dev:console -- run ...` or `recipe smoke|combat-probe|boss-retry-probe`) for logic/state/combat/boss checks; add `--drawn` only when pixels or render counters are needed. (DEV-03)
2. Use `run "<commands>" --json` (or `@file.dev`) for 1-step checks; use `serve` / `send` / `status` / `stop` warm File-Mailbox sessions for 3+ sequential turns against the same live state. (DEV-01)
3. Isolate saves under `artifacts/local/` and keep audio silent (`--audio-driver Dummy`, plus `SDL_AUDIODRIVER=dummy` on Linux). Never pass `--windowed` unless asked; keep macOS Metal offscreen flags (`--embedded --rendering-driver metal --debug --skip-breakpoints --ignore-error-breaks`) and Linux `gamescope --backend headless` or `xvfb-run`. (DEV-02, DEV-03)
4. After `run 1` in non-`test_mode` launches, dismiss Moss's start card with `pick 1` before `tick <n>` or active-combat assertions; use `freeze` + `tick <n>` instead of zeroing `Engine.time_scale`. (DEV-04, DEV-05)
5. Dev-console outputs are never player-input proof or human-feel sign-off: compare visuals with `npm run dev:console -- diff <a.png> <b.png> --json` and inspect every PNG directly via `read_file`. (design choice)

## References & host adapter

- [references/commands.md](references/commands.md), [references/recipes.md](references/recipes.md), [references/lessons.md](references/lessons.md) (`DEV-01` onward).
- Run `npm run dev:console` in the foreground; inspect PNGs via `read_file` (Antigravity) or `Read` (Claude Code).
