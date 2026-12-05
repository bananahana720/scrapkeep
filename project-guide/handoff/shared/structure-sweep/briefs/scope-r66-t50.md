# Scope of unit T50, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T50: the top-level tests whose names start with w1, w4 or w5 (sketches/core-loop/tests/w1*_test.gd, w4*_test.gd, w5*_test.gd; 37 files, 33 of them changed) keep only the comments the comment rule allows. This is the next slice of LEAD-170, built the same way as T44. It also pins the `--comment-readers` CLI test to exit 0, which the LEAD-170 row asks of the slice that clears the last row.

**Why.** At tip 4e08355ba, the codemod would delete 1084 comment lines in 33 of the 37 files, with 0 refused. The four files it leaves unchanged are w45_perf_audit_unit4, w45_perf_cpu_unit2, w45_perf_gpu_unit1 and w50_systems_opt_regression. The task's "33 files" counts only the changed files: the three globs match 37.

The slice clears the last `--comment-readers` row in the repo. At the tip the command prints "1 of 1619" and exits 1 (`DIFFERS tests/w46_hud_findings_test.gd names same batch false/true guard false/false`). After the strip it prints "0 of 1619" and exits 0; I checked this on a scratch git copy.

The row comes from the word 'cold' in the comments at w46_hud_findings_test.gd:166-167 ("its cold open card", "skip the cold open"). Those lines match BATCH_SOLO's `\b(warm|hitch|cold)\b` in scripts/lib/godot-test-runner.mjs, so `batchableText(raw)` is false while `batchable(source)`, which reads `codeOf`, is true. The batcher already reads `codeOf` (`batchable`, godot-test-runner.mjs:177-178) and the picker already reads `codeOfFile`. The test is therefore batched and picked today exactly as it will be after the strip. The strip only makes the raw text agree with what both tools already read.

The slice needs one quirk tag and no Markdown edit. Nothing outside the slice reads these comments. One writer can do it in one session: it is the size of T44 (1052 lines in 58 files).

**Files it would change.**
- sketches/core-loop/tests/w12_ground_route_proof_test.gd
- sketches/core-loop/tests/w1_stall_replay_test.gd
- sketches/core-loop/tests/w45_cannon_relics_test.gd
- sketches/core-loop/tests/w45_combat_feel_test.gd
- sketches/core-loop/tests/w45_combat_formal_fixes_test.gd
- sketches/core-loop/tests/w45_evolutions_test.gd
- sketches/core-loop/tests/w45_exploration_test.gd
- sketches/core-loop/tests/w45_neon_hardening_test.gd
- sketches/core-loop/tests/w45_perf_hud_unit3_test.gd
- sketches/core-loop/tests/w45_plate_seat_test.gd
- sketches/core-loop/tests/w45_tally_relics_test.gd
- sketches/core-loop/tests/w45_tarn_relics_test.gd
- sketches/core-loop/tests/w45_verb_items_test.gd
- sketches/core-loop/tests/w45_visual_flair_test.gd
- sketches/core-loop/tests/w45_w23_scalability_test.gd
- sketches/core-loop/tests/w45_weapon_items_test.gd
- sketches/core-loop/tests/w46_a1_audio_test.gd
- sketches/core-loop/tests/w46_hud_findings_test.gd
- sketches/core-loop/tests/w47_e2_swatter_boom_tender_netcaster_jolt_layer_test.gd
- sketches/core-loop/tests/w47_h1_heroes_test.gd
- sketches/core-loop/tests/w47_h2_heroes_test.gd
- sketches/core-loop/tests/w50_3d_assets_test.gd
- sketches/core-loop/tests/w50_all_worlds_map_standard_test.gd
- sketches/core-loop/tests/w50_isaac_economy_test.gd
- sketches/core-loop/tests/w50_isaac_parts_test.gd
- sketches/core-loop/tests/w50_isaac_relics_test.gd
- sketches/core-loop/tests/w50_map_w1_roboquest_test.gd
- sketches/core-loop/tests/w50_map_w2_roboquest_test.gd
- sketches/core-loop/tests/w50_map_w3_roboquest_test.gd
- sketches/core-loop/tests/w50_player_systems_test.gd
- sketches/core-loop/tests/w50_pockets_w2w3_test.gd
- sketches/core-loop/tests/w50_story_arcs_test.gd
- sketches/core-loop/tests/w50_ui_stage_d_test.gd
- scripts/sketch-fast.test.mjs

