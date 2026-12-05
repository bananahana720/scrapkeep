# Scope of unit C28, round 61

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C28: src/core stops loading higher layers: death_cause and Parts.bind_run (LEAD-155)

**Why.** This unit removes two of the ten upward pairs on the L20 list in scripts/sketch-lint.baseline.json: `src/core/death_cause.gd -> src/combat/rogue.gd` (baseline line 561) and `src/core/run_state.gd -> src/build/parts.gd` (line 564). Both are small, behaviour-identical moves of a fact to an owner in core, which is TADR-014's third way out. No new file and no new layer. The binding move changes no logic. The death-line names stay the same strings. Neither change touches a file a formal model covers, so no model needs to run. Correction to the brief: the layer rule is L20 (`lintL20`, scripts/sketch-lint.mjs:1686), not L23. L23 checks for screen and drawing classes under src/core, and its only baseline entry is `src/core/word_budget.gd`. The L20 list holds 249 entries at the tip and drops to 247.

**Files it would change.**
- sketches/core-loop/src/core/death_cause.gd
- sketches/core-loop/src/combat/rogue.gd
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/src/core/run_tier.gd
- sketches/core-loop/src/build/parts.gd
- sketches/core-loop/src/build/stat_cache.gd
- sketches/core-loop/src/core/run_state.gd
- sketches/core-loop/tools/test_batch_driver.gd
- sketches/core-loop/tests/invariant_guards_test.gd
- sketches/core-loop/tests/stat_cache_test.gd
- sketches/core-loop/tests/run_tier_test.gd
- scripts/sketch-lint.baseline.json

**Searches it ran.**
- git grep -n -P 'death_cause|bind_run|_run_ref|static var' TIP -- src/core/death_cause.gd src/core/run_state.gd -> run_state.gd has 3 hits, lines 193, 1034 and 1383, each `load("res://src/build/parts.gd").bind_run(self)`. death_cause.gd holds no static var.
- git grep -n -P 'parts\.gd|\bParts\b' TIP -- src/core/run_state.gd -> 3 hits, the same three bind_run lines. run_state.gd has no other use of parts.gd.
- git grep -n -P '_run_ref|_bound_run|\b_run\(' TIP -- src/build/parts.gd -> 5 hits, lines 287, 291, 294, 298 and 317. The static WeakRef is read only by `active_tier()` and cleared in `reset_for_tests()`.
- git grep -n -P '\bactive_tier\b' TIP -- sketches/core-loop scripts -> 10 hits. The readers: parts.gd:357 (`row`), 456 (`def_at`), 467 (`def`), 668 (`offer_ops` passes it as a Callable that part_offers.gd:495 calls), and stat_cache.gd:29. No test calls Parts.active_tier.
- git grep -n -P '\bbind_run\b' TIP -- . -> 3 src sites in run_state.gd and 5 test sites: run_tier_test.gd:418, plus stat_cache_test.gd:230, 266, 303 and 346. The other hits are frozen sweep pages (core.md, boss-movement-build.md) and the pool row.
- git grep -n -P 'active_tier|bind_run|_run_ref|bare RunState|stand-in' TIP -- tests -> the binding guard is pinned only by invariant_guards_test.gd:154, `Parts._run_ref.get_ref() == live`. That file uses Parts nowhere else; it is preloaded on line 12.
- git log -S 'held.get("events")' -- src/build/parts.gd -> b12465e84 added the guard so that a bare RunState (one with no event bus) never takes the tier binding from a live run.
- git grep -n -P 'DeathCause\.\w+' TIP -- sketches/core-loop -> line() is called once in src, at flow.gd:1299, plus 17 calls in death_cause_test and 2 in experimental_live_game_test. memo() is called at screens.gd:452 and 479. death_tips.gd reads row_id and MIXED.
- git grep -n -P 'Rogue\.ROWS|rogue\.gd"\)\.ROWS' TIP -- sketches/core-loop -> 2 readers of the name field: death_cause.gd:87-88 and combat.gd:4513-4514 (`kind_label`, used only by dev/dev_fight.gd:59 and dev_boundaries_owners_test:111). No test reads a rogue row's name. The other readers use has/keys/world/anthem/crew/half_height.
- git grep -n -P '\.row\b' TIP -- src (excluding .row()) -> nothing reads a rogue body's row.name (hits are dev_console, ambient_life and ambient_pool only). rogue.gd reads row.hp, attacks, radius, half_height, bpm, anthem and crew, never name.
- git grep -n -P 'Gate Crane No|Haul Skip No|Cable Tender No' TIP -- sketches/core-loop -> in code, the only home is rogue.gd:17/19/21. The rest are design pages, sound json, the registry and blender notes, plus test expectations in death_cause_test:42,43,82 and flow_sequence_pin_test:39.
- git grep -n -P 'L23|L20' scripts -> L20 lives at sketch-lint.mjs:1686 with baseline key L20 at baseline.json:434. A listed pair that stops offending fails with 'no longer offends: remove from baseline' (sketch-lint.mjs:589/616). The list is written by `npm run sketch:lint -- --write-baseline`, never by hand (TADR-014 decision 4). L20 has 249 entries.
- git grep -n -P 'L20|upward pair|LAYERS' scripts tests tools (excluding the lint and its baseline) -> only fixture tests in sketch-lint.test.mjs. No GDScript guard test and no count pin on the real list.
- sketch-lint.mjs lintL14 (lines 1287-1340) -> any mutable static var must be cleared in a reset that test_batch_driver.gd _reset() calls directly. The driver preloads ChallengeDials (line 3) but not RunTier.
- run_tier.gd preloads only core/challenge_dials.gd and core/director_cards.gd. parts.gd already preloads RunTier (line 4) and run_state.gd already preloads RunTier (line 7), so the move creates no preload cycle. pilot_story, lore_rows and event_kinds load only core, so combat.gd preloading death_cause.gd creates no cycle either.
- prim_census_test.gd:90 `.map(PrimCensus.describe)` on a preload const -> precedent that `RunTier.active_tier` works as a Callable.
- new_world_cost_test pins parts.gd:1 and run_tier.gd:1 world sites. The moved code has no world literals, so those pins do not move.
- .agents/skills/scrapkeep-verify-formal/SKILL.md covers flow.gd, game.gd, progress.gd, run_store.gd, combat.gd (its queues only) and others. None of run_state.gd, run_tier.gd, parts.gd, stat_cache.gd, death_cause.gd or rogue.gd is covered, and combat.gd's kind_label is not a queue.
- STRUCTURE-SWEEP.md unit table -> the comment slices so far are a (T28), b (T29), r (T30), c (T31) and p without park_ (T32, in flight). T35's letter is not named yet.
- git grep -n -o 'run_state.gd:\d+' ROSTER-LOOK.md -> cites at lines 21 and 33 only. C28 edits run_state.gd in place without changing its line count.

