# Scope of unit G41, round 54

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G41: fast-check selection and Mac qualification gaps (LEAD-312, LEAD-229, LEAD-318)

**Why.** Recommendation: worth doing for LEAD-312 and LEAD-229. Leave LEAD-318 with no code change.

LEAD-312 is real, and it is a general picker gap, not a one-file miss. In selectTests (scripts/sketch-fast.mjs line 648), the second-hop loop skips any middle file that is itself a top-level test (line 692: `if (isTopLevelTest(middle)) continue;`). So a test that loads another test as a library is never reached from the files that library test names. For tests/support/source_scan.gd, the direct namer is tests/sound_twins_test.gd (tier 0). The only test that loads it, tests/sound_own_recipes_test.gd, is dropped: base picks 54 tests and not that one.

Earlier units patched this by hand, with `# fast-lane sources:` header lines on five tests:
- sound_own_recipes (T19)
- boss_lead_line_brindle, boss_lead_line_brindle_ram and boss_lead_line_miniboss (all three extend a test)
- boss_weak_crew_record

Those hand lists already drift. A one-hop fix still leaves 23 two-hop chains unpicked across 22 files, for example src/combat/miniboss.gd -> boss_lead_line_test -> boss_lead_line_brindle_test -> boss_lead_line_brindle_ram_test.

The general fix reuses the breadth-first walk the changed-test branch already has (lines 670-683). It follows every top-level test that reaches a direct namer, at tier 1, which is the tier the headers gave. Measured on a scratch copy of the tip (variant C):
- 95 of the 1697 possible single-file changes gain picks, 261 in all, all at tier 1 and so held to the 900 s budget.
- The largest gain is 23 tests, for a change to tests/support/t.gd.
- The tier-0 set is unchanged at 80 tests, none of them missing a timing row.
- No two-hop misses remain.
- All 26 files named by the five headers are still picked at tier 1 once the headers are removed. The headers become exact duplicates, so the unit deletes them.
- 113 of 113 tests in scripts/sketch-fast.test.mjs and scripts/ci/selection-mutation.test.mjs pass. Three tests fail on the old picker: the two new ones, and the existing park-file proof once the header is gone. That shows the headers were what carried that proof.

LEAD-229: the fix is one filter line. It passes today with no missing timing rows, and from then on it also covers tier-0 picks made from changes under tests/support, tests/unit and tests/doubles.

LEAD-318 is by design, not a gap. The watched hash pins the code that makes and handles the window: the entry script, the script it extends ("The probe inherits the dam capture, so pin both scripts", commit 365713fa6) and tools/offscreen_window.gd. The probe entry already leaves out its own preloads too (look_harness.gd, look_subjects.gd, tests/support/defence_bars.gd, and through dam_look_capture.gd, src/game.gd). Every Mac capture is also watched live: `observe = watchDrawnRun` at display-run.mjs line 252, on both runWindowed and runCapture.

The general version of the fix would hash each tool's preload closure: 233 files for water_flow_stills.gd and 571 (game.gd included) for offscreen_probe.gd. sketches/core-loop/src had 2279 commits in the last 30 days, so the qualification would fail after nearly every merge. Even hashing only the three direct preloads (terrain.gd, 14 commits in 30 days; spillway_scenery.gd, 12; app_shell.gd, 3) would force a watched Mac re-qualification almost weekly, to protect code that opens no window. In water_flow_stills.gd, AppShell is used only for `headless()`, which reads DisplayServer.get_name().

**Files it would change.**
- scripts/sketch-fast.mjs
- scripts/sketch-fast.test.mjs
- scripts/ci/selection-mutation.test.mjs
- sketches/core-loop/tests/sound_own_recipes_test.gd
- sketches/core-loop/tests/boss_lead_line_brindle_test.gd
- sketches/core-loop/tests/boss_lead_line_brindle_ram_test.gd
- sketches/core-loop/tests/boss_lead_line_miniboss_test.gd
- sketches/core-loop/tests/boss_weak_crew_record_test.gd
- scripts/sketch-lint.baseline.json (regenerated with the tool only, if the deleted header lines move any of its entries)

