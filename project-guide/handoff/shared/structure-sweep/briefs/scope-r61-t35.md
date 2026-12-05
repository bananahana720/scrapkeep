# Scope of unit T35, round 61

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T35: the top-level tests whose names start with `e` or `i` lose their explanatory comments (LEAD-170, next slice)

**Why.** LEAD-170 is the comment-strip arc. Slices a, b, r and c have landed and T32 (p except park_) is in flight. About 17,600 comment lines are left across 1,023 top-level tests. The e+i slice is 111 files, of which 99 change, with 1,133 comments to delete. That is inside the 100 to 130 target. No other test, Node script, DEVICES sentence, CONTRIBUTING sentence or KNOWN-FAILING row reads its comments. It has one Markdown line cite and 23 possible quirk lines, of which 7 are true quirks. With G52, CI runs only the 8 ALWAYS tests (about 77 s), because no test outside the slice loads an e or i test.

Counts per letter (comments the codemod would delete, files touched / files), from `node scripts/strip-comments.mjs --dry-run` on a scratch copy of aef5d9cc1: d 1129 (77/82), e 774 (78/89), f 436 (28/46), g 161 (11/13), h 946 (55/62), i 359 (21/22), j 88 (4/4), k 254 (13/13), l 379 (32/33), m 502 (38/46), n 80 (4/5), o 208 (9/9), park_ 2442 (120/127), p except park_ 1964 (102/118; T32), q 11, s 2274 (130/146), t 955 (55/58), u 825 (55/58), v 57 (4/6), w 3069 (126/135), z 3. The letters a, b, c and r are at 0. No file is refused.

Why e+i and not the other options:
- **park_** (127 files): 50 quirk candidates, 37 smoke headers and 4 KNOWN-FAILING rows (park_swap_test, park_permanent_capacity_test, park_reactor_fight_test red, park_reactor_boundary_test flake). It also has 10 Markdown line cites, and the park pages fall under tests/unit/code_citations_case.gd. Tests outside the slice load park_ tests (w50_map_w1_roboquest_test, w50_map_w3_roboquest_test, w50_pockets_w2w3_test, director_breather_test, site_markers_test), so even with G52 a run picks 16 tests, about 781 s, mostly bots.
- **s** (146 files) holds stat_cache_test.gd and **d** holds death_cause_test.gd. Both call the code C28 changes (Parts.bind_run and DeathCause).
- **t** holds tree_bot_test.gd, which T34 owns.
- **w** (135 files) has 3069 comments and 79 quirk candidates.
- **e+f** (135 files) reaches the top of the range. f holds find_in_fight_test (KNOWN-FAILING flake), two `# fast-lane sources:` headers, and flow_sequence_pin_test, which mentions death_cause.
- **e+i** holds no KNOWN-FAILING or QUARANTINE row and no fast-lane header. Its 5 smoke headers each sit alone on line 1.

Simulated pick counts, from G52's selectTests on a scratch tree with the strip applied. Without G52 every slice is too big for one CI job; with G52 each is small:

| slice | picks without G52 | serial estimate | picks with G52 | estimate |
|---|---|---|---|---|
| e+i | 106 | ~2035 s | 8 | ~77 s |
| park_ | 137 | ~2680 s | 16 | ~781 s |
| s | 141 | ~3506 s | 14 | ~181 s |
| w | 135 | ~4610 s | 9 | ~79 s |
| d+f | 115 | ~1258 s | 12 | ~105 s |
| h+u | 120 | ~1783 s | 10 | ~259 s |

**Files it would change.**
- sketches/core-loop/tests/e*.gd (89 files: ejection through experimental_*; 78 change)
- sketches/core-loop/tests/i*.gd (22 files: identity_value_lint_test through item_fuzz_smoke_test; 21 change)
- sketches/core-loop/design-v3/pilots/rivet.md (line 352 only: the cite `enemy_rivet_test.gd:6-9`)

