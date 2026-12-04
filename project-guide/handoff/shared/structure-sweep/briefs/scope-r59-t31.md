# Scope of unit T31, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T31: strip explanatory comments from the top-level tests/c*.gd (LEAD-170 slice)

**Why.** LEAD-170 (pool.tsv line 389, open) still has the top-level test slices to do. The c slice is the largest one left: 131 files and 1783 comments the codemod would remove. At 9971417d3 the codemod's dry run removes them from 120 files and refuses none. Every code token stays the same, every runner reading stays the same, and the lint passes with its baseline unchanged. The slice also clears one of the 17 rows that --comment-readers reports (call_in_test). The work is mechanical, and each check settles in seconds, apart from the one plain sketch:fast call.

**Files it would change.**
- sketches/core-loop/tests/c*.gd (131 files; the codemod changes 120: every c*.gd except camp_interact_rebind_test, camp_station_keys_test, class_portraits_test, colour_cvd_test, combat_juice_elevation_test, companion_primer_expiry_test, cosmetic_trail_allocation_test, craft_lookdev_shader_test, craft_materials_pin_test, craft_mesh_helper_owners_test, craft_pipeline_integration_test)
- sketches/core-loop/tests/crown_warden_bot_test.gd (smoke header trim)
- sketches/core-loop/tests/cage_contract_test.gd, camp_living_test.gd, camera_tight_test.gd (quirk tags)
- docs/art/reference/MOTION-SPEC.md (line 30 only)
- sketches/core-loop/design-v3/pilots/kest.md (line 447 only)
- sketches/core-loop/design-v3/pilots/cannon.md (lines 505 and 578 only)

