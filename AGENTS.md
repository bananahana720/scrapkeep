# Scrapkeep project instructions

Scrapkeep is a Godot roguelite at `sketches/core-loop` with three worlds. The goal is a finished-feeling Linux alpha. Under ruling `ep`, Worlds 1–3 are unparked in the unified pre-alpha baseline on `main`; under ruling `es`, Andrew skips separate World 1 human playtesting and plays one consolidated **Full-Alpha sitting** across Worlds 1–3, with no wave asking him to play. One local session on the Mac Studio coordinates the work and is the Gate (`rulings ds, eb`): it talks to Andrew in its own chat, plans the work, and builds each unit itself or through a worker in a separate worktree. Rule 11 names the workers.

## Read first, in this order

1. [START-HERE.md](project-guide/handoff/START-HERE.md): who owns what, and where to go for each kind of work.
2. [STATE.md](project-guide/handoff/STATE.md): the open stage (`main`) and live baseline. Under ruling `ep`, work runs flat on `main` (`Open stage: main`, `Live board: none`), retiring legacy per-wave `stage/alpha-w<N>` stacking.
3. Your brief, the exact sources it names, and the rows of [DECISIONS.md](project-guide/handoff/DECISIONS.md) it cites. The newest ruling wins. Check [OPEN-INQUIRIES.md](project-guide/handoff/OPEN-INQUIRIES.md) before asking Andrew a question that is already tracked or ruled.

Read the rest only when the task needs it: [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md) for subsystem ownership, [ROADMAP.md](project-guide/handoff/ROADMAP.md) for what is left, [CONTRIBUTING.md](CONTRIBUTING.md) for commands, [ORCHESTRATOR.md](ORCHESTRATOR.md) for the gate, and the relevant section of [LESSONS.md](project-guide/handoff/LESSONS.md).

## Rules, most important first

1. **Finish every to-do** (`ruling dn`, Andrew, 14 Nov 2026). Keep going until every task is done, including tasks Andrew or the coordinator add later. Before saying "done" or going idle, re-read the original ask and list each task as done (with its commit/PR or file), handed off (to whom), or not done. Finish what is not done. A PC session waits on a background job for at most ~45 minutes, then takes a short turn ([DEVICES.md](project-guide/handoff/DEVICES.md)).
2. **One unit, one writer** (`ruling by`). A writer owns its changes, runs its own checks, and carries its unit from claim through any fix round. Start a sub-agent only for read-only work that returns a short finding (wide search, research, a noisy run, or independent review of the finished diff). Work too big for one unit goes to the coordinator to split.
3. **Only the Gate integrates** (`ruling ds`, 15 Nov 2026; `ruling eb`, 16 Nov 2026). One local session on the Mac Studio is the coordinator and Gate. It alone integrates passed units onto `main`, runs promotion/release gates, and coordinates PC runs. Writers work in isolated worktrees and report their branch/commit SHA back to the Gate.
4. **Every unit gets focused tests, `npm run sketch:fast -- --base main` and one independent review.** The reviewer is a fresh Gemini 4 Neon session at high effort (Rule 11) that gets the diff and acceptance criteria, not the writer's reasoning; no session reviews its own diff. The promotion gate runs once per promotion and the release gate once per sitting cut ([ORCHESTRATOR.md](ORCHESTRATOR.md#light-play-lane)). Rerun a red check alone before calling it red ([GATE.md](project-guide/handoff/GATE.md)).
5. **Write for a reader with no context** (`ruling cz`). Every report, receipt, brief, and hand-off stands on its own, leads with what changed or what the reader must do, and uses plain words with no invented jargon. Name a branch, commit SHA, pull request, or repo file — never an unshared local path alone ([COMMS.md](project-guide/handoff/COMMS.md)).
6. **One home for every fact** (`ruling bz`). Update the page that exists before making a new one, link instead of repeating, and add anything new to the index in the same turn. Any rule or procedure that binds every session lives in this file or a page it links, never only in one session's private memory (Andrew, 21 Nov 2026).
7. **Deep modules, simple interfaces** (Andrew, 9 Nov 2026). Put new behaviour inside the module that owns the state and give callers one narrow call, never a reach into private members. Do not widen an interface to save a few lines ([DEEP-SWEEP.md](project-guide/handoff/DEEP-SWEEP.md)).
8. **No slop in anything the player meets** (`ruling cx`). Before a word goes on a screen, ask whether position, shape, colour, an icon, motion, or sound should carry the fact instead. No eyebrow labels, no heading that restates the screen, no label that restates its value, one name for one thing, no filler. Keep the game's voice. Write and review player-visible UI against [LEGIBILITY.md](sketches/core-loop/design-v3/LEGIBILITY.md) section 13.
9. **World 1 design directions** (`rulings ct, cu, cv`). Every map is held to the ten-point map standard. Difficulty is tuned harder, never easier: hardness presses a ball that slows or stops, and never stops a ball that keeps rolling and turning. A world plays as one ride with no hard cut between stages. Read the relevant audit in `project-guide/handoff/shared/world1/` before changing a map, difficulty, or hand-over.
10. **Read the story and tone first for creative work:** [STORY-MAP.md](sketches/core-loop/design-v3/STORY-MAP.md) and [TONE-BIBLE.md](project-guide/handoff/shared/tone/TONE-BIBLE.md) before design, art, or sound.
11. **Workers by kind of work** (`ruling ej`, Andrew, 21 Nov 2026). Claude Fable 5.2 leads design and planning (coordinator/Gate, splitting work, writing briefs). Claude Opus 5.5 owns 3D units (meshes, map/park geometry, placement, blockout, lighting, and proof stills). Gemini 4 Neon owns everything else: game code, tests, formal models, band reads, gate runs, re-pins, records, and every independent review (3D units included). All three run at high effort and nothing runs above it. Pick the worker by what the unit mostly is; a unit in flight keeps its writer for its fix round (Rule 2). GPT 6.2 Astra and Sol may assist with promise cards, QA passes, concept art, model drafts, and second review opinions (`rulings ec, ee`; evidence only, not admission). Never substitute an older model version (`claude-opus-4-6`). Definitions in `.agents/agents` and `.claude/agents` are fallback pins when a named worker cannot run. Name the actual model and effort in the receipt; a substitution blocks only a review or gate verdict that ran on a different model than this rule names.
12. **Evidence.** Save disposable evidence under `artifacts/local/`; preserve historical evidence and owner changes. Report the checked commit and method. Automated play never establishes human feel or unmeasured physical hardware support.
13. **Use locked dependencies and free local tools.** The go-ahead list below covers what changes what Andrew pays for or ships.

