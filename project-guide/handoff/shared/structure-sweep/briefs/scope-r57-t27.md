# Scope of unit T27, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T27: every top-level test prints a check as `[label] detail -> PASS|FAIL` (LEAD-260)

**Why.** The standard check line is `[label] detail -> PASS|FAIL`. tests/support/t.gd check() prints it, sketches/core-loop/CONTRACTS.md:384 documents it, and both parsers read it: scripts/known-failing.mjs failedChecks() (label regex `^\[(.+?)\] .*-> FAIL\b`) and scripts/sketch-fast.mjs failingChecks() (`^\s*\[([^\]]+)\]`; T25 owns that file, and I only read it). At tip 80ed26881, 81 top-level tests print other shapes, not the 39 the lead estimated:
(a) A line that starts with FAIL (`"%s %s" % ["PASS" if ok else "FAIL", label]`, `print("FAIL: ", what)`, `"FAIL report count ..."`). failedChecks() reports each one only as `unlabelled failing line: ...`.
(b) `label -> FAIL` with no brackets. failedChecks() also reports it as unlabelled. sketch-fast still guesses a label from it.
(c) `  label: FAIL (detail)` and `printerr("x_test FAIL: ...")`. Neither parser sees these at all.
None of these tests has a KNOWN-FAILING.tsv row, and no script or test parses their check lines. The one exception is tools/blender/dig_stone/verify.py, which pins two `... -> FAIL` substrings of dress_mds_assets_test. So the change does not touch any ledger row.
The plan has two parts:
- **Part 1, move 25 tests onto t.gd.** Their local helper already takes (label, ok[, detail]), the same order as t.check(), so each call site is a plain rename. The helpers, counters and hand-written verdicts are deleted.
- **Part 2, fix the print line in place in 56 tests.** These helpers take (ok, label), only print on failure, or print inline. T14 (commit 755e4fc25) set this precedent. Moving them onto t.gd would mean swapping arguments at about 1,700 call sites. That is pool row TT-07's job and does not fit one session.
Both parts are mechanical, and each check keeps its condition.

