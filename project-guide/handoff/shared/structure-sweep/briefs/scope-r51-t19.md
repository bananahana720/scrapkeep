# Scope of unit T19, round 51

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T19: two tests the fast check fails to pick (LEAD-212, LEAD-213), one stale comment (LEAD-214) and an intermittent exit leak line from park_reactor_entry_test (LEAD-284). Base 907000eae1b45eb6bc34b9f6062ba4b9148600c1. Every path below is under sketches/core-loop unless it starts with scripts/.

**Why.** Two real selection misses, each fixed with one or three changed lines. I confirmed both on the tip by running scripts/sketch-fast.mjs selectTests (Node, on a scratch copy):
- A change to src/world/park/park_dam.json picks 53 tests and park_flume.json picks 49. Neither picks tests/sound_own_recipes_test.gd.
- A change to src/world/interact.gd picks 59 tests and interactables.gd picks 98. Neither picks tests/device_props_asset_test.gd. src/world/device.gd picks it only through the name-stem rule ("named after src/world/device.gd").

LEAD-214 is a six-line comment deletion.

LEAD-284: I reproduced the leak and named the resource, but I could not prove the holder. See unsettled. The code fix for it is conditional on a proof run.

Every edit is in test files plus one Node test. No game file, no package.json, no lint baseline and no page changes. The work fits one writer in one session.

**Files it would change.**
- sketches/core-loop/tests/sound_own_recipes_test.gd
- sketches/core-loop/tests/device_props_asset_test.gd
- sketches/core-loop/tests/wear_trail_flashes_test.gd
- sketches/core-loop/tests/park_reactor_entry_test.gd (only if the LEAD-284 proof run passes; see parts)
- scripts/ci/selection-mutation.test.mjs

**Searches it ran.**
- git grep -n -P 'middle|hub|isTopLevel|top-level|topLevel' TIP -- scripts/sketch-fast.mjs scripts/lib: 21 hits, all in sketch-fast.mjs. selectTests (lines 651-718) follows one middle file to its top-level referrers, but `if (isTopLevelTest(middle)) continue;` (line 695) skips a middle that is itself a top-level test. That line has been there since the fast lane was added (75d6e6209); G29 and G33 did not change it. HUB_TESTS = 25.
- git grep -n -P 'res://|\.json' TIP -- sketches/core-loop/tests/sound_twins_test.gd: 30 lines. world1() reads 'res://src/world/park/park_dam.json' and 'park_flume.json' as whole literals (line 240), so a park file change picks sound_twins_test directly. sound_own_recipes_test reaches them only through `const TwinsTest := preload("res://tests/sound_twins_test.gd")`, which is the skipped kind of middle file.
- git grep -n -P 'fast-lane sources' TIP: the header is read by namesOf in scripts/sketch-fast.mjs and is listed in MACHINE_PREFIXES in scripts/lib/comment-lines.mjs with no line limit. 19 tests carry it, most on line 2. STRUCTURE-SWEEP rule 5 keeps it as a line a tool reads.
- Node on a scratch copy, counting what a picker fix would add if selectTests followed top-level middles (one step, or all the way through): 97 changed files would pick more, adding 264 (file, test) pairs over 49 distinct tests. 82 of those 97 files are src/tools .gd files. The others include tests/support/t.gd (+23 tests, already a hub), tests/trees/child_runs.gd (+9, among them five bot_six_* bot runs), tests/support/platform_pin.gd (+4), park_pit.json (+2), park_dam.json (+1), park_flume.json (+1), assets/asset_budgets.json (+1) and tests/fixtures/dress_wog_physics.json (+1). tests/rivet_full_cut_late_test.gd would be added for 26 files. 54 top-level tests are named by another top-level test.
- git grep -n -P 'L19\b' TIP -- scripts sketches/core-loop/tools sketches/core-loop/tests: device_props_asset_test is on the L19 list (scripts/sketch-lint.baseline.json line 408). LEAD-224 (T18 in flight, first slice) owns moving hand-written source reads onto SourceScan. device_props_asset_test is not among T18's eleven.
- git grep -n -P 'device_props_asset' TIP: no script or test pins this test's text. git grep -n -P 'unchanged source' TIP: the label is used only inside the test itself.
- git grep -n -P 'active_flashes' TIP -- sketches/core-loop/tests/wear_trail_flashes_test.gd: 1 hit (line 9), inside the comment block on lines 8-13.
- git grep -n -P 'sound_own_recipes_test|device_props_asset_test\.gd|wear_trail_flashes_test|park_reactor_entry_test' TIP -- scripts sketches/core-loop/tests sketches/core-loop/tools: the only outside readers are selection-mutation.test.mjs (lines 68 and 136, both for sound_own_recipes), scripts/gate/sound-recipes-receipt.mjs (runs that test and reads its CUE/PLANT/SUMMARY output, which the header leaves unchanged) and the L19 baseline.
- git grep -n -P 'steam_breath' TIP -- sketches/core-loop/src: world_fx_specs.gd:378, the spill_powerhouse row with play 'pulse'. WorldFxSound.stream (world_fx_sound.gd) loads it with load() and does not duplicate it (only 'loop' rows are duplicated), then caches it in `static var _streams`.
- git grep -c -P '\b_(charging|pulse_clock)\b' TIP -- sketches/core-loop/tests sketches/core-loop/tools: 29 files. park_reactor_entry_test is not one of them, so no overlap with W12.
- In-flight overlap: the eight briefs (origin/entropy/briefs) and the five pushed branches (c15, c16, g36, t17, v9; diffed from their merge base) touch none of the T19 files. B12's brief tells B12 not to edit scripts/ci/selection-mutation.test.mjs; the other briefs only name it in rule 12.