**Searches it ran.**
- git -C <repo> show ${TIP}:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -P '^LEAD-(312|229|318)\t': three open rows, read in full. LEAD-229 itself proposes the `!isTopLevelTest(file)` filter.
- git grep -n -P 'source_scan|SourceScan|isTopLevelTest|function ' ${TIP} -- scripts/sketch-fast.mjs: selectTests at line 648; SOURCE_READER at line 92; the second-hop loop skips top-level middles at line 692 (1 occurrence); the changed-test breadth-first walk is at lines 670-683.
- git grep -n -P 'source_scan|SourceScan|sound_own_recipes' ${TIP} -- sketches/core-loop/tests/sound_twins_test.gd sketches/core-loop/src sketches/core-loop/tests/support: 10 hits, all in sound_twins_test.gd (the preload at line 13, plus SourceScan.sources and SourceScan.search uses). sound_own_recipes_test.gd names source_scan 0 times and preloads sound_twins_test.gd as TwinsTest.
- git grep -l -P 'res://tests/support/source_scan\.gd' ${TIP} -- 'sketches/core-loop/tests/*.gd', top level only: 47 files (79 across the sketch). So source_scan.gd is a hub (more than the 25 of HUB_TESTS).
- git grep -n -P 'fast-lane sources' ${TIP} -- scripts sketches/core-loop/tests '*.md': 20 test headers. 15 name src/presentation/display.gd; those tests reach it only through the game.gd hub, so those headers are still needed. The other 5 name files their tests reach through another test. The header prefix is read only by scripts/lib/comment-lines.mjs (line 31); docs mention it only in STRUCTURE-SWEEP.md line 54.
- git log -S'if (isTopLevelTest(middle)) continue;' ${TIP} -- scripts/sketch-fast.mjs: the skip line came in 75d6e6209 (the first fast lane). git log -S'reaches the changed test' points at 3de6bfbc5. Commit 566a4b084 (T19, LEAD-212) added the sound_own_recipes header with the message 'a top-level test the fast check does not follow as a middle file'.
- git grep -n -P 'which names|reaches the changed|selectTests\(' ${TIP} -- scripts/: callers are sketch-fast.mjs line 1703 and the two test files. scripts/gate/carry.mjs has its own walk (testsToRerun) and starts only from changed test files, so removing the headers does not affect it.
- git grep -n -P 'watchedTools|hash|createHash' ${TIP} -- scripts/gate/display-run.mjs: 2 entries (lines 164-185). The water_flow_stills entry hashes the tool and offscreen_window.gd; the probe entry hashes offscreen_probe.gd, dam_look_capture.gd (which it extends) and offscreen_window.gd.
- git grep -n -P 'preload\(' ${TIP} -- tools/water_flow_stills.gd tools/offscreen_probe.gd tools/dam_look_capture.gd: water_flow_stills preloads offscreen_window, terrain, spillway_scenery and app_shell; offscreen_probe preloads look_harness, look_subjects and defence_bars, none of them hashed; dam_look_capture preloads game.gd, intent, graphics_preset and app_shell.
- git log --oneline --since=2026-11-04 ${TIP} -- <file> | wc -l: app_shell.gd 3, terrain.gd 14, spillway_scenery.gd 12, water_flow_stills.gd 3, offscreen_window.gd 2, all of src 2279.
- Briefs r50-b12.md, r53-d9.md, r53-v10.md and r53-c17.md, plus the pool rows of LEAD-314, 315, 316, 317, 319, 321, 322, 323, 324 and 325: none of them names a file this unit owns.
- Node on a scratch copy (git archive of scripts and sketches/core-loop under the scratchpad): variant A (delete the skip, tier 2) and variant B (keep the hop, tier 1) each add 238 picks but leave 23 two-hop misses. Variant C (follow test readers transitively, tier 1) adds 261 picks over 95 changed files, raises no tier-0 pick, leaves 0 misses, keeps the 5 headers' 26 files at tier 1, and passes 113 of 113 node tests. Under a 900 s budget at widths 4, 8 and 16, a source_scan.gd change keeps sound_own_recipes_test (0 tests put off).

