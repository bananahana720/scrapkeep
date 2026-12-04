# Scope of unit T18, round 50

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T18: shared scan-test stand-ins (LEAD-287) and a first slice of source-reading tests moved onto SourceScan (LEAD-224)

**Why.** LEAD-287 is understated. `class Recorder` (failed list plus check(label, ok, _detail)) appears byte-for-byte in 7 scan cases, not 2. All 7 copies hash the same. `_write(path, text)` appears byte-for-byte in 4 of those cases. All 7 Recorder users already preload tests/support/source_scan.gd, and Recorder exists only to catch SourceScan's t.check failures, so one copy beside SourceScan removes about 48 lines and adds no file and no preload.

LEAD-224 is real. Every one of these guards passes on an empty or unreadable file, for example `not src.contains(...)` in attack_budget_test.gd:159 and conduit_cable_test.gd:90. Lint rules L19, L22 and L24 already name the offenders, and scripts/sketch-lint.baseline.json lists them as a ratchet: 73 L19 files, 1 L22 file and 4 L24 files, 78 in all, 97 flagged lines. I ran lintL19 on a scratch copy and it printed exactly those 78 files. Moving a test onto SourceScan.text has three effects:
- the test fails on an empty or unreadable read;
- sketch-fast puts it in tier 0, because sketch-fast.mjs:690 lifts any test that names res://tests/support/source_scan.gd;
- one entry leaves the baseline.

The full list is too big for one session, and about 29 of the 78 tests have no t-shaped checker. So this unit takes a 12-file slice of tests that already hold a support/t.gd checker, avoid every file another unit owns, and include the two tests the finding names that really read source.

**Files it would change.**
- sketches/core-loop/tests/support/source_scan.gd
- sketches/core-loop/tests/unit/source_scan_case.gd
- sketches/core-loop/tests/unit/bot_driver_sources_case.gd
- sketches/core-loop/tests/unit/contraption_builders_case.gd
- sketches/core-loop/tests/unit/core_palette_colours_case.gd
- sketches/core-loop/tests/unit/model_loads_case.gd
- sketches/core-loop/tests/unit/run_state_writers_case.gd
- sketches/core-loop/tests/unit/warden_reach_ins_case.gd
- sketches/core-loop/tests/attack_budget_test.gd
- sketches/core-loop/tests/boss_plate_test.gd
- sketches/core-loop/tests/strafe_spawn_order_test.gd
- sketches/core-loop/tests/content_registry_reach_test.gd
- sketches/core-loop/tests/brindle_flume_ride_sounds_test.gd
- sketches/core-loop/tests/cableway_hanger_test.gd
- sketches/core-loop/tests/camera_aim_rest_test.gd
- sketches/core-loop/tests/conduit_cable_test.gd
- sketches/core-loop/tests/interact_prompt_binding_test.gd
- sketches/core-loop/tests/sound_twin_sites_test.gd
- sketches/core-loop/tests/vx_wire_test.gd
- sketches/core-loop/tests/unit/aim_cone_fill_case.gd
- scripts/sketch-lint.baseline.json (only its 12 L19 lines for the slice files, rewritten with --write-baseline)

