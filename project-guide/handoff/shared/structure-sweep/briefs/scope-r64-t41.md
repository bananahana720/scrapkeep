# Scope of unit T41, round 64

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T41: the top-level tests whose names start with n, o, q, v or z keep only the comments the comment rule allows (LEAD-170, next slice)

**Why.** LEAD-170 deletes test comments one slice at a time, so the final lint rule can switch on without a list of exceptions. This slice is small and self-contained. It covers 22 files (`sketches/core-loop/tests/n*_test.gd`, `o*`, `q*`, `v*`, `z*`). The codemod deletes 359 comment lines in 19 of them and refuses none. Per file: natural_marks_planned 27, net_deck_fall 6, new_world_cost 24, nixie_rail 23, offer_weights 88, old_works_screens_hand 27, on_beat_hit 12, one_shot_guard 5, outfit_art 12, overpowered_pays 14, overtime_heat_danger_sounds 11, overtime 17, own_sounds 22, quick_break_gate 11, victory_lap 9, victory_sites 9, visible_odds 27, vx_wire 12, zone_schema 3. Three files have nothing to delete: net_catch_ripple, vista_atmosphere, visual_polish_regression.

The judge reads the slice as 359 `other` lines and 7 `machine` lines. The 7 machine lines are the line-1 `# smoke:` headers of natural_marks_planned, offer_weights, one_shot_guard, victory_lap, victory_sites, visible_odds and vx_wire. There is no `# quirk:`, `# fast-lane sources:`, `# lint:` or P-C marker in the slice.

No comment here is read by the runner. `--comment-readers` reads all 22 files as `same` at the tip. It still shows 10 DIFFERS rows, none of them in this slice, and still exits 1.

No live page, tool, test or script reads or cites a comment line in these files. The only two line cites are in frozen dated records (`structure-sweep/sound.md:217` cites `vista_atmosphere_test.gd:9, 199`, and `structure-sweep/world.md:67` cites `visual_polish_regression_test.gd:41`), and both files have 0 deletions.

I checked the whole slice on a scratch copy of dc43f1daf. After one quirk tag and the codemod: token-diff prints identical, a second dry-run deletes 0 in every file, and sketch-lint passes with L15=124 and L16=112 unchanged. The plain sketch:fast simulation picks 11 tests and lists 18 as running as on the base. One writer can finish it in well under a session.

**Files it would change.**
- sketches/core-loop/tests/natural_marks_planned_test.gd
- sketches/core-loop/tests/net_deck_fall_test.gd
- sketches/core-loop/tests/new_world_cost_test.gd
- sketches/core-loop/tests/nixie_rail_test.gd
- sketches/core-loop/tests/offer_weights_test.gd
- sketches/core-loop/tests/old_works_screens_hand_test.gd
- sketches/core-loop/tests/on_beat_hit_test.gd
- sketches/core-loop/tests/one_shot_guard_test.gd
- sketches/core-loop/tests/outfit_art_test.gd
- sketches/core-loop/tests/overpowered_pays_test.gd
- sketches/core-loop/tests/overtime_heat_danger_sounds_test.gd
- sketches/core-loop/tests/overtime_test.gd
- sketches/core-loop/tests/own_sounds_test.gd
- sketches/core-loop/tests/quick_break_gate_test.gd
- sketches/core-loop/tests/victory_lap_test.gd
- sketches/core-loop/tests/victory_sites_test.gd
- sketches/core-loop/tests/visible_odds_test.gd
- sketches/core-loop/tests/vx_wire_test.gd
- sketches/core-loop/tests/zone_schema_test.gd

