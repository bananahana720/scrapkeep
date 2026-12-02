---
name: scrapkeep-verify-build
description: "Verify the packed Linux build of Scrapkeep (the exported core-loop.x86_64 that Andrew installs) by cutting or naming a build, checking it is this checkout's, and playing it with real keys and clicks. Use when a change could differ between the source and the shipped pack (export settings, included files, the boot card, the launch profiles, saves, the installer) or before a build goes to Andrew; a feature in the game run from source is scrapkeep-verify-game, the release gate and promotion checks stay in scrapkeep-verify and the Gate, and browser pages are scrapkeep-verify-web."
---

# Verify the packed Linux build

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Proves the exported Linux build starts and plays outside the editor, reusing `scrapkeep-verify-game`'s driver (`B=.agents/skills/scrapkeep-verify-build/scripts/build.sh`). Never replaces the release gate, 4080 frame budget, Vulkan boss smoke, or Andrew's sitting.

## Launch & Doctor

1. **Cloud (Linux x86_64):** `GODOT_BIN=/opt/scrapkeep-toolchain/Godot_v4.7.2-stable_linux.x86_64 $B export` runs `node scripts/cloud/export-headless.mjs` (import, placeholder check, export, 2 headless boots into `artifacts/local/`; no recorded stems, Vulkan boss smoke, or tarball). (VBD-01)
2. **PC (Linux x86_64):** Point `VERIFY_BUILD_EXE=<path to core-loop.x86_64>` at a Gate-cut `npm run sketch:export` build; do not cut release packages from this skill. On macOS, Linux x86_64 execution is `verified-unreachable` (`npm run sketch:export-mac` is separate per `project-guide/handoff/DEVICES.md`).
3. **Doctor:** Run `$B doctor` before the first drive and after every export — read-only, fails unless `SCRAPKEEP_BUILD commit=` matches this checkout's HEAD.
4. **Ready:** `SCRAPKEEP_MENU_READY ms=<n> profile=<...> pilots=<open>/<all> stages=<in the run>` in game log + first step `until clickable "Settings" 120`.

## Drive & Evidence

`$B drive <steps> [<name>] [-- <flags>]` drives the shipped pack unmodified via `--self-play-script` (VBD-02). Start from [features/](features/README.md):

| Feature | Command |
| --- | --- |
| Cold launch & menus | `$B drive .agents/skills/scrapkeep-verify-game/features/steps/launch-and-menus.steps cold-launch` |
| First run | `$B drive .agents/skills/scrapkeep-verify-game/features/steps/start-a-run.steps first-run -- --no-intro` |
| Sitting launch | `$B drive .agents/skills/scrapkeep-verify-build/features/steps/sitting-profile.steps sitting -- --no-intro --profile=sitting` |

- Outputs land in `artifacts/local/verify-build/<name>/` (PNGs, step rows, log, identity, scratch saves).
- Name build path, `SCRAPKEEP_BUILD` commit, cloud vs PC, and stems; pair launch flags with a control; list files written (never touching live saves); open every PNG directly with `read_file` before claiming a pass (VBD-03). State limits (software renderer, synth audio, fixed step, no feel/frame time).
- Teardown: `$B cleanup` (`--stop <name>` stops one drive; ask Andrew before deleting old ~230 MB builds). Helpers: `$B export | latest | doctor | drive | cleanup` + `.agents/skills/scrapkeep-verify-game/scripts/drive.gd`.

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`VBD-01` onward); maintain `features/` with `/pstack:maintain-verification-skill`.
- Open captured PNGs via `read_file` (Antigravity) or `Read` (Claude Code).