**Searches it ran.**
- All searches ran from /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/probe against the tip 4362600178588bf22c44c04b2a05650e8539b59a (written ${T} below).
- `git grep -n -P 'class Recorder|func _write\(' ${T} -- sketches/core-loop/tests` printed 25 lines in 23 files. 11 of them are `class Recorder`. 7 are the same scan stand-in: unit/source_scan_case.gd:6, bot_driver_sources_case.gd:8, contraption_builders_case.gd:11, core_palette_colours_case.gd:10, model_loads_case.gd:26, run_state_writers_case.gd:68 and warden_reach_ins_case.gd:30. The other 4 are different classes that share the name: crush_order_repeat_test, damage_numbers_test, warden_hook_test and warden_reactor_test. Leave those 4.
- md5 of each Recorder body: all 7 equal (318cfa87...). md5 of `_write(path, text)` in source_scan_case, bot_driver_sources_case, contraption_builders_case and model_loads_case: all 4 equal (a95d3617...). There are 4 more `_write(path, text)` copies in non-scan save-fixture tests: settings_bindings_case, balance_report_old_record_test, invariant_guards_test and persistence_truncation_test. Leave them; SourceScan is the wrong home for them.
- `grep -c 'Recorder\.new()'`: source_scan_case 17, model_loads_case 6, contraption_builders_case 4, bot_driver_sources_case 2, warden_reach_ins_case 2, run_state_writers_case 1, core_palette_colours_case 1, so 33 call sites. `grep -c '\b_write('` (each count includes the declaration): source_scan_case 8, model_loads_case 10, bot_driver_sources_case 4, contraption_builders_case 4, so 26 lines and 22 calls.
- `git grep -l -F 'res://tests/support/source_scan.gd' ${T} -- sketches/core-loop/tests` printed 55 files. None of the 78 lint-listed files preloads SourceScan yet.
- I ran lintL19 from scripts/sketch-lint.mjs in node on a scratch archive of scripts plus sketches/core-loop/{tests,src,tools}. It printed 97 findings in 78 files: L19 in 73 files, L22 in part_levels_test, and L24 in bindings_table_test, dress_coverage_test, overpowered_pays_test and park_anchor_corner_probe_test. That matches the L19, L22 and L24 lists in scripts/sketch-lint.baseline.json. applyBaseline (sketch-lint.mjs:573-583) fails a listed file that no longer offends, so each fixed file must leave the baseline in the same commit.
- `git grep -n -P 'FileAccess\.(open|get_file_as_string)\(' ${T} -- sketches/core-loop/tests` printed 541 lines in 325 files. Narrowed to a literal `.gd"` argument (`git grep -c -P 'FileAccess\.(open|get_file_as_string)\([^)]*\.gd"'`), it printed 72 lines in 62 files. 61 of those files are in the lint's 78. The 62nd is support/boot_broken_child.gd, and its two hits are WRITE opens. The other 17 lint files read through a variable or `.source_code`.
- The literal reads that name a non-.gd path under res:// are data: 30 under src/world/park/ (JSON), 16 under assets/, 3 under design-v3/ and others. ambient_homes_test.gd:27 and dam_gates_test.gd:48, which the finding names, read park JSON. They read data, not source, so they are out of scope.
- Hand search for source reads the lint misses (variable or ternary arguments): boss_plate_test.gd:168 and :174 (through the ADDED_CODE and BRANCHED_CODE path keys), codex_coverage_test.gd:129 and :152, and enemy_motion_test.gd:75. These are not source: arena_stands_camp_test (reads a .py recipe), park_park_islands_test (reads a .md page), seed_isolation_test and item_fuzz_smoke_test (read files the test wrote).
- Checker survey of the 78 files: about 49 hold a support/t.gd object (t, _t or _test). 17 use their own `func _check(ok, msg)`: boss_pickup_asset, dam_asset, device_props_asset, the enemy_catch_trap, gyro_jammer, miniboss, ramp_flipper, reactor, swarm_remnant, swatter, vault and winch_drone asset tests, kit_cue_level, rescue_cage_asset, scrap_pickup_asset, why_callout and world_one_rtree. About 12 more show neither shape: attack_facts_enemy, find_in_fight, hero_asset_sculptor, mass_icon, pick_card_clarity, pilot_rig_liveliness, set_dressing, status_marks, tree_safe_picks, w45_visual_flair, part_levels and dress_coverage.
- Overlap check. I ran `git diff --name-only ${T}...origin/entropy/<branch>` for the four pushed branches. c15-mind-deck-in-combat touches highdraft_combat_test and kit_cue_level_test (both L19-listed) and the baseline. t17-stand-ins-and-scenery-reset touches highdraft_scenery_test and world_fx_dressing_test (both L19-listed) and the baseline. d7-stage-pages-cite-names and v8-material-helpers-reused touch no file in this plan. T16, G35 and V9 are not pushed, and their owned lists in r49-v9.md line 49 name no file in this plan. The C15 brief names slice1_patch_and_w1_craft_test.
- Overlap with this round's candidates: `git grep -l -P '<every name in LEAD-167, 288, 289, 290, 220 and 78, plus bot_driver>' ${T} -- sketches/core-loop/tests` crossed with the lint list hit only device_props_asset_test (bonus_cores, so C16), highdraft_combat_test (can_leave_husk, so K4 and C15) and stage_beats_test (LoreRows, so K4). All three are kept out of the slice. bot_driver_sources_case.gd is the only plan file that B12's area reaches.