**Searches it ran.**
- Method: all Node runs were on a scratch git copy of tip 4e08355ba without binary assets. The copy is at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t50/repo, with the probe checkout's node_modules linked in. Every repository read was `git -C <probe> show/grep ${TIP}`.
- Slice size: `git ls-tree --name-only ${TIP} sketches/core-loop/tests/ | grep -P 'tests/w[145][^/]*_test\.gd$'` printed 37 (2 w1, 22 w4, 13 w5). Every other w1/w4/w5 entry is a .gd.uid file.
- Codemod: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd` exited 0 with no refused line. Field 5 of its 37 per-file `total` lines adds up to 1084 deletions in 33 of 37 files. The tool prints no grand total. Largest files: w45_plate_seat 78, w50_isaac_parts 74, w45_evolutions 51, w47_h2_heroes 51.
- Judge: a scratch script that imports readComments from scripts/lib/comment-lines.mjs counted 1084 other (1068 whole-line, 16 trailing), 3 machine and 0 quirk over the 37 files. The 3 machine lines are `# smoke:` headers: w1_stall_replay_test.gd:1 (`# smoke: solo timeout=180s ...`), w45_exploration_test.gd:2 (`# smoke: solo timeout=300s ...`) and w45_plate_seat_test.gd:2 (`# smoke: timeout=300s ...`).
- Marker-shaped lines: `grep -n -P '#\s*(smoke|lint|fast-lane|quirk)\b|# --- '` over the 37 files found only those 3 smoke headers. It found no `# smoke:` below line 5, no `# lint:`, no `# fast-lane sources:`, no `# quirk:`, and no `# --- P-C` or `# --- end` marker. It also found 79 plain `# --- <section> ---` dividers in 13 files; pilot_blocks.gd reads only P-C and end markers, so the judge calls them other.
- BATCH_SOLO words in comments, scanned with the runner's own regex: only w46_hud_findings_test.gd:166 and :167 ('cold'). No other slice file matches anywhere.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` printed 'comment readers: 1 of 1619' and exited 1 on the tip. On the stripped copy it printed '0 of 1619' and exited 0.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the 37 files gave 9 lines: w45_evolutions:44, w45_neon_hardening:23, w45_visual_flair:42 (evidence limits); w45_plate_seat:450 ('driver' means the game's rig); w46_a1_audio:231 and :388 (project audio facts); w46_hud_findings:109 and :111; w50_story_arcs:4. A wider grep of the comments for godot, engine, jolt, float, multimesh, dummy, thread, headless, driver, platform, leak, frame, tick, load, hang and similar words added nothing that is an outside quirk.
- Existing tags: `git grep -c -P '# quirk:'` gave 164 lines in 129 files. The precedents that fit w46 109-111 are field_tips_test.gd:68, first_steps_hook_test.gd:46, find_in_fight_test.gd:44, ui_skill_bar_test.gd:44, hit_stop_ticks_test.gd:20 and line_sound_test.gd:323, each tagging 'Godot can run several physics ticks before the next frame's _process' in a test.
- Line-number cites: `git grep -n -o -P '(?<![a-z0-9_])w[145][a-z0-9_]*_test\.gd(:|#L| line | lines )[\d,\-–]+'` over the repo, excluding sketch-lint.test.mjs, gave 3: boss-movement-build.md:308 (w50_isaac_economy_test.gd:136-137), ui.md:55 (w50_ui_stage_d_test.gd:24) and visuals-meshes.md:267 (w50_3d_assets_test.gd:259-269), with the same range also at visuals-meshes.md:86. All three pages are in scripts/ci/dated-records.json as frozen survey records, so they are left alone.
- Code readers: `git grep -n -P 'res://tests/w[145][a-z0-9_]*_test\.gd'` gave 1, w1_stall_replay_test.gd:50, which launches itself as a child. No other test preloads a slice test, so the plain pick adds no readers.
- Prose cites: a case-insensitive `git grep -i -P` for a w1/w4/w5 test name within 100 characters of comment, note, header, docstring, marker, says or dated (either order) over *.md, *.tsv, *.mjs, *.gd and *.json gave 2 hits: STRUCTURE-SWEEP.md:454 and units.tsv:258. Both are the T44 record line ('--comment-readers now lists only w46_hud_findings_test'), and neither reads a comment.
- Other mentions in Markdown: PILOT-CADENCE.md and the scrapkeep-verify-formal references name w50_isaac_parts_test, w45_combat_formal_fixes_test (with its function names _test_es2_/_test_es3_), w47_h2_heroes_test and w46_hud_findings_test by name or function only.
- Verbatim reuse: I took the middle 36 characters of each deleted comment line of 50 or more characters, leaving out the ------ dividers (857 pieces). A substring search over the 1357 .md, .tsv, .json and .mjs files outside tests gave 0 hits.
- Script mentions: `git grep -c -P '(?<![a-z0-9_])w[145][a-z0-9_]*_test\b'` over scripts, tools, tests/support, tests/unit and .github gave sketch-fast.timings.json 23, sketch-lint.baseline.json 11 (path-keyed L15 and L19 entries) and gate/model-receipts.mjs 1 (names w45_combat_formal_fixes_test in a receipt string). None reads a comment.
- KNOWN-FAILING.tsv: 0 rows for slice tests. tests/QUARANTINE.tsv: 0 rows.
- Godot scanners rooted at res://tests: `git grep -l -P 'res://tests/?"|"res://tests"|DirAccess\.(open|get_files_at)\("res://tests'` printed the same 7 Godot files as in T44's scope: every_script_compiles_test, test_tool_owners_test, and the unit cases bmb_seams_case, code_citations_case, combat_helper_owners_case, mesh_fx_owners_case and world_reach_ins_case, plus tools/blender/dig_stone/verify.py. `git grep -P 'w[145][a-z0-9_]*_test'` over the first two and tests/unit printed 0, so no allow-list names a slice test.
- Simulation on the scratch git copy:
- - Commit 1 (the tag) gave 1 file, +1/-3.
- - Commit 2 (the codemod) deleted 1081 lines in 33 of 37 files with 0 refused; `git diff --shortstat` showed 33 files, 16 insertions (the trailing comments) and 1211 deletions. The branch against the base is 33 files, 17 insertions, 1214 deletions. A second dry-run deleted 0.
- - `node scripts/token-diff.mjs --base HEAD~2` printed 'token-diff: identical'.
- - The judge counted machine 3 and quirk 1, the tag landing at w46_hud_findings_test.gd:87. `git grep -h -P '^\s*#'` over the three globs printed 4 lines, against 1071 on the base.
- - sketch-lint passed on base and head with the same counts (L15=124, L16=112, L19=49), and `--write-baseline` left no diff.
- - `node scripts/sketch-fast.mjs --base HEAD~2 --dry-run` selected 11 tests, 0 solo: the 8 always tests and the 3 canaries enemy_catch_trap_asset, codex_coverage and presentation_random_lint. It listed all 33 changed tests as running as on the base. With commit 3 it reports 34 changed paths (1 node).
- - With commit 3, `node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs` passed 163 of 163.
- - Planted case: appending `# cold` to w45_perf_gpu_unit1_test.gd turned the pinned CLI test red with 'AssertionError ... DIFFERS tests/w45_perf_gpu_unit1_test.gd names same batch false/true'.
- - `node scripts/ci/format-changed.mjs --base HEAD~1` passed on the pin line.
- The existing CLI test: scripts/sketch-fast.test.mjs:206-223 ends with `assert.equal(run.status, Number(total[1]) === 0 ? 0 : 1);` (line 222), so it already passes with exit 0. `git grep -n 'w46_hud_findings'` outside the file found only sketch-fast.timings.json:1329, and nothing pins '1 of 1619'.

