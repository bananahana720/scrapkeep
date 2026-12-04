# Scope of unit C23, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C23: make the kits' static _parts() public as parts() (LEAD-270)

**Why.** LEAD-270 (open, risk low) asks for the last string reach into a private member in src/presentation, `item.call("_parts")` in bake_warm.gd, and roster_dig.gd's `has_method("_parts")` probe (LEAD-198, rest of LEAD-307) to go. The owner has no public call. These counts are at 80ed26881. `git grep -n -P '\b_parts\b' 80ed268 -- .` prints 294 lines in 94 files, but most of them are a different thing. The kit family is exactly 35 definers of `static func _parts() ->` with no arguments: 31 in src/combat and 4 in src/world (ambush_altar, bet_crate, cracked_cache, rescue_site). Inside those files 39 lines call it. Outside them it is called by 3 src files (crew_fitter.gd:220 `SwarmRemnant._parts()`, roster_dig.gd:63-64, bake_warm.gd:329), 11 test files, 16 registry.d `loader` fields ("src/combat/X.gd:_parts") and their 16 folded copies in registry.json. A full rename is mechanical. I ran it in a scratch git copy of the tip (src, tests, tools, scripts and the registry). It changes 68 files, 128 lines in and 130 out, and a second run changes 0 files. `fold_registry.py --check` passed. `registry-refs` gave the same findings before and after, and it does catch a loader whose function is missing. `sketch-lint --sketch core-loop` passed with 0 findings and the same baseline before and after. A slice of one family is not whole by itself. bake_warm's WORLD_KITS mixes 24 kits from every family, so its `call("_parts")` cannot go until all are renamed, and half a rename leaves two names for one thing. So the whole rename in one commit is the plan.

**Files it would change.**
- sketches/core-loop/src/combat/anchor_crew.gd
- sketches/core-loop/src/combat/ballast_heavy.gd
- sketches/core-loop/src/combat/bola_thrower.gd
- sketches/core-loop/src/combat/boom_tender.gd
- sketches/core-loop/src/combat/burrower.gd
- sketches/core-loop/src/combat/catch_trap.gd
- sketches/core-loop/src/combat/chaser.gd
- sketches/core-loop/src/combat/crew_fitter.gd
- sketches/core-loop/src/combat/deflector.gd
- sketches/core-loop/src/combat/dispatcher.gd
- sketches/core-loop/src/combat/drill_crew.gd
- sketches/core-loop/src/combat/foreman.gd
- sketches/core-loop/src/combat/gap_net.gd
- sketches/core-loop/src/combat/gyro_jammer.gd
- sketches/core-loop/src/combat/hooker.gd
- sketches/core-loop/src/combat/jolt_layer.gd
- sketches/core-loop/src/combat/kite_drone.gd
- sketches/core-loop/src/combat/lamp_swarm.gd
- sketches/core-loop/src/combat/line_cutter.gd
- sketches/core-loop/src/combat/lobber.gd
- sketches/core-loop/src/combat/mag_trapper.gd
- sketches/core-loop/src/combat/miniboss.gd
- sketches/core-loop/src/combat/netcaster.gd
- sketches/core-loop/src/combat/pit_jaw.gd
- sketches/core-loop/src/combat/plated_brute.gd
- sketches/core-loop/src/combat/prop_crew.gd
- sketches/core-loop/src/combat/ramp_flipper.gd
- sketches/core-loop/src/combat/reactor_relic.gd
- sketches/core-loop/src/combat/roster_dig.gd
- sketches/core-loop/src/combat/swarm_remnant.gd
- sketches/core-loop/src/combat/swatter.gd
- sketches/core-loop/src/combat/vault.gd
- sketches/core-loop/src/combat/winch_drone.gd
- sketches/core-loop/src/presentation/bake_warm.gd
- sketches/core-loop/src/world/ambush_altar.gd
- sketches/core-loop/src/world/bet_crate.gd
- sketches/core-loop/src/world/cracked_cache.gd
- sketches/core-loop/src/world/rescue_site.gd
- sketches/core-loop/assets/registry.d/enemy_anchor_crew.json
- sketches/core-loop/assets/registry.d/enemy_boom_tender.json
- sketches/core-loop/assets/registry.d/enemy_burrower.json
- sketches/core-loop/assets/registry.d/enemy_catch_trap.json
- sketches/core-loop/assets/registry.d/enemy_drill_crew.json
- sketches/core-loop/assets/registry.d/enemy_gyro_jammer.json
- sketches/core-loop/assets/registry.d/enemy_jolt_layer.json
- sketches/core-loop/assets/registry.d/enemy_kite_drone.json
- sketches/core-loop/assets/registry.d/enemy_lamp_swarm.json
- sketches/core-loop/assets/registry.d/enemy_line_cutter.json
- sketches/core-loop/assets/registry.d/enemy_miniboss.json
- sketches/core-loop/assets/registry.d/enemy_ramp_flipper.json
- sketches/core-loop/assets/registry.d/enemy_reactor.json
- sketches/core-loop/assets/registry.d/enemy_swarm_remnant.json
- sketches/core-loop/assets/registry.d/enemy_swatter.json
- sketches/core-loop/assets/registry.d/enemy_vault.json
- sketches/core-loop/assets/registry.json
- sketches/core-loop/tests/bake_warm_test.gd
- sketches/core-loop/tests/device_props_asset_test.gd
- sketches/core-loop/tests/enemies_bughunt_test.gd
- sketches/core-loop/tests/enemy_lamp_swarm_asset_test.gd
- sketches/core-loop/tests/enemy_ramp_flipper_asset_test.gd
- sketches/core-loop/tests/enemy_swatter_asset_test.gd
- sketches/core-loop/tests/fub_anchor_reel_test.gd
- sketches/core-loop/tests/fub_enemy_materials_test.gd
- sketches/core-loop/tests/fub_ramp_flash_test.gd
- sketches/core-loop/tests/rescue_cage_asset_test.gd
- sketches/core-loop/tests/test_batch_reset_test.gd
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd
- sketches/core-loop/tests/unit/world_reach_ins_case.gd