**Parts.**
- **1. One Recorder and one scratch writer in SourceScan (LEAD-287).** In sketches/core-loop/tests/support/source_scan.gd, add `class Recorder` (the 7-line body as it stands: `var failed: Array[String] = []` and `func check(label: String, ok: bool, _detail: String = "") -> bool`) and `static func write(path: String, text: String) -> void` (open with WRITE, store_string, close, unchanged). In each of the 7 cases, delete `class Recorder` and change every `Recorder.new()` to `SourceScan.Recorder.new()` (33 sites). In source_scan_case, bot_driver_sources_case, contraption_builders_case and model_loads_case, delete `func _write` and change every `_write(` to `SourceScan.write(` (22 calls). One commit. Why this home: every user already preloads SourceScan, and Recorder stands in for the t contract that SourceScan calls, so nothing new is preloaded and no file is added. The alternative is a new tests/support/scan_recorder.gd whose script is the Recorder: call sites stay `Recorder.new()` behind one const line per case, but it costs a new file plus its tracked .uid (lint L18) and still leaves `_write` with no home. The writer weighs both and says which in the PR. write() keeps today's behaviour: it does not check the open, and a failed open errors exactly as it does now. Nothing that counts checks changes, because Recorder is never the real t.
- **2. First slice of LEAD-224: 12 tests read source through SourceScan.text.** Replace each hand read with `SourceScan.text(<the test's existing T>, "<same path>")` and add `const SourceScan := preload("res://tests/support/source_scan.gd")` where it is missing:
- attack_budget_test.gd lines 152, 155 and 158, with _test. Leave line 198: `script.source_code =` builds a fixture.
- boss_plate_test.gd lines 163, 168 and 174, with _t. The lint flags only 163; move all three. Keep the 'boss_plate.gd is readable' check.
- strafe_spawn_order_test.gd line 46, with the local t.
- content_registry_reach_test.gd line 47, with _t.
- brindle_flume_ride_sounds_test.gd line 146, with the t parameter.
- cableway_hanger_test.gd line 160, with _t.
- camera_aim_rest_test.gd line 200, with _t.
- conduit_cable_test.gd line 89, with t.
- interact_prompt_binding_test.gd line 64, with _t.
- sound_twin_sites_test.gd line 75, with _t.
- vx_wire_test.gd line 102, with _t.
- unit/aim_cone_fill_case.gd line 43, with t.
SourceScan.text calls t.check only when a read fails, so check counts and output on a good read are unchanged. Then run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` and confirm that `git diff origin/entropy/gate -- scripts/sketch-lint.baseline.json` removes exactly those 12 L19 lines and adds nothing. One commit.

**Left, with reasons.**
- The other 66 lint-listed files and the 2 hidden readers. In the same order as the deliberately excluded files below:
- Owned by in-flight or same-round units, take after those land: highdraft_combat_test (C15, K4), kit_cue_level_test (C15), slice1_patch_and_w1_craft_test (named in C15's brief; red on main), highdraft_scenery_test and world_fx_dressing_test (T17), stage_beats_test (K4, LEAD-288), device_props_asset_test (C16).
- Hashes protected source: boss_pickup_asset_test. Hard limit 6 protects BASE_LOGIC_SHA; switching to SourceScan.text would keep the text and the hash, but take it only in a slice whose brief names it.
- Reads source to compile a patched copy, not to scan it: tree_safe_picks_test and ultimate_knobs_test. They can still move to SourceScan.text in a later slice.
- Read `.source_code` of a loaded script (L24): overpowered_pays_test and park_anchor_corner_probe_test. Same for part_levels_test (L22), bindings_table_test and dress_coverage_test (L24).
- No t-shaped checker (17 own `_check(ok, msg)` tests and about 12 with neither shape, listed under searches): a second slice must first decide how such a test hands SourceScan a checker. Do not add a `check` adapter per test without weighing it.
- Hidden readers the lint misses: codex_coverage_test.gd:129 and :152, and enemy_motion_test.gd:75. enemy_motion_test's `_body_owns_pose` returns false on a missing file, so moving it makes that guard stricter and needs its own look.
- Still plain to move, for slice 2: ambient_view, arena_posture_record, attack_facts_enemy, conduit-free others such as fleet_rogue_hand, foreman_sync, fub_enemy_materials, fusion_pairing, interact-free line_view, nixie_rail, page_structure, park_events_industrial, park_natural_projection, profile_store, set_piece_lines, sound-free tally_look, tarn_look, telegraph_timing_reactor, unit/activity_rows_case, unit/weight_table_case, w45_combat_formal_fixes, w47_h1_heroes, w50_ui_stage_d, weapon_ball_craft, work_machines, find_in_fight, hero_asset_sculptor, mass_icon, pick_card_clarity, pilot_rig_liveliness, set_dressing, status_marks, w45_visual_flair, why_callout, world_one_rtree, enemy_anchor_crew, enemy_burrower, enemy_drill_crew, enemy_lamp_swarm, enemy_line_cutter, dam_asset, rescue_cage_asset, scrap_pickup_asset and the own-_check enemy asset tests.
- ambient_homes_test.gd and dam_gates_test.gd, though the finding names them as examples: they read park JSON data, not source. The lint does not list them, and dam_gates_test belongs to T16.
- The 4 non-scan `_write(path, text)` copies (settings_bindings_case, balance_report_old_record_test, invariant_guards_test, persistence_truncation_test). They write save fixtures, and moving them into SourceScan would give them the wrong home. Two of them also differ in local names. Not worth a new helper file.
- The 4 other `class Recorder` classes (crush_order_repeat_test, damage_numbers_test, warden_hook_test, warden_reactor_test). They are different stand-ins that share a name.

**Done looks like.** These must hold at the unit's head:
- `git grep -n -P '^\\tvar failed: Array\\[String\\] = \\[\\]$' -- sketches/core-loop/tests` prints one line, in tests/support/source_scan.gd.
- `git grep -n -P '^func _write\\(' -- sketches/core-loop/tests/unit/source_scan_case.gd sketches/core-loop/tests/unit/bot_driver_sources_case.gd sketches/core-loop/tests/unit/contraption_builders_case.gd sketches/core-loop/tests/unit/model_loads_case.gd` prints nothing.
- `git grep -n -P 'FileAccess|DirAccess' -- <the 12 slice files>` prints nothing.
- Each of the 12 slice files contains `res://tests/support/source_scan.gd`, so sketch-fast puts it in tier 0.
- Against origin/entropy/gate, scripts/sketch-lint.baseline.json loses exactly the 12 slice entries from L19 and gains nothing, and `npm run sketch:lint` is green.
- No expected value is edited, no check is removed, and no comment is added.
- unit_suite_test and the 11 SceneTree slice tests pass with the same check counts as at the base. The 11 are every slice test except aim_cone_fill_case, which runs inside unit_suite_test.
- The plain `npm run sketch:fast -- --base origin/entropy/gate` passes. It picks the 55 tests that name source_scan.gd.
- The PR names SourceScan's existing controls in tests/unit/source_scan_case.gd ('text fails on a file that does not open', 'text fails on an empty read') as what makes every moved guard fail on an unreadable or empty input.