**Parts.**
- **Pin first (no commit).** 1. `ls sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd | wc -l` must print 37.
2. On the base, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd` must exit 0 with no refused line. Field 5 of its per-file `total` lines must add up to 1084 in 33 of 37 files.
3. `node scripts/sketch-fast.mjs --comment-readers` must print '1 of 1619' (the w46_hud_findings_test row, batch false/true) and exit 1.
- **Commit 1: one quirk tag in w46_hud_findings_test.gd (file edit tool, find the lines by their text).** Directly above `func _press(action: String, ticks := 1) -> Array:` are four top-level comment lines (109-111 are the three after the first):
- line 108: `# Presses `action` as a player does, holds it `ticks` physics ticks and lets go: the refusals heard.`
- line 109: `# The engine takes in input once a frame, and a loaded machine runs several physics ticks in one`
- line 110: `# frame, so each edge waits a frame before the ticks are counted: a press and its release never`
- line 111: `# reach the engine together, where the press would not be seen.`

Replace lines 109-111 with one whole line at column 0: `# quirk: Godot flushes parsed input once a frame and can run several physics ticks in that frame, so each key edge waits a frame before its ticks count.` Leave line 108 for the codemod. Expect 1 file, +1/-3.

Why a tag: the code below (`await process_frame` between each `_act` edge and the tick count) works around Godot's per-frame input flush and its packing of several physics ticks into one frame under load. Six earlier slices tagged the same engine behaviour in tests (field_tips_test.gd:68, first_steps_hook_test.gd:46, find_in_fight_test.gd:44, ui_skill_bar_test.gd:44, hit_stop_ticks_test.gd:20, line_sound_test.gd:323).