**Parts.**
- **1. LEAD-312: the picker follows tests that load a test naming the changed file.** In scripts/sketch-fast.mjs, take the inline breadth-first walk out of selectTests' changed-test branch (lines 671-680) and put it in one private function, testsReaching(index, test). It returns the set of top-level tests that reach `test` through referrers, walked transitively, with `test` itself removed. Do not call it `readers`, because `--comment-readers` and commentReaders already use that word.

The changed-test branch becomes `for (const test of testsReaching(index, rel)) add(test, 1, `reaches the changed test ${rel}`);`. Its picks and its why text are unchanged.

In the direct loop (lines 686-687), after each `add(test, ...SOURCE_READER ? 0 : 1, `names ${rel}`)`, add `for (const reader of testsReaching(index, test)) add(reader, 1, `reaches ${test}, which names ${rel}`);`.

Keep the line-692 skip. Top-level middles are now handled by the new walk, and the tier-2 hop stays for non-test middles only. No hub cap, the same as the changed-test branch; the largest gain measured is 23 tests.

Tests to add:
- In scripts/sketch-fast.test.mjs, before the hub case: a chain built with the files() helper, from src/core/leaf.gd to tests/direct_test.gd, then a test that extends it, then a test that preloads that one. Assert that both loaders are picked at tier 1 with the why text 'reaches tests/direct_test.gd, which names src/core/leaf.gd', and that an unrelated test is not picked.
- In scripts/ci/selection-mutation.test.mjs: a real-tree proof. The top-level tests that load a top-level namer of tests/support/source_scan.gd must include tests/sound_own_recipes_test.gd, which makes the list non-empty, and every one of them must be in selectTests(index, [source_scan.gd]).picked.

Both tests fail on the old picker and pass on the new one (checked on the scratch copy).
- **2. Delete the five hand-written headers the general fix replaces.** Delete the `# fast-lane sources:` line from these five tests, and only these:
- tests/sound_own_recipes_test.gd (line 2)
- tests/boss_lead_line_brindle_test.gd (line 3)
- tests/boss_lead_line_brindle_ram_test.gd (line 3)
- tests/boss_lead_line_miniboss_test.gd (line 3)
- tests/boss_weak_crew_record_test.gd (line 3)

Every file they name is still picked at tier 1 by part 1 (measured: 26 of 26 files). Each `# smoke:` line stays within the first five lines.

Keep the 15 display.gd headers. Those tests reach display.gd only through the game.gd hub, and part 1 does not pick them.

In scripts/ci/selection-mutation.test.mjs, the park-file proof keeps all its assertions. Only its failure message at line 86 changes: it no longer points at the header line but says selectTests must follow a test that loads a test naming the changed file. Do this in the same commit as part 1, or in the commit after it, never before it.
- **3. LEAD-229: the timing-row proof covers every change that is not a top-level test.** In scripts/ci/selection-mutation.test.mjs, the test at line 344 changes its filter at line 348 from `!file.startsWith("tests/")` to `!isTopLevelTest(file)`; isTopLevelTest is already imported. Reword the title and the message at line 353 to match ('a change to anything but a top-level test').

This passes today: 80 tier-0 picks, 0 without a timing row.

