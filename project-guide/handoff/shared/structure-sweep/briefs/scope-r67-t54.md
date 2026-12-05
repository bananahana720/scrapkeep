# Scope of unit T54, round 67

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T54: Pins read the platform from one helper, and the craft digest recorder lives with the digest (LEAD-197, plus LEAD-408 and LEAD-403)

**Why.** At aeb4f4105 three files each work out the platform name the same way (`"%s %s" % [OS.get_name(), Engine.get_architecture_name()]`): tests/support/resource_digest.gd:12, tests/sound_render_pin_test.gd:104 and tests/mesh_census_test.gd:142. Two files declare `RECORDED_ON := "macOS arm64"` (resource_digest.gd:3, sound_render_pin_test.gd:11). Two files declare `OTHER_PLATFORMS := ["Linux x86_64"]` (sound:12, mesh:13), and mesh also has `RECORDING_PLATFORMS := ["macOS arm64"]` (mesh:12). Meanwhile tests/support/platform_pin.gd answers by OS name alone. That is four homes for one fact. The craft test's 11-line `Recorder` (craft_materials_pin_test.gd:51-61) is a stand-in for `Digest.check`'s `t` and only makes sense next to the digest. The two extra leads are small and safe. LEAD-408: `run` in child_runs.gd only reaches live runs, and `_start` already sets `live` from `pid > 0`, so the guard is dead code. LEAD-403: two `user://` folders are left behind on every run. The unit is net subtraction, adds no layer, and changes no pin value.

**Files it would change.**
- sketches/core-loop/tests/support/platform_pin.gd
- sketches/core-loop/tests/support/resource_digest.gd
- sketches/core-loop/tests/sound_render_pin_test.gd
- sketches/core-loop/tests/mesh_census_test.gd
- sketches/core-loop/tests/craft_materials_pin_test.gd
- sketches/core-loop/tests/trees/child_runs.gd
- sketches/core-loop/tests/balance_report_old_record_test.gd

**Searches it ran.**
- git grep -n -P 'OS\.get_name' TIP -- sketches/core-loop: 11 hits. 3 are pin platform names (mesh_census_test.gd:142, sound_render_pin_test.gd:104, support/resource_digest.gd:12) and 1 is platform_pin.gd:5. The other 7 are not pins and stay: teardown_noise.gd:17, test_batch_reset_test.gd:612, child_runs.gd:49/60/66 (user-data paths and HOME), tools/bot_run.gd:122 and addons/terrain_3d editor_plugin.gd:37
- git grep -n -P 'get_architecture_name' TIP -- sketches/core-loop: the same 3 GDScript hits (plus binary .so/.dll matches)
- git grep -n -P 'RECORDED_ON' TIP -- .: 2 declarations (resource_digest.gd:3, sound_render_pin_test.gd:11), 5 uses, and pool.tsv:416
- git grep -n -P '(arm64|x86_64|"macOS"|"Linux"|has_feature\(...))' TIP -- tests tools (excluding mesh and sound): only mesh_census.pin line 1 '# recorded on macOS arm64', which stays, plus the OS.get_name lines above. No other test names a platform
- git grep -n -P 'platform_pin' TIP -- .: 6 preloads (posture_bands_flume, posture_bands_reactor, posture_bands_swarm, posture_bands, presentation_themes, run_tier) plus DEVICES.md:27. git grep 'PlatformPin\.' gives 15 `pick(` call lines in those 6 files
- git grep -n -P 'platform\(\)|comparison_mode|pin_platform' TIP outside mesh and sound: 0 hits, so the static `platform()` in each test has no outside caller
- git grep -n -P 'resource_digest' TIP: 2 preloads (craft_materials_pin_test.gd:5, palette_materials_pin_test.gd:8)
- git grep -n -P '^\s*class Recorder' TIP -- sketches/core-loop: 8. Only the craft one (craft_materials_pin_test.gd:51, with `skip`) is in scope. LEAD-305/T20 already ruled that the others only share a name
- git grep -n -P '\b_start\(|\["live"\]\s*=|"live":' TIP -- tests/trees/child_runs.gd: in `run`, `live` is set only by `_start` (line 174, `"live": pid > 0`) and set false at 21 and 24. `_start` has one caller (line 28). Lines 89 and 104 belong to `run_launched`'s own dictionaries
- git grep -n -P '\b(ChildRuns|Children)\.run\(' TIP: 44 test files (48 call lines), plus `run_shared` (1 caller, bot_repeat_test.gd), which calls `run` internally
- git grep -n -P 'func _check\(\s*\w+\s*:\s*bool' TIP -- tests: 54 bool-first helpers. balance_report_old_record_test.gd is not one of them (its `_check` takes the label first), so it is outside T53's set
- git grep for guards that pin these names (Recorder, RECORDED_ON, platform_pin, resource_digest, child_runs, balance_report_old): none count them. child_runs.gd is in sketch-lint.baseline.json L1 (the wall-clock rule, already baselined; this edit adds no wall-clock read). sketch-nightly.mjs:70 names the file only as an allowed path
- tools/balance_report.gd `_build` writes no file (only `_initialize` writes balance-<label>.md to out_dir), so each fixture folder holds exactly the files the test writes: old_record has runs.ndjson and bots.ndjson; heft_record has bots.ndjson, runs.ndjson and codex-entries.json