**Searches it ran.**
- git grep -n -P '\b_parts\b' 80ed268 -- . | wc -l -> 294 lines in 94 files: 69 under sketches/core-loop/src, tests and tools, plus scripts, registry and docs
- git grep -n -P '^\s*(static\s+)?func\s+_parts\b' 80ed268 -- . -> 40 definitions: 35 `static func _parts() ->` (31 src/combat, 4 src/world), plus unrelated arena_bowl_dress.gd:245 `_parts(path, required)`, dig_scenery.gd:415 `_parts(path)` and three test-local helpers (beacon_colour_test, enemy_mag_trapper_windup_test, weak_points_test)
- git grep -n -P '^\s*(static\s+)?var\s+_parts\b' 80ed268 -- . -> 9 unrelated member vars: boss/weak_points.gd, arena_waking_dress, prop_motion_rig, ui/tree_pick, ui/world_prompt, world/activities.gd (static cache), world/radio_cache.gd (static cache), tools/item_fuzz, tools/sight_reel. All stay out of scope
- Kit-family callers (the \b_parts\b grep without the unrelated files): 39 call lines inside the 35 definers; outside them crew_fitter.gd:220, roster_dig.gd:63-64 (has_method probe plus call), bake_warm.gd:329 (item.call("_parts")), 11 test files (about 20 lines), 16 registry.d loader lines and 16 registry.json loader lines
- git grep -n -P '\b_parts\b(?!\s*\()' over the definers plus bake_warm -> only roster_dig.gd:63 and bake_warm.gd:329 (no Callable reference to _parts anywhere)
- String lookups: bake_warm.gd:329 call("_parts"), roster_dig.gd:63 has_method("_parts"), bake_warm_test.gd:101,112 kit.call("_parts"), enemy_ramp_flipper_asset_test.gd:106 begins_with("static func _parts(") (skips the function before a sha256 pin), check-message strings in bake_warm_test.gd:150 and test_batch_reset_test.gd:599, combat_helper_owners_case.gd:26 PRIVATE_PROBES_LEFT entry "roster_dig.gd:_parts", world_reach_ins_case.gd per-file counts for roster_dig.gd: 1 and bake_warm.gd: 1
- Source-hash pins: git grep -n -P 'BASE_LOGIC_SHA|sha256_text|get_sha256|md5_text' over tests -> pins on anchor_crew, burrower, catch_trap, drill_crew, lamp_swarm, line_cutter, miniboss, reactor_relic (per-method), ramp_flipper (skips static func _parts), swatter (cuts out _build_tool through _commit; _parts at line 89 is inside that cut), swarm_remnant (text before func _build_body; _parts at 229 comes after it), vault (setup to _build_visual; _parts at 129 is outside), gyro_jammer (_configure and the text from _commit; _parts at 45 comes before _commit at 49), winch_drone and catch_trap literal lists (no _parts), rescue_cage (5 pinned methods, none contain _parts), device_props (tail from stand_down or reach_point to _collision_box; all _parts lines are outside it; whole-file pins only on device.gd, interactables.gd, interact.gd). I mapped the enclosing function of every call and the function just before every definition (_build_tool, _build_body, setup, _span, warm_shared, dress, build, model_part, _asset_fallback, _die, ...). None of them is a pinned method, so every pin hashes the same text after the rename
- tests/fixtures/pins: no file mentions _parts (git grep -l -P '\b_parts\b' 80ed268 -- sketches/core-loop/tests/fixtures -> none)
- sketch-lint.baseline.json: 2 entries, activities.gd:_parts and radio_cache.gd:_parts. Both are L14 static-var caches with the same name, not the kit function, so they stay
- Name clash: git grep -n -P '^\s*(static\s+)?(var|func|const)\s+parts\b' -- src -> no member named parts in counter.gd, enemy.gd or device.gd and no script extends a definer. Each definer has a local `var parts := _parts()`, which becomes `var parts := parts()`. Precedent: swarm.gd:133 `var lane := lane()` with `func lane()` in the same class, and splitter.gd already has `static func parts(path)` next to a local `var parts`
- Lint and mesh census: tests/mesh_census_test.gd only calls public static methods that return Mesh or ArrayMesh; parts() returns Array, Dictionary or PackedScene, so it is skipped. No warnings gate: project.godot sets no gdscript warnings and no runner fails on SHADOWED
- Scratch proof in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c23/repo: the codemod (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c23/codemod.mjs) reports 'definers 35, callers 14, rows 16, files changed 65', then 'files changed 0' when run again. Two guard edits by hand. fold_registry --check PASS (2082 assets). registry-refs findings are identical before and after (the scratch copy has no GLBs, so both runs show 2104 missing-asset findings); turning one definer back to _parts adds 'enemy_vault: loader src/combat/vault.gd:parts names parts, which the file does not define'. sketch-lint --sketch core-loop: pass, 0 findings, the same baseline before and after. After the rename, 142 \b_parts\b lines in 21 files are left under src, tests, tools and scripts, all the unrelated members, Node test fixtures or lint-baseline entries

