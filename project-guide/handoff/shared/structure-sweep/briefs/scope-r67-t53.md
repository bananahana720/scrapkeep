# Scope of unit T53, round 67

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T53: Tests with a bool-first `_check` use `T.check` and keep their labels. First slice: the 35 bool-first tests named `enemy_lobber*` to `wear_*`, plus the ramp-flipper half of LEAD-124.

**Why.** TT-07 (pool row: open, no unit) is confirmed at tip aeb4f4105. 63 top-level tests still have a local bool-first check helper and their own failure counter and verdict line. 61 of them are `_check`/`check(ok: bool, label|what|reason|message: String)`. The other two are `_require(ok, reason)` in dress_coverage_test and dress_material_test. Together they have 1,907 call sites, 257 of which span more than one line. The recheck note's figures (52 helpers, about 1,610 sites) are out of date. `tests/support/t.gd` already has the owner: `check(label: String, ok: bool, detail := "") -> bool` counts `checks` and `failures`, prints `"[%s] %s -> %s" % [label, detail, PASS|FAIL]` (an empty detail gives `[label]  -> PASS`, with two spaces), and `verdict()` prints `<suite>: PASS (N checks)` or `<suite>: FAIL (f of N checks)` and returns the exit code. T27 (PR 1501, merge f889ccfe0) set the pattern: `const T := preload("res://tests/support/t.gd")`, `var _t := T.new("<name>")`, `_t.check(label, ok)` and `quit(_t.verdict())`. The runner (scripts/lib/godot-test-runner.mjs `judge`/`countChecks`/`hasVerdictLine`) accepts both the two-space form and the `(N checks)` suffix.

The whole job does not fit one writer and one review. Each of the 1,907 argument swaps must be proven, and the a-to-enemy_h half has judgement calls: `_require` labels written as failure messages, a subclass, and a Python reader of the output. Split by file name and balance by call count:
- First half (this unit): the 35 files from `enemy_lobber*` to `wear_*`, 1,012 calls (210 multi-line). LEAD-124 lives here.
- Second half (follow-up): the 28 files from `asset_*` to `enemy_hooker*`, 895 calls. It carries the hard cases, listed under leave.

This half goes first because it carries LEAD-124 and is the more uniform one.

**Files it would change.**
- sketches/core-loop/tests/enemy_lobber_asset_test.gd
- sketches/core-loop/tests/enemy_mag_trapper_asset_test.gd
- sketches/core-loop/tests/enemy_miniboss_asset_test.gd
- sketches/core-loop/tests/enemy_netcaster_asset_test.gd
- sketches/core-loop/tests/enemy_plated_brute_asset_test.gd
- sketches/core-loop/tests/enemy_ramp_flipper_asset_test.gd
- sketches/core-loop/tests/enemy_reactor_asset_test.gd
- sketches/core-loop/tests/enemy_rogue_asset_test.gd
- sketches/core-loop/tests/enemy_swarm_remnant_asset_test.gd
- sketches/core-loop/tests/enemy_swatter_asset_test.gd
- sketches/core-loop/tests/enemy_vault_asset_test.gd
- sketches/core-loop/tests/enemy_winch_drone_asset_test.gd
- sketches/core-loop/tests/graphics_preset_test.gd
- sketches/core-loop/tests/hero_asset_sculptor_test.gd
- sketches/core-loop/tests/material_slots_test.gd
- sketches/core-loop/tests/miniboss_phase_test.gd
- sketches/core-loop/tests/persistence_truncation_test.gd
- sketches/core-loop/tests/pilot_rig_liveliness_test.gd
- sketches/core-loop/tests/plate_cue_test.gd
- sketches/core-loop/tests/rescue_cage_asset_test.gd
- sketches/core-loop/tests/rogue_phase_test.gd
- sketches/core-loop/tests/run_entrance_doc_test.gd
- sketches/core-loop/tests/run_store_test.gd
- sketches/core-loop/tests/scrap_pickup_asset_test.gd
- sketches/core-loop/tests/set_dressing_test.gd
- sketches/core-loop/tests/shop_model_report_test.gd
- sketches/core-loop/tests/spillway_scenery_test.gd
- sketches/core-loop/tests/target_material_test.gd
- sketches/core-loop/tests/tripo_variants_test.gd
- sketches/core-loop/tests/w50_systems_opt_regression_test.gd
- sketches/core-loop/tests/warden_mind_asset_test.gd
- sketches/core-loop/tests/warden_tell_read_test.gd
- sketches/core-loop/tests/water_edges_test.gd
- sketches/core-loop/tests/water_flow_test.gd
- sketches/core-loop/tests/wear_fraction_debt_test.gd