**Parts.**
- **1. The tier binding moves from Parts (build) to RunTier (core).** In src/core/run_tier.gd, add `static var _run_ref: WeakRef` plus `static func bind_run(run)` and `static func active_tier() -> int`, both moved verbatim from parts.gd:286-299, guard included. Add `static func reset_for_tests() -> void: _run_ref = null`. In src/build/parts.gd, delete `_run_ref`, `bind_run` and `active_tier`, and drop the `_run_ref = null` line from `reset_for_tests`. Call `RunTier.active_tier()` at the old lines 357 (`row`), 456 (`def_at`) and 467 (`def`). In `offer_ops`, write `"active_tier": RunTier.active_tier`. In src/build/stat_cache.gd, add `const RunTier := preload("res://src/core/run_tier.gd")` and change line 29 to `RunTier.active_tier()`. In src/core/run_state.gd, change lines 193, 1034 and 1383 to `RunTier.bind_run(self)`; the const already exists at line 7 and the line count does not change. In tools/test_batch_driver.gd, add `const RunTier := preload("res://src/core/run_tier.gd")` and call `RunTier.reset_for_tests()` next to `ChallengeDials.reset()` at line 195, which L14 requires. Tests: invariant_guards_test.gd:154 reads `RunTier._run_ref.get_ref() == live`; delete its now-unused Parts preload (line 12) and add a RunTier preload. stat_cache_test.gd:230/266/303/346 call `RunTier.bind_run(...)`; RunTier is already preloaded there. run_tier_test.gd:418 calls `RunTier.bind_run(game.run)`; RunTier is already preloaded at line 23. Behaviour is identical, including the bare-run guard.
- **2. The rogue names move from Rogue.ROWS (combat) to DeathCause (core).** In src/core/death_cause.gd, delete `const Rogue := preload("res://src/combat/rogue.gd")`. Add `const ROGUES := {"rogue_crane": "Gate Crane No. 14", "rogue_skip": "Haul Skip No. 31", "rogue_tender": "Cable Tender No. 7"}` beside `BOSSES`, the existing name table for the death line. `_who` then reads `ROGUES.has(source)` / `String(ROGUES[source])`. In src/combat/rogue.gd, delete the `"name": ...` field from each of the three ROWS rows; the edits stay inside lines 17, 19 and 21. In src/combat/combat.gd, add `const DeathCause := preload("res://src/core/death_cause.gd")`. `kind_label` reads `DeathCause.ROGUES` in place of `Rogue.ROWS[kind].name`. combat.gd still uses Rogue elsewhere. Every string stays the same, so nothing a player sees changes. The callers are not handed the name. Rejected: the only src caller is flow.gd, which is core and formal-covered; a hand-in would widen line() and flow.setup, touch game.gd, and change 19 test calls. Moving the whole ROWS table to core as a new file was also rejected: it moves about 17 reader files for one field.
- **3. The lint baseline.** Run `npm run sketch:lint -- --write-baseline` once both pairs are gone. Check that the diff to scripts/sketch-lint.baseline.json removes exactly two L20 lines: `src/core/death_cause.gd -> src/combat/rogue.gd` and `src/core/run_state.gd -> src/build/parts.gd`. Then `npm run sketch:lint` passes.

