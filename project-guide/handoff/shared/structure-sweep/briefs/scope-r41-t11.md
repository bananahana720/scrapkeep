# Scope of unit T11, round 41

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T11: the first tests comment slice of LEAD-170, over sketches/core-loop/tests/support, tests/doubles and tests/unit (not the top-level tests)

**Why.** The step LEAD-170 required first is done. G22 (PR 1411, landed at 88cab159d) made the test picker and the batch runner read code, not comments. Both now call codeOf from scripts/lib/comment-lines.mjs: scripts/sketch-fast.mjs:332-342 (codeOfFile and indexFromFiles) and scripts/lib/godot-test-runner.mjs:178 (batchable). The solo list is the `# smoke: solo` header (SOLO_MARKER at godot-test-runner.mjs:59), which the judge keeps as a machine-read line. BATCH_SOLO (godot-test-runner.mjs:149) reads only a top-level test's own code.

The three folders hold no machine-read comment and no quirk tag today. Every one of their 381 comments is judged "other". No test or script hashes or pins the text of any of the 49 files the codemod would change. So this slice is a small, mechanical cut: tag four (optionally five) real quirks, run the codemod, and prove it with token-diff. No re-pins are needed.

The plain sketch:fast call is the long step. tests/support/t.gd is a hub that more than 1,000 tests name, so the planner picks about 1,109 tests. The 900-second budget caps that at about 997 kept at width 16. Without t.gd it would be 239 tests, estimated at 539 s. Every later slice pays the same t.gd cost, so I would keep t.gd in this one.

**Files it would change.**
- sketches/core-loop/tests/support/ace_stub.gd
- sketches/core-loop/tests/support/arena_bowl_proof.gd
- sketches/core-loop/tests/support/boot_broken_child.gd
- sketches/core-loop/tests/support/camp_fake_hub.gd
- sketches/core-loop/tests/support/click_plant.gd
- sketches/core-loop/tests/support/cosmetic_art.gd
- sketches/core-loop/tests/support/fight_reach.gd
- sketches/core-loop/tests/support/menu_screens.gd
- sketches/core-loop/tests/support/park_ground.gd
- sketches/core-loop/tests/support/park_riser.gd
- sketches/core-loop/tests/support/pilot_blocks.gd
- sketches/core-loop/tests/support/pilot_clip_trigger.gd
- sketches/core-loop/tests/support/platform_pin.gd
- sketches/core-loop/tests/support/push.gd
- sketches/core-loop/tests/support/t.gd
- sketches/core-loop/tests/support/teardown_noise.gd
- sketches/core-loop/tests/support/word_budget_fight.gd
- sketches/core-loop/tests/doubles/boss_harness.gd
- sketches/core-loop/tests/doubles/map_net_deck_double.gd
- sketches/core-loop/tests/doubles/map_probe_floors.gd
- sketches/core-loop/tests/doubles/module_harness.gd
- sketches/core-loop/tests/doubles/spine_boss_double.gd
- sketches/core-loop/tests/doubles/world_one_mass_route.gd
- sketches/core-loop/tests/unit/achievement_rows_case.gd
- sketches/core-loop/tests/unit/activity_rows_case.gd
- sketches/core-loop/tests/unit/aim_cone_fill_case.gd
- sketches/core-loop/tests/unit/boss_posture_case.gd
- sketches/core-loop/tests/unit/content_registry_case.gd
- sketches/core-loop/tests/unit/cosmetic_rows_case.gd
- sketches/core-loop/tests/unit/danger_mark_case.gd
- sketches/core-loop/tests/unit/danger_way_out_case.gd
- sketches/core-loop/tests/unit/dead_stop_case.gd
- sketches/core-loop/tests/unit/enemy_director_case.gd
- sketches/core-loop/tests/unit/gauge_caption_case.gd
- sketches/core-loop/tests/unit/gauge_loss_case.gd
- sketches/core-loop/tests/unit/hold_bound_case.gd
- sketches/core-loop/tests/unit/impact_table_case.gd
- sketches/core-loop/tests/unit/legibility_rows_case.gd
- sketches/core-loop/tests/unit/maker_sets_case.gd
- sketches/core-loop/tests/unit/objectives_case.gd
- sketches/core-loop/tests/unit/panel_pop_rows_case.gd
- sketches/core-loop/tests/unit/presentation_run_identity_case.gd
- sketches/core-loop/tests/unit/prompt_rules_case.gd
- sketches/core-loop/tests/unit/run_status_steps_case.gd
- sketches/core-loop/tests/unit/settings_bindings_case.gd
- sketches/core-loop/tests/unit/shell_pulse_cap_case.gd
- sketches/core-loop/tests/unit/slice_packs_case.gd
- sketches/core-loop/tests/unit/sweep_table_case.gd
- sketches/core-loop/tests/unit/weight_table_case.gd