**Searches it ran.**
- Pool row: `git show ${T}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-170\t'` gave the whole row. It names the DEVICES Pins sentence and four platform_pin pointers, all in p tests (T32's), plus LEAD-200's comment-reader rows.
- Unit rows: `grep -P '^(T2[89]|T3[0-4]|G20|G22)\t' units.tsv`. T31's merge (b53481636^2) shows the method: `node scripts/strip-comments.mjs` over explicit tests/c*.gd paths, a separate first commit that tags quirks and makes smoke headers one line, then design-page cites renamed.
- Per-letter counts: `node scripts/strip-comments.mjs --dry-run <letter>*.gd` on a `git archive` scratch copy. Totals are in `why`, with 0 refused.
- Judge classes in e and i (readComments): e has 770 other and 4 `# smoke:`, i has 358 other and 1 `# smoke:`, and neither has a quirk or fast-lane line yet. The smoke headers are on line 1 of elite_affix_test, ending_copy_test, ending_sequence_test, event_overlays_planned_test and item_fuzz_smoke_test, and line 2 of each is `extends SceneTree`, so no header spans lines.
- `node scripts/strip-comments.mjs --candidates` over e and i gave 23 lines that name an outside word. A second `grep -i -P '#.*(jolt|solver|float32|glb|import|multimesh|tonemap|xvfb|...)'` found the Jolt, float32 and import notes the candidates list misses (its OUTSIDE_WORDS has no jolt or float32).
- Text readers: `git grep -n -P 'source_code|get_file_as_string\([^)]*tests/|FileAccess\.open\([^)]*tests/|res://tests/[a-z_0-9]+_test\.gd"\s*\)' ${T} -- tests/*.gd tests/support/*.gd` gave 38 files. The only test that reads another test's text is arena_posture_record_test, which reads posture_bands_test.gd (a p test). In e and i, every get_file_as_string, sha256 and SourceScan hits src files (BASE_*_SHA pins of src/combat/*.gd) or user:// files, never a test.
- Who loads e or i tests: `git grep -n -P 'res://tests/(e|i)[a-z0-9_]*_test\.gd' ${T} -- sketches/core-loop`. Only 2 lines: ending_rid_test and enemy_deflector_windup_test each launch themselves as a child.
- Node readers: godot-home.test.mjs SPELLS_GODOT_PATH lists no sketch test. Script mentions of e or i test names are fixture names or PATH_RULES names, not text reads.
- Markdown line cites: `git grep -n -P '(?<![a-z0-9_])(e|i)[a-z0-9_]*_test\.gd(:|#L)\d'` found 1 real cite, design-v3/pilots/rivet.md:352 `enemy_rivet_test.gd:6-9`, which points at the comment block being deleted. rivet.md is not in scripts/ci/dated-records.json. No page cites islands_sky_test's away_lift note or any other e or i comment.
- KNOWN-FAILING.tsv and tests/QUARANTINE.tsv have 0 rows for e or i. sketch-fast.timings.json has 99 e or i rows, which are path-keyed and unaffected.
- DEVICES.md and CONTRIBUTING.md name no e or i test. The sinf/cosf Pins sentence and platform_pin pointers belong to posture_bands_* and presentation_themes_test (T32).
- `node scripts/sketch-fast.mjs --comment-readers` on the full scratch tree: 13 of 1618 differ. intro_lines_test (batch false/true, the word 'cold' in a comment) is the slice's only row. After the strip it reads same, giving 12, or 10 once T32 lands. That is not the last row, and the CLI test already accepts either exit status.
- test_tool_owners_test scan patterns (InputEventKey.new(), screens._body, _posture.posture) in e or i comments: 0 hits. new_world_cost_test scans res://src only.
- Overlap: `git grep -n -P 'bind_run|DeathCause|death_cause\.gd' ${T} -- tests src tools`. The only e or i hit is experimental_live_game_test.gd:12,816 (DeathCause.line). C28's likely edits are src/core/death_cause.gd, run_state.gd and parts.gd, plus death_cause_test.gd and stat_cache_test.gd. ROSTER-LOOK (D16) cites no e or i test.
- G52 head: origin/entropy/g52-skip-same-code-tests (62b37b363, ce8fad9f9). runsAsBefore compares the comment-blanked text with blank lines dropped, plus isBot, isSolo, testTimeoutMs, testFixedFps and batchableText. A skipped test's readers are still picked at tier 1.

**Parts.**
- **Commit 1: tag the true quirks (no token change).** Rewrite each engine note as one `# quirk:` sentence ending in '.', and delete the rest of its old block. A tag that does not end in '.', '!' or '?' keeps the next comment line. Proposed tags:
- enemy_swatter_asset_test.gd:244: Godot's default mesh compression quantizes these vertices by about 0.1 mm.
- enemy_winch_drone_asset_test.gd:310: Godot stores mesh vertex colours in 8-bit channels after GLB import.
- enemy_reactor_asset_test.gd:213: imported vertex colours are linear.
- enemy_mag_trapper_windup_test.gd:14 and enemy_plated_brute_windup_test.gd:61: Godot stores transforms in float32, so a pose read back is this close to the value written.
- enemy_deflector_windup_test.gd:231-232: Jolt's body ids survive a Game replacement in one process, so each trace runs in a fresh process.
- enemy_motion_test.gd:215-217: the first surface a fade sends to the blended pass makes the renderer build pipelines while the frame waits.
Strip the rest of the candidates. Their code says the same thing, or they describe the project and not an engine quirk: enemy_axis_errors_test 3-9 and 37-38 (37-38 is about the project runner failing on ERROR lines), enemy_boom_tender_asset_test:7, enemy_lamp_swarm_asset_test:64, enemy_ramp_flipper_asset_test:62, enemy_plated_brute_windup_test:140/254-255, enemy_mag_trapper_windup_test:207, enemy_reactor_asset_test:30, islands_sky_test 24-28 (a measurement history no page cites) and 248, enemy_gait_test, enemy_clips_test, eject_mark_test, enemies_bughunt_test and isle_tip_test. Keep the five line-1 `# smoke:` headers as they are: trimming one changes the PRAGMA token and makes G52 run that test.
- **Commit 2: run the codemod and fix the one cite.** From the repository root: `node scripts/strip-comments.mjs sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd`. The shell glob matches only top-level `.gd` files, not `.uid` files or subfolders. Expect about 1,120 deletions (1,133 less the tag lines) across 99 of 111 files, with 0 refused. In the same commit, change design-v3/pilots/rivet.md:352 `(`enemy_rivet_test.gd:6-9`)` to name the code, for example `(`HOLDERS` in `enemy_rivet_test.gd`)`, keeping the table row on one line.
- **Checks.** In order:
1. `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd` deletes 0 (idempotent).
2. `npm run check:token-diff -- --base origin/entropy/gate` exits 0 with no difference.
3. `node scripts/sketch-fast.mjs --comment-readers`: intro_lines_test now reads same.
4. `node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs`.
5. One plain `npm run sketch:fast -- --base origin/entropy/gate`. With G52 it runs the 8 ALWAYS tests and lists 99 under code_unchanged.
6. Start one extra `--test` call at the same time as step 5.
7. `npm run sketch:lint`, then `npm run check:docs` and `npm run check:project` for the rivet.md change.

**Left, with reasons.**
- Smoke header wording (the parenthetical reasons in ending_copy, ending_sequence, event_overlays_planned and item_fuzz_smoke): the judge keeps the whole line, and trimming one makes G52 run that test. Leave it.
- The DEVICES.md Pins sentence and the four platform_pin pointers belong to T32's p tests, not this slice.
- sketch-fast.test.mjs's --comment-readers CLI test: this slice does not clear the last DIFFERS row (12, or 10 after T32, remain), and the test already accepts both exit statuses.
- Timing rows in scripts/sketch-fast.timings.json are path-keyed and need no edit. T34 owns three rows there.
- pool.tsv and units.tsv records for LEAD-170 are the Gate's to update after merge.
- The 12 e and i files with no comment to delete (for example ending_rid_test and every file the dry-run shows at 0) need no edit.

**Done looks like.** The 99 e and i test files hold no comment except the 5 line-1 `# smoke:` headers and the 7 new one-sentence `# quirk:` tags. Every code token is unchanged (`check:token-diff` exits 0) and the codemod is idempotent over the slice. rivet.md:352 names `HOLDERS` instead of `enemy_rivet_test.gd:6-9`. The --comment-readers row for intro_lines_test reads same. The plain sketch:fast, sketch:lint, docs and project checks and CI are green, with CI listing the slice under code_unchanged. A draft pull request against entropy/gate, titled 'T35: the top-level tests starting with e and i lose their explanatory comments', gives the deletion count, the 7 tags and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd (expects would delete 0)
- npm run check:token-diff -- --base origin/entropy/gate (expects exit 0)
- node scripts/sketch-fast.mjs --comment-readers (intro_lines_test row reads same)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs
- npm run sketch:fast -- --base origin/entropy/gate (plain; with G52 runs the 8 ALWAYS tests app_shell, asset_registry, colour_meanings, every_script_compiles, identity_value_lint, new_world_cost, test_tool_owners, unit_suite, about 77 s)
- npm run sketch:fast -- --base origin/entropy/gate --test enemy_swatter_asset_test --test enemy_winch_drone_asset_test --test enemy_reactor_asset_test --test enemy_mag_trapper_windup_test --test enemy_plated_brute_windup_test --test enemy_deflector_windup_test --test enemy_motion_test --test intro_lines_test --test enemy_rivet_test (extra, about 126 s serial; the tagged files, the comment-reader row and the re-cited test)
- npm run sketch:lint
- npm run check:docs && npm run check:project (rivet.md change)

**Risks.**
- Wait for G52 before starting. My simulation without G52 picks 106 tests, about 2035 s serial, well past CI's 900 s godot-affected budget and the 20-minute job limit that T29 hit with 129 files. With G52 it is 8 tests. T32 waits for G52 for the same reason. The codemod work could start earlier, but the branch must sit on a gate tip that holds G52 before it pushes for CI.
- C28 may touch experimental_live_game_test.gd (it calls DeathCause.line at :816) if it changes that API. If C28's brief names that file, land C28 first. T35 then reruns the codemod after merging, and because the codemod is idempotent that costs nothing.
- Quirk judgement is a call. Writing a tag that does not end in '.' silently keeps the next comment line. Tagging too much leaves notes the final lint rule will have to keep.
- islands_sky_test 24-28 is the only record of the away_lift 0.5 measurement (cloud renderer, r349 poses). No page cites it, so it goes, and git history keeps it.
- No overlap with T32 (p), T34 (tree_bot_test, sketch-fast.mjs PATH_RULES, timings), G52 (scripts), C29 (c tests, tools/park_graph.gd, park graph.json), G55 (.claude/settings.json, check-agents.mjs), G56 (sketch-lint fixture) or D16 (ROSTER-LOOK.md, which cites no e or i test). Order against these does not matter.

**Not settled.**
- I did not run Godot. The token-identical strip and the G52 pick simulation rest on reading and Node runs on scratch copies of aef5d9cc1, plus G52's branch head ce8fad9f9 for the simulation.
- G52 is not merged. If its review changes runsAsBefore (for example, comparing raw batchableText), the CI pick count for e+i could rise. The slice would still be correct, only slower in CI.
- C28's exact file list is not written yet, so the experimental_live_game_test.gd overlap is a possibility, not a fact.
- The final deletion count depends on the writer's quirk calls. I expect 1,133 less about 7 to 12 tag lines.
- I checked Markdown cites only by the forms `name_test.gd:N` or `#LN` and by comment-mentioning phrasing. A prose cite such as 'the note at the top of enemy_x_test' written another way could have slipped through. The 'comment' and 'note' grep found none.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- sketches/core-loop/tests/invariant_guards_test.gd:154 (`_parts_binding`) reads `Parts._run_ref.get_ref()`, the private static that C28 (LEAD-155: 'remove the static run reference in Parts') will delete or replace. The scope's overlap grep `bind_run|DeathCause|death_cause\.gd` missed it because the line names `_run_ref`, not `bind_run`. I re-ran it as `git grep -n -P '_run_ref|bind_run' aef5d9cc1 -- sketches/core-loop`, which gave 12 lines, and this test is the only e or i hit. T35 deletes 5 comment lines in that file (3-4, 134 and 201-202). None of them is in or next to `_parts_binding` (148-156), so a git merge goes through in either order. It is still the same file for two units.
- No other missed reader. Things I checked that turned up nothing new: every file outside the slice that names an e or i test, found by a per-file `git grep -l -w` over the tip. The only code mentions are comments in 6 other tests, PATH_RULES/ALWAYS names in sketch-fast.mjs, fixture names in *.test.mjs, and docstrings in tools/blender/*.py. The 8 code paths that walk `res://tests`: every scan there either skips comments with `^[^#\n]*`, expects an empty list, or reads only src. KNOWN-FAILING.tsv and QUARANTINE.tsv: 0 e or i rows. .github, scripts/ci, scripts/lib, scripts/gate: 0 non-fixture mentions. `scripts/ci/dated-records.json` does not list rivet.md.

**Claims in the scope that are wrong.**
- 'With G52, CI runs only the 8 ALWAYS tests (about 77 s)' leaves out the canaries. I swapped G52's sketch-fast.mjs (origin/entropy/g52-skip-same-code-tests, head 45f3566cd, the same runsAsBefore as ce8fad9f9) into a scratch git copy with the strip committed and ran `node scripts/sketch-fast.mjs --base base --dry-run`. It selected 11 tests: the 8 ALWAYS tests plus 3 tier-3 canaries (enemy_catch_trap_asset_test, codex_coverage_test, presentation_random_lint_test). `canaries()` takes the 4 fastest game.gd readers whenever any godot path changes. The code_unchanged line lists 97 tests, not 99. enemy_catch_trap_asset_test and identity_value_lint_test are missing from it because they are already picked, as canary and as ALWAYS. The cost is still small, about 7 s at width 12, so this does not change the plan. The brief's expected receipt must say 11 picked and 97 under code_unchanged.
- The overlap with C28 is in the wrong file. experimental_live_game_test.gd has 0 comments the codemod deletes (`--dry-run` on it prints nothing), so T35 never edits it, and DeathCause.line there is not a shared file. The real overlap is invariant_guards_test.gd (see missed_callers).
- A small count mismatch: 'e has 770 other and 4 smoke' does not match 'e 774 deleted'. The deletion totals are right, though. I reproduced 1,133 deletions across 99 of 111 files, with 0 refused, using `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/e*.gd sketches/core-loop/tests/i*.gd`. Applied for real, git counted 99 files, 23 insertions and 1,182 deletions; the insertions are lines that lost a trailing comment.

**Overlap with the unit in flight.**
- C28 (candidate): sketches/core-loop/tests/invariant_guards_test.gd. T35 deletes 5 comment lines there, and C28 must change or remove its `Parts._run_ref` check at :154. Their edits touch different hunks, and the codemod is idempotent, so either order works. Suggested order: C28 first, if its brief names this file. T35 then merges the gate and reruns the codemod over e*.gd and i*.gd, which deletes 0 more lines in C28's edited file unless C28 added comments, and C28 must not add any. If T35 lands first, C28 merges cleanly.
- G52 (in flight): T35 must sit on a gate tip that contains G52 before it pushes for CI. I confirmed that without G52 every changed test is picked, which matches the scope's ~106.
- T32, T34, C29, G55, G56, D16: no file overlap found. ROSTER-LOOK.md has 0 e or i test mentions. C29's tests all start with c. T34's timing rows and PATH_RULES are not touched.

**The plan the check recommends.** Keep the scope's plan: two commits (quirk tags, then the codemod plus the rivet.md:352 cite). It adds no code and no layer, and I found nothing smaller. Checks I ran on scratch copies of aef5d9cc1 with the codemod applied: `node scripts/sketch-lint.mjs --sketch core-loop` passes with the same baseline totals before and after. That covers the 20 e and i entries in scripts/sketch-lint.baseline.json, L15 counts (comment-stripped) and L16 keys, and no key-shaped entry goes stale. `node scripts/token-diff.mjs --base HEAD` printed identical. `--comment-readers` dropped to 12 of 1618, with intro_lines_test now reading same. The runner already batched it, because `batchable()` reads codeOf, so nothing about how it runs changes. check-docs reported no failure that names an e or i test. Not settled: I did not run Godot. G52 could still change in review. The quirk calls are judgement.

**What the brief must carry.**
- Name sketches/core-loop/tests/invariant_guards_test.gd as shared with C28. It reaches `Parts._run_ref` at :154. If C28 has landed, merge the gate first and rerun the codemod. Never resolve a conflict by keeping old comment lines.
- Correct the expected plain sketch:fast receipt with G52: 11 tests selected (8 ALWAYS plus 3 canaries: enemy_catch_trap_asset_test, codex_coverage_test, presentation_random_lint_test) and 97 tests listed under 'run as on the base'. enemy_catch_trap_asset_test and identity_value_lint_test are absent from that list because they are already picked.
- Drop experimental_live_game_test.gd from the C28 overlap note. It has no comment to strip and stays untouched.
- Base the branch on a gate tip that contains G52, and confirm with `git merge-base --is-ancestor <G52 merge commit> HEAD` before pushing for CI. The codemod commit can be prepared earlier.
- After the strip, run `npm run sketch:lint` and say it still passes with unchanged baseline totals (L15=124, L16=112). The slice touches 20 e and i baseline entries, and a key-shaped entry that stops offending fails lint as 'no longer offends: remove from baseline'.
- State that every quirk tag must be a whole-line `# quirk: <sentence>.` that ends in '.', '!' or '?', so the judge does not keep the next comment line. Also state that the five line-1 `# smoke:` headers are left byte-for-byte unchanged.
