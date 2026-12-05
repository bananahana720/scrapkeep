# Scope of unit T57, round 69

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T57: the next 28 tests with a bool-first `_check` use `T.check` and keep their labels (TT-07 slice), plus LEAD-418

**Why.** The 28 files named in TT-07 are confirmed at tip b483ae7ed: the 27 files with a bool-first helper from asset_capture to enemy_hooker, plus boss_pickup_asset. Together they hold exactly 880 + 15 = 895 call sites, which matches the pool row, so the row's "28 files" includes boss_pickup. Each file has its own copy of the failure counter and verdict line that `tests/support/t.gd` already provides. T53 (merge 05b596547) did the same job for 35 files and 1,012 calls in one session.

One file has to come out of this slice: dress_spl_assets_test. Its `_check` prints only failures, and a scratch run of the base with every check printed came to 15,241,995 checks:
- 15,050,151 are "one rigid weight per vertex"
- 136,528 are distinct "clearance" labels
- 10,808 are "rigid skin retained"
- 9,883 are "no animation root motion"

A direct move to `T.check` would print a 587 MB log. That is the LEAD-418 problem made 4,000 times larger, so the file first needs its own fold-first unit.

LEAD-418 is cheap and belongs here: scrap_pickup_asset prints 3,280 of its 5,895 checks from one per-vertex loop.

No file overlaps a round-68 unit in flight. T56's 39 tests (the companion_body, drop, persist and restart tests among them) do not include companion_model or companion_escape. No lint baseline edit is needed, so there is no conflict with C34.

**Files it would change.**
- sketches/core-loop/tests/asset_capture_test.gd
- sketches/core-loop/tests/asset_registry_test.gd
- sketches/core-loop/tests/boss_pickup_asset_test.gd
- sketches/core-loop/tests/clutter_kit_asset_test.gd
- sketches/core-loop/tests/companion_model_test.gd
- sketches/core-loop/tests/contraptions_materials_test.gd
- sketches/core-loop/tests/dam_asset_test.gd
- sketches/core-loop/tests/device_props_asset_test.gd
- sketches/core-loop/tests/dress_bri_assets_test.gd
- sketches/core-loop/tests/dress_coverage_test.gd
- sketches/core-loop/tests/dress_cua_assets_test.gd
- sketches/core-loop/tests/dress_material_test.gd
- sketches/core-loop/tests/dress_wog_test.gd
- sketches/core-loop/tests/dress_wog_fallback_test.gd
- sketches/core-loop/tests/dress_mdm_assets_test.gd
- sketches/core-loop/tests/dress_mds_assets_test.gd
- sketches/core-loop/tests/dress_mhd_assets_test.gd
- sketches/core-loop/tests/dress_mhi_assets_test.gd
- sketches/core-loop/tests/dress_mhl_assets_test.gd
- sketches/core-loop/tests/dress_mhp_assets_test.gd
- sketches/core-loop/tests/dress_mhs_assets_test.gd
- sketches/core-loop/tests/dress_mwb_assets_test.gd
- sketches/core-loop/tests/enemy_bola_thrower_asset_test.gd
- sketches/core-loop/tests/enemy_boom_tender_asset_test.gd
- sketches/core-loop/tests/enemy_catch_trap_asset_test.gd
- sketches/core-loop/tests/enemy_chaser_asset_test.gd
- sketches/core-loop/tests/enemy_deflector_asset_test.gd
- sketches/core-loop/tests/enemy_gyro_jammer_asset_test.gd
- sketches/core-loop/tests/enemy_hooker_asset_test.gd
- sketches/core-loop/tests/scrap_pickup_asset_test.gd
- sketches/core-loop/tools/blender/dig_stone/verify.py