**Searches it ran.**
- git show 582b1121a:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-170\t' -> one row (status 'in flight', unit G23). Its finding text appears three times, once per edit (records nit). The latest version says G22 made the test picker and the batch runner read code, not comments, and hardened the judge.
- units.tsv rows G22 and G23 -> G22 landed at 88cab159d (PR 1411) and added `sketch-fast --comment-readers`. G23 is 'with writer', merged as 582b1121a (PR 1415). Its non-src files are 10 top-level asset tests that hash src text. It changed nothing in tests/support, tests/doubles or tests/unit.
- git grep -n -P 'codeOf|readComments|comment-lines' 582b1121a -- scripts sketches (judge files excluded) -> 7 hits: godot-test-runner.mjs:5 and :178, sketch-fast.mjs:52, :332 and :334, strip-comments.mjs, and its test. Both the picker and the batch runner read code only.
- git grep -n -P '"#|begins_with\("#|# smoke|solo' 582b1121a -- tools/test_batch_driver.gd scripts/lib/godot-test-runner.mjs -> SOLO_MARKER (line 59) and batchableText (line 173) only. test_batch_driver.gd:157-161 rewrites only the extends, quit and process lines of the test it loads. Nothing reads comments in support, doubles or unit files.
- Scratch copy (git archive 582b1121a scripts sketches/core-loop/{tests,src,tools} package.json CONTRIBUTING.md), then `node scripts/strip-comments.mjs --dry-run` -> support: would delete 127 in 17 of 28 files; doubles: 51 in 6 of 15; unit: 203 in 26 of 55. No file refused.
- `node scripts/strip-comments.mjs --candidates` on the same three folders -> support 12 in 5 files (menu_screens 37/181/183, park_riser 7, pilot_clip_trigger 126, platform_pin 3/4/6/10, teardown_noise 3/4/5); doubles 1 (module_harness 4); unit 2 (boss_posture_case 398, enemy_director_case 8).
- A judge tally over every .gd file in the three folders -> support: 126 whole-line and 1 trailing 'other'; doubles: 50 whole-line and 1 trailing; unit: 203 whole-line. 0 machine-read comments, 0 quirk tags, 0 refusals. The two trailing comments are world_one_mass_route.gd:20 (`# Rivet`) and menu_screens.gd:100.
- The real codemod run on a second scratch copy -> deleted 127/51/203. A second --dry-run gives 0 in 0 for all three folders. 422 lines removed (comments plus blank lines it collapses).
- git grep -c -P '^\s*#\s*(region|endregion)|^\s*##' over the three folders -> no match (no doc comments or editor regions).
- git grep -n -P 'tests/(support|doubles|unit)' 582b1121a -- sketches/core-loop scripts tools, preload and load lines removed -> 124 lines. The only readers of a file's text are: tests/fusion_pairing_test.gd:189 (reads support/defence_bars.gd, which has no comments and is unchanged); tests/test_tool_owners_test.gd (reads boss_spawner_double.gd and spine_spawner_double.gd, both unchanged, and skips push.gd as the owner); unit/mesh_fx_owners_case.gd SELF (its own path, used only to skip itself; unchanged).
- git grep -n -P '"res://tests"' -> 6 scans of the whole tests tree: every_script_compiles_test, test_tool_owners_test, and the unit cases bmb_seams_case, mesh_fx_owners_case and world_reach_ins_case. Each is a must-find-nothing guard or an allowlist of top-level tests only, so deleting comments can only remove matches. No allowlist entry names a file in the three folders.
- Search for hash and pin readers of these files (sha256, md5, PinHash, get_file_as_string, source_code) -> no hash of any support, double or unit file's text. pin_hash.gd hashes data, not source. experimental_shared_numbers_case.gd:105 sets source_code on a script it builds itself.
- git grep -n -P 'tests/(support|doubles|unit)/[\w.]+:\d' and '(t|push|source_scan|...)\.gd:\d' -> only fixtures inside sketch-lint.test.mjs. No path:line pin on a real file.
- scripts/sketch-lint.baseline.json entries for these folders -> 4: three path-only entries (unit/activity_rows_case, aim_cone_fill_case, weight_table_case) and L21 'teardown_noise.gd:_line', keyed by name. None moves when lines shift.
- Every comment body of 25 characters or more (372 bodies), searched with git grep -F across the whole tree -> 1 match elsewhere: module_harness.gd:69 is the same comment text as alpha_flow_run_test.gd:201. That is a comment, not a pin.
- comment-lines.mjs MACHINE_PREFIXES names support/pilot_blocks.gd as the reader of `# --- P-C` and `# --- end`. git grep -F finds both needles in its code (lines 17 and 19), so comment-lines.test.mjs's reader check still passes after its 6 comments go.
- `node scripts/sketch-fast.mjs --comment-readers` on the base scratch copy -> '18 of 1612 tests read differently once their comments are gone'. All 18 are top-level tests (beacon_open_level, panels_drop_sim, posture_bands_swarm, sitting_played_run, tally_look and others). No row is in support, doubles or unit.
- Simulated selectTests plus plan (budget 900 s) with the 49 changed files -> all files: picked 1,109 (33 at tier 0, 1,076 at tier 1); width 16 keeps 997 and defers 111, estimated 897 s; hubs are push.gd, t.gd, boss_harness.gd and module_harness.gd. Without t.gd: 239 picked, width 16 estimate 539 s, none deferred. Unit cases alone: 9 picked (8 always-run tests plus 1); 25 unit cases are reported 'no test names' because unit_suite_test lists the folder and is already in ALWAYS.
- Tier-0 picks with all files -> the 8 ALWAYS tests, plus the 'park data' PATH_RULE (matched by support/park_ground.gd and park_riser.gd: the park_park_* tests, park_props, park_dressing_pin and others), plus 'map standard' tests (park_breath, park_rhythm, site_markers and others). 465 s if run one after another.
- Merge-base diffs of the five landing heads against 582b1121a, filtered to tests/(support|doubles|unit), comment-lines, strip-comments, godot-test-runner and test_batch_driver -> only G26 touches tools/test_batch_driver.gd (its comment lines). None of the five touches a T11 file.
- git grep -l -P 'res://src/(combat|boss)' in tests/unit and tests/doubles, and the G27 file names in the three folders -> aim_cone_fill_case.gd reads player_ball.gd raw and counts '_aim_cone(' == 4. All 4 hits are code (lines 414, 417, 1448, 1453), so G27 should not need to edit it. run_state_writers_case and warden_reach_ins_case name G27 files but have no comments for T11 to strip.