**Searches it ran.**
- git grep -n -P '^\s*func _?\w*(check|expect|assert|ok)\w*\(\s*\w+\s*:\s*bool' aeb4f4105 -- sketches/core-loop/tests -> 64 lines. Three are not check helpers: companion_escape_test `_check_hits(armor: bool)` and `_check_kill(armor: bool)`, and shop_hook_stock_test `_check(deep: bool)`. That leaves 61 helpers: 52 named `_check(ok: bool, label|what|reason|message: String)`, 8 named `check(ok: bool, ...)`, plus enemy_swatter `_check(ok, id, label)` and shop_model_report `_check(ok, label, detail)` (an earlier `func _check\(\s*ok\s*:\s*bool` with a `tests/**/*.gd` pathspec printed 0 because of the pathspec, not the pattern).
- git grep -n -P '^\s*(static\s+)?func \w+\(\s*\w+\s*:\s*bool\s*,\s*\w+\s*:\s*String' aeb4f4105 -- sketches/core-loop/tests, excluding check names -> `_require` in dress_coverage_test:52 and dress_material_test:47; `_result` and `_pick` are not checks.
- A paren-aware count script (Node, run on a scratch `git archive` of tests/) found 1,907 call sites in 63 files and 257 multi-line calls. Split: asset_* to enemy_hooker*, 28 files and 895 calls; enemy_lobber* to wear_*, 35 files, 1,012 calls and 210 multi-line. No helper is referenced without a call, none is called from a static func, and no inner class calls one.
- Four files already wrap `_t.check`: asset_capture, graphics_preset, w50_systems_opt_regression and wear_fraction_debt. No other file declares `_t` or `const T`.
- Counter uses outside the helpers (this half): enemy_mag_trapper:89 `if failures > 0` (prints 'FAIL (asset contract)', then quit(1)); shop_model_report:16, an early `FAIL (%d failures)` print then quit(1); enemy_swatter:135 and enemy_ramp_flipper, early `quit(1)` paths; warden_tell_read, hero_asset_sculptor and pilot_rig_liveliness, their own `checks` counters. There are no counter resets (`failures -=`, `= 0` or `.clear`) anywhere.
- git grep -n -P '(extends|preload|load)\(?\s*"res://tests/(<63 names>)\.gd' -> only dress_wog_test.gd extends dress_material_test.gd (first half).
- Names of the 35 tests across sketches/core-loop/{tests,src,tools}: each file names only itself, and reach_routes.json mentions set_dressing_test in a note. No script in scripts/gate reads their output. tools/blender/dig_stone/verify.py reads dress_mds_assets_test output (first half only).
- Readers of output format: scripts/lib/godot-test-runner.mjs:319-378 counts lines containing `-> PASS` or `-> FAIL` and matches `^name: (PASS|FAIL)\b`. scripts/sketch-fast.mjs:1447 compares pass counts only when a red test is rerun on the base.
- Overlap with other round-67 candidates: in these 35 files, OS.get_name, has_feature, platform, digest, ffmpeg, AudioStreamPlayer and splitter have 0 hits. `knock` hits enemy_miniboss_asset_test:19 (GAMEPLAY_HASHES['knock'] pins src/combat/miniboss.gd:147 `func knock`) and enemy_vault_asset_test:197 (`cache.knock(...)`).
- Places where swapping the argument order could change a label: the ok expression calls something and the label reads state. That gives 90 candidates in this half. Real side effects are 4 calls in run_store_test, lines 75, 116, 145 and 189, where `s.save(...)` sets the `s.last_error` that the label reads. The rest are pure reads.