**Parts.**
- **1. LEAD-212: a park file change picks sound_own_recipes_test.** Fix it in the test, not in the picker. Add one machine-read header as line 2 of tests/sound_own_recipes_test.gd, after `extends SceneTree`:
`# fast-lane sources: res://src/world/park/park_dam.json res://src/world/park/park_flume.json`

The picker fix (stop skipping a middle file that is a top-level test) would add 264 picks over 97 files and 49 tests, including bot runs through child_runs.gd and 23 tests for t.gd. That is far more than this one miss needs. A direct read in the test would mean a dead constant or a second copy of the park reading.

Checked on a scratch copy: with the header, park_dam.json and park_flume.json each pick the test at tier 1 ('names src/world/park/park_dam.json'). park_pit.json still does not, which is correct because world1() reads only the dam and flume files. The test's own output is unchanged (5 checks pass).

Guard: add one test to scripts/ci/selection-mutation.test.mjs. It finds every park JSON file that tests/sound_twins_test.gd names (`[...index.files.keys()].filter(f => /^src\/world\/park\/[^/]+\.json$/.test(f) && referrers(index, f).includes("tests/sound_twins_test.gd"))`), asserts there is at least one, and asserts that each one picks tests/sound_own_recipes_test.gd. Because it is built from the files sound_twins_test reads, the header cannot go stale unnoticed. It fails on the base by design (a gap fix); quote the failing line in the pull request.
- **2. LEAD-213: interact.gd and interactables.gd pick device_props_asset_test.** Writing the paths whole is enough. In tests/device_props_asset_test.gd:
- Change the three INHERITED_PINS keys to "res://src/world/device.gd", "res://src/world/interactables.gd" and "res://src/world/interact.gd". The hashes stay the same.
- In _check_gameplay_sources change the loop line to `_check(FileAccess.get_sha256(path) == INHERITED_PINS[path], path.get_file().get_basename() + " unchanged source")`, so the three labels stay exactly as they are.
- Leave SOURCE_PINS' "res://src/world/%s.gd" % stem alone: its three scripts are already preloaded by whole path at the top of the file.
- Leave the dated comment lines inside INHERITED_PINS untouched (never reword a comment).

Checked on a scratch copy:
- device.gd, interact.gd and interactables.gd now each pick the test at tier 1 ('names ...').
- The test passes in headless Godot with the labels 'device/interactables/interact unchanged source -> PASS'.
- The lint reports no new entry; device_props stays on L19 through its get_file_as_string read.
- selection-mutation.test.mjs passes 14/14.

