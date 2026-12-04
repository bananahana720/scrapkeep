# Scope of unit V7, round 47

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** V7 (LEAD-270, LEAD-271, LEAD-272): the last private-name reach in presentation and two naming traps V6 left. Base 6fe1e4a59c26d50f8375ea73266542b18cbec180. Proposed scope: rename StubBoss's private `_weak_parts()` to `_weak_specs()` (LEAD-271), and drop the `has_method("hold_cartridge")` guard in w50_asset_hooks.gd (half of LEAD-272). Close LEAD-270 and the hud.gd half of LEAD-272 with the reasons below; neither file changes.

**Why.** Two of the three findings are small, safe, whole fixes: 3 files and 6 lines for the rename, plus 1 file and 1 line for the guard. The rename takes away the trap where a private method sits one underscore from a public method of a different type. Dropping the guard means a later rename of hold_cartridge fails loudly in w50_3d_assets_test instead of being skipped quietly. The other two parts cost more than they remove, so the unit closes them with evidence and does not change those files.

LEAD-270 (bake_warm.gd's `item.call("_parts")`) is not worth it. `_parts` is a zero-argument static defined in 35 src scripts: 31 in src/combat and 4 in src/world. One public name cannot take its place without touching all of them. Even the narrowest version, renaming only the 24 scripts bake_warm's WORLD_KITS lists, means changing:
- crew_fitter.gd (`SwarmRemnant._parts()`) and roster_dig.gd (`has_method("_parts")` and `script_res._parts()`);
- 17 registry.d files and registry.json, whose `"loader"` field names `src/combat/<kit>.gd:_parts`;
- about 12 tests that call `_parts()`;
- the exclusion line `begins_with("static func _parts(")` in enemy_ramp_flipper_asset_test.gd.

It also risks the source SHA pins: 12 asset tests pin a kit script's text and leave functions out by name. Changing an expected SHA breaks hard limit 1. The obvious new name `parts` would also clash with a local `var parts` in all 36 src/combat and src/world files that declare one. There is no clean other way to hand bake_warm the parts. The kits have no public static, and their `_cast` duplicates the meshes, so warming the glb through ModelFile is not the same thing. The string reach is already named in the allowed list in tests/unit/world_reach_ins_case.gd, and bake_warm_test checks that every kit's meshes are warmed. Leave it.

LEAD-272, hud.gd half: the `has_method("fight_phases")` guard in `_arena_phases()` must stay. `_seat_boss_plate` calls `_arena_phases()` when `posture` is true. A StubBoss (waking.gd, mind.gd) makes `posture` true, because its warden is `Warden.new()` and `Warden.fight()` returns "posture" (combat/warden.gd:950). StubBoss has no `fight_phases`; only boss.gd:939 defines it. Removing the guard would need one of two things:
- a `fight_phases()` stub on StubBoss returning null, which widens its interface for one caller; or
- `boss is Boss` with a new hud.gd to boss/boss.gd preload. That is a new ui-to-boss edge, a risk under lint L16 (dependency loops) and L20 (layer order).

The quiet-skip risk is already covered: hud_phase_read_test check P4 ("the plate reads Brindle's own phases": `plate._phases == boss._phases`) fails if `fight_phases` is renamed.

**Files it would change.**
- sketches/core-loop/src/boss/stub_boss.gd
- sketches/core-loop/src/boss/waking.gd
- sketches/core-loop/src/boss/mind.gd
- sketches/core-loop/src/presentation/w50_asset_hooks.gd

**Searches it ran.**
- git grep -n -P 'func _parts\b' TIP -- sketches/core-loop -> 41 lines. 36 are `static func _parts`: 35 src definitions (31 src/combat, 4 src/world: ambush_altar, bet_crate, cracked_cache, rescue_site) plus 1 string in tests/enemy_ramp_flipper_asset_test.gd:106. The other 5 are different functions: arena_bowl_dress.gd:245 and dig_scenery.gd:415 are instance functions with arguments; beacon_colour_test, enemy_mag_trapper_windup_test and weak_points_test have test-local helpers.
- git grep -n -P '\b_parts\(' TIP -- sketches/core-loop | grep -v 'func _parts' -> 87 call lines
- git grep -n -P '"_parts"' TIP -- sketches/core-loop -> 4 lines: roster_dig.gd:63 has_method, bake_warm.gd:329 call, bake_warm_test.gd:101 and 112 call
- git grep -n -P '[\w\]\)]\._parts\(' TIP -- sketches/core-loop -> calls from another file: crew_fitter.gd:220 (SwarmRemnant._parts), roster_dig.gd:64, rescue_site.gd:63; plus 12 test lines in device_props_asset, dress_arb_fallback, enemies_bughunt, enemy_lamp_swarm_asset, fub_anchor_reel, fub_enemy_materials, fub_ramp_flash, rescue_cage_asset and test_batch_reset; plus 7 DESIGN-NOTES.md lines (a log page in dated-records.json, never edited)
- git grep -c -P '(?<![\w])_parts\b' TIP -- sketches/core-loop scripts -> 86 files, 267 lines (this count includes unrelated `_parts` vars in weak_points.gd, radio_cache.gd, tree_pick.gd, item_fuzz.gd, sight_reel.gd and others)
- git grep -c -P ':_parts"' TIP -- sketches/core-loop/assets -> 17 files, 32 lines (16 registry.d `loader` rows plus 16 in registry.json)
- git grep -l -P 'sha256_text\(\)' TIP -- sketches/core-loop/tests -> 28 files; 12 of them pin a `_parts` kit's source (anchor_crew, burrower, catch_trap, drill_crew, lamp_swarm, line_cutter, miniboss, ramp_flipper, reactor, swarm_remnant, vault, plus device_props and rescue_cage for src/world)
- git grep -c -P '^\s*var parts\b' TIP -- src/combat src/world -> 36 files declare a local `var parts` (they would clash with a public `parts()`)
- git grep -n -P '_weak_parts\b|"_weak_parts"|\bweak_parts\b' TIP -- sketches/core-loop scripts -> stub_boss.gd:81, 124, 141 and 171 (the public weak_parts); mind.gd:348; waking.gd:473 and 780; arena_waking_dress.gd:465, 498 and 502 (`_dress_weak_parts` is a different function whose name only ends the same way, plus one call of the public `module.weak_parts()`). No test, tool or string call.
- git grep -n -P '_weak_specs' TIP -- sketches/core-loop -> 0 (the new name is free)
- git grep -n -P 'hold_cartridge|fight_phases' TIP -- sketches/core-loop -> code: consumables.gd:662 defines hold_cartridge (Cradle); boss.gd:939 defines fight_phases (no other definer); w50_asset_hooks.gd:263 and 264; hud.gd:915. The rest are comments and test names.
- git grep -n -P 'ConsumableDrop' TIP -- sketches/core-loop -> only consumables.gd:645 (Cradle.setup_nodes sets the name) and w50_asset_hooks.gd:202, 224 and 245; no .tscn file or test names a node that way
- git grep -n -P 'dress_consumable_drop' TIP -> w50_asset_hooks.gd:225 (`_maybe_dress`, reached only for nodes named ConsumableDrop_*) and tests/w50_3d_assets_test.gd:207 (passes a real Consumables.Cradle)
- git grep -n -P 'func fight\(\)' TIP -> combat/warden.gd:950 returns "posture"; stub_boss.gd:63 `warden = Warden.new()`, so a StubBoss reaches hud's _arena_phases
- git grep -n -P 'CONTACT_KINDS' TIP -- src/boss -> C15's lines: mind.gd 374, 430 and 519; waking.gd 832; boss.gd 1435, 1665, 1720 and 1786
- git diff TIP...origin/entropy/c15-mind-deck-in-combat -- mind.gd waking.gd -> mind.gd: 4 in-place hunks (line 5 and 3 CONTACT_KINDS lines); waking.gd: +1 preload at line 6 and line 832. None touches 348, 473 or 780. S10 and G33 branches are not pushed yet.

**Parts.**
- **1. LEAD-271: rename the private spec list.** In src/boss/stub_boss.gd, rename `func _weak_parts() -> Array` (line 124) to `_weak_specs`, along with its two callers: line 81 (`var parts := _weak_parts()` in the fight start) and line 141 (`_weak_wanted`). In src/boss/waking.gd, rename the override at line 473 and the caller at line 780 (`_note_weak`: `for p in _weak_parts()`). In src/boss/mind.gd, rename the override at line 348. Keep the public `weak_parts() -> Dictionary` (stub_boss.gd:171) and arena_waking_dress.gd's `_dress_weak_parts` / `module.weak_parts()` as they are. One commit. No test names the private function, so no test changes. If an override is missed, the base returns [] and weak points switch off, which boss_weak_points_test, boss_weak_parts_test and boss_weak_crew_test would catch.
- **2. LEAD-272, w50 half: drop the hold_cartridge guard.** In src/presentation/w50_asset_hooks.gd `dress_consumable_drop`, replace `if drop.has_method("hold_cartridge"):\n\t\tdrop.hold_cartridge(model)` with `drop.hold_cartridge(model)`. Every object that reaches this function is a Consumables.Cradle: `_maybe_dress` sends only nodes named ConsumableDrop_*, which only Cradle.setup_nodes creates, and the one test caller passes a real Cradle. The call already compiles on a Node3D-typed parameter today, inside the guard. Add no preload and no type change. List the now-dead fallbacks for non-Cradle nodes (`drop.get("consumable_id") != null` and the `trim_prefix("ConsumableDrop_")` name fallback) in the report as delete candidates, and do not delete them (rule 4). One commit.
- **3. LEAD-272, hud half: keep (no change).** Leave hud.gd:915 `_arena_phases()` as it is. Put the reason in the PR text: StubBoss's Warden reports fight()=="posture", so ctx.boss can be a Waking or Mind module with no fight_phases. hud_phase_read_test check P4 already fails if Boss.fight_phases is renamed.
- **4. LEAD-270: keep (no change).** Leave bake_warm.gd:329 `item.call("_parts")` and the allowed-list row in tests/unit/world_reach_ins_case.gd as they are. Put the counts from `searches` in the PR text so the coordinator can close the row. Name roster_dig.gd:63-64 (has_method plus a direct `_parts()` call) and crew_fitter.gd:220 (`SwarmRemnant._parts()`) as the same private static reach in src/combat, for any later unit that renames `_parts` across the whole set.

**Left, with reasons.**
- LEAD-270: bake_warm.gd's `item.call("_parts")`. A public name touches 35 definitions, at least 3 src callers, 17 registry.d files plus registry.json, about 12 tests and the source-SHA exclusion lines of 12 asset tests, and `parts` clashes with local `var parts` in 36 files. The allowed list in world_reach_ins_case.gd and bake_warm_test already guard it.
- hud.gd:915 `has_method("fight_phases")`: needed, because a StubBoss (Waking or Mind) reaches it with posture true and has no fight_phases. Removing it needs a null stub on StubBoss or a new ui-to-boss preload; both add more than they remove. hud_phase_read_test P4 catches a rename.
- w50_asset_hooks.gd's `drop.get("consumable_id") != null` check and the name trim_prefix fallback: dead once only Cradles reach the function, but not replaced by this change. Report them as delete candidates and do not delete them.
- arena_waking_dress.gd's `_dress_weak_parts`: a different function with an accurate name; leave it.
- roster_dig.gd's has_method("_parts") and crew_fitter.gd's SwarmRemnant._parts(): same kind of reach in src/combat; outside this unit.

**Done looks like.** `git grep -n -P '\b_weak_parts\b' -- sketches/core-loop/src` prints nothing; the `-P` form leaves arena_waking_dress.gd's `_dress_weak_parts` out. `git grep -n -P '_weak_specs' -- sketches/core-loop` prints exactly 6 lines: stub_boss.gd ×3, waking.gd ×2 and mind.gd ×1. `git grep -n -P 'has_method\("hold_cartridge"\)' -- sketches/core-loop` prints nothing. hud.gd, bake_warm.gd and world_reach_ins_case.gd are unchanged. The PR text says why LEAD-270 and the hud half of LEAD-272 are closed without a change. The focused tests are green, then one plain `npm run sketch:fast -- --base origin/entropy/gate` run and `npm run sketch:lint` are green. Nothing a player sees or hears changes.

**Focused tests.**
- tests/w50_3d_assets_test.gd
- tests/boss_weak_points_test.gd
- tests/boss_weak_parts_test.gd
- tests/boss_weak_crew_test.gd
- tests/boss_weak_crew_record_test.gd
- tests/boss_weak_visuals_test.gd
- tests/waking_fight_test.gd
- tests/mind_fight_test.gd
- tests/mind_plate_reach_test.gd
- tests/stub_boss_phase_test.gd
- tests/stub_boss_read_test.gd
- tests/stub_boss_seat_test.gd
- tests/hud_phase_read_test.gd (unchanged; reruns the hud half's evidence)

**Risks.**
- C15 also edits mind.gd and waking.gd, but not the same lines. C15 changes mind.gd lines 5, 374, 430 and 519 in place. In waking.gd it adds one preload line near line 6 and edits line 832. V7 changes mind.gd:348 and waking.gd:473 and 780, which C15's insertion shifts by one. Git merges this cleanly; land C15 first, then rebase V7 or let the Gate merge it. C15 also edits boss_weak_parts_test.gd and boss_weak_points_test.gd (preload path); V7 only runs those tests.
- S10 (not pushed) and G33 (not pushed) share no file with this plan. S10's brief lists hud.gd only as a file its grep still prints, not as an edit. G33's brief lists stub_boss.gd, consumables.gd and world_reach_ins_case.gd as V6's files, not as G33 edits.
- No file overlap with the other four candidates of this round. T15 (ambient_life.gd, work_machines.gd, test_batch_driver.gd, VoiceSynth), B11 (bot guard tests and tools/bot_*), E4 (signal_lifetime.gd, run.set_meta callers) and W10 (activities.gd) touch none of stub_boss.gd, waking.gd, mind.gd or w50_asset_hooks.gd. No order is needed; V7 can land in any order with them. If LEAD-270 had been taken as a rename, it would have shared tests/test_batch_reset_test.gd with T15, which is one more reason to leave it.
- Dropping the hold_cartridge guard turns a future non-Cradle node named ConsumableDrop_* into a runtime error instead of a silent skip. That is the point of LEAD-272, and today no such node exists.

**Not settled.**
- I did not run Godot. Whether a local `var parts` that shadows a public static `parts()` raises SHADOWED_VARIABLE, and whether this project's checks treat that warning as a failure, is from memory, not checked. It only matters for the LEAD-270 rename, which this plan leaves.
- I did not check each of the 12 SHA-pinned asset tests function by function to see whether a `_parts()` call lies inside its pinned region. vault's lies outside (it is in _build_visual). For the others this is the risk that, among other reasons, makes LEAD-270 not worth doing; it is not a verified break.
- C15's final head may change before it lands. The hunk comparison is against its pushed branch at scoping time.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Not wrong, only imprecise: C15's waking.gd hunk header is '@@ -3,6 +3,7 @@ extends "res://src/boss/stub_boss.gd"', so it adds one line near line 6. That moves V7's waking.gd:473 and 780 to 474 and 781 once C15 lands. mind.gd hunks are at 5, 371-377, 427-433 and 516-522; none reaches 348. The merge is clean as the scope says.

**Overlap with the unit in flight.**
- sketches/core-loop/src/boss/mind.gd: C15 (origin/entropy/c15-mind-deck-in-combat at 47d82a0f1) edits lines 5, 374, 430 and 519 in place. V7 edits 348 only. No shared lines.
- sketches/core-loop/src/boss/waking.gd: C15 adds one preload at line 6 and edits line 832. V7 edits 473 and 780 (474 and 781 after C15). No shared lines. Land C15 first, then rebase V7.
- tests/boss_weak_parts_test.gd, tests/boss_weak_points_test.gd, tests/mind_fight_test.gd, tests/mind_plate_reach_test.gd: C15 edits these (preload path of mind_attacks). V7 only runs them, so there is no conflict, but V7's focused run should be on a base that includes C15.
- S10 and G33: still not pushed (no origin/entropy/s10-* or g33-* branch after fetch). Their briefs (r46-s10.md, r45-g33.md) list none of stub_boss.gd, waking.gd, mind.gd, w50_asset_hooks.gd or hud.gd as edits. S10's 'done' grep names hud.gd only as a has_method("audio") line that stays.
- Other round candidates: T15 (LEAD-274/182: ambient_life.gd, work_machines.gd, voice_synth, tools/test_batch_driver.gd), B11 (bot guards, bot_skill_bar_test), E4 (signal_lifetime.gd, run.set_meta callers), W10 (activities.gd) share no file with V7. test_batch_driver.gd:72 names W50_ASSET_HOOKS_PATH, but V7 does not touch that file or reset_for_tests. No ordering needed.

**The plan the check recommends.** None. The scope is already the smallest plan. It changes 4 files and 7 lines and adds no layer. I re-ran the checks below and all of them hold. Counts are at tip 6fe1e4a59.
- `git grep -n -P '_weak_parts|weak_parts|_weak_specs'` over the whole tree prints:
  - stub_boss.gd 81, 124, 141 and 171 (171 is the public one)
  - waking.gd 473 and 780
  - mind.gd 348
  - arena_waking_dress.gd 465, 498 and 502
  - test file names and one test comment
  - pool.tsv:490 and sketch-fast.timings.json (test filenames)
  
  There is no string call, no test double override and no .tscn/.tres hit. `_weak_specs` is free.
- `hold_cartridge` is defined only in consumables.gd:662 (Cradle) and called only in w50_asset_hooks.gd:263-264.
- `ConsumableDrop` appears only in consumables.gd:645 and in w50_asset_hooks.gd 202, 224 and 245. The one direct test caller, w50_3d_assets_test.gd:207, passes a real `Consumables.Cradle`. Its check 'Cradle._cartridge_node rebound to W50 GLB' fails if the call is lost or renamed.
- The hud half holds:
  - `_seat_boss_plate` (hud.gd:872) takes `_brindle_hull()`.
  - For a StubBoss, `_brindle_hull()` returns `boss.get("warden")`. Its `fight()` is "posture", so `_arena_phases()` (hud.gd:913-915) runs with `ctx.boss` a Waking or Mind that has no `fight_phases`.
  - hud_phase_read_test.gd:160 (P4, `plate._phases == boss._phases`) guards a rename.
- Nothing pins the source of the touched files:
  - No test sha256 or SourceScan names stub_boss.gd, mind.gd or w50_asset_hooks.gd.
  - bmb_seams_case.gd:239 scans waking.gd only for 'body_planar_speed()'.
  - boss_owners_test `_owners_of` tokens do not include `_weak_parts`.
  - sketch-lint has_method rules (sketch-lint.mjs:382, 410) cover only ball_position and shown_position.
  - world_reach_ins_case STRING_REACH matches only `has_method("_` (private) names, so `has_method("hold_cartridge")` is not counted and its allowed list does not change.
  - sketch-lint.baseline.json lists stub_boss, waking and mind under L16. A rename does not change any edge.
- LEAD-270 'leave' holds for the reasons given. The registry 'loader' fields already name `<kit>.gd:_parts`, so bake_warm's string reach mirrors a name the asset registry also uses.

**What the brief must carry.**
- Base: after C15 lands, branch from the stage or gate tip that contains C15. Confirm with `git rev-parse HEAD`. waking.gd's lines become 474 and 781; mind.gd:348 does not move.
- Rename exactly 6 sites: stub_boss.gd:81, 124 and 141; waking.gd:473 and 780 (+1 after C15); mind.gd:348. Do not touch the public `weak_parts() -> Dictionary` at stub_boss.gd:171, or arena_waking_dress.gd's `_dress_weak_parts` and `module.weak_parts()` at 465, 498 and 502.
- Verify the done greps with -P, never -E with \b, on this Mac. `git grep -n -P '\b_weak_parts\b' -- sketches/core-loop` must print nothing (the \b leaves `_dress_weak_parts` out). `git grep -n -P '_weak_specs' -- sketches/core-loop` must print exactly 6 lines.
- w50_asset_hooks.gd: change only the two guard lines (263-264) to the plain `drop.hold_cartridge(model)`. Add no preload of src/build/consumables.gd into presentation, and do not retype the parameter to Cradle, because that is a new edge under L16/L20. The call already compiles on the Node3D-typed parameter today.
- Name the now-dead fallbacks in w50 `dress_consumable_drop` (`drop.get("consumable_id") != null` and the `trim_prefix("ConsumableDrop_")` name fallback) in the report as delete candidates, and leave them in place.
- Do not edit hud.gd, bake_warm.gd, tests/unit/world_reach_ins_case.gd, pool.tsv or any page in scripts/ci/dated-records.json. The coordinator closes LEAD-270 and LEAD-272 in pool.tsv from the PR text.
- Batch every focused test into one sketch:fast invocation: w50_3d_assets_test, boss_weak_points_test, boss_weak_parts_test, boss_weak_crew_test, boss_weak_crew_record_test, boss_weak_visuals_test, waking_fight_test, mind_fight_test, mind_plate_reach_test, stub_boss_phase_test, stub_boss_read_test, stub_boss_seat_test and hud_phase_read_test, all present at tip. Then run one plain `npm run sketch:fast -- --base <stage>` and `npm run sketch:lint`. Every command runs in the foreground to completion.
- Unsettled, and does not block: Godot was not run. The claim that dropping the guard raises no new analyzer warning rests on the same `drop.hold_cartridge(model)` line already compiling inside the guard today, so its UNSAFE_METHOD_ACCESS status is unchanged.