**Searches it ran.**
- git ls-tree --name-only 9971417d3 sketches/core-loop/tests/ | grep -P '^sketches/core-loop/tests/c[^/]*\.gd$' | wc -l -> 131
- scratch copy (git archive 9971417d3 | tar into scratchpad/t31): node scripts/strip-comments.mjs --dry-run sketches/core-loop/tests/c*.gd -> summed 'would delete 1783 in 120 of 131 files', 0 refused, exit 0
- real strip in the scratch copy -> git diff --shortstat: 120 files changed, 29 insertions(+), 1920 deletions(-); the 29 insertions are code lines that lost a trailing comment, e.g. chain_readout_test.gd:84 '_game.flow.state = 7  # DEAD' and consumables_test.gd:102 'choose_class(1) # Rivet'
- node scripts/strip-comments.mjs --candidates sketches/core-loop/tests/c*.gd -> 18 candidates in 15 files (judged in parts)
- git grep -n -P '#\s*(quirk|smoke|fast-lane sources|lint)\b' 9971417d3 -- 'sketches/core-loop/tests/c*.gd' -> 9 lines: 6 '# smoke:' on line 1 (camp_stations_smoke, challenge_dials, chaser_lead, chaser_speed, contact_orders_all, crown_warden_bot) and 3 '# smoke:' below line 5 (call_in_test:25 timeout=180s, cobalt_floor_test:16 timeout=120s, cobalt_rung_voice_test:18 timeout=120s); no quirk:, lint:, fast-lane or P-C block markers
- git grep -n -P '#\s*quirk:' 9971417d3 -- sketches/core-loop -> about 110 tags; used to find the owners of the engine notes listed in parts
- git grep -n -P '#.*\b(Jolt|PhysicsServer|physics (step|tick|server)|float32|MultiMesh|freed|deferred|RID|glTF|winding|thread|sync_to_physics|time_scale|bus|...)\b' 9971417d3 -- 'sketches/core-loop/tests/c*.gd' (whole-line comments only) -> about 45 lines; besides the candidates, 2 more engine notes: camera_tight_test.gd:485 and :532 (a shape cast that starts inside a shape skips it)
- scripts/lib/godot-test-runner.mjs: MARKER_LINES = 5, TIMEOUT_MS = 180_000; sketch-fast.timings.json: call_in 6.2 s, cobalt_floor 3.4 s, cobalt_rung_voice 5.2 s, so the three smoke lines below line 5 never applied and change nothing
- runner-reading proof (scratch script comparing isBot, isSolo, testTimeoutMs, testFixedFps and batchable of HEAD against the working tree for every tests/c*.gd) -> 0 of 131 differ, both for the plain strip and for the tag commit plus the strip
- node scripts/sketch-fast.mjs --comment-readers -> base 9971417d3: 17 of 1618 differ (3 are b* rows, cleared by T29; call_in_test.gd 'batch false/true' is the only c* row); after the strip: 16 of 1618, call_in_test cleared, still exit 1
- node scripts/token-diff.mjs --base HEAD -> plain strip: identical; with the tag commit: only crown_warden_bot_test.gd:1 PRAGMA('smoke:solo timeout=330s (one isolated...the cap') -> PRAGMA('smoke:solo timeout=330s')
- second --dry-run after the strip -> 0 in 0
- node scripts/sketch-lint.mjs --sketch core-loop on the stripped copy -> 'sketch-lint pass: 0 findings', baseline counts unchanged (L15 lists 8 c* tests; L26 lists no tests/ key)
- git show 9971417d3:scripts/godot-home.test.mjs: SPELLS_GODOT_PATH has no tests/ entry; git grep for GODOT_PATH_SPELLING-like strings in tests/c*.gd -> 0, so godot-home.test.mjs needs no edit
- c* names (cnames.txt) searched across the tree -> 85 files, none of them reads a c* test's raw text: mind_quiet_gun_test and cannon_ultimate_variants_test extend cannon_ultimate_test, tree_bot_run and char_bot_sable_test extend char_bot_test, world_one_shell_rivet_test preloads cage_contract_test (code only); scripts/gate/contact-orders-receipt.mjs runs contact_orders_all_test and reads its output, not its source; selection-mutation.test.mjs folder-guard list unchanged (guard same/same for every c* test)
- tests that scan whole folders and include res://tests (test_tool_owners_test, unit/bmb_seams_case, code_citations_case, combat_helper_owners_case, mesh_fx_owners_case, world_reach_ins_case) -> absence checks, comment-blind, or pinned to non-c files; deleting comments cannot turn them red
- git grep for line cites into c* tests in *.md -> accurate today and broken by the strip: MOTION-SPEC.md:30 'cage_contract_test.gd:306-312' (the ring checks move to 252-254) and kest.md:447 'tests/char_combat_test.gd:327-441' (functions at 330-444, then 307-412+); cannon.md:505/578 'steps a to j' name the '# --- a.' to '# --- j.' section comments of cannon_kit_test.gd that the strip removes; already stale before the strip: rivet.md:351-352, cannon.md ':81-97', CUSTOMIZE.md:470, research/PAINT-TRACE-2026-10-16.md:27/56
- git grep MG-14 / W1-120 -> BACKLOG.md:6883 and :6724 hold contact_orders_all_test's closing argument and its 'not claimed' case, so nothing is lost
- dated-records.json -> none of MOTION-SPEC.md, kest.md or cannon.md is listed

