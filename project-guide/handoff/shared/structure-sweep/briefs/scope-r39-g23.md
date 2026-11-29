# Scope of unit G23, round 39

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G23: the first comment slice of LEAD-170. Run the judge and codemod over sketches/core-loop/src only (643 .gd, 10 .gdshader, 1 .gdshaderinc = 654 judged files). Before the strip, tag the true quirks. After it, re-pin every test that hashes or copies the text it removes. Base 3080ace8a.

**Why.** By my reading of the judge's rules there are 427 comment spans of class `other` in 84 src files: 345 whole-line GDScript comments in 76 .gd files and 82 whole-line `//` comments in 8 shader files. Every one of them breaks CONTRIBUTING "Editing conventions". The codemod refuses any file whose code tokens would change, so no behaviour, mesh, sound or anything else a player meets can move. The text pins it breaks are a bounded set: 10 test files, each found and scoped below. The slice also closes LEAD-16, the drill_crew.gd comment that a hash kept alive. It adds no code and no layer. The only file left alone is boss.gd (4 lines), because of the protected BASE_LOGIC_SHA. Two cautions. My counts come from reading the judge, not running it, so the first dry run is the real figure. The pool's "292 comment lines in src" is wrong: the same grep gives 404 whole-line `#` lines at 50e0c0020 and 403 at 3080ace8a.

**Files it would change.**
- sketches/core-loop/src/boot/boot.gd
- sketches/core-loop/src/boss/boss_model.gd
- sketches/core-loop/src/boss/mind_dress.gd
- sketches/core-loop/src/boss/requisition.gd
- sketches/core-loop/src/build/consumables.gd
- sketches/core-loop/src/build/scrap_field.gd
- sketches/core-loop/src/combat/burrower.gd
- sketches/core-loop/src/combat/drill_crew.gd
- sketches/core-loop/src/combat/enemy.gd
- sketches/core-loop/src/combat/fleet.gd
- sketches/core-loop/src/combat/gyro_jammer.gd
- sketches/core-loop/src/combat/line_cutter.gd
- sketches/core-loop/src/combat/miniboss.gd
- sketches/core-loop/src/combat/pack_pressure.gd
- sketches/core-loop/src/combat/projectile.gd
- sketches/core-loop/src/combat/reactor_relic.gd
- sketches/core-loop/src/combat/rivet_kit.gd
- sketches/core-loop/src/combat/swarm_remnant.gd
- sketches/core-loop/src/combat/threat_grammar.gd
- sketches/core-loop/src/combat/warden.gd
- sketches/core-loop/src/combat/warden_look.gd
- sketches/core-loop/src/combat/threat_mark.gdshaderinc
- sketches/core-loop/src/core/app_shell.gd
- sketches/core-loop/src/core/build_stamp.gd
- sketches/core-loop/src/core/flow.gd
- sketches/core-loop/src/core/frame_log.gd
- sketches/core-loop/src/core/thread_guard.gd
- sketches/core-loop/src/core/trees/cannon.gd
- sketches/core-loop/src/core/trees/kest.gd
- sketches/core-loop/src/core/trees/rivet.gd
- sketches/core-loop/src/core/trees/sable.gd
- sketches/core-loop/src/core/trees/tally.gd
- sketches/core-loop/src/core/trees/tarn.gd
- sketches/core-loop/src/game.gd
- sketches/core-loop/src/movement/augments.gd
- sketches/core-loop/src/movement/ball_rules.gd
- sketches/core-loop/src/movement/chase_camera.gd
- sketches/core-loop/src/movement/exception_hold.gd
- sketches/core-loop/src/movement/indicator.gd
- sketches/core-loop/src/movement/player_ball.gd
- sketches/core-loop/src/movement/rigid_ball.gd
- sketches/core-loop/src/presentation/ambient_life.gd
- sketches/core-loop/src/presentation/arena_bowl_dress.gd
- sketches/core-loop/src/presentation/arena_mind_dress.gd
- sketches/core-loop/src/presentation/audio.gd
- sketches/core-loop/src/presentation/bake_look.gd
- sketches/core-loop/src/presentation/bake_warm.gd
- sketches/core-loop/src/presentation/density.gd
- sketches/core-loop/src/presentation/destructible_kit.gd
- sketches/core-loop/src/presentation/dig_scenery.gd
- sketches/core-loop/src/presentation/hero_assets.gd
- sketches/core-loop/src/presentation/ink_outline.gd
- sketches/core-loop/src/presentation/park_props.gd
- sketches/core-loop/src/presentation/player_fx.gd
- sketches/core-loop/src/presentation/set_dressing.gd
- sketches/core-loop/src/presentation/sfx_bank.gd
- sketches/core-loop/src/presentation/site_markers.gd
- sketches/core-loop/src/presentation/spillway_scenery.gd
- sketches/core-loop/src/presentation/title_intro_player.gd
- sketches/core-loop/src/presentation/w50_asset_hooks.gd
- sketches/core-loop/src/presentation/world_fx/world_fx_sound.gd
- sketches/core-loop/src/presentation/clutter.gdshader
- sketches/core-loop/src/presentation/landmark_beam.gdshader
- sketches/core-loop/src/presentation/launch_take.gdshader
- sketches/core-loop/src/presentation/sandstone.gdshader
- sketches/core-loop/src/presentation/site_markers.gdshader
- sketches/core-loop/src/presentation/spill_water.gdshader
- sketches/core-loop/src/presentation/time_sky.gdshader
- sketches/core-loop/src/ui/auto_pause.gd
- sketches/core-loop/src/ui/choice_button.gd
- sketches/core-loop/src/ui/ending_sequence.gd
- sketches/core-loop/src/ui/keycap.gd
- sketches/core-loop/src/ui/screens.gd
- sketches/core-loop/src/world/bet_crate.gd
- sketches/core-loop/src/world/cracked_cache.gd
- sketches/core-loop/src/world/device.gd
- sketches/core-loop/src/world/events/event_ground.gd
- sketches/core-loop/src/world/interact.gd
- sketches/core-loop/src/world/interactables.gd
- sketches/core-loop/src/world/park/park_recipes.gd
- sketches/core-loop/src/world/park/park_terrain.gd
- sketches/core-loop/src/world/scatter.gd
- sketches/core-loop/src/world/terrain.gd
- sketches/core-loop/tests/device_props_asset_test.gd
- sketches/core-loop/tests/enemy_burrower_asset_test.gd
- sketches/core-loop/tests/enemy_drill_crew_asset_test.gd
- sketches/core-loop/tests/enemy_line_cutter_asset_test.gd
- sketches/core-loop/tests/enemy_miniboss_asset_test.gd
- sketches/core-loop/tests/enemy_reactor_asset_test.gd
- sketches/core-loop/tests/enemy_swarm_remnant_asset_test.gd
- sketches/core-loop/tests/scrap_pickup_asset_test.gd
- sketches/core-loop/tests/enemy_gyro_jammer_asset_test.gd
- sketches/core-loop/tests/palette_materials_pin_test.gd