## Steps that need no approval

Act, then report (Andrew's standing approval):

- Retry safe read-only or idempotent commands on transient failure/timeout: reads, searches, `git fetch`, pushes to your own branch, tests, `npm run sketch:fast`, gate shards, bot runs, band sweeps, Godot imports and builds.
- Commit, push, and open draft pull requests on your own branch; edit `src/`, `assets/`, `tools/`, `registry.d`, tests, and docs there.
- The Gate integrates passed units onto `main` and manages `cand/*` and `scratch/*` branches.
- Decide game mechanics and tuning taste within the rulings, recording each call as a one-line assumption Andrew can overturn.
- Update hand-offs, indexes, and repo documentation in place.

**Get Andrew's go-ahead first for:** deleting files or branches (log deletion candidates in [PENDING-DECISIONS.md](docs/architecture/PENDING-DECISIONS.md)), force-pushing or rewriting history, editing `sketches/core-loop/package.json`, upgrading dependencies, engine migrations, paid services, deployments, anything outside the repo, and anything in `~/.local/share/godot/app_userdata/core-loop` (his live saves/settings). A housekeeping task is not that go-ahead.

## Running workers and machines

- **Starting a worker:** The Gate dispatches each writer in its own worktree (`npm run worktree:deps`). Every brief stands on its own (Rule 5), pins the base commit (`git rev-parse HEAD` checked before first write), names allowed files and checks, and requires all shell/Godot/test/lint commands to run in the **foreground to completion** before ending a turn.
- **Reviews:** A reviewer reads the diff with read-only git, leads with `VERDICT: PASS` or `VERDICT: FAIL`, separates blocking issues from notes, states whether a small Gate fix needs re-review, and ends with a receipt (model, effort, commits checked, method, limits).
- **Integration:** The Gate merges/cherry-picks passed units in a checkout no worker uses, re-runs focused tests and `npm run sketch:lint`, and passes the `< 9 s` pre-push hook before pushing.
- **Machines:** The Mac Studio is the Gate machine (`ruling eb`, agents-only); the Linux PC (`ahana`) runs GPU readings, Linux builds, and shards. Godot on either machine uses a scratch user-data folder only, and Mac readings are never compared directly with Linux readings ([DEVICES.md](project-guide/handoff/DEVICES.md)).

## Reference

- **Skills:** `.agents/skills/` (linked into `.claude/skills`, checked by `npm run check:skills`): `scrapkeep-verify`, `scrapkeep-verify-game`, `scrapkeep-verify-build`, `scrapkeep-verify-web`, `scrapkeep-verify-formal`, `scrapkeep-blockout`, `scrapkeep-visual-review`, `scrapkeep-gemini-workflows`, `scrapkeep-task`, `plan-session`, and `reactive-model-loop`. Antigravity/Gemini sessions start at [GEMINI.md](GEMINI.md).
- **Game work** rides the light play lane ([ORCHESTRATOR.md](ORCHESTRATOR.md#light-play-lane)). Documentation/config work uses scoped structure, link, and behaviour checks (`npm run check:scope -- <base> HEAD --no-build`).
- **Heavy lane (archived for active game work):** `BIBLE.md` and accepted `adr/` records own product/engineering direction; `BACKLOG.md` owns tasks; `TRACKING.md` holds archived heavy-lane records.
- **Preserved browser proofs:** `/` and `/orchard.html` are preserved proofs, separate from the native Godot game (`npm run verify` when touched). Damage and telegraphs share committed geometry.
- **Shared-process test cleanup & pre-push hook:** Warm-batched Godot tests (`sketches/core-loop/tools/test_batch_driver.gd`) share one process; reset new static/global state in `_reset()` (or mark solo) and pass `npm run sketch:fast -- --shuffle`. Node tests clean up temp dirs in `finally` and pass `node scripts/ci/node-tests.mjs --shuffle`. Local clones enforce `< 9 s` pre-push checks via [scripts/hooks/pre-push](scripts/hooks/pre-push) (`npm run hooks:install`).
- A project note creates no reminder, scheduled work, or persistent memory.