**Parts.**
- **Part 1: tag the true quirks first (one commit).** Each kept note becomes one sentence that starts `# quirk: `. The judge's chain rule keeps a following line only while the line above lacks a final . ! or ?, so a multi-line block must be rewritten, not just prefixed. (a) tests/support/platform_pin.gd lines 3-7: replace with one tagged line copied from its words, such as `# quirk: Godot's float32 sin and cos call the platform's sinf and cosf, and glibc's differ from Apple's in the last bit on a few percent of angles.` Line 10 restates the code and goes with the strip. (b) tests/support/teardown_noise.gd lines 3-5: one tagged line, such as `# quirk: the macOS headless engine prints dummy-renderer RID leaks and resources still in use at exit on runs that end clean on Linux.` The note about TEARDOWN_NOISE in sketch-smoke.mjs and the counting rule go. (c) tests/support/pilot_clip_trigger.gd lines 125-127: one tagged line on the glTF importer, such as `# quirk: Godot's glTF import turns "." in a node name into "_".` (d) tests/unit/content_registry_case.gd line 102: insert `quirk: ` in place; it is already one sentence ending in '.', and Godot's JSON parser reads every number as a float. (e) Borderline, writer's choice: tests/support/boot_broken_child.gd line 10, that user:// is shared by every checkout because Godot keys it by project name, which is why _dir carries the process id. Not quirks, so the strip takes them: menu_screens 37/181-183 (they describe the helper's own input path), park_riser 7, camp_fake_hub 64 (the -col import is pinned by the camp tests themselves), module_harness 4 and its 'Evidence limit' (that belongs in the pull request text), boss_posture_case 398, and enemy_director_case 8.
- **Part 2: run the codemod over the three folders (one commit, or one per folder for a cleaner diff).** `node scripts/strip-comments.mjs sketches/core-loop/tests/support sketches/core-loop/tests/doubles sketches/core-loop/tests/unit`. At the base it deletes 127 comments in 17 files, 51 in 6 and 203 in 26 (381 in 49). After part 1 the count drops by the lines part 1 rewrote. Nothing to re-pin: no test hashes or reads the text of a changed file. The codemod refuses any file whose code tokens would change.
- **Guard: none new.** Leave it. LEAD-170's plan ends with a lint rule that has no list and covers every folder. G23 added no interim guard for src. Widening the 'every comment left in the scripts is one the judge keeps' test in scripts/lib/comment-lines.test.mjs to these folders would be a list the last slice deletes again. Optional only if the coordinator wants these folders held between slices.

**Left, with reasons.**
- The 3 Python files in tests/support (pilot_clip_pelvis_test.py, pilot_clip_pelvis_verifier_test.py, pilot_clip_renderer_test.py): the judge has no .py kind (KINDS is .gd, .gdshader, .gdshaderinc, .mjs). Leave them, and say so in the pull request.
- The top-level tests and tests/trees, tests/workshop and similar subfolders: later slices. The 18 top-level tests that --comment-readers reports as reading differently belong to those slices.
- Any edit to scripts/lib/comment-lines.mjs, scripts/strip-comments.mjs, sketch-fast.mjs or godot-test-runner.mjs: G22 already finished the reader work, and G25 owns sketch-fast.mjs this round.
- The comments under tests/support with no comment (defence_bars.gd, source_scan.gd and the 9 other files the dry-run lists with 0), and the 9 doubles and 29 unit cases with no comment: no change.
- A new lint rule or interim guard: the last slice of LEAD-170 owns that.

**Done looks like.** The unit is done when:
1. `node scripts/strip-comments.mjs --dry-run` on the three folders prints 'would delete 0 in 0' for each, and `--candidates` prints 0 for each.
2. Only the four tagged quirks remain (five with the boot_broken_child one), each a single sentence starting `# quirk: `. A judge tally shows 0 'other' comments in the three folders.
3. `node scripts/token-diff.mjs --base <base>` (that is, `npm run check:token-diff`) reports the code tokens of every changed .gd file identical.
4. `node scripts/sketch-fast.mjs --comment-readers` reports the same count as on the base (18 of 1612 at 582b1121a), with no row under tests/support, tests/doubles or tests/unit.
5. A second codemod run changes nothing.
6. The required checks are green: one plain `npm run sketch:fast -- --base origin/entropy/gate`, `npm run sketch:lint`, and `node --test scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs`.
7. No test is edited apart from deleting its comments, and no expected value changes.

