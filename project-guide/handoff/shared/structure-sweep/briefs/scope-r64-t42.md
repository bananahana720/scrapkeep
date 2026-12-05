# Scope of unit T42, round 64

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T42: the top-level tests whose names start with t keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** LEAD-170 removes test comments one slice at a time, so the final lint rule can work without an exception list. At dc43f1daf the 59 files `sketches/core-loop/tests/t*_test.gd` hold 943 comment lines the codemod deletes, in 55 files. Two of those files belong to units in flight and stay out: `table_invariants_test.gd` (C30, 30 lines) and `test_batch_reset_test.gd` (G59, 12 lines). That leaves 56 files in the slice with 901 lines to delete in 53 of them. No file is refused, and `test_tool_owners_test`, `teardown_material_test`, `tree_bot_later_seeds_test` and `tree_play_test` have nothing to delete.

The slice is smaller than T39's (1,288 lines) and adds no code. I simulated the whole plan on a git scratch copy of dc43f1daf:
- Token-diff printed identical.
- A second dry-run deleted 0.
- sketch-lint passed with the same totals (L15=124, L16=112, L19=49), and `--write-baseline` changed nothing.
- `--comment-readers` dropped from 10 rows to 8. Both of the slice's rows clear: tally_look_test (a comment names `clips/tally.json`) and title_thump_test (the word 'warm' at line 47).
- G52's pick: 15 tests, about 97 s at width 12, with 50 changed tests listed as running as on the base.

Nothing outside the slice reads these comments: no Node script, Godot reader, KNOWN-FAILING reason, DEVICES.md or CONTRIBUTING.md sentence. One writer can finish it in one session.

**Files it would change.**
- sketches/core-loop/tests/t[!ae]*_test.gd (every t test whose second letter is not a or e: thread_guard through tuning_reset_flags; 23 files, all change)
- sketches/core-loop/tests/ta[!b]*_test.gd (tally_ghost_shift through tarn_tree_depths; 12 files, all change)
- sketches/core-loop/tests/te[!s]*_test.gd (teardown_material through terrain_worlds; 21 files, 20 change; teardown_material_test has nothing to delete)
- Not owned, left out: sketches/core-loop/tests/table_invariants_test.gd (C30), sketches/core-loop/tests/test_batch_reset_test.gd (G59), sketches/core-loop/tests/test_tool_owners_test.gd (nothing to delete)