**Left, with reasons.**
- The four run_state.gd loads of panels.gd, consumables.gd, trade_pockets.gd and pocket_draw.gd. They go with CORE-06.
- The worlds.gd loads of boss.gd, mind.gd and waking.gd, which are table data.
- The shift_board.gd -> parts.gd name lookup. It is reached through progress.gd, which a formal model covers, and a hand-in would widen three signatures.
- scripts/sketch-lint-words.mjs: do not add ROGUES to death_cause's consts. rogue.gd was never a words source, so listing it would put names under the word rules for the first time, which is a check change outside this unit. Add it only if sketch:lint itself demands it.
- TADR-014's context paragraph at line 66 ('run_state.gd loads eight scripts above it') describes the state on a named commit and is history; do not edit it. The frozen sweep pages core.md and boss-movement-build.md, which cite bind_run, are on dated-records.json's frozen list; never edit them.
- The LEAD-155 pool row and STRUCTURE-SWEEP.md records belong to the Gate, not the writer.
- Do not make the run_tier setter push the tier, the way it does for ChallengeDials.set_rung. A bare RunState's reset would then take the binding, which changes the guard that b12465e84 added and invariant_guards_test pins.

**Done looks like.** The unit is done when all of these hold at the pushed head:
- `git grep -n -P 'parts\.gd' HEAD -- sketches/core-loop/src/core/run_state.gd` prints 0 lines.
- `git grep -n -P '\bRogue\b|rogue\.gd' HEAD -- sketches/core-loop/src/core/death_cause.gd` prints 0 lines.
- `git grep -n -P '_run_ref|\bbind_run\b|func active_tier' HEAD -- sketches/core-loop/src/build/parts.gd` prints 0 lines.
- `git grep -n -P '\bParts\.(bind_run|active_tier|_run_ref)' HEAD -- sketches/core-loop` prints 0 lines.
- `git grep -n -P '"name"' HEAD -- sketches/core-loop/src/combat/rogue.gd` prints 0 lines.
- The L20 list in scripts/sketch-lint.baseline.json loses exactly those two entries (249 -> 247), and `npm run sketch:lint` passes.
- The focused tests pass, and `npm run sketch:fast -- --base <stage>` is green.
- No comment is added, no test is weakened, the death line strings are unchanged, and no package.json is edited.

**Focused tests.**
- tests/death_cause_test.gd
- tests/flow_sequence_pin_test.gd
- tests/dev_boundaries_owners_test.gd
- tests/combat_rogue_test.gd
- tests/fleet_rogue_hand_test.gd
- tests/invariant_guards_test.gd
- tests/stat_cache_test.gd
- tests/run_tier_test.gd (a bot test, about 154 s)
- tests/hard_ladder_test.gd
- tests/offer_weights_test.gd
- tests/build_parts_test.gd
- npm run sketch:lint (node), and node --test scripts/sketch-lint.test.mjs for the L14 driver-parse case at line 1091

