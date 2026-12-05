# Scope of unit T38, round 63

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T38: the top-level tests whose names start with f or g keep only the comments the comment rule allows (LEAD-170, next slice after T35's e and i)

**Why.** LEAD-170 strips comments slice by slice, then turns on a lint rule that has no list. On the tip fa8e6dcb1 the f and g slice is 59 files, `sketches/core-loop/tests/f*_test.gd` and `g*_test.gd`. The codemod would delete 597 comment lines in 39 of them and refuses none. That is about half of T35's slice, and it is the cleanest slice left:
- No test outside the slice reads the text of these comments.
- No live Markdown page cites one.
- There is no DEVICES or CONTRIBUTING sentence about them.
- None of the 11 rows that `--comment-readers` reports as differing is an f or g test.
- No in-flight unit owns any of these files.

With G52 merged (aa192b249), I simulated the strip on a scratch copy. The plain sketch:fast picks 13 tests, about 9 to 12 s at width, and lists 38 of the 39 changed tests as "run as on the base". The 39th, ground_slump_clearance_game_test, is already picked at tier 1. The quirk tags plus the codemod are token-identical to the tip, and a second codemod run deletes 0. `sketch-lint` passes with L15=124 and L16=112 unchanged.

**Files it would change.**
- sketches/core-loop/tests/feel_rumble_carve_test.gd
- sketches/core-loop/tests/field_tips_test.gd
- sketches/core-loop/tests/fight_phases_test.gd
- sketches/core-loop/tests/find_in_fight_test.gd
- sketches/core-loop/tests/first_steps_hook_test.gd
- sketches/core-loop/tests/first_steps_plate_test.gd
- sketches/core-loop/tests/first_steps_test.gd
- sketches/core-loop/tests/first_warm_test.gd
- sketches/core-loop/tests/first_win_secrets_test.gd
- sketches/core-loop/tests/flail_swing_test.gd
- sketches/core-loop/tests/flash_comfort_test.gd
- sketches/core-loop/tests/flash_rate_measure_test.gd
- sketches/core-loop/tests/flat_pack_test.gd
- sketches/core-loop/tests/fleet_rogue_hand_test.gd
- sketches/core-loop/tests/flight_sites_test.gd
- sketches/core-loop/tests/flourish_test.gd
- sketches/core-loop/tests/flume_line_posture_test.gd
- sketches/core-loop/tests/flume_post_walls_test.gd
- sketches/core-loop/tests/flume_side_spots_test.gd
- sketches/core-loop/tests/foley_audio_test.gd
- sketches/core-loop/tests/foreman_sync_test.gd
- sketches/core-loop/tests/frame_log_test.gd
- sketches/core-loop/tests/frame_smoothing_test.gd
- sketches/core-loop/tests/fua_boss_pickup_failure_test.gd
- sketches/core-loop/tests/fusion_pairing_test.gd
- sketches/core-loop/tests/fx_budget_test.gd
- sketches/core-loop/tests/fx_library_test.gd
- sketches/core-loop/tests/fxd_side_read_test.gd
- sketches/core-loop/tests/gate_topper_names_test.gd
- sketches/core-loop/tests/glyph_device_test.gd
- sketches/core-loop/tests/grant_grammar_test.gd
- sketches/core-loop/tests/graphics_preset_test.gd
- sketches/core-loop/tests/grapple_muts_test.gd
- sketches/core-loop/tests/grapple_rigs_test.gd
- sketches/core-loop/tests/grapple_sluice_valve_test.gd
- sketches/core-loop/tests/ground_slump_clearance_game_test.gd
- sketches/core-loop/tests/ground_slump_game_test.gd
- sketches/core-loop/tests/ground_slump_site_test.gd
- sketches/core-loop/tests/growth_pays_test.gd

**Searches it ran.**
- Pool row: `git show ${T}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n LEAD-170` gave line 389, which I read whole. It names nothing in f or g. Its DEVICES Pins and platform_pin items belonged to the p tests (T32). LEAD-200, folded into LEAD-170, says the last slice flips sketch-fast.test.mjs's --comment-readers CLI test to expect exit 0, and this is not that slice.
- Codemod dry-run on a `git archive fa8e6dcb1` scratch copy: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/f*_test.gd sketches/core-loop/tests/g*_test.gd`. It printed one total line for each of the 59 files and no grand total. Summed, that is 597 deletions in 39 files, with 0 refused. The 20 files at 0 are fua_boss_pickup_material, fua_rescue_identifier, fua_trail_transparency, fua_waking_shadow, the 11 fub_* tests, fxh_net_read, fxh_thermal_read, flow_hand_ins, flow_sequence_pin, greybox_eradication and ground_slump_record. The glob `f*.gd g*.gd` also matches 59 files, so no file outside the `_test.gd` pattern is missed.
- Judge classes, from scripts/lib/comment-lines.mjs readComments over the 59 files: 597 other and 6 machine, with no existing quirk line. The machine lines are 4 `# smoke:` headers, all on line 1: fight_phases_test, flight_sites_test, flume_line_posture_test and fua_boss_pickup_failure_test. The other 2 are `# fast-lane sources: res://src/presentation/display.gd` on line 2 of flash_comfort_test and of frame_smoothing_test. Each is a single line with `extends SceneTree` next to it.
- `node scripts/strip-comments.mjs --candidates` over the 59 files gave 32 candidate lines in 17 files: first_warm 9 and 117, flash_rate_measure 7, fleet_rogue_hand 32, flight_sites 9 and 151, flourish 28, flume_line_posture 17 and 19, flume_post_walls 10, frame_log 6 and 11-13, frame_smoothing 13 and 121, fx_library 3, graphics_preset 4, grapple_muts 240/286/297/314, grapple_rigs 290/313/327/380/396/417/433, grapple_sluice_valve 15 and ground_slump_game 111.
- A wider quirk grep found what the candidate list misses: `git grep -n -i -P '#.*(jolt|solver|float32|glb|import|multimesh|thread|ResourceCache|physics server|audio clock|deferred|...)'` over the f and g tests gave 11 lines. A second grep, `'^\s*#.*(queue_free|deferred|next frame|freed|leak|cache|race|load)'`, gave 37 lines. Read in context, three more Godot main-loop notes turned up: field_tips_test.gd:88-89, first_steps_hook_test.gd:50-51 and find_in_fight_test.gd:63-64, about several physics ticks running before the next _process.
- Markdown line cites: `git grep -n -o -P '(?<![a-z0-9_])(f|g)[a-z0-9_]*_test\.gd(:|#L)[\d,-]+' ${T}` gave 4. They are boss-movement-build.md:115 (first_warm_test.gd:92), combat.md:312 (flash_comfort_test.gd:99), ui.md:55 (fleet_rogue_hand_test.gd:249) and world.md:67 (greybox_eradication_test.gd:269). All 4 pages are listed as frozen in scripts/ci/dated-records.json, and none of the cited lines is a comment. Nothing to edit.
- Prose about these comments: I grepped all 22 Markdown files that name an f or g test (by a name list built from `git ls-tree`) for the words comment, note, header or docstring near the name. The only hits are records (docs/decisions.tsv, the STRUCTURE-SWEEP M7 row, frozen survey combat.md, pool row LEAD-324). The live pages (BACKLOG, CUSTOMIZE, POLES-FLAILS, TESTING, park_dam.md, 2-park_flume.md, WORLD-FX.md, W1-138.md, brindlereel-coverage.md) name the tests only.
- DEVICES.md and CONTRIBUTING.md: 0 mentions of any f or g test.
- Who loads or reads f or g test text: `git grep -n -P 'res://tests/(f|g)[a-z0-9_]*_test\.gd' ${T} -- sketches/core-loop` gave 4 lines:
- ground_slump_clearance_game_test.gd:1 and slump_warning_foot_probe.gd:1 extend ground_slump_game_test.
- test_tool_owners_test.gd:16 allowlists `flourish_test.gd:_live`.
- tests/unit/bmb_seams_case.gd:48 allows `flume_line_posture_test.gd` the reach list [charging, charging].
Inside f and g, every get_file_as_string, FileAccess and SourceScan read hits src, json, user:// or tests/support, never a test.
- Scanner patterns before and after the strip: counts with `git grep -c -P` over the f and g files are equal for _rigid/_visual_root (0), _probe (0), the warden reach (2), the closed reach (6), screens._body (0), ._posture.posture (3), InputEventKey.new() (5), push_input (4), the seams setters (0), res://src (265), res://tests (63), res://tools (1) and preload|load( (315). So test_tool_owners_test and bmb_seams_case find the same entries. flume_line_posture's `other_base_charging` at line 18 sits in a comment and does not match WARDEN_REACH.
- Node readers: scripts/sketch-lint.test.mjs:1562 reads tests/find_in_fight_test.gd and expects baseline L15 = 1. I ran it on the stripped copy with `node --test --test-name-pattern find_in_fight scripts/sketch-lint.test.mjs`: 1 pass. sketch-fast.test.mjs:2120 writes its own fx_library_test.gd fixture and does not read the real file. Every other script mention of an f or g name is a fixture name.
- KNOWN-FAILING and QUARANTINE: 1 row, project-guide/handoff/KNOWN-FAILING.tsv:11, find_in_fight_test (flake, load). QUARANTINE has 0 rows. scripts/sketch-lint.baseline.json has 7 entries keyed by f or g files: field_tips, find_in_fight (2), fleet_rogue_hand, foreman_sync, fusion_pairing and grapple_muts. scripts/sketch-fast.timings.json is keyed by path and needs no edit.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` printed 11 of 1619 on the tip and exits 1. The rows are hero_assets, intro_lines (T35's, still on the tip), lore_unlock, screens_first_last, sitting_played_run, tally_look, title_thump, ui_caller_bubble, ui_corner_column, ui_lore_wiring and w46_hud_findings. No row is an f or g test, and after the simulated strip it still prints 11.
- Simulation in a scratch git copy:
- Commit 1, the 8 tags: 7 files, +8 and -19 lines. `node scripts/token-diff.mjs --base HEAD~1` printed identical, and the judge then counts 578 other, 8 quirk and 6 machine.
- Codemod: deleted 578 in 38 files. A second dry-run deletes 0.
- Net against the tip: 39 files, +14 and -632 lines. The +14 are the 8 tags and 6 lines that lost a trailing comment: grapple_muts_test.gd:297 `tip_local` and five `_sim` or `choose_class` lines.
- `node scripts/token-diff.mjs` printed identical. The judge leaves only quirk 8 and machine 6.
- `node scripts/sketch-lint.mjs --sketch core-loop` passed with 0 findings and the same baseline totals (L15=124, L16=112).
- `node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs` gave 42 of 42 passing.
- Picks with G52 (merged at aa192b249 on the tip): `node scripts/sketch-fast.mjs --base HEAD~2 --dry-run` in the scratch git copy selected 13 tests:
- the 8 ALWAYS tests: every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost and app_shell;
- 2 at tier 1, because they extend the skipped ground_slump_game_test: ground_slump_clearance_game_test and slump_warning_foot_probe;
- 3 canaries: enemy_catch_trap_asset_test, codex_coverage_test and presentation_random_lint_test.
It listed 38 changed tests as 'run as on the base (same code and smoke header), not run'.
- Overlap: no f or g file is owned by D17, T35, B14 or T36, all checked against their file lists. C30 (LEAD-386): `git grep -n -P 'DeathCause\.ROGUES|Rogue\.ROWS'` finds no f or g test except fleet_rogue_hand_test.gd:181-188, which loops over Rogue.ROWS for crew numbers. That is a plausible but not likely home for C30's equality check; its natural home is death_cause_test.gd, a d test that is T37's slice, or a tests/unit case. G59: 0 f or g lines with a trailing comment or space on `extends`. G60: scripts/check-agents.mjs and .claude/settings.json only. T37 is d, T39 is h, j and k, so neither shares a file.

**Parts.**
- **Commit 1: tag the 8 Godot quirk notes (no token change).** Make every edit with the file tools. Replace each old block below with one whole-line `# quirk: <sentence>.` at the block's own indent, and delete the rest of the block. Each tag must end in '.', or the judge keeps the next comment line.
- first_warm_test.gd:116-117 -> `# quirk: Godot's headless renderer cannot load a glb's meshes off the main thread, so a script stands in for the glb.`
- foley_audio_test.gd:66-68 -> `# quirk: Godot frees a freed player's playback only after the audio mix thread runs and the main loop collects it, so quitting first leaks the stream.`
- fx_library_test.gd:3-6 -> `# quirk: Godot's headless dummy renderer simulates no particles, so a one-shot drops emitting on its first processed frame and never emits finished.`
- ground_slump_game_test.gd:109-111 -> `# quirk: Godot's audio clock does not speed up with Engine.time_scale, so the downbeat is judged on the grid booked at the announcement.`
- ground_slump_game_test.gd:45, inside the lambda at three tabs -> `# quirk: Godot's physics server syncs a new collider only on a later physics step, so world updates freeze on the landing callback.`
- field_tips_test.gd:88-89 and first_steps_hook_test.gd:50-51 each get the same tag -> `# quirk: Godot can run several physics ticks before the next frame's _process, so the HUD's _process runs here by hand.`
- find_in_fight_test.gd:63-64, at column 0 above `var _drawn` -> `# quirk: Godot can run several physics ticks back to back before a frame's _process, so a close is read after a drawn frame.`
Tag nothing else. These candidates are stripped:
- The 11 grapple_muts and grapple_rigs Blender-to-Godot axis lines: the t.check labels at grapple_muts 254/279/307/331 and grapple_rigs 410/434 already name the Blender axis.
- The evidence-limit notes in fleet_rogue_hand 31-32, frame_log 11-13 and flourish 28: they describe what the test proves, not a workaround.
- first_warm 9, flash_rate_measure 7, flight_sites 9/151, flume_line_posture 17/19 ('driver' here is the game's driver), flume_post_walls 10 ('mesa' is terrain), frame_smoothing 13/121, graphics_preset 4, grapple_sluice_valve 15 and fua_boss_pickup_failure 15-16 (project code, not the engine).
Simulated result: +8 and -19 lines in 7 files, token-identical.
- **Commit 2: run the codemod.** From the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/f*_test.gd sketches/core-loop/tests/g*_test.gd`. The glob matches only top-level `_test.gd` files: no .uid files, and not slump_warning_foot_probe.gd. Expect 578 deleted in 38 files and 0 refused. Net against the tip: 39 files, +14 and -632 lines. The PR text gives the exact count. Leave the 4 line-1 `# smoke:` headers and the 2 line-2 `# fast-lane sources:` headers byte for byte; the judge keeps them. That includes fua_boss_pickup_failure's long parenthetical, since any edit changes the header G52 compares. No Markdown, script, baseline, timings or KNOWN-FAILING edit is needed.
- **Checks.** 1. `node scripts/strip-comments.mjs --dry-run <the same two globs>`: every total line reads 'would delete 0'.
2. `npm run check:token-diff -- --base origin/entropy/gate`: identical, exit 0.
3. `node scripts/sketch-fast.mjs --comment-readers`: the same 11 differing rows as on the base (or 10 once T35 lands), none of them an f or g test. Exit 1 is expected before and after.
4. `node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs` and `node --test --test-name-pattern find_in_fight scripts/sketch-lint.test.mjs`.
5. `npm run sketch:lint`: pass, with baseline totals L15=124 and L16=112 unchanged.
6. One plain `npm run sketch:fast -- --base origin/entropy/gate`. Expect 13 tests selected (the 8 ALWAYS tests, ground_slump_clearance_game_test, slump_warning_foot_probe and 3 canaries), with 38 listed under 'run as on the base'.
7. Start one extra `--test` call with `--base-check` at the same time (see focused_tests).

**Left, with reasons.**
- The 4 survey line cites (boss-movement-build.md:115, combat.md:312, ui.md:55, world.md:67): those pages are listed as frozen in scripts/ci/dated-records.json, and none of the cited lines is a comment.
- The wording of the 4 `# smoke:` headers and 2 `# fast-lane sources:` headers: the judge keeps them, and trimming one changes what G52 compares, so the test would run again.
- The 20 f and g files where the dry-run deletes 0 (fua_* except pickup_failure, the fub_* tests, the fxh_* tests, flow_hand_ins, flow_sequence_pin, greybox_eradication, ground_slump_record): there is nothing to edit.
- The find_in_fight_test row in KNOWN-FAILING.tsv: its code is unchanged and the flake is about load. A red in the extra call gets a rerun alone before anyone calls it red.
- sketch-fast.test.mjs's --comment-readers CLI test: 11 rows still differ and none is an f or g test, so this slice does not flip the exit status.
- The sketch-fast.timings.json rows and the sketch-lint baseline: keyed by path, and the totals are unchanged.
- The pool.tsv and units.tsv records for LEAD-170 are the Gate's to update after the merge.

**Done looks like.** The 39 changed f and g test files hold no comment except:
- the 4 line-1 `# smoke:` headers and the 2 line-2 `# fast-lane sources:` headers, byte for byte as on the tip;
- 8 new one-sentence `# quirk:` tags, in first_warm, foley_audio, fx_library, ground_slump_game (2), field_tips, first_steps_hook and find_in_fight.

The checks agree:
- `check:token-diff` prints identical.
- The codemod dry-run over the slice deletes 0, and the judge counts only quirk 8 and machine 6.
- `--comment-readers` lists no f or g row.
- `sketch:lint` passes with L15=124 and L16=112.
- The plain sketch:fast picks 13 tests and lists 38 as run as on the base, and is green.
- The extra `--base-check` call over the 7 tagged tests is green, or red on the base too.
- CI is green.

A draft PR against entropy/gate, titled 'T38: the top-level tests starting with f and g lose their explanatory comments', gives the exact deletion count (578 by the codemod after 19 lines folded into the 8 tags; 632 removed and 14 added against the tip), the 8 tags with their reasons, and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/f*_test.gd sketches/core-loop/tests/g*_test.gd (every file 'would delete 0')
- npm run check:token-diff -- --base origin/entropy/gate (identical, exit 0)
- node scripts/sketch-fast.mjs --comment-readers (no f or g row; 11 differing rows on this tip, 10 after T35)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs
- node --test --test-name-pattern find_in_fight scripts/sketch-lint.test.mjs (reads find_in_fight_test.gd and expects L15 baseline 1)
- npm run sketch:lint (L15=124, L16=112 unchanged)
- npm run sketch:fast -- --base origin/entropy/gate (plain; with G52 it selects 13: the 8 ALWAYS tests, ground_slump_clearance_game_test and slump_warning_foot_probe at tier 1, and the canaries enemy_catch_trap_asset_test, codex_coverage_test and presentation_random_lint_test)
- npm run sketch:fast -- --base origin/entropy/gate --base-check --test first_warm_test --test foley_audio_test --test fx_library_test --test ground_slump_game_test --test field_tips_test --test first_steps_hook_test --test find_in_fight_test (extra, started together with the plain call; the 7 tagged files, which G52 skips; about 75 s serial by sketch-fast.timings.json; find_in_fight_test is a KNOWN-FAILING flake, so a red gets a rerun alone)

**Risks.**
- The quirk calls are judgement. ground_slump_game_test.gd:45 (physics server collider sync) is the weakest of the 8: if a reviewer judges it a note about the project, strip it and expect 579 deletions. Tagging too much leaves notes the final no-list lint rule must keep; tagging too little loses a reason a later writer could delete code over (for example the hand-run hud._process in field_tips and first_steps_hook).
- A tag that does not end in '.', '!' or '?' makes the judge keep the next comment line without saying so. The writer must confirm with the dry-run (0) and with the judge counts (quirk 8, machine 6, other 0).
- C30 might put its rogue-id equality check in fleet_rogue_hand_test.gd, which loops over Rogue.ROWS at :181-188 and loses 19 comment lines here. If C30's brief names that file, either order merges. Whichever lands second merges origin/entropy/gate and, for T38, reruns the codemod, which is idempotent. Never resolve a conflict by keeping old comment lines. Better: point C30 at death_cause_test.gd or a tests/unit case. death_cause_test.gd is T37's file, so then C30 and T37 must be ordered instead.
- find_in_fight_test is a load flake in KNOWN-FAILING.tsv. In the extra call it may go red under load without any fault in this change; rerun it alone.

**Not settled.**
- I did not run Godot. Token identity, the G52 picks and the lint and Node results come from Node runs on scratch copies of fa8e6dcb1. every_script_compiles_test in the plain call is the parse proof.
- The quirk sentences are proposals. Reviewers may disagree on the physics-tick notes (field_tips, first_steps_hook, find_in_fight) and on ground_slump_game:45.
- I checked Markdown cites by the forms `name_test.gd:N` and `#LN`, and by comment, note and header wording near a test name. A prose cite of an f or g comment written another way could have slipped through; none was found.
- C30's file list is not written yet, so the fleet_rogue_hand_test.gd overlap is a possibility, not a fact.
- The comment-reader count of 11 on this tip includes intro_lines_test, which T35 clears when it lands. The f and g slice adds and removes no row either way.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- Pages that cite these tests and that the scope's count of 22 Markdown pages left out. Found with `git grep -l -P '\b(<59 f and g test names>)\b' fa8e6dcb1`, which gave 36 files outside the slice. None of them breaks. sketches/core-loop/DESIGN-NOTES.md:3053 and :3056 cite `frame_smoothing_test` FS-5 and FS-6. Those ids live in the t.check labels at frame_smoothing_test.gd:54-75, so they survive the strip. The comment lines at :7, :67 and :70 also say FS-5 and FS-6 and are deleted. DESIGN-NOTES.md:2805 cites glyph_device_test S4-4, which also lives in labels at :166-176. The comment at :16 goes. DESIGN-NOTES.md is frozen in dated-records.json:29. research/comps/W13-INTEGRATION.md and W13-INTEGRATION-3.md, and the frozen surveys core.md, sound.md, tools-tests.md, visuals-fx.md and visuals-meshes.md, give test names only. Nothing to edit.
- Comments in three tests outside the slice name f and g tests: machine_fx_test.gd:5 (fx_library_test), victory_sites_test.gd:5 (flight_sites_test) and w50_pockets_w2w3_test.gd:11 (first_win_secrets_test). They are other slices' comments and are harmless.
- Source scanners the scope did not name, all checked and all unaffected. unit/code_citations_case.gd has MIN_CITATIONS 230, but it counts citations only on the CITING park pages and JSON. Its symbol lookup `(?m)^[^#\n]*\b<name>\b` already ignores comment lines. combat_helper_owners_case.gd, mesh_fx_owners_case.gd and world_reach_ins_case.gd scan res://tests, but a grep of f and g comment lines for their patterns gave 0 hits: has_method, CONTACT_KINDS, special_tell, ultimate._, the RETIRED names, the HERO_ALIASES, PlayerFx. and the WARDEN_MOVED names. scripts/ui-audit.mjs `read` scans guard tests for UF-\d+, and f and g have 0. scripts/gate/shard.mjs:65 calls isBot, which reads only `# smoke: bots` in the first 5 lines, and every f or g smoke header is line 1 and kept.

**Claims in the scope that are wrong.**
- The base is out of date. fa8e6dcb1 is no longer the gate tip: origin/entropy/gate is at a3d255010, where T35 (322eb8c43) and T36 (faccc78d2) have landed. On a3d255010 `--comment-readers` prints 10 of 1619 (intro_lines is gone), not 11. The f and g dry-run still reads 597 in 39. No f or g test changed between the two tips.
- One detail is wrong: the 6 code lines that lose a trailing comment are grapple_muts tip_local, choose_class(0), _sim(30), the `mid_spot` var, _sim(25) and _sim(6). They are not 'five _sim or choose_class lines'.
- The C30 overlap claim is wrong. LEAD-386, C30's own row, names `tests/table_invariants_test.gd` (`_rogues_are_bosses`) or `tests/dev_boundaries_owners_test.gd`, not fleet_rogue_hand_test.gd. C30 therefore cannot touch a T38 file. If C30 picks dev_boundaries_owners_test.gd, a d test, it overlaps T37, not T38.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** Keep the plan as scoped: 8 quirk tags in commit 1, then the codemod in commit 2, with no edits outside the 39 test files. The only change is to cut the branch from the current gate tip a3d255010, not fa8e6dcb1. I reproduced the scope's figures on a scratch copy: 597 deletions in 39 files with 0 refused; +6 and -632 lines without the tags; token-diff identical; sketch-lint passes with L15=124 and L16=112; the find_in_fight sketch-lint.test passes 1 of 1; and the sketch-fast dry-run selects 13 tests, with 38 listed as run as on the base. A reviewer might argue for one more quirk tag, the Blender-to-Godot axis note at grapple_rigs_test.gd:327/380. Stripping it is right: the note at :327 contradicts the code below it, which uses (cos, 0, sin) where the note says (cos, sin, 0), and the check labels at :290/:396/:417 already name both axes. The extra `--base-check` call over the 7 tagged files is optional, because the change is token-identical. Keep it as cheap insurance in the T35 style.

**What the brief must carry.**
- Base: the current origin/entropy/gate tip a3d255010c0197d0c9f95e4b4d0d10ea2de4103d, or newer. It contains the merges of G52 (aa192b249), T35 and T36. Confirm with `git rev-parse HEAD` before the first write. On that base, expect `--comment-readers` to print 10 of 1619 before and after the change (exit 1 both times, with no f or g row), not 11.
- C30's pool row (LEAD-386) names table_invariants_test.gd or dev_boundaries_owners_test.gd, so T38 and C30 share no file. Drop the fleet_rogue_hand_test ordering note. If dev_boundaries_owners_test.gd is chosen, C30 must be ordered against T37 instead.
- Of the 6 code lines that lose a trailing comment, the grapple_muts_test.gd ones are tip_local and mid_spot. The rest are choose_class(0), _sim(30), _sim(25) and _sim(6). The writer leaves the code part of each line unchanged.
- DESIGN-NOTES.md:2805/3053/3056 cite glyph_device S4-4 and frame_smoothing FS-5 and FS-6 by check id, and those ids stay in the t.check labels. The comment lines at frame_smoothing_test.gd:7/67/70/100/104/120/130 and glyph_device_test.gd:16 may go. The page is frozen; do not edit it.
- Do not tag the grapple_rigs or grapple_muts Blender-axis notes. The note at grapple_rigs_test.gd:327 contradicts its code, and the check labels already name the axes.
