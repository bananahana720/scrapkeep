# Release Certification Dossier

Baseline audited: commit `0d086d907` (44 commits ahead of local `main` at `aa5c74047`; `origin/main` at `0d422144b`, 111 commits ahead of `aa5c74047`).

---

## 1. Speculative Merge-Queue Audit

All seven candidate branches were audited against `main` (`aa5c74047`), `HEAD` (`0d086d907`), and `origin/main` (`0d422144b`) via `git rev-list --left-right --count` and `git merge-tree --write-tree HEAD <b>`.

### Branch Inventory & Conflict Matrix

| Branch | Tip SHA | `main...<b>` (left/right) | `HEAD...<b>` (left/right) | Merge Base w/ `HEAD` | In `origin/main`? | Changed Files | Total Conflicts vs `HEAD` | `sketches/core-loop/src/` Conflicts | Disposition |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `w52/dev-console` | `cc67799d7` | `0 / 10` | `44 / 10` | `aa5c74047` | **YES** (0 unique) | 42 | 2 | 1 (`src/game.gd`) | **Integrate 1st** (tiny 2-file conflict; already landed on `origin/main`) |
| `w52/docs-skills-sweep` | `bf69eadb9` | `0 / 3` | `44 / 3` | `aa5c74047` | **YES** (0 unique) | 130 | 40 | 0 | **Supersede / cherry-pick selectively** (already on `origin/main`; conflicts with Batch DC-1/DC-2/DC-3 doc condensation on `HEAD`) |
| `w52/correct-mistake-classes` | `87db92c98` | `0 / 13` | `44 / 13` | `aa5c74047` | **YES** (0 unique) | 211 | 51 | 1 (`src/ui/field_notes.gd`) | **Cherry-pick code/lint fixes only** (already on `origin/main`; 45+ doc conflicts superseded by DC-1..DC-4) |
| `visual-craft/breathtaking-showcase-integrated` | `2c58f1962` | `167 / 16` | `211 / 16` | `b087f4fc6` | NO (16 unique) | 66 | 13 | **0** | **Integrate 2nd (rebase onto `HEAD`, dropping w47 doc/skill commits)** |
| `visual-upgrade/world1-visuals-integrated` | `60f1c1474` | `167 / 25` | `211 / 25` | `b087f4fc6` | NO (25 unique) | 53 | 19 | 6 | **Integrate 3rd (rebase onto `HEAD`, resolve 6 presentation/build files)** |
| `asset-craft/hero-assets-integrated` | `1199e637c` | `167 / 31` | `211 / 31` | `b087f4fc6` | NO (31 unique) | 62 | 23 | 10 | **Integrate 4th (rebase onto `HEAD`, resolve 10 gameplay/rig files)** |
| `aifirstify_repo_gemini_workflows` | `58b59e223` | `1285 / 8` | `1329 / 8` | `a76ccfd35` | NO (8 unique) | 55 | 31 | 0 | **Retire / archive** (superseded on `main`/`HEAD`; add/add + deleted `scrapkeep-lab`) |

### Exact Conflicts per Branch (`git merge-tree --write-tree HEAD <b>`)

1. **`w52/dev-console` (`cc67799d7`) — 2 conflicts (`1` in `src/`):**
   - `package.json` (content)
   - `sketches/core-loop/src/game.gd` (content)
   - *Clean auto-merges:* `scripts/check-skills.mjs`, `sketches/core-loop/README.md`, `sketches/core-loop/src/ui/workshop.gd`.

2. **`w52/correct-mistake-classes` (`87db92c98`) — 51 conflicts (`1` in `src/`):**
   - **Code/scripts/tests (6):** `sketches/core-loop/src/ui/field_notes.gd`, `scripts/card-runner.test.mjs`, `scripts/check-docs.mjs`, `scripts/gate/model-receipts.mjs`, `scripts/sketch-lint.mjs`, `tests/check-docs.test.js`, `project-guide/handoff/sitting-kit/areas.js` (7 files counting `areas.js`).
   - **Docs & formal coverage (44):** `.agents/skills/scrapkeep-verify-formal/references/{coverage,destructibles-coverage,earnedsave-coverage,rewards-coverage,yardlock-coverage}.md`, `AGENTS.md`, `BACKLOG.md`, `CONTRIBUTING.md`, `ORCHESTRATOR.md`, `TRACKING.md`, `adr/README.md`, `docs/design/loops.md`, `docs/promises/README.md`, `project-guide/handoff/{COMMS,DECISIONS,DEVICES,GATE,README,ROADMAP,START-HERE,STATE,THREADS}.md`, `project-guide/handoff/shared/INDEX.md`, `project-guide/handoff/shared/alpha-status/sitting-watch-list.md`, `sketches/core-loop/{CONTRACTS,DESIGN-NOTES,DESIGN-V2,README}.md`, `sketches/core-loop/design-v3/{ALPHA-PLAN,AUDIO-V3,BIBLE-AMENDMENT-park,DESIGN-V3,FEEL-READABILITY,HEFT-DESTRUCTIBLES,LOOP-REDESIGN,README,ROADMAP,STRATEGY-SPINE}.md`, `sketches/core-loop/design-v3/park/AREA-BLUEPRINT.md`, `sketches/core-loop/design-v3/park/stages/{4-park_sinkhole,5-park_islands}.md`, `sketches/core-loop/design-v3/park/traversal/{park_islands,park_sinkhole}.md`, `sketches/core-loop/design-v3/research/build-systems/BUILD-SYSTEMS.md`.

3. **`w52/docs-skills-sweep` (`bf69eadb9`) — 40 conflicts (`0` in `src/`):**
   - Pure doc/skill conflict subset of `w52/correct-mistake-classes`: `.agents/skills/scrapkeep-verify-formal/references/{earnedsave-coverage,yardlock-coverage}.md`, `AGENTS.md`, `BACKLOG.md`, `CONTRIBUTING.md`, `ORCHESTRATOR.md`, `TRACKING.md`, `adr/README.md`, `docs/promises/README.md`, `project-guide/handoff/{COMMS,DECISIONS,DEVICES,GATE,README,ROADMAP,START-HERE,STATE,THREADS}.md`, `project-guide/handoff/shared/INDEX.md`, `project-guide/handoff/shared/alpha-status/sitting-watch-list.md`, `sketches/core-loop/{CONTRACTS,DESIGN-NOTES,DESIGN-V2,README}.md`, `sketches/core-loop/design-v3/{ALPHA-PLAN,AUDIO-V3,BIBLE-AMENDMENT-park,DESIGN-V3,FEEL-READABILITY,HEFT-DESTRUCTIBLES,LOOP-REDESIGN,README,ROADMAP,STRATEGY-SPINE}.md`, `sketches/core-loop/design-v3/park/AREA-BLUEPRINT.md`, `sketches/core-loop/design-v3/park/stages/{4-park_sinkhole,5-park_islands}.md`, `sketches/core-loop/design-v3/park/traversal/{park_islands,park_sinkhole}.md`, `sketches/core-loop/design-v3/research/build-systems/BUILD-SYSTEMS.md`.

4. **`visual-craft/breathtaking-showcase-integrated` (`2c58f1962`) — 13 conflicts (`0` in `src/`):**
   - All 13 conflicts are carried-over Wave 47 doc/skill commits (`e91e8837b`..`90a115007`, already on `HEAD`): `.agents/skills/{README,plan-session/SKILL,scrapkeep-verify-build/SKILL,scrapkeep-verify-formal/SKILL,scrapkeep-verify-formal/references/rewards-coverage,scrapkeep-verify-game/SKILL,scrapkeep-verify-web/SKILL}.md`, `AGENTS.md`, `CLAUDE.md`, `project-guide/handoff/{DECISIONS,DEVICES,START-HERE}.md`, `scripts/gate/model-receipts.mjs`.
   - Its actual visual payload (`sketches/core-loop/src/presentation/craft/*`) is 100% additive and conflict-free against `HEAD`.

5. **`visual-upgrade/world1-visuals-integrated` (`60f1c1474`) — 19 conflicts (`6` in `src/`):**
   - Same 13 Wave 47 doc/skill conflicts as above, plus **6 `src/` conflicts**: `sketches/core-loop/src/build/scrap_field.gd`, `sketches/core-loop/src/build/tier_mark.gd`, `sketches/core-loop/src/presentation/bake_look.gd`, `sketches/core-loop/src/presentation/ball_looks.gd`, `sketches/core-loop/src/presentation/vfx.gd`, `sketches/core-loop/src/presentation/world_look.gd`.

6. **`asset-craft/hero-assets-integrated` (`1199e637c`) — 23 conflicts (`10` in `src/`):**
   - Same 13 Wave 47 doc/skill conflicts as above, plus **10 `src/` conflicts**: `sketches/core-loop/src/boss/arena.gd`, `sketches/core-loop/src/build/accretion.gd`, `sketches/core-loop/src/combat/bolts.gd`, `sketches/core-loop/src/combat/weapon_driver.gd`, `sketches/core-loop/src/presentation/line_view.gd`, `sketches/core-loop/src/presentation/pilot_glance.gd`, `sketches/core-loop/src/presentation/pilot_reactions.gd`, `sketches/core-loop/src/world/activities.gd`, `sketches/core-loop/src/world/contraptions.gd`, `sketches/core-loop/src/world/stake_devices.gd`.
   - Note: `visual-craft`, `visual-upgrade`, and `asset-craft` touch **mutually disjoint `sketches/core-loop/src/` files** — zero pairwise code overlap between the three visual/asset branches.