**Parts.**
- **1. Pre-strip commit: one-line smoke header and three quirk tags.** crown_warden_bot_test.gd lines 1-3 become one line, '# smoke: solo timeout=330s'. Otherwise the codemod keeps line 1 and cuts lines 2-3, which ends the header mid-sentence at 'the cap', the same problem T29 had with boss_weak_parts_test. This is T30's fix for run_tier_dials_test; the timing evidence stays in git history. Rewrite three engine notes in place as one-sentence quirks, each ending with a full stop, so the judge's continuation rule (a quirk line without end punctuation keeps the next line) strips the rest. (a) cage_contract_test.gd:239 becomes '# quirk: Godot flips glTF winding, so a face counts as radial whatever its winding.'; the code's absf(n.dot(...)) depends on it, and line 240 goes in the strip. (b) camp_living_test.gd:179 becomes '# quirk: a headless run keeps no MultiMesh colours, so the inks are read where the hub picks them.' (T28 precedent: arena_waking_dress_test). (c) camera_tight_test.gd:532 becomes '# quirk: a shape cast that starts inside a shape skips it, so the drum stops short of the arm's probe at contact.' No src file holds this note (Warden.camera_shell_reach does not have it), and the FITTED cap and _drum rely on it. Its twin at :485 goes in the strip. Simulated: 4 files, +4 -6.
- **2. Strip commit.** node scripts/strip-comments.mjs with the 131 explicit sketches/core-loop/tests/c*.gd paths. Expected: 'deleted 1778 in 120 of 131 files', 0 refused; git diff 120 files, 29 insertions, 1915 deletions. Kept: 9 comment lines, the 6 line-1 '# smoke:' headers and the 3 quirks. Engine notes left to go because another file owns them: cache_waking_pylon_lit_test:22 (freed light crashing Forward+, owned by src/presentation/world_look.gd:541), contact_order_test:10 and crush_order_repeat_test:9 (physics server contact order, owned by src/movement/rigid_ball.gd:289 and ball_rules.gd:105). Notes left to go because they are not engine quirks: cobalt_rung_voice_test:16-17 (the game's headless audio path, an evidence-limit note), combat_delivered_damage_test:267 (scooter design), and the 'Evidence limit' and 'headless' descriptions. The three '# smoke:' lines below line 5 go too; they never applied.
- **3. Doc pointers the strip breaks (same commit as the strip).** MOTION-SPEC.md:30: 'pinned at cage_contract_test.gd:306-312' becomes a pointer that names the checks: cage_contract_test's 'ring reaches the aim', 'ring stays level' and 'ring rate'. kest.md:447: drop ':327-441' and keep 'tests/char_combat_test.gd' (the six functions are already named). cannon.md:505 and :578: 'steps a to j' named section comments that the strip removes, so reword them to cannon_kit_test's existing `_steps` checks, and drop '(`:81-97`)' at 505. Leave the 'dated header' wording; it belongs with D14 and LEAD-363.
- **4. Checks.** Each step takes seconds except sketch:fast. Run token-diff --base on the base commit and expect only the crown_warden_bot_test PRAGMA difference. Run a second --dry-run and expect 0 in 0. Run the runner-reading proof (isBot, isSolo, testTimeoutMs, testFixedFps, batchable before and after) and expect 0 of 131 to differ. Run node scripts/sketch-fast.mjs --comment-readers and expect 16 of 1618, or 13 if T29 has landed first; call_in_test leaves the list and the exit status stays 1. Then make one plain npm run sketch:fast -- --base origin/entropy/gate call, then npm run sketch:lint, npm run check:docs and npm run check:project (Markdown changed). There is no scripts/ change, so lint:js and format-changed have nothing to check.

**Left, with reasons.**
- The other five line-1 smoke headers keep their explanations in parentheses. The judge keeps them whole and none is cut; T30 left its seven alone too.
- chain_readout_test.gd:84 '_game.flow.state = 7  # DEAD' and consumables_test.gd:102 'choose_class(1) # Rivet' lose the word that named the number. Using Flow's DEAD enum would need a new preload and would change code tokens, so file a lead and do not do it in a comment slice.
- Design-page cites that were stale before T31 (rivet.md:351-352, cannon.md 're-pinned with a dated header', CUSTOMIZE.md:470) go to D14 or a line added to LEAD-363. research/PAINT-TRACE-2026-10-16.md is a dated trace; leave it.
- scripts/godot-home.test.mjs: no c* entry and no c* spelling, so no edit.
- sketch-fast.test.mjs's CLI exit-status expectation: 16 rows remain, so it changes only in the last slice.
- camera_tight_test.gd:485's note that W2 is green with or without any ignore code is a note that the guard is weak, not a quirk. It goes in the strip; the writer may restate it in the PR text or a lead.

**Done looks like.** On one branch off the gate tip there are two commits: the tag and header commit (4 files) and the strip commit (120 tests plus 3 Markdown pages). tests/c*.gd keeps exactly 9 comment lines: 6 line-1 '# smoke:' headers, each one whole line, and 3 one-sentence '# quirk:' lines. A second dry run reports 0. token-diff shows only the crown_warden_bot_test pragma. The runner-reading proof shows 0 of 131 differing. --comment-readers reports 16 of 1618 (13 if T29 landed first), with call_in_test gone. The plain sketch:fast call, sketch:lint, check:docs and check:project are green, or a red is shown to be intermittent by a rerun alone and on the base. The PR text lists every quirk kept or dropped with its owner and the expected figures.

**Focused tests.**
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; it picks the 120 changed tests plus dependents mind_quiet_gun_test, tree_bot_test via tests/trees/tree_bot_run.gd, world_one_shell_rivet_test; serial timings for the c* tests sum to about 1411 s, with contact_orders_all 153 s, crown_warden_bot 109 s, camera_tight 95 s, char_bot 65 s)
- node scripts/token-diff.mjs --base <base commit>
- node scripts/strip-comments.mjs --dry-run <131 paths> (second run, expect 0)
- node scripts/sketch-fast.mjs --comment-readers
- runner-reading proof script (isBot/isSolo/testTimeoutMs/testFixedFps/batchable, HEAD~2 against the working tree, over tests/c*.gd)
- npm run sketch:lint
- npm run check:docs
- npm run check:project