Guard: in the same selection-mutation test, assert that src/world/interact.gd and src/world/interactables.gd each pick tests/device_props_asset_test.gd. This also fails on the base by design.
- **3. LEAD-214: stale comment in wear_trail_flashes_test.** Delete the whole comment block on lines 8-13 of tests/wear_trail_flashes_test.gd (it starts "# Run and Gun's wear trail obeys Reduce flashes") and the blank line after it. Do not reword it. Nothing reads these lines. The test passes on a scratch copy after the deletion (3 checks).
- **4. LEAD-284: the exit leak line from park_reactor_entry_test (conditional code).** What it leaves alive: the line names `Resource still in use: res://assets/audio/world/steam_breath.wav (AudioStreamWAV)`. That is the Spillway powerhouse steam-puff sound, loaded by WorldFxSound.stream into the static _streams cache and played by the world_fx_anchor pulse voice.

It is intermittent and depends on timing:
- The file loads in every run (24 of 24 checked).
- The line printed in 0 of 6 lone runs, 2 of 6 runs six-wide and 0 of 4 runs twelve-wide.
- With every world sound forced to play just before the final game.free(), it printed in 2 of 12 runs.
- With the same forced play plus `for i in 30: await process_frame` before quit, it printed in 0 of 12.
So the static cache alone does not cause it. The likely holder is the pulse voice's playback, still alive when the test quits one physics frame after freeing the game.

The 140-160 'ObjectDB instances leaked' WARNING and the RendererDummy RID line are not this test's problem: every game-booting test prints them (device_props 37, park_reactor_sheet 46, park_reactor_boundary 152), and the runner does not fail on them.

Smallest fix: in `_run()` of tests/park_reactor_entry_test.gd, insert `for i in 10: await process_frame` between `await _outside_contact(true)` and `quit(t.verdict())`. Put no comment on it; the reason goes in the pull request.

Make the fix only after a proof run. Use a scratch copy of sketches/core-loop and a scratch HOME per instance, with GODOT_BIN=/Users/hanabanana/Applications/Godot_4.7.2.app/Contents/MacOS/Godot. Run the base test and the fixed test 12 at a time, at least 24 runs each, with `--headless --verbose --path <copy> -s res://tests/park_reactor_entry_test.gd`. Count runs whose log has 'resources still in use at exit' and read the 'Resource still in use:' line. To raise the hit rate on both sides, use the same variant with forced play (`for p in game.find_children("Sound_*", "AudioStreamPlayer3D", true, false): p.play()` just before the last game.free()).

Accept the fix only if the base shows at least 3 hits naming steam_breath and the fix shows 0. Otherwise change nothing in the test, put the evidence in the pull request and report it as ISSUES for LEAD-284.

**Left, with reasons.**
- The picker rule that skips top-level-test middle files (scripts/sketch-fast.mjs line 695): changing it adds 264 picks over 97 files, too much for one miss.
- device_props_asset_test's L19 entry (its own hand-written hash and text reads): that belongs to the later slices of LEAD-224 (T18's first slice is in flight). Moving it onto SourceScan needs a `t` with check(label, ok, detail), which the test does not have, and would lift it to tier 0 for game.gd and every other file it names.
- SOURCE_PINS' built path in device_props_asset_test: its three scripts are already preloaded by whole path.
- The static WorldFxSound._streams cache and the other static caches (LEAD-279 and LEAD-283, T17): the experiments show the cache is not enough on its own to print the line, and changing game code for a test exit line is outside 'structure only'.
- The ObjectDB-leak WARNING every game-booting test prints at exit: it is common to all of them and the runner does not fail on it.
- The dated comments at the top of device_props_asset_test and inside its pin tables: comment slices of LEAD-170 handle tests later; rewording one is forbidden.

**Done looks like.** - park_dam.json and park_flume.json each pick tests/sound_own_recipes_test.gd, and park_pit.json does not.
- src/world/interact.gd, interactables.gd and device.gd each pick tests/device_props_asset_test.gd through 'names ...'.
- scripts/ci/selection-mutation.test.mjs holds the two new proofs. They fail on the base and pass on the head.
- The comment block on lines 8-13 of wear_trail_flashes_test.gd is gone and no comment line elsewhere changed.
- device_props_asset_test prints the same three 'unchanged source' labels.
- No check label or expected value changed. The one added comment-shaped line is the machine-read '# fast-lane sources:' header.
- scripts/sketch-lint.baseline.json is unchanged.
- LEAD-284: the pull request names steam_breath.wav and gives the proof-run counts. The `for i in 10: await process_frame` line is in only if the base showed at least 3 hits and the fix 0; otherwise the test is unchanged and LEAD-284 is reported as ISSUES with the evidence.
- The plain sketch:fast call, sketch:lint, npm test, lint:js and format-changed are green.

