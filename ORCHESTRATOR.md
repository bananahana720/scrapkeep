# Scrapkeep orchestration and multi-agent operating rules

Operating rules for Scrapkeep multi-agent work. [AGENTS.md](AGENTS.md) is the top-level rule sheet; [START-HERE.md](project-guide/handoff/START-HERE.md) and [STATE.md](project-guide/handoff/STATE.md) hold the live map and state; [ARCHITECTURE-MAP.md](docs/architecture/ARCHITECTURE-MAP.md) holds the canonical architecture map; [BIBLE.md](BIBLE.md) and [adr/README.md](adr/README.md) own product and engineering direction.

Active Full-Alpha game work runs on the **[Light play lane](#light-play-lane)** flat on `main` (`rulings ep, eq`). The heavy-lane card-and-board rules below govern authorized non-sketch governance, contract, or ADR work.

## Roles and concurrency

| Role | Responsibilities | Write scope |
| --- | --- | --- |
| **Coordinator / Gate** | Runs locally on the Mac Studio (`rulings ds, eb`). Splits work into isolated units, writes self-contained briefs, dispatches writers and independent reviewers, runs gates, and integrates passing work onto `main`. | Integration checkout, canonical state/tracking records, and small review notes during integration. |
| **Writer** | Implements one bounded unit in its own isolated git worktree (`npm run worktree:deps`). Runs focused tests and `npm run sketch:fast` in the foreground to completion; opens a draft pull request or hands off its commit SHA. | Only the files listed in its brief. Never merges or stacks onto `main`. |
| **Independent reviewer** | Fresh Gemini 4 Neon session at high effort (`AGENTS.md` Rules 4 and 11). Reads the diff and acceptance criteria without the writer's reasoning. Outputs `VERDICT: PASS` or `VERDICT: FAIL`, separating blocking issues from notes, plus a model/effort/commit receipt. | Read-only. Never edits repo files or reviews its own diff. |

**Worker routing (`AGENTS.md` Rule 11 / ruling `ej`):** Claude Fable 5.2 leads design and planning (coordinator/Gate); Claude Opus 5.5 owns 3D units (meshes, park geometry, lighting, stills); Gemini 4 Neon at high effort owns code, tests, formal models, band reads, gate runs, and every independent review. GPT 6.2 Astra/Sol may assist with QA passes, concept art, and second opinions (evidence only, not admission).

## Admission and assignment

Before dispatching a unit, the coordinator verifies:

1. **Authorization and base:** Work is authorized (either under the standing light play lane on `main` or an explicit heavy-lane authorization), and the base commit is pinned (`git rev-parse HEAD`).
2. **Disjoint write sets:** Concurrent writers never share mutable files. Shared-ownership files (`flow.gd`, `game.gd`, `boss.gd`, `arena.gd`, canonical state docs) are claimed serially through the coordinator.
3. **Self-contained brief (`AGENTS.md` Rule 5):** Every brief names the base commit, branch, allowed files, exact checks, and done criteria, and instructs the writer to run all commands in the foreground to completion.

## Ownership, checkpoints and interruption

- **One unit, one writer (`AGENTS.md` Rule 2):** A writer owns its unit from start through any fix round. Sub-agents are used only for read-only work (wide search, noisy test runs, independent review).
- **Foreground completion:** Never end a turn while a shell, Godot, lint, or test command is still running in the background.
- **Retry cap:** Two fix rounds maximum per unit before escalating to the coordinator or Andrew.
- **Recovery:** If a writer stalls or is interrupted, the coordinator inspects its branch/worktree, preserves useful evidence, and either resumes or re-assigns from a clean base without reusing stale leases.

## Handoff and review

A writer handoff includes:

1. Commit SHA / branch and base commit verified.
2. Summary of changed files and behavior (plain language, no invented jargon).
3. Exact commands run in the foreground with pass/fail counts and evidence limits (automated play never establishes human feel or unmeasured hardware performance).
4. Any one-line tuning/taste assumptions Andrew can overturn.

An independent reviewer checks correctness against the brief, `AGENTS.md` rules, `LEGIBILITY.md` section 13 (for player-facing UI/copy), and test/lint coverage. A `FAIL` returns to the unit's original writer; a `PASS` with small notes may be fixed by the Gate during integration if the reviewer states no re-review is needed.

## Serial integration and completion

Only the Gate integrates passed work (`AGENTS.md` Rule 3):

1. Cherry-pick or merge the passed unit onto the integration branch in a checkout no worker uses.
2. Re-run the unit's focused tests and `npm run sketch:lint` (and `npm run check:docs` for doc changes) on the integrated head.
3. Verify the local pre-push hook (`scripts/hooks/pre-push.mjs`, `< 9 s`) passes before pushing.
4. No unit is complete until its integrated commit passes checks on the target branch.

## Sprint closure

Heavy-lane sprints (now archived in `TRACKING.md` and `docs/project/*/closure.json`) closed only after every selected card was `done`, `parked`, or `cancelled`, an independent integrated review passed on the exact tested commit, and a repeat-receipt check verified no stale or unauthorized dispatch. Active alpha work uses the tiered gate below instead of heavy-lane sprints.

## Specification contradictions

If a writer finds a contradiction between code, `BIBLE.md`, an accepted ADR, or `DECISIONS.md`:

1. Newest ruling in `project-guide/handoff/DECISIONS.md` wins for alpha product/design calls.
2. Accepted ADRs in `adr/` win for engineering architecture unless explicitly amended.
3. Unresolved contradictions or cross-cutting architecture calls stop and escalate to the coordinator (and are logged in `project-guide/handoff/OPEN-INQUIRIES.md` or `docs/architecture/PENDING-DECISIONS.md`), never silently guessed.

## Light play lane

**Authorized** for the Godot roguelite at `sketches/core-loop` (EV-0479, EV-0480, EV-0599; `rulings ep, eo, eq`).

Under ruling `ep`, Worlds 1–3 are unparked flat on `main` (`Open stage: main`, `Live board: none`), retiring legacy per-wave `stage/alpha-w<N>` stacking.

### Tiered gate (sole owner of per-PR vs promotion vs release checks)

| Tier | When it runs | Required checks |
| --- | --- | --- |
| **Per-PR / per-unit** | Every code or doc unit before integration (`AGENTS.md` Rule 4) | Focused unit/integration tests + `npm run sketch:fast -- --base main` (or `npm run check:docs` + `npm run check:project` + `npm run check:scope -- <base> HEAD --no-build` for docs-only) + 1 independent review on Gemini 4 Neon at high effort. |
| **Full sweep / promotion gate** | Before major baseline promotions or multi-unit batches | Full Godot headless suite (`npm run sketch:smoke` / `npm run sketch:gate`), `npm test`, `npm run check:docs`, `npm run check:project`, `npm run check:skills`, `npm run check:agents`, and `node scripts/known-failing.mjs --promotion` (`GATE.md`). |
| **Release / sitting gate** | Once before cutting a build for Andrew's sitting (`ruling cy, ef`) | Full release gate (`scripts/gate/tally.mjs`), `npm run sketch:world1-bands -- --sitting --head <sha>` (`READY`), RTX 4080 frame capture, packed Linux export (`core-loop.x86_64`), and `scrapkeep-verify-build`. |

Rerun any red check alone once before calling it red ([GATE.md](project-guide/handoff/GATE.md)). All Godot runs on the Mac Studio and Linux PC (`ahana`) must use an isolated scratch user-data directory ([DEVICES.md](project-guide/handoff/DEVICES.md)) and never touch Andrew's live saves.
