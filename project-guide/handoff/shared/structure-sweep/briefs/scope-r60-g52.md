# Scope of unit G52, round 60

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G52: CI and sketch-fast skip a changed test whose code did not change (LEAD-368)

**Why.** The lead is real. One file decides every Godot test CI and `npm run sketch:fast` pick: `scripts/sketch-fast.mjs`. The CI job `godot-affected` (.github/workflows/ci.yml line 395) only wraps `node scripts/sketch-fast.mjs --base "$PR_BASE_SHA" --no-base-check --budget 120 --width "$(nproc)" --ci-godot-only` in `check-budget.mjs --budget 900`. 'Select affected surfaces' runs `scripts/ci/affected.mjs` in a sparse checkout that sees only file names; it sets `godot` true/false and 2 shards at 8 or more Godot files (`GODOT_SHARD_THRESHOLD = 8`), and it never picks tests. So the whole fix lives in `selectTests` in sketch-fast.mjs, and affected.mjs stays as it is.

Today, in `selectTests` (sketch-fast.mjs lines 677-739), every changed top-level test gets `add(rel, 0, "changed")`. Tier 0 ignores the budget, so all 129 of T29's tests ran.

Most of what the fix needs already exists:
- `index.files` holds each file's code with non-machine comments blanked (`codeOfFile` -> `codeOf` from scripts/lib/comment-lines.mjs). Machine comments such as `# smoke:` in lines 1-5 and `# lint:` are kept, and line positions are kept.
- `baseTexts(diffBase, rels)` already returns the base's code text, the same way, from one `git diff -U999999`. Today main calls it only for `src/` and `tools/` scripts (line 1726 filter `SCANNED_SCRIPT.test(rel)`).
- token-diff can be called per file in-process. `lexGd(source)` and `diffTokenStreams(a, b)` are exported. The module's CLI only runs under an `isMain` guard. `scripts/strip-comments.mjs` already imports `diffTokenStreams` and `lexByExtension` in-process.

How token-diff compares code today: `lexGd` drops every comment except a `# smoke:` line (line 5 or earlier, column 0) and any `# lint:` line, which it keeps as PRAGMA tokens. It drops blank lines and emits INDENT/DEDENT/NEWLINE. `diffTokenStreams` compares kind and value, never line numbers.

The runner reads (`isBot`, `isSolo`, `testTimeoutMs`, `testFixedFps`, `batchable`) take the first 5 raw lines, plus `batchableText(codeOf(...))`. Some of these depend on whitespace that the token stream ignores: `/^extends SceneTree$/` and `OS\.set_environment`. So the reads must be compared as well as the tokens.

Evidence from a scratch copy of scripts/ at the tip, run with node (no repository writes):
1. Lexing each tip test's raw text and its comment-blanked text gives the same token stream, and the five runner reads agree, for all 1511 top-level tests (0 differences). Comparing the comment-blanked text on both sides is therefore sound.
2. On T29's merge range (b40d8f358^1..b40d8f358), 129 of 129 changed tests have the same code and the same reads. Today's plan there is 122 tests (16 solo, 2035 s if run one after another) plus 15 bot tests. A faithful emulation of this plan gives 15 tests (8 tier 0, 4 tier 1, 3 canaries, 193 s, 0 deferred).
3. On T30's range, 71 of 72 match. `tests/run_tier_dials_test.gd` is kept because T30 added `# smoke: timeout=300s`.
4. On T25's and G47's ranges, 0 of 2 match, as they should.

T31 has 131 c* tests and T32 has 118 non-park p* tests. Both hit the same 900 s wall, so G52 should land first.

