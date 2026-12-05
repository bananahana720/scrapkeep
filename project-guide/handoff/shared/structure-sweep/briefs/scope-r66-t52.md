# Scope of unit T52, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T52: balance_report names a test that exists, and outfit_art_test drops its branches that can never run

**Why.** Both leads hold at tip 4e08355ba. LEAD-398: commit 7c0017f8f (F6, 4 Oct 2026) deleted tests/build_power_curve_test.gd and its QUARANTINE row. Nothing replaced it: its commit message names no successor, and no file at the tip has a skipper/absurd BUILDS table. `load(CURVE_TEST)` in balance_report.gd `_heft_band` therefore returns null. `_heft` then returns 1.0 for both builds, so every stage's band is 1.00 to 1.00. Two outputs are wrong as a result. `_stage_section` prints "Heft band at exit, from the power-curve table: 1.00 to 1.00". `_flag_heft` flags every stage exit with heft above 1.0, because run_log.gd line 426 writes `heft_at_exit = run.heft()`, so every grown run is flagged. Since 4 Oct the flags section has been false positives, and loading the missing path prints a load error on every run. LEAD-395: `MOUNT_PATCHED` is a constant `true`. The `else` branch at outfit_art_test.gd 65-66 and the `if not MOUNT_PATCHED` block at 94-96 can never run. The patch they waited for is already in src/presentation/hero_assets.gd (the `bone_of` lookup at lines 1480-1484). It is a small unit for one writer that touches 2 to 3 files and shares none with the in-flight units or the other round-66 candidates.

**Files it would change.**
- sketches/core-loop/tools/balance_report.gd
- sketches/core-loop/tests/outfit_art_test.gd
- sketches/core-loop/tools/blender/outfits/README.md

**Searches it ran.**
- git -C probe log --oneline --diff-filter=DR 4e08355ba -- sketches/core-loop/tests/build_power_curve_test.gd -> 1 commit: 7c0017f8f 'refactor(warden): F6 retire lessons...'. Its body says 'build_power_curve deleted with its QUARANTINE row' and names no replacement.
- git -C probe log --oneline -S build_power_curve_test 4e08355ba -- sketches/core-loop/tests -> 5 commits (0fada0a53, 92580e2ac, 7c0017f8f, e95ab019f, 3b1df7bf5). None of them adds a successor.
- git grep -n -P 'build_power_curve|CURVE_TEST' 4e08355ba -> code hits 2, both in tools/balance_report.gd (line 12 const, line 716 load in _heft_band). Live doc hits 4: DEMO-SPEC.md 166, design-v3/TESTING.md 62, 94 and 206. The rest are records: docs/decisions.tsv 3, lane-ledger.tsv 37, pool.tsv 1.
- git grep -n -P '"absurd"|const BUILDS\b' 4e08355ba -- sketches -> 3 hits (shot_bits_test BUILDS := 10000, stat_cache_test BUILDS := 1000, balance_report HIGH_BUILD). None is a heft table the tool could point at.
- git grep -n -P 'balance_report|power-curve|power curve|HEFT_PER_MASS|HEFT_PER_PART|_heft_band|LOW_BUILD|HIGH_BUILD' 4e08355ba -> two tests read the tool. tests/stage_beats_test.gd 277 runs it as a subprocess and checks exit 0 plus stage-beats lines only. tests/balance_report_old_record_test.gd preloads it and calls only _join and _delivered_damage_section. No file under scripts/ runs it, and no test reads 'Heft band', _heft_band, LOW_BUILD or HIGH_BUILD.
- git grep -n -P 'RunState|StageDefs|StageBeats' 4e08355ba -- sketches/core-loop/tools/balance_report.gd -> RunState appears only at the preload (line 3) and in _heft (line 735).
- git grep -c -P '"band": Vector2\(-|Vector2\([^)]*,\s*-' 4e08355ba -- tools/balance_report.gd -> 0. No TARGETS row has a negative upper bound, so the `if limits.y < 0.0` branch in _targets (lines 249-250) never runs.
- git grep -n -P 'heft_at_exit' 4e08355ba -- sketches/core-loop/src sketches/core-loop/tools -> run_log.gd 212 (null default) and 426 (run.heft()). The report reads it at 234, 326-327 and 668-672.
- git show 4e08355ba:scripts/ci/dated-records.json -> DESIGN-NOTES.md is in 'log'. design-v3/TESTING.md, DEMO-SPEC.md and tools/blender/outfits/README.md are not listed. git grep for DEMO-SPEC.md or TESTING.md under scripts -> 0, so no checker reads either page.
- git grep -n -P 'MOUNT_PATCHED' 4e08355ba -> outfit_art_test.gd 14, 63, 94 (and the print at 95); outfits/README.md 35, 43; mount-port.patch 62-63.
- git grep -n -P 'mount-port|mount_port' plus git grep -n -P '\.patch\b' 4e08355ba -- scripts sketches/core-loop/tools sketches/core-loop/tests *.json *.mjs *.gd *.py *.sh -> the only reader of mount-port.patch is outfits/README.md (lines 35, 39, 43). No program, test or CI step reads or applies it. Every other .patch hit is unrelated (worktree-sandbox item.patch, call.patch.rogue_* ids, halfpipes.py m.patch).
- git show 4e08355ba:sketches/core-loop/src/presentation/hero_assets.gd | grep -n bone_of -> lines 1480-1484 hold the patch's bone_of lookup, so the patch is already applied.