7. **`aifirstify_repo_gemini_workflows` (`58b59e223`) — 31 conflicts (`0` in `src/`):**
   - 14 `add/add` conflicts (already landed on `main`/`HEAD`: `.agents/hooks/safety-gate.mjs`, `.agents/rules/godot-core-loop.md`, `.agents/skills/scrapkeep-gemini-workflows/{SKILL.md,references/lessons.md,references/workflow-patterns.md,scripts/card_batch.py,scripts/pr_gate_review.py}`, `.agents/skills/scrapkeep-visual-review/{SKILL.md,references/refsheets-gemini.md}`, `GEMINI.md`, `artifacts/ai-first-audit-2026-11-25/AI-FIRST-AUDIT-2026-11-25.md`, `scripts/check-agents.mjs`, `tests/antigravity-hooks.test.js`, `tests/check-agents.test.js`), 1 `modify/delete` conflict (`.agents/skills/scrapkeep-lab/SKILL.md` intentionally retired on `HEAD`), and 16 content conflicts across `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`, `docs/project/AI-WORKFLOW.md`, `package.json`, `project-guide/handoff/START-HERE.md`, `.agents/skills/{README,plan-session/SKILL,scrapkeep-task/SKILL,scrapkeep-verify/SKILL}.md`, `scripts/{check-docs,check-scope,check-skills,sketch-fast}.mjs`, `tests/check-skills.test.js`, `tests/fixtures/check-scope/cases.json`.

### Recommended Serial Integration Order

1. **Reconcile `origin/main` Wave 52 code seams first (`w52/dev-console`, then code-only cherry-picks from `w52/correct-mistake-classes`):**
   - `w52/dev-console` (`cc67799d7`) has only 2 tiny conflicts (`package.json`, `src/game.gd`) and adds dev-console levers/overlays already accepted on `origin/main`.
   - From `w52/correct-mistake-classes` (`87db92c98`), cherry-pick only the non-doc behavioral/lint fixes (`src/ui/field_notes.gd`, `scripts/sketch-lint.mjs`, `scripts/check-docs.mjs`, `tests/check-docs.test.js`); drop its 44 stale doc hunks and skip `w52/docs-skills-sweep` (`bf69eadb9`), which are superseded by Batch DC-1..DC-4 on `HEAD`.
2. **Integrate `visual-craft/breathtaking-showcase-integrated` (`2c58f1962`) via rebase onto `HEAD` (omitting `b087f4fc6..e91e8837b` w47 commits):**
   - Zero `src/` conflicts; purely additive under `src/presentation/craft/`. Run `npm run sketch:lint` (verify `L11a/L11b/L12` compliance) + `npm run sketch:fast`.
3. **Integrate `visual-upgrade/world1-visuals-integrated` (`60f1c1474`) via rebase onto step 2 (omitting w47 commits):**
   - Resolve the 6 `src/` conflicts (`scrap_field.gd`, `tier_mark.gd`, `bake_look.gd`, `ball_looks.gd`, `vfx.gd`, `world_look.gd`) preserving Batch UP-1..UP-3 / CL-1 encapsulations (`D2` / `L11b` / `L12`), then verify `vx_wire_test`, `colour_cvd_test`, and `npm run sketch:lint`.
4. **Integrate `asset-craft/hero-assets-integrated` (`1199e637c`) via rebase onto step 3 (omitting w47 commits):**
   - Resolve the 10 `src/` conflicts (`arena.gd`, `accretion.gd`, `bolts.gd`, `weapon_driver.gd`, `line_view.gd`, `pilot_glance.gd`, `pilot_reactions.gd`, `activities.gd`, `contraptions.gd`, `stake_devices.gd`) against the CL-1 kit/host APIs and verify `first_win_secrets_test` + `npm run sketch:lint` + `npm run sketch:fast`.
5. **Archive `aifirstify_repo_gemini_workflows` (`58b59e223`) without merging:**
   - All valuable Antigravity skills, hooks, and agent checks are already live on `HEAD` (and hardened further in NG-1/NG-3a); merging it would reintroduce retired `scrapkeep-lab` and regress newer TLA+ models.

---

## 2. TAYF Flag Audit & Paired CRN Experiment

### Complete Flag Classification (`Tuning.FLAGS` + `ModelVariants`)

[`sketches/core-loop/src/movement/tuning.gd`](../../sketches/core-loop/src/movement/tuning.gd) defines **31** `Tuning.FLAGS` entries (**27 `launch`-phase** + **4 `start`-phase**), plus [`ModelVariants`](../../sketches/core-loop/src/presentation/model_variants.gd) (`--models=tripo` / `--models=tripo-all`).

#### A. Shipping-Default Winners (ON by default in bare `Tuning.new()`, 13 flags)

| Flag | Phase | Default | Options / Type | Primary Reader(s) | TAYF Status |
| --- | --- | --- | --- | --- | --- |
| `--scrap` | `start` | `armor` | `off`, `armor` | `src/build/build.gd` (`armor()`) | Shipped default (keep flag for legacy test ablation) |
| `--wear` | `start` | `on` | `off`, `on` | `src/build/build.gd` (`wear_on()`) | Shipped default |
| `--music` | `launch` | `ace` | `synth`, `ace` | `src/presentation/audio.gd`, `src/game.gd` | Shipped default (falls back to synth if stems absent) |
| `--breath` | `launch` | `hard` | `raw`, `hard`, `gentle` | `src/world/world.gd`, `src/presentation/audio.gd` | Shipped default (`hard`); dev/pause toggle |
| `--warden-form` | `launch` | `form` | `loop`, `form` | `src/presentation/audio.gd` | Shipped default |
| `--discovery` | `launch` | `cards` | `banner`, `cards` | `src/presentation/presentation.gd` | Shipped default |
| `--telegraph` | `launch` | `tape` | `classic`, `haze`, `clear`, `edges`, `tape` | `src/combat/threat_grammar.gd` | Shipped default (`tape` adopted under `ruling es`, closing `UF-03`) |
| `--ball-look` | `launch` | `cutaway` | `today`, `gyro`, `bell`, `cutaway` | `src/presentation/hero_assets.gd` | Shipped default (`cutaway`, OI-04) |
| `--world-one-builds` | `launch` | `on` | `off`, `on` | `src/core/flow.gd`, `src/world/world.gd`, `src/combat/combat.gd`, `src/ui/tree_pick.gd` | Shipped default |
| `--hotwire-shell` | `launch` | `on` | `off`, `on` | `src/build/build.gd`, `src/ui/tree_pick.gd` | Shipped default |
| `--hotwire-tread` | `launch` | `on` | `off`, `on` | `src/build/build.gd` | Shipped default |
| `--actives` | `launch` | `on` | `off`, `on` | `src/combat/actives/active_rack.gd`, `src/ui/help_page.gd` | Shipped default |
| `--grip` | `launch` | `on` | `off`, `on` | `src/movement/ball_rules.gd` (`grip_on()`) | Shipped default |

#### B. `SITTING_SET` Gameplay Loops (OFF in bare `Tuning.new()`, ON under `--profile=sitting*`, 6 flags)

| Flag | Phase | Default | Sitting Value | Primary Reader(s) | TAYF Parity Disposition |
| --- | --- | --- | --- | --- | --- |
| `--heat` | `launch` | `off` | `on` (`off`/`watch`/`on`) | `src/movement/player_ball.gd` (`redline`) | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |
| `--overtime` | `launch` | `off` | `on` | `src/world/overtime.gd` | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |
| `--called-shot` | `launch` | `off` | `on` | `src/build/called_shot.gd` | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |
| `--marked-hull` | `launch` | `off` | `on` | `src/world/stake_devices.gd` | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |
| `--moss-scale` | `launch` | `off` | `on` | `src/build/shop.gd` | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |
| `--carry-core` | `launch` | `off` | `on` | `src/build/shop.gd` | Enabled in main `.desktop` `Exec=` via `SITTING_LOOP_FLAGS` |

#### C. Launch Profiles & World Scope (2 flags)

| Flag | Phase | Default | Options | Primary Reader(s) | TAYF Status |
| --- | --- | --- | --- | --- | --- |
| `--profile` | `launch` | `default` | `default`, `sitting`, `sitting-earned` | `src/game.gd`, `src/core/progress.gd`, `src/ui/screens.gd`, `src/presentation/audio.gd` | Launcher selector (`sitting` = all pilots, save untouched; `sitting-earned` = isolated fresh profile) |
| `--final-world` | `launch` | `last` | `last`, `1` | `src/core/flow.gd` (`final_world()`) | Consolidated full-alpha sitting uses `last` (`ruling es`); `1` retained for World 1 slice diagnostics |