**Searches it ran.**
- git grep -n -P '^func _?\w*(check|require|expect)\w*\(\s*\w+\s*:\s*bool' b483ae7ed -- 'sketches/core-loop/tests/*.gd': 31 hits. Up to enemy_hooker these are the 28 helpers (asset_capture, asset_registry, boss_pickup_asset, clutter_kit_asset, companion_model, contraptions_materials, dam_asset, device_props_asset, dress_bri/cua/mdm/mds/mhd/mhi/mhl/mhp/mhs/mwb/spl, the dress_coverage and dress_material `_require` pair, and the seven enemy_* asset tests from bola_thrower to hooker). The other three are not checks: companion_escape's `_check_hits` and `_check_kill`, and shop_hook_stock's `_check(deep)`, which is past the range.
- Call count (perl over a scratch copy, lookbehind (?<![\w.]), definition line excluded): 880 calls in the 27 helper files plus 15 in boss_pickup = 895, which matches the pool row. Per file: asset_capture 61, asset_registry 26, boss_pickup 15, clutter_kit 23, companion_model 25, contraptions 13, dam 11, device_props 48, dress_bri 36, dress_coverage 19, dress_cua 57, dress_material 27, dress_mdm 47, dress_mds 28, dress_mhd 34, dress_mhi 34, dress_mhl 57, dress_mhp 27, dress_mhs 38, dress_mwb 25, dress_spl 35 (left out), bola 33, boom 16, catch_trap 39, chaser 21, deflector 31, gyro 38, hooker 31. The subclasses: dress_wog_test 27 and dress_wog_fallback_test 9. Every call has exactly 2 top-level arguments; about 90 calls span several lines; no file passes the helper as a Callable.
- git grep -l -P 'dress_wog|extends "res://tests/dress' b483ae7ed -- sketches/core-loop/tests/: dress_wog_test.gd extends dress_material_test.gd, and dress_wog_fallback_test.gd extends dress_wog_test.gd. Both call `_require` and read `failures.is_empty()`.
- Counter reads outside the helpers and verdicts (perl over the files): asset_registry:131 `if failures > 0`, dress_bri:292 `failures.is_empty()`, dress_mhd:82 and :118 `if failures > 0`, dress_cua:312 the `CUA checks: %d; failures: %d` print, dress_mwb:29 the `failure_reasons` loop that prints `MWB_FAILURE`.
- git grep -n -P 'BRI violation|SPL violation|MWB_FAILURE|CUA checks|material assertion|coverage assertion|companion_model_test: FAIL' b483ae7ed -- .: no reader outside the tests themselves. tools/blender/cosmetics/HANDOFF.md:10 quotes `CUA checks: 543` as a historical run, so it stays.
- git grep -n -P '\] -> (PASS|FAIL)' b483ae7ed -- '*.py' '*.mjs' '*.js' '*.sh': the only reader of these tests' one-space form is sketches/core-loop/tools/blender/dig_stone/verify.py, lines 78 and 83 (`[bed_floor GLB exists] -> FAIL` and `[cut_face_long landform budget ...] -> FAIL`). The gate, sketch-fast and sketch-smoke test fixtures are unrelated.
- scripts/lib/godot-test-runner.mjs hasVerdictLine: the verdict line must be named after the test file's basename, or the runner reports a missing verdict. The dress_wog subclasses therefore need their own suite name.
- git grep -n -P '_t\.suite\s*=|T\.new\((?!")' -- tests: the precedent is char_bot_test, whose `_initialize` sets `_t = T.new(get_script().resource_path.get_file().get_basename())` and which has subclasses.
- scripts/sketch-lint.baseline.json, grep for the slice files: dam_asset, device_props, catch_trap, gyro_jammer and scrap_pickup appear only under L19, and dress_coverage only under L24. Both rules are about reading source by hand, keyed by file, and the change leaves those reads alone, so no baseline edit is needed.
- Scratch Godot 4.7.2 run on the Mac (HOME and XDG set to the scratchpad, git archive of b483ae7ed with an import cache, import took 16 s). The base ran with each failure-only helper patched to print every check, 31 tests with xargs -P 6 in 97 s, all exit 0. Checks per test: asset_capture 65, asset_registry 18374, boss_pickup 17, clutter_kit 112, companion_model 31, contraptions 12, dam 11, device_props 236, dress_bri 516, dress_coverage 41, dress_cua 950, dress_material 41, dress_mdm 1301, dress_mds 164, dress_mhd 133, dress_mhi 556, dress_mhl 1024, dress_mhp 324, dress_mhs 327, dress_mwb 95, dress_wog 202, dress_wog_fallback 291, bola 33, boom 21, catch_trap 88, chaser 23, deflector 35, gyro 77, hooker 43, scrap_pickup 5895 (3280 of them 'recovery draws enlarged GLB vertices' across 12 recovery items), dress_spl 15,241,995.