**Parts.**
- **Codemod commit (one commit).** Write a throwaway Node script under artifacts/local/ (not committed; paste it into the PR text). It finds the definers with `git grep -l -P '^static func _?parts\(\) ->' -- sketches/core-loop/src` (35) and the registry rows with `git grep -l -P '"loader": "src/[\w/]+\.gd:_?parts"' -- sketches/core-loop/assets/registry.d` (16). It adds a fixed caller list: src/combat/crew_fitter.gd, src/combat/roster_dig.gd, src/presentation/bake_warm.gd, and tests bake_warm_test, device_props_asset_test, enemies_bughunt_test, enemy_lamp_swarm_asset_test, enemy_ramp_flipper_asset_test, enemy_swatter_asset_test, fub_anchor_reel_test, fub_enemy_materials_test, fub_ramp_flash_test, rescue_cage_asset_test, test_batch_reset_test. On those files only it does three replacements in order: (1) `.call("_parts")` becomes `.parts()` (bake_warm.gd:329, bake_warm_test.gd:101,112); (2) `if script_res != null and script_res.has_method("_parts"):` becomes `if script_res != null:` in roster_dig.gd tile_drain_step, since all five DIG_KINDS scripts (burrower, drill_crew, lamp_swarm, prop_crew, pit_jaw) define the function; (3) `\b_parts\b` becomes `parts`. That covers the 35 definitions, their 39 internal calls, `SwarmRemnant.parts()`, `RescueSite.parts()`, the test calls, the ramp_flipper pin's skip string `static func parts(`, the two check messages and the one existing comment word in enemy_swatter_asset_test.gd:124. No comment is added.
- **Registry fold.** Run `python3 sketches/core-loop/tools/fold_registry.py`, then `--check` (prints `fold_registry: PASS`). This rewrites exactly the 16 `loader` lines in assets/registry.json from `...gd:_parts` to `...gd:parts`, and nothing else. In the scratch copy, a perl edit of only those 16 lines passed --check.
- **Guard updates.** tests/unit/combat_helper_owners_case.gd: drop "roster_dig.gd:_parts" from PRIVATE_PROBES_LEFT (the check is an exact list equality at line 239). tests/unit/world_reach_ins_case.gd: delete the two entries `"res://src/combat/roster_dig.gd": 1` and `"res://src/presentation/bake_warm.gd": 1` from the per-file STRING_REACH count dictionary. The guards get tighter, not weaker.
- **Proof the codemod reran cleanly.** After the commit, run the codemod again: it must print `files changed 0`. These must all print nothing: `git grep -n -P '^static func _parts\(\)' HEAD -- sketches/core-loop/src`, `git grep -n -P '["\x27]_parts["\x27]' HEAD -- sketches/core-loop/src`, `git grep -n -P '\.gd:_parts"' HEAD -- sketches/core-loop/assets`. Then `git grep -c -P '\b_parts\b' HEAD -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools scripts` must list only the 21 unrelated files (142 lines at 80ed268). Also run `node scripts/registry-refs.mjs` (PASS) and `node --test scripts/registry-refs.test.mjs`.

