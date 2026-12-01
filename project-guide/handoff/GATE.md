# Promotion and release gate recipe

Step-by-step execution guide for Scrapkeep's tiered verification gates. [ORCHESTRATOR.md](../../ORCHESTRATOR.md) owns the gate policy; [STATE.md](STATE.md) names the current baseline and comparison receipts; [DEVICES.md](DEVICES.md) documents Mac Studio and Linux `ahana` environment setup.

## 1. Tiered gate cadence (`rulings cy, dv–dz, ef, eo, ep`)

1. **Per-unit / PR fast lane (`AGENTS.md` Rule 4):** Focused unit tests + `npm run sketch:fast -- --base <base>` + `npm run sketch:lint` + `npm run check:docs` (when docs/skills/ledgers change) + one independent fresh Gemini 4 Neon `high` review (`VERDICT: PASS`). Local pre-push (`scripts/hooks/pre-push.mjs`) enforces `< 9 s` lint/doc/ledger checks.
2. **Fast dev-wave promotion (`ruling eo`):** Focused tests, `npm run sketch:fast -- --shuffle` (0 untracked reds), `npm run sketch:lint`, `npm run check:docs`, `node scripts/known-failing.mjs --promotion`, `node scripts/ci/node-tests.mjs --shuffle`, and independent Gemini 4 Neon `high` review. Skips multi-hour Sitting Gate sweeps between active dev batches.
3. **Standard wave gate (`ruling cy`):** Full Node suite (`SCRAPKEEP_WHOLE_TESTS=1 npm test`), all non-bot Godot test windows, `weekly sweep` (`<= 7` UTC days old), and one `scoped` bot/band shard covering `sketch:fast`-selected bots + `world1_run_test` + touched fights (`node scripts/gate/tally.mjs --wave --plan <plan>`).
4. **Release & Sitting Gate (`rulings cy, dt, dz, ef`):** Run before human playtest sittings and milestone builds — full non-bot windows, all bot blocks, Bands A/B/C (24-seed World 1 + 48-seed HARD rung 5), rotating red-team persona (`greedy`, `line-rider`, `speedrunner`, `first-timer`, `cautious`), whole-run RTX 4080 first-timer film (`ruling dz`), `node scripts/gate/tally.mjs --plan <plan>` (no deferrals), and `npm run sketch:world1-bands -- --sitting --head <sha>` printing `READY` on all 35 active `gate` rows.

## 2. Running gate shards and `pc.mjs`

Always export `GODOT_BIN` before isolating `HOME` / `XDG_DATA_HOME` ([DEVICES.md](DEVICES.md)) and run from a clean, detached or dedicated worktree (`git status --short` empty; no stray files under `sketches/core-loop/tests/`).

```bash
# Automated multi-step runner (Mac Studio or Linux ahana)
node scripts/gate/pc.mjs plan --wave <N> --head <sha> [--scoped-from receipt.json]
node scripts/gate/pc.mjs run  --wave <N> --head <sha> [--base <prev-receipts-dir>] [--persona cautious] --tally

# Individual shard commands (resumable via state.json)
node scripts/gate/shard.mjs list [--bots] [--weekly]
node scripts/gate/shard.mjs run --tests 1-420 --out artifacts/local/gate/tests-1-420
node scripts/gate/shard.mjs run --bots 1-10   --out artifacts/local/gate/bots-1
node scripts/gate/shard.mjs retime --tests <names> --out artifacts/local/gate/retime
```

- **Import & save isolation:** `shard.mjs` retries Godot's headless `--import` up to 3 times (tolerating Godot 4.7.2's first-run font-reimport crash `L69` only when the final import exits `0` with zero `SCRIPT ERROR` lines), stamps `.godot/scrapkeep-import.json` (`L71`), and gives each test an isolated scratch data home.
- **Load & concurrency:** `pc.mjs` schedules steps within thread-load budgets and isolates solo-rerun lock pools (`solo-locks/`). Timeouts started above `0.5 * threads` 1-minute load classify as `suspect-load` (`INCONCLUSIVE`, exit `2`) and must be settled via `shard.mjs retime` once load drops `<= 0.25 * threads`. On slower cloud overflow boxes, set `SMOKE_TIME_SCALE=1.5` rather than editing test timeouts.

### Failure classification (`rulings ai, bq, dx`)

| Call | Definition | Blocks? |
| --- | --- | --- |
| `carried` | Listed in [KNOWN-FAILING.tsv](KNOWN-FAILING.tsv); for `red` rows, every failing check label (`[label] -> FAIL`), `TIME-OUT`, or `ERROR-LINE` matches the row's `check` column | No (unless past `review` date at `--promotion`) |
| `mismatch` | Listed as `flake` in `KNOWN-FAILING.tsv` but failed all solo reruns | **Yes** — fix or re-classify as `red` with explicit `check` |
| `new-flake` | Unlisted; failed in batch and passed all solo reruns | No new `flake` rows permitted (`ruling dx`); owner fixes deterministic/load cause |
| `new-red` | Unlisted failure reproducing solo, or `red` row failing an unpin-named check / `ERROR` line | **Yes** — blocks merge/promotion; confirm green on `main` (`L51–L52`) |
| `suspect-load` | Timed out (`exit=null`, no failed check) under `> 50%` CPU load | **Yes (`INCONCLUSIVE`)** until settled by `shard.mjs retime` |