**Parts.**
- **Simple swaps (19 files: asset_capture, clutter_kit_asset, companion_model, contraptions_materials, dam_asset, device_props_asset, dress_mdm, dress_mds, dress_mhi, dress_mhl, dress_mhp, dress_mhs, enemy_bola_thrower, enemy_boom_tender, enemy_catch_trap, enemy_chaser, enemy_deflector, enemy_gyro_jammer, enemy_hooker).** In each file:
- Add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("<file basename>")`. asset_capture already has both.
- Rewrite every `_check(ok, label)` as `_t.check(label, ok)` with a scratch perl codemod that splits on the top-level comma and handles the multi-line calls.
- Delete the local helper, the `failures` or `fails` counter, and the verdict print. End the run with `quit(_t.verdict())`.
- asset_capture: delete only the `_check` wrapper over `_t` (61 calls).
- device_props `_finish()`: becomes `game.free()` then `quit(_t.verdict())`.
- gyro_jammer: free `game` or `fixture_root`, then `quit(_t.verdict())`. T53 accepted the same move of the verdict line to after the free.
- Keep the early `quit(1)` exits that read no counter, as T53 did: contraptions 1, bola 2, boom 1, chaser 2, deflector 2, gyro 1, hooker 2.
- companion_model, dress_mdm and dress_mhl printed only failures; they now print a line per check (31, 1301 and 1024 checks).
- **Counter gates (asset_registry, dress_bri, dress_mhd, dress_cua, dress_mwb, boss_pickup).** - asset_registry:131: `if failures > 0` becomes `if _t.failures > 0`, and its `quit(1)` stays.
- dress_bri: line 292 becomes `if _t.failures == 0 and player != null ...`. Delete `_finish()` and put `quit(_t.verdict())` at its 2 callers. The `BRI violation:` failure-only print becomes a line per check (516 checks).
- dress_mhd: lines 82 and 118 read `_t.failures > 0`. Delete `finish()` and inline `quit(_t.verdict())` at its 6 callers.
- dress_cua: delete the `checks` counter and `finish()`, including the `CUA checks: %d; failures: %d` print, because the verdict now prints `(950 checks)`. Inline `quit(_t.verdict())` at its 2 callers.
- dress_mwb: delete `failure_reasons` and the `MWB_FAILURE` loop, since each FAIL line already carries its label. The Gate may choose to keep it instead.
- boss_pickup: `_finish()` keeps `if game != null: game.free()` and then `quit(_t.verdict())`. Do not touch BASE_LOGIC_SHA (writer hard limit 6).
- **The `_require` pair and the dress_wog subclass (dress_material, dress_coverage, dress_wog, dress_wog_fallback).** - In dress_material and dress_coverage, delete `_require` and `var failures: Array[String]`. Each `_require(ok, reason)` becomes `_t.check(reason, ok)`, with the label text kept word for word.
- dress_material declares `var _t: RefCounted` and sets it in `_initialize()` with `_t = T.new(get_script().resource_path.get_file().get_basename())`, following char_bot_test. The subclasses do not override `_initialize`, so their verdict lines become `dress_wog_test: ...` and `dress_wog_fallback_test: ...`, which the runner's hasVerdictLine needs.
- dress_coverage can simply use `var _t := T.new("dress_coverage_test")`.
- In all four files the two-line verdict becomes `quit(_t.verdict())`.
- These tests printed only failures (`material assertion:` and `coverage assertion:`); they now print every check (41, 41, 202 and 291).
- Some labels are phrased as failures, such as `white surfaces 0 exceed MAX_WHITE_SURFACES 0`, and will now print with PASS. Rewording them would break the label proof, so leave them and raise a lead.
- **Python label reader (verify.py, same commit as dress_mds).** `T.check` with an empty detail prints `[label]  -> FAIL` with two spaces. In sketches/core-loop/tools/blender/dig_stone/verify.py, lines 78 and 83 change their asserted strings to `"[bed_floor GLB exists]  -> FAIL"` and `"[cut_face_long landform budget 8000 triangles / 24000 imported vertices / 1 draw / 1 material]  -> FAIL"`. Line 72 (`" -> FAIL" not in output`) and the `TEST + ": PASS"` and `": FAIL"` checks still match the verdict lines.
- **LEAD-418 (scrap_pickup_asset_test._draws).** Replace the loop at lines 94-95 with:

```
var bad := -1
for i in original_vertices.size():
	if not enlarged_vertices[i].is_equal_approx(original_vertices[i] * 1.75):
		bad = i
		break