Leave the other kind of escape the lead names, a changed top-level test, which is picked at tier 0 as 'changed'. A new test has no timing row until one is folded in, and 90 of the 1511 top-level tests have no row today. Covering it would turn the proof red, or force rows for tests no change has run, and the tier-0 rule already keeps such a test whatever its estimate.
- **4. LEAD-318: leave, no code change.** The writer makes no change to scripts/gate/display-run.mjs or its test. The Gate records LEAD-318 as declined in the pool, with this reason: the watched hash pins the code that makes and handles the window (the entry script, the script it extends and offscreen_window.gd), as the probe entry already does; every capture is watched live; and hashing a tool's preloads (233 and 571 files in the two closures, or even the three direct src preloads at about 26 commits a month) would refuse Mac captures after ordinary map work. The wording that invited the lead is in .agents/skills/scrapkeep-verify/references/picture-proof.md line 96: 'SHA-256 of loaded files'. Changing it to 'of the entry script, the scripts it extends and tools/offscreen_window.gd' is optional, and is the Gate's call. If the writer takes it, it adds npm run check:skills and check:docs.

**Left, with reasons.**
- LEAD-318 code change: by design (see part 4). Hashing preloads would refuse Mac captures after nearly every src change, and every capture is already watched live by watchDrawnRun.
- The 15 `# fast-lane sources: res://src/presentation/display.gd` headers: still needed, because those tests reach display.gd only through game.gd, which is a hub.
- The changed-top-level-test kind of escape in LEAD-229: a new test has no timing row by nature; the tier-0 rule keeps it anyway.
- scripts/gate/carry.mjs testsToRerun: a separate walk with different rules (it follows tests/support and every other tests/ file). Merging it with testsReaching would be a new layer for one more caller; out of scope.
- The line-692 tier-2 hop through non-test middles: unchanged.

**Done looks like.** - selectTests picks every top-level test that reaches a direct namer of a changed file, transitively, at tier 1. One walk, testsReaching, serves both this and the changed-test branch; no other new layer or knob.
- A change to tests/support/source_scan.gd picks tests/sound_own_recipes_test.gd.
- The five redundant `# fast-lane sources:` headers are gone, and every file they named is still picked at tier 1.
- The timing-row proof filters with `!isTopLevelTest(file)`.
- The new unit case and the new real-tree proof fail on the old picker and pass on the new one.
- No other test is weakened, and no file outside the owned list changes, apart from a tool-regenerated scripts/sketch-lint.baseline.json if the header deletions move one of its entries.
- The Gate records LEAD-318 as declined, with its reason.
- Checks green: node --test on scripts/sketch-fast.test.mjs and scripts/ci/selection-mutation.test.mjs; npm test; npm run lint:js; node scripts/ci/format-changed.mjs --base origin/entropy/gate (oxfmt will wrap the roughly 101-character changed-test line); npm run sketch:lint; and one plain npm run sketch:fast -- --base origin/entropy/gate. That call runs the five edited tests at tier 0, among them two 300 s smoke tests and the solo boss_weak_crew_record test, so expect a long call.

**Focused tests.**
- node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs
- node --test scripts/gate/carry.test.mjs (if present; it imports referrers and buildIndex from sketch-fast.mjs)
- npm run sketch:fast -- --base origin/entropy/gate (plain call; it picks the five edited tests and their readers)
- node scripts/sketch-fast.mjs --comment-readers (sanity check: the deleted header lines must not show as DIFFERS rows)