**Parts.**
- **LEAD-398: drop the dead power-curve step from tools/balance_report.gd.** Delete `const RunState := preload(...)` (line 3; its only other use is in _heft) and the consts CURVE_TEST, LOW_BUILD and HIGH_BUILD (lines 12-14). In `_build`, delete `var band := _heft_band()` and `_flag_heft(runs, band)`, and change the two calls to `_targets(runs)` and `_stage_section(runs, stage)`. In `_targets`, drop the `band` parameter and the branch `if limits.y < 0.0: limits.y = (band.get(...)).y`, which no row reaches. In `_stage_section`, drop the `band` parameter and `var limits`, and replace the line 'Heft band at exit, from the power-curve table: %.2f to %.2f. Bands read min / median / max.' with 'Bands read min / median / max.'. Delete `_flag_heft`, `_heft_band` and `_heft` whole. The writer weighed two fixes: (a) copy the deleted test's skipper and absurd rows (mass 60 with 3 parts, mass 700 with 17 parts) into the tool, or (b) drop the step. Take (b), because it leaves about 40 fewer lines and no stale data. The old band formula ignores the armour rule (parts add no heft under armour_mode, CONTRACTS.md) and panels, so (a) would bring back numbers that are wrong. Heft stays covered: the per-stage table keeps its 'Heft at exit' column, and TARGETS keeps the two exit-heft bands (skipper 2.5 to 3.5, completionist at or under 9.07). The only things that change are the report's false-positive heft flags and the 1.00-to-1.00 line, which have been wrong since 4 Oct. No test pins either, and the player sees nothing. The brief must name these deletions explicitly (writer rule 4).
- **LEAD-398: the doc cites.** Leave design-v3/TESTING.md as it is. All three cites (62, 94, 206) sit inside dated measurement sections ('Shipping flags forced on' on 2026-10-01, 'After wave A1' and 'After unit Z3' on 2 Oct), and the test existed at each of those dates. Rewriting them would falsify the measurements. Leave DEMO-SPEC.md 166 and 181 too: the page opens with 'Historical / Superseded spec (26 Sep 2026) ... Kept as historical baseline', and that bullet records what the 26 Sep spec asked for. DESIGN-NOTES.md 401 also says the heft band reads the power-curve test's BUILDS table, but that page is on the dated-records 'log' list and must not be edited. The PR text says the doc half of the lead closes as 'records, true at their date'. If the Gate still wants DEMO-SPEC touched, the smallest edit is to strike the line 166 bullet, but I recommend against rewriting a superseded spec.
- **LEAD-395: outfit_art_test.gd drops MOUNT_PATCHED.** Delete `const MOUNT_PATCHED := true` (line 14). In `_item`, replace the if/else at 63-66 with its live arm alone: `_t.eq("%s mounts on bones" % id, bones, spec.bones)`. In `_hood_clips`, delete the block `if not MOUNT_PATCHED: print(...); return` (94-96). The weaker `mounts on head or Deck` check and the 'needs the port note' print go. Every check that runs today keeps its label and its strength, so no test is weakened and the check count stays the same.
- **LEAD-395: README follow-through and the patch file.** In sketches/core-loop/tools/blender/outfits/README.md line 35, change '`Cosmetics` un-hiding + `MOUNT_PATCHED := true`' to '`Cosmetics` un-hiding', because the constant no longer exists. Leave line 43 alone: it describes what the patch file does, and that file stays. Do not delete tools/blender/outfits/mount-port.patch. Its only reader is this README (lines 35, 39 and 43), no program or CI step applies it, its hero_assets.gd half is already in the code, and its outfit_art_test.gd half no longer applies. List it in the report as a delete candidate for Andrew's go-ahead. If he approves, the README's step 1 needs the same edit in that delete commit.