**Left, with reasons.**
- Unrelated private `_parts` members that share the name: boss/weak_points.gd var, presentation arena_bowl_dress.gd func(path, required), arena_waking_dress.gd var, dig_scenery.gd func(path), prop_motion_rig.gd var, ui/tree_pick.gd var, ui/world_prompt.gd var, world/activities.gd static var cache, world/radio_cache.gd static var cache, tools/item_fuzz.gd and tools/sight_reel.gd vars, and the test-local helpers in beacon_colour_test, enemy_mag_trapper_windup_test and weak_points_test. They are a different thing from the kit function and are not in LEAD-270
- scripts/sketch-lint.baseline.json entries activities.gd:_parts and radio_cache.gd:_parts: these are L14 static-var cache entries for those unrelated vars
- scripts/no-caller.test.mjs and scripts/registry-refs.test.mjs use `src/combat/loads.gd:_parts` and similar as synthetic fixture text for the checker. They name no real file, so they stay
- sketches/core-loop/DESIGN-NOTES.md (10 mentions such as `Chaser._parts()`) is a dated log in scripts/ci/dated-records.json and must not be edited; structure-sweep world.md and visuals-meshes.md are frozen; pool.tsv, units.tsv and STRUCTURE-SWEEP.md are Gate records
- Test reach-ins to other private `_parts` members: boss_weak_crew_test.gd:192,219,379, boss_weak_parts_test.gd:610 and boss_weak_points_test.gd read `weak._parts`, and dress_arb_fallback_test.gd:55 calls `Dress.new()._parts(...)`. Out of scope; they could be a new lead
- Renaming the ~30 locals `var parts := ...` in the definers to avoid shadowing the function: extra churn, and swarm.gd `var lane := lane()` sets the precedent