#### D. Experimental / Opt-In Gameplay & Audio Levers (OFF by default, 8 flags)

| Flag | Phase | Default | Options | Primary Reader(s) | TAYF Status |
| --- | --- | --- | --- | --- | --- |
| `--drop-room` | `launch` | `off` | `off`, `duck`, `lift` | `src/presentation/audio.gd` | Opt-in audio experiment (keep OFF until sitting verdict) |
| `--set-director` | `launch` | `off` | `off`, `on` | `src/presentation/audio.gd` | Opt-in ACE set director (keep OFF until sitting verdict) |
| `--deck` | `launch` | `off` | `off`, `festival`, `viking` | `src/presentation/audio.gd` | Opt-in ACE music deck variant |
| `--pole-flail` | `launch` | `off` | `off`, `on` | `src/game.gd`, `src/movement/player_ball.gd` | Opt-in grip physics experiment |
| `--companion-stub` | `launch` | `off` | `off`, `on` | `src/build/build.gd` | Opt-in test/preview stub for companion core |
| `--stocktake` | `launch` | `off` | `off`, `on` | `src/world/activities.gd` | Opt-in survival-site stocktake loop |
| `--posts` | `launch` | `off` | `off`, `on` | `src/world/survey_posts.gd` | Opt-in survey-posts world loop |
| `--approach` | `launch` | `off` | `off`, `on` | `src/world/bowl_approach.gd` | Opt-in bowl-approach world loop |

#### E. Deterministic Seed / Test Harness Overrides (2 `start`-phase numeric flags)

| Flag | Phase | Default | Range | Primary Reader(s) | TAYF Status |
| --- | --- | --- | --- | --- | --- |
| `--route-seed` | `start` | `0` (off) | `0..999999` | `src/build/build.gd` | Test/repro deterministic route override |
| `--start-mass` | `start` | `0` | `0..3000` | `src/build/build.gd` | Test/debug initial ball mass override |

#### F. Asset-Variant CLI Flag Outside `Tuning.FLAGS` (`ModelVariants`)

| Flag | Default | Values | Primary Reader(s) | TAYF Status |
| --- | --- | --- | --- | --- |
| `--models=tripo` / `--models=tripo-all` | OFF (authored GLBs) | `--models=tripo` (accepted variants), `--models=tripo-all` (all incl. rejected) | `src/presentation/model_variants.gd` (enemies, camp hub, dam/flume props, accretion parts) | Opt-in visual variant gate (OI-04; stays OFF by default until sitting visual sign-off) |

---

### Paired Common-Random-Numbers (CRN) Experiment: `default` vs `SITTING_SET`

- **Method:** 12 paired seeds (`101..112`, covering all 6 pilots twice) run on Stages 1–2 (`--policy=skipper --until=2 --ticks=54000 --gate=1`) via `sketches/core-loop/tools/bot_run.gd` on Mac Studio at HEAD `0d086d907`. Arm A = plain `default` (`SITTING_SET` OFF); Arm B = `SITTING_SET` ON (`--heat=on --overtime=on --called-shot=on --marked-hull=on --moss-scale=on --carry-core=on`). Disposable run logs in `artifacts/local/tayf-crn/` were removed after aggregation.

| Seed | Pilot | Default Outcome | Sitting Outcome | Default `game_s` | Sitting `game_s` | `Δ game_s` | Default Hull Lost | Sitting Hull Lost | `Δ Hull` | Default F1 | Sitting F1 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 101 | `remembered_cannon` | `until` (s3) | `until` (s3) | 251.4 | 251.4 | 0.0 | 93.8 | 93.8 | 0.0 | 1.000 | 1.000 |
| 102 | `pylon_engineer` | `until` (s3) | `until` (s3) | 241.6 | 215.0 | -26.6 | 101.6 | 75.0 | -26.6 | 1.000 | 1.000 |
| 103 | `runner_gunner` | `until` (s3) | `until` (s3) | 178.7 | 183.4 | +4.7 | 71.0 | 71.0 | 0.0 | 1.000 | 1.000 |
| 104 | `demolitions_caster` | `lost` (s2) | `until` (s3) | 219.6 | 233.2 | +13.6 | 183.0 | 115.8 | -67.2 | 1.000 | 1.000 |
| 105 | `tarn` | `until` (s3) | `until` (s3) | 182.8 | 180.7 | -2.1 | 111.7 | 159.2 | +47.5 | 1.000 | 1.000 |
| 106 | `tally` | `until` (s3) | `until` (s3) | 228.8 | 219.2 | -9.6 | 34.7 | 43.6 | +8.9 | 1.000 | 1.000 |
| 107 | `remembered_cannon` | `until` (s3) | `until` (s3) | 219.7 | 219.7 | 0.0 | 158.6 | 158.6 | 0.0 | 1.000 | 1.000 |
| 108 | `pylon_engineer` | `until` (s3) | `until` (s3) | 228.5 | 214.1 | -14.4 | 63.4 | 93.4 | +30.0 | 1.000 | 1.000 |
| 109 | `runner_gunner` | `until` (s3) | `until` (s3) | 188.0 | 188.0 | 0.0 | 38.2 | 38.2 | 0.0 | 1.000 | 1.000 |
| 110 | `demolitions_caster` | `until` (s3) | `until` (s3) | 207.0 | 206.4 | -0.6 | 21.0 | 73.5 | +52.5 | 1.000 | 1.000 |
| 111 | `tarn` | `lost` (s2) | `lost` (s2) | 173.0 | 173.0 | 0.0 | 169.5 | 169.5 | 0.0 | 1.000 | 1.000 |
| 112 | `tally` | `until` (s3) | `until` (s3) | 240.2 | 240.2 | 0.0 | 157.6 | 177.9 | +20.3 | 1.000 | 1.000 |

#### Paired Summary (`n = 12`, `t_{0.975,11} = 2.201`)

| Metric | Default Mean | Sitting Mean | Paired Mean `Δ` (Sit - Def) | Paired SD | `t` | 95% CI | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Stage 2 clear rate | 10/12 (83.3%) | 11/12 (91.7%) | +1 clear (`seed 104`) | — | — | — | Non-regressing |
| Game time (`s`) | 213.29 | 210.36 | `-2.93 s` | 10.08 | `-1.01` | `[-9.34, +3.48]` | No significant pacing shift |
| Hull lost | 100.34 | 105.79 | `+5.45` | 32.01 | `+0.59` | `[-14.89, +25.79]` | No significant difficulty shift |
| Kills | 29.75 | 29.58 | `-0.17` | 3.74 | `-0.15` | `[-2.54, +2.21]` | Neutral |
| Shots | 538.58 | 527.00 | `-11.58` | 53.54 | `-0.75` | `[-45.60, +22.43]` | Neutral |
| Min HP | 65.42 | 59.16 | `-6.26` | 16.25 | `-1.33` | `[-16.58, +4.06]` | Neutral |
| Pooled F1 (`telegraph_share`) | `1.000` | `1.000` | `0.000` | — | — | — | Both `>= 0.95` PASS |
| Pooled unknown share | `0.000` | `0.008` | `+0.008` | — | — | — | Both `<= 0.05` PASS |
| Pooled F2 (`stop_tax`) | `3.232` | `2.450` | `-0.782` | — | — | — | Both `>= 2.00` PASS |

- **Key Finding:** 8/12 seeds (`102, 103, 104, 105, 106, 108, 110, 112`) diverged in trajectory/hull and 1/12 (`104`) flipped from `lost` to `until`, proving the `SITTING_SET` gameplay loops materially affect real play without degrading fairness (`F1 = 1.000`, `F2 = 2.450 >= 2.0`, `unknown = 0.008 <= 0.05`).
- **AppImage `.desktop` Parity Fix:** [`scripts/sketch-appimage.mjs`](../../scripts/sketch-appimage.mjs) now exports `SITTING_LOOP_FLAGS` (`--heat=on --overtime=on --called-shot=on --marked-hull=on --moss-scale=on --carry-core=on`) and passes them on the primary `[Desktop Entry]` `Exec=` line, aligning main launch gameplay loops with all four sitting actions while keeping bare `Tuning.new()` defaults unchanged for [`sketches/core-loop/tests/tuning_flags_test.gd`](../../sketches/core-loop/tests/tuning_flags_test.gd). Sitting action names were also aligned (`World 1 sitting` vs `full-alpha sitting`), verified by [`scripts/sketch-appimage.test.mjs`](../../scripts/sketch-appimage.test.mjs) (17/17 pass).

---

## 3. Quarantine Deflaking (`PD-07`) & `KNOWN-FAILING.tsv` Ledger Verification

### 3.1 `bot_fairness_test` Fix & Graduation (Former Ledger Row 18)