**Files it would change.**
- scripts/sketch-fast.mjs
- scripts/sketch-fast.test.mjs
- scripts/ci/selection-mutation.test.mjs
- CONTRIBUTING.md (line 45, the `npm run sketch:fast` row: one clause)
- project-guide/handoff/STRUCTURE-SWEEP.md (line 88: one clause; optional, the coordinator's call)

**Searches it ran.**
- git grep -n -P 'LEAD-368' pool.tsv -> line 587. Status open; it says build after T25 and T33, and both have landed (29a99f2b0 and 1f52858d9).
- git show TIP:.github/workflows/ci.yml | grep -n 'sketch-fast|affected' -> the selection is only sketch-fast.mjs (line 395). The changes job calls only scripts/ci/affected.mjs, which works on file names, godot true/false and the shard count (threshold 8).
- git show TIP:scripts/sketch-fast.mjs | grep -n 'baseTexts|selectTests(|before' -> selectTests at 677 takes `before`. main calls baseTexts at 1724-1726 for SCANNED_SCRIPT rels only. Changed tests get add(rel,0,'changed') at line 702.
- git grep -n -P 'token-diff' TIP -- scripts .github package.json -> imported in-process by scripts/strip-comments.mjs and by token-diff.test.mjs. The CLI sits behind isMain.
- git grep -l 'pilot_blocks.gd' TIP -- sketches/core-loop -> 4 tests. git grep -c '# --- .*P-C' -> 4 src files (codex_entries, achievements, cosmetics, world_one_cards) plus a prose comment in tally_set_piece_test. Pilot markers live in src, not in the tests that change.
- git grep -n -P '(get_file_as_string|FileAccess\.open|SourceScan\.(text|sources|matching|captures))\s*\([^)]*res://tests' TIP -- 'sketches/core-loop/tests/*.gd' -> 10 lines. The only top-level test that reads another top-level test as text is arena_posture_record_test, which reads res://tests/posture_bands_test.gd. It names that path, so testsReaching already picks it.
- git grep -l -P '"res://tests/?"' TIP -- sketches/core-loop/tests/ -> every_script_compiles_test and test_tool_owners_test (both in ALWAYS), plus 5 unit cases (bmb_seams, code_citations, combat_helper_owners, mesh_fx_owners, world_reach_ins) that run under unit_suite_test (ALWAYS). Every reader of the whole tests/ folder already runs at tier 0.
- Loop over the top-level tests that name their own res:// path -> 30 files, all for child runs (ChildRuns.run / OS.execute). Filtering those lines for FileAccess|SourceScan|get_file_as_string|source_code|load( -> 0. No test reads its own text.
- git grep -c 'source_code' TIP -- 'sketches/core-loop/tests/*.gd' -> 14 files. Each builds a fixture script or reads a src script; none reads itself.
- git grep -l -P '\r' TIP -- 'sketches/core-loop/tests/*.gd' -> 0. No test text would make codeOf refuse.
- git grep -l -P 'FileAccess\.(get_file_as_string|open)\s*\(\s*"res://(src|tools)/' TIP -- tests/*.gd -> 74 tests, and all 74 lack source_scan.gd. They are tier-1 'names rel' picks, which makes the src/tools extension unsafe.
- git grep -n 'bot_shards' TIP -- scripts .github tools -> scripts/gate/pc.mjs:56 reads receipt.selection.bot_shards to run bot tests on the PC.
- git grep -n 'deferred_to_full_gate|shard_reasons' -> written only by sketch-fast.mjs. The receipt has no strict reader, so a new key is safe.
- Counts over the top-level tests: T31 c* = 131 and T32 p* without park_ = 118. 6 of T32's and 1 of T31's match SHARD_RULES /posture|damage/, and 127 park_* tests match the park PATH_RULES.

**Parts.**
- **Compare helper in scripts/sketch-fast.mjs.** Add `import { diffTokenStreams, lexGd } from "./token-diff.mjs";`. The other names it needs, `isBot`, `isSolo`, `testTimeoutMs`, `testFixedFps` and `batchableText`, are already imported from ./lib/godot-test-runner.mjs. Add one private function beside `calledNames`, named for example `runsAsBefore(before, after)`. It returns `!diffTokenStreams(lexGd(before), lexGd(after)).changed && [isBot, isSolo, testTimeoutMs, testFixedFps, batchableText].every((read) => read(before) === read(after))`. Both arguments are comment-blanked code texts. `batchableText` on that text is exactly the runner's `batchable(raw, test)`. Export nothing new.
- **selectTests skips a changed test that would run the same.** In `selectTests(index, changed, { hub, before })`, put a check at the top of the `for (const rel of changed)` loop. When `isTopLevelTest(rel) && before.has(rel) && index.files.has(rel) && runsAsBefore(before.get(rel), index.files.get(rel))`:
- push rel onto a local list;
- still add `testsReaching(index, rel)` at tier 1 with the same reason text `reaches the changed test ${rel}`, because those tests may read its text;
- `continue`.
This skips the self-pick, PATH_RULES (the park rules match tests/park_*.gd by name) and SHARD_RULES (/posture|damage/ matches 6 of T32's files and would send bot shards to the PC), none of which can matter when the test runs the same.
A test with no base text (new, renamed, or a .uid-only change) keeps today's path and is picked as 'changed'. Return `unchanged`: the list filtered to tests that are not in `picked` after the shards are deleted. A test that ALWAYS, a canary pick or another changed file picks still runs and is not reported.
- **main passes base texts for changed tests and prints what it dropped.** Change the baseTexts filter at line 1726 from `SCANNED_SCRIPT.test(rel) && index.files.has(rel)` to `(SCANNED_SCRIPT.test(rel) || isTopLevelTest(rel)) && index.files.has(rel)`. It is still one git diff, and stand-in logic is unaffected because test rels `continue` before it.
- Named mode (line 1712) sets `unchanged: []`.
- Add `code_unchanged: selection.unchanged` to `receipt.selection`.
- Beside the existing hubs/unmapped logs (before the --dry-run exit), log one line when the list is not empty, with the count and every name, for example `N changed tests run as on the base (same code and smoke header), not run: a, b, ...`.
- **Unit case in scripts/sketch-fast.test.mjs.** Add one test next to 'a changed test also picks the tests that extend it' (line 1417). Use the `files()` helper, and take the before texts from `files({...}).files` so they are comment-blanked like baseTexts output. It asserts:
(a) A head that differs from the base only by a removed comment line is not picked, is listed in `unchanged`, and its extender is still picked at tier 1.
(b) Adding `# smoke: timeout=300s` in line 2 keeps it picked as 'changed'.
(c) A code token change keeps it.
(d) `extends  SceneTree` (two spaces) keeps it: the tokens match but batchable differs.
(e) No base entry keeps it.
All existing cases pass no `before` for tests, so they stay green unchanged.
- **Real-tree mutation proof in scripts/ci/selection-mutation.test.mjs.** Add one case after the stand-in case ('...a change that newly calls a method the spine spawner's stand-in enemy lacks...', lines 213-275), which is the other `before`-driven proof, and away from the tree-pick case at line 324 that T34 may touch. On `buildIndex(sketchDir)` with rel `tests/posture_bands_test.gd`, take a before text equal to its code plus one blank line inside the body (what a removed comment line leaves). Assert:
- `selectTests(index, [rel], { before })` does not pick rel and lists it in `unchanged`;
- it still picks `tests/arena_posture_record_test.gd`, which reads that file as text;
- it puts nothing in `shards`.
Then show the lever fires: a before text whose first five lines differ in a `# smoke:` field picks rel again.
- **Docs: one home.** In CONTRIBUTING.md line 45 (the `npm run sketch:fast` row, which is the command's home), add one clause: a changed `tests/*.gd` whose code and `# smoke:` header read the same as on the base does not run, the tests that name it still do, and the call lists it. The clause at project-guide/handoff/STRUCTURE-SWEEP.md line 88 (the writer's description of the plain call; units G41, G12 and G30 added clauses there) is optional and is the coordinator's call. Neither page is in scripts/ci/dated-records.json.

**Left, with reasons.**
- scripts/ci/affected.mjs and the CI changes job. It only sees file names in a sparse checkout, so it cannot compare tokens. The shard count it sets stays harmless because each shard now runs few tests.
- Extending the skip to src/ and tools/ scripts. A code-identical script loads the same, but 74 top-level tests read src/tools text through FileAccess without tests/support/source_scan.gd, and they are tier-1 'names rel' picks, not tier-0 readers. The folder guards (SourceScan reads raw text, comments included) and `BASE_LOGIC_SHA` in tests/boss_pickup_asset_test.gd (which hashes the text of `_spawn_pickup`) also read comments. Telling a code loader from a text reader would need a new classifier; leave it for a later lead.
- Raising the tier of a code-identical test's readers to tier 0. Today they are tier 1 and can be deferred past `--budget`, the same as now, so the plan makes nothing worse.
- scripts/token-diff.mjs and scripts/lib/godot-test-runner.mjs: no change. Both are used as they are.

**Done looks like.** On one branch from bf1dd2847, scripts/sketch-fast.mjs:
- skips a changed top-level test whose comment-blanked code gives the same lexGd tokens and the same five runner reads as its base;
- still picks the tests that name it (tier 1);
- skips PATH_RULES and SHARD_RULES for that file;
- logs the names it skipped and records them in receipt.selection.code_unchanged.

Tests that must still be picked: a new or renamed test, a changed `# smoke:` header, a code edit, and a whitespace change that flips batchable. These are proven by the new case in scripts/sketch-fast.test.mjs and by the real-tree case in scripts/ci/selection-mutation.test.mjs, which also fails if the skip is removed.

Proof for the pull request text:
- Cut a scratch branch from b40d8f358 with the G52 commit cherry-picked and run `node scripts/sketch-fast.mjs --base b40d8f358^1 --dry-run`.
- It should list all 129 tests as not run and select about 15 tests, against about 122 today (this scoping's emulation: 15 planned, 193 s).
- Paste that count.

CONTRIBUTING.md line 45 says the same in one clause. Every check in STRUCTURE-SWEEP.md's Checks section is green.

**Focused tests.**
- node --test scripts/sketch-fast.test.mjs scripts/ci/selection-mutation.test.mjs scripts/token-diff.test.mjs
- node scripts/sketch-fast.mjs --base b40d8f358^1 --dry-run (from a scratch branch: b40d8f358 plus the G52 commit; it shows the T29 range dropping to about 15 tests and names the 129 not run)
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; this changes only Node scripts and one .md, so it runs no Godot tests beyond the boot)
- npm test
- npm run lint:js
- node scripts/ci/format-changed.mjs --base origin/entropy/gate
- npm run sketch:lint
- npm run check:docs
- npm run check:project

**Risks.**
- `codeOf` throws on a test text it cannot judge, such as one with a carriage return. Base texts of tests now pass through it, which is new; head texts already do at every run. No tip test has a CR (git grep: 0).
- Lexer fidelity: lexGd approximates the GDScript lexer, for example it counts a tab as 4 spaces. An indentation-only change that Godot would reject still compiles-checks through every_script_compiles_test, which is in ALWAYS and runs on any Godot change. token-diff is already the sweep's proof that a strip is comment-only.
- Output that depends on line numbers shifts after a strip, for example stack traces. I found no test that reads its own text or asserts its own line numbers, but I did not prove that every test's verdict is free of line numbers.
- scripts/gate/pc.mjs reads receipt.selection.bot_shards. Comment-only bot tests (15 in T29) will no longer be sent to the PC bot run. This is intended: their code is unchanged.
- File-level overlap with candidate T34. If T34 splits tree_bot_test, it likely edits PATH_RULES 'bot tree picks' in scripts/sketch-fast.mjs (lines ~168-176), the selection-mutation case at line 324 and scripts/sketch-fast.timings.json. G52 edits other hunks: selectTests, main lines 1712-1770, and a case after line 275. Land G52 first and T34 should merge cleanly. I found no file overlap with G53 (safety hook), G54 (lint fixture), D15 (ROSTER-LOOK) or any in-flight unit (T31, T32, C25, C26, C27).

**Not settled.**
- Whether the log should name every skipped test or the first 8 then '...', as the unmapped log does. I lean to every name, because the CI log is the only place a reviewer sees it; the receipt holds the full list either way.
- Whether the coordinator wants the STRUCTURE-SWEEP.md line 88 clause. CONTRIBUTING.md is the command's home, so it is optional.
- I did not run Godot. The T29 emulation ran today's tip scripts against T29's tree text files and the T29 timings in a scratch copy, so the 15-test and 193 s figures are a plan estimate, not a measured run.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/gate/carry.mjs testsToRerun (line 27) is a second picker of changed tests. The Gate runs it by hand (GATE.md line 153: 'each changed test, and each test that reaches a changed file'), not CI, so it is outside the 900 s budget. Leave it as it is, but the brief should name it so a reviewer does not count it as missed.
- scripts/lib/comment-lines.mjs MACHINE_PREFIXES keeps `# fast-lane sources:` (namesOf reads it), `# --- P-C` and `# --- end` in codeOf's output, but lexGd drops all three. A change to only a test's `# fast-lane sources:` line therefore counts as same code and is skipped. That is sound: the line changes how later changes are picked, not how this test runs. 15 top-level tests carry the line (git grep -c '^\s*# fast-lane sources:' gave 15 tests/*.gd). P-C markers sit in 4 src files plus one prose line in tally_set_piece_test, as the scope says. The brief should state this so nobody adds the line to the compare.
- tools/test_batch_driver.gd next() (line 164) reads each test's raw source at run time and rewrites it with the extends_line, quit_call and frame_func regexes. If the code tokens and batchableText match, the rewrite gives the same code, so nothing breaks. It is a runtime reader of test text that the scope did not list.

**Claims in the scope that are wrong.**
- Evidence 3 is wrong about why run_tier_dials_test stayed picked on T30's range. T30 did not add `# smoke: timeout=300s`; that field was already there. T30 cut the prose that followed it: the 2-line `# smoke: timeout=300s (92-129 s in a gate chunk ...` became `# smoke: timeout=300s`. I re-ran it in scratch (lexGd on codeOf text of both sides): tok=false, reads=true. The test stays picked because lexGd's smoke PRAGMA token keeps the prose, not because a runner read changed. As a result, any strip that trims `# smoke:` prose keeps that test running. At the tip, 6 c* tests (T31) and 14 non-park p* tests (T32) have prose in parentheses on their smoke line.
- Risk 4 says the 15 comment-only bot tests in T29 are no longer sent to the PC. With the plan as written, 5 of them still are: bot_six_demolitions_caster, remembered_cannon, runner_gunner, tally and tarn. They extend the skipped bot_six_pilots_test, so `testsReaching` adds them back at tier 1, and plan() routes bot tests to bot_shards. My emulation of the patched selectTests on b40d8f358^1..b40d8f358 picks 17: 8 at tier 0 (ALWAYS) and 9 at tier 1 (3 boss_lead_line_*, boss_weak_crew_record, 5 bot_six_*). Shards: 0. Unchanged list: 123. Today it picks 140 (137 at tier 0, 3 at tier 1) and 3 shards. The scope's runnable figure of about 15 still holds, because the 5 bot_six_* go to bot_shards and not to the CI lanes.
- Part 2's filter for `unchanged` (tests not in `picked` after the shards are deleted) also reports a code-identical test that SHARD_RULES moved into `shards` as 'not run', yet it goes to the PC bot shards. The filter must be `!picked.has(t) && !shards.has(t)`.

**Overlap with the unit in flight.**
- T34 (candidate) likely edits scripts/sketch-fast.mjs: the PATH_RULES 'bot tree picks' list at lines 168-176. It also likely edits scripts/ci/selection-mutation.test.mjs (the case at line 324) and scripts/sketch-fast.timings.json. G52 changes other hunks: selectTests at lines 677-739, a new helper beside calledNames at line 549, main at lines 1723-1770, a new case after line 275, and a new sketch-fast.test.mjs case near line 1417. These are the same files but different hunks. Land G52 first, then T34.
- T32 owns tests/p*.gd, so it will strip comments from tests/posture_bands_test.gd, which the new real-tree selection-mutation case uses. The case builds its before text from the live file and only reads it, so it holds before and after T32 lands. G52 must not edit that test.
- None with G53, G54, D15, T31, C25, C26 or C27. CONTRIBUTING.md and STRUCTURE-SWEEP.md are not in scripts/ci/dated-records.json (grep: 0 hits). Since b40d8f358, nothing has changed scripts/sketch-fast.mjs, scripts/lib/, scripts/token-diff.mjs, sketch-fast.test.mjs, selection-mutation.test.mjs, sketch-fast.timings.json or CONTRIBUTING.md (git log b40d8f358..tip on those paths: empty). The cherry-pick for the T29 dry-run proof therefore applies cleanly.

**The plan the check recommends.** Keep the plan. It is already the smallest: one private helper, one early `continue` in selectTests, one filter widened in main, one receipt key and one log line. Make three changes when writing the brief:
- Filter the reported list with `!picked.has(t) && !shards.has(t)`.
- Name the return key something like `sameCode`, so it does not read like the existing local `unchanged` at selection-mutation.test.mjs line 233. This is optional.
- Do not edit STRUCTURE-SWEEP.md line 88. The coordinator rewrites that page every round, and CONTRIBUTING.md line 45 is the command's home.

A further option to note, not adopt: drop PRAGMA tokens from the token compare, because the five runner reads already cover every effect of `# smoke:`. The only reader of `# smoke:` is scripts/lib/godot-test-runner.mjs (grep over scripts/**/*.mjs). That would also skip the 20 T31/T32 tests whose smoke prose might be trimmed. The lead asks that a changed `# smoke:` header still run, though, so the brief should keep the token compare as it is and state the cost. A cheaper fix belongs in the T31/T32 briefs: leave `# smoke:` lines alone.