**Focused tests.**
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; it should pick the three changed tests and everything that reaches them)
- node --test scripts/ci/selection-mutation.test.mjs (14 pass on the scratch copy with parts 1-3 applied; 16 with the two new proofs)
- sketches/core-loop/tests/sound_own_recipes_test.gd (passes on scratch with the header: 5 checks)
- sketches/core-loop/tests/device_props_asset_test.gd (passes on scratch with whole paths; labels identical)
- sketches/core-loop/tests/wear_trail_flashes_test.gd (passes on scratch after the deletion: 3 checks)
- sketches/core-loop/tests/park_reactor_entry_test.gd (15 checks; plus the 24-wide proof run with --verbose for LEAD-284)
- node scripts/gate/sound-recipes-receipt.mjs is unaffected (the header changes no output); optional
- npm run sketch:lint; npm test; npm run lint:js; node scripts/ci/format-changed.mjs --base origin/entropy/gate

**Risks.**
- The header repeats sound_twins_test's park list. The guard in part 1 is built from the files sound_twins_test reads, so a new park file added there fails the proof rather than going unpicked silently.
- The two new selection proofs fail on the base by design (gap fixes). The pull request must say so and quote the failing line, as G36's brief does.
- The LEAD-284 hit rate is low (about 2-3 in 30 natural runs), so a small sample can show a clean base. The writer must not claim a fix without the 24-wide comparison.
- A Mac reading of the leak line says nothing about Linux. The runner warns about it on macOS only because Linux CI fails on it. Do not claim Linux behaviour unless the test is run on the PC with a scratch folder.
- File overlap with in-flight units and with this round's candidates: none. D8 changes pages; W12 changes warden.gd, the tools and about 50 test lines that reach _pulse_clock or _charging, none of them T19 files; G37 changes scripts/hooks/pre-push.test.mjs, tests/unit/bmb_seams_case.gd, scripts/sketch-lint.mjs and tests/every_script_compiles_test.gd; K5 changes craft_prop_meshes.gd, tools/fx_capture.gd and src/game.gd. T19 can land in any order; landing it after T18 avoids a baseline rewrite conflict, but T19 does not touch the baseline.

**Not settled.**
- LEAD-284's holder: the evidence points to the playback of the steam_breath pulse still being alive at quit. The other candidate, the static WorldFxSound._streams cache running into the engine's exit order, is ruled out only because the file loads in every run but the line prints in few. I do not have a large enough sample to prove that 10 process frames remove the line: the counts are 0 of 12 with the wait against 2 of 12 forced and 2 of 6 six-wide without it. The proof run in part 4 settles it.
- Whether park_reactor_entry_test prints the line on Linux at all: not checked (Mac only).
- The Godot runs used a clone of the probe worktree whose import stamp came from a different, dirty head (72ace496). All tests passed with the expected check counts, but the writer's own runs on its imported checkout are the record.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed caller or pin breaks the plan. I checked the whole repo for each test's name. Beyond what the scout listed, the only extra hits are text: sketches/core-loop/assets/registry.d/{ambush_altar,bet_crate,cracked_cache}.json and assets/registry.json name device_props_asset_test inside exception_why prose. scripts/sketch-fast.timings.json has timing rows for all four tests. structure-sweep pages (sound.md, world.md, units.tsv) mention them. None of these reads labels, keys or line numbers, so nothing changes. scripts/ci/dated-records.json lists none of the T19 files (0 hits).
- No tool reads INHERITED_PINS or SOURCE_PINS outside device_props_asset_test. `git grep -n -P 'INHERITED_PINS|SOURCE_PINS'` finds hits only in that file. The 'unchanged source' label appears only there and in an old BACKLOG.md line about something else. Keying the pins by whole path breaks no re-pin tool.
- One gap of the same kind that the scout did not report: a change to tests/support/source_scan.gd does not pick tests/sound_own_recipes_test.gd either. sound_twins_test names source_scan.gd, but sound_own_recipes reaches it only through sound_twins_test, which the picker skips. I checked this on a scratch copy with the scout's parts 1-2 applied. Of the 16 files sound_twins_test names, 15 now pick sound_own_recipes: 13 .gd files through the folder guard (sound_own_recipes is a folder guard), the two park JSON files through the new header, and t.gd directly. source_scan.gd is the one miss. It does little harm, because source_scan.gd picks sound_twins_test at tier 0 and that test runs the same universe/emit_index code. Do not add source_scan.gd to the header: it has exactly 25 direct test referrers (HUB_TESTS = 25), and T18, in flight, already moves about 11 more tests onto it. Record it as a new lead instead.

