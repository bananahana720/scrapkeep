# Scope of unit T49, round 65

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T49: the park tests park_r to park_z keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** LEAD-170 (open) strips test comments one slice at a time, so the last slice can turn on a lint rule with no exception list. At tip dbd9b0ace, the 58 files matching `sketches/core-loop/tests/park_[r-z]*_test.gd` hold 905 comment lines that the codemod deletes, spread over 52 files. The dry-run refuses nothing and exits 0. The judge reads every other comment in the slice as 26 machine lines, all `# smoke:` headers, with 0 quirk tags. The unit needs no hand edits. After a read of every comment that names an outside-sounding cause, it also needs no tags. So it is one codemod commit, and one writer can finish it in one session. I simulated it on a git scratch copy of the tip (with `git archive` of dbd9b0ace, then `git init`). The results:
- `--shortstat`: 52 files, 6 insertions, 934 deletions.
- token-diff: identical.
- A second dry-run deletes 0.
- sketch-lint passes with the same totals on base and head, and `--write-baseline` leaves no diff.
- `--comment-readers` reads the same 4 of 1619 rows before and after, and all 58 slice tests read `same`.
- The plain sketch:fast pick is 12 tests.
No file overlaps with T40, D18, D19, T44 to T48, G61 or G62.

**Files it would change.**
- sketches/core-loop/tests/park_reactor_bot_hand_test.gd
- sketches/core-loop/tests/park_reactor_boundary_test.gd
- sketches/core-loop/tests/park_reactor_fight_test.gd
- sketches/core-loop/tests/park_reactor_phase_quarters_test.gd
- sketches/core-loop/tests/park_reactor_prelaunch_test.gd
- sketches/core-loop/tests/park_reactor_repeat_test.gd
- sketches/core-loop/tests/park_reactor_rhythm_test.gd
- sketches/core-loop/tests/park_reactor_ride_clamp_test.gd
- sketches/core-loop/tests/park_reactor_sheet_heft_test.gd
- sketches/core-loop/tests/park_reactor_stagger_test.gd
- sketches/core-loop/tests/park_reactor_window_test.gd
- sketches/core-loop/tests/park_read_threads_test.gd
- sketches/core-loop/tests/park_recipes_bowls_test.gd
- sketches/core-loop/tests/park_recipes_caverns_test.gd
- sketches/core-loop/tests/park_recipes_contraptions_test.gd
- sketches/core-loop/tests/park_recipes_crater_test.gd
- sketches/core-loop/tests/park_recipes_dam_dressing_test.gd
- sketches/core-loop/tests/park_recipes_grind_test.gd
- sketches/core-loop/tests/park_recipes_halfpipes_test.gd
- sketches/core-loop/tests/park_recipes_kickers_test.gd
- sketches/core-loop/tests/park_recipes_ledges_test.gd
- sketches/core-loop/tests/park_recipes_skyislands_test.gd
- sketches/core-loop/tests/park_recipes_test.gd
- sketches/core-loop/tests/park_recipes_tunnels_test.gd
- sketches/core-loop/tests/park_regions_test.gd
- sketches/core-loop/tests/park_rescue_test.gd
- sketches/core-loop/tests/park_rhythm_test.gd
- sketches/core-loop/tests/park_risk_sites_test.gd
- sketches/core-loop/tests/park_routes_test.gd
- sketches/core-loop/tests/park_schema_test.gd
- sketches/core-loop/tests/park_scrap_lines_test.gd
- sketches/core-loop/tests/park_scrap_trail_test.gd
- sketches/core-loop/tests/park_seat_test.gd
- sketches/core-loop/tests/park_service_lift_roll_test.gd
- sketches/core-loop/tests/park_skill_lines_test.gd
- sketches/core-loop/tests/park_sockets_test.gd
- sketches/core-loop/tests/park_stinger_test.gd
- sketches/core-loop/tests/park_surface_layers_test.gd
- sketches/core-loop/tests/park_swap_test.gd
- sketches/core-loop/tests/park_table_test.gd
- sketches/core-loop/tests/park_tile_attach_budget_test.gd
- sketches/core-loop/tests/park_tile_test.gd
- sketches/core-loop/tests/park_trestle_under_rescue_test.gd
- sketches/core-loop/tests/park_variety_test.gd
- sketches/core-loop/tests/park_warden_hardpoints_test.gd
- sketches/core-loop/tests/park_warden_wiring_test.gd
- sketches/core-loop/tests/park_wash_elbow_test.gd
- sketches/core-loop/tests/park_wear_test.gd
- sketches/core-loop/tests/park_weather_test.gd
- sketches/core-loop/tests/park_weir_deck_roll_test.gd
- sketches/core-loop/tests/park_world_scenery_test.gd
- sketches/core-loop/tests/park_zones_test.gd
- (matched by the glob, unchanged because they hold only a smoke header: park_reactor_contact_grace_test.gd, park_reactor_entry_test.gd, park_reactor_jump_release_test.gd, park_reactor_launch_test.gd, park_reactor_sheet_bot_test.gd, park_reactor_sheet_test.gd)