**Searches it ran.**
- Pool row: `git show dc43f1daf:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n LEAD-170` printed the whole row (open). LEAD-200 is folded into it, and the row says the slice that clears the last `--comment-readers` row changes sketch-fast.test.mjs's CLI test. That file is G59's now, and this slice does not clear the last row.
- Model pages read: scope-r61-t35.md at e20031064, r62-t35.md at b2113ee37, r63-t39.md at 5dfd133fd, and scope-r63-t39.md at 7ded56e83 (its check: research/comps and pilots/*.md are dated, so leave their cites; tags must be whole lines ending in '.').
- Unit rows: `git show dc43f1daf:.../units.tsv | grep -P '^(T3[4-9]|T4\d|C30|G59|G60|D1[6-9]|G52)\t'`. G52, T34, T35, T36, D16 and D17 have landed; T37, T38, T39, C30, G59 and G60 are with writers. None of them owns a t test apart from C30's and G59's single files.
- Slice size: `git ls-tree --name-only dc43f1daf -- sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/t'` gave 119 entries: 59 `_test.gd` files, their `.uid` files and the `tests/trees` folder, which the globs skip.
- Codemod: `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/t*_test.gd` on a `git archive dc43f1daf` scratch printed 59 total lines summing to 943 in 55 files, 0 refused. Without the two owned files: 901 in 53 of 57. The proposed globs `t[!ae]*_test.gd ta[!b]*_test.gd te[!s]*_test.gd` match 56 files in both zsh and bash and dry-run to 901 in 53 of 56.
- Judge classes, from readComments over the 57 files: 901 other and 11 machine. The machine lines are ten `# smoke:` headers plus a false hit at tally_set_piece_test.gd:520, `# --- stacking and movement (P-UNITS wave P-C common rules, comps rows 7, 8 and 24) ---...`, which matches the `# --- P-C` reader row in comment-lines.mjs. No quirk tag, `# fast-lane sources:` or `# lint:` header exists in the slice yet.
- Who reads that P-C line: `git grep -n -P 'pilot_blocks|PilotBlocks' dc43f1daf -- sketches/core-loop scripts` gave 10 lines. Its callers (achievement_fill, combat_codex, ui_achievements_page, w50_player_systems) pass only src/core/achievements.gd, src/core/cosmetics.gd and src/combat/codex_entries.gd. Nothing reads tally_set_piece_test. `git grep -n -P '^\s*# --- .*P-C|^\s*# --- end '` found 49 markers, and the t test line is the only one under tests/.
- Quirk candidates: `node scripts/strip-comments.mjs --candidates` over the 57 files gave 11 lines in 6 files (telegraph_held_looks 10; telegraph_timing_mind 11, 179, 180; telegraph_timing_swarm 19, 223, 225, 269; terrain_lazy_world 10; threat_grammar 498; tree_safe_picks 373). A wider `grep -i -P '#.*\b(jolt|solver|float32|quantiz|compress|import|multimesh|srgb|linear|dummy|leak|cache|thread|shader|pipeline|freed|headless|time_scale|...)\b'` gave 26 lines. It added tally_look 363, tripo_variants 481 (trailing), telegraph_timing_swarm 193-194, thread_guard 3-10/47/58, threat_grammar 478/543/624/707, tarn_claw_freed_tow 46, touch_body 9 and telegraph_timing_pack 24. A hardware grep (4080|3060|Mac|Linux|cloud|PC|ms|wall) found only measurement history and pilot-wave history.
- Existing tags: `git grep -n -P '# quirk:' dc43f1daf -- sketches/core-loop` gave 120 lines. The shader-freed-with-last-material quirk is already tagged in src (projectile.gd:46, threat_grammar.gd:1057, warden_look.gd:46, enemy.gd:110). The 8-bit vertex colour and GLB-linear tags exist in enemy_winch_drone_asset_test.gd:292 and enemy_reactor_asset_test.gd:211 (T35), and their wording is reused here.
- Comment readers: `node scripts/sketch-fast.mjs --comment-readers` on the tip scratch printed 10 of 1619 differing and exited 1. Slice rows: `tests/tally_look_test.gd names differ` (the name tally.json, from the comment at line 29) and `tests/title_thump_test.gd batch false/true` (BATCH_SOLO word 'warm', comment at line 47). The other rows are hero_assets (T39), lore_unlock (l), screens_first_last and sitting_played_run (s), the three ui_* tests (u) and w46_hud_findings (w). After the strip: 8 of 1619, still exit 1. The picker and batcher already read codeOf (sketch-fast.mjs:366 indexFromFiles; godot-test-runner.mjs:177 batchable), so neither row changes how a test is picked or batched.
- BATCH_SOLO words (`get_ticks_|...|\b(warm|hitch|cold)\b|...`) inside the slice's comments: one hit, title_thump_test.gd:47.
- Line-number cites: `git grep -n -o -P '(?<![a-z0-9_])t[a-z0-9_]*_test\.gd(:|#L)[\d,\-–]+' dc43f1daf -- . ':!scripts/sketch-lint.test.mjs'` gave 19 cites. Ten are on frozen dated-records pages: boss-movement-build.md:157 and 311 tripo_variants:256; combat.md:198, core.md:302, tools-tests.md:334 and world.md:338 test_batch_reset (G59's file); sound.md:328 title_thump:115-117; tools-tests.md:134 traversal_measure:229-237. Nine are on historical specs: COSMETICS-ART-BRIEFS.md:204 (tally_set_piece:645, tarn_set_piece:249); E1-DENSITY.md:30 (threat_grammar:99-131,172-189; page says 'Base b980ff5'); pilots/cannon.md:299 and 313, kest.md:445, sable.md:211, 370 and 399, tally.md:364, tarn.md:450 (tree_safe_picks, tree_data and tally_look lines). Every pilot sheet says 'historical wave 13 design spec'. All of them already point at drifted code lines or name code. None of them names a comment the strip deletes, so none needs an edit.
- Prose cites: `git grep -n -i -P '(?<![a-z0-9_])t[a-z0-9_]*_test(\.gd)?\b.{0,80}\b(comment|note|header|docstring|marker)'` and the reverse order. Hits: DESIGN-NOTES.md:478 (a log); pilots/cannon.md:313, tally.md:334 and 338, tarn.md:376 ('dated header' re-pin instructions in historical specs); STRUCTURE-SWEEP.md:251 and 255 (unit records). None is a live reader.
- Code readers: `git grep -n -P 'res://tests/t[a-z0-9_]*_test\.gd' dc43f1daf -- sketches/core-loop` gave 5 lines. tarn_claw_freed_tow_test and tarn_set_piece_test extend tarn_claw_drag_test; tree_bot_later_seeds_test extends tree_bot_test; telegraph_haze_test and thread_guard_test launch themselves as children. None reads comment text. Scanners rooted at res://tests (bmb_seams_case WARDEN_REACH/SETTER_WRITE/SYNERGIES_ALIAS, world_reach_ins_case, test_tool_owners): WARDEN_ALLOWED names no t test, and the stripped diff removes one line matching `_charging`, a whole-line comment the pattern already skips.
- Script mentions: `git grep -c -P '(?<![a-z0-9_])t[a-z0-9_]*_test\b' dc43f1daf -- scripts .github tools tests sketches/core-loop/tools`. All are path lists or fixtures: selection-mutation.test.mjs (5), sketch-fast.mjs:118, 174 and 175 (ALWAYS, PATH_RULES), sketch-nightly(.test).mjs (tree_bot and tree_play allow-list), known-failing.test.mjs:383, sketch-fast.test.mjs synthetic t0_/t1_ fixtures, sketch-lint.baseline.json (9 path-keyed entries), and timings.json (58 path-keyed rows). None reads comment text.
- KNOWN-FAILING.tsv: 3 flake rows, telegraph_timing_swarm_test (325-330 s against a 360 s cap), telegraph_timing_pack_test and telegraph_held_looks_test. None of their reasons depends on a comment. tests/QUARANTINE.tsv: 0 rows. DEVICES.md, CONTRIBUTING.md, GATE.md, ORCHESTRATOR.md and AGENTS.md name no t test except AGENTS.md:46 and GATE.md:103, which name test_batch_reset_test (G59's file) and the KNOWN-FAILING page.
- Headers: the ten `# smoke:` lines are at line 1 of telegraph_timing_pack, telegraph_timing_reactor, telegraph_timing_swarm, terrain_lazy_world, trace_readonly, tree_apply, tree_bot_later_seeds and tree_bot, and at line 2 (after `extends SceneTree`) of trade_pockets and traversal_measure. No `# fast-lane sources:` header is in the slice. In telegraph_timing_swarm_test, line 2 and the lines after it are an 'other' dated note that the codemod deletes; the smoke line stays unchanged.
- Overlap with D18 and D19: `git grep -n -o -P '.{0,80}(?<![a-z0-9_])t[a-z0-9_]*_test\b.{0,80}' dc43f1daf -- '*ROSTER-LOOK.md' '*PILOT-CLIPS.md' '*MOTION-SPEC.md' '*COSMETIC*.md'` gave COSMETICS-ART-BRIEFS.md:204 (tally_set_piece_test.gd:645, tarn_set_piece_test.gd:249) and ROSTER-LOOK.md:496, 509 and 517 (test names only: tarn_look_test, tally_look_test, 'tally_look_test's cream contract'). PILOT-CLIPS and MOTION-SPEC: 0.
- Trailing strips (G59 reads `extends SceneTree` with a trailing comment): the 8 insertions in the codemod commit are trailing comments dropped from tally_look_test.gd:280, threat_sites_test.gd:28 and 53, and tripo_variants_test.gd:224, 277, 440, 481 and 542. None is on an `extends` line.
- Simulation on a scratch git repo (base commit; commit 1 with the three tags and the hand deletion; commit 2 with the codemod):
- Commit 1: `git diff --shortstat` printed 4 files, 3 insertions, 6 deletions.
- Commit 2: the codemod deleted 896 in 53 files, 0 refused, and printed 53 files, 8 insertions, 993 deletions.
- Branch against base: 53 files, 11 insertions, 999 deletions. `node scripts/token-diff.mjs --base HEAD~2` printed identical, and a second dry-run printed 0.
- The judge then reads 3 quirk and 10 machine lines, with no other comment left.
- `node scripts/sketch-lint.mjs --sketch core-loop` passed on base and head with the same totals, and `--write-baseline` left the file unchanged.
- `node scripts/sketch-fast.mjs --base HEAD~2 --dry-run` selected 15 tests (1 solo), about 97 s at width 12, and listed 50 changed tests as running as on the base.

**Parts.**
- **Commit 1: three one-sentence quirk tags and one hand deletion (no code token changes).** Make every edit with the file edit tool. Each tag is one whole line that starts `# quirk: ` and ends in '.', keeping the original indent. Line numbers are at dc43f1daf; find each line by its text.

(1) threat_grammar_test.gd lines 478-479, the comment above `func _fill_alpha` that begins 'What a fill layer draws its alpha at (vertex colours are 8-bit', become `# quirk: Godot stores mesh vertex colours in 8-bit channels, so a fill alpha reads back within one step (1/255) of the value written.` This explains `var step := 1.0 / 255.0` in `_check_fill_classes` (line 567), and the wording follows enemy_winch_drone_asset_test.gd:292.

(2) telegraph_timing_swarm_test.gd lines 193-194, inside the `while pulses.size() < RUNS` loop directly above `var frame := Engine.get_physics_frames() - 1`, keep two tabs and become `# quirk: Godot emits physics_frame before the nodes step, so this loop reads what happened on the frame before.`

(3) tally_look_test.gd line 363, `# glTF vertex colours load linear.`, keeps two tabs and becomes `# quirk: Godot imports GLB vertex colours as linear values.` This is word for word enemy_reactor_asset_test.gd:211's tag.

(4) Delete tally_set_piece_test.gd line 520, `# --- stacking and movement (P-UNITS wave P-C common rules, comps rows 7, 8 and 24) ----------------`. The judge keeps it as a `# --- P-C` machine line, but pilot_blocks.gd reads only src/core/achievements.gd, cosmetics.gd and src/combat/codex_entries.gd, never this test. The codemod would leave it, and the final lint rule would accept it, so this is the only point at which it goes. The codemod deletes the 4-line block under it (521-524).

Tag nothing else. These are stripped, not tagged:
- tripo_variants_test.gd:481 trailing note. The code converts with `srgb_to_linear()` and `linear_to_srgb()` around the product, so it already says this, as with T39's keyline_floor.
- telegraph_held_looks_test.gd:8-14. This is bug history; the shader quirk is tagged where the material is held, at projectile.gd:46, threat_grammar.gd:1057 and warden_look.gd:46.
- telegraph_timing_mind_test.gd 8-16 and 179-181. A posture gain counting once per frame is the project's rule.
- telegraph_timing_swarm_test.gd 19, 223-225 and 269 ('driver' is the project's attack driver), and telegraph_timing_pack_test.gd 24-25.
- terrain_lazy_world_test.gd:10, an evidence limit.
- threat_grammar_test.gd 492-500 (including the line-498 measurement history), 543, 624 and 707.
- thread_guard_test.gd 3-10, 47 and 58. These describe Terrain3D and the assert path that the checks assert by label; src/core/thread_guard.gd:3 carries the assert quirk.
- tarn_claw_freed_tow_test.gd 3-6 and 46 (history, and what the check label says).
- touch_body_test.gd 6-9 and tree_safe_picks_test.gd:373.

Commit 1 shortstat: 4 files, 3 insertions, 6 deletions.
- **Commit 2: run the codemod over the slice.** From the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/t[!ae]*_test.gd sketches/core-loop/tests/ta[!b]*_test.gd sketches/core-loop/tests/te[!s]*_test.gd`. These three globs match the 56 slice files in zsh and bash. They leave out table_invariants_test.gd (C30), test_batch_reset_test.gd (G59) and test_tool_owners_test.gd (nothing to delete), so the writer needs no `$(...)` or grep.

Expect exactly 896 deletions in 53 files, 0 refused: 901 less the 2, 2 and 1 lines the tags replaced. tally_set_piece's line 520 was never counted, because the judge called it machine. Give the number in the PR.

Expect commit 2's `git diff --shortstat HEAD~1` to show 53 files, 8 insertions, 993 deletions, and the branch against its base 53 files, 11 insertions, 999 deletions. The 8 insertions are trailing comments dropped from tally_look_test (`mind intervals`), threat_sites_test (the plated_brute and jolt_layer rows), tripo_variants_test (two `ModelVariants.set_enabled(true, true)`, `if cols.size() != verts.size():`, `ModelVariants.set_rejected({})`) and the tripo srgb line.

Leave these byte for byte: the ten `# smoke:` headers, at line 1 of telegraph_timing_pack, telegraph_timing_reactor, telegraph_timing_swarm, terrain_lazy_world, trace_readonly, tree_apply, tree_bot_later_seeds and tree_bot, and at line 2 of trade_pockets and traversal_measure. G52 compares them, and an edit would make it run those tests, including the 258 s swarm and the 142 s tree_bot.

Edit no Markdown page. Every line cite of a t test is either on a frozen page (boss-movement-build, combat, core, sound, tools-tests, world) or on a historical spec (COSMETICS-ART-BRIEFS, E1-DENSITY, pilots/*.md), and none points at a comment by its present text.

**Left, with reasons.**
- The ten `# smoke:` headers, wording included (for example traversal_measure_test's parenthetical about the runner reading the first five lines). The judge keeps them, and an edit makes G52 run the test.
- The line cites on frozen pages (boss-movement-build.md:157 and 311, combat.md:198, core.md:302, sound.md:328, tools-tests.md:134 and 334, world.md:338) and on historical specs (COSMETICS-ART-BRIEFS.md:204, E1-DENSITY.md:30, pilots/cannon.md:299 and 313, kest.md:445, sable.md:211, 370 and 399, tally.md:364, tarn.md:450). These are dated records; their numbers already point at drifted code lines, and none cites a deleted comment by its text.
- The 'dated header' instructions in pilots/tally.md:334 and 338 and tarn.md:376. These historical specs told past units to add re-pin headers that this slice now strips. They are dated records, so leave them.
- table_invariants_test.gd (30 lines, C30) and test_batch_reset_test.gd (12 lines, G59). A later slice, or the owning unit after it lands, strips them.
- The `tests/trees/` subfolder: not top-level, and not matched by the globs.
- sketch-fast.test.mjs's `--comment-readers` CLI test (G59's file). 8 rows remain after this slice, so the command still exits 1.
- tripo_variants_test.gd:481's trailing glTF note is stripped, not tagged, because the code converts both ways in three lines. If the Gate rules it a tag, make it a whole-line tag above the line in commit 1; the codemod count then drops to 895.
- scripts/sketch-fast.timings.json and scripts/sketch-lint.baseline.json: path-keyed, unchanged. The writer still runs `--write-baseline` and confirms no diff.
- pool.tsv and units.tsv updates for LEAD-170 are the Gate's after the merge.

**Done looks like.** Done means:
- The 53 changed t test files hold no comment except the ten `# smoke:` headers and the three one-line `# quirk:` tags in threat_grammar_test, telegraph_timing_swarm_test and tally_look_test. tally_set_piece_test's stray `# --- ... P-C ...` divider is gone.
- The codemod deleted 896 lines in 53 files with 0 refused, and its dry-run over the three globs now deletes 0.
- `npm run check:token-diff -- --base <base>` prints identical.
- `--comment-readers` shows tally_look_test and title_thump_test as same, with 8 rows left (fewer if T39, T40 or T43 have landed). It still exits 1.
- `npm run sketch:lint` passes with L15=124, L16=112 and L19=49 unchanged, and `--write-baseline` adds no entry.
- The plain sketch:fast picks 15 tests: the 8 always tests, 3 canaries, tally_set_piece_test as changed, and tarn_set_piece_test, tarn_claw_freed_tow_test and tree_bot_later_seeds_test as readers. It lists 50 changed tests as running as on the base.
- No Markdown page changes.
- CI is green, and a draft PR against entropy/gate titled 'T42: the top-level tests starting with t lose their explanatory comments' gives the deletion count, the three tags, the hand deletion and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/t[!ae]*_test.gd sketches/core-loop/tests/ta[!b]*_test.gd sketches/core-loop/tests/te[!s]*_test.gd (base: 901 in 53 of 56 files, 0 refused; head: 0 for every file)
- npm run check:token-diff -- --base origin/entropy/gate (exit 0, identical)
- node scripts/sketch-fast.mjs --comment-readers (tally_look_test and title_thump_test read same; 8 of 1619 rows on dc43f1daf plus this slice; exit 1)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate (plain, about 97 s at width 12. Picks: every_script_compiles, unit_suite, test_tool_owners, asset_registry, identity_value_lint, colour_meanings, new_world_cost and app_shell; canaries enemy_catch_trap_asset, codex_coverage and presentation_random_lint; tally_set_piece_test as changed; tarn_set_piece_test, tarn_claw_freed_tow_test and tree_bot_later_seeds_test (88.6 s solo) as readers)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test tally_look_test --test threat_grammar_test --test title_thump_test --test tripo_variants_test --test threat_sites_test (start with the plain call; about 13 s serial). It covers two tagged files, both comment-reader rows and every trailing-comment strip. The plain call skips all five as running as on the base.
- npm run sketch:lint (pass; L15=124, L16=112, L19=49 unchanged; `node scripts/sketch-lint.mjs --sketch core-loop --write-baseline` leaves the baseline unchanged)

**Risks.**
- telegraph_timing_swarm_test carries a tag but is left out of the extra call. It runs about 258 s against a 360 s cap and has a KNOWN-FAILING flake row, so a loaded run can kill it at the cap. Token-diff identity is the proof that the tag inside its loop changes nothing. If the Gate wants a Godot run, run it alone after the other checks, never inside the batch.
- Each tag must end in '.' or the judge keeps the next comment line. The swarm and tally_look tags sit inside function bodies with two tabs. After commit 2, check that the judge reads exactly 3 quirk and 10 machine lines over the slice.
- Deleting tally_set_piece_test.gd:520 by hand makes G52 pick tally_set_piece_test as changed (5.7 s), because its machine comments changed. This is expected and cheap. A writer who skips the deletion leaves a divider no tool reads.
- Quirk calls are judgement. The physics_frame-before-nodes call (Godot's SceneTree emits physics_frame and then runs `_physics_process`) and the 8-bit vertex colour storage are, as far as I know, true Godot behaviour. I did not run Godot to confirm either.
- The three globs depend on today's file names. If another unit adds a `tab*` or `tes*` test, or a `ta`/`te` test the slice should hold, the globs change. Confirm with `ls` that they match 56 files before running.
- D18's work on the cosmetics pages: COSMETICS-ART-BRIEFS.md:204 cites tally_set_piece_test.gd:645 and tarn_set_piece_test.gd:249, and this strip shifts those lines. There is no file overlap, and landing order does not matter, as long as D18 names the checks ('all three looks unlocked' and the no-price check) instead of writing new line numbers.

**Not settled.**
- I did not run Godot. The identical token stream, the unchanged lint and the 15-test pick rest on Node runs over a git scratch copy of dc43f1daf. The plain call's unit_suite_test and every_script_compiles_test are the first Godot proof.
- Whether tripo_variants_test.gd:481's glTF-linear trailing note should be a fourth tag. I propose stripping it, since the code converts both ways. The Gate may rule otherwise, and the count then becomes 895.
- Whether the Gate accepts the hand deletion of the judge's false machine hit at tally_set_piece_test.gd:520. The alternative is to leave it, which keeps a divider that no reader uses.
- Overlap with the other round-64 candidates: no file overlap with T40 (l, m), T41 (n, o, q, v, z) or T43 (u). D19's ROSTER-LOOK.md names tally_look_test and tarn_look_test only by file name (lines 496, 509 and 517), so stripping their comments cannot break a cite check that reads code names. D18 shares only the semantic COSMETICS-ART-BRIEFS.md:204 cite. No in-flight unit (T37, T38, T39, C30, G59, G60) owns a file in the slice. Any landing order works, but the --comment-readers row count in the receipt depends on which of T39, T40 and T43 land first.
- I checked prose cites only by line-number forms and by the words comment, note, header, docstring and marker near a t test name. A page that paraphrases one of these comments without those cues could have slipped through.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- Four more Godot scanners walk res://tests, and the scout did not list them: tests/unit/code_citations_case.gd (ROOTS includes res://tests, but it checks line cites only on its CITING park pages and park files, and uses the tests only to look up symbols), tests/unit/combat_helper_owners_case.gd (SCAN_ROOTS: CONTACT_DECL, CONTACT_READ and CONTACT_NAME must find nothing), tests/unit/mesh_fx_owners_case.gd:42 (`everything` must not contain any OUTSIDE_REACH name), and bmb_seams_case.gd:231 (BALL_REACH and PROBE_REACH, which skip comment lines). Each is a check that some pattern finds nothing, and no allow-list names a t test, so deleting comments can only remove hits. I grepped the 901 deleted lines for has_method, CONTACT_KINDS, special_tell, ult._, threaded_in_bot_runs, workshop/push, _charging, emit_signal, `.gd:N` and the citation shapes. I got 42 hits, all design cites inside prose comments. None of them matches a scanner regex with its `.`/quote prefix: `vent_charging` has no `._`. All four checks run inside unit_suite_test, which the plain call always runs.
- docs/decisions.tsv:536 (a 2026-10-11 log row: 'traversal_measure_test had it on line 11', the old smoke-header position). It is a dated log, so leave it. The smoke line stays at line 2.
- These name tripo_variants_test or the set-piece tests together with code names only: sketches/core-loop/tools/tripo/README.md:13, 135, 160, 309, 351, 354, 399, 401 and 414 (BODIES, _part_seen, POI_PROPS); assets/registry.d/tripo_variants.json:67 and assets/registry.json:40611 (`tests/tripo_variants_test.gd _part_seen`); and tools/blender/outfits/README.md:49 (it names tally_set_piece_test and tarn_set_piece_test as re-pin targets). None of them cites a comment, so leave them all.

**Claims in the scope that are wrong.**
- The risk note says telegraph_timing_swarm_test 'runs about 258 s'. That is the scripts/sketch-fast.timings.json figure (258300 ms). The KNOWN-FAILING.tsv flake row says it runs 325 to 330 s alone against its 360 s cap. The advice holds (keep it out of the extra call, and run it alone only if the Gate asks), but the brief should quote 325 to 330 s.
- Minor: in my run, the G52 dry-run on a scratch git repo printed 'about 98s at width 11', not 97 s at width 12. The estimate depends on the machine, and the 15 tests picked (1 solo), their reasons and the list of 50 skipped tests match exactly.

**Overlap with the unit in flight.**
- No in-flight unit owns a file in the slice. The three globs match exactly 56 files and leave out table_invariants_test.gd (C30), test_batch_reset_test.gd (G59) and test_tool_owners_test.gd. G59 does change `classify` in scripts/lib/comment-lines.mjs: per its brief at 5dfd133fd, it moves the MACHINE_PREFIXES lookup ahead of the quirk-continuation check. That cannot change this slice. All three tags end in '.', no machine comment follows a tag, and G59's own scratch run changed 0 classes in 2631 files. Landing order is free; if G59 lands first, the writer reruns the dry-run and expects the same 901/896.
- D19 (ROSTER-LOOK and PILOT-CLIPS): ROSTER-LOOK.md:517 says 'tally_look_test's cream contract stays green'. In code that contract is `LEDGER_CREAM` (tally_look_test.gd:35) and the 'paint cream' check (line 186). The header comment at lines 21-25 that T42 deletes also talks about 'ledger cream'. D19 must cite LEDGER_CREAM or the check labels, never the comment text. There is no file overlap, and either order works.
- D18 (cosmetics pages): COSMETICS-ART-BRIEFS.md:204 cites tally_set_piece_test.gd:645 and tarn_set_piece_test.gd:249. At the tip both lines are code: the check 'all three looks unlocked' and the no-price check next to it. This strip shifts those line numbers, so D18 should name the checks, not new line numbers. There is no file overlap.

**The plan the check recommends.** No smaller plan exists. I reproduced the whole plan on a git scratch copy of dc43f1daf (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t42chk):
- The dry-run over the three globs printed 901 deletions in 53 of 56 files. Over all of t*_test.gd it printed 943 in 55 of 59.
- Commit 1 gave 4 files, 3 insertions, 6 deletions. Commit 2 gave 53 files, 8 insertions, 993 deletions. The branch against its base gave 53 files, 11 insertions, 999 deletions.
- `token-diff --base HEAD~2` printed identical, and a second dry-run deleted 0.
- The judge over the slice read quirk 3 and machine 10.
- `--comment-readers` printed '8 of 1619' and exited 1. tally_look_test and title_thump_test now read same.
- sketch-lint passed with the same baseline counts on base and head (L15=124, L16=112, L19=49), and `--write-baseline` produced no diff.
- The `sketch-fast --dry-run` pick matched the scope: 15 tests, tally_set_piece as changed, tarn_set_piece, tarn_claw_freed_tow and tree_bot_later_seeds as readers, and 50 listed as running as on the base.

The only optional cut is the hand deletion of tally_set_piece_test.gd:520. Skipping it saves one line of diff and the 5.7 s changed pick, but it leaves a divider that the judge keeps as a P-C marker and nothing reads. Keeping the deletion is the better choice, provided the brief authorizes it explicitly (see must_add).

**What the brief must carry.**
- Explicitly authorize deleting tally_set_piece_test.gd:520 (`# --- stacking and movement (P-UNITS wave P-C common rules, ...) ---`). The writer rules on STRUCTURE-SWEEP.md cut against it: rule 4 allows deleting only code a change replaced, and rule 5 keeps 'test block markers'. Give the evidence: comment-lines.mjs's `# --- P-C` row names tests/support/pilot_blocks.gd `ids` as its reader. Its only callers (achievement_fill_test:55-56, combat_codex_test:443, ui_achievements_page_test:107 and w50_player_systems_test:117) pass res://src/core/achievements.gd, res://src/core/cosmetics.gd and res://src/combat/codex_entries.gd, never a test.
- Tell the writer that token-diff ignores every comment except `# smoke:`/`# lint:` pragmas (scripts/token-diff.mjs lexGd at about line 178). Deleting the P-C line therefore still prints identical, while G52's codeOf keeps machine comments, so it picks tally_set_piece_test as changed. Both results are expected.
- Name the four tests/unit scanners rooted at res://tests (code_citations_case, combat_helper_owners_case, mesh_fx_owners_case and bmb_seams_case) as covered by the always-run unit_suite_test in the plain call. No other extra test is needed for them.
- List what to leave, without edits: docs/decisions.tsv:536; tools/tripo/README.md, tools/blender/outfits/README.md:49, assets/registry.d/tripo_variants.json:67 and assets/registry.json:40611 (they cite code names only); and ROSTER-LOOK.md:496, 509 and 517 (test file names only).
- Quote telegraph_timing_swarm_test as 325 to 330 s alone against its 360 s cap, from KNOWN-FAILING.tsv, not the 258 s timings figure. Keep it out of the --base-check batch.
- Say that G59 (in flight) reorders `classify` in comment-lines.mjs. If it lands before T42, rerun the dry-run and expect the same 901 before the tags and 896 after, and the judge expects quirk 3 and machine 10. The `--comment-readers` row count in the receipt depends on which of T39, T40 and T43 land first; it is 8 at dc43f1daf plus this slice.
- The three globs (`t[!ae]*_test.gd ta[!b]*_test.gd te[!s]*_test.gd`) are safe in a non-interactive zsh or bash. In an interactive zsh, `!` can trigger history expansion, so run them only through the tool shell, and confirm the 56-file match with `ls ... | wc -l` before the codemod.
- Ask for the judge's tally over the slice after commit 2: quirk 3 (threat_grammar_test, tally_look_test and telegraph_timing_swarm_test) and machine 10 (`# smoke:` at line 1 of eight files and line 2 of trade_pockets and traversal_measure). Ask too for the codemod's own deletion count from commit 2: 896 in 53 files, 0 refused.