Tag nothing else. Strip these instead:
- the 'Evidence limit' lines in w45_evolutions:44, w45_neon_hardening:23 and w45_visual_flair:42 (project evidence limits);
- w46_a1_audio:231, :237 and :388 (project audio facts);
- w45_plate_seat:61 and :450 (the project's own settle count and rig);
- w50_story_arcs:4;
- every other candidate.
- **Commit 2: run the codemod over the slice.** From the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd` (three separate glob arguments, no exclusions).

Expected:
- 1081 deletions (1084 less the 3 lines the tag replaced) in 33 of 37 files, with 0 refused. The real run's count is field 4 of the `total` lines.
- `git diff --shortstat HEAD~1`: 33 files, 16 insertions (the 16 trailing comments in w50_isaac_economy and w50_isaac_parts, whose code stays), 1211 deletions.
- Branch against the base: 33 files, 17 insertions, 1214 deletions.
- A second dry-run deletes 0.

The strip also removes the 79 plain `# --- ... ---` dividers and the two 'cold' lines at w46_hud_findings_test.gd:166-167.

Leave the 3 `# smoke:` headers byte for byte (w1_stall_replay:1, w45_exploration:2, w45_plate_seat:2): the runner's isBot and timeout reading and sketch-fast's header comparison read them, and two say `solo`.

Afterwards, a scratch script under artifacts/local/ that imports readComments must count quirk 1 and machine 3 over the 37 files. `git grep -h -P '^\s*#' -- 'sketches/core-loop/tests/w1*_test.gd' 'sketches/core-loop/tests/w4*_test.gd' 'sketches/core-loop/tests/w5*_test.gd'` must print 4 lines (1071 on the base). `node scripts/sketch-fast.mjs --comment-readers` must print '0 of 1619' and exit 0.
- **Commit 3: the --comment-readers CLI test expects exit 0 (scripts/sketch-fast.test.mjs, one line).** In the test 'the --comment-readers mode prints one row a test and refuses another argument', replace `  assert.equal(run.status, Number(total[1]) === 0 ? 0 : 1);` with `  assert.equal(run.status, 0, rows.filter((line) => line.startsWith("DIFFERS")).join("\n"));`.

What it changes: the test always read the live tree, so the old ternary covered only whichever branch the tree gave. After commit 2 the tree gives 0, and the pin turns LEAD-200's measurement into a guard until LEAD-170's no-list lint slice lands; the LEAD-170 row names exactly this edit. The exit-1 path stays covered by the unit test of commitReadersReport's DIFFERS counting at sketch-fast.test.mjs:151-185.

The pin must land after commit 2 (on the base it is red: w46 DIFFERS), so no commit is red. Show it red on a planted case: append a line `# cold` to any slice test in a scratch copy, run the test, see the 'DIFFERS ... batch false/true' assertion fail, then discard the change. The line is 96 characters and passes format-changed. Run `npm run lint:js`.

If the Gate prefers T50 to stay comment-only, drop this commit. The existing ternary already passes with exit 0, so nothing breaks either way.

**Left, with reasons.**
- The three `# smoke:` headers (w1_stall_replay_test.gd:1, w45_exploration_test.gd:2, w45_plate_seat_test.gd:2), wording included. The runner reads them (isBot, timeout, `solo`), and an edit would make sketch-fast treat those tests as changed.
- The line cites boss-movement-build.md:308 (w50_isaac_economy_test.gd:136-137), ui.md:55 (w50_ui_stage_d_test.gd:24) and visuals-meshes.md:86 and :267 (w50_3d_assets_test.gd:259-269). All three pages are frozen in scripts/ci/dated-records.json, and the cites already drifted at the tip.
- Every Markdown page. STRUCTURE-SWEEP.md:454 and units.tsv:258 (the T44 record line naming w46_hud_findings_test) are records. The Gate updates the LEAD-170 row and the round record after the merge, including that `--comment-readers` is now 0.
- scripts/sketch-fast.timings.json and scripts/sketch-lint.baseline.json, which are path-keyed (L15 entries for 7 slice files, L19 entries for 4). The writer still runs `--write-baseline` and confirms no diff; my simulation left none.
- The `--comment-readers` mode itself in scripts/sketch-fast.mjs. Once every row reads the same and the no-list lint lands, the mode and its tests can be deleted, but that belongs to LEAD-170's lint slice, not this one.
- The 4 slice files the codemod leaves unchanged (w45_perf_audit_unit4, w45_perf_cpu_unit2, w45_perf_gpu_unit1, w50_systems_opt_regression) stay byte for byte.
- gate/model-receipts.mjs:254 names w45_combat_formal_fixes_test in a receipt string and reads no comment.

**Done looks like.** - The codemod deleted 1081 lines in 33 of 37 files with 0 refused, and its dry-run over the three globs now deletes 0.
- The branch against the base shows 33 files, +17/-1214 for commits 1-2, plus 1 file +1/-1 for commit 3.
- The judge counts quirk 1 (w46_hud_findings_test.gd:87 after the strip) and machine 3.
- `npm run check:token-diff -- --base <base>` prints identical.
- `node scripts/sketch-fast.mjs --comment-readers` prints 'comment readers: 0 of 1619 tests read differently once their comments are gone' and exits 0.
- The pinned CLI test passes, and the writer has shown it red on a planted `# cold` comment.
- sketch-lint passes with L15=124, L16=112 and L19=49 unchanged, and `--write-baseline` leaves no diff.
- The plain sketch:fast picks 11 Godot tests: the 8 always tests (every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost, app_shell) and the 3 canaries (enemy_catch_trap_asset, codex_coverage, presentation_random_lint), plus the Node tests that sketch-fast.test.mjs reaches. It lists 33 changed tests as running as on the base.
- No Markdown page changes, no comment is added apart from the one tag, and CI is green.
- A draft PR against entropy/gate titled 'T50: the top-level w1, w4 and w5 tests lose their explanatory comments' gives the deletion count, the tag, the comment-readers result (1 to 0) and the token-diff result.

**Focused tests.**
- ls sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd | wc -l   (37)
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/w1*_test.gd sketches/core-loop/tests/w4*_test.gd sketches/core-loop/tests/w5*_test.gd   (base: 1084 in 33 of 37, 0 refused; head: 0)
- npm run check:token-diff -- --base origin/entropy/gate   (identical)
- node scripts/sketch-fast.mjs --comment-readers   (base: 1 of 1619, exit 1; head: 0 of 1619, exit 0)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs   (163 pass on the stripped scratch copy with the pin)
- npm run lint:js and node scripts/ci/format-changed.mjs --base origin/entropy/gate   (commit 3 touches a .mjs file)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate   (plain, no --test; 11 Godot tests, 0 solo, plus the Node tests sketch-fast.test.mjs reaches)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test w46_hud_findings_test   (extra call, about 12.9 s by timings.json; the tagged file and the comment-reader row, which the plain call does not run)
- npm run sketch:lint   (pass; L15=124, L16=112, L19=49 unchanged) and node scripts/sketch-lint.mjs --sketch core-loop --write-baseline   (no diff)
- npm test

**Risks.**
- The tag must stay one whole line at column 0 that starts with `# quirk: ` and ends in '.', or the judge reads the next comment line as part of the quirk. Line 108 (the docstring above it) must stay a separate line the codemod deletes. After commit 2, check quirk 1 and machine 3.
- The quirk call is judgement. The input flush and the packing of ticks into one frame are documented engine behaviour, but six earlier test slices tagged the same behaviour, so I follow that precedent. If the Gate rules it documented and not a quirk, skip commit 1: the codemod then deletes 1084 in 33 files, the judge counts quirk 0 and machine 3, and `--comment-readers` still goes to 0.
- Commit 3 makes the Node suite red whenever any test's raw text and code view pick or batch differently. A future `# quirk:` tag containing 'warm', 'cold' or 'hitch', or naming a file path, would trip it even though the batcher reads `codeOf`; look_after_warm_test.gd:3's tag already holds 'warm' and reads the same only because its code says 'warm' too. Rewording that tag, or deleting the mode in the lint slice, would be the answer then.
- The globs depend on today's file names. If another unit adds a w1/w4/w5 test first, the counts change. Confirm `ls` prints 37 first.
- The 22 slice tests without a timings.json entry (mostly w50) are not run by any call. Token-diff identity is their proof, as in T44.
- sketch:fast took 17 to 35 minutes on this Mac on 4 December 2026, mostly waiting for a slot. Start the plain call and the extra call from one script file so they queue side by side.

**Not settled.**
- I did not run Godot. Every figure comes from Node runs on a scratch git copy of 4e08355ba without binary assets. The plain call's every_script_compiles_test and unit_suite_test, and the extra w46_hud_findings_test call, give the first Godot proof.
- Whether the Gate wants commit 3 (the exit-0 pin) in T50. It is one line, the LEAD-170 row plans it, and it is verified green on head and red on a planted case. It touches scripts/sketch-fast.test.mjs, which I could not confirm is outside G63's scope; G63's lead LEAD-400 points at tools/kinetic_sheet_capture.gd and its test.
- File-level overlap with the in-flight units: none. T47 owns we*/wo*, T49 owns park_r to park_z, and G61 owns tree_bot_test, tree_bot_later_seeds_test and scripts/sketch-nightly.mjs (with its test).
- File-level overlap with the round-66 candidates: none on the 33 test files. T51 is park_h to park_p, trees, table_invariants, test_batch_reset_test and boss.gd. D20 and D21 are PILOT-CLIPS, MOTION-SPEC and CUSTOMIZE, none of which names a w1/w4/w5 test. G63 is tools/kinetic_sheet_capture.gd and its test, G64 is the audio gate script, T52 is balance_report and outfit_art_test, and C31 is _reenter_space and a Rogue.MODELS test. The only possible shared file is scripts/sketch-fast.test.mjs (commit 3), if a G63 or G64 brief adds a case there. In that case, land T50 first or drop commit 3; the edits would sit in different test blocks.
- Any landing order works for the 33 test files. T47, T49 and T51 only remove comments, and their files already read the same, so `--comment-readers` stays at 0 whichever lands first. The writer still reruns it after merging the tip.
- I checked prose cites by line-number forms, by the words comment, note, header, docstring, marker, says and dated near a test name, and by a verbatim 36-character match (857 pieces, 0 hits). A page that paraphrases a deleted comment without any of these cues could have been missed, but none would be a reader.
- The w12_ground_route_proof_test header documents the `-- --blocked` control argument, and the strip deletes it. The code still reads the argument. I found no page that documents it elsewhere; it is not a reader, so it is not left.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The scope says the exit-1 path 'stays covered by the unit test of commitReadersReport's DIFFERS counting at sketch-fast.test.mjs:151-185'. The function is commentReadersReport, and that unit test covers only the `differ` count. Nothing tests the mapping `process.exitCode = report.differ === 0 ? 0 : 1` at scripts/sketch-fast.mjs:2378. Once the strip lands, no test reaches exit 1, with or without the pin. This is not a weakening the pin causes, because the old ternary also covers only whichever branch the live tree gives. It is minor, since LEAD-170's lint slice plans to delete the mode.
- The scope implies the pin guards only top-level tests. It guards every rowed file: commentReaders rows every `^tests/.+\.gd$` file (support, unit and doubles included) and reads the disk through walk() at scripts/sketch-fast.mjs:347, untracked files included. The scope's risk note covers the 'warm/cold/hitch' half but not the folder breadth or the disk read. This does not break the plan.

**Overlap with the unit in flight.**
- None at file level with T47 (we*/wo*), T49 (park_r to park_z) or G61 (tree_bot tests, sketch-nightly.mjs and its test).
- None with the round-66 candidates on the 33 test files. D20 and D21's pages (design-v3/PILOT-CLIPS.md, design-v3/CUSTOMIZE.md, docs/art/reference/MOTION-SPEC.md) name no w1, w4 or w5 test (0 hits each). G63 (LEAD-400) is tools/kinetic_sheet_capture.gd and tests/kinetic_sheet_capture_test.gd. G64 (LEAD-392) is scripts/audio-gate.mjs. C31's tag goes in src/combat/combat.gd, which the comment-readers rows never cover, and its MODELS check lands beside C30's, not in a slice file.
- The one possible shared file is scripts/sketch-fast.test.mjs (commit 3), and only if a G63 brief adds a picker case there. Land T50 first, or drop commit 3.
- Order note: after T50's pin lands, T51 and every later tests slice changes only .gd files, so its sketch:fast node lane does not run sketch-fast.test.mjs, but npm test and CI do. If a later slice adds a `# quirk:` tag with warm/cold/hitch/get_ticks_/OS.execute or names a res:// path, CI goes red there. That is the intended guard, but those writers must be told.

**The plan the check recommends.** The scope holds. I found no plan that leaves less code. I checked it on my own scratch git copy of 4e08355ba at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/v50/repo:
- 37 files match the three globs.
- The dry-run deletes 1084 in 33 of 37 files, with 0 refused.
- `--comment-readers` on the base prints 1 of 1619 (w46 batch false/true) and exits 1.
- The tag goes in by text replacement at w46_hud_findings_test.gd:109-111. Line 108 is '# Presses ...' and line 112 is `func _press`.
- The codemod then deletes 1081 lines. The shortstat is 33 files +16/-1211, or +17/-1214 over the two commits, and a second dry-run deletes 0.
- Token-diff prints identical, and the tag lands at line 87.
- `git grep '^\s*#'` over the slice prints 4 lines: 3 smoke headers and the tag.
- `--comment-readers` prints 0 of 1619 and exits 0.
- sketch-lint passes with L15=124, L16=112 and L19=49, and `--write-baseline` leaves no diff.
- The sketch:fast dry-run picks 11 tests with 0 solo and lists 33 changed tests as running as on the base. With commit 3 it reports 34 changed paths (1 node).
- With the pin, `node --test` over strip-comments, comment-lines, sketch-fast, selection-mutation and sketch-smoke passes 246 of 246.
- The planted `# cold` in w45_perf_gpu_unit1_test.gd turns the pin red with 'DIFFERS ... batch false/true'.
- format-changed and oxlint pass on the pin line.

Wider searches turned up no reader the scope missed:
- uid:// references for the 37 .gd.uid files: 0 outside the .uid files.
- Slice test names in .tscn, .tres, .json and .cfg under the sketch: 0, apart from the timings and baseline files the scope names.
- Readers in src, tools, tests/support, tests/unit and project files: 0.
- PLAY-FINDINGS.tsv names w1_stall_replay_test only as a PR reference. The formal references cite function names (_test_es2_/_test_es3_), which the strip keeps.
- The 'Evidence limit' wording in skills is about reports and reads no test comment.
- Line-number cites: only the 3 the scope lists, all in pages frozen in dated-records.json.
- No slice test reads its own source. Their FileAccess and SourceScan reads target src, tools, svg and baked files.

I agree with every quirk call: the w46 tick-packing line is the only outside-engine workaround. Keep commit 3, because the LEAD-170 row asks for it.

**What the brief must carry.**
- Find the tag lines by their text, not their number. In w46_hud_findings_test.gd, the line '# Presses `action` as a player does ...' (108) stays for the codemod. Replace the next three lines, 109-111, which start '# The engine takes in input once a frame' and end with '# reach the engine together, where the press would not be seen.', with one column-0 line. The line must not contain warm, cold, hitch, get_ticks_ or a res:// path, because codeOf drops quirk tags, so any of those words in the tag would make a new DIFFERS row under the pin.
- Run `node scripts/sketch-fast.mjs --comment-readers` and the pinned test in a checkout with no untracked .gd files under sketches/core-loop. commentReaders reads the disk through walk() in scripts/sketch-fast.mjs, not git, so a stray scratch test with a comment can turn the pin red on the writer's machine only.
- Add scripts/sketch-smoke.test.mjs to the focused Node run. It imports scripts/lib/comment-lines.mjs. With it the run is 246 of 246 on the stripped copy with the pin, against 163 without it.
- Correct the claim in the record: after T50, no test exercises the exit-1 mapping of `--comment-readers` (sketch-fast.mjs:2378). The unit test at sketch-fast.test.mjs:151-185 covers only commentReadersReport's `differ` count. Say so in the report rather than claiming exit-1 coverage.
- Gate follow-up, not the writer's: once T50 lands, the brief for T51 and every later tests slice must say the CLI test now expects `--comment-readers` to exit 0 across every tests/**/*.gd file. Their .gd-only diffs do not make sketch:fast run sketch-fast.test.mjs, so each writer runs `node scripts/sketch-fast.mjs --comment-readers` after any quirk tag. Also update the LEAD-170 row and the round record: comment readers went from 1 to 0 of 1619.