**Parts.**
- **platform_pin.gd becomes the one platform answer.** Add `const RECORDED_ON := "macOS arm64"`, `const OTHER_PLATFORMS: Array[String] = ["Linux x86_64"]`, `static func platform() -> String: return "%s %s" % [OS.get_name(), Engine.get_architecture_name()]` and `static func recorded_here() -> bool: return platform() == RECORDED_ON`. Leave `pick(linux, mac)` exactly as it is (`OS.get_name() == "macOS"`). Its 15 call lines in 6 tests choose between two value sets by OS. Switching it to `recorded_here()` would change behaviour only on an Intel Mac or ARM Linux, which no machine here is, and it would change what DEVICES.md 'Pins' describes. So it stays, with no caller change.
- **resource_digest.gd reads the helper and takes the Recorder.** Add `const PlatformPin := preload("res://tests/support/platform_pin.gd")`. Delete `const RECORDED_ON`. In `check`, `var platform := PlatformPin.platform()`, `var exact := PlatformPin.recorded_here()`, and the skip reason uses `PlatformPin.RECORDED_ON`. The skip label 'pixel digests' and its reason text stay the same. Move `class Recorder` (failed, skipped, check, skip) from craft_materials_pin_test.gd:51-61 into this file unchanged, since it is the stand-in for `check`'s `t`.
- **sound_render_pin_test.gd drops its copy.** Add the `PlatformPin` preload. Delete `const RECORDED_ON`, `const OTHER_PLATFORMS` and `static func platform()` (lines 11, 12, 103-104). Lines 79-82 read `PlatformPin.recorded_here()`, `PlatformPin.platform()`, `PlatformPin.RECORDED_ON` and `PlatformPin.OTHER_PLATFORMS`. The labels stay the same. PINS, REL_TOL, ABS_TOL and SHARED_STATICS are untouched.
- **mesh_census_test.gd drops its copy.** Add the `PlatformPin` preload. Delete `RECORDING_PLATFORMS`, `OTHER_PLATFORMS` and `static func platform()` (lines 12, 13, 141-142). In `_initialize`, `platform()` becomes `PlatformPin.platform()` (lines 98, 101, 107, 115, 120). In `_record` (129-138), `if not PlatformPin.recorded_here()`, and `render(got, PlatformPin.platform())`. That failing-path label becomes 'the census pin is recorded only on %s' % PlatformPin.RECORDED_ON. `comparison_mode(recorded_on, here)` keeps both parameters, because its own cases at 176-183 pass literal platforms: `if recorded_on != PlatformPin.RECORDED_ON: return ""`, then `here in PlatformPin.OTHER_PLATFORMS`. The detail text at 100-101 names PlatformPin.RECORDED_ON in place of str(RECORDING_PLATFORMS). PLATFORM_LINE, `pin_platform`, `render` and the .pin fixture are untouched. The `# smoke: timeout=300s` header on line 1 stays.
- **craft_materials_pin_test.gd uses Digest.Recorder.** Delete `class Recorder`. In `_compare_fails_on_bad_input`, the 6 `Recorder.new()` calls become `Digest.Recorder.new()`. No label, case or PINS entry changes.
- **LEAD-408: child_runs.gd run guard.** Line 19 becomes `r["timed_out"] = OS.is_process_running(r["pid"])`. Proof: `running` gets entries only from `_start` (line 28, its only caller). `_start` returns `"live": pid > 0` (174). `run` sets `live` only to false (21, 24). The loop at line 18 visits only `r["live"]` entries, so every visited run has pid > 0. Line 34's `r["pid"] <= 0` stays, because a never-started run reaches the output loop. Callers (unchanged): `run` from 44 test files and `run_shared` (bot_repeat_test.gd). `run_launched` is a separate loop and is not touched.
- **LEAD-403: balance_report_old_record_test.gd cleanup.** Add one private `_remove(dir: String)` that does `for name in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(name))`, then `DirAccess.remove_absolute(dir)`. Call `_remove(dir)` after `report.free()` (line 32) and `_remove(heft_dir)` after `built.free()` (line 57). The function has no early return, so both calls run on pass and on fail. No check, label or `_check` signature changes (T53's set is the bool-first helpers, and this one takes the label first).

**Left, with reasons.**
- `PlatformPin.pick` semantics and its 15 call lines in posture_bands*_test.gd, presentation_themes_test.gd and run_tier_test.gd. It stays OS-only, so DEVICES.md 'Pins' stays true and those slow bot tests need no change or rerun
- palette_materials_pin_test.gd needs no edit. It reaches the helper through `Digest.check` and is run only as a reader
- Non-pin OS checks (teardown_noise.gd, test_batch_reset_test.gd:612, child_runs.gd home_env, home_env_dict and userdata_root, tools/bot_run.gd) ask a different question: macOS paths and stderr noise
- The other 7 `class Recorder` copies: T20/LEAD-305 ruled they only share a name
- Folding `SourceScan.Recorder` (extends T) in place of the moved class: it would make the pin test preload source_scan.gd, and LEAD-305 says that pulls tests into fast-check tier 0
- A `known_here()` helper: one caller (sound line 80) inlines `recorded_here() or platform() in OTHER_PLATFORMS`, and mesh's `comparison_mode` must stay parameterised
- LEAD-205 (a sound order figure that needs re-recording on the Mac) is a different lead

**Done looks like.** Each fact lives in one place. tests/support/platform_pin.gd is the only file in sketches/core-loop/tests that calls `Engine.get_architecture_name()` or declares `RECORDED_ON` or `OTHER_PLATFORMS`; `git grep -n -P 'get_architecture_name|RECORDED_ON\s*:=|OTHER_PLATFORMS\s*:|RECORDING_PLATFORMS' -- sketches/core-loop/tests` shows only that file. resource_digest.gd holds `class Recorder` and craft_materials_pin_test.gd has none. The guard `r["pid"] > 0 and` is gone from child_runs.gd `run`. balance_report_old_record_test.gd leaves no `user://old_record_<pid>` or `user://heft_record_<pid>` folder. Proof that no pin value moved: (1) `git diff TIP -- sketches/core-loop/tests` touches no PINS line, no 16- or 64-hex string, no tolerance constant and no file under tests/fixtures/pins (check with `git diff -G'[0-9a-f]{16}|TOLERANCE|REL_TOL|ABS_TOL'`, which should list no file). (2) On the Mac, with HOME set to a scratch folder, direct Godot runs of sound_render_pin_test, mesh_census_test, craft_materials_pin_test and palette_materials_pin_test on base and on head each print PASS with the same check count and no SKIP line, so the exact branch still runs. (3) A one-line `-s` probe prints `PlatformPin.platform()` equal to the old expression and `recorded_here()` true. Then `npm run sketch:fast -- --base <stage>` and `npm run sketch:lint` pass. No comment is added, package.json is not touched and no dated record is edited.

**Focused tests.**
- tests/sound_render_pin_test.gd
- tests/mesh_census_test.gd
- tests/craft_materials_pin_test.gd
- tests/palette_materials_pin_test.gd
- tests/balance_report_old_record_test.gd (then check that user:// has no old_record_* or heft_record_* folder left)
- tests/tree_play_test.gd (31 s timing; exercises ChildRuns.run)
- tests/tree_bot_test.gd (142 s; the second tree test LEAD-408 names)
- tests/bot_repeat_test.gd (optional; the only run_shared caller)
- npm run sketch:fast -- --base <stage> --shuffle as the single batched call (memory: one invocation), with direct Godot runs for the verdict lines, because sketch:fast keeps no stdout from passing tests

**Risks.**
- Reaching an inner class through a preloaded const (`Digest.Recorder.new()`) is standard GDScript 4, but `var rec := Digest.Recorder.new()` relies on type inference across a preload. If the strict-typing lint complains, the writer types it explicitly. Not run here
- mesh_census_test's `_record` label text changes from 'one of ["macOS arm64"]' to 'macOS arm64'. It only appears on the PIN_RECORD failing path, and no file pins that label (git grep found it only in mesh_census_test.gd:130)
- Adding the platform_pin.gd preload to resource_digest.gd, sound and mesh widens the test picker's preload graph: a later edit to platform_pin.gd will also select those 4 pin tests. That is intended, since they read it now
- A Linux run is not done by this plan. Behaviour there is unchanged by construction (same strings, same branches), but nothing runs it on the PC unless the Gate wants a shard there
- OS.is_process_running on a pid it was never given cannot happen after the LEAD-408 change, because of the live filter. If a later edit adds another place that sets `live` true, the dead guard would no longer be dead. Only `_start` does today

**Not settled.**
- Possible file overlap with C34 (one sound route): sound_render_pin_test.gd's SHARED_STATICS pins the statics of synth.gd, sfx_bank.gd and world_fx_sound.gd. If C34 changes any of those statics (for example world_fx_sound `_streams`), it must edit the same test file. Then T54 lands first (it is small and touches only lines 11-12, 79-82 and 103-104), or the Gate gives that file to one unit. I could not see C34's scope
- Possible file overlap with C32 (special cues): only if it changes recipes or statics that sound_render_pin_test pins. Same answer as C34
- G65 (comment lint): child_runs.gd keeps a `# quirk:` comment at line 103, and mesh_census_test.gd keeps a `# smoke:` header that a tool reads. T54 edits neither line. If G65's scope rewrites either file, it conflicts at the file level, and T54 should land first
- T53: balance_report_old_record_test.gd has a label-first `_check`, so it is outside the 54 bool-first helpers. If T53 also migrates label-first helpers, the two units share that file; confirm T53's list
- Whether `pick` should become `recorded_here()`-based for one literal answer. I recommend keeping it OS-only (no behaviour change, and DEVICES.md stays true). The Gate can overrule

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The 'leave' entry says the six `PlatformPin.pick` tests 'need no change or rerun'. They need no change, but sketch:fast still picks every test that preloads a changed file (scripts/sketch-fast.mjs selectTests, about lines 733-736). So the platform_pin.gd edit puts posture_bands_test, posture_bands_swarm_test, posture_bands_flume_test and run_tier_test (all `# smoke: bots`) on the receipt's 'bot shards to run' line. It also adds posture_bands_reactor_test (solo, 27 bot runs, no timing row, so the 180 s default estimate) and presentation_themes_test (solo, 26 s, reads wall time) to the solo lane at tier 1. The brief should say ahead of time that these appear and why they are safe: the `pick` lines are byte-identical in the diff.
- The focused-test plan relies on one plain `npm run sketch:fast` call covering tree_bot_test and bot_repeat_test. It will not. child_runs.gd is a hub: 53 preloads (52 `ChildRuns`, 1 `Children`), above HUB_TESTS = 25. The plain call picks all 52 direct referrers at tier 1. 25 are `# smoke: bots` and go to 'bot shards to run' without running. The other 27 are solo or plain and add up to about 1,511 s in scripts/sketch-fast.timings.json. The default `--budget` is 900 s, solo rows cost their full time, and the plan sorts rows by tier and then by ascending time. So everything from about crown_warden_bot_test (109 s) upward is deferred 'for the staging full gate'. That includes bot_repeat_test (124 s, the only `run_shared` caller), tree_bot_test (142 s), presentation_random_guard_test and posture_bands_mind and posture_bands_reactor. tree_play_test (31 s, plain) does run. LEAD-408's row asks the writer to 'show the tree tests still pass', so tree_bot_test, tree_play_test and bot_repeat_test need a separate extra `--test` call, or direct Godot runs.
- The risk 'var rec := Digest.Recorder.new() relies on type inference across a preload ... Not run here' is already settled. The tree has the same pattern in use: `var rec := SourceScan.Recorder.new()` in tests/unit/bot_driver_sources_case.gd:80, code_citations_case.gd:94, contraption_builders_case.gd:43, core_palette_colours_case.gd:33 and model_loads_case.gd:129, and `Trial.Recorder.new()` in camp_trial_test.gd:99.

**Overlap with the unit in flight.**
- No unit is in flight. Within round 67, sound_render_pin_test.gd is the only possible shared file. Its SHARED_STATICS (lines 14-18) pins the static vars of synth.gd, sfx_bank.gd and world_fx/world_fx_sound.gd, so C34 (one sound route, which SOUND-03 says touches build, combat and world) or C32 (special cues) must edit this test if either changes one of those statics. T54 changes only lines 11-12, 79-82 and 103-104 there. Land T54 first, or give the file to one unit.
- G65 (comment lint, the comment-readers mode is gone): no shared file found. The 7 T54 files hold only two comments, `# smoke: timeout=300s` (mesh_census_test.gd:1) and `# quirk:` (child_runs.gd:103), and T54 edits neither line or adds a comment. If G65's scope strips or rewrites comments in either file, the two units conflict at the file level, and T54 should land first.
- T53: no overlap. The only `_check` in the 7 files is balance_report_old_record_test.gd:68, which takes the label first. `git grep -n -P 'func _check\(\s*\w+\s*:\s*bool'` gives 54 bool-first helpers across 54 files, and none is a T54 file (103 label-first helpers remain under TT-07, which is not in this round).
- C33, G66 and G67 touch src/ or scripts/ and the ffmpeg/ssh tools, not these test files. tests/trees/child_runs.gd starts only Godot children.

**The plan the check recommends.** The plan holds. I found no missed caller, guard or pin that it would break.

Checks I re-ran:
- `OS.get_name`: 11 hits.
- `get_architecture_name`: 3 GDScript hits.
- `PlatformPin.pick(`: 15 lines in 6 files.
- `class Recorder`: the craft copy is the only one in scope.
- `ChildRuns|Children .run(`: 44 files.
- `run_shared`: 1 caller.
- scripts/*.mjs: nothing names Recorder, RECORDED_ON, platform_pin or resource_digest.
- The folder-guard list in selection-mutation.test.mjs keeps sound_render_pin_test.gd, because the test keeps its SourceScan preload.
- The stand-in finder in sketch-fast.mjs (unit G30) does not treat the moved Recorder or the new platform_pin functions as a stand-in. No src or tools script has top-level `check`, `skip`, `platform` or `recorded_here` (`git grep -n -P '^(static\s+)?func (check|platform|recorded_here)\('` over src and tools gives 0). So test selection does not change for later units.
- The L19 folder-listing lint only flags arguments that are res://src, tools or tests literals, so the LEAD-403 `DirAccess.get_files_at(user://...)` is fine.
- The only dated record that names platform_pin.gd is tools-tests.md:338, which is frozen and stays untouched.

Two small changes would leave less code:
1. Drop `recorded_here()`. Its three callers can write `PlatformPin.platform() == PlatformPin.RECORDED_ON`, which leaves one fewer function. Either choice is fine.
2. The craft `Recorder` move deletes no code. It moves 11 lines and adds a `Digest.` prefix to 6 calls, and only one test uses the class. It fits the candidate title and breaks nothing, but it is the weakest part of the unit. If the Gate wants the least churn, leave the class where it is.

LEAD-408 is a one-token deletion, but it makes the plain sketch:fast call long, because it reselects 52 child_runs tests. Keep it, but give the brief the check plan below. Or move it into another child_runs.gd unit later, if the Gate cares about turnaround more than closing the lead.

**What the brief must carry.**
- Expect the plain call to be slow and partial. child_runs.gd is a hub (53 preloads, above HUB_TESTS = 25). The plain `npm run sketch:fast -- --base origin/entropy/gate` call shows a hub warning, lists 25 child_runs bot tests plus posture_bands, posture_bands_swarm, posture_bands_flume and run_tier as 'bot shards to run', and defers solo tests past the 900 s budget. After it, make one extra call, `npm run sketch:fast -- --base origin/entropy/gate --test tree_bot_test --test tree_play_test --test bot_repeat_test --test posture_bands_reactor_test` (or direct Godot runs with HOME set to a scratch folder), so the tree tests LEAD-408 names actually run. Report the deferred and bot-shard lists as they print; do not run the bot shards yourself.
- Name the guard that the bot shards rely on: `git diff origin/entropy/gate -- sketches/core-loop/tests/support/platform_pin.gd` must show the `pick` function unchanged, line for line. That is why the four posture and run_tier bot shards, posture_bands_reactor_test and presentation_themes_test need no rerun.
- presentation_themes_test (solo, reads wall time) and presentation_random_guard_test (hits its cap under load) come into the selection. Rerun either one alone before calling it red.
- In mesh_census_test.gd, write the text that changes. The detail at lines 100-101 ('a pin recorded on one of %s must be read there') and the `_record` label at line 130 ('recorded only on one of %s') both drop 'one of' and name `PlatformPin.RECORDED_ON`. Both appear only on failing paths. `comparison_mode(recorded_on, here)` keeps both parameters, because its own cases at lines 176-183 pass literal platforms. Leave line 1 `# smoke: timeout=300s` as it is.
- resource_digest.gd: keep the skip label 'pixel digests' and the reason format 'pinned on %s and this is %s' exactly. The local variable may keep the name `platform`. Move `class Recorder` unchanged, with typed `failed: Array[String]`, `skipped` and both method signatures, so the `t.eq` comparisons in craft_materials_pin_test.gd:75-91 compare the same values. `Digest.Recorder.new()` follows the existing `SourceScan.Recorder.new()` pattern.
- LEAD-403: clean up after `report.free()` (line 32) and after `built.free()` (line 57) with one private helper that removes each file listed by `DirAccess.get_files_at(dir)` and then the folder. tools/balance_report.gd `_build` and `_join` write nothing into `_in`, so each folder holds only the files the test wrote. After a direct run, list the scratch HOME's user data folder to show that no `old_record_*` or `heft_record_*` folder is left. Do not change `_check`'s signature or labels (T53 and TT-07 own that).
- LEAD-408: change only line 19, to `r["timed_out"] = OS.is_process_running(r["pid"])`. Keep the `r["pid"] <= 0` at line 34, the whole of `run_launched` and the `# quirk:` comment at line 103. The proof for the report: `_start` (line 174, one caller at line 28) is the only place that sets `live` true, and it sets it from `pid > 0`.
- File order with the other candidates: T54 owns sound_render_pin_test.gd for this round. If C32 or C34 must change SHARED_STATICS there, the Gate lands T54 first or gives the file to one unit.