**Focused tests.**
- tests/unit_suite_test.gd: runs all 55 unit cases, among them the 26 that get stripped and content_registry_case's tagged line. It is in ALWAYS, so tier 0.
- tests/every_script_compiles_test.gd: every changed script still parses (ALWAYS).
- tests/test_tool_owners_test.gd: reads push.gd, the spawner doubles and scans tests/ (ALWAYS).
- tests/boot_card_test.gd: runs support/boot_broken_child.gd in a child process and uses teardown_noise.gd.
- tests/menu_reach_test.gd and tests/menu_size_test.gd: menu_screens.gd and click_plant.gd.
- tests/test_batch_reset_test.gd, tests/hook_sites_test.gd and tests/enemy_deflector_windup_test.gd: teardown_noise.gd users.
- tests/presentation_themes_test.gd and tests/run_tier_test.gd: platform_pin.gd users (the posture_bands_* users are long bot runs and may be deferred by the budget).
- tests/pilot_clips_policy_test.gd and tests/pilot_reactions_test.gd: pilot_clip_trigger.gd.
- The park and map-standard tests at tier 0 that park_ground.gd, park_riser.gd and fight_reach.gd pull in. The plain call runs these anyway.
- Node: scripts/lib/comment-lines.test.mjs (the reader check on pilot_blocks.gd) and scripts/strip-comments.test.mjs.
- Proof that no code changed: node scripts/token-diff.mjs --base <base> -> identical; node scripts/sketch-fast.mjs --comment-readers -> unchanged count.

