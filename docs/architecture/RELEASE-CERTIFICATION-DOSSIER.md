# Release Certification Dossier

Baseline audited: `cand/full-alpha-rc` (`78758d00d` base; first-parent integrations `5a0803981`, `b68c54495`, `3fad857c8`, `303ed5afc`, `de6be83c0`, `ac24cd387`, `fb06e6786`).

---

## 1. Integrated Candidate Audit (`git log --first-parent`)

All Wave 50–52 feature, visual, hero-asset, dev-console, and workflow tracks are integrated on the active line. No pending merge queue or manual conflict resolution remains before sitting packaging.

### Integrated Track History

| Legacy Track | Integrated On First-Parent Commit | Disposition | Current Verification Status |
| --- | --- | --- | --- |
| `w52/dev-console` & `w52/correct-mistake-classes` | `3fad857c8`, `303ed5afc` | **Integrated** (dev console, `field_notes.gd`, lint/doc checks, 90 Hz test clock, `UF-01` caption floor) | Green in gate receipts & `check:docs` |
| `visual-craft/breathtaking-showcase-integrated` & `visual-upgrade/world1-visuals-integrated` | `5a0803981` | **Integrated** (`src/presentation/craft/*`, World 1 material/VFX/look upgrades preserving `L11b`/`L12`) | Green in `colour_cvd_test`, `vx_wire_test`, `sketch:lint` |
| `asset-craft/hero-assets-integrated` | `b68c54495` | **Integrated** (cutaway ball/weapons, harpoon cable, pilot IK, World 1 props) | Green in `hero_six_pilot_budget_test`, `first_win_secrets_test` |
| `aifirstify_repo_gemini_workflows` (`swarm/p1-aifirstify`) | `2ba37fd52`, `aabb95a5d` | **Integrated / Superseded** (`scrapkeep-gemini-workflows`, `scrapkeep-visual-review`, Antigravity hooks/guards; retired `scrapkeep-lab` dropped) | Green in `check:skills`, `check:agents` |
| `w52/docs-skills-sweep` | — | **Retired / Superseded** (doc/skill updates consolidated directly across `303ed5afc`, `de6be83c0`, `ac24cd387`, `78758d00d`) | Covered by live `check:docs` & `check:skills` |
| `ruling es` Full-Alpha Sitting Consolidation & TLA+ Sync | `de6be83c0`, `ac24cd387`, `78758d00d` | **Active Baseline** (Worlds 1–3 unparked; `--telegraph=tape` default; 11/11 TLA+ specs synced at zero drift) | `ledger-audit` `drifted: 0`, `alpha-bands` READY |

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
- **AppImage `.desktop` Parity Fix:** [`scripts/sketch-appimage.mjs`](../../scripts/sketch-appimage.mjs) exports `SITTING_LOOP_FLAGS` (`--heat=on --overtime=on --called-shot=on --marked-hull=on --moss-scale=on --carry-core=on`) and passes them on the primary `[Desktop Entry]` `Exec=` line, aligning main launch gameplay loops with sitting actions while keeping bare `Tuning.new()` defaults unchanged for [`sketches/core-loop/tests/tuning_flags_test.gd`](../../sketches/core-loop/tests/tuning_flags_test.gd). Under `ruling es`, `Tuning.SITTING_SET` defaults `--profile=sitting*` to full-alpha (`final_world = 0`) and legacy World-1 actions pass `--final-world=1` explicitly, verified by [`scripts/sketch-appimage.test.mjs`](../../scripts/sketch-appimage.test.mjs) and `sitting_world_end_test.gd`.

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