**Left, with reasons.**
- design-v3/TESTING.md lines 62, 94 and 206: dated measurement records of a test that existed on those dates
- DEMO-SPEC.md lines 166 and 181: the page is marked a historical, superseded spec
- DESIGN-NOTES.md line 401: on the dated-records 'log' list, so it must not be edited
- tools/blender/outfits/mount-port.patch: no reader except its own README. A delete candidate only, because a file delete needs Andrew's go-ahead
- outfits/README.md line 43: true of the patch file, which stays
- docs/decisions.tsv and tools/coordinator/lane-ledger.tsv rows naming build_power_curve_test: historical records

**Done looks like.** balance_report.gd no longer names or loads a missing file: `git grep -n -P 'CURVE_TEST|build_power_curve|_heft_band|_flag_heft|LOW_BUILD|HIGH_BUILD|RunState' -- sketches/core-loop/tools/balance_report.gd` prints nothing. The report keeps the TARGETS table, including both exit-heft bands, and the per-stage 'Heft at exit' column. outfit_art_test.gd has no MOUNT_PATCHED, and `git grep -n MOUNT_PATCHED -- sketches/core-loop/tests sketches/core-loop/src` prints nothing. outfit_art_test passes with the same check labels, balance_report_old_record_test and stage_beats_test pass, and README line 35 no longer names the constant. The PR text records mount-port.patch as a delete candidate, and says why TESTING.md, DEMO-SPEC.md and DESIGN-NOTES.md were left as records.

**Focused tests.**
- sketches/core-loop/tests/outfit_art_test.gd
- sketches/core-loop/tests/balance_report_old_record_test.gd
- sketches/core-loop/tests/stage_beats_test.gd (runs balance_report.gd end to end as a subprocess; about 18 s in timings)
- one plain `npm run sketch:fast -- --base origin/entropy/gate` (it picks all three, because they name the changed files, plus the source_scan tests for a tools/ change)
- npm run sketch:lint
- npm run check:docs and npm run check:project (the README edit)

**Risks.**
- Dropping _flag_heft changes the report's Flags section and its exit code path: a report whose only flags were heft flags now lists fewer flags. That is tool output, not gameplay, and no test pins it, but the brief must name the deletion so writer rule 4 (delete only what you replaced) does not block the writer.
- stage_beats_test runs balance_report.gd as a headless subprocess. A parse error from a missed `band` argument would show only as 'exit 1', so the writer should read the subprocess error or run the tool once directly on the fixture if that check goes red.
- Not run: I did not confirm in Godot that load() of the missing path prints an error to the tool's output. The null return and the 1.0 fallback follow from the code; the printed error is inferred.