**Parts.**
- **Uniform `[label] -> PASS|FAIL` files (24).** In enemy_lobber, mag_trapper, miniboss, netcaster, plated_brute, ramp_flipper, reactor, rogue, swarm_remnant, vault, winch_drone (all *_asset_test), miniboss_phase, plate_cue, rogue_phase, spillway_scenery, tripo_variants, warden_mind_asset, warden_tell_read, water_edges, water_flow, hero_asset_sculptor, pilot_rig_liveliness, material_slots, set_dressing and target_material:
- Add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("<file stem>")`.
- Rewrite each `_check(ok, label)` or `check(ok, what)` as `_t.check(label, ok)`.
- Delete the local helper and its `failures`, `failed` and `checks` vars.
- Replace the closing verdict print and quit with `quit(_t.verdict())`.
- enemy_mag_trapper:89 becomes `if _t.failures > 0: quit(_t.verdict()); return`.
- The early `quit(1)` paths in ramp_flipper stay as they are.
Do the swap with an uncommitted paren-aware codemod under artifacts/local, and check the 210 multi-line calls by eye.
- **Wrapper files (3).** graphics_preset_test (`check`), w50_systems_opt_regression_test (`_check`, 39 multi-line calls) and wear_fraction_debt_test (`_check`) already have `_t`. Inline each call as `_t.check(label, ok)` and delete the wrapper. Their output stays byte-identical.
- **Failure-only and prefixed files (5).** persistence_truncation_test, run_entrance_doc_test and run_store_test print `[x] -> FAIL` only on failure. rescue_cage_asset_test prints 'cage assertion: x' and scrap_pickup_asset_test prints 'scrap assertion: x'. Move them onto `_t` the same way. They then also print a PASS line per check. Labels and exit codes stay the same, and every assertion is kept.

In run_store_test lines 75, 116, 145 and 189, keep the order in which the two arguments are evaluated: put `var err := s.save(...)` (or `a.save(ours)`) first, then call `_t.check("first save: " + s.last_error, err == "")`. Otherwise the label would read `last_error` before the save.
- **Odd signatures (2).** enemy_swatter_asset_test: `_check(ok, id, label)` printed `[id label]`, so each call becomes `_t.check("<id> <label>", ok)`. Merge the two strings where both are literals; otherwise use `"%s %s" % [id, label]`. Line 135 keeps `quit(1)`.

shop_model_report_test: `_check(ok, label, detail)` becomes `_t.check(label, ok, detail)`, which prints the same format. Line 16's early FAIL print plus `quit(1)` becomes `quit(_t.verdict())`.
- **LEAD-124, ramp-flipper half.** In enemy_ramp_flipper_asset_test.gd:
- Add `const SKIPPED_FUNCS := ["func _build_tool(", "static func reset_for_tests(", "static func parts(")`, in source order: ramp_flipper.gd lines 58, 85 and 89.
- Change `_mechanic_source(source: String, skipped: Array) -> String` so it sets `skip` by looping over SKIPPED_FUNCS and appends each head it matches.
- In `_base`, collect the list and add `_t.eq("mechanic hash skips each named mesh function once", skipped, SKIPPED_FUNCS)` beside the existing `BASE_MECHANIC_SHA` check.
The hashed text and the SHA do not change. The test gains exactly one check.

Pin first: run a scratch copy of the test, by absolute --script path, that feeds `source.replace("static func parts(", "static func parts_gone(")`, and show the new check FAIL. Then show it PASS on the real source.
- **Per-file proof (uncommitted script under artifacts/local/t53/).** For each changed test X:
1. Write the base text (`git show <base>:sketches/core-loop/tests/X.gd`) to artifacts/local/t53/base/X.gd. For the 5 failure-only or prefixed files, change the base helper there to print `[label] -> PASS|FAIL` on every call.
2. Run base and head with `$GODOT_BIN --headless --path sketches/core-loop --script <abs base copy>` and `--script res://tests/X.gd`, with HOME set to a scratch folder and each run under `timeout`.
3. Keep the lines that end in `-> PASS` or `-> FAIL`, collapse `]  -> ` to `] -> `, and require the two ordered lists to be identical, the exit codes equal, and the head's `X: PASS (N checks)` N equal to the base line count.
The one exception is ramp_flipper: head = base + the one new eq line.