**Risks.**
- L14 must accept RunTier's new static. `_run_ref` is declared with no value and reset to null, the same pattern that passes in parts.gd today, but only if test_batch_driver.gd preloads RunTier and calls RunTier.reset_for_tests() directly. A reset reached only through Parts.reset_for_tests would fail L14 or L21.
- Editing tools/test_batch_driver.gd may widen what sketch:fast or CI pick. Run `npm run sketch:fast -- --dry-run` first to see the plain pick, and batch every extra --test into one invocation.
- Adding a preload line to combat.gd shifts the line numbers after it. Some live design pages cite combat.gd by line (for example SKILL-BAR.md and PILOTS.md). Nothing seems to check them, so they already go stale with every combat.gd edit; D-units fix cites by name.
- `"active_tier": RunTier.active_tier` relies on a static function of a preload const working as a Callable. prim_census_test.gd:90 does the same (`map(PrimCensus.describe)`). If it fails at parse, use `func(): return RunTier.active_tier()`.
- File overlap with candidate T35 only if its comment slice takes the letters `s` or `i` (stat_cache_test.gd, invariant_guards_test.gd); run_tier_test.gd's letter r was done by T30. In that case, land C28 first. Its edits are a few code lines, and T35's codemod reruns cleanly on top. No overlap with T32 (p tests), G52 (sketch-fast.mjs and its tests, CONTRIBUTING.md), T34 (tree_bot tests, sketch-fast PATH_RULES, timings, CONTRACTS.md), C29 (chain_readout, consumables, challenge_dials_*, consumed_light tests, tools/park_graph.gd), G55 (.claude/settings.json, check-agents.mjs), G56 (the lint fixture) or D16 (ROSTER-LOOK.md cites run_state.gd:21/33, and C28 changes no run_state.gd line count). C28 can run beside all of them.

**Not settled.**
- Two questions were not run in Godot; reading suggests both are fine. First, whether L14's strictResets accepts RunTier.reset_for_tests exactly as written. Second, whether the driver edit changes sketch:fast's pick. The writer settles both by running sketch:lint and `--dry-run`.
- Where the rogue names should live is a judgment call. I chose DeathCause.ROGUES, beside BOSSES, because death_cause is the only core reader. The alternative is EventKinds, whose ATTACK_ROWS already name the rogue owner ids and which combat.gd already preloads, so combat.gd would need no new preload line. Either removes the pair, and the Gate may prefer EventKinds.
- Which letter T35 takes was not known when this was scoped, so the overlap with T35 above is conditional.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- tests/test_batch_reset_test.gd preloads tools/test_batch_driver.gd and checks what Driver._reset clears (Parts.seams and opened_items at lines 162-163 and 289). It never checks _run_ref, so nothing breaks. sketch:fast picks it at t1. It belongs in the focused list because C28 changes _reset.
- tests/risk_reward_distribution_test.gd:195 calls Parts.reset_for_tests() mid-test. After C28 that call no longer clears the tier binding. It is harmless: the test then starts a live game whose begin() binds again, and the two checks around the call only read archetype_nudge_on. sketch:fast picks it at t1 (180 s).
- tests/unit/bmb_seams_case.gd (run by unit_suite_test) lists Parts' script methods (lines 214-221). It checks only that some names are absent, so removing bind_run and active_tier is safe. It runs at t0 as always-run.
- tests/death_summary_loop_test.gd and tests/experimental_live_game_test.gd:816-817 call DeathCause.line. Neither calls it for a rogue, so both stay green. Both are picked at t1.
- Formal coverage pages: run_state.gd is a covered file for EarnedSave (`restore`, `from_entrance_doc`, `_try_death_save`), Destructibles (`restore`, `snapshot`) and Rewards (line cites run_state.gd:104, :196, :1062, :1302 and :1380, plus :795-803, :1112 and :1164 in rewards-findings.md). C28's bind_run edits sit at line 1034 inside `restore` and at line 1383 inside `from_entrance_doc`. combat.gd is a covered file for DeferredEffects and WeaponCadence.
- In sketch:fast's plain pick, flow_sequence_pin_test.gd (which pins 'Scrapped by Gate Crane No. 14.') is deferred to t2. run_tier_test.gd runs only in the bot shard. Neither runs unless named with --test.

**Claims in the scope that are wrong.**
- 'Neither change touches a file a formal model covers ... None of run_state.gd, run_tier.gd, parts.gd ... is covered' is wrong. The SKILL.md trigger list leaves run_state.gd out, but the coverage pages list it: earnedsave-coverage.md and coverage.md name `restore` and `from_entrance_doc`, destructibles-coverage.md names `restore`, and rewards-coverage.md cites its lines. Two of the three edits fall inside those functions. combat.gd is also a covered file for DeferredEffects and WeaponCadence. The edits are a callee swap with no new transition and kind_label is not a queue, so no TLC run is needed. The writer must still do SKILL.md section 1 (git diff --stat <sync> -- <covered files>, then inspect every modified covered function) and say so in the receipt. Keeping run_state.gd's line count unchanged is load-bearing, because Rewards cites it by line.
- Minor: the unsettled point 'whether L14 accepts RunTier.reset_for_tests' is now settled; it does (see the scratch run in better_plan). The point 'whether the driver edit changes sketch:fast's pick' is also settled: the hub files parts.gd, combat.gd and run_state.gd already widen the pick to 281 tests, and the driver edit adds nothing notable.