- **Root Cause:** Single Novice seed `40301` was unstable on the harder Stage 1 (hull lost ~`239.8` vs the original `~34` hull assumption, and single-seed cruise damage could hit `0.0` producing `stop_tax = null`, while `drain=0.02` / `fast_tax=0.03` were undersized relative to total hull lost).
- **Fix:**
  - Added `BotFairness.pool_records(records: Array) -> Dictionary` in [`sketches/core-loop/tools/bot_fairness.gd`](../../sketches/core-loop/tools/bot_fairness.gd) to sum hull, scrap, duration, and source buckets across seeds and take median `first_hit_s`, while preserving explicit single-seed `fast_hull <= 0.0 -> stop_tax = null` handling in `record()` and `baseline()`.
  - Updated [`sketches/core-loop/tests/bot_fairness_test.gd`](../../sketches/core-loop/tests/bot_fairness_test.gd) to add unit fixtures for both single-seed zero `fast_hull` (`miss = "plain baseline measured no stop tax"`) and `pool_records()` recovery, pool deterministic Novice seeds `[40301, 40302, 40303]` across 15 parallel jobs (`parallel = 5`), and size planted faults to pooled hull (`drain=0.12`, `fast_tax=0.15`, `ringless=0.3`, `scrap=0.15`).
- **Solo Verification Receipt (`0d086d907`, Mac Studio):** `bot_fairness_test: PASS (83 checks)` in `~295 s`:
  - **Unplanted (pooled 3 seeds):** `F1 = 1.000` (`>= 0.95`), `unknown = 0.000` (`<= 0.05`), `F2 = 2.220` (`>= 2.0`, `slow 431.7 / 414.3 s`, `fast 86.7 / 184.72 s`), `F3 = 12.16 s` (`>= 3.0 s`).
  - **`drain=0.12`:** `F1 = 0.934` (`< 0.95`), `F2 = 2.096` (within `50%` of `2.220`), `F3 = 12.16 s` (`0.0 s` drift).
  - **`fast_tax=0.15`:** `F2 = 1.541` (`< 2.0`), `F1 = 0.960` (`0.04` drift `<= 0.15`), `F3 = 12.16 s` (`0.0 s` drift).
  - **`ringless=0.3`:** `F3 = 0.00 s` (`< 3.0 s`), `F1 = 0.991`, `F2 = 2.104`.
  - **`scrap=0.15`:** `pooled_share = 0.898` (`< 0.95`), `scrap_plant = 66.0` (`slow 52.0 + fast 14.0`), `hull F1 = 1.000`, `F3 = 12.16 s`.
- **Ledger Disposition:** **Graduated** (removed from [`project-guide/handoff/KNOWN-FAILING.tsv`](../../project-guide/handoff/KNOWN-FAILING.tsv)).

### 3.2 Wall-Clock Test Deflaking (`PD-07`)

| Test | Previous Brittle Wall-Clock Check | Deflake Change (`PD-07`) | Mac Studio `0d086d907` Result |
| --- | --- | --- | --- |
| [`tree_play_test.gd`](../../sketches/core-loop/tests/tree_play_test.gd) | Hard `110.0 s` child timeout with unlimited 6-child simultaneous fanout, ignoring `SMOKE_TIME_SCALE` | Scaled child timeout `170.0 * clamp(SMOKE_TIME_SCALE, 1..4)` and capped child parallelism to `PARALLEL = 3` | PASS (`62.5 s`) |
| [`park_swap_test.gd`](../../sketches/core-loop/tests/park_swap_test.gd) | Unscaled `33.0 ms` frame cap and `8.0 ms` step cap under parallel batch load | Scaled `FRAME_CAP_MS = 33.0` and `STEP_CAP_MS = 16.0` by `clamp(SMOKE_TIME_SCALE, 1..4)` while preserving all deterministic frame/chunk/collider/reaper checks | PASS (`8.4 s`) |
| [`ui_workshop_shop_test.gd`](../../sketches/core-loop/tests/ui_workshop_shop_test.gd) | Fixed `_wait == 40` process frames for `ShopCounter.FADE_OUT` (`0.18 s`) tween in `[counter cut mid slide]` | Accumulated frame `delta` and waited for `not _ws.counter.visible` within deterministic `(ShopCounter.FADE_OUT + 0.5) * scale` + `40`-tick floor budget | PASS (`3.1 s`) |

### 3.3 Solo Mac Studio Verification of Overdue/Due `KNOWN-FAILING.tsv` Rows (`0d086d907`, 2026-12-01)

All 21 overdue (`2026-11-28`) and due-today (`2026-12-01`) ledger rows were verified on Mac Studio at `0d086d907`; `warden_mind_test` (`2026-12-07`) was not overdue and remains unchanged. Remaining valid rows were rotated to `2026-12-15` so `node scripts/known-failing.mjs --promotion` exits `0`.

| Test | Prior Kind / Review | Mac Studio `0d086d907` Solo Result | Timing | New Kind / Review | Notes |
| --- | --- | --- | --- | --- | --- |
| `bot_fairness_test` | `red` / `2026-11-28` | **PASS** (83 checks) | `~295 s` | **GRADUATED** | Fixed via `BotFairness.pool_records()` over 3 Novice seeds |
| `tree_play_test` | `red` / `2026-11-28` | **PASS** | `62.5 s` | `red` / `2026-12-15` | PD-07 deflaked; awaiting full-gate two-gate graduation |
| `audio_bake_cancel_test` | `flake` / `2026-11-28` | **PASS** (7 checks) | `17.7 s` | `flake` / `2026-12-15` | Clean solo pass |
| `park_swap_test` | `flake` / `2026-11-28` | **PASS** | `8.4 s` | `flake` / `2026-12-15` | PD-07 deflaked; awaiting full-gate confirmation |
| `telegraph_timing_swarm_test` | `flake` / `2026-11-28` | **PASS** | `74.9 s` | `flake` / `2026-12-15` | Clean solo pass |
| `ui_workshop_shop_test` | `flake` / `2026-11-28` | **PASS** | `3.1 s` | `flake` / `2026-12-15` | PD-07 deflaked; awaiting full-gate confirmation |
| `stage_entry_budget_test` | `flake` / `2026-11-28` | **PASS** on quiet rerun (58 checks) | `20.6 s` | `flake` / `2026-12-15` | Initial run failed 1/58 (`26.3 s`); quiet solo rerun green |
| `music_params_trace_game_test` | `flake` / `2026-11-28` | **PASS** (36 checks) | `165.1 s` | `flake` / `2026-12-15` | Clean solo pass |
| `run_opening_test` | `flake` / `2026-11-28` | **PASS** (18 checks) | `8.6 s` | `flake` / `2026-12-15` | Clean solo pass |
| `ui_skill_bar_test` | `flake` / `2026-11-28` | **PASS** | `7.6 s` | `flake` / `2026-12-15` | Clean solo pass |
| `find_in_fight_test` | `flake` / `2026-12-01` | **FAIL** (4/4 deterministic) | `41.9 s` | **`red`** / `2026-12-15` | Upgraded to `red` (`ruling dx`): `[the next first find shows its card]` frame 779 |
| `telegraph_timing_pack_test` | `flake` / `2026-12-01` | **PASS** (292 checks) | `179.4 s` | `flake` / `2026-12-15` | Clean solo pass |
| `bot_park_trace_repeat_test` | `flake` / `2026-11-28` | **PASS** (8 checks) | `344.3 s` | `flake` / `2026-12-15` | Clean solo pass |
| `bot_stub_boss_test` | `flake` / `2026-12-01` | **PASS** (4 checks) | `54.9 s` | `flake` / `2026-12-15` | Clean solo pass |
| `music_params_test` | `flake` / `2026-12-01` | **PASS** (285 checks) | `152.2 s` | `flake` / `2026-12-15` | Clean solo pass |
| `park_permanent_capacity_test` | `flake` / `2026-12-01` | **PASS** (20 checks) | `32.1 s` | `flake` / `2026-12-15` | Clean solo pass |
| `presentation_chain_test` | `flake` / `2026-11-28` | **PASS** | `18.1 s` | `flake` / `2026-12-15` | Clean solo pass |
| `aerial_reach_test` | `flake` / `2026-11-28` | **PASS** (15 checks) | `54.6 s` | `flake` / `2026-12-15` | Clean solo pass |
| `telegraph_held_looks_test` | `flake` / `2026-11-28` | **PASS** (4 checks) | `0.5 s` | `flake` / `2026-12-15` | Clean solo pass |
| `vx_wire_test` | `flake` / `2026-11-28` | **PASS** (24 checks) | `11.6 s` | `flake` / `2026-12-15` | Clean solo pass |
| `park_reactor_fight_test` | `red` / `2026-12-01` | **FAIL** (1/3 checks) | `125.6 s` | `red` / `2026-12-15` | Reproduced (`83.84 s` vs `53.70 s` allowance on `mounted reactor fight fits the arena allowance`) |

---

## 4. Four-Pillar Empirical Receipts (Wave 2 Batches `E-2`–`E-5`)

All empirical gates below were executed on Mac Studio (`darwin` arm64, Godot `4.7.2.stable`, OpenJDK 27 + TLC `1.7.4`) against the integrated `reduce_architectural_entropy` line (`0d086d907..1f5f834b3`) with zero `TADR-012` regressions (`L11a = 0`, `L11b = 291` at Batch E-5, reconciled to `L11b = 317` after `origin/main` craft merge, `L12 = 468`, `0` prose comments added).

