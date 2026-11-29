# Scope of unit G29, round 41

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G29: every test the fast check plans at tier 0 has a timing row

**Why.** The finding is real, and G25 made it worse. In `plan` (`scripts/sketch-fast.mjs`), the check `if (row.tier === 0 || spent + cost <= budgetMs) { kept.push(row); spent += cost; }` always keeps a tier-0 pick but still charges its cost to the budget. A test with no row is priced at DEFAULT_ESTIMATE_MS (180,000 ms). G25 (commit 7f5f41b32) moved folder guards from tier 1 to tier 0 (`add(test, 0, "folder guard: ...")`), plus the direct namers that load `res://tests/support/source_scan.gd`.

At G25's head, 6 of the 22 folder guards have no row. One of them, test_tool_owners_test, is also an ALWAYS pin. Six tests at 180 s each is 1,080 s of charge, 270 s at width 4. That is more than CI's `--budget 120`, so in CI every change to a script under src/ or tools/ keeps only its tier-0 picks and defers every tier-1 direct test. The only notice is the log line "N past the budget go to the staging full gate".

I ran the real `selectTests` and `plan` on a scratch copy at width 4 with budget 120 s:
- **src/core/flow.gd:** today 23 kept and 17 deferred, 13 of them tier 1. With the 8 rows added, 36 kept and 4 deferred.
- **src/combat/warden.gd:** today 23 kept and 100 deferred, 69 of them tier 1. With the rows, 78 kept and 45 deferred.
- **src/game.gd:** today 25 kept and 904 deferred. With the rows, 99 kept and 830 deferred.

The real times of the 8 missing tests are 0.4 to 8 s each, about 27 s in all on the Mac Studio. The fix is one live assertion plus 8 data rows, and it adds no layer.

**Files it would change.**
- scripts/ci/selection-mutation.test.mjs
- scripts/sketch-fast.timings.json