**Done looks like.** No `static func _parts()` is left in src. All 35 kits expose `static func parts()` with identical bodies. bake_warm.gd calls `item.parts()`. roster_dig.gd calls `script_res.parts()` with no has_method probe. crew_fitter, rescue_site and every test call `parts()`. The 16 registry.d loaders and the folded registry.json name `:parts`. PRIVATE_PROBES_LEFT no longer lists roster_dig.gd:_parts, and world_reach_ins_case no longer allows roster_dig.gd or bake_warm.gd. Every source-hash pin passes unchanged (no hash constant edited). The codemod rerun prints `files changed 0`. fold_registry --check, registry-refs, sketch-lint and one plain `npm run sketch:fast -- --base origin/entropy/gate` are green. Nothing a player sees or hears changes: it is a pure rename and every mesh comes from the same body.

**Focused tests.**
- tests/unit_suite_test.gd (runs combat_helper_owners_case and world_reach_ins_case)
- tests/bake_warm_test.gd
- tests/dig_combat_test.gd (roster dig drain through tile_drain_step)
- tests/device_props_asset_test.gd
- tests/rescue_cage_asset_test.gd
- tests/enemies_bughunt_test.gd
- tests/enemy_ramp_flipper_asset_test.gd
- tests/enemy_swatter_asset_test.gd
- tests/enemy_lamp_swarm_asset_test.gd
- tests/enemy_anchor_crew_asset_test.gd
- tests/enemy_burrower_asset_test.gd
- tests/enemy_catch_trap_asset_test.gd
- tests/enemy_drill_crew_asset_test.gd
- tests/enemy_line_cutter_asset_test.gd
- tests/enemy_miniboss_asset_test.gd
- tests/enemy_reactor_asset_test.gd
- tests/enemy_swarm_remnant_asset_test.gd
- tests/enemy_vault_asset_test.gd
- tests/enemy_gyro_jammer_asset_test.gd
- tests/enemy_winch_drone_asset_test.gd
- tests/fub_anchor_reel_test.gd
- tests/fub_enemy_materials_test.gd
- tests/fub_ramp_flash_test.gd
- tests/test_batch_reset_test.gd
- tests/mesh_census_test.gd
- node --test scripts/registry-refs.test.mjs
- python3 sketches/core-loop/tools/fold_registry.py --check
- npm run sketch:lint
- one plain npm run sketch:fast -- --base origin/entropy/gate (it will pick widely, since 38 src scripts change; batch everything into that one call)

**Risks.**
- Overlap with C22 at file level: C22 ('the rest of LEAD-307') will edit the same PRIVATE_PROBES_LEFT line in tests/unit/combat_helper_owners_case.gd (line 26 holds both rivet_kit.gd:_on_slammed and roster_dig.gd:_parts) and the same count dictionary in tests/unit/world_reach_ins_case.gd. C22 must leave the `_parts` probe and the bake_warm reach to C23. Land C22 first; C23 then rebases, and since its codemod reruns cleanly on any base, the conflict is just a one-entry edit to each guard.
- Overlap with G46 at file level: if G46 closes LEAD-347 or LEAD-71 it edits regex constants in combat_helper_owners_case.gd, on different lines from PRIVATE_PROBES_LEFT. Either order works, though C23 last is simplest.
- Possible overlap with T27 (tests that print FAIL without brackets) and D12 (Markdown pointers in code and data): either may touch some of the 13 test files, the definers or registry.d rows. Their file lists were not visible here. Because the codemod reruns on any base, C23 should land after them. No overlap with T28 (tests starting with a) or G45.
- No overlap with in-flight T25: none of tree_bot_test.gd, seed_replay_test.gd, scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs mentions `_parts`. selection-mutation.test.mjs imports registry-refs.mjs, which is unchanged.
- About 30 new locals `var parts := parts()`, plus `var parts` inside some `static func parts()` bodies (miniboss, vault, swarm_remnant, rescue_site, dispatcher, foreman), shadow the function. GDScript allows this (precedent swarm.gd:133 `var lane := lane()`), and the editor may show a SHADOWED_VARIABLE warning. No gate reads GDScript warnings; project.godot sets none.
- The plain sketch:fast pick will be large, because many tests preload the 38 changed scripts. Per memory, run it once in the background with a long timeout and do not split it.