**Files it would change.**
- sketches/core-loop/tests/audio_board_test.gd
- sketches/core-loop/tests/audio_music_layers_test.gd
- sketches/core-loop/tests/build_charge_layers_test.gd
- sketches/core-loop/tests/discovery_rest_onscreen_test.gd
- sketches/core-loop/tests/discovery_burst_cogs_test.gd
- sketches/core-loop/tests/mind_attack_families_test.gd
- sketches/core-loop/tests/mind_escape_guarantee_test.gd
- sketches/core-loop/tests/part_levels_test.gd
- sketches/core-loop/tests/presentation_motifs_test.gd
- sketches/core-loop/tests/presentation_v3_test.gd
- sketches/core-loop/tests/relay_charge_test.gd
- sketches/core-loop/tests/run_store_refusal_test.gd
- sketches/core-loop/tests/shot_bits_test.gd
- sketches/core-loop/tests/shot_bits_live_test.gd
- sketches/core-loop/tests/slot_growth_sweep_test.gd
- sketches/core-loop/tests/stack_sweep_test.gd
- sketches/core-loop/tests/storm_lattice_combat_test.gd
- sketches/core-loop/tests/survival_count_test.gd
- sketches/core-loop/tests/w45_evolutions_test.gd
- sketches/core-loop/tests/w45_visual_flair_test.gd
- sketches/core-loop/tests/dress_wak_assets_test.gd
- sketches/core-loop/tests/dress_gpw_test.gd
- sketches/core-loop/tests/dress_gpw_fallback_test.gd
- sketches/core-loop/tests/jukebox_show_test.gd
- sketches/core-loop/tests/moss_shelter_test.gd
- sketches/core-loop/tests/asset_registry_test.gd
- sketches/core-loop/tests/clutter_kit_asset_test.gd
- sketches/core-loop/tests/companion_model_test.gd
- sketches/core-loop/tests/contraptions_materials_test.gd
- sketches/core-loop/tests/dam_asset_test.gd
- sketches/core-loop/tests/dress_mhl_assets_test.gd
- sketches/core-loop/tests/dress_mhp_assets_test.gd
- sketches/core-loop/tests/dress_mwb_assets_test.gd
- sketches/core-loop/tests/enemy_bola_thrower_asset_test.gd
- sketches/core-loop/tests/enemy_boom_tender_asset_test.gd
- sketches/core-loop/tests/enemy_catch_trap_asset_test.gd
- sketches/core-loop/tests/enemy_chaser_asset_test.gd
- sketches/core-loop/tests/enemy_deflector_asset_test.gd
- sketches/core-loop/tests/enemy_gyro_jammer_asset_test.gd
- sketches/core-loop/tests/enemy_hooker_asset_test.gd
- sketches/core-loop/tests/enemy_lobber_asset_test.gd
- sketches/core-loop/tests/enemy_mag_trapper_asset_test.gd
- sketches/core-loop/tests/enemy_miniboss_asset_test.gd
- sketches/core-loop/tests/enemy_netcaster_asset_test.gd
- sketches/core-loop/tests/enemy_plated_brute_asset_test.gd
- sketches/core-loop/tests/enemy_ramp_flipper_asset_test.gd
- sketches/core-loop/tests/enemy_reactor_asset_test.gd
- sketches/core-loop/tests/enemy_rogue_asset_test.gd
- sketches/core-loop/tests/enemy_swatter_asset_test.gd
- sketches/core-loop/tests/enemy_winch_drone_asset_test.gd
- sketches/core-loop/tests/miniboss_phase_test.gd
- sketches/core-loop/tests/persistence_truncation_test.gd
- sketches/core-loop/tests/plate_cue_test.gd
- sketches/core-loop/tests/rogue_phase_test.gd
- sketches/core-loop/tests/run_entrance_doc_test.gd
- sketches/core-loop/tests/run_store_test.gd
- sketches/core-loop/tests/spillway_scenery_test.gd
- sketches/core-loop/tests/tripo_variants_test.gd
- sketches/core-loop/tests/water_edges_test.gd
- sketches/core-loop/tests/water_flow_test.gd
- sketches/core-loop/tests/boss_pickup_asset_test.gd
- sketches/core-loop/tests/device_props_asset_test.gd
- sketches/core-loop/tests/dress_mds_assets_test.gd
- sketches/core-loop/tests/dress_cua_assets_test.gd
- sketches/core-loop/tests/dress_mhi_assets_test.gd
- sketches/core-loop/tests/dress_mdm_assets_test.gd
- sketches/core-loop/tests/dress_mhs_assets_test.gd
- sketches/core-loop/tests/dress_mhd_assets_test.gd
- sketches/core-loop/tests/enemy_swarm_remnant_asset_test.gd
- sketches/core-loop/tests/enemy_vault_asset_test.gd
- sketches/core-loop/tests/hero_asset_sculptor_test.gd
- sketches/core-loop/tests/material_slots_test.gd
- sketches/core-loop/tests/pilot_rig_liveliness_test.gd
- sketches/core-loop/tests/set_dressing_test.gd
- sketches/core-loop/tests/target_material_test.gd
- sketches/core-loop/tests/warden_mind_asset_test.gd
- sketches/core-loop/tests/warden_tell_read_test.gd
- sketches/core-loop/tests/launch_ring_ramp_test.gd
- sketches/core-loop/tests/launch_ring_real_ball_test.gd
- sketches/core-loop/tests/discovery_part_card_test.gd
- sketches/core-loop/tests/pattern_dps_test.gd
- sketches/core-loop/tools/blender/dig_stone/verify.py