Paste a per-file table of (base lines, head checks, exit) into the PR. Expected cost is about 130 s of test time per side.

**Left, with reasons.**
- The second half (follow-up unit, 28 files, 895 calls): asset_capture, asset_registry (line 131 gate), boss_pickup_asset (holds BASE_LOGIC_SHA, untouched by this change), clutter_kit_asset, companion_model, contraptions_materials, dam_asset, device_props_asset, dress_bri/cua/mdm/mds/mhd/mhi/mhl/mhp/mhs/mwb/spl assets, dress_coverage, dress_material, enemy_bola_thrower/boom_tender/catch_trap/chaser/deflector/gyro_jammer/hooker assets. Its cases that need judgement:
- tools/blender/dig_stone/verify.py lines 78 and 83 look for `[label] -> FAIL` with one space, but T prints two.
- dress_cua prints an extra 'CUA checks:' line.
- dress_mwb prints a recap of `failure_reasons`.
- dress_bri:292 and dress_mhd:82 and 118 gate on failures.
- The `_require` pair's labels are written as failure messages (dress_material:267 'white surfaces %d exceed MAX_WHITE_SURFACES %d'), and dress_wog_test extends dress_material_test and calls `_require`. Moving it onto `_t` would print misleading PASS lines unless the labels are reworded, which this unit forbids. Leave `_require` out of TT-07, or give it a unit of its own.
- The cosmetic_rows_case.gd half of LEAD-124 (indented `resolve` cut) stays open. Owner: another unit.
- Do not touch tests/support/t.gd: dropping the double space for an empty detail would change the output of every T user.
- TT-07 stays open after T53. The coordinator records the 35 files as done.

**Done looks like.** The unit is done when:
- `git grep -n -P '^\s*func _?check\(\s*\w+\s*:\s*bool'` on the head lists none of the 35 files.
- Each of them preloads tests/support/t.gd, has no local failure counter, and ends with `quit(_t.verdict())`. The early `quit(1)` paths and the mag_trapper gate become `_t.failures`.
- The proof script shows, for every file, the same ordered `[label] -> PASS|FAIL` list and the same exit code on base and head, with the head's check count equal to the base line count. The only difference is ramp_flipper's one added `skips each named mesh function once` check.
- The LEAD-124 check is shown red on a planted source where `parts(` is gone, and green on the real one.
- `BASE_MECHANIC_SHA` and every other pin are unchanged, and no assertion is removed.
- One plain `npm run sketch:fast -- --base origin/entropy/gate` and `npm run sketch:lint` pass.

**Focused tests.**
- tests/enemy_lobber_asset_test.gd
- tests/enemy_mag_trapper_asset_test.gd
- tests/enemy_miniboss_asset_test.gd
- tests/enemy_netcaster_asset_test.gd
- tests/enemy_plated_brute_asset_test.gd
- tests/enemy_ramp_flipper_asset_test.gd
- tests/enemy_reactor_asset_test.gd
- tests/enemy_rogue_asset_test.gd
- tests/enemy_swarm_remnant_asset_test.gd
- tests/enemy_swatter_asset_test.gd
- tests/enemy_vault_asset_test.gd
- tests/enemy_winch_drone_asset_test.gd
- tests/graphics_preset_test.gd
- tests/hero_asset_sculptor_test.gd
- tests/material_slots_test.gd
- tests/miniboss_phase_test.gd
- tests/persistence_truncation_test.gd
- tests/pilot_rig_liveliness_test.gd
- tests/plate_cue_test.gd
- tests/rescue_cage_asset_test.gd
- tests/rogue_phase_test.gd
- tests/run_entrance_doc_test.gd
- tests/run_store_test.gd
- tests/scrap_pickup_asset_test.gd
- tests/set_dressing_test.gd
- tests/shop_model_report_test.gd
- tests/spillway_scenery_test.gd
- tests/target_material_test.gd
- tests/tripo_variants_test.gd
- tests/w50_systems_opt_regression_test.gd
- tests/warden_mind_asset_test.gd
- tests/warden_tell_read_test.gd
- tests/water_edges_test.gd
- tests/water_flow_test.gd
- tests/wear_fraction_debt_test.gd