**Claims in the scope that are wrong.**
- Small count error: `git grep -l -P '\b_(charging|pulse_clock)\b' TIP -- sketches/core-loop/tests sketches/core-loop/tools` prints 26 files, not 29 (34 across all of sketches/core-loop). park_reactor_entry_test is still not one of them (0 hits), so the conclusion of no overlap with W12 stands.
- Every other claim I re-ran matches the tip, run through selectTests on a scratch copy. Without the fix, park_dam.json picks 53 tests and park_flume.json 49, neither including sound_own_recipes. interact.gd picks 59 and interactables.gd 98, neither including device_props. device.gd picks device_props only through 'named after'. With the scout's edits, park_dam and park_flume pick sound_own_recipes at tier 1 ('names ...') and park_pit.json does not. interact.gd, interactables.gd and device.gd each pick device_props at tier 1 ('names ...'). None of the three becomes a hub (5, 10 and 5 direct test referrers; the park files 16 and 15). selection-mutation.test.mjs passes 14/14 with the edits applied. In selectTests, line 695 skips a middle file that is a top-level test, HUB_TESTS = 25, and the '# fast-lane sources:' prefix has no line limit in MACHINE_PREFIXES. I did not re-run the picker-fix count (264 pairs over 97 files); the choice of a test-side fix holds whatever the exact number is.

**Overlap with the unit in flight.**
- None at the file level. The pushed branches c15, c16, g36, t17 and v9, diffed from their merge base with the tip, touch none of: sound_own_recipes_test.gd, device_props_asset_test.gd, wear_trail_flashes_test.gd, park_reactor_entry_test.gd, scripts/ci/selection-mutation.test.mjs. k4, t18 and b12 are not pushed. Their briefs name scripts/ci/selection-mutation.test.mjs only in the shared rule 12, and T18's file list holds none of the T19 files.
- T18 (in flight) edits tests/support/source_scan.gd and moves tests onto SourceScan.text. That raises source_scan.gd past the hub threshold, but adds no folder guard, because FOLDER_SCAN matches only .sources/.matching/.captures. The folder-guard list test in selection-mutation.test.mjs should therefore not need a T18 edit, but if T18 does edit that file, T19's two added tests are separate blocks and merge cleanly. Land T19 after T18 or alongside it; T19 does not touch scripts/sketch-lint.baseline.json, which C15 and T17 do.
- T17 (in flight; LEAD-279/283 static caches) does not touch WorldFxSound._streams or park_reactor_entry_test. Its diff covers dispatcher.gd, spillway_scenery.gd, highdraft_scenery_test.gd, test_batch_reset_test.gd, world_fx_dressing_test.gd and the lint baseline. park_reactor_entry_test is '# smoke: solo', so the warm-batch reset does not apply to it.
- This round's candidates: no shared file. D8 changes pages and tests/unit/code_citations_case.gd (LEAD-292 may touch a comment in tests/park_recipes_dam_dressing_test.gd). W12 changes warden.gd, tools/bot_driver.gd, perf_bench.gd, stress_capture.gd and tests that write _pulse_clock; none are T19 files. G37 changes scripts/hooks/pre-push.test.mjs, tests/unit/bmb_seams_case.gd, scripts/sketch-lint.mjs and tests/every_script_compiles_test.gd. K5 changes craft_prop_meshes.gd, tools/fx_capture.gd and src/game.gd. T19 can land in any order relative to them.

**The plan the check recommends.** Keep the scout's plan. It already leaves the least code: one machine-read header line, three keys plus one line in device_props, a six-line deletion, two small Node proofs, and one conditional wait line. I found nothing smaller.
- A direct read in sound_own_recipes would add code.
- The picker fix would add hundreds of picks.
- For device_props, a header would add a comment-shaped line where whole-path keys add none.