**Searches it ran.**
- Canonical shape: git grep -n -P 'FAIL' 80ed26881 -- scripts/known-failing.mjs scripts/lib/godot-test-runner.mjs scripts/sketch-fast.mjs. It showed failedChecks() at known-failing.mjs:219-232 (label regex `^\[(.+?)\] .*-> FAIL\b`, else 'unlabelled failing line'), godot-test-runner errorLine `^(SCRIPT ERROR|ERROR|FAIL)\b` and countChecks on '-> PASS'/'-> FAIL', and sketch-fast failingChecks() at 858-870 (I only read it; T25 owns it).
- The shared helper: git show 80ed26881:sketches/core-loop/tests/support/t.gd. check() prints `[%s] %s -> %s`, and verdict() prints `suite: PASS|FAIL (...)` and returns the exit code. CONTRACTS.md:384 documents the same shape. A git grep for '-> FAIL' or 'FAIL' in tests/support gave 4 GDScript hits: t.gd (2) and word_budget_fight.gd (2), both canonical.
- Usage of t.gd: 1,019 tests call T.new. The common form is `const T := preload("res://tests/support/t.gd")` (991 files), `var _t := T.new("<name>")` (614) and `quit(_t.verdict())` (733).
- git grep -n -P 'print(err)?\("FAIL' 80ed26881 -- 'sketches/core-loop/**/*.gd': 20 lines in 18 files.
- git grep -h -o -P '"FAIL[ :%][^"]{0,12}' 80ed26881 -- 'sketches/core-loop/**/*.gd' | sort | uniq -c: 304 hits are verdict suffixes `"FAIL (%d)`, 9 are `"FAIL report count`, and the rest are bare-FAIL prints.
- On a scratch copy of tests/: grep -n -P 'print(err)?\("%s[ :]' | grep for `["PASS" if`: 41 helper lines in 41 files print `PASS|FAIL label`.
- grep -n -P 'print(err)?\(.*->' | not starting with `[`: 22 lines print `label -> PASS|FAIL` with no brackets, in the form `"%s -> %s"` or `what, " -> ", ...`.
- Completeness sweep: grep for 'else "FAIL|"FAIL" if|"FAIL"\s*\+|"FAIL"\)', minus the bracket form, verdicts and MAPCHECK/PLANTED/HANDOVER. Its 19 hits outside my list all proved canonical, report rows, verdicts or T25's files. grep for printerr/push_error with FAIL found 2 (jukebox_show, moss_shelter).
- Call sites in the 58 files of the first-pass list: 1,318 calls to _check/_report/_ok/_expect. The (ok, label)-first helpers carry most of them. The 25 label-first files have about 353 call sites.
- Consumers: git grep of the 81 test names in scripts, tools, tests and src (excluding *.md and timings) found only selection lists, sketch-lint.baseline.json L19 entries, comments, and tools/blender/dig_stone/verify.py:78,83, which pins `bed_floor GLB exists -> FAIL` and `cut_face_long landform budget ... -> FAIL`. No KNOWN-FAILING.tsv row names any of the 81. No test runs any of them as a child.
- git grep -n -P 'MDM_CHECK|CUA check|MWB_FAILURE|FAIL MHL|report count' outside the tests: only a gate.test.mjs parser fixture string and sketches/core-loop/tools/blender/cosmetics/HANDOFF.md:18-20, a record of a past run.
- MAPCHECK/PLANTED/HANDOVER report rows: git grep -l found readers in scripts/gate/map-standard-receipt.mjs, snag-sweep-receipt.mjs and world1-bands.rows.json, so those rows stay out of scope.
- Overlap: within the 81 files, the `.md` mentions (D12) are in 25 files; `_parts` or cancel_attack (C23/C22) is in device_props_asset_test.gd:117,274 and enemy_ramp_flipper_asset_test.gd:106 (plus a comment in enemy_swatter_asset_test.gd:124); the T28 set (a*_test.gd, 93 files) shares asset_registry_test, audio_board_test and audio_music_layers_test.

**Parts.**
- **Part 1: move 25 label-first tests onto tests/support/t.gd.** Files: audio_board, audio_music_layers, build_charge_layers, discovery_rest_onscreen, discovery_burst_cogs, mind_attack_families, mind_escape_guarantee, part_levels, presentation_motifs, presentation_v3, relay_charge, run_store_refusal, shot_bits, shot_bits_live, slot_growth_sweep, stack_sweep, storm_lattice_combat, survival_count, w45_evolutions, w45_visual_flair, dress_wak_assets, dress_gpw, dress_gpw_fallback, jukebox_show and moss_shelter (each `<name>_test.gd`).