**Focused tests.**
- unit_suite_test. It runs source_scan_case, bot_driver_sources_case, contraption_builders_case, core_palette_colours_case, model_loads_case, run_state_writers_case, warden_reach_ins_case and aim_cone_fill_case. Name it in one extra call with --base-check, and make that call besides the plain one, not instead of it.
- attack_budget_test. It is marked `# smoke: solo timeout=360s` and takes about 200 s.
- boss_plate_test
- strafe_spawn_order_test
- content_registry_reach_test
- brindle_flume_ride_sounds_test
- cableway_hanger_test
- camera_aim_rest_test
- conduit_cable_test
- interact_prompt_binding_test
- sound_twin_sites_test. Memory notes an intermittent 'resources still in use' warning on the sound twin tests; rerun it alone on the base before calling it red.
- vx_wire_test
- npm run sketch:lint (removing the L19 entries)
- One plain `npm run sketch:fast -- --base origin/entropy/gate`. Because source_scan.gd changes, it picks all 55 tests that name it.

**Risks.**
- scripts/sketch-lint.baseline.json is shared. C15's and T17's pushed branches already edit it, and V9 and G35 rewrite it after merges. T18 only removes 12 L19 lines that no other unit touches. A merge conflict is settled by keeping the gate's blocks and rerunning --write-baseline, never by hand edits.
- Changing source_scan.gd makes sketch-fast pick all 55 tests that name it, a long but correct selection. One plain call, waited for in the background as the rules say.
- `SourceScan.Recorder.new()` uses an inner class through a preloaded const. That works in Godot 4.7, but the writer should see unit_suite_test pass before going on to part 2.
- Moving a read makes each guard stricter: an empty or unreadable file now fails where `not x.contains(...)` used to pass. That is the intended strengthening, and no file in the slice reads a path that is empty today.
- B12 cuts tools/bot_driver.gd. If its brief has it edit tests/unit/bot_driver_sources_case.gd (for example the `texts.has("res://tools/bot_cadence.gd")` assertion), land B12 first. T18's edit to that file is only the Recorder and _write moves and rebases trivially.