Two refinements:
1. LEAD-212 guard: the scout's version (park JSON files that sound_twins_test names must each pick sound_own_recipes) is the right size. Do not widen it to 'every file sound_twins_test names'. That wider form currently fails only on tests/support/source_scan.gd, and fixing that miss collides with the hub threshold and with T18. Record the source_scan.gd miss as a new lead.
2. LEAD-284 wait: why `for i in 10: await process_frame` can work is my reading of the engine, not checked. I believe headless Godot sleeps about 6.9 ms per main-loop frame because its window cannot draw, so 10 process frames would be roughly 70 ms. The test currently quits one physics frame (about 11 ms at 90 ticks) after game.free(). On that reading, the pulse voice's playback may still be in the audio server's free queue at quit. If the 10-frame wait is not clean in the proof run, the next thing to try is a time-based `await create_timer(0.1).timeout`. Keep the proof's acceptance rule: at least 24 runs each side, at least 3 base hits naming steam_breath.wav, 0 with the fix. Otherwise leave the test unchanged and report ISSUES.

**What the brief must carry.**
- Each new selection proof must fail, not pass, on an empty input (brief rule 1). The LEAD-212 proof asserts that the list of park JSON files sound_twins_test names is not empty before it loops. The LEAD-213 proof asserts that both files exist in index.files before checking the picks. Say in the pull request that both proofs fail on the base by design, and quote the failing assertion lines.
- In the LEAD-212 proof, also assert that src/world/park/park_pit.json does not pick tests/sound_own_recipes_test.gd, so the header cannot widen without notice. Measured on scratch: park_pit picks 40 tests, without sound_own_recipes.
- Record as a new lead in the report, not as a fix: a change to tests/support/source_scan.gd does not pick sound_own_recipes_test, for the same skipped-middle reason. sound_twins_test is picked at tier 0 and covers the shared code. Adding source_scan.gd to the header is refused because source_scan.gd is at exactly 25 direct referrers (HUB_TESTS) and T18 raises it further.
- LEAD-213: keep the three INHERITED_PINS hashes, their order and the dated comment lines inside the table byte for byte. Change only the three keys to the whole res:// paths and the one loop line to `FileAccess.get_sha256(path) == INHERITED_PINS[path], path.get_file().get_basename() + " unchanged source"`. Show the three 'device/interactables/interact unchanged source -> PASS' lines in the pull request. Leave SOURCE_PINS' built path (its scripts are preloaded by whole path on lines 6-8) and the built GLB path on line 99, which the picker already reaches at tier 2 through each device script.
- LEAD-214: delete lines 8-14 of tests/wear_trail_flashes_test.gd (the six comment lines and the blank line after them), so one blank line is left between the preloads and `const TICK`. Change no other line. The WEAR-TRAIL.md the comment cites does not exist in the tree, so no link check is affected.
- LEAD-284: the forced-play variant (calling `p.play()` on every Sound_* AudioStreamPlayer3D before the last game.free()) is a scratch-copy edit for the proof run only and is never committed. Name the measured holder in the pull request: res://assets/audio/world/steam_breath.wav, the spill_powerhouse 'pulse' row, loaded through WavIo.load_wav -> load() and cached in WorldFxSound._streams. Give the hit counts per variant. If 10 process frames do not reach 0 of at least 24, try `await create_timer(0.1).timeout` before giving up. Put no comment on the wait line. Note that the runner (scripts/lib/godot-test-runner.mjs) strips this line on macOS while Linux CI fails on it, so a Linux proof on the PC is optional, and any claim about Linux needs one.
- Run every Godot launch with HOME set to a scratch folder under artifacts/local/ and GODOT_BIN expanded. Use a scratch copy of sketches/core-loop for the parallel proof runs, never the writer's imported checkout in parallel. Make one plain `npm run sketch:fast -- --base origin/entropy/gate` call after the last commit; it should pick the three changed .gd tests and run the Node tests for selection-mutation.test.mjs.
- Files owned: sketches/core-loop/tests/sound_own_recipes_test.gd, sketches/core-loop/tests/device_props_asset_test.gd, sketches/core-loop/tests/wear_trail_flashes_test.gd, sketches/core-loop/tests/park_reactor_entry_test.gd (conditional) and scripts/ci/selection-mutation.test.mjs. Do not touch scripts/sketch-fast.mjs, scripts/sketch-lint.baseline.json, tests/support/source_scan.gd (T18) or any page.