In each file:
- Add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("<file basename>")`. Use `_t`, because relay_charge and survival_count already have a local `t`.
- Rename every call of the local helper to `_t.check(` with the same arguments: `_check(`, `_report(`, or the public `check(` in shot_bits and dress_wak_assets. Match with `(?<![\w.])(_check|_report|check)\(` so that `_check_seeded_charge()` and the like stay untouched. t.check(label, ok, detail = "") matches every one of these signatures.
- Delete the helper function and its `_failures`/`failures`/`_reports`/`_checks` vars, and replace the hand-written verdict print and its quit with `quit(_t.verdict())`.
- Where a report-count guard exists, replace it with `_t.eq("every check reported", _t.checks, EXPECTED_REPORTS)`, keeping the constant. That covers part_levels, relay_charge, shot_bits, shot_bits_live, slot_growth_sweep, stack_sweep, survival_count, w45_evolutions and w45_visual_flair (`if _reports != EXPECTED_REPORTS: ... print("FAIL report count ...")`), plus storm_lattice_combat's silent `_checks != EXPECTED_CHECKS` guard, which uses EXPECTED_CHECKS. The argument is read before eq() counts its own check, so the comparison is unchanged.
- presentation_v3's `_check("all groups completed", _checks >= 30, ...)` becomes `_t.check("all groups completed", _t.checks >= 30, ...)`.

What changes in the output:
- Helpers that printed only on failure (dress_gpw, dress_gpw_fallback, jukebox_show, moss_shelter) now also print pass lines.
- jukebox_show and moss_shelter move from stderr to stdout.
- build_charge_layers gains a FAIL verdict line it never printed.

No check condition, exit code or pinned number changes. This part is the first slice of pool row TT-07.
- **Part 2: one-line in-place fix in 56 tests whose helper takes (ok, label), prints only on failure, or prints inline.** Use T14's form, `print("[%s] -> %s" % [label, "PASS" if ok else "FAIL"])`, or `"[%s] %s -> %s"` where a detail exists. Changing only the print line keeps line numbers and conditions as they are.

Helpers that print `PASS|FAIL label`: asset_registry, clutter_kit_asset, contraptions_materials, dam_asset, dress_mhp_assets, dress_mwb_assets (keep its failure_reasons.append), the 17 enemy_*_asset tests (bola_thrower, boom_tender, catch_trap, chaser, deflector, gyro_jammer, hooker, lobber, mag_trapper, miniboss, netcaster, plated_brute, ramp_flipper, reactor, rogue, swatter, winch_drone), miniboss_phase, plate_cue, rogue_phase, spillway_scenery, tripo_variants, water_edges and water_flow. In enemy_swatter use `"[%s %s] -> %s" % [id, label, ...]`.

Helpers that print `label -> PASS|FAIL` without brackets: boss_pickup_asset, device_props_asset, dress_mds_assets, dress_mhi_assets, dress_mhs_assets, dress_mhd_assets, enemy_swarm_remnant_asset, enemy_vault_asset, warden_mind_asset, warden_tell_read, hero_asset_sculptor, material_slots, pilot_rig_liveliness, set_dressing and target_material (the last five use `print(what, " -> ", ...)`).

Print-on-failure-only helpers become `print("[%s] -> FAIL" % what)`:
- companion_model, persistence_truncation, run_entrance_doc and run_store (`"FAIL: "`)
- dress_mhl_assets (`"FAIL MHL "`)
- dress_cua_assets (`"CUA check -> FAIL: "`)
- dress_mdm_assets (`"MDM_CHECK %s -> FAIL"`)
- launch_ring_ramp and launch_ring_real_ball, in their `_fail(message)`

Inline prints:
- discovery_part_card's three `print("FAIL %s: ..." % id ...)` become `"[%s] ... -> FAIL"` with the part id as the label.
- pattern_dps's `"%s contract %s: %s"` becomes `"[contract %s] %s -> %s"`.

In the same commit as dress_mds_assets, update sketches/core-loop/tools/blender/dig_stone/verify.py lines 78 and 83 to expect `[bed_floor GLB exists] -> FAIL` and `[cut_face_long landform budget 8000 triangles / 24000 imported vertices / 1 draw / 1 material] -> FAIL`. That caller follows the change.
- **Proof that the parsers now name the checks.** Do this in a scratch copy only, not in a commit. In one Part 1 file (relay_charge), one Part 2 (ok, label) file (enemy_chaser_asset) and one print-on-failure file (run_store), negate one check. Run each test headless with HOME set to a scratch folder, feed the output to `failedChecks` from scripts/known-failing.mjs with node, and show that it returns the check's label rather than `unlabelled failing line: ...`. Then discard the change. Put the three outputs in the PR text.

**Left, with reasons.**
- Moving the 56 Part 2 tests onto t.gd. Their helpers take (ok, label), so about 1,700 call sites would need their arguments swapped, many of them multi-line. That is pool row TT-07's broader job; record that T27 did the 25 label-first files.
- tree_bot_test.gd:98 prints `[world_one %s seed %d] FAIL: ...` with no `-> FAIL`, so no parser sees it. T25 owns that file; file it as a follow-up after T25 lands. seed_replay_test is already canonical.
- MAPCHECK/PLANTED/HANDOVER report rows (park_*_test, site_markers, handover_rows) and route_proof/w12_ground_route_proof `nav: stage=%d PASS|FAIL`: these are measurement rows with readers in scripts/gate/map-standard-receipt.mjs and snag-sweep-receipt.mjs, not check lines.
- arena_mind_dress_test.gd:159 prints `arena_mind_greybox_fallback: FAIL`. godot-test-runner's failVerdictLine already fails the run on it, so leave it.
- sketches/core-loop/tools/blender/cosmetics/HANDOFF.md:18-20 quotes old `CUA check -> FAIL:` output. It is a record of a past run (rule 12), so leave it as written.
- scripts/gate/gate.test.mjs:251 uses `CUA check -> FAIL: door` as a fixture for the parser, not as test output. Leave it.
- A lint guard against new non-canonical check lines. A regex would miss shapes like `print(what, " -> ", ...)`. The clean guard is a rule that a top-level test prints check lines only through t.gd, which becomes possible once TT-07 finishes. Record it on TT-07 rather than build a regex list now.

**Done looks like.** The unit is done when all of these hold:
- A git grep over sketches/core-loop/tests/*_test.gd at the head, excluding T25's two files, finds no check line in the old shapes. The searches: `print(err)?\("FAIL`, `\["(PASS|ok  )" if \w+ else "FAIL"`, and a print with `->` and PASS/FAIL that does not start with `"[`. The only remaining hits are the leave-list items (MAPCHECK/PLANTED/HANDOVER/nav rows, the arena_mind_dress verdict line, tree_bot_test:98).
- The 25 Part 1 files hold no local _check/_report/check helper and no failure counter, and end on quit(_t.verdict()).
- Every report-count and check-count guard survives as a `_t.eq` check.
- All 81 tests pass alone at the head with their `<name>: PASS` verdict and exit 0.
- verify.py expects the bracket form.
- The PR text shows failedChecks() naming a planted check's label in each of the three proof files.
- No condition, constant, exit code or pinned number changes.
- The pool rows are updated: LEAD-260 landed by T27, and TT-07 notes that T27 moved 25 tests.

**Focused tests.**
- One plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit. It picks all 81 changed tests, since each names itself; recorded timings add up to about 430 s of test time.
- npm run sketch:lint
- node --test scripts/known-failing.test.mjs scripts/gate/gate.test.mjs (unchanged files; they confirm the parsers this unit relies on)
- The planted-check proof from the third part: relay_charge_test, enemy_chaser_asset_test and run_store_test, each with one check negated in a scratch copy and its output passed to failedChecks()

**Risks.**
- The Part 1 rename regex could catch a `check(` that is not the helper. shot_bits and dress_wak_assets define a public check(), so the writer must list every match with `(?<![\w.])(_check|_report|check)\(` before and after the rename and see the count drop by exactly the number of deleted definitions.
- A label containing `] ` would cut failedChecks()'s lazy label short. The writer should grep the moved labels for a literal `] `; enemy_swatter's id is folded into the label for the same reason.
- File overlap with T28 (comment strip of tests/a*): asset_registry_test, audio_board_test and audio_music_layers_test. Prefer T27 first, because T28's codemod can be rerun on a rebased tree while T27's edits are by hand. Either order merges with at most small conflicts.
- Possible line overlap with D12 (Markdown pointers in code and data), if D12 edits test comments: 25 of the 81 files mention `.md`. The hunks are separate from the helper and print lines.
- Possible overlap with C23 (make `_parts` public) in device_props_asset_test.gd (lines 117 and 274; T27 edits line 33) and enemy_ramp_flipper_asset_test.gd (line 106 reads source text; T27 edits line 58). The hunks are separate, so either order works.
- No overlap with T25's files (tree_bot_test, seed_replay_test, sketch-fast.mjs, selection-mutation.test.mjs), or with C22 or G45/G46 as far as I could tell from their lead rows.
- verify.py needs Blender, so the writer probably cannot run it. Its two assertion strings are a text edit that must match the new print exactly.

**Not settled.**
- Whether Part 1 and Part 2 together (81 files: about 353 call-site renames plus 56 one-line edits) fit one session comfortably. If the writer runs short, Part 2 plus the verify.py edit is a whole slice that closes LEAD-260 by itself, and Part 1 moves to TT-07.
- launch_ring_ramp and launch_ring_real_ball build their `_fail` messages with numbers in them, so the bracketed label varies from run to run. A ledger row could not name it exactly. Splitting those messages into a fixed label plus detail would mean rewriting each call; I left that out.
- Five of the tests (launch_ring_ramp, launch_ring_real_ball, water_flow, hero_asset_sculptor, pilot_rig_liveliness) have no entry in scripts/sketch-fast.timings.json. They probably just have no timing recorded, but I did not confirm that sketch:fast runs them.
- I did not read D12's or T28's own scope pages, so the file-level overlap above is inferred from their titles and the lead rows.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Only one small error, and nothing breaks. In 'done', the scope has the writer update the pool rows (LEAD-260 landed, TT-07 noting the 25 moved tests). STRUCTURE-SWEEP.md, coordinator step 5, gives those pool.tsv edits to the coordinator. The writer should report them, not make them.
- Everything else held when I re-checked at 80ed26881. The 81-file list is complete: a fresh sweep of every tests/*_test.gd for print/printerr lines carrying FAIL that do not start with '"[', minus verdict lines and the MAPCHECK/PLANTED/HANDOVER rows, found 84 files. They are the scout's 81 plus arena_mind_dress, route_proof and w12_ground_route_proof, all three on its leave list. Nothing on the list is a false hit. The counts match: Part 1 has 378 matches of (?<![\w.])(_check|_report|check)\( across its 25 files, which is 353 calls plus 25 definitions. Part 2's (ok, label) helpers have 1,610 matches in 52 files, so 'about 1,700' is the right size. The T14 form is confirmed at 755e4fc25 (`print("[%s] -> %s" % [label, "PASS" if ok else "FAIL"])`).

**Overlap with the unit in flight.**
- T25: no overlap. The plan does not touch tree_bot_test.gd, seed_replay_test.gd, scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs. selection-mutation.test.mjs:119-132 names device_props_asset_test only for selection, and Part 2 changes only that test's print line (line 33).
- T28 (strip comments from tests/a*): shares asset_registry_test.gd, audio_board_test.gd and audio_music_layers_test.gd. Land T27 first; T28's codemod can be rerun on top.
- C23 (make _parts public): device_props_asset_test.gd:117 and :274 call `script._parts()`, and enemy_ramp_flipper_asset_test.gd:106 matches the source text `static func _parts(`. T27 changes lines 33 and 58 of those files, so the hunks are apart and either order works.
- D12 (Markdown pointers): it may edit comment lines in some of the 81 files. Those hunks are apart from the helper and print lines.
- C22, G45 (scripts/gate/model-receipts.mjs citedNames, LEAD-351) and G46: no file overlap found. I could not read G46's exact files because the candidates have no units.tsv rows yet.

**The plan the check recommends.** Keep the plan as scoped, with two changes:

1. **Commit order.** Make Part 2 plus the verify.py edit the first commit. On its own it closes LEAD-260: 56 one-line print edits. Part 1 is the second commit, the 25-file move onto t.gd, which deletes 25 helpers, their counters and their hand-written verdicts. If the session runs short, Part 1 goes to TT-07 as the scope already says.

2. **Nothing is lost when 'FAIL ...' lines become bracketed.** Today godot-test-runner's errorLine (`/^(SCRIPT ERROR|ERROR|FAIL)\b/m`) fails the run on any line that starts with FAIL. After the change those lines start with `[`, so errorLine no longer fires on them. The run still fails through the exit code. I read every one of the 81 failing paths: each FAIL print increments that file's counter, and every file's last quit is `quit(1)` when the counter is non-zero. That includes discovery_part_card's three inline prints, pattern_dps, launch_ring_* `_fail`, which also calls push_error, and every print-on-failure helper.

I found no plan that leaves less code. Part 2's one-line edit is the minimum, and Part 1 is pure deletion plus a rename.

**What the brief must carry.**
- Part 1 cleanup order. In these files a cleanup runs between the verdict print and quit(): discovery_burst_cogs (_game.free), jukebox_show (_game.free), moss_shelter (_game.free), shot_bits_live (_game.free), storm_lattice_combat (_game.free), w45_evolutions (_game.free) and w45_visual_flair (`if is_instance_valid(_wall): _wall.free()` then _game.free). Write `var code := _t.verdict()`, then the cleanup, then `quit(code)`, or run the cleanup before `quit(_t.verdict())`. Do not drop the frees.
- Part 1 report-count guards. Each guard is `if _reports != EXPECTED_REPORTS: _failures += 1; print("FAIL report count ...")`: part_levels:73-75, relay_charge:45-47, shot_bits:77-79, shot_bits_live:125-127, slot_growth_sweep:56-58, stack_sweep:42-44, survival_count:53-55, w45_evolutions:100-102 and w45_visual_flair:122-124. storm_lattice_combat:68-69 has the same guard with no print. Each becomes one `_t.eq("every check reported", _t.checks, EXPECTED_REPORTS)` call (EXPECTED_CHECKS in storm_lattice). Keep the constants. Keep the comment above each guard that says why the count exists; add no new comment.
- dress_gpw_test.gd:36-43 has an early `quit(0)` in GPW_RECORD_BASELINE=1 mode with no verdict. Leave it as it is.
- build_charge_layers today prints a verdict only on PASS (lines 67-69). With t.gd it gains a FAIL verdict line. That is expected; say so in the PR text.
- Part 1 rename check. The rename regex `(?<![\w.])(_check|_report|check)\(` leaves `_check_parts(` (shot_bits:67/167), the `_check_*()` group functions and `PinHash.check(` (dress_gpw:35) untouched. The writer runs it before and after and confirms the count falls by exactly the 25 deleted definitions (378 matches now).
- Labels must survive. scripts/lib/fast-diff-checks.mjs checkLabels reads labels from the regex `(?<![\w])(?:\w+\.)?_?(?:check|eq|near|report)\w*\(\s*"`. `_t.check("label"` still matches, so every literal label stays visible. sketch:fast's removedChecks must report no dropped label for any of the 25 files. Part 2 leaves call sites alone, so its labels cannot change.
- Optional, same commit: discovery_part_card_test.gd:43 also prints its pass line as `ok %s: ...`. Change it to `[%s] ... -> PASS` so the file has one shape and countChecks counts the pass.
- verify.py. Lines 78 and 83 assert the substrings `bed_floor GLB exists -> FAIL` and `cut_face_long landform budget 8000 triangles / 24000 imported vertices / 1 draw / 1 material -> FAIL`. Both become the bracketed text, exactly as `"[%s] -> %s"` prints it. Leave line 72 (`" -> FAIL" not in output`) as is; it still holds.
- Neither touch nor cite as a target: sketches/core-loop/tools/blender/cosmetics/HANDOFF.md:18-20, which records a past run, and scripts/gate/gate.test.mjs:251-252, a parser fixture. Pool.tsv rows are the coordinator's to change, not the writer's.
- Evidence for the PR: CONTRACTS.md:384-385 already states the shape and says 'Never print a line that starts with ERROR or FAIL'. I ran a scratch failedChecks() probe at 80ed26881 on `[bed_floor GLB exists] -> FAIL`, `[relay cap]  -> FAIL` (empty detail from t.gd), `[contract slag] {json} -> FAIL` and an indented line. It returned each label, none of them 'unlabelled'.
- Checks: one plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit, plus `npm run sketch:lint` and `node --test scripts/known-failing.test.mjs scripts/gate/gate.test.mjs`. In scripts/sketch-lint.baseline.json, shot_bits_live (L15), part_levels (L22) and 16 of the 81 (L19) appear, but for 60 Hz math and source scans, which T27 does not touch, so the baseline needs no edit.