**Searches it ran.**
- git -C probe fetch -q origin; git -C probe cat-file -t 4269560c2 -> commit; git -C probe merge-base 582b1121a 4269560c2 -> a22dc8442; diff a22dc8442..4269560c2 touches 7 files (sketch-fast.mjs +11/-?, selection-mutation.test.mjs +50, sketch-fast.test.mjs +79, registry-refs.mjs/test, CONTRIBUTING.md, registry.d/README.md); the tier change is in commit 7f5f41b32
- git -C probe log -S'row.tier === 0 ||' 582b1121a -- scripts/sketch-fast.mjs -> 1 commit, 75d6e6209 (2026-10-18): tier-0 always-kept-but-charged has been there since the fast lane was born
- grep in scratch sketch-fast.mjs: DEFAULT_ESTIMATE_MS=180_000 (line 89), SOURCE_READER (92, not exported), ALWAYS 8 entries (99-108), folderGuards (413), selectTests (487), estimate (557), plan (561, charge at 584), readTimings (731), timingsFromReceipt (739), --fold-timings (2120)
- grep ci.yml: godot-affected runs `sketch-fast.mjs --base $PR_BASE_SHA --no-base-check --budget 120 --width $(nproc) --ci-godot-only` inside check-budget --budget 900, job timeout-minutes 20 (lines 327, 389-390); CI runs on every pull_request
- node prototype over the G25 head's text files (3,199 archived): 1,412 timing rows, 1,510 top-level tests, 98 with no row; ALWAYS 8, missing 1 (test_tool_owners_test); folderGuards 22, missing 6 (boss_owners, craft_mesh_helper_owners, dev_boundaries_owners, movement_owners, sound_render_pin, test_tool_owners); 25 source readers, missing 8, of which 2 are not guards (experimental_worlds23_and_bridge_test, w47_h2_heroes_test); PATH_RULES tests 28, missing 0
- selectTests(index, every non-test file: 1,562 files) -> 55 tier-0 picks, the same 8 missing, 0 bot-named, about 470 ms; with test helpers included (1,688 files) -> also 55 and 8
- receipt scan of 62 parseable json receipts in /Users/hanabanana/projects/scrapkeep/artifacts/local/wt-entropy/gate/artifacts/local/receipts with timingsFromReceipt: fast-f5707f5545d1-2026-11-29T06-20-31-033Z.json (head f5707f554, a --budget 3600 gate check) holds all 8; the newest per test is fast-57138f3fb88e-2026-11-29T06-33-52-719Z.json for boss_owners 1147 ms, craft_mesh_helper_owners 544 ms and test_tool_owners 6080 ms, and f5707 for dev_boundaries_owners 2555, movement_owners 957, sound_render_pin 2842, experimental_worlds23_and_bridge 6347 and w47_h2_heroes 7994 ms
- git grep 'sketch-fast\.timings' 4269560c2: readers are sketch-fast.mjs, ci/selection-mutation.test.mjs (live), ci/shard-plan.mjs, gate/shard.mjs, sketch-smoke.mjs; sketch-smoke.test.mjs uses fixture copies
- canaries(index, timings) before and after adding the 8 rows -> unchanged [presentation_random_lint, new_world_cost, codex_coverage, enemy_catch_trap_asset]
- scratch run: node --test selection-mutation.test.mjs at G25 head -> 9/9 pass; with the proposed test -> it fails listing exactly the 8; after adding the 8 rows -> selection-mutation and sketch-fast tests 98/98 pass
- scratch run of the uncharged alternative (tier 0 kept with no spent += cost) -> 2 pinned tests in sketch-fast.test.mjs fail: 'plan selects cheapest-first within the budget, keeps changed tests, ...' and 'the folder guards and the tests that read a changed file's source are tier 0, so a tight budget defers only behaviour picks'
- git diff --stat of T10/G24/B8/G26 heads against their merge bases filtered for sketch-fast|selection-mutation|timings|tests/*.gd|ci.yml -> only B8's two bot tests (bot_basin_exit, bot_flume_exit), which are not tier 0; no head touches either owned file

**Parts.**
- **Live assertion in scripts/ci/selection-mutation.test.mjs.** Add one test, e.g. "selection mutation proof: every test a change outside tests/ plans at tier 0 has a timing row". It builds `buildIndex(sketchDir)`, calls `selectTests(index, [...index.files.keys()].filter((file) => !file.startsWith("tests/")))` once, keeps the picks with `row.tier === 0` and `realTimings[test] === undefined`, sorts them and calls `assert.deepEqual(missing, [])`. The message names the cost and the command, for example: "these tests run at tier 0 and have no row in scripts/sketch-fast.timings.json, so each is charged 180 s against the budget and the other picks are deferred; fold a passing receipt that ran them with node scripts/sketch-fast.mjs --fold-timings <receipt>". It needs no new import and no new export: buildIndex, selectTests and realTimings are already in the file. This one call covers ALWAYS, folderGuards(index), the source-reading direct namers and the PATH_RULES tests at once, so SOURCE_READER does not need to be exported or copied. It ran in about 640 ms on the Mac.
- **Eight timing rows in scripts/sketch-fast.timings.json.** Hand-insert 8 rows in sorted key order and leave the `source` line alone, as commit 54acc8681 (G21) did for every_script_compiles_test. Use the newest Mac Studio reading, rounded to 100 ms: tests/boss_owners_test.gd 1100, tests/craft_mesh_helper_owners_test.gd 500 and tests/test_tool_owners_test.gd 6100 from fast-57138f3fb88e-2026-11-29T06-33-52-719Z.json (head 57138f3fb); tests/dev_boundaries_owners_test.gd 2600, tests/movement_owners_test.gd 1000, tests/sound_render_pin_test.gd 2800, tests/experimental_worlds23_and_bridge_test.gd 6300 and tests/w47_h2_heroes_test.gd 8000 from fast-f5707f5545d1-2026-11-29T06-20-31-033Z.json (head f5707f554). Those receipts are in the gate checkout's artifacts/local/receipts and are local only, so the commit message names each receipt file and head rather than a path. Do not run `--fold-timings` on f5707: it would rewrite about 203 rows and the source line, for example every_script_compiles 48400 to 27118 and unit_suite 17400 to 24881.
- **plan keeps charging tier 0 (leave).** No change to `plan`. Not charging tier 0 would break two pinned expectations in scripts/sketch-fast.test.mjs (the 'plan selects cheapest-first ... keeps changed tests' case and G25's 'folder guards ... are tier 0, so a tight budget defers only behaviour picks' case), and the writer rules forbid editing an expected value. It would also turn `--budget` from a cap on the whole run into 120 s on top of tier 0, and make `estimateMs` and the log line's 'about Ns' leave out the tier-0 cost. With the rows in place it is not needed: at width 4 the 23 ALWAYS-plus-guard picks cost about 22 s of the 120 s. If tier 0 went uncharged, CI would run all of tier 0 plus 120 s/width of the rest: flow.gd 36 tests and 4 deferred, warden.gd 81 and 42, game.gd 122 and 808. That is about 22 s (Mac-priced) more than the charged plan, so the 20-minute job limit and the 900-second check-budget barely move. A wave promotion, where tier 0 is unbounded, already skips this job.

**Left, with reasons.**
- `plan` in scripts/sketch-fast.mjs: leave the tier-0 charge as it is (see the parts above). Two tests pin it, and the rows remove the harm.
- DEFAULT_ESTIMATE_MS (180 s): 'a test with no timings row is priced at 180 s' pins it, and it is the right price for an unknown tier-1 pick.
- A warning or failure when a pick is deferred in CI: once the assertion holds it adds code for nothing. The receipt's `deferred_to_full_gate` and the log line already list deferred picks.
- A NODE_PATH_RULES row so that sketch:fast runs selection-mutation when a tests/*.gd file changes: CI's node-tests job and `npm test` run every Node test, so a new guard with no row is caught on its pull request. Adding the rule is extra code for an earlier local signal.
- The 90 other top-level tests with no row (98 in all minus these 8): none of them is tier 0 from a change outside tests/.
- ORCHESTRATOR.md line 34 ('A test with no row is priced at 180 s'): optional. The assertion's message carries the instruction, and leaving the page alone avoids a docs check. If the coordinator wants that page to hold the fact, a one-clause addition is enough.

**Done looks like.** The new selection-mutation case passes on the round base with the 8 rows added. Run with the rows missing, it fails and lists exactly the 8 tests: boss_owners, craft_mesh_helper_owners, dev_boundaries_owners, experimental_worlds23_and_bridge, movement_owners, sound_render_pin, test_tool_owners and w47_h2_heroes. Every other Node test is unchanged and green, and `plan` and `sketch-fast.mjs` are untouched. With the rows, a src/core/flow.gd change at width 4 and budget 120 s keeps 36 picks and defers 4, where today it keeps 23 and defers 17. The canaries stay [presentation_random_lint, new_world_cost, codex_coverage, enemy_catch_trap_asset]. On the base, the new case fails with the 8-test list and every existing test passes (9/9 in selection-mutation, checked on a scratch copy of G25's head).

**Focused tests.**
- node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs scripts/ci/shard-plan.test.mjs
- npm test
- npm run format:check
- npm run lint:js
- npm run sketch:lint
- npm run sketch:fast -- --base origin/entropy/gate (one plain call)

**Risks.**
- More tests run in CI. With the rows in, CI's godot-affected job fills its 120 s budget again (priced on Mac readings) instead of stopping after tier 0, which is roughly what it ran before G25. Linux runners are slower than the Mac (boss_lead_line took 90-111 s on the Mac and was killed at 300 s on Linux), so real wall time rises. It should stay well inside check-budget 900 s and the 20-minute job limit, but the first CI run should be watched.
- C12 (COMBAT-15) overlaps. If it adds a SourceScan folder guard or a source-reading test (likely, for example a guard that src/combat loads nothing under src/boss), that test has no row, and after G29 lands the new assertion fails on C12's branch. Whichever of the two lands second adds the row. The failure message says how. G27 and T11 change only comments, which `codeOfFile` strips before indexing, so they do not change the tier-0 set; neither touches either owned file.
- The rows are Mac Studio readings from warm batches (the f5707 receipt has batch on). The file already mixes readings from different runs, and these rows only order and price the plan, so nothing compares them with Linux readings. Every tool that reads the timings file shifts a little: ci/shard-plan.mjs (godot-full's 8 shards) and gate/shard.mjs move 8 tests from the 180 s default to their real times. That should balance the shards better, and no test pins it.
- From now on, every new folder guard, ALWAYS pin or source-reading test needs a row in the pull request that adds it. That is a small new duty for writers.

**Not settled.**
- The CI runner's width: ubuntu-latest has 4 vCPUs, but `vars.CI_RUNNER_LARGE` may be set and is not visible from the repo. Six missing rows exceed the 120 s budget at any width below 9.
- I could not check the merged round base (the gate tip after T10, G24, G25, B8 and G26 land), because it does not exist yet. The other four heads touch no top-level non-bot test and neither owned file, so the 8-test list should hold. The writer should rerun the prototype or the new case on the real base before adding rows.
- Which reading to use for test_tool_owners_test: the newest is 6080 ms (57138f3fb) and f5707's is 3665 ms, across a range of 2262-8796 ms in 42 receipts. I recommend the newest. The coordinator may prefer to take all 8 values from the single f5707 receipt.
- No pool row exists yet for this lead. I found none for DEFAULT_ESTIMATE, timing row or G29 in pool.tsv at 582b1121a. The coordinator adds it; the writer does not.
- Whether ORCHESTRATOR.md line 34 should also say that a tier-0 test must have a row. That is optional and up to the coordinator.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/ci/shard-plan.test.mjs 'packDurationShards partitions real Scrapkeep non-bot Godot tests ... near-1.0 balance' reads the real timings file through loadNonBotTests() and pins an imbalance of 1.05 or less across 4 shards. I added the 8 rows on a scratch copy of the G25 head and it still passes (2/2). The brief should list it as a focused test, which the scout already does.
- scripts/ci/node-tests.mjs DURATION_HINTS_MS gives scripts/ci/selection-mutation.test.mjs a 2,100 ms hint. It only balances the two Node CI shards and nothing pins it. The new case adds about 0.64 s on the Mac. No change is needed, and the 60 s budget per node-tests shard is far away.
- scripts/sketch-smoke.mjs readSmokeTimings() also orders batches from the timings file. The scout listed it as a reader. Nothing pins it, and adding the rows only reorders the smoke batches slightly.
- project-guide/handoff/shared/structure-sweep/scripts.md line 10 is a survey row that says the timings file has '1,408 tests'. It is a stale snapshot (1,412 rows today) and no check reads it, so leave it.

**Claims in the scope that are wrong.**
- Risk 3 says ci/shard-plan.mjs and gate/shard.mjs 'move 8 tests from the 180 s default'. That is wrong. When a test has no row, shard-plan.mjs falls back to FALLBACK_MS = 10_000 and gate/shard.mjs orderChunksByDuration prices it at 0. Only sketch-fast.mjs's plan uses DEFAULT_ESTIMATE_MS = 180_000. So the shards move from 10 s or 0 to the real times (0.5 to 8 s), a small change.
- The plan counts are slightly off. With the real selectTests and plan at budget 120 s and no solo or bots predicates, I get: src/core/flow.gd 38 picked, 23 kept, 15 deferred (13 tier 1) today, and 34 kept, 4 deferred at width 4 with the rows (scout: 23/17 and 36/4); src/combat/warden.gd 122 picked, 23 kept, 99 deferred (69 tier 1), and 78/44 with the rows (scout: 23/100 and 78/45); src/game.gd 930 picked, 25/904 and 99/830 (these match). The direction and the conclusion hold. The gap is probably the solo and bots predicates the scout passed.

**Overlap with the unit in flight.**
- C12 (COMBAT-15, 12 boss loads in src/combat: cannon_kit, combat, mind_hand, relic_swaps, ultimate). If its guard goes into the existing tests/boss_owners_test.gd (a folder guard that already scans src/boss and gets a row in G29), nothing interacts. If C12 adds a new top-level SourceScan guard, it must already edit the 'folder guards are exactly today's list' case in scripts/ci/selection-mutation.test.mjs. After G29 it must also add a row to scripts/sketch-fast.timings.json. Both units then touch both files, but in different places: G29 appends a case at the end and C12 edits the list in the middle, so they merge textually. Whichever lands second adds the row.
- G27 and T11 change only comments. buildIndex runs every .gd file through comment-lines codeOf (judgedKind covers tests/), and folderGuards and FOLDER_SCAN read that stripped text. So T11's comment edits in tests/support/source_scan.gd or tests/unit cannot change the tier-0 set. Neither unit touches the owned files.
- None of the landing heads touches the owned files except G25, which edits scripts/ci/selection-mutation.test.mjs (+50 lines: the exact folder-guard list and the one-millisecond-budget consumables case). G29 must be based on a tip that contains G25. I laid B8's files (tools/bot_climb.gd, tools/bot_driver.gd, two bot tests) and G26's (16 tools .gd files, the park bake and graph json files) over the G25 head on a scratch copy. The tier-0 set stayed at 55 tests with the same 8 missing rows.

**The plan the check recommends.** The scout's plan is already the smallest and I found no plan that leaves less code. It adds one live case in scripts/ci/selection-mutation.test.mjs, built only from imports the file already has (buildIndex, selectTests, realTimings), and 8 rows inserted by hand into scripts/sketch-fast.timings.json, with no change to sketch-fast.mjs.

I checked the alternatives:
- **Stop charging tier-0 picks in plan:** this fails 2 pinned cases in sketch-fast.test.mjs, 'plan selects cheapest-first within the budget, keeps changed tests, ...' and 'the folder guards and the tests that read a changed file's source are tier 0, ...'. I reproduced that: 96 pass, 2 fail.
- **A warning at run time:** this adds code for nothing once the assertion holds.
- **Exporting SOURCE_READER or checking ALWAYS and folderGuards separately:** this is redundant. Running selectTests once over every non-tests/ file gives the same tier-0 set as the union of single-file selections. I checked this across all 1,562 files: the same 8 are missing.

Optional, and only if the coordinator wants it: drop picks whose name matches UNKNOWN_BOT_NAME from the missing list. plan excludes bot-named tests that have no row and never charges them, so a future tier-0 bot test would otherwise fail the case without reason. Today there are 0 such picks, so this can be left out.

**What the brief must carry.**
- Base: the round base after T10, G24, G25, B8 and G26 land. It must contain G25 (head 4269560c2), because G25 changes selection-mutation.test.mjs and moved the folder guards and source-reading namers to tier 0. Before adding rows, rerun the new case on that base and confirm it lists exactly boss_owners, craft_mesh_helper_owners, dev_boundaries_owners, experimental_worlds23_and_bridge, movement_owners, sound_render_pin, test_tool_owners and w47_h2_heroes (each tests/<name>_test.gd).
- Insert the 8 rows by hand in sorted key order. Leave the 'source' line alone and do not run --fold-timings. With the rows in, the file order equals the fold's Object.entries(tests).sort() order: I checked and found 0 differences, so a later fold will not reorder them.
- Readings (receipts in the gate checkout's artifacts/local/receipts, local only, so name each file and head in the commit message):
- fast-57138f3fb88e-2026-11-29T06-33-52-719Z.json (head 57138f3fb): boss_owners 1147, craft_mesh_helper_owners 544 and test_tool_owners 6080 ms.
- fast-f5707f5545d1-2026-11-29T06-20-31-033Z.json (head f5707f554): dev_boundaries_owners 2555, movement_owners 957, sound_render_pin 2842, experimental_worlds23_and_bridge 6347 and w47_h2_heroes 7994 ms.

Both are warm-batch runs on the Mac Studio. A fast run on 582b1121a is in progress there (a logs folder exists, no json yet). If it finishes first, the writer may take the newer readings.
- Say that sketch-fast.mjs, plan, DEFAULT_ESTIMATE_MS and every pinned expected value stay unchanged. The uncharged-tier-0 option was tried and breaks 2 cases in sketch-fast.test.mjs.
- Focused tests: node --test scripts/ci/selection-mutation.test.mjs scripts/sketch-fast.test.mjs scripts/ci/shard-plan.test.mjs, then npm test, npm run format:check, npm run lint:js, npm run sketch:lint and one npm run sketch:fast -- --base <round base>. On the G25 scratch copy with the rows added: 10/10 in selection-mutation, 2/2 in shard-plan (the real-tree 4-shard balance of 1.05 or less still holds) and 100/100 across the three files. Without the rows the new case fails and the other 9 pass.
- Fix risk 3 in the brief: only sketch-fast's plan prices a missing row at 180 s. shard-plan.mjs uses 10 s (FALLBACK_MS) and gate/shard.mjs uses 0. canaries(index, timings) stays [presentation_random_lint, new_world_cost, codex_coverage, enemy_catch_trap_asset] with the rows (checked).
- Coordination with C12: if C12 adds a new top-level guard or source-reading test, it edits the exact folder-guard list in selection-mutation.test.mjs. Whichever of C12 and G29 lands second adds that test's timing row. The new case's failure message must name the timings file and say a row is needed (a hand row or node scripts/sketch-fast.mjs --fold-timings <passing receipt>).
- Use git show ${HEAD}:path with braces in zsh. A bare $G:scripts/... is read as a zsh modifier and the path is mangled.