**Not settled.**
- Not run in Godot: I settled every hash pin by reading the regions each test hashes against the line of every `_parts` text, and the GDScript parse by precedent (swarm.gd `var lane := lane()`). The writer's sketch:fast run is the first real proof that the 16 source-pinned asset tests stay green.
- Not checked whether headless runs print SHADOWED_VARIABLE warnings for the new locals; I believe parse warnings reach only the editor or a remote debugger, and no check reads them anyway.
- Whether C22's brief already plans to touch the roster_dig `_parts` probe: the Gate should state in both briefs that C23 owns roster_dig.gd's `_parts` probe and bake_warm.gd's `call("_parts")`.
- File lists of T27 and D12 were not visible, so their overlap with the 13 test files, the definers or the registry.d rows is unknown.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Small miscount: the 11 caller test files hold 17 kit `_parts` lines, not about 20 (bake_warm_test 3, device_props 2, fub_anchor_reel 2, fub_enemy_materials 2, fub_ramp_flash 2, and 1 each in enemies_bughunt, enemy_lamp_swarm, enemy_ramp_flipper, enemy_swatter, rescue_cage and test_batch_reset). This does not change the plan.
- The pin survey left out the tests that read a definer's source as text: codex_coverage_test, enemy_motion_test (_body_owns_pose), attack_facts_enemy_test (reads enemy.gd), foreman_sync_test (reads enemy_motion.gd), enemy_netcaster_asset_test and enemy_winch_drone_asset_test. I read each one. None hashes or matches text that contains `_parts`, so the scout's conclusion holds: no pin moves.
- The C22 overlap is bigger than the scout said. The remaining LEAD-307 reaches C22 would remove sit in three C23 definers: dispatcher.gd:447 and :466 (`"_rest" in add`), foreman.gd:346 (`"_rest" in ally`) and prop_crew.gd:269 (`Callable(fleet.combat, "_on_player_hit")`). They are on different lines from C23's `_parts` edits (dispatcher 84, 146, 196; foreman 92, 147; prop_crew 67, 104), so git merges those three files cleanly. The real conflicts are in the two guard files: line 26 of combat_helper_owners_case.gd, and the adjacent lines 61 to 70 of world_reach_ins_case.gd.
- The scout listed 'Not run in Godot' as unsettled. I settled it with a scratch Godot 4.7.2 probe (HOME set to a scratch folder). A class with `static func parts() -> Array` holding a local `var parts: Array` inside it, and a method that does `var parts := parts()`, parses and runs. Calling `.parts()` works on a variable typed `Script`, inside an `if item is Script:` block, and on an untyped `load()` result. `has_method("parts")` is true. Headless printed no warning.

**Overlap with the unit in flight.**
- T25 (in flight): no overlap. tree_bot_test.gd, seed_replay_test.gd, scripts/sketch-fast.mjs and scripts/ci/selection-mutation.test.mjs hold no `_parts`. selection-mutation.test.mjs imports registry-refs.mjs, which C23 does not edit.
- C22 overlaps at file level: tests/unit/combat_helper_owners_case.gd (PRIVATE_PROBES_LEFT, line 26), tests/unit/world_reach_ins_case.gd (the per-file count dict, lines 61-70), and the definers dispatcher.gd, foreman.gd and prop_crew.gd. LEAD-307's 'rest' names `_parts`, so C22's brief must leave the roster_dig `has_method("_parts")` probe and bake_warm's `call("_parts")` to C23. Land C22 first. C23's codemod reruns cleanly on any base, so the rebase costs only the two guard entries. After both units land, PRIVATE_PROBES_LEFT and the reach-count dict are both empty.
- G46 overlaps at file level only if it edits the PRIVATE_PROBE regex in combat_helper_owners_case.gd (the LEAD-198 misses), which is on different lines. Either order works; C23 last is simplest.
- T27 (LEAD-260, FAIL printed without brackets) probably edits enemy_ramp_flipper_asset_test.gd:58 (`print("%s %s" % ["PASS" if ok else "FAIL", label])`) and maybe device_props_asset_test.gd:33 or rescue_cage_asset_test.gd. Those lines differ from C23's (ramp_flipper 106; device_props 117 and 274; rescue_cage 112), so the merges are clean. Land T27 first or in either order.
- D12 (Markdown pointers in code and data) might edit registry.d rows or definer comments. If it touches registry.json, refold after the rebase rather than merging the folded file by hand.
- T28 (tests starting with a) and G45 (model receipts): no overlap. No formal page or .agents skill names `_parts`, and none of C23's test files starts with 'a'.