**Risks.**
- The plain sketch:fast call gets wider: over all single-file changes, 261 more tier-1 picks, averaging about 134 s of test time per affected change before it is split across lanes. Tier 1 is still held to the budget, so this can push tier-2 picks out under a tight --budget.
- The why text for the newly reached tests is new ('reaches X, which names Y'). Nothing parses why text except the unit tests (checked by git grep in scripts/).
- Deleting the header lines moves the line numbers of five tests by one. If scripts/sketch-lint.baseline.json keys any entry on those lines, regenerate it with the tool; never edit it by hand.
- Overlap with the other candidates: none at the file level. K7 (combat.gd, juice.gd, player_fx.gd, dispatcher and special-cue files, test_tool_owners_test.gd, dig_combat_test.gd, src/combat/README.md), K8 (Warden charge fields, player_fx_test.gd, tools/bot_driver.gd), G42 (scripts/sketch-lint.mjs, scripts/lib/comment-lines.mjs, scripts/token-diff.mjs, scripts/strip-comments.test.mjs, tests/unit/bmb_seams_case.gd) and T22 (tests/attack_budget_test.gd, fub_enemy_materials_test.gd, anim_tell_fit_test.gd, scripts/lib/git.test.mjs) touch none of G41's files. G42's comment-lines.mjs change feeds the picker's index through codeOf, but only for `# smoke:` columns, so either may land first. The only shared file is scripts/sketch-lint.baseline.json: whichever lands second regenerates it (rule 8).
- In-flight units B12, D9, V10 and C17 own none of G41's files. B12 adds tools/bot_tree_picks.gd, which bot_driver.gd preloads; the bot-driver-parts proof in selection-mutation.test.mjs is untouched by both units, so they merge cleanly.