**Not settled.**
- Overlap with this round's other candidates: K4, G36, C16 and B12 share no file in this slice. Two remote overlaps: scripts/sketch-lint.baseline.json, if K4 or C16 clear an entry, and bot_driver_sources_case.gd, only if B12's brief edits it. T18 can land in any order. If B12 edits bot_driver_sources_case, B12 should go first.
- Whether `write` should live in SourceScan at all, or stay as 4 local copies. It saves 12 lines, but rule 7 warns against widening an interface to save a few lines. I recommend moving it, because all 4 users write scratch scripts for SourceScan's own controls. Leaving it is acceptable if the reviewer objects; the Recorder move is the main gain.
- Whether the lint misses more source reads than the 3 I found by hand. I found boss_plate_test:168 and :174, codex_coverage_test:129 and :152, and enemy_motion_test:75. My variable-argument search was heuristic: it looked for vars named source, src or code, or arguments named script, SOURCE or *_SRC. A complete count would need L19 widened to follow const Dictionary keys and Roster rows, which is a separate lint unit.
- How slice 2 should hand SourceScan a checker in the roughly 29 tests that keep their own `_check(ok, msg)` or none. Options are a T.new() kept only for the reads, or turning each test's _check into the T it already almost is. I did not settle it, and it decides whether those tests are worth moving.
- I ran no Godot. Every claim rests on reads, git grep, and the lint run in node on the scratch copy under /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t18/.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed caller that breaks a test. Searched: `git grep -n -P '\.Recorder\b'` over sketches and scripts. It printed 3 hits, all for other classes: camp_trial_test:111 `Trial.Recorder`, stage_beats_test:92 `StageBeats.Recorder` and tools/bot_run.gd:278. No outside file preloads any of the 7 scan cases. `git grep -n -P '(source_scan|bot_driver_sources|contraption_builders|core_palette_colours|model_loads|run_state_writers|warden_reach_ins)_case'` outside .md files hit only the cases' own temp-dir names. scripts/*.mjs, .agents/ and the live .md pages name no Recorder. scripts/ci/dated-records.json lists none of the plan's files.
- Missed duplicate (not a caller): tests/craft_materials_pin_test.gd:52 holds an 8th `class Recorder`. V8 added it and it landed on the gate at 76237db after the scout's tip. Its body is the same plus `var skipped` and `func skip()`, and it serves Digest (tests/support/resource_digest.gd), not SourceScan. Leave it, because SourceScan is the wrong home for it. But it breaks the scout's first done grep (see wrong_claims).
- Missed pool row: LEAD-197 (open, kind A) already asks for the same Recorder dedup. In its words, 'the same six-line Recorder class sits in four cases under tests/unit/ ... One helper for each, in tests/support/'. Its other half is the platform-pin question (RECORDED_ON against tests/support/platform_pin.gd). T18 settles LEAD-197's Recorder half, and the pool update must say so. The platform half stays open.
- Missed precedent for the scout's unsettled slice-2 question: shot_bits_test.gd (lines 322 to 329) and threat_sites_test.gd (lines 147 to 181) already pass `self` to SourceScan, because each defines its own `func check(label: String, ok: bool, detail: String)`. A test with its own checker can do the same after it widens `_check(ok, msg)` to that signature. That needs no adapter class.