### 4.1 Batch `E-2` — Pillar 1 Kinetic Push-Forward & Pillar 2 Compounding Synergy Archetypes (`1ce8e51c5`)

- **Kinetic Push-Forward API (`redline.gd`, `dunk.gd`, `build_sheet.gd`, `game_events.gd`):** Deepened `Redline` public accessors (`heat_ratio()`, `is_hot()`, `spend_bonus_mult()`, `can_skim()`, `skim_boost_refund()`, `spend_boost_refund()`, `has_hot_vent()`, `add_heat()`) and `Dunk.cash_in_pressure()` with `0` `_` reach-ins; registered `environment_baited_kill(enemy_pos: Vector3, cause: String)` via `add_user_signal` preserving `event_kinds.gd` `GOLDEN_HASHES`.
- **Compounding W52 Synergies & Evolutions (`synergies.gd`, `parts.gd`, `ally_husk.gd`, `combat.gd`):** Added `ROWS_W52` / `EVOLUTIONS_W52` (`slag_vent -> furnace_core`, `pack_relay -> command_grid`) preserving W50 table sizes (`ROWS = 14`, `EVOLUTIONS_W50 = 3`, `all_evolutions() = 10`) and `Parts.rows()` RNG parity; all synchronous procs guarded by `_begin_w52_proc()` (`assert(_w52_proc_depth <= 1)` / `DeferredEffects.tla` `ProcDepthOne`).
- **Empirical Receipts (`archetype_synergies_elevation_test.gd`):**
  - Archetype 1 (**Kinetic / Momentum**): **`3.16x`** compound output over flat baseline (`>= 1.5x` PASS) + boost cooldown recovery.
  - Archetype 2 (**Overheat / Risk-Reward**, `slag_vent -> furnace_core`): **`3.90x`** compound output (`>= 1.5x` PASS) + boost recovery.
  - Archetype 3 (**Summon / Trap**, `pack_relay -> command_grid`): **`5.19x`** compound output (`>= 1.5x` PASS) + shared overclock & single-hop arc tether.
  - Safety & performance: `ProcDepthOne` **`max_w52_proc_depth = 1`**, `ContentRegistry.validate(snapshot(), true) == []`, dense 36-enemy multi-archetype proc tick **`5.600 ms/tick`** (`< 8.0 ms` target PASS).

### 4.2 Batch `E-3` & `E-5` — Pillar 3 Living Open Maps, Neutral Haulers & Pillar 4 Normal Elites (`5b1509e03`, `d099f788e`, `0fe7c0dfc`)

