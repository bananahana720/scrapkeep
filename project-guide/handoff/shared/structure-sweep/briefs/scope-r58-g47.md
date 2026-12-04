# Scope of unit G47, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G47: SourceScan's reporter is checked (LEAD-355)

**Why.** The finding is real at tip 0367db836. All 7 static functions in sketches/core-loop/tests/support/source_scan.gd (matching, captures, sources, text, search, _compile, _walk) take an untyped `t` and call `t.check` only when a scan fails.

Three callers pass a reporter that is not a t.gd instance:
- threat_sites_test passes `self` 5 times and has its own `check`.
- combat_codex_test passes `self` through tests/support/pilot_blocks.gd (`PilotBlocks.ids(self, ...)` at line 481). The lead did not mention this one.
- code_citations_case passes its own `Probe` class 3 times.

A fourth kind, SourceScan.Recorder, is a non-t.gd reporter in 7 unit cases.

I proved the gap in Godot 4.7.2 on a scratch project and ran the shared verdict function `judge` from scripts/lib/godot-test-runner.mjs over each output:
- Original SourceScan: a test passing `self` directly, `self` through an untyped helper, or a plain double through an untyped helper is `ok true` all three times.
- With the parameter typed `t: T`: the direct `self` is a parse error. judge gives `ok false`, "no verdict line: the test ended early", and the batch driver gives exit 70 when reload() fails.
- With the parameter typed: both untyped routes print a `SCRIPT ERROR: Invalid type in function 'text' ... not a subclass of the expected argument class` line on a green run. judge gives `ok false`, "the test printed an error line" (errorLine is /^(SCRIPT ERROR|ERROR|FAIL)\b/m).

So typing the parameter alone makes every wrong reporter red on a green run, by whatever route it arrives. No guard function is needed. Making Recorder `extends T` keeps all 41 `rec.failed` reads and the C22-owned warden_reach_ins_case working unchanged. In the scratch run, `class Recorder extends T:` compiled and source_scan_case ran 41 of 43 green; the 2 reds need res://src/core/flow.gd, which the scratch project lacks.

**Files it would change.**
- sketches/core-loop/tests/support/source_scan.gd
- sketches/core-loop/tests/unit/source_scan_case.gd
- sketches/core-loop/tests/unit/code_citations_case.gd
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/combat_codex_test.gd

**Searches it ran.**
- git grep -n -P 'SourceScan\.\w+\(' 0367db836 -- . : 394 lines in 80 files (79 .gd, plus 16 string fixtures in scripts/sketch-fast.test.mjs that are never run as GDScript)
- First argument tally over the .gd callers (perl over that list): t 231 (search 81, matching 64, text 49, captures 22, sources 15); _t 103; rec 17 (all in source_scan_case); self 5 (all in threat_sites_test, lines 147/157/167/177/181); probe 3 (code_citations_case 101/104/107); scan 1 (spine_event_kinds_test 67, `var scan := T.new(...)`, already a T); the other 22 are `write` calls, whose first argument is a path, not a reporter
- No SourceScan call is split over lines: `grep -P 'SourceScan\.\w+\(\s*$'` found 0
- Per-file reporter source: 46 top-level tests and support files build `T.new(...)`, and `const T := preload("res://tests/support/t.gd")` appears 46 times, all with that exact path. 31 unit cases have `func run(t)` and get the T from unit_suite_test.gd (`var t := T.new("unit_suite_test")` ... `instance.run(t)`). threat_sites_test has no T and has `func check(`. code_citations_case has `class Probe` with `check`
- git grep -n -P 'Recorder' -- sketches/core-loop: SourceScan.Recorder.new is used in source_scan_case (17), model_loads_case (6), contraption_builders_case (4), bot_driver_sources_case (2), warden_reach_ins_case (2, owned by C22), core_palette_colours_case (1) and run_state_writers_case (1). Reads of a Recorder are only `rec.failed` (41) plus one unrelated `rec.warden`
- git grep -n -P 'PilotBlocks\.\w+\(|pilot_blocks\.gd' -- sketches/core-loop: achievement_fill_test, ui_achievements_page_test and w50_player_systems_test pass `_t`; combat_codex_test:481 passes `self`, and that test has `func check(` at line 59 and `var _failures`
- git grep -n -P '\w\(self\b' over the 80 caller files: only threat_sites_test's 5 SourceScan lines, plus text inside string literals in combat_helper_owners_case and world_reach_ins_case
- git grep -n -P 'source_scan\.gd' -- . with the standard alias line filtered out: every loader uses the alias `SourceScan`; the remaining hits are docs, pool rows, sketch-fast.mjs/sketch-lint.mjs constants and Node fixtures
- git grep -n -P 'func (matching|captures|sources|text|search)\(t\b|class Recorder' -- scripts tests tools: only a synthetic L19 fixture in scripts/sketch-lint.test.mjs:2798, which needs no change; nothing pins source_scan.gd's signatures
- git grep -l -P '\b_knocked_speed\b|_on_player_hit' -- sketches/core-loop/tests: 24 files (C22-owned); none is a file this plan edits
- git grep -c -P '(?<![\w.])check\(' minus the definition: combat_codex_test has 44 calls, threat_sites_test 6
- Runner verdict: scripts/lib/godot-test-runner.mjs `judge` fails on `errorLine = /^(SCRIPT ERROR|ERROR|FAIL)\b/m` or a missing verdict line; scripts/sketch-fast.mjs:1179-1185 runs every batch row through judge; tools/test_batch_driver.gd ends with finish(70) when script.reload() fails
- Godot 4.7.2 scratch probes, HOME set to a scratch folder, project copied with git archive into the scratchpad's g47proj folder: p1 (self passed directly), p2 (plain double through an untyped helper), p3 (self through an untyped helper) and p4 (Recorder extends T, running source_scan_case). Outputs are in the scratchpad's g47out folder; the judge script is the scratchpad's g47judge.mjs