**Risks.**
- The swap changes evaluation order (the label is now evaluated before ok). run_store_test's 4 `save()` calls must keep their order by hoisting the result into a local first. The proof script catches any other label that changes on the pass path, but not one that differs only on a FAIL path. The writer should read the 90 flagged calls where ok calls something and the label reads state; all but those 4 read state without changing it.
- There are 210 multi-line calls, and a regex swap would break nested commas. Use a paren-aware codemod and keep it out of the commit.
- File overlap with C33. If C33 changes `Miniboss.knock` (src/combat/miniboss.gd:147), it must re-pin GAMEPLAY_HASHES['knock'] in enemy_miniboss_asset_test.gd. If it renames or reshapes `knock`, it edits enemy_vault_asset_test.gd:197. If C33's scope names either file, drop that file from T53 (it moves to the follow-up half) rather than share it. No other round-67 candidate (G65, C32, C34, G66, G67, T54) touches these 35 files; none reads the platform or uses resource_digest.
- Failure-only tests now print one PASS line per check, so the logs grow and the runner's `passes` count rises. Nothing compares that count across commits, except the rerun of a red test on the base, which needs no change here.
- The verdict lines change from `X: PASS` or `X: PASS (n failures)` to `X: PASS (N checks)`. The runner's `^name: (PASS|FAIL)\b` still matches, and no script in scripts/ parses these 35 tests' verdicts.
- Running a base copy by absolute --script path assumes the 35 tests depend on nothing under res://tests except t.gd. That holds: none preloads another test, and spillway_scenery uses tests/support/pin_hash.gd, which is unchanged.

**Not settled.**
- Whether the Gate wants all 63 files in one unit after all: with the codemod and the proof script it is mechanical, but the review of 1,907 swaps and the first half's judgement calls argue for two units.
- I did not run Godot. Whether every one of the 35 tests prints the same labels on two runs (no labels that change between runs, such as timings) is for the proof script's first base-to-base pass to show.
- Whether C33's plan names enemy_miniboss_asset_test.gd or enemy_vault_asset_test.gd. I could not see C33's scope.
- For the follow-up half: whether the `_require` pair (dress_coverage, dress_material, and the subclass dress_wog) belongs in TT-07 at all, given that its labels are written as failure messages.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- scrap_pickup_asset_test.gd line 9 pins `LOGIC_SHA`. Lines 184-187 hash `src/build/scrap_field.gd` from `func lay_out(` (line 237) to `func _add(at:` (line 626). That range holds `drop_panel` (lines 344-368), which builds the raw `AudioStreamPlayer3D` `CacheChime` at line 358. This is one of SOUND-03's three raw player builds; the other two are projectile.gd:235 and activities.gd:1193. C34 ('build no audio player of their own') must rewrite that block, so C34 must re-pin `LOGIC_SHA` in scrap_pickup_asset_test.gd. That gives the two units a file in common. The scope's overlap check grepped the 35 test files for `AudioStreamPlayer` and got 0 hits, but it never looked at the source files those tests hash.
- enemy_swarm_remnant_asset_test.gd hashes swarm_remnant.gd's logic (lines 142-145, `BASE_LOGIC_SHA`). That logic includes `func knock(` at swarm_remnant.gd:60, which calls `super.knock`. enemy_vault_asset_test.gd hashes vault.gd from `func setup(` to `func _build_visual(` (lines 142-146), and that range holds `func knock(` at vault.gd:162. enemy_miniboss_asset_test.gd also pins enemy.gd `_fill` through `GAMEPLAY_HASHES`, on top of `knock`. If C33 changes how `knock` is owned or called, it must re-pin all three files. The scope named only miniboss:19 and vault:197.
- Many files besides ramp_flipper and swatter have early `quit(1)` paths that print no verdict: lobber 85/104, mag_trapper 66/99, netcaster 108/125, plated_brute 83/100, reactor 125, winch_drone 113/140 and water_edges 29. The scope's part 1 says only ramp_flipper keeps its paths, while its 'done' says 'the early quit(1) paths ... become `_t.failures`'. None of these paths reads a counter, so all of them should stay `quit(1)`.