## 3. Band shards (`scripts/gate/bands.json`)

Compare Mac against Mac and Linux against Linux — never cross-platform ([DEVICES.md](DEVICES.md)). Strip wall seconds when diffing `->` lines; `bot_driver.gd` changes require full bot + `posture_bands*` reruns.

- **Bands A:** Posture-band tests, `skill_band_test`, `run_tier_dials_test`, and word-budget tests (excluding [WEEKLY.tsv](WEEKLY.tsv) entries).
- **Bands B:** `node scripts/challenge/run.mjs --only=w1 --seeds=24 --no-top --jobs=12 --label=<label>` (stage-1 Warden + `--qa-log=1` play-watch summary).
- **Bands C:** `run_tier_dials_test`, `posture_bands_swarm_camper_test`, `posture_bands_swarm_test`, `run_tier_test` solo, plus HARD rungs 1–5 (`--only=w1 --bands=expert --no-top --tier=N`, 24 seeds for rungs 1–4, 48 seeds for rung 5; `--early-stop` allowed for non-baseline checks per `ruling dg`).

## 4. Ledgers: `WEEKLY.tsv`, `KNOWN-FAILING.tsv`, `QUARANTINE.tsv`, `PLAY-FINDINGS.tsv`

- **[WEEKLY.tsv](WEEKLY.tsv) (`ruling ca`; retiring under `ruling dw` once full-suite idle runner lands):** Holds `no-catch`, `tools`, and legacy-map tests omitted from standard wave windows (`shard.mjs run --weekly`). While non-empty, `tally.mjs` requires a `weekly sweep` `PASS YYYY-MM-DD` receipt `<= 7` UTC days old. Fast-lane diff selection and `sketch:smoke` still run weekly tests whenever touched.
- **[KNOWN-FAILING.tsv](KNOWN-FAILING.tsv) (`rulings bq, dx`):** Validated by `node scripts/known-failing.mjs --check` (part of `check:docs`) and `--promotion`. Tests passing two consecutive full gates graduate off the ledger.
- **`sketches/core-loop/tests/QUARANTINE.tsv`:** Emergency cap of `<= 3` rows (`sketch:lint` L5); release candidates must carry `0` rows (currently empty).
- **[PLAY-FINDINGS.tsv](PLAY-FINDINGS.tsv) (`rulings cn, dz`):** Player-feel findings (`blocker`, `major`, `minor`, `check`) from `scripts/redteam/`; inspected via `node scripts/redteam/findings.mjs --print` / `--overdue`. Never blocks dev promotions; World 1 `blocker`/`major`/`minor`/`check` rows gate the World 1 sitting done-read.

## 5. World 1 sitting done-read, Node suite, carry & tally

- **Sitting done-read (`rulings dt, ef`):** `npm run sketch:world1-bands -- --sitting --head <sha> [--receipts <dir>]` evaluates `scripts/world1-bands.rows.json` (35 active `gate` rows, each requiring `head === <sha>` and `plant_caught: true`; human-only sitting rows are printed separately and never auto-passed).
- **Whole Node suite:** `SCRAPKEEP_WHOLE_TESTS=1 npm test` (turns environment skips in `tests/preconditions.mjs` into hard failures; `0` failures required).
- **Incremental carry after a fix commit (`ruling dy`):** `node scripts/gate/carry.mjs <tested-head>` lists affected tests when only `tests/` changed; any `src/` game edit invalidates carry and requires a fresh verdict.
- **Final tally:** `node scripts/gate/tally.mjs [--wave] --plan <wN-head8-gate-plan.md>` verifies zero missing/empty shard rows (`L66`), matching checkout SHA, green `node tests` row, fresh weekly sweep, and no overdue `KNOWN-FAILING.tsv` rows. Refresh fast-lane timings from passing shards via `node scripts/sketch-fast.mjs --fold-timings <shard.json...>`.

## 6. Check speed and honesty budgets (`rulings dv–dy`)

Checks never gain speed by hiding failures (no verdict-deciding retries, no widened timeouts, no silent skips). CI per-step wall budgets are enforced mechanically by `scripts/ci/check-budget.mjs` (`lint`/`docs` steps `5 s`, `node-tests` `60 s`/shard, `godot-affected` `120 s` inner / `240 s` wall) and local `pre-push` holds a `< 9 s` budget. Gate target budgets: fast-lane median `<= 5 min` (`p95 <= 10 min`), full promotion gate `<= 1 h 45 min`, internal scheduler wait `<= 2 min`, post-red fix verdict `<= 30 min`.