**Claims in the scope that are wrong.**
- The first done criterion is wrong at the current gate. `git grep -n -P '^\tvar failed: Array\[String\] = \[\]$' origin/entropy/gate -- sketches/core-loop/tests` printed 8 lines: the 7 cases plus craft_materials_pin_test.gd:53 (V8). After T18 it prints 2 lines, source_scan.gd and craft_materials_pin_test.gd, not 1. Scope the grep to tests/unit and tests/support, or expect those two lines.
- 'The plain sketch:fast picks the 55 tests that name source_scan.gd' is wrong in number and in kind. At origin/entropy/gate, 56 files name it: 25 top-level tests, 29 tests/unit cases and 2 support files. selectTests (sketch-fast.mjs:687-690) adds only the top-level referrers. After T18 that is 25 + 11 = 36 at tier 0, and the cases run through unit_suite_test. 36 is more than HUB_TESTS = 25, so source_scan.gd becomes a reported hub (sketch-fast.mjs:692 and 1744). That is a notice, not a failure. The brief should not pin a count.
- 'sketch-fast puts it in tier 0 because it names source_scan.gd' is right but understated. Line 690 lifts the test to tier 0 for every file the test names, its preloads included, not only for the file it reads as source. attack_budget_test (solo, timeout=360s, 120.6 s in sketch-fast.timings.json) names game.gd, intent.gd, counter.gd, chaser.gd, attack_budget.gd, augments.gd, director.gd, park_defs.gd and run_tier.gd. After T18, any later unit that changes one of those files runs it regardless of the budget. The same holds for boss_plate_test (17.4 s), sound_twin_sites_test (solo, 10.2 s) and vx_wire_test (solo, 8.1 s). This is what LEAD-224 asks for, but the cost should be stated, not implied.
- Minor: the LEAD-224 summary says 'Every one of these guards passes on an empty or unreadable file'. boss_plate_test is the exception for its first read, because it already checks 'boss_plate.gd is readable'. That check stays: removing it would remove a check label.
- Base: the scope is written against 4362600178, but origin/entropy/gate is now 76237db96 (V8 and D7 merged). `git diff --name-only 4362600178 origin/entropy/gate` touches none of T18's 20 files, so the plan stands. The brief must name the new base.