**Claims in the scope that are wrong.**
- 'No other round-67 candidate (G65, C32, C34, G66, G67, T54) touches these 35 files' is wrong for C34. See scrap_pickup_asset_test.gd's `LOGIC_SHA` over `drop_panel`'s raw `AudioStreamPlayer3D`.
- The LEAD-124 red proof does not show the gap. Planting `source.replace("static func parts(", "static func parts_gone(")` already turns the existing `BASE_MECHANIC_SHA` check red: `static func parts_gone(` does not begin with `static func parts(`, so the renamed body gets hashed. LEAD-124's gap is a deletion. The plant must remove a skipped function, for example `source.replace("static func reset_for_tests() -> void:\n\t_warned_asset = false\n", "")`. The proof must then show the old SHA check still PASS and the new check FAIL on that plant.
- The 'Uniform files (24)' part lists 25 files (25 + 3 + 5 + 2 = 35).
- 'The 35 tests depend on nothing under res://tests except t.gd' is wrong. plate_cue_test.gd:7 preloads `res://tests/doubles/two_world_defs.gd`, run_store_test.gd:8 reads `res://tests/fixtures/run_v0.json`, and spillway_scenery reads two `.pin` fixtures. This is harmless for the base-copy proof, because those paths exist on both sides.
- Multi-line call count: my paren-aware parser over the 35 base files found 1,012 calls, which matches the scope, but only 178 multi-line calls, not 210. The difference probably comes from how each count works, and it does not change the plan.
- The scope says 'Change `_mechanic_source(source: String, skipped: Array)`', but the tip signature is `_mechanic_source(source: String) -> String` (line 90), with one caller at line 104. The new parameter is part of the change, not something already there.

**Overlap with the unit in flight.**
- C34 and T53 both need sketches/core-loop/tests/scrap_pickup_asset_test.gd. C34 must re-pin `LOGIC_SHA` after it rewrites the `drop_panel` chime in src/build/scrap_field.gd:358. Drop this file from T53 and move it to the second half, so that C34 owns it in round 67.
- C33 may need enemy_miniboss_asset_test.gd (`GAMEPLAY_HASHES` 'knock' at miniboss.gd:147 and '_fill' in enemy.gd:512), enemy_vault_asset_test.gd (logic hash over vault.gd:162 `func knock`, plus the `cache.knock` call at 197) and enemy_swarm_remnant_asset_test.gd (`BASE_LOGIC_SHA` over swarm_remnant.gd:60 `func knock`). I could not see C33's scope. If it changes any `knock` override or `_fill`, drop those files from T53.
- G65 has no file in common: it adds a lint rule with no list (LEAD-170), so shifting line numbers cannot make a baseline go stale. The three `# quirk:` comments (enemy_reactor:211, enemy_winch_drone:292, enemy_swatter:236) must survive untouched. C32, G66, G67 and T54 have no hits: none of the 35 tests reads audio.gd, special_cues.gd, resource_digest.gd, platform_pin.gd or OS.get_name, and spillway's pin_hash.gd has no platform logic.
- No in-flight units: round 66 has landed.

**The plan the check recommends.** Keep the scope's approach, applied to 34 files instead of 35. Drop scrap_pickup_asset_test.gd, which goes to C34 for this round and joins the second half afterwards. If C33's scope touches a `knock` override or enemy.gd `_fill`, also drop enemy_miniboss_asset_test.gd, enemy_vault_asset_test.gd and enemy_swarm_remnant_asset_test.gd.

