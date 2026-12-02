# Scrapkeep project instructions

Scrapkeep is a Godot 4.7.2 roguelite at `sketches/core-loop` (Worlds 1–3 live on flat `main` toward Andrew's consolidated Full-Alpha sitting; `rulings ep, es`). One local Mac Studio session is the coordinator and Gate (`rulings ds, eb`).

## Read first

1. [START-HERE.md](project-guide/handoff/START-HERE.md) — routing table (who owns what, where to read/write).
2. [STATE.md](project-guide/handoff/STATE.md) — live baseline (`Open stage: main`, `Live board: none`) and carried reds.
3. Your brief, named sources, and cited rows of [DECISIONS.md](project-guide/handoff/DECISIONS.md) (newest ruling wins). Check [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md) before asking Andrew a tracked question.

## Core rules

- **Finish every to-do** (`ruling dn`). Before ending, list each requested task as done (commit/PR/file), handed off (to whom), or not done, and finish what remains.
- **One unit, one writer** (`ruling by`). Carry a unit from claim through fix rounds in an isolated worktree (`npm run worktree:deps`). Use subagents only for read-only lookup, noisy runs, or independent review.
- **Only the Gate integrates** (`rulings ds, eb`). Writers commit on isolated branches and report branch + head SHA; the Gate integrates onto `main` and runs promotion/release gates ([ORCHESTRATOR.md](ORCHESTRATOR.md#light-play-lane)).
- **Qualification & independent review.** Every unit gets focused tests, `npm run sketch:fast -- --base main`, and one fresh Gemini 4 Neon `high` review given only the diff, acceptance criteria, and receipts (never the writer's reasoning). Rerun a red check alone before calling it red ([GATE.md](project-guide/handoff/GATE.md)).
- **Self-contained communication** (`ruling cz`). Lead with the verdict or change in plain words, citing repo paths, commits, or PRs — never unshared local paths alone ([COMMS.md](project-guide/handoff/COMMS.md)).
- **One home for every fact** (`ruling bz`). Update existing docs and indexes in place; keep repo-wide rules here or in linked pages, never only in session memory.
- **Worker routing** (`ruling ej`). Claude Fable 5.2 leads design/planning/Gate; Claude Opus 5.5 owns 3D/UI units; Gemini 4 Neon (`high`) owns code, tests, formal models, band reads, gate runs, records, and every independent review. GPT 6.2 Astra/Sol may assist as non-admitting evidence (`rulings ec, ee`). Never substitute older models (`claude-opus-4-6`). Report actual model/effort from runtime metadata; `.agents/agents/` and `.claude/agents/` are fallback pins only.
- **Evidence & visual checks.** Save scratch evidence in `artifacts/local/`; preserve historical evidence and owner changes. For visual work, pass reference screenshots or short recordings and inspect rendered outputs directly before claiming a pass. Automated play never establishes human feel or unmeasured hardware support.
- **Session handoffs.** Avoid mid-task compaction: write a short phase handoff under `artifacts/local/` between phases, or fork a fresh session when a second track branches off.

## Approvals

- **Standing approval (act, then report):** read-only/idempotent retries, commits/pushes/draft PRs on your own branch, edits to `src/`, `assets/`, `tools/`, `registry.d`, tests, and docs, Gate integration on `main`/`cand/*`/`scratch/*`, and in-ruling tuning calls logged as one-line assumptions.
- **Require Andrew's go-ahead first:** deleting tracked files or branches (log candidates in [PENDING-DECISIONS.md](docs/architecture/PENDING-DECISIONS.md)), force-pushing/rewriting history, editing `sketches/core-loop/package.json`, dependency/engine upgrades, paid services, deployments, anything outside this repo, or `~/.local/share/godot/app_userdata/core-loop` (live saves).

## Codebase gotchas

- **Warm-batched Godot tests** (`sketches/core-loop/tools/test_batch_driver.gd`) share one process: reset new static/global state in `_reset()` (or mark solo) and pass `npm run sketch:fast -- --shuffle`. Node tests must clean temp dirs in `finally` and pass `node scripts/ci/node-tests.mjs --shuffle`.
- **Stamping & user data:** Run `node scripts/import-stamp.mjs import` before lab/band reads (never copy `.godot` across worktrees). Always isolate Godot saves in a scratch user-data dir; never compare Mac Studio and Linux `ahana` readings directly ([DEVICES.md](project-guide/handoff/DEVICES.md)).
- **Pre-push hook & foreground commands:** Run all shell/Godot/test/lint commands in the foreground to completion before ending a turn. Local clones enforce `< 9 s` pre-push checks via [scripts/hooks/pre-push](scripts/hooks/pre-push) (`npm run hooks:install`).
- **Domain rules & skills:** Godot, browser-proof, and visual/tone rules auto-load from `.agents/rules/`; workflows live in `.agents/skills/` (symlinked to `.claude/skills/`, validated by `npm run check:skills` and `npm run check:agents`). Commands: [CONTRIBUTING.md](CONTRIBUTING.md).