**Overlap with the unit in flight.**
- scripts/sketch-lint.baseline.json is shared with C15 (pushed; it removes 4 L20 entries for src/boss/mind_attacks.gd) and T17 (pushed; it removes 5 L14 entries for dispatcher.gd and spillway_scenery.gd). T18 removes only 12 L19 file keys, which are separate blocks. V9 and G35 do not change the baseline. Land T18 after them and settle any conflict with --write-baseline on the merged tree.
- No other overlap. `git diff --name-only 4362600178...origin/entropy/<b>` for c15-mind-deck-in-combat (37 files), t17-stand-ins-and-scenery-reset (6), v9-dead-fallbacks-and-string-reach (9), g35-hook-stderr-and-dated (9), v8 and d7 touches none of the 19 test files or source_scan.gd. T16 is not pushed. Its brief r48-t16.md names bot_driver_sources_case, model_loads_case and run_state_writers_case only in its list of other units in flight (T15's list, now landed). No pushed branch adds a new `class Recorder`, `_write` or test `FileAccess` read.
- This round's candidates: K4, G36 and C16 share no file. I ran a git grep of every LEAD-167/288/289/290/220/78 name, plus bot_driver, machine lock and tally, over the 20 plan files. It hit only bot_driver_sources_case.gd, which names tools/bot_driver.gd: B12's area. Its assertions name bot_cadence.gd and skill_band.gd and weapon_driver private members. B12 needs to edit it only if it moves one of those. T18 can land in any order. If B12's brief edits bot_driver_sources_case, land B12 first; T18's edit there rebases trivially.

**The plan the check recommends.** No plan leaves materially less code. I checked the scout's plan by applying it in a scratch copy, /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t18b/tree, and running its own lint code in node:
- The 7 Recorder classes and 4 `_write` copies were removed, `class Recorder` and `static func write` were appended to source_scan.gd, `Recorder.new()` became `SourceScan.Recorder.new()` (33 sites) and `_write(` became `SourceScan.write(` (22 calls).
- In the 12 slice files, `FileAccess.get_file_as_string(` became `SourceScan.text(<checker>, `, with a preload where one was missing.
- lintL19 went from 97 findings in 78 files to the same set minus exactly the 12 slice files. It added nothing at L19, L22 or L24.
- L1, L13, L15 and L17 on the 20 changed files show only the baselined L15 count in camera_aim_rest_test, which is unchanged.
- removedChecks (scripts/lib/fast-diff-checks.mjs) reports 0 removed labels in every changed file.
- No slice file matches FOLDER_SCAN, so none becomes a folder guard that runs on every src change.

Two adjustments:
(1) Weigh dropping attack_budget_test from slice 1. Its source part is 4 checks, but tier 0 lifts a 120 s solo test for 9 src files, game.gd among them, on every later unit. If it stays, say so in the PR as an accepted cost.
(2) Name write's second parameter `body`, not `text`. In source_scan.gd a parameter named `text` shadows the static func `text`, which raises a SHADOWED_VARIABLE warning (not an error; project.godot does not escalate warnings).
Keeping `write` in SourceScan is acceptable. Leaving the 4 `_write` copies is also acceptable, and Recorder is the main gain.

**What the brief must carry.**
- Base on the current origin/entropy/gate (76237db96 or later), not 4362600178. Diffs since then touch no T18 file.
- Cite LEAD-197 next to LEAD-287. T18 settles LEAD-197's Recorder half (one Recorder in tests/support). LEAD-197's platform-pin half stays open and keeps its row with that half only.
- Leave the 8th Recorder in tests/craft_materials_pin_test.gd (V8). It adds `skipped` and `skip()`, serves Digest and does not preload SourceScan. Fix the done grep: limit it to sketches/core-loop/tests/unit and tests/support so it prints the one line in source_scan.gd, or expect craft_materials_pin_test.gd:53 as the second line.
- Write the helper as `static func write(path: String, body: String) -> void`, so it does not shadow `SourceScan.text`. Append `class Recorder` and `write` after the existing functions. Add no comment.
- State the selection effect in the PR. sketch-fast.mjs:690 lifts each moved test to tier 0 for every file it names, preloads included. attack_budget_test (solo, about 120 s) would then always run on changes to game.gd, counter.gd, chaser.gd, director.gd and 5 others. The coordinator should decide in the brief whether attack_budget_test stays in slice 1 or moves to a later slice.
- Replace the '55 tests' wording. The plain call picks the top-level tests that name source_scan.gd: 25 at the gate today, 36 after T18. Changing source_scan.gd then prints a 'hub files changed' notice (more than HUB_TESTS = 25), and that notice is expected. Run unit_suite_test in a separate `--test unit_suite_test --base-check` call besides the plain call.
- The baseline removes 12 L19 keys and adds nothing. A scratch run of lintL19 confirmed exactly those 12 files leave. After merging the gate, regenerate with `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`, never by hand. C15 changes L20 lines and T17 changes L14 lines in the same file.
- Keep boss_plate_test's 'boss_plate.gd is readable' check, because removing it is a removed check label. Move all three of its reads (lines 163, 168 and 174), not only the one the lint flags.
- For slice 2, record the precedent: shot_bits_test and threat_sites_test pass `self` to SourceScan with their own `check(label, ok, detail)`. A test with `_check(ok, msg)` can take that shape instead of gaining an adapter class.