**Parts.**
- **Type the reporter in source_scan.gd.** In sketches/core-loop/tests/support/source_scan.gd, add `const T := preload("res://tests/support/t.gd")` under `extends RefCounted`. Change `t` to `t: T` in all 7 static functions: matching, captures, sources, text, search, _compile and _walk. Change `class Recorder:` to `class Recorder extends T:` and keep its `failed` array and its silent `check` override exactly as they are. Leave `write` untouched; it takes no reporter.
- **threat_sites_test onto a T.** In sketches/core-loop/tests/threat_sites_test.gd:
- add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("threat_sites_test")`;
- replace `self` with `_t` in the 5 SourceScan calls (lines 147, 157, 167, 177, 181);
- replace the 6 bare `check(` calls with `_t.check(`;
- delete `func check` (lines 112-115) and `var _failures`;
- in _physics_process, replace the hand-built verdict print and `quit(0 if _failures == 0 else 1)` with `quit(_t.verdict())`, keeping `_game.free()` before it.
The per-check lines print in the same `[label] detail -> PASS/FAIL` format. The verdict line gains a `(N checks)` suffix, which hasVerdictLine still matches.
- **combat_codex_test onto a T.** In sketches/core-loop/tests/combat_codex_test.gd:
- add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("combat_codex_test")`;
- change `PilotBlocks.ids(self, ...)` (line 481) to `PilotBlocks.ids(_t, ...)`;
- replace the 44 bare `check(` calls with `_t.check(`;
- delete `func check` (lines 59-62) and `var _failures` (line 41);
- in `_finish()`, replace `var ok := _failures == 0` / print / `quit(0 if ok else 1)` with `_game.free()` then `quit(_t.verdict())`;
- keep the `_last_case_ran` check, which becomes `_t.check("ran to the end", false, ...)`.
Leave the file's comments alone: a later comment unit owns them, and rule 5 forbids adding any. Without this part, the typed reader turns this test red: PilotBlocks forwards `self` untyped, and the runtime type error prints SCRIPT ERROR.
- **code_citations_case drops Probe.** In sketches/core-loop/tests/unit/code_citations_case.gd, delete `class Probe` (lines 38-44). In `_check_read_failures`, use `SourceScan.Recorder.new()`. The three checks become `body.is_empty() and rec.failed.size() == 1`, `none.is_empty() and not rec.failed.is_empty()` and `hits.is_empty() and rec.failed.size() == 1`, with details built from `rec.failed.size()`. Labels and pass conditions stay the same, so no test is weakened. This part is required: `var probe := Probe.new()` is statically typed, so after the change it is a parse error that makes unit_suite_test fail the case on load.
- **Guard that the typing stays.** Add one check to sketches/core-loop/tests/unit/source_scan_case.gd: `SourceScan.search(t, SourceScan.text(t, "res://tests/support/source_scan.gd"), "(?m)^static func \\w+\\(t[,)]")` is empty, with a label such as "every reader call types its reporter". This makes a revert to an untyped `t` red. It is small and reads through the shared reader, so lint rule L19 is satisfied.
- **Prove a planted wrong reporter fails (not committed).** On the branch, plant and then revert, saving the output under artifacts/local/:
(a) in shot_bits_test, change one `SourceScan.text(_t, ...)` to `SourceScan.text(self, ...)` and run it. Expected: `SCRIPT ERROR: Parse Error: Invalid argument for "text()" function: argument 1 should be "res://tests/support/t.gd"`, with no verdict line.
(b) in any unit case, call a helper `func _x(t)` with a fresh `RefCounted.new()`, then run unit_suite_test. Expected: `SCRIPT ERROR: Invalid type in function ...`, and the runner judges it red.
(c) on base, the same plants are green. The scratch runs already showed this: the original reader gave ok true for all three plants, and the typed reader gave ok false.
- **Leave tests/support/pilot_blocks.gd untyped.** Leave it. Its only reporter-forwarding route already ends in the typed SourceScan, so a wrong reporter there fails at runtime on every green run. Typing it too would only move that error to parse time.

**Left, with reasons.**
- tests/support/pilot_blocks.gd: no type needed. The typed SourceScan already fails a wrong reporter forwarded through it.
- The 5 other `Recorder` classes (craft_materials_pin_test, crush_order_repeat_test, damage_numbers_test, warden_hook_test, warden_reactor_test): they never reach SourceScan, and LEAD-305 closed them.
- warden_reach_ins_case.gd and the other C22-owned cases that use SourceScan.Recorder: no edit, because Recorder keeps `failed` and `check`.
- The `write` helper in source_scan.gd: it takes no reporter.
- Comments in threat_sites_test and combat_codex_test: they belong to a later comment-strip unit; do not touch them.
- The string fixtures in scripts/sketch-fast.test.mjs: they are text and never run.
- A lint rule scanning for `SourceScan.<call>(self` (the lead's other option): typing covers every route, including untyped helpers and doubles, which such a scan would miss.

**Done looks like.** - source_scan.gd types `t: T` on all 7 reader functions, and Recorder extends T.
- No SourceScan caller passes `self` or a non-T double: threat_sites_test and combat_codex_test report through `_t`, and code_citations_case uses SourceScan.Recorder with Probe deleted.
- source_scan_case pins the typing.
- A planted `self` reporter and a planted untyped double each turn a green test red (a parse error, or a SCRIPT ERROR line judged red), and both are green on base; the evidence is under artifacts/local/.
- Every focused test passes, and so do `npm run sketch:lint` and one plain `npm run sketch:fast -- --base origin/entropy/gate`.

**Focused tests.**
- sketches/core-loop/tests/unit_suite_test.gd (runs source_scan_case, code_citations_case and all 7 Recorder cases)
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/combat_codex_test.gd
- sketches/core-loop/tests/spine_event_kinds_test.gd
- sketches/core-loop/tests/shot_bits_test.gd
- sketches/core-loop/tests/achievement_fill_test.gd
- sketches/core-loop/tests/ui_achievements_page_test.gd
- sketches/core-loop/tests/w50_player_systems_test.gd
- npm run sketch:lint
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; the change to source_scan.gd picks every test that loads it, about 80, so expect a long run)

**Risks.**
- Changing tests/support/source_scan.gd makes sketch-fast pick every test that loads it, directly or through another test (unit G41), about 80 files. The one plain sketch:fast call will be long, and it may surface an old red in an unrelated scanner test, which must be rerun alone and checked on base.
- A Recorder now inherits T's `checks`/`failures`/`suite`, and those stay 0 because its override does not count. Nothing reads them today; code_citations must use `rec.failed`, not `failures`.
- combat_codex_test and threat_sites_test print the T verdict line, `name: PASS (N checks)`, instead of `name: PASS`. hasVerdictLine and judge accept it; no log scraper was found that pins the old wording.
- threat_sites_test audits Telegraph creation sites in src/combat/enemy.gd and chaser.gd, which C22 edits. C22's dead probes (drop_attack, cancel_attack) are in consumable_runtime.gd and flail.gd, not in that audit, so no file overlap is expected. If C22 lands first, G47 only needs a plain merge.
- A typed `t: T` turns a statically typed wrong reporter into a load-time parse error. In unit_suite_test that shows up as 'case loads X: no loadable script'. That is red, as intended, but it is less specific than a check label.

**Not settled.**
- I did not run the full real project with the typed reader. It was proved on a scratch project holding only t.gd, source_scan.gd, source_scan_case.gd and planted tests. Every other caller's reporter was settled by reading: all are `T.new` results, or unit-case `t` from unit_suite_test.
- Whether Godot 4.7.2 warns about Recorder overriding `check` with the parameter named `_detail` (T names it `detail`). The scratch run printed no warning, but it used the scratch project's default warning settings. The real project.godot sets no GDScript warning keys either.
- Whether a reflection check (get_script_method_list on source_scan.gd) could replace the regex self-scan as the guard. I did not test it; the regex is settled and small.
- Overlap with the other round-58 candidates: none at file level. T29 and T30 cover top-level tests starting with b and r; this plan touches threat_sites_test and combat_codex_test plus unit and support files. C24, G48, G49, G50 and D13 do not touch these files. In-flight T25 and C22 own none of the five files. No ordering is needed; landing before a later comment-strip unit for tests starting with c or t avoids a merge on combat_codex_test and threat_sites_test.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Small miscount. `git grep -h -o -P 'SourceScan\.\w+\(\s*[^,)]+' 0367db836 -- '*.gd'` finds 104 calls that pass `_t`, not 103. The other first arguments match the scout's tally: t 231, rec 17, self 5, probe 3, scan 1, plus `write` paths. The extra `_t` is still a T, so the plan does not change.
- Small wording point. Part 2 says to keep `_game.free()` before `quit(_t.verdict())`. Today both tests print the verdict line first and free the game after. Either order passes `judge`. To keep the old output order, the writer can store the verdict code, free the game, then quit with the code. This is optional and does not block.

**Overlap with the unit in flight.**
- T25 owns scripts/ci/selection-mutation.test.mjs. Its folder-guard list pins tests/threat_sites_test.gd at line 205. After G47, threat_sites_test still names source_scan.gd and still calls `.sources(`, and sketch-fast.mjs:93 FOLDER_SCAN only looks for those two things. So it stays a folder guard and nobody needs to edit that T25 file. G47 must not touch it.
- C22 owns enemy.gd, chaser.gd, dispatcher.gd, foreman.gd, prop_crew.gd, ballast_heavy.gd and swarm_remnant.gd, and threat_sites_test audits Telegraph creation sites in all of them. C22's renames do not match threat_sites_test's CREATION pattern or its FACTORIES list (`_end_attack`, `_clear_telegraph`, `_knocked_speed`, `_on_player_hit`, the cancel_attack probes). Neither threat_sites_test nor combat_codex_test uses any C22 name; a git grep for those names over all five G47 files found only one plant string in code_citations_case:69 (`_on_slammed`), which C22 leaves alone. So the two units share no file. C22 also owns three unit cases that call SourceScan: warden_reach_ins_case, world_reach_ins_case and combat_helper_owners_case. They pass `t` or a `SourceScan.Recorder`, and both still work once Recorder extends T. Either unit can land first. If C22 lands first, run the reporter tally again before pushing (see the brief additions).
- None of the round-58 candidates touches these files. T29 and T30 cover top-level tests starting with b and r, and none of G47's five files starts with either letter. C24 (LEAD-167) changes grapple_mutations, MicroMutations and WeaponDriver. D13 (LEAD-357) changes design pages. G48 and G49 change scripts/ and the lint. G50 changes widget files under src. A later comment-strip unit for tests starting with c or t would touch combat_codex_test and threat_sites_test, so G47 should land before it.

**The plan the check recommends.** The scout's plan is the smallest one that works. Typing `t: T` on the 7 reader functions costs no extra code. Making Recorder extend T keeps every `rec.failed` read working. The three callers that pass something other than a T are all handled: threat_sites_test and combat_codex_test move onto `_t`, which removes their own `check` method and `_failures` counter, and code_citations_case switches to SourceScan.Recorder and deletes `Probe`. Overall the change removes more lines than it adds.

I checked the alternatives and none leaves less code:
- A guard function would add code.
- A lint scan for `SourceScan.x(self` would miss PilotBlocks and untyped doubles.
- Keeping `Probe` as `class Probe extends T` leaves 7 more lines than switching to Recorder.
- In combat_codex_test, building a T only for the PilotBlocks call would split the failure count across two objects or drop the T's failures, which weakens the test. Moving the whole test onto `_t` is better.

The self-scan guard added to source_scan_case is optional but small. Without it, nothing fails if someone later removes the types again. Keep it.

Leave pilot_blocks.gd and resource_digest.gd untyped:
- pilot_blocks only passes the reporter on to the typed SourceScan.
- resource_digest calls `t.check` on every run, so a wrong reporter there already fails on a green run.

**What the brief must carry.**
- Add tests/every_script_compiles_test.gd to the focused tests. It compiles every script under res://src, res://tools and res://tests. A wrong reporter whose type is fixed at compile time (`self` in a SceneTree, or `var probe := Probe.new()`) then becomes a parse error that this test reports by path. It is the safety net for any SourceScan caller that the plain sketch:fast call does not pick.
- Before the first commit, and again after any C22 merge, run the reporter tally again. Command: `git grep -h -o -P 'SourceScan\.\w+\(\s*[^,)]+' HEAD -- '*.gd'`. Expected at 0367db836: t 231, _t 104, rec 17, self 5, probe 3, scan 1, plus `write` paths. Also run `git grep -n -P '\b[A-Z]\w*\.\w+\(\s*self\s*[,)]' -- sketches/core-loop/tests sketches/core-loop/tools`. At 0367db836, the only calls in that output that reach SourceScan are `PilotBlocks.ids(self` in combat_codex_test and the five `SourceScan.*(self` calls in threat_sites_test. No other alias that receives `self` (Probe, Cap, Capture, DamRig, IsleRig, PilotMask, WarningGap, DevSession, Fight, Timed, Driver, BotKite, BotLoops, AttackBudget) loads source_scan.gd.
- Do not touch scripts/ci/selection-mutation.test.mjs, scripts/sketch-fast.mjs or tests/tree_bot_test.gd; T25 owns them. Do not touch warden_reach_ins_case, world_reach_ins_case, combat_helper_owners_case or any test that calls `_knocked_speed` or `_on_player_hit`; C22 owns them. threat_sites_test must stay a folder guard: keep its `SourceScan` preload and its `.sources(` call.
- scripts/sketch-lint.baseline.json allows combat_codex_test one L15 site (a hard-coded 60 Hz literal). The edit must not add another `1.0 / 60` or `* 60.0`.
- combat_codex_test already reads other objects' private `_t` field (`cutter._t`, `kite._t`, `flap._t`, `boom._t` at lines 220, 295, 399 and 421). Adding a member named `_t` to the test compiles fine. Do not rename those enemy fields, because they belong to C22's or another unit's files.
- Keep the verdict name equal to the file stem: `T.new("threat_sites_test")` and `T.new("combat_codex_test")`. That way `hasVerdictLine` in scripts/lib/godot-test-runner.mjs (`^([\w.-]+): (PASS|FAIL)\b`) still matches the test. No other file pins the old verdict text: `git grep -n -P '(threat_sites|combat_codex)_test: '` matches only the two print lines being removed.
- In code_citations_case, keep the three labels exactly as they are. The conditions become `rec.failed.size() == 1`, `not rec.failed.is_empty()` and `rec.failed.size() == 1`. A Recorder inherits T's `failures` counter, but that counter stays 0 because Recorder's own `check` does not count, so do not read `failures` or `checks` on a Recorder.
- Name in the pull request text the tests that turn red if this change is half done: unit_suite_test fails code_citations_case at load (`case loads code_citations_case.gd`), combat_codex_test fails at runtime through PilotBlocks, threat_sites_test fails to parse, and every_script_compiles_test reports both parse errors.