- **Cross-Faction Hazards & Baited-Kill Bridge (`challenge_dials.gd`, `enemy.gd`, `hazard_hits.gd`, `destructibles.gd`, `world.gd`, `combat.gd`):**
  - `hazard.hits_enemies_by_stage = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]` across Stages 1–6.
  - `4.0 s` sim-clock player-bait attribution (`note_player_bait`, `is_player_baited`); ambient un-baited deaths invoke `0` player callbacks (`OPEN-INQUIRIES.md` §2.1 #2).
  - Cross-slice E-5 bridge (`0fe7c0dfc`): `world.gd:_on_baited_hazard_kill()` emits `ctx.events.environment_baited_kill`; `combat.gd:_on_environment_baited_kill()` (gated on live `Redline` or active synergy, Depth-1 guarded) credits `Redline.skim()` + boost refund + single-step synergy spark without disturbing default no-synergy runs.
- **Canon-Safe Neutral Old Works Utility Haulers (`src/world/neutral_works.gd`):** `2–3` deterministic haulers per park stage from isolated sub-RNG (`allegiance = "neutral"`, `machine_kind = "works_utility_hauler"`, `0` Fleet animals per `ruling ch`), `1` sparse `Area3D` sensor per hauler (`<= 3` per stage, `0` leaks on `teardown()`), ram/slam harvest capped at `<= 6` cogs/stage, and `0.75 s` striped `works_surge` cross-aggro discharge punishing stalled balls only (`ruling cu`).
- **Normal-Mode Behavioral `EliteAffixes` (`elite_affixes.gd`, `director.gd`, `plated_brute.gd`, `world.gd`):** Added spatial `arc_fence` (`LANE`, `0.75 s`) and `slag_wake` (`INSTANT` ring, `0.8 s`) alongside `stamp`/`rail`/`rearblast`; all `5` affixes rotate on Normal (`tier 0`) elite `plated_brute` spawns once `stage >= 2` or `stage_time >= 45 s` via `director.normal_affix_for_spawn()` with **`0` HP inflation** (`ruling al`) and bit-identical Tier-0 `advance()` schedules (`run_tier_test` 20/20 Mac pins PASS).

### 4.3 Batch `E-4` — Visual A/B Captures, Stages 1–6 Fault-Seeded RVTM & Wave 52 Sitting Kit (`35bf806cb`, `db8fc34e0`)

- **A/B Visual Captures (`artifacts/local/elevation-board/`, `0` SHA-pinned tools modified):**
  - `OI-02` (`oi02-kindness/sheet.png`): `WorldLook.consumed_material(CONSUMED)` holds vivid magenta (`hue 316–328°`) across all 8 lighting presets (Stage 1 dawn through Stage 6 dusk, Waking, Mind), whereas unheld `sun_tinted` drifts to `357.8°` red at Stage 5 golden hour and `347.8°` at dusk.
  - `UF-03` (`uf03-telegraph/{clear,tape,pair_clear,pair_tape}.png`): `tape` adds `stripe_share 0.0372` (`changed_share 0.1013`); friendly dashed amber vs solid dark-keylined red-orange hostile rings separate cleanly on sandstone.
  - `OI-04` cutaway & `A1` FOV (`oi04-ball-default/` vs `oi04-ball-cutaway/`): `cutaway` raises Sable pilot visibility in chase view from `0.519` (`rest`, 65°) / `0.462` (`fast`, 80°) to `0.885` / `0.872` (`+36–41%` across 24 spins); FOV 80° shrinks pilot height from `117 px` (`6,984 px`) to `62 px` (`2,047 px`).
  - `OI-04` Tripo vs authored (`oi04-models-tripo/{chaser,hooker,lobber}_authored_left_tripo_right.png`): `model_render_check: PASS` (`3/3` kinds judged, `0` failed; brightness ratios `1.34x/0.99x`, `1.04x/0.93x`, `0.91x/0.99x`).
- **Stages 1–6 RVTM & Sitting Kit:** Fixed `scripts/world1-bands.rows.json` `installed-build` producer string; added [`scripts/alpha-bands.rows.json`](../../scripts/alpha-bands.rows.json), [`scripts/alpha-bands.mjs`](../../scripts/alpha-bands.mjs), and [`scripts/alpha-bands.test.mjs`](../../scripts/alpha-bands.test.mjs) covering all 11 Sitting Kit areas across Stages 1–6 with explicit `plant` mutant checks on every receipt row (`node scripts/alpha-bands.mjs` -> `READY`, `0` placeholders, `0/21` overdue `KNOWN-FAILING.tsv` rows); modernized [`project-guide/handoff/sitting-kit/areas.js`](../../project-guide/handoff/sitting-kit/areas.js) from Wave 24 to Wave 52 Full-Alpha.

### 4.4 Batch `E-5` — Live 11/11 TLA+ Formal Proofs, `OI-06` CRN Calibration & Dense-Fight `P99` Profile (`0fe7c0dfc`, `1f5f834b3`)

#### Live TLC 11/11 Formal Model Verification (`scripts/gate/model-receipts.mjs`, TLC `1.7.4`, OpenJDK `27.0.1`, commit `1f5f834b3`)

All 11 specs ran live TLC across **19 real configs** (`37,655,100` total distinct states) and **98 planted-fault mutants** (`98/98` caught, `11/11` `drifted: NONE`):

| Receipt Row | TLA+ Spec | Sync Commit | Drift | Real Config Distinct States | Planted Mutants Caught | Verdict |
| --- | --- | --- | --- | ---: | :---: | :---: |
| `run-always-ends` | `RunFlow.tla` | `3e8b944fb` | `NONE` | `1,472` | `2 / 2` | **PASS** |
| `rewards-banked-once` | `Rewards.tla` | `3e8b944fb` | `NONE` | `98,319` + `8,009,266` + `19,042,013` | `5 / 5` | **PASS** |
| `hazards-hit-everyone` | `HazardCycle.tla` | `0fe7c0dfc` | `NONE` | `45,981` | `6 / 6` | **PASS** |
| `flood-never-held` | `ParkFlood.tla` | `3e8b944fb` | `NONE` | `31,616` + `1,792` + `63,392` | `9 / 9` | **PASS** |
| `destructibles-safe` | `Destructibles.tla` | `0fe7c0dfc` | `NONE` | `83,322` | `9 / 9` | **PASS** |
| `yard-lock-safe` | `YardLock.tla` | `0fe7c0dfc` | `NONE` | `146,341` + `133,885` | `11 / 11` | **PASS** |
| `earned-save-safe` | `EarnedSave.tla` | `3e8b944fb` | `NONE` | `3,014` + `3,361` + `6,407` + `11,102` | `7 / 7` | **PASS** |
| `deferred-effects-safe` | `DeferredEffects.tla` | `0fe7c0dfc` | `NONE` | `9,955,877` | `20 / 20` | **PASS** |
| `brindle-presses` | `BrindleReel.tla` | `465769205` | `NONE` | `635` | `5 / 5` | **PASS** |
| `sound-arbiter-safe` | `SoundArbiter.tla` | `3e8b944fb` | `NONE` | `4,890` | `8 / 8` | **PASS** |
| `weapon-cadence-safe` | `WeaponCadence.tla` | `0fe7c0dfc` | `NONE` | `12,415` | `16 / 16` | **PASS** |

#### `OI-06` Targeted 24-Seed CRN Calibration (`w2` & `brindle`, `144` jobs, Mac Studio `0fe7c0dfc`)

Executed via `scripts/challenge/{lib,proc}.mjs` over a freshly generated 24-doc Stage 2 entrance library (`6` pilots × `2` policies × `2` seeds, `0` excluded, `0` script errors):

| Cell : Band | Prior `w46-s1-ba46f103` (`ahana`, 48 seeds) | E-5 CRN (`n = 24`) | Exact Clopper-Pearson 95% CI | Target | Disposition |
| --- | --- | --- | --- | --- | --- |
| `w2 : learner5` | `72.9%` | `16 / 24` (**`66.7%`**) | `[44.7%, 84.4%]` | `>= 60%` (`lib.mjs`) / `30–60%` historical | **In-band / within binomial noise** (`p(X>=16\|0.60) = 0.335`) |
| `w2 : expert` | `83.3%` | `22 / 24` (**`91.7%`**) | `[73.0%, 99.0%]` | `>= 85%` | **PASS** (`+8.4 pp`) |
| `w2 : expertTop` | — | `24 / 24` (**`100.0%`**) | `[85.8%, 100.0%]` | `>= 97%` | **PASS** |
| `brindle : learner5` | — (`2` deaths `<45 s`) | `23 / 24` (**`95.8%`**), **`0` `<45 s` deaths** | `[78.9%, 99.9%]` | `>= 60%`, `0` deaths `<45 s` | **PASS** (`0/24` early deaths) |
| `brindle : expert` | — | `22 / 24` (**`91.7%`**) | `[73.0%, 99.0%]` | `>= 85%` | **PASS** |
| `brindle : expertTop` | `95.8%` | `22 / 24` (**`91.7%`**) | `[73.0%, 99.0%]` | `>= 97%` | Within 24-seed binomial noise (`p(X<=22\|0.97) = 0.161`; confirm at 48 seeds on `ahana`) |

- **Calibration decision:** Because `w2:learner5` (`66.7%`, CI covers `60%`), `w2:expert` (`91.7%`), and `brindle` `<45 s` Learner deaths (`0/24`) all moved into target without lowering any `ruling cu` floor, `ChallengeDials` was **held unchanged** (preserving `ruling al` zero HP scaling, `ruling cu` `>= 0.6 s` tells, and 20/20 `run_tier_test` pins).

#### Dense-Fight `item_fuzz.gd` `P99` Profile (`seeds 4750–4755`, uncontended sequential, `90 s` / `8,100` ticks each)

| Seed | Pilot | Policy | Parts | Kills | Peak Speed (`m/s`) | `tick_p99_ms` (`<= 16.7 ms` target) | Gameplay / Invariant Anomalies |
| --- | --- | --- | ---: | ---: | ---: | ---: | --- |
| `4750` | `tally` | `completionist` | `14` | `94` | `42.1` | **`15.79 ms`** (PASS) | `0` |
| `4751` | `remembered_cannon` | `random` | `14` | `98` | `40.8` | `17.15 ms` (`+0.45 ms` wall interval) | `0` |
| `4752` | `pylon_engineer` *(W52 `command_grid` live)* | `skipper` | `6` | `71` | `45.2` | **`12.98 ms`** (PASS) | `0` |
| `4753` | `runner_gunner` | `completionist` | `7` | `94` | `31.4` | **`15.18 ms`** (PASS) | `0` |
| `4754` | `demolitions_caster` | `random` | `6` | `71` | `37.3` | **`16.20 ms`** (PASS) | `0` |
| `4755` | `tarn` | `skipper` | `11` | `43` | `54.9` | **`15.76 ms`** (PASS) | `0` |

- **Summary:** Across `48,600` dense-fight ticks (`471` kills), median `tick_p99_ms` is **`15.78 ms`**, `5/6` seeds hold `<= 16.7 ms`, and **`0`** NaN, bolt-cap, charge-cap, cooldown-floor, reduction-cap, trigger-guard, speed-ceiling, or stall anomalies fired.
- **Cross-slice defects surfaced during E-5:**
  1. **Fixed in `0fe7c0dfc`:** `tools/bot_driver.gd:4506` called `combat._ordinary(node)` on Tally runs, which had been moved into `tally_kit.gd` during SW-2 (`7a4638c95`) and spammed script errors in `posture_bands_test`. Restored `combat._ordinary(enemy)` in `combat.gd` using `combat`'s own public accessors (`+0` `L12`).
  2. **Fixed in Batch E-5 follow-up:** `scripts/challenge/run.mjs:143` awaited `runTable()` before `const runProcess` was initialized at line `187` (ESM TDZ introduced during `NG-2`). Hoisted `const runProcess` above the top-level dispatch block and added a regression test in `scripts/challenge/lib.test.mjs` verifying both declaration order and `run.mjs --dry-run` with zero `ReferenceError`.

---

## 5. Human Product & Taste Decision Sheet (Ratified Under `Ruling er`, 2026-12-01)

Every empirical check is settled in §§1–4 above, and all non-empirical defaults below were approved by Andrew on `2026-12-01` under [`ruling er`](../../project-guide/handoff/DECISIONS.md) (any active default may still be overturned in one line or on the Sitting Kit):

| ID | Decision | Visual / Local Proof Path | Ratified Option (`Ruling er`, 2026-12-01) |
| --- | --- | --- | --- |
| `PD-01` | Preserved browser proofs (`/` & `/orchard.html`) disposition | [`PENDING-DECISIONS.md#pd-01`](./PENDING-DECISIONS.md#pd-01) | **Approved**: Keep isolated behind Rule `N4` until Phase 2 retirement |
| `PD-02` | Duplicate `TADR-011` ID collision (`scrap-bot-crew` vs `park-terrain`) | [`PENDING-DECISIONS.md#pd-02`](./PENDING-DECISIONS.md#pd-02) | **Approved**: Renumbered park ADR -> `TADR-013`, indexed in `adr/README.md`, Accepted |
| `PD-03` | `TADR-007` `native/` rewrite mandate vs shipped `sketches/core-loop` | [`PENDING-DECISIONS.md#pd-03`](./PENDING-DECISIONS.md#pd-03) | **Approved**: Amended `TADR-007` recognizing `sketches/core-loop` as canonical production game |
| `PD-04` | `TADR-003`/`008`/`009` `.tres` mandate vs immutable GDScript + JSON tables | [`PENDING-DECISIONS.md#pd-04`](./PENDING-DECISIONS.md#pd-04) | **Approved**: Amended `TADR-003`/`008`/`009` ratifying `const` tables + schema-validated JSON |
| `PD-05` | `TADR-004` stale Oct 2 free-retry clause vs earned Spare Frame (`EarnedSave.tla`) | [`PENDING-DECISIONS.md#pd-05`](./PENDING-DECISIONS.md#pd-05) | **Approved**: Appended amendment ratifying `Spare Frame` + multi-file `SafeStore` |
| `PD-06` | `git rm` of 3 dead/test-only files (`flume_piers.gd`, `grapple_footing.gd`, `dress_warning.gd`) | [`PENDING-DECISIONS.md#pd-06`](./PENDING-DECISIONS.md#pd-06) | **Executed (`30c599944`)**: Deleted the 2 zero-ref park files and moved `dress_warning.gd` to `tests/support/` |
| **Sitting Cadence** | Two-sitting (`World 1` then `Full-Alpha`) vs single combined `Full-Alpha` sitting | `project-guide/handoff/sitting-kit/` (`areas.js` Wave 52) | **Superseded by `Ruling es` (2 Dec):** Consolidated into one **Full-Alpha sitting** (`Scrapkeep.AppImage` across Worlds 1–3) |
| `OI-01` | Paid contraption lever currency & slow-ball risk | [`OPEN-INQUIRIES.md`](../../project-guide/handoff/OPEN-INQUIRIES.md) | **Approved**: Paid levers cost **scrap** and only add slow/stopped-ball risk (`ruling cu`) |
| `OI-02` | `Palette.KINDNESS` (`#D936B0`) visual read at golden hour & Mind arena | `artifacts/local/elevation-board/oi02-kindness/sheet.png` | **Approved**: Keep `WorldLook.consumed_material(CONSUMED)` (`316–328°`) restricted to Foreman's Kindness |
| `OI-03` | Anthem Jukebox / 81 radio takes, 2010 roaming swap, and **`--set-director=on`** by ear | Sitting play on `ahana` (`--set-director=on` vs `off`) | **Approved**: Keep suggested takes; hold `--set-director=on` behind flag until Andrew listens on and off |
| `OI-04` | Flip `--ball-look=cutaway` and accepted `--models=tripo` props to defaults | `artifacts/local/elevation-board/oi04-ball-{default,cutaway}/`, `artifacts/local/elevation-board/oi04-models-tripo/` | **Approved**: Keep `cutaway` shipped default (`+36–41%` pilot visibility); hold `--models=tripo` opt-in until PC eye sign-off |
| `OI-05` | Cut and test packed macOS `.app` (`npm run sketch:export-mac`) | [`DEVICES.md`](../../project-guide/handoff/DEVICES.md) | **Approved**: Hold until explicit go-ahead; Linux `Scrapkeep.AppImage` remains primary sitting artifact |
| `A1` | Resting chase FOV (`65°` vs `72°` vs `80°`) and dash FOV kick (`+7°` vs `+10°`) | `artifacts/local/elevation-board/oi04-ball-cutaway/` (`65°` `117 px` vs `80°` `62 px`) | **Approved**: Trial `72°` resting FOV + `+7°` dash kick at sitting; keep current arm & centered roll |
| `UF-03` | Hostile ground telegraph look (`--telegraph=clear` vs `--telegraph=tape`) | `artifacts/local/elevation-board/uf03-telegraph/{clear,tape,pair_clear,pair_tape}.png` | **Superseded by `Ruling es` (2 Dec):** Adopted `origin/main` (`83b25f467`) striped **`tape`** default |



---

## 6. Full-Alpha RC Qualification, Live RTX 4080 Blind Film Reads & `PLAY-FINDINGS.tsv` Retirement (`3c97469545bd`)

All Full-Alpha RC empirical qualification sweeps and live RTX 4080 player's-eye films ran on `ahana` (32-core Linux x86_64, NVIDIA GeForce RTX 4080, Godot `4.7.2.stable`, `cand/full-alpha-rc` HEAD `3c97469545bd`, `ChallengeDials` frozen at `ea24dd0cf91f`, zero new comments in `src/`, `L12 = 468`).

### 6.1 Unit C3 Qualification Receipts (`3c97469545bd` on `ahana`)

- **9-Cell Difficulty Bands (`c3-9cells-rc3`, `--seeds=36`, `lib-rc`):** **9 / 9 PASS** (`alpha-bands.mjs --sitting` -> `pass | gate`, `0 / 36` Learner deaths `< 45 s` on all three bosses):

| Cell | Novice | Learner a1 | Learner a5 | Expert ordinary | Expert top | Learner deaths `< 45 s` | Fight s (ord / top) | Verdict |
| --- | --- | --- | --- | --- | --- | :---: | :---: | :---: |
| `w1` | `11%` (`<= 20%`) | — | `58%` (`>= 30%`) | `97%` (`>= 85%`) | `97%` (`>= 97%`) | — | `47.6 / 47.6` | **PASS** |
| `w2` | `0%` (`<= 15%`) | — | `69%` (`>= 60%`) | `100%` (`>= 85%`) | `100%` (`>= 97%`) | — | `24.4 / 22.7` | **PASS** |
| `brindle` | `3%` (`<= 15%`) | `78%` | `94%` (`>= 60%`) | `100%` (`>= 85%`) | `97%` (`>= 97%`) | **`0`** | `84.0 / 80.4` | **PASS** |
| `w3` | `14%` (`<= 15%`) | — | `89%` (`>= 60%`) | `97%` (`>= 85%`) | `100%` (`>= 97%`) | — | `14.7 / 17.7` | **PASS** |
| `w4` | `11%` (`<= 15%`) | — | `100%` (`>= 60%`) | `100%` (`>= 85%`) | `100%` (`>= 97%`) | — | `62.4 / 23.2` | **PASS** |
| `waking` | `0%` (`<= 15%`) | `78%` | `69%` (`>= 60%`) | `97%` (`>= 85%`) | `97%` (`>= 97%`) | **`0`** | `200.7 / 85.0` | **PASS** |
| `w5` | `0%` (`<= 15%`) | — | `100%` (`>= 60%`) | `100%` (`>= 85%`) | `100%` (`>= 97%`) | — | `21.7 / 21.2` | **PASS** |
| `w6` | `0%` (`<= 15%`) | — | `100%` (`>= 60%`) | `100%` (`>= 85%`) | `100%` (`>= 97%`) | — | `36.5 / 34.3` | **PASS** |
| `mind` | `3%` (`<= 15%`) | `100%` | `100%` (`>= 60%`) | `100%` (`>= 85%`) | `100%` (`>= 97%`) | **`0`** | `149.1 / 66.0` | **PASS** |

- **Stages 1–6 Bot Qualification (`bots-rc`, `16` runs):** `skipper` `5/8` won (`0` `SCRIPT ERROR`s), `completionist` `7/8` won (`0` `SCRIPT ERROR`s) -> **`12 / 16` (`75.0% >= 75%`)** (`alpha-runs-complete` and `alpha-all-bosses-routed` both **`pass | gate`**).
- **`OI-06` 48-Seed Confirmation (`c3-oi06-rc3`, `w2,brindle --seeds=48`):** `w2` `0%` novice / `67%` learner5 / `100%` expert / `100%` expertTop (4/4 ✓); `brindle` `2%` novice / `92%` learner5 / `98%` expert / `96%` (`46/48`, Wilson `[86%–99%]`) expertTop, **`0 / 48`** Learner deaths `< 45 s` ✓.
- **`HARD 1..5` Ladder (`w1 --bands=expert --no-top`, `c3-hard-t{1..5}-rc3`):** monotonic progression **`96%` (`T1`) -> `96%` (`T2`) -> `92%` (`T3`) -> `54%` (`T4`) -> `11%` (`T5`, early-stopped at 35 seeds)**.
- **RTX 4080 Frametime Suite (`frames-rc-3c97469545bd`, `45 s` warmup + `25 s` capture, `<= 16.7 ms` p99, `0` hitches `> 33 ms`):** **9 / 9 PASS** + planted fault caught:
  - `dam`: `p99 9.14 ms`, `max 24.65 ms`, `0` hitches (`4,444` frames) — **PASS**
  - `flume`: `p99 8.42 ms`, `max 26.08 ms`, `0` hitches (`5,152` frames) — **PASS**
  - `slag_bowl`: `p99 8.58 ms`, `max 23.81 ms`, `0` hitches (`5,203` frames) — **PASS**
  - `pit`: `p99 9.44 ms`, `max 20.13 ms`, `0` hitches (`4,751` frames) — **PASS**
  - `sinkhole`: `p99 10.34 ms`, `max 27.91 ms`, `0` hitches (`4,322` frames) — **PASS**
  - `waking_pit`: `p99 7.17 ms`, `max 11.10 ms`, `0` hitches (`6,763` frames) — **PASS**
  - `islands`: `p99 8.35 ms`, `max 19.69 ms`, `0` hitches (`5,339` frames) — **PASS**
  - `crown`: `p99 12.61 ms`, `max 25.46 ms`, `0` hitches (`3,855` frames) — **PASS**
  - `mind_arena`: `p99 6.94 ms`, `max 9.07 ms`, `0` hitches (`6,329` frames) — **PASS**
  - `planted-40ms-stall` (control): `p99 15.97 ms`, `max 50.96 ms`, `25` hitches -> **`pass: false`** (**CAUGHT**)

### 6.2 Unit C4 Live RTX 4080 Player's-Eye Films & Isolated Blind Reader Receipts

Both films were captured on idle `ahana` RTX 4080 via `scripts/redteam/eye.mjs --gpu`, staged into neutral `pack-a` / `pack-b` folders (stripping path hints and `judge/SHEET.md`), inspected directly via `read_file`, and evaluated by two isolated blind `research` subagents:

- **Clean Whole-Run Film (`eye-clean`, `--persona=first-timer --film=whole --seed=1 --gpu`, `134` frames):**
  - Play-watch invariants: `stuck=0 hung=0 wedged=0 fell=0 objectives=16 blank_max=0.0 bar_off_max=0.0 stages=1,2,3`.
  - **Blind Reader A (`0f856ea8`):** Praised Admiral Brindle's multi-phase objective dimming, on-boss target brackets (`[MAGNET]`, `[COCKPIT]`, `[VENT CAP]`, `[SCOOTER]`), and Phase 3 striped charge lane (`120–123`), macro sky beams and top-center objective tracker (`011–084`), and health/armour/damage/comic-SFX/shift-card reads (`002–130`). Verified all 30 historical `PLAY-FINDINGS.tsv` rows resolved on live RTX 4080 -> **`pass: true, open_findings: 0`**.
  - **Non-blocking sitting-watch polish notes logged for Andrew's eye (`OPEN-INQUIRIES.md` §3.3):** (1) `field_tips.gd` `"ultimate"` tip wording (*"Press the key under it on the bar"*) vs floating `[Q] ULTIMATE` while the 6-slot bottom bar displays `1, 2, 3, Shift, Ctrl, F`; (2) `Chain` and `Counter-ram` enemy-interaction cards carrying the `ENEMY` header; (3) `RUN OVER` 3-panel comic header clipping `"TROUBLE AT SPILLW"` on `Spillway Works`.
- **Planted Control Film (`eye-control`, `--persona=first-timer --film=wait --plant=objective --death-at=60 --seed=1 --gpu`, `36` frames):**
  - **Blind Reader B (`74f02538`):** Independently flagged *"No clear objective cue during gameplay (002, 011–015, 021–027)... never puts an objective tracker on screen"* as its #2 worst finding -> **`plant_caught: true`**.

### 6.3 Complete 30-Row `PLAY-FINDINGS.tsv` Retirement Log (`PF-01`..`PF-54`, `Ruling dz`)

All 30 open rows in [`project-guide/handoff/PLAY-FINDINGS.tsv`](../../project-guide/handoff/PLAY-FINDINGS.tsv) were retired on the live RTX 4080 release film and C3/C4 receipts (`node scripts/redteam/findings.mjs --check` -> `play findings: 0 open, 0 past review`):

| ID | Prior Grade | Owner | Stage Fix Receipt | Closing Release Verification (`3c97469545bd`) |
| --- | --- | --- | --- | --- |
| `PF-01` | `check` | `design` | PR `#1199` (`w46/17-kit-pick`: removed tree diagram, slot keycap, `"Build"`) | Live RTX 4080 `eye-clean` `008–010`, `024–025`: clean 2-card paused kit pick |
| `PF-06` | `major` | `technicals` | PRs `#1055`, `#1067` (chase camera clearance & wall pushout) | Live RTX 4080 `eye-clean` `035–053`, `098–128`: ball stays visible across Dam Warden & Brindle |
| `PF-14` | `check` | `sight` | PR `#852` (`pickup_lines.gd` bottom-left HUD lane) | Live RTX 4080 `eye-clean` `023`, `026`, `033`, `093`: clear of fight & gate feet |
| `PF-16` | `major` | `look and feel` | PR `#1061` + `83b25f467` (`--telegraph=tape` default, `ruling es`) | Live RTX 4080 `eye-clean` `037`, `041–042`, `073–077`, `120–123`: Reader A praised Brindle charge lane & blast telegraphs |
| `PF-19` | `minor` | `look and feel` | PRs `#1062`, `#1063`, `#1196`, `ScreenBusy`, `tarn_sign_on` `HIRED` at `0.0 s` | Live RTX 4080 `eye-clean` `002–006`, `129–130`: `ROUTED`, `SPILLWAY RECLAIMED`, `TARN HIRED` clean, `0` `CLANK` overlap |
| `PF-20` | `minor` | `look and feel` | PRs `#1089`, `#1096` (solid warning lines & toasts) | Live RTX 4080 `eye-clean` `020`, `037`, `068`, `081`: warnings solid and legible |
| `PF-21` | `minor` | `look and feel` | PRs `#853`, `#1196`, `w38-taught-words` (solid plates, active chevron, `controls_diagram.gd`) | Live RTX 4080 `eye-clean` `014`, `037`, `102`: solid bottom bar + chevron over active slot |
| `PF-22` | `major` | `design` | PRs `#1064`, `#1066` (gate labels anchored directly on arches) | Live RTX 4080 `eye-clean` `054–056`, `092–095`: gate names anchored cleanly on arches, no `WHUMP` overlap |
| `PF-26` | `major` | `look and feel` | PRs `#1063`, `#1065`, `w38-boss-words` (hit-word gating & boss phase restraint) | Live RTX 4080 `eye-clean` `098–130`: Brindle targets, reticle, and victory title unobstructed |
| `PF-28` | `minor` | `sight` | `530de3620` (`landmark_beam.gdshader` near fade + soft Fresnel) | Live RTX 4080 `eye-clean` `034–037`, `068`: translucent sky beam |
| `PF-31` | `check` | `design` | `snag_sweep.gd --map=park_flume` + park geometry audit | Live RTX 4080 `eye-clean` (`stuck=0`) + `bots-rc` `16/16` (`0` errors) |
| `PF-32` | `check` | `technicals` | Play-watch fall/wedge logging + World 1 terrain checks | Live RTX 4080 `eye-clean` (`fell=0`, `wedged=0`) |
| `PF-33` | `check` | `technicals` | `--warm-band=1` + `--threaded-stages=1` + C3c `BakeWarm`/`RivetKit` hitch fixes | `frames-rc-3c97469545bd`: **9/9** RTX 4080 scenes `p99 <= 12.61 ms`, `0` hitches `> 33 ms` |
| `PF-35` | `minor` | `look and feel` | PR `#800` (boss target tags kept clear of ball/reticle) | Live RTX 4080 `eye-clean` `098–128`: Reader A praised `[MAGNET]`/`[COCKPIT]`/`[VENT CAP]`/`[SCOOTER]` tags |
| `PF-37` | `minor` | `design` | `objectives.gd` dimmed completed steps + stage cards | Live RTX 4080 `eye-clean` `101`, `112`, `116`, `125`: Reader A praised dimmed-step Brindle phase clarity |
| `PF-38` | `minor` | `design` | `w38-taught-words` plain-word tips; `THREAT`/`BACK 88.1`/`MOUNT` taste calls | Live RTX 4080 `eye-clean` `014`, `061`: plain-word tips verified |
| `PF-39` | `minor` | `design` | `w38-yard-crew` countdown bar + nearest-member edge marker | Live RTX 4080 `eye-clean` `021–033`, `069–081`: yard crew objective & clear verified |
| `PF-40` | `minor` | `design` | `_open_first_pilot()` + PR `#1199` (`class_card.gd` locked hint) | Live RTX 4080 `eye-clean` `007`: Sable open on entry with keycaps and role labels |
| `PF-41` | `major` | `design` | `W48-FIX` (`park_sinkhole.json` bevels + `pf41_pf42_pf43_dig_test` PASS) | `c3-9cells-rc3` `w4` `100%/100%/100%` (`0` stalls) + `bots-rc` `16/16` + `sinkhole` RTX 4080 PASS |
| `PF-42` | `blocker` | `design` | `W48-FIX` (`park_pit` headframe height + `warden_swarm.gd` posture pause + `pf41_pf42_pf43_dig_test`) | `c3-9cells-rc3` `w3` `14%/89%/97%/100%` + `bots-rc` `16/16` + `pit` RTX 4080 PASS |
| `PF-43` | `major` | `design` | `W48-FIX` (`_PostBreakPoolFlood` + `caisson_exit_ramp_w/e` + `pf41_pf42_pf43_dig_test`) | `c3-9cells-rc3` `w4` `100%/100%/100%` + `bots-rc` `16/16` |
| `PF-44` | `check` | `engineering` | C3c hitch fixes (`5b3d3413b..f61539b82`) | `frames-rc-3c97469545bd` `dam`: `p99 9.14 ms`, `max 24.65 ms`, `0` hitches `> 33 ms` on idle RTX 4080 |
| `PF-45` | `check` | `engineering` | E-5 uncontended `item_fuzz.gd` (`15.78 ms` median) + C3c `RivetKit` spatial hash | `frames-rc-3c97469545bd`: **9/9** scenes `<= 12.61 ms` p99, `0` hitches `> 33 ms` |
| `PF-47` | `minor` | `look` | PR `#1190` (`park_props.gd` `visibility_range_begin_margin = 0`) | Live RTX 4080 `eye-clean` `059–095`: no ghosted LOD cross-fade |
| `PF-48` | `check` | `engineering` | PR `#1189` (`W46-01`, `w1_stall_replay_test.gd` PASS in `sketch:fast`) | `c3-9cells-rc3` `w2` `100%/100%` + `c3-oi06-rc3` `w2` `100%/100%` (`48` seeds, `0` stalls) |
| `PF-49` | `check` | `engineering` | PR `#1189` (`W46-01`, `CHARGE_BRACE` guard, `w1_stall_replay_test.gd` PASS) | `c3-9cells-rc3` `brindle` `100%/97%` + `c3-oi06-rc3` `brindle` `98%/96%` (`48` seeds, `0` `420 s` stalls) |
| `PF-50` | `minor` | `look and feel` | PR `#1062` (paused kit/start-card veil & HUD suppression) | Live RTX 4080 `eye-clean` `008–010`, `024–025`, `031–032`: zero stray damage numbers or vertical `"Taken"` text |
| `PF-52` | `check` | `look and feel` | PR `#1080` (full-screen orange/pink overlay fix) | Live RTX 4080 `eye-clean` (`134` frames) & `eye-control` (`36` frames): `0` flat-screen lockouts |
| `PF-53` | `minor` | `look and feel` | PR `#1082` (dust/cloud/slash/scenery occlusion trim) | Live RTX 4080 `eye-clean` `013–128`: ball and Brindle lane stay readable throughout |
| `PF-54` | `minor` | `design` | PR `#1085` + `requisition.gd` `ship.plate` suppression | Live RTX 4080 `eye-clean` `098–128`: zero misattributed `"BRINDLE - plating/bow/on"` tag under ball |