Steps:
- Add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("<stem>")`.
- Swap every call to `_t.check(label, ok)` with an uncommitted paren-aware codemod.
- Delete the local helper and its counter (`failures`, `_failures`, `_fails`, `failed`, `checks`), and inline the three `_t` wrappers.
- End with `quit(_t.verdict())`.
- Leave every early `quit(1)` that does not read a counter as it is. Change only the counter gates: mag_trapper:89 becomes `if _t.failures > 0: quit(_t.verdict()); return`, and shop_model_report:16-17 becomes `quit(_t.verdict())`.
- In run_store_test lines 75, 116, 145 and 189, hoist `var err := s.save(...)` before `_t.check(...)`. These are the only calls where order matters: I checked every ok expression that has a side effect against its label, and every label that calls something.
- enemy_swatter: use `"<id> <label>"`. shop_model_report: `_t.check(label, ok, detail)`.

LEAD-124: put `SKIPPED_FUNCS` in source order: `func _build_tool(` (58), `static func reset_for_tests(` (85), `static func parts(` (89). Have `_mechanic_source(source, skipped)` append each head it matches, and add `_t.eq("mechanic hash skips each named mesh function once", skipped, SKIPPED_FUNCS)`. Prove it red with a deletion plant, which keeps the old SHA green, not with a rename.

The per-file base/head label-list proof stands as written.

**What the brief must carry.**
- Files owned: the scope's 35 minus `sketches/core-loop/tests/scrap_pickup_asset_test.gd`, because C34 must re-pin its `LOGIC_SHA` over scrap_field.gd's `drop_panel` chime. Before you start, check C33's final file list. If it names enemy_miniboss_asset_test.gd, enemy_vault_asset_test.gd or enemy_swarm_remnant_asset_test.gd, drop those files too.
- Leave every early `quit(1)` that reads no counter exactly as it is: lobber 85/104, mag_trapper 66/99, netcaster 108/125, plated_brute 83/100, ramp_flipper 228/242, reactor 125, winch_drone 113/140, water_edges 29 and swatter 135. Only the two counter gates change: mag_trapper:89 to `_t.failures` with `quit(_t.verdict())`, and shop_model_report:16-17 to `quit(_t.verdict())`.
- LEAD-124 red proof: in the scratch copy, plant a deletion of a skipped function, for example `source = source.replace("static func reset_for_tests() -> void:\n\t_warned_asset = false\n", "")`. Show the existing `BASE_MECHANIC_SHA` check still PASS, which is the gap, and the new `skips each named mesh function once` check FAIL. Then show both PASS on the real source. A rename plant does not count, because it already turns the SHA check red.
- Every label line changes from `[label] -> PASS` to `[label]  -> PASS` (two spaces, from T's empty detail), except in shop_model_report. Every verdict becomes `<stem>: PASS (N checks)`. I checked that nothing reads these 35 tests' output beyond scripts/lib/godot-test-runner.mjs (`countChecks` uses `includes("-> PASS")`, `verdictLine` is `^name: (PASS|FAIL)\b`, and errorLine is `^(SCRIPT ERROR|ERROR|FAIL)\b`). Every new PASS line starts with `[`, so none of these can misfire.
- Keep the three `# quirk:` comment lines byte for byte (enemy_reactor_asset_test.gd:211, enemy_winch_drone_asset_test.gd:292, enemy_swatter_asset_test.gd:236), and add no comment. The codemod must not touch them.
- scripts/sketch-lint.baseline.json rule L19 lists 12 of these files (hand reads of source). Each must keep its `FileAccess.get_file_as_string` read, so L19 stays unchanged and no baseline edit is needed. Run `npm run sketch:lint` to confirm.
- Proof script: the base copies run by absolute `--script` path still resolve `res://tests/doubles/two_world_defs.gd` (plate_cue), `res://tests/fixtures/run_v0.json` (run_store), and spillway's `.pin` fixtures and `pin_hash.gd`. Those files are unchanged, so the base and head runs see the same inputs.
- No name collision: no local or member called `_t` or `T` exists in the 32 files that need new ones. The `._t` reads in mag_trapper, reactor, ramp_flipper, swatter and winch_drone are fields on enemy objects, not on the test.