**The plan the check recommends.** The scout's plan stands: one commit renames `static func _parts()` to `parts()` across all 35 kits and moves every caller. A partial slice cannot stand alone, because bake_warm's WORLD_KITS mixes kits from every family and its `call(\"_parts\")` can only go once every kit has the public name. I found no plan that leaves less code. Two small refinements. (1) After rebasing on C22, both guards end up empty. Keep each check as an exact equality against an inline `[]` or `{}`. Delete the now-empty PRIVATE_PROBES_LEFT const rather than keeping an empty list under a 'LEFT' name; this follows 'delete what a change replaces', and the check stays as tight. (2) In roster_dig.gd tile_drain_step, `if script_res != null:` followed by `script_res.parts()` is the minimal edit. Keep the ResourceLoader.exists guard as it is. All five DIG_KINDS rows point at definers (burrower, drill_crew, lamp_swarm, prop_crew, pit_jaw), and dig_combat_test drives this path through combat.drain_dig_burst.

**What the brief must carry.**
- C23 owns roster_dig.gd's `has_method("_parts")` probe and bake_warm.gd's `item.call("_parts")`. State this in both the C22 and the C23 briefs. Land C22 first, then rebase C23, rerun the codemod, and hand-edit the two guard entries.
- After the rebase, if PRIVATE_PROBES_LEFT or the world_reach_ins count dict is empty, assert the empty literal (`[]` or `{}`) with the same exact-equality check. Never drop the check. Delete the empty PRIVATE_PROBES_LEFT const.
- After any rebase, regenerate assets/registry.json with `python3 sketches/core-loop/tools/fold_registry.py` and then `--check`. Never merge the folded file by hand.
- Do not touch the unrelated `_parts` members: boss/weak_points.gd, arena_bowl_dress.gd, arena_waking_dress.gd, dig_scenery.gd, prop_motion_rig.gd, ui/tree_pick.gd, ui/world_prompt.gd, world/activities.gd, world/radio_cache.gd, tools/item_fuzz.gd, tools/sight_reel.gd, and the test-local helpers in beacon_colour_test, enemy_mag_trapper_windup_test and weak_points_test. Also leave the sketch-lint.baseline entries activities.gd:_parts and radio_cache.gd:_parts, and the synthetic `_parts` fixtures in scripts/no-caller.test.mjs and scripts/registry-refs.test.mjs. Never edit DESIGN-NOTES.md, world.md or visuals-meshes.md (scripts/ci/dated-records.json).
- Run the codemod only on the explicit file list: the 35 definers, crew_fitter.gd, roster_dig.gd, bake_warm.gd, the 11 caller tests and the 16 registry.d rows. A repo-wide `\b_parts\b` replace would rename the unrelated members. Keep the codemod under artifacts/local/, do not commit it, and paste it into the PR text.
- Leave the source-hash constants alone. After the rename, these must pass with unchanged hashes: enemy_anchor_crew, burrower, catch_trap, drill_crew, lamp_swarm, line_cutter, miniboss, reactor, swarm_remnant, vault, gyro_jammer, winch_drone, swatter and ramp_flipper asset tests, plus device_props_asset_test and rescue_cage_asset_test. ramp_flipper's skip string becomes `static func parts(` in the same commit. Treat any pin that goes red as a codemod bug, never a reason to repin.
- Every changed line must still contain `parts` and nothing else may change. Check with `git diff --word-diff` or a numstat review. The only lines removed without a replacement are the two world_reach_ins entries and the roster_dig.gd:_parts list entry.
- Add tests/dig_combat_test.gd to the focused tests, since it covers roster_dig's drain through combat.drain_dig_burst. Batch every focused test into one plain `npm run sketch:fast -- --base <stage>` call, run in the background with a long timeout.