**Risks.**
- The plain sketch:fast call is long. t.gd is named by more than 1,000 tests, so with all files the plan fills the 900 s budget (about 997 tests kept at width 16, 111 deferred; at width 8, 909 kept and 199 deferred). The tier-0 park and map-standard tests add about 465 s serial. Expect 15 to 25 minutes, so the writer should use the nohup-and-caffeinate wait the rules describe. The deferred tests do not run; token-diff is the proof for them.
- Hand-written quirk lines are the only non-mechanical edit. A multi-line tagged block that does not end each sentence correctly chains on into the following lines and keeps prose the rule forbids. Rewrite platform_pin.gd and teardown_noise.gd as single lines, not by prefixing line 3.
- I did not run sketch-lint on the stripped scratch tree: the archived copy lacked what `--sketch core-loop` needs. The codemod keeps at most 2 blank lines and drops blanks that open a block, and G23 passed lint with the same tool over src, so a blank-line finding is unlikely but unproven.
- Overlap with the other candidates. None of the five landing heads touches a T11 file; G26 changes only comments in tools/test_batch_driver.gd. G27 (src comments) might need to edit a unit case that pins src text: aim_cone_fill_case.gd is in T11's strip set and counts '_aim_cone(' in player_ball.gd, but all 4 hits are code, so G27 should not need to touch it. run_state_writers_case and warden_reach_ins_case have no comments T11 strips. C12 (combat stops loading boss scripts) could only conflict if it edits a stripped unit case such as enemy_director_case or impact_table_case; the likely home for its guard (combat_helper_owners_case) has no comments. G29 touches only scripts/sketch-fast files and timings: no overlap. Even a shared file would differ only in separate hunks.

**Not settled.**
- Whether boot_broken_child.gd line 10 (user:// shared across checkouts because Godot keys it by project name) counts as a quirk worth tagging. It is true outside behaviour but close to a project fact. Writer's or reviewer's call.
- Whether camp_fake_hub.gd line 64 ('its imported -col body is solid', which is Godot's -col import suffix) should be tagged. G23 tagged a similar -col note in src. I lean to stripping it here, because the helper only loads the GLB.
- The exact tier-0 timing and default width on the Mac Studio when the run starts (defaultWidth = min(16, cpus - load)). The estimates above assume width 8 and 16 with sketch-fast.timings.json at 582b1121a.
- The LEAD-170 row in pool.tsv holds three versions of its finding one after another, a records nit for the coordinator. T11 does not edit records.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- None that would break a test. I widened the scout's searches. (1) Every dynamic `"res://tests` string outside preload lines: 149 lines. The only readers of a file's text in the three folders are the ones the scout named: fusion_pairing_test reads defence_bars.gd (no comments), test_tool_owners_test reads the two spawner doubles (no comments) and push.gd, mesh_fx_owners_case reads itself by SELF, and unit_suite_test lists CASE_DIR. (2) Whole-tree scans (bmb_seams_case :200/:255, mesh_fx_owners_case :42, world_reach_ins_case :63, test_tool_owners_test, every_script_compiles_test) either expect to find nothing, check allowlists that name only top-level tests, or expect a match in src (sim_clock.gd). Deleting comments can only remove matches, so none of them can turn red. (3) `source_code`, `get_script()` and `get_base_script` readers: every one reads src or a script the test builds itself. (4) sketch-lint.mjs reads comments only to skip them (lines 64, 489, 1335). Its live-tree test, sketch-lint.test.mjs:1436-1460, needs reset_for_tests in teardown_noise.gd and cosmetic_art.gd, and the strip keeps that code. (5) The only fixture that names one of these files is tests/fixtures/active_flashes_probe.txt. It is a .txt file, so the codemod skips it. (6) Docs: one live page points at these comments. project-guide/handoff/DEVICES.md:27 says 'the test comments name the platform's sinf and cosf rounding' (see wrong_claims). Its wording stays true after T11 because run_tier_test.gd:152 and posture_bands_flume/reactor_test.gd still hold that comment. No other .md, .tsv or skill page points at a comment in these 49 files.

**Claims in the scope that are wrong.**
- Part 1(a), the platform_pin.gd quirk line, would record a cause the project has not established. The proposed tag says Godot's sin and cos call sinf and cosf, and that glibc's differ from Apple's. DEVICES.md:27 says 'The cause is not established: the test comments name the platform's sinf and cosf rounding, which does differ, but a run with that patched still gave the Mac's hashes (BACKLOG MG-03)'. A `# quirk:` tag would state that cause as fact. Either strip lines 3-7 entirely (DEVICES.md 'Pins' already holds the fact and names platform_pin.gd, so rule 6 puts it there), or tag only what was seen: '# quirk: the same seed plays a different fight on macOS than on Linux, so a pin no tolerance can absorb keeps both values.' I recommend stripping it.
- The planner figures are off, and they will change again once G25 lands. With solo and bot handling (plan() as sketch-fast.mjs runs it, budget 900 s), all 49 files at 582b1121a give 1,110 picked, 33 at tier 0. Width 16 keeps 874 and defers 211; width 8 keeps 820 and defers 265. The scout had 997 kept and 111 deferred. Without t.gd: 242 picked, an estimate of 786 s at width 16 and 897 s at width 8 with 10 deferred. The scout had 239 picked and 539 s. G25 (head 4269560c2, commit 7f5f41b32) puts every top-level test that names a changed file and preloads source_scan.gd at tier 0, and tier 0 is never deferred. On G25's sketch-fast.mjs the same 49 files give 51 tests at tier 0, about 219 s at width 8 and 109 s at width 16. The run still hits the budget (about 900 s estimate) either way. So dropping t.gd saves almost nothing, which makes the scout's 'keep t.gd' call stronger.
- Settled, not open: sketch-lint on the stripped tree. I archived all of 582b1121a, ran the real codemod (127/51/203 deleted; 49 files, 3 insertions and 423 deletions, the insertions being the two trailing-comment lines) and ran `node scripts/sketch-lint.mjs --sketch core-loop`. Result: 'sketch-lint pass: 0 findings'.

**Overlap with the unit in flight.**
- None with the landing heads. Each head's diff against its merge base a22dc8442, filtered to tests/(support|doubles|unit), the judge, the codemod, token-diff, sketch-lint, godot-test-runner, test_batch_driver and sketch-fast: only G25 (scripts/sketch-fast.mjs and its test, which T11 does not edit, though it changes T11's tier-0 set as above) and G26 (comment lines in tools/test_batch_driver.gd, which T11 does not edit) show up. T10, G24 and B8 touch nothing in this set.
- G27: no shared file. aim_cone_fill_case.gd (in T11's strip set) reads player_ball.gd raw. `git grep -n -P '#.*(_aim_cone\(|"kind": "cone")'` on player_ball.gd finds 0 lines, so G27's strip cannot change its counts. The other unit cases that name G27 files (hold_play_owner_case, ui_leaves_case, run_state_writers_case, warden_reach_ins_case, combat_helper_owners_case, source_scan_case) have no comments for T11 to strip.
- C12: no shared file. The files in the three folders that name src/boss/{hazard,mind_attacks,boss_model}.gd or the combat files that load them are spawner_double_base.gd, colour_meanings.gd, bmb_seams_case.gd, combat_helper_owners_case.gd and warden_reach_ins_case.gd. Matching them against the 49 strip files gives 0 in common.
- G29: none. It touches only the sketch-fast timings and checks.

**The plan the check recommends.** The scout's plan stands: one unit, tag first, then the codemod, with one change. Tag three notes, not four or five. (1) content_registry_case.gd:102: put the outside fact as the tag, not the instruction: '# quirk: Godot's JSON parser reads every number as a float.' (2) teardown_noise.gd:3-5: one line, '# quirk: the macOS headless engine prints dummy-renderer RID leaks and resources still in use at exit on runs that end clean on Linux.' (3) pilot_clip_trigger.gd:125-127: one line, '# quirk: Godot's glTF import turns \".\" in a node name into \"_\".' Strip platform_pin.gd lines 3-10 entirely, because DEVICES.md 'Pins' is the home of that fact and says its cause is not established. Strip boot_broken_child.gd:10 and camp_fake_hub.gd:64 as well (least code, and both are close to project facts). Then run `node scripts/strip-comments.mjs` on the three folders. No guard, no re-pins, no edit to scripts. Do not split the unit. The run hits the 900 s budget with or without t.gd, and every later slice that reaches t.gd pays the same cost.

**What the brief must carry.**
- Base is the integration tip after T10, G24, G25, B8 and G26 land, not 582b1121a. Confirm it with `git rev-parse HEAD` before the first write. With G25 in, the plain sketch:fast call plans about 51 tier-0 tests (never deferred) plus budget-capped tier-1 tests, an estimate of about 900 s before slot wait and import. Start it with `nohup ... &` and wait with `caffeinate -w <pid>` (writer rule 8).
- Do not tag platform_pin.gd with the sinf/cosf cause. DEVICES.md:27 and BACKLOG MG-03 say it is not established. Strip those lines, or, only if the coordinator wants a note kept, use a fact-only tag. Do not edit DEVICES.md: its sentence stays true while top-level tests (run_tier_test.gd:152, posture_bands_flume_test.gd:124, posture_bands_reactor_test.gd:80) still carry that comment. Note for the last test slice: DEVICES.md:27 must be reworded once those comments go.
- Each kept quirk is one sentence on one line starting `# quirk: ` and ending in '.', so the judge's chain rule keeps nothing below it. Rewrite multi-line blocks; do not prefix them.
- Evidence already gathered on the stripped 582b1121a tree, for the writer to reproduce on its own base. `node scripts/token-diff.mjs --base HEAD` gives 'identical'. `node scripts/sketch-fast.mjs --comment-readers` gives 18 of 1612 both before and after. `node scripts/sketch-lint.mjs --sketch core-loop` gives 0 findings. `node --test scripts/lib/comment-lines.test.mjs scripts/strip-comments.test.mjs scripts/sketch-lint.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs` gives 245/245 pass. A second `--dry-run` gives 0 in each folder.
- Done list item 4 should read 'the same count as on the writer's base', not '18 of 1612 at 582b1121a'.
- Files the writer may change: exactly the 49 listed. No edit to scripts/, the judge, the codemod, sketch-fast.mjs (G25 owns it this round), DEVICES.md or any top-level test. Leave the three .py files in tests/support and say so in the pull request.
- Focused tests to name beyond the plain call: unit_suite_test, every_script_compiles_test, test_tool_owners_test, boot_card_test, menu_reach_test, menu_size_test, test_batch_reset_test, pilot_clips_policy_test and pilot_reactions_test. If the budget defers any of them, run them in one separate `--test` call. Also the Node tests listed above, since sketch-lint.test.mjs reads the live tree, including teardown_noise.gd and cosmetic_art.gd.
