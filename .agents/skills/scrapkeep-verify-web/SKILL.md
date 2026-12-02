---
name: scrapkeep-verify-web
description: "Verify Scrapkeep's browser pages by serving them locally and driving them in headless Chromium: the Sitting Kit page Andrew marks his sitting on, and the two preserved browser proofs (the yard at / and the Iron Orchard at /orchard.html). Use when a change touches one of those pages or its server and you need to show it working in a browser; the Godot game is scrapkeep-verify-game, the packed build is scrapkeep-verify-build, and which checks qualify a diff stays in scrapkeep-verify."
---

# Verify a browser page in a real browser

Resolve repo root via `git rev-parse --show-toplevel`. Follow `AGENTS.md` and `project-guide/handoff/START-HERE.md`. Drives the Sitting Kit and preserved browser proofs (`/` and `/orchard.html`; never qualifies Godot) in headless Chromium (`W=.agents/skills/scrapkeep-verify-web`). Supplements `npm run verify` and `CONTRIBUTING.md` checks.

## Launch, Doctor & Teardown

1. `npm ci` once (design choice). Chromium resolves via `CHROMIUM_PATH`, `/opt/pw-browsers/chromium`, `/usr/bin/chromium`, or `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` (never run `playwright install`).
2. `$W/scripts/web.sh start` starts isolated Vite (`127.0.0.1:5199`) and Sitting Kit (`127.0.0.1:8799`, `--verdicts` pointed at a scratch file so Andrew's verdicts are untouched; override ports with `VERIFY_WEB_VITE_PORT` / `VERIFY_WEB_KIT_PORT`). (VWB-01)
3. `$W/scripts/web.sh doctor` (read-only) verifies PID-owned servers, `/api/build` commit match, and Chromium.
4. `$W/scripts/web.sh stop` stops only PID-owned servers and removes the scratch verdicts file (evidence stays).

## Drive & Evidence

Start from [features/](features/README.md) and drive with element IDs/data attributes (`#gate`, `#pips button`, `.vbtn[data-v="notyet"]`, `button[data-choice="veto"]`, `#start`, `#help`), never coordinates:

| Page | Command |
| --- | --- |
| Sitting Kit | `node .agents/skills/scrapkeep-verify-web/features/drive/sitting-kit.mjs [<name>]` |
| The yard | `node .agents/skills/scrapkeep-verify-web/features/drive/yard.mjs [<name>]` |
| The Iron Orchard | `node .agents/skills/scrapkeep-verify-web/features/drive/orchard.mjs [<name>]` |

- Outputs land in `artifacts/local/verify-web/<name>/` (PNGs, rows, `identity.txt`; helper lib at `.agents/skills/scrapkeep-verify-web/features/drive/lib.mjs`).
- Distinguish user clicks from `?qa` panels; verify server-written files for Sitting Kit; open every PNG directly with `read_file` before claiming a pass (VWB-02). State limits (headless software Chromium, 1440x900, no audio/feel/fps).

## Lessons & host adapter

- [references/lessons.md](references/lessons.md) (`VWB-01` onward); maintain `features/` with `/pstack:maintain-verification-skill`.
- Open PNGs via `read_file` (Antigravity; optionally pair `browser` subagent) or `Read` (Claude Code).
