# Scope of unit T20, round 52

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T20: the next slice of LEAD-224 (12 tests that read game source by hand move to SourceScan.text, and attack_budget_test's source checks move to a unit case). LEAD-305 is closed as "leave" with reasons, and no code changes for it.

**Why.** At tip 0843f6bc1 the L19/L22/L24 lint finds 67 tests that read .gd source by hand. That is 62 on L19, 1 on L22 and 4 on L24, the same as scripts/sketch-lint.baseline.json. I got this count by running lintL19 from scripts/sketch-lint.mjs with no baseline on a scratch copy. Two more readers that the lint misses are already named in PR 1460: codex_coverage_test, which reads paths taken from CombatCodex.DETECTORS, and enemy_motion_test line 75. That makes 69 in all.

Several of these tests check that a file does NOT contain something. On an empty read those checks pass silently:
- ambient_view: "has no <banned word>"
- world_fx_dressing: "takes no palette colour of its own"
- line_view: zero colour-literal offenders
- attack_budget: "warden.gd / boss_posture.gd is exempt"

SourceScan.text adds a failing "source scan reads <path>" check on an unreadable or empty file. It returns the same string as FileAccess.get_file_as_string, so every pinned sha256 in the enemy_*_asset tests stays the same.

The 12 picked tests already hold a T instance (t or _t), so each change is two lines: add the preload and swap the read. Together they cost about 15 s in sketch:fast timings. I applied this exact change on a scratch copy: the lint then reports 54 files (67 - 13), and none of the 13 is still flagged.

LEAD-305 has nothing to change. Four of its five "Recorder" classes are unrelated classes that share the name. The fifth is K5's file and serves Digest, not SourceScan. The save writers are 4-line copies of different shapes, and they do not belong in SourceScan.

**Files it would change.**
- sketches/core-loop/tests/ambient_view_test.gd
- sketches/core-loop/tests/enemy_anchor_crew_asset_test.gd
- sketches/core-loop/tests/enemy_burrower_asset_test.gd
- sketches/core-loop/tests/enemy_drill_crew_asset_test.gd
- sketches/core-loop/tests/enemy_lamp_swarm_asset_test.gd
- sketches/core-loop/tests/enemy_line_cutter_asset_test.gd
- sketches/core-loop/tests/fub_enemy_materials_test.gd
- sketches/core-loop/tests/line_view_test.gd
- sketches/core-loop/tests/set_piece_lines_test.gd
- sketches/core-loop/tests/ultimate_knobs_test.gd
- sketches/core-loop/tests/work_machines_test.gd
- sketches/core-loop/tests/world_fx_dressing_test.gd
- sketches/core-loop/tests/attack_budget_test.gd
- sketches/core-loop/tests/unit/combat_helper_owners_case.gd
- scripts/sketch-lint.baseline.json (the L19 block only, lines 390-453 at tip)

**Searches it ran.**
- Pool rows: `git show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^(LEAD-224|LEAD-305|LEAD-167|LEAD-306)\t'`. Read in full. LEAD-224's row says T18 moved 11, the rest are listed in PR 1460, and attack_budget comes first.
- T18 merge: `git show --stat b446b2724` lists 20 files, 94 insertions and 166 deletions. The diff (3dc4efe84..724641da8) shows the shape: one `const SourceScan := preload(...)` line plus `SourceScan.text(_t, path)` in place of `FileAccess.get_file_as_string(path)`. Own RegEx objects were left as they were.
- PR 1460 body (`gh pr view 1460 --json body`) has the rest-of-list line. It names the same 62 L19, 1 L22 and 4 L24 files, plus hidden readers codex_coverage (two reads) and enemy_motion. Its Recorder note: craft_materials_pin's adds skip() and serves Digest, and the other four are 'unrelated same-name classes'.
- Lint run without baseline: node on a scratch copy (`git archive ${TIP} scripts sketches/core-loop/{tests,src,tools,project.godot}`), calling lintL19 over all 1617 tests/*.gd. It found 67 files: L19 62, L22 1 (part_levels), L24 4 (bindings_table, dress_coverage, overpowered_pays, park_anchor_corner_probe). This matches the baseline lists.
- After applying the planned edits on the scratch copy and rerunning lintL19: 54 files, and 0 hits for the 13 slice files.
- `git grep -l -P '\b(FileAccess|DirAccess)\s*\.' ${TIP} -- sketches/core-loop/tests` found 428 files, almost all save, JSON or report readers. A cross-check (a FileAccess read plus a non-preload res://(src|tools)/*.gd literal, not on the lint list) turned up only codex_coverage_test (lines 129 and 152, paths from data rows) as another real .gd source reader, besides enemy_motion_test:75. mesh_census, seed_isolation and the others read pins, traces or JSON.
- Owner exclusions for this round. W12: `git grep -l -P '\b_charging\b|\b_pulse_clock\b' ${TIP} -- tests tools` gives 26 files; intersected with the lint list, that is telegraph_timing_reactor_test. T19 brief: device_props_asset_test. C15 pushed branch (origin/entropy/c15-mind-deck-in-combat, diff from merge-base): it edits highdraft_combat_test and kit_cue_level_test, which are both on the L19 list, plus non-L19 lines of the baseline (around 541-599). K5: `git grep weathered_material|craft_prop_meshes|_make_vfx` intersected with the lint list gives slice1_patch_and_w1_craft_test. It is not one of K5's named files, but it names craft_prop_meshes, so I skipped it. V9's pushed diff covers only w50_asset_hooks.gd and world_reach_ins_case.gd. B12, D8, W12, K5 and T19 are not pushed.
- Overlap check: `git grep -n -P 'set_cooldown_s|cross_synergy_count|LOG_WORD_CAP|INGOT_|kinetic_sheet|_charging|_pulse_clock|mind_attacks|weathered_material|_make_vfx|bot_driver|w50_asset_hooks|_mast_meshes|_pod_m|flow_scale'` over the 13 slice tests plus combat_helper_owners_case gave 0 hits.
- Tiering: scripts/sketch-fast.mjs line 690 is `add(test, index.files.get(test).includes(SOURCE_READER) ? 0 : 1, names rel)`. referrers() matches any res:// path anywhere in the test's text. Lines 756-757: a solo test costs its full ms against the budget, and tier 0 is never deferred. Timings: attack_budget_test 120600 ms, '# smoke: solo'.
- attack_budget_test names 12 paths: 9 preloads (game, intent, counter, chaser, attack_budget, augments, director, park_defs, run_tier), 2 read literals (warden.gd, boss_posture.gd), and t.gd. Tests naming each file, and commits since 2026-11-04: game.gd 848 tests / 99 commits, intent.gd 519 / 2, warden.gd 59 / 28, director.gd 43 / 27, counter.gd 10 / 27, chaser.gd 14 / 21.
- Folder-guard check: FOLDER_SCAN (`\.(sources|matching|captures)\s*\(` or the quoted word) matches none of the 13 slice files. So none of them joins the folder-guard list that scripts/ci/selection-mutation.test.mjs pins as exactly today's list.
- Recorders: the classes in crush_order_repeat (extends PlayerBall, crush payouts), damage_numbers (fx spy), warden_hook (Warden mount stand-in) and warden_reactor (driver wrapper) are not copies. Only craft_materials_pin's (check plus skip, fed to Digest.check) has SourceScan.Recorder's shape.
- Save writers: `grep -A1 '^func _?\w*write\w*('` combined with `FileAccess.open(.., WRITE)` gives 12 helpers in tests. Five are identical string writers: the four named ones plus run_save_interrupt_test._write_file. Three are byte writers (park_graph, profile_store, run_store). The rest take a fixed PATH, JSON or a guarded open.

**Parts.**
- **1. Twelve tests read through SourceScan.text (one commit).** In each file, add `const SourceScan := preload("res://tests/support/source_scan.gd")` directly after the existing `const T := preload("res://tests/support/t.gd")`. Then replace each `FileAccess.get_file_as_string(X)` that reads a .gd with `SourceScan.text(<T instance>, X)`, keeping X unchanged. The reads, by file:
- ambient_view_test: _t, line 186, the loop over SOURCES
- enemy_anchor_crew_asset_test: t, line 203
- enemy_burrower_asset_test: t, line 137
- enemy_drill_crew_asset_test: t, lines 186 and 187 in _baseline()
- enemy_lamp_swarm_asset_test: t, line 229 in _check_base
- enemy_line_cutter_asset_test: t, line 109
- fub_enemy_materials_test: the local t in _initialize, line 12, the per-enemy computed path
- line_view_test: _t, line 340 in _colours
- set_piece_lines_test: the local t, line 17
- ultimate_knobs_test: _t, line 47, the fixture source_code
- work_machines_test: _t, line 426 in _source
- world_fx_dressing_test: _t, lines 65 and 79 over READERS
No other line changes. Leave each test's own RegEx (line_view, world_fx_dressing, fub) as it is, as T18 did. Labels, pinned hashes and expected values stay. The read text is identical, so every sha256 pin in the enemy_*_asset tests holds.
- **2. attack_budget_test's source checks move to the always-run unit case (one commit).** Move the body of attack_budget_test._structure() (lines 151-161: 4 checks with the same labels and detail, over counter.gd, chaser.gd, warden.gd and boss_posture.gd) into a new `_attack_budget_sites(t)` in tests/unit/combat_helper_owners_case.gd, called from its run(t). That case already preloads SourceScan and Warden. Each read there becomes SourceScan.text(t, path). Then delete _structure() and its call at line 65 from attack_budget_test. Do not add SourceScan to attack_budget_test, and leave its header comment alone.

Why this and not the plain swap: naming source_scan.gd would lift this 120.6 s solo test to tier 0 for all 12 paths it names, game.gd (99 commits in 30 days) and intent.gd among them. That would charge its full 120.6 s (about 13% of the default 900 s budget) on every such change, and since it is never deferred it would push tier-1 picks out. In the case, the four checks run on every change through unit_suite_test (ALWAYS, tier 0) in milliseconds. attack_budget_test stays tier 1 by stem and preload, and it stops being picked for warden.gd and boss_posture.gd, whose only checks have moved. This follows brief rule 12 ('a source guard in a slow test' goes in a tests/unit case). The other option, a new attack_budget_sites_case.gd, adds a file for about 12 lines, so I rejected it.
- **3. Lint list shrinks (in the commits above, or a last commit).** Run `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline`. The L19 block of scripts/sketch-lint.baseline.json loses exactly these 13 lines and gains nothing: ambient_view, attack_budget, enemy_anchor_crew_asset, enemy_burrower_asset, enemy_drill_crew_asset, enemy_lamp_swarm_asset, enemy_line_cutter_asset, fub_enemy_materials, line_view, set_piece_lines, ultimate_knobs, work_machines, world_fx_dressing. The lint count goes from 67 to 54, which I checked on a scratch copy.
- **LEAD-305: no code, close as leave.** Recorders: crush_order_repeat, damage_numbers, warden_hook and warden_reactor are unrelated classes that share the name (a PlayerBall subclass, an fx spy, Warden stand-ins), so none can use SourceScan.Recorder. craft_materials_pin's Recorder is the only lookalike. It adds skip() for Digest.check and is K5's file this round. Moving it would either add skip() to SourceScan.Recorder for one caller, or make a mesh-pin test preload SourceScan and become tier 0 for everything it names, so leave it.

Save writers: settings_bindings_case, balance_report_old_record, invariant_guards and persistence_truncation (plus run_save_interrupt_test._write_file) are identical 4-line string writers. Three more are byte writers, and the rest differ. A tests/support home would add a file and five preloads to save about 15 lines. SourceScan.write is the wrong home and would make those save tests tier 0. Leave them. The coordinator closes the row with these reasons.

**Left, with reasons.**
- telegraph_timing_reactor_test: W12 owns telegraph_timing_*. It is also a 197.7 s solo test, so a later slice should treat it like attack_budget (move its source checks to a case).
- device_props_asset_test: T19 is editing its INHERITED_PINS.
- highdraft_combat_test and kit_cue_level_test: C15's pushed branch edits both.
- slice1_patch_and_w1_craft_test: it names craft_prop_meshes.gd, which K5 is changing, and has 4 reads. Next slice.
- The `_check(ok, label)` group: boss_pickup_asset (holds BASE_LOGIC_SHA, DEEP-SWEEP protected; the text is unchanged by a move, but keep it for a slice that says so), dam_asset, enemy_catch_trap/gyro_jammer/miniboss/ramp_flipper/reactor/swarm_remnant/swatter/vault/winch_drone_asset, rescue_cage_asset, scrap_pickup_asset. Each needs its _check reshaped to check(label, ok, detail) at every call site (the PR 1460 precedent). That is a natural next slice of about 12, but bigger per file.
- Slow tests where tier 0 costs real time: find_in_fight (38.8 s), w45_combat_formal_fixes (26 s, 19 reads), highdraft_scenery (25.8 s), park_anchor_corner_probe (22.7 s), park_natural_projection (20.2 s), stage_beats (18.1 s, solo). Weigh a case move for each, as with attack_budget.
- Hidden readers the lint misses: codex_coverage_test (lines 129 and 152, paths from CombatCodex.DETECTORS and CodexWorld.DETECTORS) and enemy_motion_test:75. Left for a later slice. The lint gap for computed paths could be its own lead.
- Own RegEx objects in line_view, world_fx_dressing and fub_enemy_materials: left, as T18 left them. Only world_fx_dressing line 68-70 maps one-for-one onto SourceScan.search.

**Done looks like.** - None of the 13 tests calls FileAccess or DirAccess on a .gd any more. Each of the 12 preloads SourceScan, and attack_budget_test has no source read and no _structure().
- combat_helper_owners_case runs the four attack-budget site checks with their old labels through SourceScan.text, so an unreadable or empty counter.gd, chaser.gd, warden.gd or boss_posture.gd now fails. The old warden and boss_posture exempt checks passed on an empty read.
- No expected value, hash or label changed.
- The L19 baseline lost exactly the 13 lines and gained none, and `npm run sketch:lint` is green.
- One plain `npm run sketch:fast -- --base origin/entropy/gate` is green. It picks the 13 changed tests and unit_suite_test at tier 0.
- `npm test` and `npm run lint:js` are green, because the baseline json is under scripts/.
- The PR states the selection effect:
  - the 12 tests become tier 0 for the files they name (drill_crew and line_cutter, about 4.6 s each, now on every game.gd change);
  - attack_budget stays tier 1 and is no longer picked by warden.gd or boss_posture.gd;
  - no test joins the folder-guard list.
- LEAD-224's row is updated to show 54 lint-listed tests plus 2 hidden readers left. LEAD-305 is closed with the reasons above.

**Focused tests.**
- tests/ambient_view_test.gd
- tests/enemy_anchor_crew_asset_test.gd
- tests/enemy_burrower_asset_test.gd
- tests/enemy_drill_crew_asset_test.gd
- tests/enemy_lamp_swarm_asset_test.gd
- tests/enemy_line_cutter_asset_test.gd
- tests/fub_enemy_materials_test.gd
- tests/line_view_test.gd
- tests/set_piece_lines_test.gd
- tests/ultimate_knobs_test.gd
- tests/work_machines_test.gd
- tests/world_fx_dressing_test.gd
- tests/attack_budget_test.gd (solo, about 2 min; the plain call picks it as changed)
- tests/unit_suite_test.gd (runs combat_helper_owners_case)
- scripts/sketch-lint.test.mjs and scripts/ci/selection-mutation.test.mjs through npm test

**Risks.**
- Shared file scripts/sketch-lint.baseline.json: C15 removes lines in the L20 cross-folder block (around 541-599); B13 (LEAD-303) and G39 (LEAD-302) may touch the L14 block (48-183). T20 touches only the L19 block (390-453), so the hunks are far apart and should merge cleanly in any order. If one does conflict, keep the integration branch's blocks and rerun --write-baseline (brief rule 8). T20 can land before or after K6, G38, B13 and G39. There is no file-level overlap with them otherwise: G38 is scripts/*.mjs, G39 is world_constants_case and basis_from_direction_case, B13 is dispatcher.gd, mesh_primitive_owners_case and dig_combat_test, and K6 is secrets.gd and its three tests, weapon_driver, micro_mutations, fabricators and shop_counter.
- Moving attack_budget's checks out of a behaviour test could be read as weakening it. The PR must show the four labels unchanged, that they now run on every change through unit_suite, and that they now fail on an empty read.
- combat_helper_owners_case gains 4 more res:// path literals. It is not a top-level test, so this adds no direct tier picks, and unit_suite already always runs.
- If W12 widens Warden scans over tests/ (bmb_seams_case), the moved exempt check reads warden.gd only through SourceScan.text and has no _charging or _pulse_clock token, so it is outside W12's pattern. Rebase on W12 if it lands first and rerun unit_suite.
- In ultimate_knobs_test a failed read now yields "" and a failing read check before the fixture reload errors. That is strictly louder than before.

**Not settled.**
- I did not run Godot. The scratch-copy simulation shows only that the lint clears and that the T instance is in scope at each read site; the 13 tests themselves are proven by the writer's sketch:fast.
- Whether a reviewer will want attack_budget_test's header comment lines (around 20-21, 'neither names the budget') deleted once _structure moves. They still describe the system, and the rule allows deleting a whole stale comment but never rewording one. I would leave them.
- The hidden-reader count beyond codex_coverage and enemy_motion: my cross-check was a heuristic (FileAccess read plus a non-preload .gd literal), so other readers whose paths come from data may exist.
- Whether the coordinator prefers a new attack_budget_sites_case.gd over adding to combat_helper_owners_case. Both work; the existing case means less code.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Small miscount: the scope says _structure() holds '4 checks'. It has 4 check calls, but one sits in a loop over warden.gd and boss_posture.gd, so 5 checks run: 'counter asks the budget before it warns', 'counter releases its slot when the attack ends', 'chaser asks and releases', 'warden.gd is exempt' and 'boss_posture.gd is exempt'. The PR should list all 5 labels.
- For the save writers, the reasoning is not quite complete. tests/support/source_scan.gd already has `static func write(path, body)` (lines 104-107), and its body is the same as the four `_write` helpers in settings_bindings_case:13, balance_report_old_record_test:43, invariant_guards_test:60 and persistence_truncation_test:22. So a shared home already exists, and the real argument for leaving them is the tier-0 cost of preloading source_scan.gd plus the LEAD-305 wording ('the wrong home'). The conclusion (leave) still stands.

**Overlap with the unit in flight.**
- scripts/sketch-lint.baseline.json: T20 removes 13 lines from the L19 block only (lines 390-453 at tip). C15's pushed branch removes 4 lines elsewhere in this file (I checked with `git diff --stat <merge-base> origin/entropy/c15-mind-deck-in-combat`). Every in-flight brief tells its writer to regenerate the file with --write-baseline. B13 (LEAD-303) and G39 (LEAD-302) may change the L14 block (lines 48-183). These edits are in separate blocks, so any landing order works. On a conflict, regenerate with --write-baseline after merging.
- No file-level overlap with C15, V9, B12, D8, W12, K5 or T19. I grepped every in-flight brief on origin/entropy/briefs, plus the W12, K5, T19 and D8 scope pages at ec588a0b6, for the 13 slice tests and for combat_helper_owners_case. The only hits were the baseline file and world_fx_dressing_test, which is named as T17's in V9's, B12's and T19's notes. T17 has landed, so that file is free.
- The pushed C15 diff (37 files) and V9 diff (2 files) touch none of the 14 files T20 owns. Of all the src/tools files the slice tests name, only `res://src/combat/ultimate.gd` is also in C15's diff. ultimate_knobs_test preloads it but does not read its text, and C15 changes only preload paths in it, so the two do not conflict.
- Overlap with this round's other candidates: K6, G38, B13 and G39 share no file with T20 except sketch-lint.baseline.json. G38 may edit scripts/sketch-fast.mjs (LEAD-299), which T20 only reads, and T20's tier claims hold either way. G39 owns world_constants_case and basis_from_direction_case, and B13 owns mesh_primitive_owners_case. Neither touches combat_helper_owners_case. T20 can land before or after any of them.

**The plan the check recommends.** None leaves less code. Moving attack_budget's source checks into an existing unit case follows the precedent of unit E2: the Gate moved word_room_test's source guard into world_constants_case for the same reason. Brief rule 12 (line 42 of every r51 brief) also says to put such a check in a tests/unit case that unit_suite_test already runs. boss_posture_case.gd would be another home for the boss_posture check alone, but splitting the 5 checks across two cases adds churn for nothing. Keep them together in combat_helper_owners_case, which already preloads SourceScan and Warden.

**What the brief must carry.**
- Delete the stale `# --- Structure ---...` banner line in attack_budget_test.gd (line 149, just above `func _structure`) together with _structure() and its call at line 65. After the delete it heads nothing. CONTRIBUTING allows deleting a stale comment whole, and no tool reads `# --- ` banners: the only ones scripts/lib/comment-lines.mjs reads are `# --- P-C` and `# --- end`. Leave header lines 21-22 ('The Warden and its posture fight are exempt...') as they are.
- Keep all 5 check labels and their detail strings exactly, including '%s is exempt' % path.get_file() over the same two-path loop. In combat_helper_owners_case each read becomes SourceScan.text(t, <literal path>). No label in scripts/, docs, KNOWN-FAILING.tsv or dated-records.json pins these labels: `git grep -n -P 'counter asks the budget|releases its slot when the attack|chaser asks and releases|_structure\(\)' ${TIP}` hits only attack_budget_test.gd.
- In each of the 12 tests, the read sites sit in the outer script, not in an inner class, and the T instance is in scope. I checked enemy_anchor_crew (HoldFixture ends before _run), line_view (_t is set at the start of _run) and fub (a local t). Use that test's own instance name (t or _t). Do not pass self, because these tests have no check() of their own.
- Expected lint figure, which I reproduced: with the 12 swaps and _structure removed, on a scratch copy at 0843f6bc1, lintL19 reports 54 files (L19 49, L22 1, L24 4), down from 67 (62/1/4). attack_budget_test.gd then has 0 FileAccess calls. Each changed test's text matches no FOLDER_SCAN pattern (`git grep -c` over the 13 files returned nothing), so the folder-guard list that scripts/ci/selection-mutation.test.mjs pins stays the same.
- The writer's single plain sketch:fast call picks attack_budget_test at tier 0 as a changed test: a solo test that takes about 120.6 s. That is expected and not a reason to skip the plain call.
- attack_budget_test's encounters use a stand-in hive (`_hive()`, a GDScript with kind 'warden'), not src/combat/warden.gd. So once the test stops naming warden.gd and boss_posture.gd, no behaviour coverage is lost. State this in the PR when you describe the selection effect.
- Leave the enemy_* asset tests' sha256 pins (GAMEPLAY / GAMEPLAY_HASHES / BASE_FUNCTIONS) untouched. SourceScan.text returns FileAccess.get_file_as_string's string as it is, so the pins hold. enemy_drill_crew_asset_test also hashes Counter.take_damage, so after this change it becomes tier 0 for counter.gd. That is a selection effect to state, not a risk.