**Searches it ran.**
- Every command below ran as `git -C /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe ...`. The probe is at f319feae; every read and grep was against 3080ace8a.
- `git grep -n -P '^\s*#' 3080ace8a -- 'sketches/core-loop/src/*.gd' | wc -l`: 403 lines, in 85 files (with -l). The same grep at 50e0c0020 gives 404, so LEAD-170's 292 is wrong.
- `git grep -n -P '#' 3080ace8a -- 'sketches/core-loop/src/*.gd'`: 459 lines. Of the 56 that are not whole-line comments, 53 are a `#` inside a string ("#cog", Color html, A7#9 chord names, `#define` in shader text) and 3 are trailing `# lint:` comments: build/build.gd:1323 `# lint: route seed`, core/run_state.gd:129 and game.gd:125 `# lint: session seed`.
- An awk pass over every src .gd file that tracks `"""` toggles found 6 whole-line `#` lines inside triple-quoted strings. All are in presentation/smoke_column.gd (lines 30, 32, 34, 50, 52, 54, shader `#if`/`#else`/`#endif`), so they are not comments.
- `git grep -n -P '^\s*# --- (end |.*P-C)'` over src .gd: 48 machine lines, 12 each in combat/codex_entries.gd, core/achievements.gd, core/cosmetics.gd and core/trees/world_one_cards.gd.
- `git grep -n -P '^\s*(#|//) quirk:' 3080ace8a -- sketches/core-loop/src`: 4 lines, already tagged: presentation/impact_frame.gd:16, music_prebake.gd:9, palette_materials.gd:318 and world_look.gd:541. `#\s*smoke:|# fast-lane sources:` under src: 0. `^\s*##`: 0. `#region`: 0. `\r`: 0.
- `git grep -n -P '//|/\*'` over src *.gdshader and *.gdshaderinc: 85 lines. 3 of them are `#include "res://..."` strings (clutter.gdshader:3-4, sandstone.gdshader:3). The other 82 are whole-line `//` comments: threat_mark.gdshaderinc 24, site_markers 18, sandstone 11, spill_water 11, time_sky 8, clutter 4, launch_take 4, landmark_beam 2. `/\*`: 0. dev_paint, dev_print and arena_waking_floor have none.
- Derived totals: other = 403 - 6 - 48 - 4 = 345 GDScript spans in 76 files, plus 82 shader spans in 8 files. That is 427 spans in 84 of 654 files.
- `git grep -n -P 'sha256|hash\('` over tests: about 110 lines. 15 tests hash src text: boss_pickup, device_props, enemy_anchor_crew, enemy_burrower, enemy_catch_trap, enemy_drill_crew, enemy_lamp_swarm, enemy_line_cutter, enemy_miniboss, enemy_ramp_flipper, enemy_reactor, enemy_swarm_remnant, enemy_vault, rescue_cage, scrap_pickup. For each one I read its slicing code and set it against `grep -n '^func |^\s*#'` of the src file it pins.
- Comment lines in the files those pins cover (`git grep -c -P '^\s*#'`): anchor_crew.gd, catch_trap.gd, counter.gd, lamp_swarm.gd, ramp_flipper.gd, vault.gd, rescue_site.gd and ambush_altar.gd have 0, so their pins are unaffected.
- `git grep -n -F -e '\n\n#' -e '(?:#|func)'` over tests and tools: 2 slicers stop at a comment. enemy_miniboss_asset_test.gd:140 stops at a top-level comment, which this change does not affect. enemy_reactor_asset_test.gd:96 uses reactor_relic.gd:36 as the end of `_configure`'s scope.
- I took the first 24 characters of each comment (338 distinct, `git grep -F -o -f`) and searched tests, tools and scripts for them. There were 6 hits. The one real copy is enemy_gyro_jammer_asset_test.gd:24, inside its BASE_GAMEPLAY string. The other 5 are test prose (boot_card_test, stake_devices_test, world_bet_test) or a judge fixture.
- I extracted 1231 distinct `.contains/find/count/begins_with("...")` literals from tests and tools and matched them against the comment text. Every overlap is either a code token that also appears in code (CUSTOM0, DEPTH_AWARE, SCRAPKEEP_BOOT_FAILED, unshaded) or a `not contains` check, which deleting can only help. None of them is a code-presence check that only a comment satisfies.
- `git grep -n -P 'src/[\w/]+\.gd(shader)?:\d+'` over tests, tools and scripts: these line references appear only in comments, docstrings and Node test fixtures. registry-refs.mjs refuses line refs, check-docs.mjs:195 skips `#L` anchors, and 73 .md files carry unchecked src line refs.
- Text pins in tools: park_bake.gd TOOL_FILES names src/world/park/park_stamps.gd, and park_graph.gd names park_graph.gd and park_placement.gd. `git grep -c '#'` on those three src files: 0. park_park_flume_test.gd hashes all of src only under `--docs`. The capture tools record source_sha256 but nothing compares it (`git grep source_sha256` over tests: none).
- Who reads src shader text: palette_materials_pin_test.gd:205 hashes `Shader.code` into its shape digests (sandstone through material_slots ground and rock, clutter through the clutter slot, time_sky through palette_materials.gd:382). water_flow_test, islands_sky_test, park_ground_texture_test and ink_outline_test only check for code strings.
- Who reads machine lines: tests/support/pilot_blocks.gd, called by achievement_fill_test, combat_codex_test, ui_achievements_page_test and w50_player_systems_test on achievements.gd, cosmetics.gd and codex_entries.gd. presentation_random_lint_test.gd:23-27 reads the 3 `# lint:` lines. Nothing reads the P-C markers in world_one_cards.gd.
- `git diff --name-only $(git merge-base 3080ace8a entropy/b6-bot-driver-public-calls) entropy/b6-bot-driver-public-calls`: 30 files, none under src and none of the tests this plan edits.
- `git grep -n -P 'threat_mark'` over src, assets, tools and tests: nothing includes src/combat/threat_mark.gdshaderinc (its uid appears only in its own .uid file). threat_grammar.gd:1096 includes assets/shaders/telegraph_mark.gdshaderinc.
- There are 24 `//` lines inside GDScript triple-quoted shader strings (ink_outline, fx_library, charge_halo and others). They are string data, so the judge cannot reach them.

**Parts.**
- **1. Tag the true quirks (one commit; src only; changes no code token).** Insert `quirk: ` after the `# ` on each line below. Indented lines stay at their column. Words stay as they are. Lines: boss/boss_model.gd:157,166; boss/mind_dress.gd:66; boss/requisition.gd:616; combat/enemy.gd:110,973; combat/pack_pressure.gd:169; combat/projectile.gd:46; combat/rivet_kit.gd:1143,1166; combat/threat_grammar.gd:1057,1370; combat/warden_look.gd:46; core/app_shell.gd:3,6; core/build_stamp.gd:17; core/flow.gd:181; core/frame_log.gd:3; core/thread_guard.gd:3; core/trees/cannon.gd:82, kest.gd:108, rivet.gd:106, sable.gd:92, tally.gd:104, tarn.gd:109; game.gd:444,689,1174; movement/augments.gd:486 (487 stays as its continuation); movement/ball_rules.gd:108; movement/chase_camera.gd:112 (113-114 continue), 359; movement/exception_hold.gd:3 (4 continues), 11 (12 continues); movement/indicator.gd:48,69; movement/player_ball.gd:1512; movement/rigid_ball.gd:115,116,292; presentation/ambient_life.gd:333,346; arena_bowl_dress.gd:61; arena_mind_dress.gd:41; audio.gd:153,171,186,1041; bake_look.gd:65; bake_warm.gd:198; density.gd:72; destructible_kit.gd:250; dig_scenery.gd:485; hero_assets.gd:2162,2192; ink_outline.gd:29; park_props.gd:69,1350,1492,1687; player_fx.gd:504,649,1696; set_dressing.gd:516,520; sfx_bank.gd:528,534; site_markers.gd:270; spillway_scenery.gd:450,498; title_intro_player.gd:73; w50_asset_hooks.gd:82; world_fx/world_fx_sound.gd:39; ui/auto_pause.gd:25; ui/choice_button.gd:36; ui/ending_sequence.gd:278; ui/keycap.gd:61; ui/screens.gd:1813; world/events/event_ground.gd:374,402; world/park/park_recipes.gd:858,1831; world/park/park_terrain.gd:870,883,906; world/scatter.gd:55,338,514; world/terrain.gd:109,397; boot/boot.gd:209. That is 91 tags plus 5 continuation lines. Five places need a trim, which deletes words and adds none. (a) build/consumables.gd: tag 537 (538 continues) and 539, and cut line 540 to `# warning).` so the B6 clause goes. (b) movement/rigid_ball.gd:132-133 become one line: `# quirk: _integrate_forces sets the point again on the tick after the call, so the reset is repeated on the ticks that follow it.` (c) boot/boot.gd: tag 42 and end line 43 at `(up to 16.7 ms a call).`. Also insert under `extends Node` two lines copied from the header: `# quirk: the preload cycles (combat, player_ball, rivet_kit) deadlock when loaded on separate threads.` and `# quirk: a quit in the middle of a threaded load logs script errors for every script it was reading.` (d) presentation/site_markers.gdshader: insert below line 6 `// quirk: UV.y is 0 at the top and 1 at the foot (Godot's QuadMesh).` (e) presentation/time_sky.gdshader: insert below line 7 `// quirk: No TIME or POSITION: the radiance map re-renders only on a change.` Delete everything else, including these judgement calls, which describe our own design: combat/fleet.gd:108 and combat/warden.gd:70 (the stall is the cost of our own asset load), chase_camera.gd:123-124, player_ball.gd:214-215, ball_rules.gd:20-22, the boot.gd narrative, threat_mark.gdshaderinc:1-5, site_markers.gdshader:41 and spill_water.gdshader:37-39. `--candidates` cannot find all of these quirks, because OUTSIDE_WORDS lacks Jolt, glTF, GDScript, PhysicsServer3D, ImmediateMesh and RigidBody3D. The writer uses this list, not the candidates output alone. None of the tagged lines sits inside a pinned scope, so every test stays green on this commit.
- **2. Strip the shaders and re-pin the palette shape digests (one commit).** Run `node scripts/strip-comments.mjs sketches/core-loop/src/combat/threat_mark.gdshaderinc sketches/core-loop/src/presentation/clutter.gdshader sketches/core-loop/src/presentation/landmark_beam.gdshader sketches/core-loop/src/presentation/launch_take.gdshader sketches/core-loop/src/presentation/sandstone.gdshader sketches/core-loop/src/presentation/site_markers.gdshader sketches/core-loop/src/presentation/spill_water.gdshader sketches/core-loop/src/presentation/time_sky.gdshader`. It should delete 82 and keep the 2 shader quirk lines. Then run tests/palette_materials_pin_test.gd alone in headless Godot with the scratch HOME. It reports `<case> shape` failures as `got X, want Y` for every case whose resource walk reaches sandstone, clutter or time_sky Shader.code. That should include ground_material, slot_ground, target_surface_ground, rock_material, slot_rock, slot_clutter, target_clutter, time_sky_checker and the workshop_sky/hdri_sky cases. Take the list from the output, not from me. Replace only those first values in PINS. Pixel digests must not move (the Mac Studio is the recorded macOS arm64 platform). Add no dated `# re-pinned` comment: the reason goes in the commit message and the PR text.
- **3. Strip the GDScript and re-pin the text pins (one commit).** Run `node scripts/strip-comments.mjs sketches/core-loop/src`, then `git checkout -- sketches/core-loop/src/boss/boss.gd`. boss.gd stays as it is because BASE_LOGIC_SHA's scope (boss_pickup_asset_test.gd:158-165) runs from `func _spawn_pickup` (704) to the next `\nfunc ` (761, `_step_trail`), so it covers comment lines 757-760. In the same commit, re-pin the following without adding comments.
- device_props_asset_test.gd SOURCE_PINS.cracked_cache: scope `func stand_down()` (150) to `\n\nfunc _collision_box` (328); all 8 comments (175, 268, 274, 280, 286-287, 306-307) are in it.
- SOURCE_PINS.bet_crate: `func reach_point()` (61) to EOF, since bet_crate has no _collision_box; covers 87-88.
- INHERITED_PINS device, interactables and interact: whole-file sha256, with 21, 33 and 43 comment lines. New values from `shasum -a 256` on the three files.
- enemy_burrower_asset_test.gd GAMEPLAY._set_hidden (117 up to the next \nfunc, covers 128) and ._commit (144, covers 170-171).
- enemy_drill_crew_asset_test.gd GAMEPLAY_HASHES.on_struck (245 up to ^func _die at 260, covers 259). This is LEAD-16, which closes.
- enemy_line_cutter_asset_test.gd _commit (124, covers 156) and _live (172 to 216, covers 187).
- enemy_miniboss_asset_test.gd _begin_attack (218 to 236, covers indented 221).
- enemy_reactor_asset_test.gd BASE_METHODS._configure. Line 36 is the `\n\n#` stop. Once it goes, the regex runs on to `\n\nfunc _build_crew` and also takes `var _vent_mesh`, `var _vent_material` and `class VentAssembly`, so the hash changes and the scope widens. Re-pin and say so. Changing the lookahead would keep the old hash but alters test logic, so I rejected it.
- enemy_swarm_remnant_asset_test.gd BASE_LOGIC_SHA (everything before `func _build_body()` at 193; all 15 comments).
- scrap_pickup_asset_test.gd LOGIC_SHA (`func lay_out(` 237 to `func _add(at:` 666; all 40 comments).
- enemy_gyro_jammer_asset_test.gd: delete the one line `\t# The drift phase comes from where the jammer stands, never from its runtime identity.` from the BASE_GAMEPLAY string, matching gyro_jammer.gd:54.
To get the substring values, use an uncommitted scratch script artifacts/local/g23_pins.gd (extends SceneTree). It copies each test's own slicing expression verbatim and prints sha256_text(). Run it first on the unchanged tree, where it must print every old pinned value, which proves the copy is faithful. Run it again after the strip for the new values. The commit message names each pin and says only comment lines left its scope.
- **4. Guard: none in this unit.** Leave it. A Node test like comment-lines.test.mjs's 'every comment left in the scripts is one the judge keeps', widened to src, would need an exception for boss.gd's 4 lines. That would be a list, and LEAD-170 wants the final lint with no list. The last LEAD-170 slice adds it, once boss.gd's pin is settled.

**Left, with reasons.**
- sketches/core-loop/src/boss/boss.gd:757-760: BASE_LOGIC_SHA's scope covers them and the brief says the pin stays untouched. They are the one known leftover in src. Before the no-list lint slice, the coordinator or Andrew must either re-pin with the reason (STRUCTURE-SWEEP rule 6) or end the pin's slice at `_spawn_pickup`'s last line.
- The 48 P-C block markers and the 3 `# lint:` trailing comments: the judge classes them machine and the codemod keeps them. The 12 markers in core/trees/world_one_cards.gd have no reader (pilot_blocks.gd is only called on achievements, cosmetics and codex_entries). Flag this for the lint slice; do not change it here.
- src/combat/threat_mark.gdshaderinc: nothing includes it. It is a delete candidate under rule 4. Strip its comments only; do not delete it. DESIGN-NOTES.md:1086 and E1-DENSITY.md:18 still name it as the source.
- The 24 `//` lines inside GDScript triple-quoted shader strings are string data, outside the judge and out of scope.
- tools/ and tests/ comments belong to the later LEAD-170 slices. Touch none of the in-flight bot unit's files (tools/bot_*, band_run, matchup_lab, posture_sweep, priority_proof, self_play, traversal_line, tests/bot_*, posture tests, skill_band_test, traversal_measure_test, kest_kit_test, unit/bmb_seams_case).
- The src line references in 73 Markdown files (`src/x.gd:NNN`) already drift and no check reads them; leave them.
- The 4 .md files under src are not judged; leave them.

**Done looks like.** The unit is done when every item below holds; each item is a check to run, followed by the result expected.

1. `git rev-parse HEAD` prints the brief's base before the first write.

2. `node scripts/strip-comments.mjs --dry-run sketches/core-loop/src` on the base prints no `refused` line, exits 0 and ends `total sketches/core-loop/src: would delete 427 in 84 of 654 files`. Record the real figure and reconcile it if it differs.

3. After part 1, the same dry run prints about `would delete 323 in 28 of 654 files`. That is 241 .gd spans (boot.gd 57, interact.gd 43, scrap_field.gd 40, interactables.gd 33, device.gd 21, swarm_remnant.gd 15, cracked_cache.gd 8, boss.gd 4, burrower.gd 3, ball_rules.gd 3, and 2 or 1 in the rest) plus 82 shader spans. `--candidates` lists none of the tagged lines.

4. After parts 2 and 3, the dry run prints only `sketches/core-loop/src/boss/boss.gd 4` and `total sketches/core-loop/src: would delete 4 in 1 of 654 files`. `git grep -c -P '^\s*(#|//) quirk:' -- sketches/core-loop/src` totals about 111.

5. `npm run check:token-diff -- --base <base>` shows no code-token change in any src file. Only the re-pinned tests' string literals change.

6. `git diff <base> -- sketches/core-loop/src` adds only `quirk:` comment lines.

7. The scratch pin script printed every old value on the base. The new values in all 10 tests match its post-strip output.

8. One plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit is green (shard tests are reported separately).

9. One extra call with one `--test` per focused test (list below) is green.

10. `npm run sketch:lint` is green with no BASELINE "fell to" finding. If one appears, lower that baseline, which is a scripts/ change, and then run `npm test`, `npm run format:check` and `npm run lint:js`.

11. The PR text names each pin, its scope and the reason, lists the quirk calls (including the judgement calls), boss.gd's 4 lines as the leftover, LEAD-16 as closed, and threat_mark.gdshaderinc as a delete candidate. No comment explaining code is added anywhere.

**Focused tests.**
- boss_pickup_asset_test
- device_props_asset_test
- enemy_burrower_asset_test
- enemy_drill_crew_asset_test
- enemy_line_cutter_asset_test
- enemy_miniboss_asset_test
- enemy_reactor_asset_test
- enemy_swarm_remnant_asset_test
- scrap_pickup_asset_test
- enemy_gyro_jammer_asset_test
- palette_materials_pin_test
- enemy_anchor_crew_asset_test
- enemy_catch_trap_asset_test
- enemy_lamp_swarm_asset_test
- enemy_ramp_flipper_asset_test
- enemy_vault_asset_test
- rescue_cage_asset_test
- presentation_random_lint_test
- achievement_fill_test
- combat_codex_test
- ui_achievements_page_test
- w50_player_systems_test
- water_flow_test
- islands_sky_test
- park_ground_texture_test
- ink_outline_test
- telegraph_clear_look_test
- target_material_test
- park_bake_fresh_test
- park_graph_test
- boot_card_test
- every_script_compiles_test
- unit_suite_test

**Risks.**
- All counts come from reading the judge's rules and running grep and awk, not from running node. The first dry run is authoritative, and any `refused` line has to be explained before the strip.
- The plain sketch:fast call may not pick palette_materials_pin_test. It reaches the changed shaders only through palette_materials.gd and material_slots.gd, and the two-hop pick skips a middle file named by more than 25 tests. Name it with --test. Expect the plain call itself to be very long, since 83 changed src scripts pull in the folder guards and hundreds of referrers. Use the nohup and caffeinate wait from writer rule 8.
- Re-pinning 10 tests could hide a real change if it were done blind. The guard against that is the scratch script reproducing every old value on the base before it prints the new ones, plus check:token-diff showing no src token change.
- reactor_relic `_configure`'s re-pinned scope now also takes `_vent_mesh`, `_vent_material` and `class VentAssembly`. A later mesh-only change there would trip that gameplay pin.
- Quirk calls are judgements. The coordinator's added-comments.mjs will list every tagged or inserted line (about 111). Borderline tags: enemy.gd:973, audio.gd:1041, bake_look.gd:65, destructible_kit.gd:250, indicator.gd:48, rigid_ball.gd:116, the site_markers.gdshader UV note, and boot.gd:42-43 (its own words say 'is thought to'). Borderline deletes: fleet.gd:108, warden.gd:70, chase_camera.gd:123-124.
- sketch-lint baselines fail on a count that falls. I found every baselined rule either filters whole-line comments (codeLines at sketch-lint.mjs:58-64) or strips `#…`, and src has no trailing `other` comment. If a rule does fall anyway, its baseline must drop, and that file sits under scripts/.
- Line numbers in GDScript error and backtrace output change for 83 files. Crash-harvest signatures and the notes that cite file:line go stale, though no test asserts on them.
- Changing shader text recompiles each shader once per machine (a cache miss). Nothing on screen changes.

**Not settled.**
- The exact other count and the exact palette_materials_pin_test cases that move: only running node and Godot settles them.
- Whether boss.gd's 4 lines should be resolved in this unit by re-pinning BASE_LOGIC_SHA under rule 6. The brief says no; someone must rule before the no-list lint slice.
- Whether the P-C markers in world_one_cards.gd, which nothing reads, should stay machine-classed.
- Whether to strip the unreferenced threat_mark.gdshaderinc, or leave it whole for a delete unit. I planned to strip it.
- Whether the coordinator accepts trims and inserted quirk lines copied from existing words (boot.gd, consumables.gd:540, rigid_ball.gd:132-133, two shader lines) as tagging rather than adding comments.
- Why the pool row says 292 when the tree had 404 whole-line comment lines at 50e0c0020. I could not find the method behind 292.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/gate/model-receipts.test.mjs, test 'every underscore-led name a model's spec or coverage page cites lives in one of its covered files'. It reads the raw text of the formal model's covered src files, comments included. Ten of those files change here: boot.gd, boss.gd, scrap_field.gd, flow.gd, game.gd, augments.gd, player_ball.gd, rigid_ball.gd, audio.gd and screens.gd. I ported the check to the scratch trees: 0 names missing on the base, 0 after the full strip and 0 after the tagged strip, so it holds. The plan does not list it, though, and it runs in npm test, which the writer will not run because scripts/ is unchanged.
- The plain sketch:fast call picks four rows from KNOWN-FAILING.tsv (red on main at 0d422144b), because each names a changed src file. stage_modifier_test names game.gd and ball_rules.gd and is red on both the Mac and Linux. slice1_patch_and_w1_craft_test names hero_assets.gd and spillway_scenery.gd and is red on the Mac. machine_fx_test names game.gd and density.gd and is red on Linux. posture_bands_mind_test names game.gd, is red on Linux, and is a file the in-flight unit owns. Done item 8, 'plain sketch:fast is green', cannot hold as written.
- .agents/skills/scrapkeep-verify-formal/references/rewards-findings.md:94 cites sketches/core-loop/src/boot/boot.gd:169. boot.gd loses 57 lines, so the reference goes stale. Nothing checks it: coveredFiles() drops the :line. Doc drift only.
- scripts/ledger-audit.mjs: the formal-model sync drift is advisory, and it will report the 10 covered files above as drifted. It is not a blocking check.

**Claims in the scope that are wrong.**
- Part 1 says 'None of the tagged lines sits inside a pinned scope, so every test stays green on this commit.' That is false. Part 1 (e) inserts a line into src/presentation/time_sky.gdshader. palette_materials.gd:382 preloads that shader, and palette_materials_pin_test.gd:205 hashes Shader.code into the time_sky_checker shape digest, so commit 1 turns that test red. Part 1 (d) does the same to site_markers.gdshader. Move both shader inserts into part 2. On the .gd side the claim is true: my port of the 15 hashing tests gives 0 of 71 failing on the tagged tree.
- Part 1 (b) merges rigid_ball.gd:132-133 into '# quirk: _integrate_forces sets the point again on the tick after the call...', and part 1 also tags rigid_ball.gd:116. Neither is an outside quirk. _integrate_forces at rigid_ball.gd:140-145 is this script's own override, the one that writes _pending_position back into body_state.transform. Line 116 describes our own _reset_placed.call_deferred(). Delete 116 and 132-133, and keep the tags on 115 and 292. The dry run after part 1 then reads 326 in 29 files, not 323 in 28.
- Done item 4 says 'quirk: totals about 111'. As planned the total is 103: 4 existing, plus 91 listed tags, plus 3 more (consumables 537 and 539, boot 42), plus 1 merged rigid_ball line, plus 4 inserted lines. With the rigid_ball fix it is 101. I counted this on the emulated tree.
- 'The pool's 292 is wrong; I could not find the method.' 292 is the column-0 count: `git grep -n -P '^#' 50e0c0020 -- 'sketches/core-loop/src/*.gd' | wc -l` prints 292. Indented comment lines (`^\s+#`) add 112, which gives 404. The pool undercounts by method; the arithmetic is not wrong.
- Done item 6, 'git diff adds only quirk: comment lines', is inexact. The trims add continuation lines that do not start with quirk: (consumables.gd:540 becomes '# warning).', and boot.gd:43 is shortened). The check should say every added or changed src line is a whole-line comment that the judge classes quirk.
- Part 2 says the shader command 'should delete 82'. Given eight file arguments, the codemod prints one total line per argument (24, 4, 2, 4, 11, 18, 11, 8, summing to 82), not one line saying 82.
- Minor: 'an exact sketch:fast call ... green' is impossible because of the four known-red rows above. Everything else checked out exactly. The base dry run is 427 in 84 of 654 with 0 refused (345 .gd spans in 76 files and 82 shader spans in 8), and the tagged dry run is 323 in 28. The final dry run shows only boss.gd 4, and the 15 hashed scopes that break are exactly the scout's set.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the scout's three commits and fix the order and two calls. Commit 1 (.gd only, no .gdshader) adds the quirk tags and trims, with rigid_ball.gd changed so that 115 and 292 are tagged and 116 and 132-133 are deleted. The tests stay green after it. A dry run then reads 'would delete 326 in 29 of 654 files', and --candidates lists exactly 11 lines in 6 files, all planned deletes: boot.gd 7, 16, 29, 69, 177 and 326; fleet.gd:108; threat_mark.gdshaderinc:2; warden.gd:70; chase_camera.gd:124; site_markers.gdshader:5. Commit 2 inserts the two shader quirk lines, strips the 8 shaders (eight total lines summing to 82) and re-pins only the palette_materials_pin_test shape values that its own run names. The dry run then reads 'would delete 244 in 21 of 654 files'. Commit 3 runs the strip over src, then `git checkout -- sketches/core-loop/src/boss/boss.gd`. That leaves 'would delete 4 in 1 of 654 files', all in boss.gd. Commit 3 also re-pins the 15 values in 9 test files. To get those values, skip the GDScript scratch script and start from the values predicted below. I computed them with a Node port of each test's own slicing (get_slice, find/substr, the (?ms) regexes, strip_edges, sha256 of UTF-8). The port reproduced all 71 pinned values on 3080ace8a. The focused tests going green confirms the predictions. Use a scratch script only if one value disagrees. No guard is added, which is right. Nothing else needs to change: across 251 regex constants in tests, every test and tool string literal, every code-like token that vanishes from a comment, and the sketch-lint rules (codeLines() drops whole-line comments, and no baseline key holds a line number), no other check reads text this strip removes.

**What the brief must carry.**
- An explicit override of writer hard limit 1 ('Do not edit a test's expected value'), naming exactly these values. device_props_asset_test.gd: SOURCE_PINS.cracked_cache, SOURCE_PINS.bet_crate, and INHERITED_PINS device, interactables and interact. enemy_burrower_asset_test.gd: GAMEPLAY._set_hidden and GAMEPLAY._commit. enemy_drill_crew_asset_test.gd: GAMEPLAY_HASHES.on_struck. enemy_line_cutter_asset_test.gd: _commit and _live. enemy_miniboss_asset_test.gd: _begin_attack. enemy_reactor_asset_test.gd: BASE_METHODS._configure (its scope widens to var _vent_mesh, var _vent_material and class VentAssembly). enemy_swarm_remnant_asset_test.gd: BASE_LOGIC_SHA. scrap_pickup_asset_test.gd: LOGIC_SHA. enemy_gyro_jammer_asset_test.gd: remove one line from BASE_GAMEPLAY. palette_materials_pin_test.gd: the PINS shape (first) values that the test's own output names. Pixel values must not move. Nothing else may change, and boss.gd and BASE_LOGIC_SHA stay untouched. Without this override a rule-following writer must report BLOCKED.
- Predicted new values, to confirm by running the tests. cracked_cache cf48fa64385296ca61c77ef1a312809db1b7bf40d4c2b35ff51fe92ea3cb9266. bet_crate 3b4df12e22e84a6b15091adf888726abe8b7323a60de9f88555e84b849577b2b. device b808381a1ec433876eaf6fd048d58a9e8007fe3c309d1e4c35bbfcc4d75097f7. interactables 622065816ad0d162219ccff811d9f4756f93672e040ef4de43b404bf9bc39a97. interact 1619b1cb99e2dd43b6ae85dc691c9b026a6b765a75a9eb3507e03724fa616490. burrower _set_hidden e623891ca42fceccfd14e66eeb17017988179eb3d9d365e0b6af5caf14a41c79. burrower _commit 336c0774e84ca5e714b4105fcceb4aec79f644992eff46ea03e06c2d4ae84ffa. drill_crew on_struck b0bdd67be64132bdce63554d624553a979c30565e2fae439b2e2223fcc6bad6a. line_cutter _commit 7865a6256398fa5eb0c269f9b31cc8adf4f49fdd2da0967b882d5dde16bb1d20. line_cutter _live 721a38451e0d9444e90411b41e809e61a653845f498f491779e449dabb7e8d94. miniboss _begin_attack ebdb6706498457b1a9216f0cfc32ecc273d6089107d59258de817d05b9c8e58e. reactor _configure 1f13faf12fb22313781cb445cd588b85ecf58a23562c1eeb38573e70a298b441. swarm_remnant b266145686845d5d9e2f2c7e0e5b99b3be24615371a6b48c6c6c5cfcc27ec3d9. scrap_pickup 76454afb6bbaf0444d5a8d9e15300656005df4d89a0e3a68b98b3ba97af8e45e. For gyro_jammer, delete the BASE_GAMEPLAY line '\t# The drift phase comes from where the jammer stands, never from its runtime identity.'; after that the string equals the stripped source. The palette shape values must come from the test's own got/want output.
- Commit 1 must touch no .gdshader or .gdshaderinc file. The site_markers.gdshader and time_sky.gdshader quirk inserts belong in commit 2, because palette_materials_pin_test hashes time_sky's Shader.code.
- rigid_ball.gd: tag 115 and 292, and delete 116, 132 and 133. _integrate_forces and the deferred reset are this script's own code. Optionally trim exception_hold.gd:11 so the kept note drops our own data shape 'instance id -> {"body", "rid"}:'.
- The expected figures at each step, which are real codemod runs on a scratch copy of 3080ace8a. Base: 'would delete 427 in 84 of 654 files', 0 refused. After commit 1: 'would delete 326 in 29 of 654 files' (323 in 28 without the rigid_ball change), and --candidates prints the 11 lines in 6 files listed in the better plan. After commit 2: 'would delete 244 in 21 of 654 files'. Final: only 'sketches/core-loop/src/boss/boss.gd 4' and 'would delete 4 in 1 of 654 files'. Quirk-tagged lines: 101 (103 without the rigid_ball change).
- Rewrite done item 8. The plain `npm run sketch:fast -- --base origin/entropy/gate` will pick stage_modifier_test and slice1_patch_and_w1_craft_test, both red on the Mac per KNOWN-FAILING.tsv at 0d422144b. machine_fx_test and posture_bands_mind_test are red on Linux. Green means green apart from those rows, and the writer cites the KNOWN-FAILING row for each one, with no fix attempted. posture_bands_mind_test belongs to the in-flight bot unit.
- Add one cheap extra check, `node --test scripts/gate/model-receipts.test.mjs`. It reads the covered src files' raw text, comments included; I emulated it as passing.
- Say that no formal model check (TLC) is needed: token-diff shows no code token changes in any covered file. In the PR text, note the ledger-audit drift for the 10 formal-covered files and the stale boot.gd:169 reference in rewards-findings.md:94. Leave both alone.
- Settled facts for the PR text. The pool's 292 is the column-0 count (`^#`) at 50e0c0020; the indented lines add 112. The full strip also removes 10 blank lines, in boot.gd, swarm_remnant.gd, app_shell.gd, frame_log.gd, thread_guard.gd, exception_hold.gd, hero_assets.gd, device.gd, interact.gd and interactables.gd. That removal is why reactor's '\n\n#' stop and the whole-file pins move.
