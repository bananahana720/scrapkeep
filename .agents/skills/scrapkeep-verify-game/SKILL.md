---
name: scrapkeep-verify-game
description: "Verify a Scrapkeep game feature by launching the Godot game from source and playing it with real keys and clicks, with pictures, step rows and the save files as proof. Use when a change touches something a player sees or presses (menus, pilot select, a run, pause, settings, saves) and you need to show it working in the running game; which checks qualify a diff stays in scrapkeep-verify, the packed Linux build in scrapkeep-verify-build, and the browser pages in scrapkeep-verify-web."
---

# Verify a game feature in the running game

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Drives `sketches/core-loop` from source with real keys/clicks (`S=.agents/skills/scrapkeep-verify-game/scripts`). Not a feel verdict or 4080 frame-time reading.

## Launch & Doctor

1. Godot 4.7.2 resolution: `GODOT_BIN`, `godot` on `PATH`, `~/Applications/Godot_4.7.2.app/Contents/MacOS/Godot` (macOS), or `$HOME/.local/share/godot/4.7.2/Godot_v4.7.2-stable_linux.x86_64` / `/opt/scrapkeep-toolchain/` (Linux, `tools/cloud/setup.sh`). (design choice)
2. Import once per checkout / after asset edits: `node scripts/import-stamp.mjs import` (up to 3 retries until exit 0 with no `SCRIPT ERROR`, `scripts/sketch-smoke.mjs` `importWithRetry`). (VGM-01)
3. Run `$S/doctor.sh` first (read-only: checks Godot, import, display, and `McpBridge` left in `project.godot`).
4. Drive: `$S/drive.sh [--offscreen] <steps> [<name>] [-- <flags>]` (`1280x720`, 30 fixed fps; Linux `xvfb-run` + `opengl3`, macOS Metal offscreen with isolated `HOME` under `artifacts/local/`). (VGM-02, VGM-06)
5. Ready: `SCRAPKEEP_MENU_READY` in `<evidence>/game.log` + `until clickable "Settings" 120` + `until read get_node_or_null("/root/Boot") == null 30`. (VGM-03) Flags after `--`: `--no-intro`, `--table=park|alpha|slice|default`, `--profile=sitting`, `--dev`.

## Drive & Evidence

Step files (`scripts/drive.gd`) load through `--self-play-script` so input runs through Godot's real input path (VGM-04). Start from [features/](features/README.md) and `features/steps/`.

| Step | Use |
| --- | --- |
| `key SPACE`, `key 1`, `down W`/`up W`, `tap_until E no_text "FIRST SHIFT" 90` | Key inputs |
| `click "Settings"`, `until clickable "Continue" 10` | Button clicks (fails if covered or mouse captured) |
| `until state class_select 30`, `until play 60`, `until text "Rig your kit" 60` | State waits (prefer over bare `wait`) |
| `shot <name>`, `ui`, `read <expr>` | Screenshot, visible UI dump, live ground-truth read |

- Outputs land in `artifacts/local/verify-game/<name>/` (`NN-<name>.png`, `steps.ndjson`, `NN-ui.txt`, `game.log`, `identity.txt`, `files-written.txt`, saves).
- Capture before/after shots, inspect `files-written.txt`, open every PNG directly with `read_file` before claiming a pass (VGM-05), and state renderer/audio limits (dummy audio, fixed step, synth if Oggs absent, software/offscreen renderer).
- Cleanup: `$S/cleanup.sh [--stop <name>] [<shared dir>]` (never kill Godot by name).

## Helpers

| Script | Role / exit codes |
| --- | --- |
| `$S/doctor.sh [--offscreen]` | Read-only preflight (`0` ok, `1` missing Godot/import/display or `McpBridge`) |
| `$S/drive.sh [--offscreen] <steps> [<name>] [-- <flags>]` | Real-input drive (`0` pass, `1` fail, `2` args, `3` quit, `124`/`137` timeout, `143` stopped; `VERIFY_GAME_HOME` shares saves) |
| `$S/bot-run.sh [--offscreen] <name> [-- <flags>]` | Offscreen bot film & saves (`0` goal, `1` early end, `3` stall) |
| `$S/cleanup.sh` / `scripts/drive.gd` | Safe teardown / step driver reference |

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`VGM-01` onward); maintain `features/` with `/pstack:maintain-verification-skill`.
- Open PNGs via `read_file` (Antigravity) or `Read` (Claude Code); always `stop_project` if using `godot_godot` MCP.