Narrowing the tier-1 re-add to readers that read the test as text, not code loaders such as `extends` and `preload`, would need a new classifier. Leave it: the 5 bot_six_* picks go to the PC bot shards, not the CI budget.

**What the brief must carry.**
- Report the skipped tests with `same.filter((t) => !picked.has(t) && !shards.has(t))`. A test SHARD_RULES moved to bot_shards still runs on the PC and must not be logged as 'not run'.
- Correct evidence 3: T30 trimmed run_tier_dials_test's smoke prose and did not add the field. Its reads are equal and its PRAGMA token differs, so a trimmed `# smoke:` prose line keeps a test picked. That is deliberate. The lead requires a changed smoke header to still run.
- State that a code-identical test is still added at tier 1 by every test that reaches it, `extends` and `preload` included. On T29 this re-adds 9 tests: 4 runnable and 5 bot_six_* sent to bot_shards. Expect about 17 picked plus canaries in the dry-run, not 15 tests total, and paste the printed count instead of matching a number.
- Name the sibling picker scripts/gate/carry.mjs testsToRerun (the Gate's carry list, GATE.md line 153) as left unchanged on purpose.
- State that lexGd ignores `# fast-lane sources:` lines, which codeOf keeps. A change to only that line is skipped by design: it changes later picks, not this run. Do not add it to the compare.
- The `extends  SceneTree` case (d) must put the two spaces on the first code line, so batchableText flips while the tokens match. The real-tree case must put its blank line after line 5 of posture_bands_test.gd, so the five-line header window does not move.
- For the dry-run proof, `git cherry-pick` the G52 commit onto b40d8f358 in a scratch worktree. The files involved have not changed since then, so it applies cleanly. Run `node scripts/sketch-fast.mjs --base b40d8f358^1 --dry-run` in the foreground.
- Leave STRUCTURE-SWEEP.md untouched. The coordinator owns it. The only doc edit is one clause in CONTRIBUTING.md line 45.
