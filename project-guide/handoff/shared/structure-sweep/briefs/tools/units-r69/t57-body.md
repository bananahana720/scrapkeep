**Why.** Each of these 28 tests keeps its own copy of the failure counter, the check helper and the verdict line that `tests/support/t.gd` already provides, so every copy can drift from the runner's verdict format (TT-07; T53 moved the previous 35). The dress_material and dress_coverage tests and the dress_wog subclasses print only failures, so a passing run shows nothing about what it checked. Separately, `tests/scrap_pickup_asset_test.gd` makes one check per vertex in `_draws`, which prints 3,280 identical PASS lines out of 5,895 (LEAD-418).

**The parts, as the check settles them.** In the 26 helper files and in dress_wog and dress_wog_fallback, rewrite all 835 calls as `_t.check(label, ok)` with the label text unchanged. Every call has exactly two arguments, and about 90 calls span several lines. Find them with `(?<![\w.])(_check|check|_require)\(`: dress_cua_assets_test (57 calls) and dress_mhd_assets_test (34) name the helper `check`, so a search for `_check(` finds none of their calls. Leave alone `_t.check`, the enemy fields such as `jammer._t`, and gyro_jammer's `_check_base`, `_check_bounds`, `_check_rings`, `_check_pose`, `_check_paint` and `_check_cache`.

Set-up in each file:
- Add `const T := preload("res://tests/support/t.gd")` and `var _t := T.new("<basename>")`.
- Delete the helper and its `failures` or `fails` counter (`fails` is in companion_model).
- End the run with `quit(_t.verdict())`.

The counter gates read the shared counter. asset_registry:131 and dress_mhd:82 and :118 become `_t.failures > 0`; dress_bri:292 becomes `_t.failures == 0`.

Delete these verdict wrappers and put `quit(_t.verdict())` at each caller:
- dress_bri `_finish` (2 callers)
- dress_mhd `finish` (6 callers)
- dress_cua `finish` (2 callers), with its `checks` counter and the `CUA checks` print
- dress_mwb's `failure_reasons` and its `MWB_FAILURE` loop

boss_pickup and device_props keep their `_finish`, which now frees `game` and then calls `quit(_t.verdict())`. gyro_jammer frees its game first, then quits. Keep the 11 early `quit(1)` exits.

dress_material declares `var _t := T.new()`, and the first line of its `_initialize` is `_t.suite = get_script().resource_path.get_file().get_basename()`. The subclasses declare no `T` or `_t`. Keep dress_wog's `_finish(view, role, …)`: it groups checks and is not a verdict wrapper.

**verify.py.** In the same commit as dress_mds, `tools/blender/dig_stone/verify.py` lines 78 and 83 assert the two-space `]  -> FAIL` form. Show this pin red first: run dress_mds at the base with `--mds-model-dir` pointed at a copy without bed_floor.glb, and the two-space string is missing from the output.

**LEAD-418.** Inside the existing vertex-count guard, the loop at lines 94 and 95 stops at the first vertex that fails `is_equal_approx(original_vertices[i] * 1.75)` (`break`). Then make one check: `_t.check("recovery draws enlarged GLB vertices", bad < 0 and not original_vertices.is_empty(), "first failing vertex %d" % bad if bad >= 0 else "")`. The old check counted every bad vertex; the new one names the first bad vertex in each recovery item. Planted fault: in a scratch copy, make `src/build/scrap_field.gd`:203 scale only the last vertex by 1.7. The old check then shows 12 FAIL lines. Show the new check with 12 FAIL lines, each naming index size−1.

**Proof.** Diff the ordered labels and the exit codes of the base against the head, as T53 did. In the base copy, patch the failure-only helpers to print every check, and collapse scrap_pickup's repeated vertex lines to one per recovery item (12). Every check count must equal the base count, except scrap_pickup, which goes from 5895 to 2627. The output must contain `^dress_wog_test: PASS` and `^dress_wog_fallback_test: PASS`.

**Searches.** The bool-first helper search over `tests/*.gd` drops from 31 hits to 5. `(?<!_t\.)\bfailures\b|\bfails\b|failure_reasons|MWB_FAILURE|CUA checks|material assertion|coverage assertion|BRI violation` finds nothing in the 28 tests.

**Leave alone:**
- asset_capture: W13 changes it this round.
- dress_spl: its 15 million checks need to be folded in its own unit first.
- The labels phrased as failures: rewording them would break the label proof.
- dress_mhp's `checked`, which counts the GLBs loaded.
- HANDOFF.md's `CUA checks: 543`, a record of a past run.