**Searches it ran.**
- Pool row: `git show dc43f1daf:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-170\t'` gave 1 row, which I read in full. None of the items it names (the DEVICES Pins sentence, the platform_pin pointers, sketch-fast.test.mjs's exit-0 switch when the last DIFFERS row clears) is in this slice.
- Files in the slice: `git ls-tree --name-only dc43f1daf sketches/core-loop/tests/ | grep -P 'tests/[noqvz][^/]*_test\.gd$'` gave 22. The only other n/o/q/v/z names in the folder are the 22 matching `.gd.uid` files.
- Pin: on a scratch copy of the tip, `node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/n*_test.gd sketches/core-loop/tests/o*_test.gd sketches/core-loop/tests/q*_test.gd sketches/core-loop/tests/v*_test.gd sketches/core-loop/tests/z*_test.gd` printed 22 per-file total lines that sum to 359 deletions in 19 files, with 0 refused.
- Judge classes (readComments over the 22 files): 359 `other` and 7 `machine`. Every one of the 7 machine lines is a `# smoke:` header on line 1. There are 0 quirk, 0 fast-lane, 0 lint and 0 P-C lines, and every `other` comment is a whole-line comment, none inline.
- `node scripts/strip-comments.mjs --candidates` over the same five globs gave 7 lines: natural_marks_planned:4 and :206, nixie_rail:14, old_works_screens_hand:45, on_beat_hit:73, victory_lap:17 and victory_sites:7.
- A wider `grep -i -P` over every comment line, for jolt, float, import, gltf, glb, srgb, physics, deferred, headless, renderer, driver, thread, real time, frame and similar words, found 2 notes that --candidates misses. net_deck_fall_test.gd:40-41 is about physics_frame ordering and is a true quirk. outfit_art_test.gd:19-22 is about glTF renaming upper_arm.L and is history.
- `node scripts/sketch-fast.mjs --comment-readers` on the tip copy exits 1 with `10 of 1619` tests reading differently. All 22 slice files read `same`, so the slice has no runner comment reader.
- BATCH_SOLO (`scripts/lib/godot-test-runner.mjs:149`, which matches get_ticks_, OS.*, warm, hitch, cold and similar) and the smoke markers are read only from code text or the first 5 lines (MARKER_LINES = 5). quick_break_gate_test.gd:16 `# smoke: timeout=120s` sits on line 16, so the runner never reads it. The judge classes it `other`, and 120 s is below the 180 s TIMEOUT_MS floor in any case.
- Every slice file's first `extends` line at the tip is exactly `extends SceneTree`. G59's change to how that line is read cannot touch this slice.
- Markdown line cites: `git grep -n -P '(?<![a-z0-9_])(n|o|q|v|z)[a-z0-9_]*_test(\.gd)?\s*(:|#L|line |lines )\s*\d' dc43f1daf` gave 2 hits. Both are in frozen dated records and point at files with 0 deletions: structure-sweep/sound.md:217 (vista_atmosphere_test.gd:9, 199) and structure-sweep/world.md:67 (visual_polish_regression_test.gd:41).
- Mentions of each slice test anywhere else, by `git grep -l -w <name>_test dc43f1daf` for each of the 22 names: timings.json, BACKLOG.md, docs/decisions.tsv, loops.md, PLAYER-FX.md, ABILITY-MUTATIONS.md, WORLD1-DEMO-CATALYST.md, park_crown.md, W13-INTEGRATION-3.md, the structure-sweep records, WEEKLY.tsv, sound_twins.gd, the tools/blender/outfits README and mount-port.patch, test_tool_owners_test.gd, sketch-lint.baseline.json, sketch-fast.mjs (ALWAYS new_world_cost_test), selection-mutation.test.mjs, and comments in 7 m, s and u tests saying 'victory_lap_test owns it'. Each mention names a test or what it checks; none reads or quotes a comment of a slice test.
- A comment-mention grep (`..._test[^|\n]{0,80}\b(comment|header|note|says|explains|docstring)\b`) gave 1 hit, park_crown.md:148. It is a timing note about visible_odds_test, not a comment cite.
- Loaders: `git grep -n -P 'res://tests/(n|o|q|v|z)[a-z0-9_]*_test\.gd' dc43f1daf -- sketches/core-loop` gave 2. One is test_tool_owners_test.gd:25, an allowlist entry for old_works_screens_hand_test's code `screens._body` reach-in; its scan pattern `(?m)^[^#\n]*screens\._body` skips comments, and the hits are code lines 339-341. The other is tools/blender/outfits/README.md:24, a run line.
- Folder walkers over res://tests: every_script_compiles, test_tool_owners, unit/bmb_seams_case, code_citations_case, combat_helper_owners_case, mesh_fx_owners_case and world_reach_ins_case. The park pages that code_citations_case reads cite no slice test, and the lint pass on the stripped copy covers the rest.
- KNOWN-FAILING.tsv: 1 slice row, vx_wire_test (a flake keyed by name, unaffected). QUARANTINE.tsv: 0 rows. DEVICES.md and CONTRIBUTING.md name no slice test.
- OWN_SOUNDS_OUT: `git grep -n OWN_SOUNDS_OUT dc43f1daf` gave 3 hits, all in own_sounds_test.gd: comment lines 18 and 234 and the code line 236 `OS.get_environment("OWN_SOUNDS_OUT")`. The two comments are the only prose about it; I recommend stripping them anyway (see leave).
- mount-port.patch: `git grep -n mount-port dc43f1daf` gave 2 hits, both in the outfits README, which marks the patch as shipped and 'kept for context'. No test or tool applies the patch. Its outfit_art_test.gd hunk already does not apply, because `MOUNT_PATCHED := true` is on the tip.
- Code-only reads: codeOf (`scripts/lib/comment-lines.mjs:330`) keeps only `machine` comments and blanks `quirk` ones, so a new `# quirk:` tag does not make G52's runsAsBefore pick its test.
- Simulation on a scratch git copy of dc43f1daf (base commit, then a tag commit, then a codemod commit). The codemod deleted 357 comment lines (359 less the 2 the tag replaced) plus 15 blank lines. `git diff --shortstat HEAD~1` gave 19 files and 372 deletions; base..HEAD gave 19 files, 1 insertion and 374 deletions. Every non-comment deletion is a blank line (`git diff HEAD~1 | grep '^-' | grep -v '^-\s*#'` gave only 15 empty lines). The second dry-run deletes 0 everywhere. `node scripts/token-diff.mjs --base base` printed identical. `--comment-readers` still shows 10 rows. `node scripts/sketch-lint.mjs --sketch core-loop` passed with L15=124 and L16=112. `node scripts/sketch-fast.mjs --base base --dry-run` selected 11 tests (the 8 ALWAYS tests, among them new_world_cost_test, plus 3 canaries: enemy_catch_trap_asset_test, codex_coverage_test and presentation_random_lint_test) and listed 18 changed tests as running as on the base.
- Overlap: D18 and D19's pages (MOTION-SPEC, ROSTER-LOOK, PILOT-CLIPS, cosmetics pages) name no slice test, according to the per-name grep. T40, T42 and T43 own other letters. test_tool_owners_test.gd (a t file) lists old_works_screens_hand_test, but neither side edits the other's file.

**Parts.**
- **Commit 1: one quirk tag, no code token changed.** In `sketches/core-loop/tests/net_deck_fall_test.gd`, replace the two comment lines 40-41 at the tip. They read '\t# Align with a physics_frame boundary before placing the ball so the next physics tick's' and '\t# flow._physics_process() always runs before the following await physics_frame resumes.' and sit directly above the first `await physics_frame` in `_initialize`. Replace them with one line that keeps the single tab: '\t# quirk: Godot emits physics_frame before the tick's _physics_process calls, so the test starts on a tick boundary before it places the ball.' The line must end in '.', or the judge keeps the next comment line. The judge classes it `quirk/whole-line` (checked). The note earns a tag because without it the first `await physics_frame` looks like a redundant line someone would delete, and it records the engine's ordering of the signal and the node callbacks. That is the same kind of note as T39's hit_stop_ticks tag and the existing `src/combat/pack_pressure.gd:169` tag. Tag nothing else. The diff is 1 insertion and 2 deletions.
- **Commit 2: run the codemod.** From the repository root, run `node scripts/strip-comments.mjs sketches/core-loop/tests/n*_test.gd sketches/core-loop/tests/o*_test.gd sketches/core-loop/tests/q*_test.gd sketches/core-loop/tests/v*_test.gd sketches/core-loop/tests/z*_test.gd`, passing the five globs as separate arguments. Expect exactly 357 deletions in 19 files with 0 refused. `git diff --shortstat HEAD~1` shows 19 files, 0 insertions and 372 deletions; the 15 extra are blank lines the codemod drops with whole-line blocks. The whole branch against the base shows 19 files, 1 insertion and 374 deletions.

The seven line-1 `# smoke:` headers stay byte for byte: natural_marks_planned, offer_weights, one_shot_guard, victory_lap, victory_sites, visible_odds and vx_wire. G52 compares them.

quick_break_gate_test.gd:16 `# smoke: timeout=120s` is deleted with its block. That is correct: the runner reads markers only on lines 1-5, and testTimeoutMs, which G52 compares, reads the same before and after. Do not move it to line 1, because that would change the runner's reading and make G52 pick the test.

The codemod also strips every other candidate the scout looked at, because each describes the project, a measurement history or an evidence limit rather than an outside quirk the code works around. That covers natural_marks_planned 4-19 (MARK-HITCH timings), 81-82, 94-96 and 205-206 (EventGround.trimesh, which the code names); nixie_rail 10-25; old_works_screens_hand 44-45 ('headless dummy renderer draws no pixels', an evidence limit); on_beat_hit 72-74 (the typed-parameter ERROR belongs to src, and the case's labels say what it checks); outfit_art 19-22 and 98-100 (history from before the port note; `MOUNT_PATCHED` is already true, and the glTF rename is handled in src); own_sounds 18-19, 57 and 206-207; overtime_heat_danger_sounds 120; victory_lap 17-18; and victory_sites 4-10.

No Markdown page, tool, script or other test changes.

**Left, with reasons.**
- The seven line-1 `# smoke:` headers, including the parenthetical reasons on offer_weights, one_shot_guard, victory_lap, visible_odds and vx_wire. The judge keeps the whole line, and changing any byte changes the header G52 compares, so the test would be picked again.
- The two Markdown line cites, structure-sweep/sound.md:217 (vista_atmosphere_test.gd:9, 199) and structure-sweep/world.md:67 (visual_polish_regression_test.gd:41). Both pages are frozen in scripts/ci/dated-records.json, and both test files have 0 deletions, so the cites stay true.
- `sketches/core-loop/tools/blender/outfits/mount-port.patch`. Its outfit_art_test.gd hunk has context from comment lines 20-22, but the README marks the patch as shipped and 'kept for context', no tool applies it, and its hunk already does not apply because MOUNT_PATCHED is true. Editing it would rewrite a record.
- `const MOUNT_PATCHED := true` and its dead `if not MOUNT_PATCHED` branches in outfit_art_test.gd. Removing them changes code, not comments, so it is outside a comment-only slice. It is a later dead-code lead.
- OWN_SOUNDS_OUT's only prose is own_sounds_test.gd:18-19 and 234, which this slice strips. The code line `OS.get_environment("OWN_SOUNDS_OUT")` names the variable. A one-line note in a live sound page is optional and not needed for this unit.
- The three files with nothing to strip (net_catch_ripple_test, vista_atmosphere_test, visual_polish_regression_test) are not touched.
- sketch-fast.test.mjs's --comment-readers CLI test (owned by G59) keeps expecting exit 1. The slice has no DIFFERS row, so the 10 rows stay.
- The timing rows in scripts/sketch-fast.timings.json are keyed by path and need no edit. The vx_wire_test row in KNOWN-FAILING.tsv is keyed by name and is unaffected.
- The comments in other tests that say 'victory_lap_test owns it' (mind_fight, spine_run, spine_worlds, structure_rows, stub_boss_phase, ui_worlds) belong to the m, s and u slices.
- The pool.tsv and units.tsv records for LEAD-170 are the Gate's to update after the merge.

**Done looks like.** The 19 changed n, o, q, v and z test files hold no comment except the seven line-1 `# smoke:` headers (unchanged byte for byte) and the one `# quirk:` tag in net_deck_fall_test.gd. The codemod deleted 357 lines, and its dry-run over the five globs now deletes 0 in all 22 files. `npm run check:token-diff -- --base origin/entropy/gate` prints identical. `node scripts/sketch-fast.mjs --comment-readers` still shows 10 DIFFERS rows, none in this slice, and still exits 1. `npm run sketch:lint` passes with L15=124 and L16=112 unchanged. The plain sketch:fast selects 11 tests (8 ALWAYS plus 3 canaries) and lists 18 as running as on the base; new_world_cost_test is absent from that list because it is already picked as ALWAYS. No Markdown, script or tool file changes and no comment is added or reworded. Every check passes. A draft pull request against entropy/gate titled 'T41: the top-level tests starting with n, o, q, v and z keep only the comments the comment rule allows' gives the 357 count, the tag and the token-diff result.

**Focused tests.**
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/n*_test.gd sketches/core-loop/tests/o*_test.gd sketches/core-loop/tests/q*_test.gd sketches/core-loop/tests/v*_test.gd sketches/core-loop/tests/z*_test.gd (on the base: 359 in 19 files; after: 0 in every file)
- npm run check:token-diff -- --base origin/entropy/gate (identical)
- node scripts/sketch-fast.mjs --comment-readers (all 22 slice tests read same; still 10 rows, exit 1)
- node --test scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs
- SMOKE_SLOTS=3 npm run sketch:fast -- --base <base SHA> (plain; expect 11 selected: app_shell, asset_registry, colour_meanings, every_script_compiles, identity_value_lint, new_world_cost, test_tool_owners, unit_suite, plus canaries enemy_catch_trap_asset, codex_coverage, presentation_random_lint; 18 listed as running as on the base)
- SMOKE_SLOTS=3 npm run sketch:fast -- --base origin/entropy/gate --base-check --test net_deck_fall_test --test quick_break_gate_test --test outfit_art_test --test on_beat_hit_test --test old_works_screens_hand_test (extra call started together with the plain one, about 32 s serial. It runs the tagged file; the file whose dead line-16 smoke header goes; the file whose comments sat over the MOUNT_PATCHED branches; the Godot ERROR-line case; and test_tool_owners' allowlisted reach-in)
- npm run sketch:lint (passes; L15=124, L16=112 unchanged)
- npm test, npm run lint:js, npm run check:docs (the template's checks; no Markdown changes)

**Risks.**
- Tagging net_deck_fall_test is a judgement call. The alternative is to strip it like everything else, since it describes documented engine order rather than a bug. I tag it because the code it guards looks redundant without the note. If the Gate prefers no tag, commit 1 disappears and the codemod deletes 359.
- G59 (in flight) owns scripts/lib/comment-lines.mjs, the judge. If G59 lands first and changes how the judge classes comments, the counts could move. Merge the gate tip, rerun the dry-run pin and the codemod (it is idempotent), and report the new number. Never keep old comment lines to resolve a conflict.
- The vx_wire_test flake row in KNOWN-FAILING.tsv: the plain call does not run vx_wire_test, because it runs as on the base. If a writer adds it to an extra call and it flakes, the row covers it.
- The slice is far smaller than the 100-130-file target that earlier slices used (22 files). That is fine for one writer, but the review and CI overhead per deleted line is higher. The coordinator could pair it with another candidate's writer if it wants fewer units in flight.

**Not settled.**
- I did not run Godot. The claim that the tag is correct about Godot 4.7.2 (SceneTree emits physics_frame before nodes' _physics_process in the same tick) rests on engine knowledge and on the existing comment's wording, not on a probe. The tag changes no token, so a wrong tag cannot break the test, only mislead a reader.
- The pick simulation used a plain git copy of dc43f1daf with no remote. The real call's base may be a newer gate tip once T37, T38, T39, C30, G59 or G60 land. None of them touches a slice file, but the canary picks can change with the base.
- Whether old_works_screens_hand_test.gd:44-45 ('the headless dummy renderer draws no pixels') should be tagged is a judgement call. I strip it as an evidence limit because the code's way of reading frames through their parts is not a workaround a reader would misread. T39 tagged a similar note in hud_phase_read only because the code there computes an estimate in place of glyph bounds.
- Overlap with the other round-64 candidates: no file overlap with T40, T42, T43, D18 or D19, and none with any unit in flight. The landing order does not matter; T41 can land first or last.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scope holds as written. I re-ran it end to end on a scratch git copy of dc43f1daf (archive at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t41full: base commit, then the tag commit, then the codemod commit).

Results:
- **Pin dry-run:** 359 deletions in 19 files. The per-file numbers match. vista_atmosphere and visual_polish_regression delete 0, and so does net_catch_ripple.
- **Tag site:** net_deck_fall_test.gd lines 40-41 read exactly as quoted, and the one-line `# quirk:` replacement survives the codemod.
- **Codemod commit:** `git diff --shortstat HEAD~1` gives 19 files and 372 deletions. Against the base it gives 19 files, 1 insertion and 374 deletions. The only deleted lines that are not comments are 15 blank lines.
- **Second dry-run:** 0 in every file.
- **Token compare:** `node scripts/token-diff.mjs --base base` prints `identical`.
- **Lint:** `node scripts/sketch-lint.mjs --sketch core-loop` passes with 0 findings and L15=124, L16=112.
- **Comment readers:** `--comment-readers` exits 1 with 10 of 1619 DIFFERS rows (hero_assets, lore_unlock, screens_first_last, sitting_played_run, tally_look, title_thump, ui_caller_bubble, ui_corner_column, ui_lore_wiring, w46_hud_findings). All 22 slice files read `same`.
- **Plain pick:** `sketch-fast --base base --dry-run` selects 11 tests: the 8 ALWAYS tests plus the canaries enemy_catch_trap_asset, codex_coverage and presentation_random_lint. It lists the same 18 tests as running as on the base.
- **Node tests that read the sketch tree all pass on the stripped tree:** `node --test scripts/ci/selection-mutation.test.mjs` passes 19 of 19. Its folder-guard list includes new_world_cost_test, and folderGuards reads the code-only index (`codeOfFile` in `sketch-fast.mjs`). strip-comments.test, comment-lines.test and sketch-fast.test pass 144 of 144.
- **Full suite:** `node scripts/ci/node-tests.mjs` passes 1660 of 1683. The 8 failures are environment-only in the scratch copy: no playwright or node_modules, no remote for the pre-push hook tests, and orchard-renderer. None reads a slice file.

Searches the scout did not run, all with no blocking result:
- **Tests that read their own source:** `git grep -n -P 'source_code|get_stack|FileAccess|get_file_as_string|print_debug|get_script\(\)|SourceScan'` over the five globs found 11 hits. Every read targets a `res://src` file (nixie_rail.gd, ui/*.gd, highdraft_scenery.gd, the src scan in new_world_cost). No slice test reads a test file or depends on a line number.
- **new_world_cost_test scope:** it scans only `res://src` (ROOT and HOMES), so stripping test comments cannot move its PINS.
- **Smoke header readers:** `git grep -n -P 'smoke:|MARKER_LINES'` over scripts and tools: every reader is limited to MARKER_LINES=5. selection-mutation.test.mjs:293 pins posture_bands_test, not a slice file.
- **Line cites, wider pattern:** `L\d+`, `line(s) N`, `:N` and `#LN` within 40 characters of each of the 19 changed names: 0 hits anywhere.
- **Quoted comment text:** I took a 28-character piece of each of the 340 deleted comment lines of 36 characters or more and searched for it outside the slice with `git grep -F`. 13 pieces matched, and none cites a test comment:
  - lane-ledger.tsv:132 is a commit title.
  - W13-INTEGRATION-3.md:662, DECISIONS.md:243, DESIGN-NOTES.md:3021 and :3023, loops.md and STORY-MAP.md share design wording.
  - registry.d JSON paths and fleet_rogue_hand, highdraft_*_test comments share stock phrases.
  - mount-port.patch is the frozen patch the scout already listed.
- **The strip calls hold, because src already holds the knowledge:**
  - player_fx.gd:504 and :649 carry the typed-parameter `# quirk:` tags behind on_beat_hit_test's lines 72-74.
  - player_fx.gd:1696 tags the headless Dummy renderer (old_works_screens_hand_test lines 44-45).
  - hero_assets.gd `_mount_on_bones` handles the glTF dot rename in code with `validate_node_name()` (outfit_art_test lines 19-22).
- **Remaining outside-quirk scan:** a scan of the deleted text for godot, engine, headless, gpu, driver, process_frame, physics_frame, deferred, float, import, gltf, renderer and thread found no outside quirk beyond net_deck_fall 40-41.

Overlap: none.
- D18 and D19's pages (MOTION-SPEC.md, the cosmetics assets) name no slice test. The only hit was cosmetics.gd's `paint_sable_overtime` id, which is not a test.
- T40, T42 and T43 own other letters.
- T37, T38, T39 and C30 own d, f, g, h, j, k and table_invariants.
- G59 and G60 own scripts this unit only runs.

Landing order is free. I found no plan that leaves less code. Dropping the tag would save one line, but it would lose the only record of why the first `await physics_frame` exists, so keep commit 1.

**What the brief must carry.**
- Base: the writer confirms `git rev-parse HEAD` equals the entropy/gate tip named in the brief, dc43f1daf or a newer one, before the first write, and stops on a mismatch. If G59 (scripts/lib/comment-lines.mjs) lands first, merge the gate tip and rerun the dry-run pin before the codemod. Report the new count, and never keep a comment to settle a conflict.
- Make the commit-1 tag edit with the file edit tool, not a shell script. Replace exactly net_deck_fall_test.gd lines 40-41 at the tip ('\t# Align with a physics_frame boundary ...' and '\t# flow._physics_process() always runs before ...') with the single tab-indented line '\t# quirk: Godot emits physics_frame before the tick's _physics_process calls, so the test starts on a tick boundary before it places the ball.' Commit 2 is only `node scripts/strip-comments.mjs` with the five globs as separate arguments, as in T39.
- Shell note for zsh: write ${REV}:path with braces, because `$T:s...` is read as a zsh modifier and silently shows the wrong object. Use git grep -P, never -E with \b.
- Expected numbers for the writer to report: the codemod commit is 19 files, 0 insertions and 372 deletions (357 comment lines and 15 blank lines). The branch against the base is 19 files, 1 insertion and 374 deletions. The second dry-run deletes 0 in all 22 files. token-diff prints identical. sketch-lint passes with L15=124 and L16=112. --comment-readers still shows the same 10 DIFFERS rows (none n/o/q/v/z) and exits 1.
- Keep the seven line-1 `# smoke:` headers byte for byte: natural_marks_planned, offer_weights, one_shot_guard, victory_lap, victory_sites, visible_odds, vx_wire. Let the codemod delete quick_break_gate_test.gd line 16 `# smoke: timeout=120s`, because the runner reads markers only on lines 1-5. Do not move it to line 1.
- Do not edit sketches/core-loop/tools/blender/outfits/mount-port.patch, the frozen pages structure-sweep/sound.md and world.md (listed in scripts/ci/dated-records.json), `const MOUNT_PATCHED := true` or its dead branches, sketch-fast.timings.json, KNOWN-FAILING.tsv, or any m, s or u test that says 'victory_lap_test owns it'.
- Focused checks: start the plain `SMOKE_SLOTS=3 npm run sketch:fast -- --base <base SHA>` together with the extra call `SMOKE_SLOTS=3 npm run sketch:fast -- --base <base SHA> --base-check --test net_deck_fall_test --test quick_break_gate_test --test outfit_art_test --test on_beat_hit_test --test old_works_screens_hand_test`. The plain call is expected to select 11 tests (8 ALWAYS plus 3 canaries) and to list 18 as running as on the base. Also run `node --test scripts/ci/selection-mutation.test.mjs scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs`. selection-mutation pins the folder-guard list that includes new_world_cost_test; it passed 19 of 19 on the stripped tree.
- Run every shell, Godot, test and lint command in the foreground to completion, and never end the turn while a command is still running in the background. Open a draft PR against entropy/gate.
- Record the judgement calls in the PR so the Gate can overturn them:
- net_deck_fall_test is tagged as a quirk.
- old_works_screens_hand_test lines 44-45 (headless renderer) and on_beat_hit_test lines 72-74 (typed parameter) are stripped, because src already tags those quirks at player_fx.gd:504, :649 and :1696.
- outfit_art_test lines 19-22 (glTF dot rename) are stripped, because hero_assets.gd `_mount_on_bones` handles the rename with validate_node_name().