**Risks.**
- Long bot and timing tests in the slice (contact_orders_all_test at 153 s against a 360 s cap, crown_warden_bot_test, camera_tight_test, char_bot_*) can go red on a loaded box. The change is comment-only with identical tokens, so rerun alone and on the base before calling a red (see LEAD-364 for T30's intermittent Linux red).
- File overlap with C25: LEAD-69 moves camp_scrapbook_test.gd off the forwarders, and T31 strips 16 lines there. Land C25 first if both are ready, because T31 resolves a conflict by rerunning the codemod on the merged file.
- File overlap with T33: LEAD-356 rewords the CK-5 labels in clutter_kit_asset_test.gd at lines 64 and 75, and T31 deletes comments at 5, 69, 129 and 212-213. The hunks are separate, so a clean merge is expected; the same ordering advice applies.
- Possible overlap with C27: companion_primer_test.gd and companion_ram_test.gd reach into ctx.spawner privates (_clock, _primed, _start_attempt, _spring_until, _patterns, _fire). LEAD-32 does not name them, but if C27 moves every test caller it shares these files. Possible overlap with C26: consumables_test.gd:77 reads ancient_enamel. In both cases the codemod rerun resolves it.
- No file overlap with T29 (b*), T25 (tree_bot_test, seed_replay_test, sketch-fast.mjs, selection-mutation.test.mjs), T32 (p*), G51 or D14, as long as D14 keeps to the LEAD-363 pages and does not also take MOTION-SPEC.md, kest.md or cannon.md.
- The size is 131 files and 1778 lines, larger than T30 (74 files) and T28 (90 files), but mechanical; the plain sketch:fast call is the long step.

**Not settled.**
- Whether reviewers count camera_tight_test's cast note and cage_contract_test's glTF winding note as 'true quirks with no other owner'. The winding one has a similar src tag (destructible_kit.gd:250), but T28 kept a test-level winding tag the same way. The writer may instead drop either one, which raises the strip count by 1 each.
- cobalt_rung_voice_test's 'headless bus skips it' was judged to be the game's own headless audio path (audio.gd bakes_ahead_on reads the Dummy driver and headless), not an engine quirk. I settled this by reading, without running Godot.
- Exact --comment-readers figure at landing time depends on whether T29 lands first (16 without it, 13 with it).
- I did not run Godot or the sketch:fast pick, so the dependent tests named in focused_tests come from reading extends/preload, not from a --dry-run pick list.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- docs/art/reference/MOTION-SPEC.md has six more lines citing cage_contract_test.gd line numbers, not just line 30. Line 18 cites :60-69, line 127 cites :47, 66-67, 414, line 206 cites :47-48, 66-67, 412-414, line 207 cites :313-315 and :297-315, line 214 cites :60-69, and line 215 cites :41-48, 66-69, 406-414. Search: git grep -n -o -P '\bc[a-z0-9_]*_test(\.gd)?`?\s*\(?`?:\d+(-\d+)?' 9971417d3 -- '*.md' returned 22 cites, 8 of them in MOTION-SPEC. At base, 41-48 are the constants CORE_LIMIT..CANNON_FOLD, 60-69 are the KNOWN_OVER comment block plus the const, and 297-315 is the gimbal loop and its checks. After the strip, CORE_LIMIT is at 12, FOLD at 18-19 and KNOWN_OVER at 27, lines 60-68 are deleted, and the ring checks are at 252-257. Every one of these cites breaks.
- sketches/core-loop/design-v3/pilots/rivet.md:64 cites `tests/char_kits_test.gd:255`. That is accurate today (`var ring_ok := Combat.in_ring(...)`) and moves to 241 after the strip.
- sketches/core-loop/design-v3/pilots/rivet.md:352 cites `char_combat_test.gd:184-199`, the tapped blast ring. That is accurate today: the section comment at 184, then `_edge_start` and `_check_edge` for runner_gunner. The strip deletes line 184 and shifts the rest. Only the char_movement_test.gd:232-255 cite on that line was stale already.
- sketches/core-loop/design-v3/pilots/cannon.md:503 cites cannon_kit_test.gd `:18-23` for 'the real game, calm, stage 1, targets held in place'. That content is the comment block at lines 20-25, which the strip deletes outright. The scope names only 505 and 578.

**Claims in the scope that are wrong.**
- Part 3 says the doc pointers the strip breaks are MOTION-SPEC:30, kest:447 and cannon:505/578. That list is incomplete: MOTION-SPEC lines 18, 127, 206, 207, 214 and 215, rivet.md:64 and :352, and cannon.md:503 also break (see missed_callers).
- 'rivet.md:351-352 already stale before the strip' is only half right. Line 351 (char_kits_test :71-77, :113-141) and the char_movement_test cite on 352 are stale, but the char_combat_test.gd:184-199 cite on 352 is accurate today.
- 'CUSTOMIZE.md:470 already stale' is only half right. :198 is stale (the mask re-pin is now at 205-210), but `customization_system_test.gd:181` is accurate: it is the dated 'Re-pinned 2026-10-10' comment that the strip deletes. The same line also cites profile_store_test and pilot_locks_test, which belong to the p slice (T32).
- camp_scrapbook_test.gd loses 17 lines to the strip, not 16 (git diff --numstat 0/17 in a scratch strip). This does not change the plan.
- Possible C27 overlap: `git grep -c -P 'spawner\._|...'` finds no dotted ctx.spawner._ reaches in the c tests. The private names show up through local variables in 18 c files (camp_hub, cannon_kit, cannon_ultimate, companion_*, consumables and others), so how far C27 overlaps depends on its brief, which I could not read. It is not limited to companion_primer and companion_ram.

**Overlap with the unit in flight.**
- T29 (PR 1511, origin/entropy/t29-tests-b-comments): no file overlap. Its non-b diff against 9971417d3 is empty. It still leaves boss_weak_parts_test's header cut mid-sentence, so T31's one-line header for crown_warden_bot_test follows T30, not T29. If T29 lands first, --comment-readers reads 13, not 16.
- T25: no file overlap. tree_bot_test.gd extends tests/trees/tree_bot_run.gd, which extends char_bot_test.gd, so the sketch:fast pick only runs tree_bot_test. selection-mutation.test.mjs's folder-guard list holds context_heading_test, colour_meanings_test and craft_mesh_helper_owners_test, and --comment-readers shows guard same/same for all of them after the strip. No edit is needed.
- C25 (LEAD-69): camp_scrapbook_test.gd, where the strip removes 17 lines. Land C25 first, or rerun the codemod on the merged file.
- T33 (LEAD-356): clutter_kit_asset_test.gd. The labels are at 64 and 75; the strip hunks are at 5, 69, 129 and 212-213. The hunks are separated by unchanged lines, so a clean merge is expected.
- C26 (rule B6): consumables_test.gd holds the memo_b6_ok check at lines 77-79, and the strip deletes the 'B6 compliance' header lines 3-7. If C26 deletes or moves that check, the files overlap. Land C26 first or rerun the codemod.
- C27: possible overlap with up to 18 c test files that reach spawner privates through local variables. This depends on C27's file list.
- D14 / T32: if T31 takes the rivet.md and MOTION-SPEC cites, D14 must not also edit rivet.md or MOTION-SPEC.md. CUSTOMIZE.md:470 mixes c and p cites, so give it to one unit only (T32 or D14, after T31).

**The plan the check recommends.** Keep parts 1, 2 and 4 as scoped. I re-ran them in a scratch copy and they reproduce exactly:
- Dry run: 1783 in 120 of 131 files.
- After the tag commit (+4 -6 in 4 files), the strip removes 1778 lines in 120 files; git diff shows 29 insertions and 1915 deletions.
- 9 comment lines remain: 6 line-1 smoke headers and 3 quirk tags.
- token-diff shows only the crown_warden_bot PRAGMA. A second dry run reports 0.
- --comment-readers drops from 17 to 16 of 1618 (call_in_test cleared).
- sketch-lint passes with 0 findings and its baseline unchanged.

Widen part 3 so the strip commit fixes every design-page cite into a c test that is accurate today and that the strip breaks. Name the constant, function or check label in place of the line numbers (the D12/D13 way):
- MOTION-SPEC.md lines 18, 30, 127, 206, 207, 214, 215:
  - 41-48 becomes the constants CORE_LIMIT to CANNON_FOLD.
  - 47 / 47-48 becomes FOLD and CANNON_FOLD.
  - 60-69 / 66-69 becomes KNOWN_OVER.
  - 297-315 / 313-315 / 306-312 become the checks 'ring reaches the aim', 'ring stays level', 'ring rate', 'both gimbal rings move' and 'inner ring follows the lattice'.
  - 406-414 / 412-414 / 414 become 'gimbal clears the pilots' and 'gimbal clears the landing fold'.
- rivet.md:64: char_kits_test's ring_ok in_ring check.
- rivet.md:352: char_combat_test's `_edge_start` / `_check_edge`. Drop the stale ranges on the same row (char_movement :232-255, and :71-77 / :113-141 on 351) so rivet.md has one owner.
- cannon.md:503: drop `:18-23`.
- cannon.md:505 and :578, and kest.md:447: as scoped.

Leave CUSTOMIZE.md:470 for T32 or D14, because it mixes p-test cites. Do not touch the frozen pages that cite c tests: structure-sweep/sound.md, tools-tests.md and visuals-fx.md, all in dated-records.json. PAINT-TRACE-2026-10-16.md is not in dated-records.json; leaving it is a judgement call, so say so in the PR text.

For the camera_tight quirk, name the engine, since the original note at :485 says Jolt: '# quirk: a Jolt shape cast that starts inside a shape skips it, so the drum stops short of the arm's probe at contact.' The tag regex accepts any text after '# quirk: ', so the counts do not change.

**What the brief must carry.**
- List every Markdown cite to fix in the strip commit: MOTION-SPEC.md lines 18, 30, 127, 206, 207, 214, 215; rivet.md lines 64, 351, 352; cannon.md lines 503, 505, 578; kest.md line 447. Name constants, functions or check labels instead of line numbers. None of these pages is in scripts/ci/dated-records.json.
- Say that CUSTOMIZE.md:470 is not T31's to edit: it shares a line with p-slice cites (profile_store_test, pilot_locks_test). Its customization_system_test :181 cite goes stale when the dated re-pin comment is deleted, so note it in the PR text for T32 or D14.
- Say not to edit the frozen sweep pages that cite c tests (structure-sweep/sound.md:217, tools-tests.md:149/185/228, visuals-fx.md:170/246). They are listed in dated-records.json.
- Expected figures: the base dry run prints 1783 in 120 of 131 files. After the tag commit (4 files, +4 -6), the strip prints 1778 in 120, and git diff --shortstat shows 120 files, 29 insertions and 1915 deletions. 9 comment lines remain (6 line-1 '# smoke:' headers and 3 '# quirk:' lines). The second dry run prints 0. token-diff --base <base> shows only crown_warden_bot_test.gd:1 PRAGMA. --comment-readers shows 16 of 1618, or 13 after T29, and still exits 1.
- Give the exact one-line header for crown_warden_bot_test.gd line 1: '# smoke: solo timeout=330s'. 'fixed-90-fps' in the dropped text does not match FIXED_FPS_MARKER (/fixed-fps=(\d+)/), so testFixedFps stays null.
- Give the exact quirk lines and their indentation: cage_contract_test.gd:239 (3 tabs), camp_living_test.gd:179 (1 tab) and camera_tight_test.gd:532 (column 0). Each is one sentence ending in a full stop, so the judge's continuation rule does not keep the next line.
- Landing order: C25 and C26 before T31 if they are ready. Otherwise T31 resolves any conflict by rerunning `node scripts/strip-comments.mjs` on the merged file and re-checking token-diff. T29 is independent.
- In the PR text, list the engine notes dropped because another file owns them: cache_waking_pylon_lit_test:22 (src/presentation/world_look.gd:541), contact_order_test:10 and crush_order_repeat_test:9 (src/movement/rigid_ball.gd:289, ball_rules.gd:105). Also list the non-quirk notes dropped (cobalt_rung_voice_test:16-17, combat_warden_test:15 time_scale, camera_tight_test:485).