**Not settled.**
- Whether the Gate wants the optional one-phrase rewording at picture-proof.md line 96 to close off LEAD-318, or only the pool status. That page is not in scripts/ci/dated-records.json, so it may be edited.
- Whether STRUCTURE-SWEEP.md line 88 (the Gate's page, which lists what the plain call picks: folder guards from G12, stand-ins from G30) should gain 'and every test that loads a picked test (G41)'. The Gate owns that page, so the writer does not edit it.
- Not run: the real sketch:fast call, the Godot import, and the pre-push hook. The proof here comes from the Node index and the two node test files on a scratch copy of the tip.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- The headers feed two more readers that the scope did not check. Both go through namesOf/referrers in scripts/sketch-fast.mjs. (a) The tier-2 hop at lines 691-697 treats a header-named file as a middle, so deleting the five headers drops 32 tier-2 picks across 30 changed files, for example src/core/palette.gd -> boss_lead_line_brindle_ram_test, src/boss/boss_rules.gd -> boss_weak_crew_record_test and src/combat/enemy.gd -> boss_lead_line_miniboss_test. Measured on a scratch copy of the tip: old picker against variant C with the headers removed, over all single-file changes, gives lost 32, all at tier 2, with none at tier 0 or tier 1 and no tier raised. In all 32 cases the parent test (boss_lead_line_test, boss_lead_line_brindle_test or boss_weak_crew_test) is still picked.
- (b) canaries() at sketch-fast.mjs line 719 builds its pool from referrers(index, 'src/game.gd'). The headers made boss_lead_line_brindle, boss_lead_line_brindle_ram, boss_lead_line_miniboss and boss_weak_crew_record_test direct namers of game.gd, so that pool falls from 852 to 848. The four chosen canaries do not change (presentation_random_lint, new_world_cost, codex_coverage, enemy_catch_trap_asset), but the brief should say so.
- Checked and unaffected: folderGuards (same list), standIns tests, the hubs and unmapped outputs (0 differences over every file), scripts/gate/carry.mjs testsToRerun, scripts/sketch-lint.baseline.json (none of the five tests has an entry, so no regeneration is needed), and the why-text reader at selection-mutation.test.mjs line 213. No doc, registry or Godot test pins the five header lines. The only prose naming these tests is brindlereel.rows.json and model-receipts.mjs line 278, and both name them by file only.

**Claims in the scope that are wrong.**
- 'The headers become exact duplicates.' This is false. Besides the 26 directly named files, which are all still picked at tier 1 (confirmed), the headers also carried 32 tier-2 second-hop picks and four direct game.gd namers. Variant C as written silently drops those 32 picks, and the scope's done list says nothing about it.
- Focused test 'node --test scripts/gate/carry.test.mjs (if present)'. That file does not exist. The carry walk is tested in scripts/gate/gate.test.mjs, which is the file to run, since it imports referrers and buildIndex.
- Minor: with the headers removed, my count is 286 gained or lowered picks over 98 files (the scout gives 261 over 95). Both counts agree on 0 tier-0 gains and a largest gain of 23 for tests/support/t.gd. The difference is only in how tier changes are counted.
- Confirmed correct: the skip at line 692, the changed-test walk at lines 670-683, a source_scan.gd change picking 54 tests at base and 55 with sound_own_recipes at tier 1, the LEAD-229 filter keeping 80 tier-0 picks with 0 missing timing rows (1511 top-level tests, 90 without rows), the 111 existing node tests passing on variant C, the LEAD-318 hashes and preloads, and picture-proof.md line 96 not being in dated-records.json.

**Overlap with the unit in flight.**
- None at the file level. B12, D9, V10 and C17 own none of G41's files. B12's brief forbids it to edit selection-mutation.test.mjs and asks it to report a separate lead: a change to tools/bot_tree_picks.gd alone would not pick late_offer_test, tree_bot_test, bot_cadence_band_test or seed_replay_test, because they reach it only through bot_driver.gd, a non-test middle. G41 does not close that gap, and the brief should say so, so nobody counts it as covered. K7, K8, G42 and T22 touch none of G41's files. G42's comment-lines.mjs change affects only `# smoke:` columns, so either can land first. The lint baseline is untouched by G41.

**The plan the check recommends.** Keep the scope's shape: one private testsReaching(index, test) walk, the five headers deleted, the LEAD-229 filter, and LEAD-318 declined. Add one explicit decision about the 32 tier-2 picks that only the headers carried, chosen from two measured options.

(C, the recommended option because it leaves the least code) Ship variant C as scoped. State the loss in the brief and the pull request: 32 tier-2 picks, all children of a parent test that is still picked, and 4 game.gd direct namers, with the canaries unchanged. Add one assertion to the new real-tree proof, or to the PR's evidence, showing that no pick at tier 0 or tier 1 is lost over all single-file changes.

(D, if the Gate wants zero lost picks) Add two lines in the tier-2 loop so that each second-hop test also adds `for (const reader of testsReaching(index, test)) add(reader, 2, ...)`. Measured result: 0 lost picks, 0 tier-0 gains and 111 of 111 existing node tests passing. The cost over C is 505 more tier-2 picks across 203 changed files, about 36,900 s of summed estimate, with a maximum of 1,894 s for src/core/sim_clock.gd. That cost is held to the budget and deferred to the full gate past it.

A single closure over every pick (variant E) is worse. It adds 1,706 picks over 488 files, because it also expands the ALWAYS, path-rule and guard picks, and it fails the existing test 'a changed test also picks the tests that extend it' on its why text.

**What the brief must carry.**
- Name the 32 tier-2 picks that deleting the headers removes (lost through header-named middles such as waking.gd, arena.gd and boss_harness.gd), and say which option the Gate chose: accept the loss (variant C), or add the reader walk in the tier-2 loop (variant D, 2 lines, about 505 more tier-2 picks). The writer reports the before-and-after comparison over all single-file changes: picks lost by tier, picks gained by tier, and tier-0 gains, which must be 0.
- Say that canaries() reads referrers of src/game.gd, that the header deletion shrinks that pool from 852 to 848, and that the four chosen canaries stay the same. The writer checks this with canaries(buildIndex(...), timings) before and after.
- Replace the focused test 'scripts/gate/carry.test.mjs (if present)' with scripts/gate/gate.test.mjs, which exists and covers testsToRerun.
- scripts/sketch-lint.baseline.json has no entry for any of the five tests, so it is not in the owned list and must not change.
- Say that B12's pending lead (a change to bot_tree_picks.gd reaches its tests only through bot_driver.gd, a non-test middle) is not closed by G41. G41 follows only top-level-test middles.
- Remind the writer that the plain sketch:fast call will run the five edited tests at tier 0, among them the 300 s smoke tests (brindle, brindle_ram, miniboss) and the solo boss_weak_crew_record. Batch everything into that one call.