**Searches it ran.**
- Pool row: `git show ${TIP}:.../pool.tsv | grep -P '^LEAD-170\t'` printed one row (open). It says G20 and G22 landed, then G23, G26, G27, T11 and T32, and it folds in LEAD-200, the comment-readers rows. Read the T42 brief at 4b4b7f945 (r64-t42.md) and its scope page (scope-r64-t42.md) in full.
- Slice size: `git ls-tree --name-only ${TIP} -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/park_[r-z].*_test\.gd$' | wc -l` printed 58. On the scratch copy, `ls sketches/core-loop/tests/park_[r-z]*_test.gd | wc -l` also printed 58; one glob covers the slice.
- Codemod: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/park_[r-z]*_test.gd` printed 58 total lines that sum to 905 deletions in 52 of 58 files, with 0 refused and exit 0. Six files have 0: reactor_contact_grace, reactor_entry, reactor_jump_release, reactor_launch, reactor_sheet_bot and reactor_sheet. Per file: reactor_bot_hand 11, reactor_boundary 4, reactor_fight 24, reactor_phase_quarters 6, reactor_prelaunch 1, reactor_repeat 18, reactor_rhythm 2, reactor_ride_clamp 6, reactor_sheet_heft 7, reactor_stagger 4, reactor_window 1, read_threads 4, recipes_bowls 26, recipes_caverns 38, recipes_contraptions 28, recipes_crater 34, recipes_dam_dressing 29, recipes_grind 26, recipes_halfpipes 21, recipes_kickers 35, recipes_ledges 27, recipes_skyislands 28, recipes 20, recipes_tunnels 30, regions 1, rescue 11, rhythm 21, risk_sites 17, routes 5, schema 29, scrap_lines 21, scrap_trail 12, seat 17, service_lift_roll 3, skill_lines 6, sockets 6, stinger 14, surface_layers 21, swap 29, table 11, tile_attach_budget 18, tile 28, trestle_under_rescue 7, variety 28, warden_hardpoints 15, warden_wiring 12, wash_elbow 41, wear 9, weather 24, weir_deck_roll 19, world_scenery 10, zones 40.
- Judge: a scratch script that imports `readComments` from `scripts/lib/comment-lines.mjs` and runs over the 58 files gave {machine: 26, other: 905} with no quirk and no refusal. All 26 machine lines are `# smoke:` headers at column 0. 22 sit at line 1: the 17 park_reactor_* files, plus read_threads, sockets, swap, world_scenery and zones. Four sit at line 2, after `extends`: scrap_trail, service_lift_roll, warden_wiring and weir_deck_roll. No `# fast-lane sources:`, `# lint:`, `# quirk:`, `# --- P-C` or `# --- end` line is in the slice.
- Markers: `grep -n -P '#\s*(smoke|lint|fast-lane|quirk)\b|#\s*---'` over the slice found no `# smoke:` below line 2, so no marker sits below the first five lines. It also found five `# --- (a) ---` to `# --- (e) ---` dividers in park_recipes_caverns_test.gd (lines 79, 90, 135, 201 and 300) and one `# ---- the draw path ----` in park_recipes_contraptions_test.gd:221. The judge reads all six as other, and the codemod deletes them. `git grep -n -F '# ---' ${TIP} -- scripts sketches/core-loop/tests/support sketches/core-loop/tests/unit sketches/core-loop/tools` shows that only `pilot_blocks.gd` reads dashed lines, and only the `P-C` and `end ` forms.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the slice gave 29 lines. A wider grep of all 905 deleted comments added more hits. The words searched: godot, engine, jolt, import, dummy, rasterizer, RID, thread, cache, headless, terrain3d, winding, clockwise, margin, 4080, Mac, Linux, cloud and fps. The real candidates were:
- park_read_threads_test.gd:6-7 (Godot's untyped operator cache)
- park_swap_test.gd:31 (Terrain3D needs a camera) and :136 (the dummy rasterizer's RIDs are not thread-safe)
- park_recipes_test.gd:8-9, 14-15 and 145-146 (the 4.7.2 importer's `-col` shape) and :244 (a convex debug mesh sits inside its margin)
- park_recipes_caverns_test.gd:253 (front face clockwise)
- park_reactor_fight_test.gd:26-30 and park_reactor_repeat_test.gd:13-20 (get_cmdline_args() omits --fixed-fps)
- park_tile_attach_budget_test.gd:3-9, 31-34, 95 and 107 (Jolt build cost on the 4080)
- park_stinger_test.gd:128-130, 160 and 206 (cloud and 4080 spikes)
- park_reactor_repeat_test.gd:29 (Linux and Mac band)
The plan section explains why each is stripped.
- Existing tags: `git grep -n -P '# quirk:' ${TIP} -- sketches/core-loop` gave 148 lines. The relevant ones: src/world/terrain.gd:109 (the operator cache); src/core/app_shell.gd:6, src/world/park/park_recipes.gd:1831 and park_props.gd:69 (the dummy rasterizer RIDs); src/world/park/park_recipes.gd:858 (the `-col` import shape). The clockwise front face is already tagged in tests/ambient_assets_test.gd:128 and tests/cage_contract_test.gd:186 and in src/presentation/destructible_kit.gd:250.
- Terrain3D camera precedent: `git log --oneline -S 'without one it prints' ${TIP}` gave 3fad95e7d (T42), d0b137245 (T32, the non-park p tests) and 332dda5b0 (T30, the r tests). All three deleted the identical note, so it is stripped here too. The same note still stands in park_collider_parity_test.gd:31 (T48), warning_bound_park_ground_test.gd:47 (T46), park_holes_test.gd:36 and park_prepare_test.gd:43 (later).
- Godot docs (Context7, /godotengine/godot-docs, class_os): OS.get_cmdline_args() is documented as 'excluding arguments processed by the engine', so the --fixed-fps note is a documented rule, not a quirk.
- Godot run (HOME set to a scratch folder, Godot 4.7.2, a SceneTree probe script in the scratchpad): I built a ConvexPolygonShape3D as a wedge and as a 30x12x60 box. The get_debug_mesh().get_aabb() equals the AABB of the points in both cases (margin 0.04). park_recipes_test.gd:244's claim does not hold on 4.7.2, so it is no quirk.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` on the tip copy printed '4 of 1619' and exited 1. The rows are lore_unlock (T40), screens_first_last and sitting_played_run (T44's range) and w46_hud_findings; none is in this slice, and all 58 slice tests print `same`. After the simulated strip it printed the same 4 of 1619, exit 1, and 58 slice rows still `same`.
- BATCH_SOLO words (godot-test-runner.mjs:149) inside the stripped comments: 7 lines, in park_read_threads:6 ('cold'), park_stinger:128, 129 and 145 ('warm') and park_tile_attach_budget:5, 67 and 86 ('cold'). batchable() reads codeOf (godot-test-runner.mjs:177), and `--comment-readers` reports batch the same for all 58, so nothing changes.
- Line cites: `git grep -n -o -P '(?<![a-z0-9_])park_[r-z][a-z0-9_]*_test\.gd(:|#L| line | lines )[\d,\-–]+' ${TIP} -- .` found 7 cites in 5 files:
- docs/decisions.tsv:915, park_reactor_boundary_test.gd:66: a dated log, and line 66 is code.
- project-guide/handoff/shared/structure-sweep/world.md:50, park_sockets_test.gd:8: a frozen page in dated-records.json, and line 8 is code (`const MODULE`).
- sketches/core-loop/design-v3/park/LANDMARK-CARDS.md:23, 29 and 44, park_recipes_test.gd:224-227, 215-222 and 204-222: the page heads itself 'Historical / Partially superseded build spec (16 Oct 2026)', and the lines are code.
- sketches/core-loop/design-v3/research/comps/speed3d/README.md:223, park_scrap_lines_test.gd:3-13 (a link with #L3-L13): this is the one cite that points at a comment block the strip deletes. The page is a dated research comp ('draft for card CS-04, 19 November 2026', 'checkout at 1d5d77fc6'), and research/comps/*.md is a dated class, so leave it. The only line-cite checker, scripts/structure-sweep.mjs:15, reads sweep pages, not this one.
- Prose cites: `git grep -n -i -o -P '(?<![a-z0-9_])park_[r-z][a-z0-9_]*_test(\.gd)?\b.{0,80}\b(comment|note|header|docstring|marker|preamble)s?\b'` and the reverse order, outside the slice, found 6 hits. They are decisions.tsv:934 (a log), STRUCTURE-SWEEP.md:375 and units.tsv:179 (unit records), and pool.tsv:486 and 511 (LEAD-267 and LEAD-292, both landed and about comments already deleted). None of them reads a live comment. ART-MISTAKES.md:126 names park_recipes_dam_dressing_test '(f)', and the check labels at lines 293-294 carry '(f)', so the reference survives.
- Code readers: `git grep -n -P 'res://tests/park_[r-z][a-z0-9_]*_test\.gd|park_[r-z][a-z0-9_]*_test\.gd' ${TIP} -- 'sketches/core-loop/*.gd'`, leaving out comment lines, found:
- park_reactor_jump_release_test preloads park_reactor_sheet_test (both unchanged).
- w50_map_w1_roboquest_test:35 and 38 preload park_rhythm_test and park_scrap_lines_test and call `Rhythm.floor_line` and `ScrapLines.measure`, which is code.
- park_reactor_fight_test and park_reactor_repeat_test start themselves as children.
- test_tool_owners_test.gd:30 lists park_reactor_phase_quarters_test.
- bmb_seams_case.gd:50-51 WARDEN_ALLOWED names park_reactor_prelaunch_test and park_reactor_rhythm_test.
WARDEN_REACH skips whole-line comments. Neither file has a trailing comment, and `grep -c -P '[."']_(charging|pulse_clock|charge_time|charge_len|rigid|visual_root|probe)\b'` over the 934 deleted diff lines printed 0. code_citations_case's `_missing` uses `(?m)^[^#\n]*`, and its CITING pages name slice tests only in prose.
- Scripts and data: `git grep -n -P 'park_[r-z][a-z0-9_]*_test' ${TIP} -- scripts .github sketches/core-loop/tools sketches/core-loop/tests/unit sketches/core-loop/tests/support` found:
- selection-mutation.test.mjs:305 and 323, sketch-fast.mjs:130-160 (PATH_RULES) and map-standard-receipt(.test).mjs: test names.
- sketch-fast.timings.json: 58 rows keyed by path.
- sketch-lint.baseline.json:223 (park_recipes_tunnels_test: 1): keyed by path, unchanged.
- world1-bands.rows.json:816: the park_regions_test plants are code branches at lines 97-99.
- anchor_fit.py:42 and snag_sweep.md:70: test names only.
Nothing among them reads comment text.
- KNOWN-FAILING.tsv: 3 slice rows: park_swap_test (flake, wall-ms row step), park_reactor_fight_test (red, seed 21 over its allowance) and park_reactor_boundary_test (flake). The plain call runs none of them, and none of their reasons depends on a comment. tests/QUARANTINE.tsv: 0 slice rows.
- Simulation on the scratch git copy:
- The codemod printed 905 deleted in 52 of 58 files, with 0 refused and exit 0.
- `git diff --shortstat` gave 52 files, 6 insertions, 934 deletions.
- The 6 insertions are trailing comments dropped from code lines: park_recipes_ledges_test.gd:26, 28 and 162, park_recipes_skyislands_test.gd:36 and park_surface_layers_test.gd:119 and 124. None is an `extends` line.
- `node scripts/token-diff.mjs --base HEAD~1` printed 'token-diff: identical'.
- A second dry-run printed 0 in 0 of 58.
- The judge then reads {machine: 26}.
- `node scripts/sketch-lint.mjs --sketch core-loop` passed with 0 findings and identical baseline entries on base and head (L14=127, L15=124, L16=112, L19=49, L20=247 and the rest), and `--write-baseline` left git status clean.
- `node scripts/sketch-fast.mjs --base HEAD~1 --dry-run` printed 'selected 12 tests (0 solo), about 18s at width 15' and '52 changed tests run as on the base (same code and smoke header)'.
- Overlap: G61 and G62 pool rows (LEAD-391 for G62) name tree_bot_test, tree_bot_later_seeds_test, sketch-nightly and tools/kinetic_sheet_capture.gd with tests/kinetic_sheet_capture_test.gd. None is a park test. T44 to T47 are s and w top-level tests, and T48 is park_a to park_g. In flight: T40 owns l and m, D18 owns MOTION-SPEC, CUSTOMIZE, the two shell registry rows, registry.json and dated-records.json, and D19 owns ROSTER-LOOK, PILOT-CLIPS and code_citations_case.gd. None of them shares a file with this slice.

**Parts.**
- **Commit 1 (the only one): run the codemod over the slice.** From the repository root, confirm first that `ls sketches/core-loop/tests/park_[r-z]*_test.gd | wc -l` prints 58. Run `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/park_[r-z]*_test.gd`. It must print 58 per-file `total` lines that add up to 905 in 52 of 58 files, with no refused line and exit 0; the tool prints no grand total. Then run the same command without `--dry-run`. Expect 905 deleted in 52 files, 0 refused, and `git diff --shortstat` showing 52 files, 6 insertions, 934 deletions. The 6 insertions are trailing comments dropped from park_recipes_ledges_test (SENSOR_STRICT, CLIP_FLOOR and the angular_velocity line), park_recipes_skyislands_test (NET_X) and park_surface_layers_test (SHEET_MARGIN and `var sheets`). Make no hand edit and add no tag. The plan tags nothing; the leave list gives the reason for each candidate. Leave the 26 `# smoke:` headers byte for byte, wording included: for example park_reactor_rhythm_test's measurement note and park_zones_test's parenthesis. The judge keeps them, and an edit makes G52 run those tests, including the 900 s fight and service-lift tests. Edit no Markdown. After the commit, check that a second dry-run deletes 0 and that a scratch `readComments` tally over the 58 files reads machine 26, other 0 and quirk 0.

**Left, with reasons.**
- Stripped, not tagged: park_read_threads_test.gd:6-7 (Godot's untyped operator cache). The test's ROUNDS loop does not work around it; the comment itself says no round count can catch the crash. The workaround and its tag live at src/world/terrain.gd:109.
- Stripped, not tagged: park_swap_test.gd:31 (Terrain3D logs an error without an active camera). T30 (332dda5b0), T32 (d0b137245) and T42 (3fad95e7d) deleted the identical note, so stripping keeps the slices consistent. T46 and T48 meet the same note in warning_bound_park_ground_test.gd:47 and park_collider_parity_test.gd:31.
- Stripped, not tagged: park_swap_test.gd:136 (the headless dummy rasterizer's mesh RID owner is not thread-safe). The test only asserts what src does, and its check label 'headless, stage 2's recipe GLBs and materials load on the main thread, none on the loader' says what. The quirk is tagged where the load happens: src/core/app_shell.gd:6 and src/world/park/park_recipes.gd:1831.
- Stripped, not tagged: park_recipes_test.gd:8-9, 14-15 and 145-146, the shape the 4.7.2 importer gives a `-col` node. The `-col` import hint is documented Godot behaviour, and src/world/park/park_recipes.gd:858 already carries the tag.
- Stripped, not tagged: park_recipes_test.gd:244, 'a convex shape's debug mesh sits inside its margin'. A Godot 4.7.2 probe shows the debug mesh AABB equal to the points AABB, so it is no live quirk. The ConvexPolygonShape3D branch in `_collider_box` may now be redundant, but deleting it would change a test's code; it is a delete candidate for a later unit, not this one.
- Stripped, not tagged: park_recipes_caverns_test.gd:253 (Godot's front face is clockwise). This is a documented engine rule, which this round's definition excludes. Earlier slices did tag the same fact (tests/ambient_assets_test.gd:128 and tests/cage_contract_test.gd:186, and src/presentation/destructible_kit.gd:250); see the open questions.
- Stripped, not tagged: park_reactor_fight_test.gd:26-30 and park_reactor_repeat_test.gd:13-20, which say get_cmdline_args() omits --fixed-fps. The Godot docs for OS.get_cmdline_args() say it excludes arguments the engine processes, so this is a documented rule.
- Stripped: the measurement and history notes: park_tile_attach_budget_test.gd:3-9, 31-34, 95 and 107 (4080 probes, Jolt build cost), park_stinger_test.gd:128-130, 160 and 206 (cloud and 4080 spikes) and park_reactor_repeat_test.gd:29 (3.19x Linux, 2.79x Mac). Also every 'Evidence limit' line in the park_recipes_* tests, as T42 did for terrain_lazy_world.
- speed3d/README.md:223's link `park_scrap_lines_test.gd#L3-L13` will point at code after the strip, because those lines are the header comment today. The page is a dated research comp (CS-04 draft, 19 November 2026, at 1d5d77fc6), so leave it unchanged.
- The other line cites stay as written: docs/decisions.tsv:915, structure-sweep/world.md:50 (frozen) and LANDMARK-CARDS.md:23, 29 and 44 (a historical build spec). All of them already point at code lines.
- The six slice files with nothing to delete: reactor_contact_grace, reactor_entry, reactor_jump_release, reactor_launch, reactor_sheet_bot and reactor_sheet.
- The park tests park_h to park_p wait for a later round, and park_a to park_g are T48's.
- sketch-fast.test.mjs's `--comment-readers` CLI test: no row is in this slice, so the command still exits 1.
- scripts/sketch-fast.timings.json and scripts/sketch-lint.baseline.json are keyed by path and stay unchanged. The writer still runs `--write-baseline` and confirms there is no diff.
- pool.tsv and units.tsv updates for LEAD-170 belong to the Gate after the merge.

**Done looks like.** The unit is done when all of these hold:
- The codemod deleted 905 lines in 52 files with 0 refused, the commit's shortstat reads 52 files, 6 insertions, 934 deletions, and a second dry-run over `park_[r-z]*_test.gd` deletes 0.
- The judge reads machine 26 (the `# smoke:` headers, unchanged) and nothing else across the 58 files. No `# quirk:` line is added, and no comment is added or reworded.
- `npm run check:token-diff -- --base <base>` prints identical.
- `--comment-readers` still shows all 58 slice tests as same. It prints 4 of 1619, or fewer once T40 and T44 land, and exits 1.
- `npm run sketch:lint` passes with L15=124, L16=112 and L19=49 unchanged, and `--write-baseline` leaves no diff.
- The plain sketch:fast picks 12 tests: 8 always tests, w50_map_w1_roboquest_test as the reader of park_rhythm_test, and 3 canaries. It lists the 52 changed tests as running as on the base.
- No Markdown page changes, and CI is green.
- A draft PR against entropy/gate, titled 'T49: the park tests park_r to park_z lose their explanatory comments', gives the deletion count, the token-diff result, and why none of the quirk-sounding notes is tagged.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/park_[r-z]*_test.gd (base: 905 in 52 of 58 files, 0 refused, exit 0; head: 0 in every file)
- npm run check:token-diff -- --base origin/entropy/gate (exit 0, identical)
- node scripts/sketch-fast.mjs --comment-readers (all 58 park_[r-z] rows same; 4 of 1619 at dbd9b0ace; exit 1)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate. This is the plain call. It picks every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost and app_shell; w50_map_w1_roboquest_test, because it preloads park_rhythm_test and park_scrap_lines_test (no timings row, so the estimate is the 180 s default); and the canaries enemy_catch_trap_asset, codex_coverage and presentation_random_lint. unit_suite_test runs bmb_seams_case, whose WARDEN_ALLOWED names park_reactor_prelaunch and park_reactor_rhythm, and code_citations_case.
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test park_recipes_ledges_test --test park_recipes_skyislands_test --test park_surface_layers_test. This extra call takes about 24 s by timings.json and covers all 6 trailing-comment strips, which the plain call skips. Keep park_swap_test, park_reactor_fight_test and park_reactor_boundary_test out of every batch, because they have KNOWN-FAILING rows; token-diff identity proves they did not change.
- npm run sketch:lint (pass, totals unchanged); node scripts/sketch-lint.mjs --sketch core-loop --write-baseline leaves no diff

**Risks.**
- Quirk calls are judgement. I tag nothing, because each candidate is a documented engine rule, measurement history, already tagged at its src owner, stripped by earlier slices, or proven untrue on 4.7.2 (the convex debug mesh). A reviewer who wants the clockwise winding note tagged, to match ambient_assets_test.gd:128 and cage_contract_test.gd:186, changes the codemod count: one line becomes a tag, so 904. Tagging park_swap_test.gd:136 has the same effect.
- w50_map_w1_roboquest_test runs in the plain call because it reaches park_rhythm_test. It has no timings row and no KNOWN-FAILING row, and I did not run it at the tip. If it is red, run it alone on the base before calling it this unit's red; it reads only code, and the token stream is identical.
- The glob depends on today's file names. A unit that adds a park_r to park_z test before T49 starts changes the 58 and 905. Confirm with `ls` first.
- The six dropped trailing comments rewrite code lines in three files. Token-diff identity and the extra --base-check call cover them.

**Not settled.**
- Whether the Gate wants the documented-engine-rule notes stripped even where earlier slices tagged the same fact (clockwise front faces). I propose strip, per this round's definition. Tagging it would add a fourth kind of inconsistency to settle in the lint slice.
- I did not run the Godot tests. The identical token stream, the unchanged lint and the 12-test pick rest on Node runs over a git scratch copy of dbd9b0ace. The only Godot run was the convex-shape probe.
- Landing order: no file overlap with T40, D18, D19, T44 to T48, G61 or G62, so any order works. The `--comment-readers` row count in the receipt depends on whether T40 (lore_unlock) and T44 (screens_first_last, sitting_played_run) land first. T46 and T48 should strip the identical Terrain3D-camera note the same way, for consistency.
- I searched prose cites by line-number forms and by the words comment, note, header, docstring, marker and preamble near a slice test name. A page that paraphrases a comment without those cues could have slipped through.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The leave entry for speed3d/README.md:223 says 'research/comps/*.md is a dated class'. It is not one. scripts/ci/dated-records.json at dbd9b0ace lists 22 frozen pages and 4 log pages, and none is under research/comps. The page dates itself instead: line 3 says 'draft for card CS-04, 19 November 2026' and line 9 says it read 'the Scrapkeep checkout at 1d5d77fc6'. Leaving the page unchanged is still right, but give that reason. Note too that the cited lines 3-13 are the test's rule definition (on_lines, ride end, drop). After the strip, that definition lives only in map-audit.md row 10b (live), which states the same rule, so nothing is lost.
- park_recipes_test.gd:8-9, 14-15 and 145-146 (the shape the 4.7.2 importer gives a `-col` node) are not a 'documented Godot behaviour'. The project's own owner tags them as a quirk: src/world/park/park_recipes.gd:858 reads `# quirk: Godot 4.7.2 imports "<name>-col" GLTF nodes as MeshInstance3D with a StaticBody3D child holding ConcavePolygonShape3D.` The correct reason to strip them is that the tag already lives at its owner, and `_fake_glb` only builds that shape as a fixture. Stripping stays defensible, but a reviewer may ask for a one-line tag above `_fake_glb`. That makes the count 904, the same kind of risk the scope already names for the clockwise and park_swap:136 lines.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** None. One codemod commit with no tags is already the plan that leaves the least code. I re-ran it on a fresh git scratch copy of dbd9b0ace and reproduced every number: 58 files; the dry-run deletes 905 lines in 52 files, refuses nothing and exits 0; shortstat 52 files, +6 -934; token-diff identical; the judge reads {machine 26, other 905} before and {machine 26} after; sketch-lint passes with the same baseline totals; `--comment-readers` reads 4 of 1619 and exits 1; the dry-run pick is 12 tests at about 18 s, with 52 changed tests listed as 'run as on the base'.

**What the brief must carry.**
- Explain the shortstat. Its 934 deletions are the 905 comment lines, plus the 6 code lines rewritten when their trailing comments go (counted again as +6), plus 23 blank lines the codemod folds away (905 + 6 + 23 = 934). These are not hand edits.
- The scratch judge tally must call `readComments(text, ".gd")`. Its second argument is the file kind, not the path. If the path is passed, comment-lines.mjs:279 throws 'no judge for sketches/...'. Expect {machine: 26} after the strip and {machine: 26, other: 905} before.
- Six tests read raw `res://tests` source through tests/support/source_scan.gd: test_tool_owners_test, bmb_seams_case, code_citations_case, combat_helper_owners_case, mesh_fx_owners_case and world_reach_ins_case. All are already in the plain pick (test_tool_owners_test and unit_suite_test), so a scan whose result changed would fail there. The relevant patterns ignore comments: test_tool_owners' `(?m)^[^#\n]*`, bmb_seams' WARDEN_REACH and code_citations' `_missing`. No slice file contains InputEventKey, so the key-push loop scan, which does read comment text, cannot change.
- Give the correct reason for the `-col` importer notes in park_recipes_test (tagged at park_recipes.gd:858, and the fixture only mirrors it). State that the speed3d README is left because it dates itself to checkout 1d5d77fc6, not because dated-records.json lists it.
- D19 (in flight) rewrites tests/unit/code_citations_case.gd, which the plain pick runs inside unit_suite_test. ROSTER-LOOK.md, PILOT-CLIPS.md, MOTION-SPEC.md and CUSTOMIZE.md name no park_[r-z] test (0 hits), so D19 cannot interact with this slice whatever the landing order. Record which code_citations_case version the receipt ran.
