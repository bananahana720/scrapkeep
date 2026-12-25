import not clean: BOTH passes crashed (exit 134, SIGABRT) while importing tailwater_window.glb

Commit tested: ecd4397e3923d26fb2d47a21b54de39c881c27fc

## A. Import

- Pass 1 and pass 2: `--headless --editor --import`, both exit 134 with the same errors.
- `.godot/imported` holds NO file for `tailwater_window.glb`.
- The crash stops the import: 1,998 of 3,311 GLB files have an imported scene, so 1,313 do not. `.godot/uid_cache.bin` was never written.
- Likely cause, read from the file itself: mesh `tailwater_window-col` has 2,570 POSITION values but 1,586 NORMAL and COLOR_0 values, and its indices reach 2,569. In the old model (accca08c) all three are 1,586.
- `npm run sketch:lint` passes on this file (0 model errors), so it does not catch the mismatch.

Last 30 lines before the crash in pass 2. They name `tailwater_window.glb` (the file in progress at the crash) and `w1_block_c_lod1.glb`, `w1_block_c_lod2.glb` (both finished):

```
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | w1_block_c_lod1.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | w1_block_c_lod2.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
[   1% ] import | Running Custom Script...
[  99% ] import | Saving...
[ DONE ] import

[  49% ] reimport | tailwater_window.glb
[   0% ] import | Started Import Scene (104 steps)
[   0% ] import | Importing Scene...
ERROR: Condition "last_index >= p_source.size()" is true. Returning: ret
   at: _decode_unpack_indexed_data (modules/gltf/gltf_document.cpp:885)
ERROR: Condition "last_index >= p_source.size()" is true. Returning: ret
   at: _decode_unpack_indexed_data (modules/gltf/gltf_document.cpp:885)
ERROR: FATAL: Index p_index = 0 is out of bounds (size() = 0).
   at: get (./core/templates/cowdata.h:197)

```

## B. Runs (all `--fixed-fps 60`)

Every run used the incomplete import from part A, so none of these is a verdict on the new collision body.

| Run | Exit | Checks | SCRIPT ERROR lines | Last check | Verdict line |
| --- | --- | --- | --- | --- | --- |
| 1 park_park_dam | 1 | 29 | 0 | planted canal_lip swap on a kept row fails the dressing pin | `park_park_dam_test: FAIL (2 of 29 checks)` |
| 2 laid_ground_holds | 1 | 19 | 77 | park_crown/Park_crown_collector/* is cured | `laid_ground_holds_test: FAIL (4 of 19 checks)` |
| 3 spillway_fx (run alone) | 1 | 169 | 78 | the same seed gives the same look | `spillway_fx_test: FAIL (1 of 169 checks)` |
| 4 park_ground_texture | 1 | 384 | 0 | each render node has its own asset list | `park_ground_texture_test: FAIL (15 of 384 checks)` |

Causes:
- Run 1: not the import (no resource failed to load). `park_dam.json` has `"recipe": ""` on the shelf rows where the test wants `flume_bent_32`, and `bend_cable` (hung) has no `sag_m`. The same rows and test lines are on `t3/trunk`; not run there.
- Runs 2 to 4: assets that were never imported, among them `tailwater_window`, `weir_gatehouse` and `crown_collector`. The "is cured" lines are expected when a piece's model is not there to be checked.

FAIL lines:

Run 1:

```
dressing: pump_yard_shelf names , want flume_bent_32 -> FAIL
[bend_cable is drawn as a rope]  -> FAIL
```

Run 2:

```
[the piece to lift is laid]  -> FAIL
[park_dam/Park_tailwater_window/* is cured, take its line out of KNOWN]  -> FAIL
[park_flume/Park_weir_gatehouse/* is cured, take its line out of KNOWN]  -> FAIL
[park_crown/Park_crown_collector/* is cured, take its line out of KNOWN]  -> FAIL
```

Run 3:

```
[Park_tailwater_window receives light from its own waterline]  -> FAIL
```

Run 4:

```
[tailwater_window carries the exposed sandstone beds]  -> FAIL
[a hop clears the rock span at x -18] {  } -> FAIL
[a hop clears the rock span at x -16] {  } -> FAIL
[a hop clears the rock span at x -14] {  } -> FAIL
[a hop clears the rock span at x -12] {  } -> FAIL
[a hop clears the rock span at x -10] {  } -> FAIL
[a hop clears the rock span at x -8] {  } -> FAIL
[a hop clears the rock span at x -6] {  } -> FAIL
[a hop clears the rock span at x -4] {  } -> FAIL
[a hop clears the rock span at x -2] {  } -> FAIL
[a hop clears the rock span at x 0] {  } -> FAIL
[a hop clears the rock span at x 2] {  } -> FAIL
[a hop clears the rock span at x 4] {  } -> FAIL
[a hop clears the rock span at x 6] {  } -> FAIL
[a hop clears the rock span at x 8] {  } -> FAIL
```

## Runs 5 to 7: none could run

| Run | Exit | Checks | SCRIPT ERROR lines | Last check | Verdict line |
| --- | --- | --- | --- | --- | --- |
| 5 arch_solid | 124 (stopped at 1500 s) | 1 | 63 | Park_tailwater_window exists (PASS) | none |
| 6 arch_solid, balls on OLD body | 124 (stopped at 1500 s) | 1 | 63 | Park_tailwater_window exists (PASS) | none |
| 7 arch_solid, planted fault | 124 (stopped at 1500 s) | 1 | 63 | Park_tailwater_window exists (PASS) | none |

- All three stop at the same place: `Cannot call method 'instantiate' on a null value. at: _run (res://tests/arch_solid_test.gd:263)`. The arch model does not load, the script aborts, and nothing calls `quit`.
- Run 5 has no FAIL line.
- Run 7 did NOT do its job: no FAIL lines, and it has SCRIPT ERROR lines. The planted fault is unproven.

ARCH_ROLL and ARCH_SHELF, run 5 beside run 6: there is no table. Neither run printed one such line, so there is no penetration, stuck or kept-speed figure for either body.

## Open

- Repair the model (not done here): the `-col` mesh needs as many NORMAL and COLOR_0 values as POSITION values. Then import again and do all seven runs again.
- Not proven: anything about how the new body plays, and whether the model imports once the counts match.
- On GitHub: `import-stamp.mjs import` runs a second pass only when the first was not clean, and does not print the first pass. So the first pass very likely failed there too.
- How this was run: the two passes were direct engine calls, to keep their full output; no import mark was written. The native `horde_stepper` library did not load on this Linux.
- Also committed: four `.uid` files that the import generated for test scripts (no test content changed). `convex_faces_repeats_test.gd.uid` differs from the one on `t3/trunk`; keep trunk's if this branch is ever merged.