**Not settled.**
- Whether the Gate wants the lead's 'fix both pages' to close as 'left as dated records' (my recommendation) or wants DEMO-SPEC line 166's bullet struck despite the superseded-spec banner.
- No file overlap: T52 owns tools/balance_report.gd, tests/outfit_art_test.gd and tools/blender/outfits/README.md. None is owned by T47 (the we and wo tests), T49 (park_r to park_z), G61 (tree_bot tests and sketch-nightly) or the other round-66 candidates (w1/w4/w5 tests for T50; park_h to park_p, trees, table_invariants, test_batch_reset and boss.gd for T51; PILOT-CLIPS for D20; MOTION-SPEC and CUSTOMIZE for D21; sketch-fast for G63; the audio gate for G64; _reenter_space and Rogue.MODELS for C31). The order does not matter. One caveat: if T50 or T51 later run the comment rule over outfit_art_test, land T52 first. T52 deletes no comment lines itself.
- Whether Andrew wants mount-port.patch kept as outfit asset history or deleted (go-ahead needed). If deleted, README steps 1 and 43 need rewording in the same commit.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Risk 1 says dropping _flag_heft changes the report's 'exit code path'. It does not. `_initialize` ends with `quit(0 if ok else 1)`, and `ok` is `_build()`'s return value, which is false only when no bots.ndjson rows exist. The number of flags never sets the exit code, so stage_beats_test's 'balance_report exited 0 on the fixture' check cannot change because heft flags go away. Its fixture also has `"stages": []`, so _flag_heft never ran on it.
- Minor: the scope says tools-tests.md is not a concern, but it never says that project-guide/handoff/shared/structure-sweep/tools-tests.md line 22 records balance_report.gd at 755 lines. That page is on the dated-records 'frozen' list, so the line count goes stale by design and must not be updated. No checker reads it.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The plan stands as written. I found no plan that leaves less code. Option (b), dropping the curve step, removes the RunState preload, CURVE_TEST, LOW_BUILD, HIGH_BUILD, _heft_band, _heft, _flag_heft, the `band` parameters and the branch in _targets that no row reaches, and it adds nothing. After the change, StageDefs is still used by the stage loop and _stage_section, so its preload stays. The writer could also inline `t[\"band\"]` in _targets, but that is optional. One optional doc trim: README line 43 still says that without the patch, outfit_art_test 'passes 23 and reports the two gaps'. That fallback mode no longer exists once MOUNT_PATCHED goes. The writer may either keep line 43 as a description of the patch file, which is still true of the patch, or cut that one sentence. I recommend keeping it, because it sits under the 'Shipped status ... kept below for outfit asset context' banner. File overlap: T52's three files (tools/balance_report.gd, tests/outfit_art_test.gd and tools/blender/outfits/README.md) are not owned by T47, T49 or G61, or by T50 (w1/w4/w5 tests), T51 (park_h to park_p, the trees tests, table_invariants, test_batch_reset, boss.gd), D20 (PILOT-CLIPS), D21 (MOTION-SPEC, CUSTOMIZE), G63 (sketch-fast), G64 (the audio gate) or C31 (rogue/_reenter_space). outfit_art_test.gd has no comment lines today, so T50 and T51 cannot collide with it. Landing order does not matter.

**What the brief must carry.**
- Name every deletion explicitly so writer rule 4 is satisfied. In tools/balance_report.gd: `const RunState := preload(...)` (line 3; I confirmed only 2 RunState hits in the file, lines 3 and 735), CURVE_TEST, LOW_BUILD and HIGH_BUILD (lines 12-14), `var band := _heft_band()` and `_flag_heft(runs, band)` in _build, the `band` parameter of _targets and _stage_section, the `if limits.y < 0.0` branch in _targets (no TARGETS row has a negative upper bound), `var limits` in _stage_section, and the functions _flag_heft, _heft_band and _heft. The line 296 text becomes 'Bands read min / median / max.'.
- Keep the StageDefs and StageBeats preloads. Both are still used after the change.
- Say that the report's exit code does not depend on its flags (`quit(0 if ok else 1)` with `ok` from _build), so removing the heft flags cannot turn stage_beats_test red. If stage_beats_test does go red, it is a parse error from a missed `band` argument. Read the captured subprocess output, or run the tool once directly on a fixture.
- Do not edit project-guide/handoff/shared/structure-sweep/tools-tests.md (dated-records 'frozen', it records 755 lines), sketches/core-loop/DESIGN-NOTES.md line 401 (dated-records 'log'), design-v3/TESTING.md lines 62, 94 and 206 (dated measurement sections from 1 and 2 Oct 2026), or DEMO-SPEC.md lines 166 and 181 (the page carries a 'Historical / Superseded spec (26 Sep 2026)' banner).
- The writer does not edit project-guide/handoff/shared/structure-sweep/pool.tsv to close LEAD-395 and LEAD-398. The Gate writes the canonical records when it stacks the unit.
- outfit_art_test.gd: keep `_t.eq("%s mounts on bones" % id, bones, spec.bones)` exactly as it is, and keep `_t.eq("every hood track resolves after the mount", ...)` as the next line after the resolve loop. The labels and the check count stay the same. Add no comment lines.
- mount-port.patch: its only reader is outfits/README.md (lines 35 and 39; line 43 describes it). No script, test or CI step applies it, and its hero_assets.gd half is already in the code at lines 1480-1484 (bone_of) and 1532 (track_set_path). Report it as a delete candidate for Andrew's go-ahead with its recovery SHA, and do not delete it.
- Focused checks: outfit_art_test, balance_report_old_record_test (it calls only _join, new() and _delivered_damage_section) and stage_beats_test, all in one plain `npm run sketch:fast -- --base origin/entropy/gate` run. Then run `npm run sketch:lint`, `npm run check:docs` and `npm run check:project`. Run every command in the foreground to completion.