**Overlap with the unit in flight.**
- No file overlap with T32 (p tests), G52 (sketch-fast.mjs, sketch-fast.test.mjs, selection-mutation.test.mjs, CONTRIBUTING.md), T34 (tree_bot tests, PATH_RULES, timings.json, CONTRACTS.md), C29 (chain_readout, consumables, challenge_dials_* and consumed_light tests, tools/park_graph.gd), G55 (.claude/settings.json, check-agents.mjs) or G56 (lint fixture, sketch-lint.mjs lintSelf and launchesGame; C28 touches only sketch-lint.baseline.json).
- D16 (ROSTER-LOOK.md) cites run_state.gd:21 and :33 by line and nothing in C28's other files. C28 keeps run_state.gd's line count, so the two units are independent.
- T35 overlaps only if its comment slice takes letter s (stat_cache_test.gd) or i (invariant_guards_test.gd). Letter r (run_tier_test.gd) was done by T30. If T35 takes s or i, land C28 first; its edits are a few code lines, and the codemod reruns cleanly on top.

**The plan the check recommends.** The plan holds as scoped. I applied every edit in parts 1 and 2 to a scratch copy of aef5d9cc1 (git-initialised under the scratchpad) and checked the result:
- sketch-lint failed with exactly the two 'no longer offends' L20 findings.
- `--write-baseline` removed exactly the two expected lines (`death_cause.gd -> rogue.gd` and `run_state.gd -> parts.gd`). L20 went from 249 to 247 entries, and L14 (127), L16 (112) and the word count (3885) were unchanged, so L14 accepts RunTier's new static and nothing joins a cycle.
- `node --test scripts/gate/model-receipts.test.mjs` passed 29/29.
- Every git grep in the done list printed 0 lines.
- run_state.gd's diff is 3 lines out and 3 in.

One optional trim: put the rogue names in EventKinds (a new const) instead of DeathCause.ROGUES. combat.gd already preloads EventKinds (line 24), so kind_label could switch without the new DeathCause preload, and combat.gd's line count would not change. About 150 live-page line cites into combat.gd (SKILL-BAR.md, pilots/*.md, ATTACK-READS.md and others) would then not shift by one. The cost is that rogue display names sit in the event and attack vocabulary module, which is a weaker fit than beside BOSSES. Either removes the pair; the Gate picks.

Leave kind_label's rogue branch as is. Dropping it would change the dev fight menu label and save nothing that matters.

**What the brief must carry.**
- Formal: run_state.gd is a covered file of EarnedSave, Destructibles and Rewards (edits at 1034 in `restore` and 1383 in `from_entrance_doc`), and combat.gd is a covered file of DeferredEffects and WeaponCadence. Follow scrapkeep-verify-formal SKILL.md section 1: run `git diff --stat <sync> -- <covered files>` for each of those five pages and inspect each modified covered function. Record in the receipt that the change swaps a callee (Parts.bind_run becomes RunTier.bind_run) and adds a name lookup with no new transition, so no TLC run is needed. Run `node --test scripts/gate/model-receipts.test.mjs`. Do not add or remove any line in run_state.gd, because rewards-coverage.md and rewards-findings.md cite it by line.
- run_tier_test.gd:418 is a string call today, `load("res://src/build/parts.gd").call("bind_run", game.run)`. Replace it with `RunTier.bind_run(game.run)`. Keep the file's Parts preload at line 10, which other code in the file still uses.
- invariant_guards_test.gd: replace the Parts preload on line 12 with the RunTier preload in place (the file has no other Parts use), and change line 154 to `RunTier._run_ref`.
- sketch:fast: the change touches 3 hub files and selects 281 tests (139 deferred). Run one invocation with the plain pick plus `--test tests/flow_sequence_pin_test.gd --test tests/run_tier_test.gd`. The first is deferred to t2 and pins 'Scrapped by Gate Crane No. 14.'; the second runs only in the bot shard (about 154 s). Add `--base-check` for a base verdict.
- Add to the focused tests: tests/test_batch_reset_test.gd (driver _reset), tests/death_summary_loop_test.gd, tests/unit_suite_test.gd (bmb_seams_case lists Parts methods), tests/attack_rows_test.gd, tests/enemy_rogue_asset_test.gd, tests/rogue_director_test.gd, and tests/risk_reward_distribution_test.gd. The last one calls Parts.reset_for_tests() mid-test, and that call no longer clears the binding.
- Checked on a scratch copy: after both moves, `npm run sketch:lint -- --write-baseline` removes exactly two L20 lines and nothing else, and the L14, L16 and word counts stay the same. If the writer's run shows any other baseline change, stop and report it.