_t.check("recovery draws enlarged GLB vertices", bad < 0, "first failing vertex %d" % bad if bad >= 0 else "")
```

The new check stays inside the existing vertex-count guard. The label is kept. There is now one check per recovery item instead of one per vertex: 3,280 lines become 12, and the verdict goes from `(5895 checks)` to `(2627 checks)`. No assertion is dropped, because every vertex is still compared until the first failure.
- **Proof of same labels (method from T53).** 1. Make a scratch copy of the base. In each failure-only helper (companion_model, dress_bri, dress_coverage, dress_cua, dress_material, dress_mdm, dress_mhl), insert `print("[%s] -> %s" % [label, "PASS" if ok else "FAIL"])` as the first line; dress_wog and dress_wog_fallback get it through dress_material.
2. Run every test at base and at head.
3. Normalise `]  -> ` to `] -> ` and diff the ordered `[label] -> PASS|FAIL` lines and the exit codes.
4. Each head `(N checks)` must equal the base count listed under searches, except scrap_pickup, which must equal 2627.
5. For verify.py, run dress_mds at head with `-- --mds-model-dir=<copy without bed_floor.glb>` and grep for the new two-space string.

Watch for an `ok` expression that changes state its own label reads, since the label is now evaluated first; T53 found one in run_store. The diff catches it.

**Left, with reasons.**
- dress_spl_assets_test.gd: leave it out of T57. Its failure-only `_check` runs 15,241,995 checks; base with every check printed wrote a 587 MB log. Moving it to T.check first needs its own unit that folds the per-vertex rigid-weight check (15,050,151), the per-pair clearance checks (136,528), 'rigid skin retained' (10,808) and the per-frame 'no animation root motion' checks (9,883) into first-failure checks. Suggest a new lead.
- Rewording the `_require` labels in dress_material and dress_coverage that read as failures. Keeping them preserves the label proof; raise a lead.
- Folding the other repeated labels that are now printed: dress_wog_fallback 'missing asset never partly dresses props' x281, dress_mhl 'net occupied contact plane' x320, dress_mdm 'vertex colours baked' x123. These are hundreds of lines, not thousands, which T53 accepted; note them as leads if wanted.
- The early `quit(1)` exits that read no counter (11 sites), as T53 did. The one exception is dress_spl's printed FAIL, and that file is out of the slice.
- tools/blender/cosmetics/HANDOFF.md's quoted `CUA checks: 543` line is a historical record of a past run; leave it.
- The label-first copies TT-07 names next, which belong to a later slice.

**Done looks like.** - All 29 test files above (the 27 non-spl helper files including boss_pickup, plus dress_wog_test and dress_wog_fallback_test) call `_t.check(label, ok)` and end with `quit(_t.verdict())`.
- No local bool-first `_check`, `check` or `_require` helper, failure counter, `failure_reasons`, `checks` counter or `finish`/`_finish` verdict wrapper remains. boss_pickup's and device_props's `_finish` stay only to free `game`.
- The counter gates read `_t.failures`.
- A base (failure-only helpers patched to print) against head run of every file prints the same ordered labels and exit codes; each head `(N checks)` equals the base count, and scrap_pickup goes from 5895 to 2627.
- The dress_wog and dress_wog_fallback verdict lines carry their own file names.
- verify.py's two FAIL strings match the head output of the broken-model runs.
- `npm run sketch:fast -- --base origin/entropy/gate` (one plain call) and `npm run sketch:lint` are green.

**Focused tests.**
- Every changed test run directly at base and head: asset_capture, asset_registry, boss_pickup_asset, clutter_kit_asset, companion_model, contraptions_materials, dam_asset, device_props_asset, dress_bri_assets, dress_coverage, dress_cua_assets, dress_material, dress_wog, dress_wog_fallback, dress_mdm_assets, dress_mds_assets, dress_mhd_assets, dress_mhi_assets, dress_mhl_assets, dress_mhp_assets, dress_mhs_assets, dress_mwb_assets, enemy_bola_thrower_asset, enemy_boom_tender_asset, enemy_catch_trap_asset, enemy_chaser_asset, enemy_deflector_asset, enemy_gyro_jammer_asset, enemy_hooker_asset, scrap_pickup_asset. About 97 s on the Mac at -P 6.
- dress_mds_assets_test with `-- --mds-model-dir=<scratch copy without bed_floor.glb>` and with an over-budget cut_face_long.glb: grep the head output for verify.py's two-space strings.
- python3 -m py_compile sketches/core-loop/tools/blender/dig_stone/verify.py
- npm run sketch:fast -- --base origin/entropy/gate (one plain call)
- npm run sketch:lint

**Risks.**
- The label is now evaluated before `ok`. If an `ok` expression mutates state its label reads, the label text changes; T53 hit this once in run_store. A scan of the 162 calls with a call in `ok` and a computed label found none that is obvious, but only the base-against-head diff settles it.
- The dress_wog suite name depends on `get_script()` inside dress_material's `_initialize` returning the subclass script. char_bot_test relies on the same thing for its subclasses, but this unit has not run it. If it fails, the fallback is `_t.suite = "<name>"` as the first line of each subclass's `_run`.
- Failure-only tests now print every check, about 4,400 more lines in total: dress_mdm 1301, dress_mhl 1024, dress_cua 950, dress_bri 516, dress_wog_fallback 291, dress_wog 202. That is within T53's precedent, but a reviewer may raise the repeated labels.
- The counts above come from a Mac scratch run with an import cache copied from the probe checkout (the writer rules forbid that copy in a writer's checkout; it was used only for this scoping). A writer's own run must produce its own base numbers.
- verify.py needs Blender assets and sketch-smoke to run end to end; the writer proves its two strings through the direct broken-model runs, not the whole script.

**Not settled.**
- The pool row is ambiguous. It names '28 files from asset_* to enemy_hooker* (895 calls)' and then 'then boss_pickup'. The arithmetic (880 + 15 = 895) says the 28 include boss_pickup_asset_test, and this plan includes it. Dropping dress_spl (35 calls) and adding dress_wog and dress_wog_fallback (36 calls) makes the slice 29 converted tests with 896 calls, plus scrap_pickup and verify.py: 31 files in all. Gate: confirm that dress_spl goes to a new fold-first lead.
- Whether to keep dress_mwb's `MWB_FAILURE` summary. The plan deletes it, since it repeats the FAIL labels and has no reader.
- No overlap with another round-69 candidate was found at file level. C35 (static material caches) might touch dress_wog_fallback, which changes `Scenery.prop_shader_path`, if it adds a reset proof there. If so, T57 and C35 must not run together, and either can land first. G70 and G71 do not reach verify.py, which is a Blender tool, not music, and not a Node script.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- None that breaks the plan. Every external reader of these tests' output still matches after the change, because each one does a substring check on the verdict prefix. The readers are: verify.py:40 and :72 (`TEST + ":"`, `TEST + ": PASS"`, `" -> FAIL"`), the cosmetics README:29 (`dress_cua_assets_test: FAIL` from `--cua-break=missing-node|missing-clip`), the dig_mechanical README:21 (`dress_mdm_assets_test: FAIL` with MDM_ASSET_ROOT pointing at a folder without breach_tab.glb), DESIGN-NOTES:2831 (SCRAPKEEP_AB_MEASURE=1 on asset_registry), and scripts/lib/godot-test-runner.mjs hasVerdictLine, which matches the basename. The scope's focused tests do not exercise any of these failure-mode or probe-mode runs. Only verify.py's two one-space strings need an edit, and the scope already plans it.
- Other probe modes in the slice that the scope does not mention. Each still ends in the verdict and needs no edit, but none has been run at head: clutter_kit SCRAPKEEP_TEST_CLUTTER, contraptions cmdline args, device_props `--loader-fixture`, dress_bri BRI_ASSET_DIR, dress_mhd MHD_ASSET, dress_mhi/mhp/mhs/mhl/mwb asset-dir env overrides, enemy_catch_trap `--full-game`, enemy_gyro_jammer `--asset-fixture`, dress_wog WOG_RECORD_BASELINE. git grep outside tests/ found no script that sets any of them.

**Claims in the scope that are wrong.**
- None material. Re-run checks at b483ae7ed:
- The helper grep gives 31 hits, as the scope says.
- A top-level argument parser over the 28 converted files other than asset_capture and scrap_pickup counts 835 calls, and every one has exactly 2 arguments. Adding asset_capture's 61 gives the stated 896.
- No call sits inside a `"""` source-pin string. No call has `await` in `ok`. No helper is passed as a Callable.
- The counter gates and `finish` callers are as stated: dress_mhd has 6, dress_cua 2, dress_bri 2 and boss_pickup 2.
- In the lint baseline, the slice files appear only under L19 and L24, both keyed by file.
- No file the unit changes is in scripts/ci/dated-records.json.
- Imprecise wording. The plan says it rewrites every `_check(ok, label)`, but dress_cua_assets_test and dress_mhd_assets_test name their helper `check` (no underscore). A codemod keyed on `_check(` finds 0 calls in those two files, where the real counts are 57 and 34. The codemod must also match `(?<![\w.])check\(` in them.
- Imprecise wording. The done line says no `finish`/`_finish` verdict wrapper remains apart from boss_pickup and device_props. dress_wog_test.gd also has `_finish(view, role, color, second, emission)` at line 66, called about 10 times. It is a check-group helper, not a verdict wrapper, and must stay. A writer who deletes every `_finish` breaks dress_wog and dress_wog_fallback.

**Overlap with the unit in flight.**
- None at the file level. The changed files are 29 tests, scrap_pickup_asset_test.gd and tools/blender/dig_stone/verify.py. None is owned by G68, G69, T55, T56 or C34, and the unit needs no sketch-lint.baseline.json edit, so it does not touch C34's file.
- Among the round-69 candidates:
- D22 changes src/presentation/hero_assets.gd `paint_tint`. dress_coverage_test preloads hero_assets.gd but never calls paint_tint, so the two units share no file. D22's sketch:fast will simply pick dress_coverage too.
- C35 (static caches) would edit src files and tools/test_batch_driver.gd. It shares no file with T57 unless C35 adds a reset proof inside dress_wog_fallback_test, which sets the static `Scenery.prop_shader_path`. If it does, T57 lands first.
- W13, G70, G71 and F6 do not reach these files. G71 covers the music Python tools, and verify.py is a Blender tool.

**The plan the check recommends.** The scope's plan is right and already the smallest change. Two small improvements:
1. In dress_material_test, declare `var _t := T.new()` and set `_t.suite = get_script().resource_path.get_file().get_basename()` as the first line of `_initialize`. char_bot instead declares `var _t: RefCounted`; this way keeps static typing on all 64 inherited `_t.check` calls and leaves the suite naming for the dress_wog subclasses unchanged. The subclasses declare no `T` or `_t`, so there is no member clash.
2. For LEAD-418, the plan's first-failure loop with `break` is the smallest fold. Keep it inside the existing vertex-count guard.

Everything else stays as scoped:
- Leave dress_spl out and open a fold-first lead for it.
- Keep the early `quit(1)` exits.
- Delete dress_mwb's MWB_FAILURE loop and dress_cua's `CUA checks` print. Both repeat the FAIL labels, and nothing reads them.
- verify.py changes only its two asserted strings to the two-space form.

The slice fits one writer in one session. T53 did 35 files and 1,012 calls in one.

**What the brief must carry.**
- In dress_cua_assets_test and dress_mhd_assets_test the helper is `check(ok, label)`, not `_check`. Match `(?<![\w.])check\(` in those two files, and leave the `_t.check` calls and enemy fields such as `jammer._t`, `bola._t` and `hooker._t` alone. In enemy_gyro_jammer_asset_test, `_check_bounds/_check_rings/_check_pose/_check_paint/_check_cache` are not bool-first helpers; leave them alone.
- Keep dress_wog_test.gd's `_finish(view, role, color, second, emission)`. It is a check-group helper. Change only its `_require` calls to `_t.check(reason, ok)`.
- dress_wog_test and dress_wog_fallback_test must not declare `T` or `_t` (they do not today). They inherit both from dress_material_test, whose `_initialize` sets the suite from `get_script()` so that each verdict line carries its own file's basename (the runner's hasVerdictLine needs this). Prove it by running both subclasses at head and grepping for `^dress_wog_test: PASS` and `^dress_wog_fallback_test: PASS`.
- The label proof for scrap_pickup: before diffing, collapse the base's 3,280 consecutive identical `[recovery draws enlarged GLB vertices] -> PASS` lines into one line per recovery item (12). Then the ordered labels must match exactly, and the verdict goes from 5895 to 2627 checks.
- Prove the failure-mode readers with one base-against-head run each, comparing exit codes and verdict prefixes:
- dress_cua with `-- --cua-break=missing-node` and with `-- --cua-break=missing-clip`: expect exit 1 and `dress_cua_assets_test: FAIL`, as cosmetics/README.md:29 promises.
- dress_mdm with MDM_ASSET_ROOT set to a scratch copy without breach_tab.glb: expect `dress_mdm_assets_test: FAIL` (dig_mechanical/README.md:21).
- dress_mds with the two broken model folders: expect the two-space strings that verify.py asserts.
- Leave tools/blender/cosmetics/HANDOFF.md's quoted `CUA checks: 543` and every README sentence as they are. They still hold, or they are historical.
- Name the TT-07 row's leftover for the Gate. dress_spl_assets_test (35 calls, 15,241,995 checks) stays out of this unit. Its fold-first unit becomes a new lead, and the TT-07 row is not closed by T57.
- No sketch-lint.baseline.json edit, so the unit does not touch C34's file. If the lint asks for one anyway, stop and report it rather than editing a file C34 owns.
