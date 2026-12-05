# Scope of unit G56, round 61

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G56: the lint fixture pins both lintSelf entries, and the scripts scan's launchesGame pattern keeps only the one part a real script needs (LEAD-375)

**Why.** LEAD-375 is accurate at the tip (aef5d9cc1). In scripts/sketch-lint.mjs, line 52 is `const launchesGame = /SMOKE_FLAGS|--flags|tuning\.gd/;`, line 2373 is `const lintSelf = new Set(["scripts/sketch-lint.mjs", "scripts/sketch-lint.test.mjs"]);`, and the filter in lintSketch's flagFiles is at line 2404. In scripts/sketch-lint.test.mjs, the fixture test at line 2529 plants launch.mjs, sketch-lint.mjs and other.mjs under scripts/ (lines 2558-2564) and expects 23 rows.

I ran a scratch probe that copies lintSketch's flagFiles assembly and calls the tip's own lintL3 on the tip's tests/, tools/ and scripts/ with each filter variant. Results:
(a) `SMOKE_FLAGS` lets in only scripts/sketch-smoke.mjs and scripts/sketch-smoke.test.mjs. `--flags` already lets in both (4 and 8 matches), so this part is dead.
(b) `tuning\.gd` lets in one extra file, scripts/card-runner.test.mjs. The only match is a Markdown table fixture string at line 40 (`| W1-01 | Scale on | \`tuning.gd\` |...`). That file has 0 flag literals and 0 tuning-key calls, so it can never produce an L3 row. Removing it changes no row elsewhere: with `/--flags/` alone the real L3 rows are identical (2 rows, the 2 L3 baseline entries tests/tuning_flags_test.gd and tools/coordinator/lab_capture.sh).
(c) Scanning every script with no launchesGame filter adds 46 false rows (for example `--appimage=` in alpha-rc.test.mjs), so the `--flags` part is needed. Its one real admitted file is sketch-smoke.mjs.
(d) Both lintSelf entries do real work. Dropping "scripts/sketch-lint.mjs" adds sketch-lint.mjs:654 (`--diff-filter=`). Dropping "scripts/sketch-lint.test.mjs" adds sketch-lint.test.mjs:3098 (`--filter=`) and :625 (tuning key "nope"). Both files keep containing `--flags`, the first through the narrowed regex literal itself, so the set stays.

The two dead parts date from the lint's first commit (e95ab019f, T4, 1 October). Deleting them is the smaller change; planting fixtures for parts no script needs would pin dead code. After the deletion only one part is left, and launch.mjs plus other.mjs already pin it, so the only plant still needed is for the missing lintSelf entry.

**Files it would change.**
- scripts/sketch-lint.mjs
- scripts/sketch-lint.test.mjs

**Searches it ran.**
- git grep -n -P 'lintSelf|launchesGame' aef5d9cc1 -- scripts -> 3 hits: sketch-lint.mjs:52 (definition), :2373 (lintSelf set), :2404 (the filter). No other reader.
- git grep -l -P 'SMOKE_FLAGS' aef5d9cc1 -- 'scripts/*.{mjs,js,sh,py,gd}' (one pathspec per extension) -> 3 files: sketch-lint.mjs (in lintSelf), sketch-smoke.mjs, sketch-smoke.test.mjs
- git grep -l -P -e '--flags' aef5d9cc1 -- same pathspecs -> 4 files: sketch-lint.mjs, sketch-lint.test.mjs (both in lintSelf), sketch-smoke.mjs, sketch-smoke.test.mjs
- git grep -l -P 'tuning\.gd' aef5d9cc1 -- same pathspecs -> 3 files: card-runner.test.mjs, sketch-lint.mjs, sketch-lint.test.mjs
- git grep -n -P 'tuning\.gd' aef5d9cc1 -- scripts/card-runner.test.mjs -> 1 hit, line 40, a Markdown table string inside a fixture
- git grep -c -P -e '--[a-z][a-z0-9-]*=' aef5d9cc1 -- scripts/card-runner.test.mjs -> 0; git grep -c -P '\.(?:option|set_option|f|set_value)\(\s*"' same file -> 0
- git grep -c -P 'SMOKE_FLAGS' / -e '--flags' on sketch-smoke.mjs, sketch-smoke.test.mjs -> 2/8 and 4/8
- git grep -l -P 'SMOKE_FLAGS' aef5d9cc1 -- ':!scripts/sketch-smoke*' -> sketch-lint.mjs and pool.tsv only, so no doc describes the pattern's parts
- git grep -n -P 'launch(es)?Game|lintSelf|...' aef5d9cc1 -- '*.md' -> only STRUCTURE-SWEEP.md:430 (G54's record row, a dated record, not to be edited)
- git ls-tree --name-only aef5d9cc1 sketches/ -> core-loop only, so no other sketch's tuning could depend on card-runner.test.mjs being admitted
- git log -S'tuning\.gd/' -- scripts/sketch-lint.mjs -> e95ab019f (T4, 1 Oct 2026), the commit that first added the lint
- scripts/ci/dated-records.json: 0 mentions of sketch-lint
- Scratch probe (lintL3 over the tip's tests, tools and scripts per variant): current rows=2; /--flags/ rows=2 (+0 -0); without tuning.gd +0; without SMOKE_FLAGS +0; lintSelf without test file +2; lintSelf without sketch-lint.mjs +1; no lintSelf +3; no launchesGame filter +46
- Scratch fixture-test mutants (node --test --test-name-pattern='lintSketch reads every file kind' scripts/sketch-lint.test.mjs): tip PASS; tip with the test file dropped from lintSelf PASS (the gap the lead names); plan PASS; plan mutants listed under focused_tests all FAIL
- Whole scripts/sketch-lint.test.mjs in the partial scratch tree: tip and plan both 108 pass / 14 fail, with the same 14 names (failures come from files missing in the partial scratch tree, not from the change)

**Parts.**
- **Pin the missing lintSelf entry first (commit 1).** scripts/sketch-lint.test.mjs, in the test "lintSketch reads every file kind its rules scan: ..." (line 2529): add one entry to the planted-scripts list (lines 2558-2562), right after the sketch-lint.mjs entry: `["sketch-lint.test.mjs", 'const args = ["--flags", "--bogus=1"];\n'],`. The expected list stays at the same 23 rows, unchanged. It passes on unchanged code. With "scripts/sketch-lint.test.mjs" removed from lintSelf it fails with an extra row 'L3 scripts/sketch-lint.test.mjs:1' (checked in scratch).
- **Delete the two dead parts of launchesGame (commit 2).** scripts/sketch-lint.mjs line 52: `const launchesGame = /SMOKE_FLAGS|--flags|tuning\.gd/;` becomes `const launchesGame = /--flags/;`. Nothing else changes: lintSelf (line 2373) and the filter (line 2404) stay as they are, the name launchesGame stays (still accurate, one reader), and the baseline is untouched (the real L3 rows stay the same 2 entries). The brief must name this deletion explicitly, because writer rule 4 forbids deleting things that only look dead unless the brief names them. PR text gives the evidence: SMOKE_FLAGS admits only the 2 sketch-smoke files, which --flags already admits; tuning\.gd admits only card-runner.test.mjs through a Markdown string, with 0 flag literals and 0 tuning calls; the real lint output is identical.
- **Option weighed and rejected.** Planting scripts/smoke.mjs (text SMOKE_FLAGS) and scripts/tuning.mjs (text tuning.gd) with --bogus=1 would keep 25 rows and pin two parts no real script needs. That is more code that protects dead code, so it is rejected. Dropping the launchesGame filter is also rejected: it adds 46 false L3 rows on real scripts.

**Left, with reasons.**
- lintSelf as a set of two names: both entries suppress real false rows (sketch-lint.mjs:654, sketch-lint.test.mjs:3098 and :625), and both files still contain `--flags` after the change. Excluding them by matching text cannot replace the set.
- The test title 'L3 in tests, tools and scripts/' and the 23 expected rows: still accurate, no edit needed.
- scripts/sketch-lint.baseline.json: L3 entries unchanged (2), so no rewrite.
- STRUCTURE-SWEEP.md and pool.tsv records: the Gate writes these on landing; the writer does not touch them (STRUCTURE-SWEEP.md:430 is a G54 dated row).

**Done looks like.** On a branch from the named base, two commits: (1) the fixture also plants scripts/sketch-lint.test.mjs and still expects exactly the same 23 rows; (2) launchesGame is `/--flags/`. `node --test scripts/sketch-lint.test.mjs` passes. `npm run sketch:lint` prints the same L3 findings as the base (the 2 baselined paths), and the baseline file is unchanged. Each mutant listed below fails the fixture test. `npm run sketch:fast -- --base <stage>` is green. The PR text says the two parts were deleted rather than pinned and gives the admitted-file evidence.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs (whole file; the target test is 'lintSketch reads every file kind its rules scan...')
- npm run sketch:lint (L3 rows unchanged versus base; scripts/sketch-lint.baseline.json untouched)
- Mutant: remove "scripts/sketch-lint.test.mjs" from lintSelf -> FAIL, extra 'L3 scripts/sketch-lint.test.mjs:1' (scratch-verified)
- Mutant: remove "scripts/sketch-lint.mjs" from lintSelf -> FAIL, extra 'L3 scripts/sketch-lint.mjs:1' (scratch-verified)
- Mutant: drop `!lintSelf.has(file.path) && ` -> FAIL, both extra rows (scratch-verified)
- Mutant: drop ` && launchesGame.test(file.text)` -> FAIL, extra 'L3 scripts/other.mjs:1' (scratch-verified)
- Mutant: launchesGame = /(?!)/ (drop --flags) -> FAIL, missing 'L3 scripts/launch.mjs:1' (scratch-verified)
- Equivalent mutant, expected to stay green: re-adding SMOKE_FLAGS (it only widens the pattern, and no file in the fixture or at the tip changes rows)
- npm run sketch:fast -- --base <stage> (rule 4)

**Risks.**
- Writer rule 4 says to delete nothing that merely looks dead. The brief must name the two regex parts as the deletion this unit makes, or the writer must stop.
- lintL3 also uses each admitted file's text to clear flag names elsewhere (the parsed set and the needle lookup in owned()), so narrowing the admitted set could in principle add findings in other files. The probe showed +0 rows at the tip. A future script whose only launch flags live beside a `tuning.gd` mention, with no `--flags`, would no longer be scanned. No such script exists, and reviving the part would be a one-line change with a test.
- The 14 failures of the whole test file in scratch came from the partial scratch tree (missing repository files) and were identical at tip and with the plan. The writer must run the whole file in a real worktree to confirm a clean pass.

**Not settled.**
- Overlap: none at file level. No in-flight unit (T32 tests p*, G52 sketch-fast.mjs, sketch-fast.test.mjs, selection-mutation.test.mjs and CONTRIBUTING, T34 tree_bot and sketch-fast PATH_RULES) touches scripts/sketch-lint.mjs or scripts/sketch-lint.test.mjs. Of this round's candidates, T35, C28 and C29 are GDScript or tests under sketches/, and D16 is ROSTER-LOOK. I did not read G55's scope. If its check that pins the deny list goes into scripts/sketch-lint.mjs or its test, it would share these files; otherwise there is no conflict. G56 can land in any order.
- Not run in scratch: the real `npm run sketch:lint` end to end (lintSketch with its git calls and lintTrackedUids). The L3 equivalence came from a probe that copies the flagFiles assembly and calls the tip's own exported lintL3 and parseTuning. The writer's sketch:lint run settles it.
- Whether G52 changes which tests sketch:fast or CI picks for a change to scripts/sketch-lint.mjs. It should not affect this unit, which changes code in both files.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scope holds. I re-ran its checks and found nothing that breaks it. One optional extra trim: launchesGame would then be a module-level constant with one reader (sketch-lint.mjs:2404), so the filter could read `file.text.includes("--flags")` and the line-52 constant could go. Rows and mutants would stay the same. I would keep the name anyway: writer rule 5 forbids explanatory comments, so the name is the only thing that says why scripts are filtered, and inlining saves just one line. Everything else should go as the scout planned. Commit 1 adds the plant `["sketch-lint.test.mjs", 'const args = ["--flags", "--bogus=1"];\n']` after the sketch-lint.mjs plant, and the 23 expected rows stay unchanged. Commit 2 changes `const launchesGame = /SMOKE_FLAGS|--flags|tuning\.gd/;` to `/--flags/`.

What I checked, all at aef5d9cc1:
(1) `git grep -n -P 'lintSelf|launchesGame'` over the whole repo found 3 hits, all in scripts/sketch-lint.mjs (lines 52, 2373 and 2404). There is no other reader in tools/, tests/, .md or .json files.
(2) Recursive greps per part over scripts/**.{mjs,js,sh,py,gd}. SMOKE_FLAGS matches 3 files: sketch-lint.mjs, sketch-smoke.mjs and sketch-smoke.test.mjs. --flags matches 4: those 3 plus sketch-lint.test.mjs. tuning\.gd matches 3: card-runner.test.mjs, sketch-lint.mjs and sketch-lint.test.mjs. No file in a scripts/ subfolder matches any part.
(3) My own scratch probe called the tip's exported lintL3 and parseTuning with the real flagFiles assembly from tests/, tools/ and scripts/. At the tip there are 2 rows (tests/tuning_flags_test.gd:57 and tools/coordinator/lab_capture.sh:15). The same 2 rows come back with /--flags/ alone, without SMOKE_FLAGS, and without tuning.gd (+0/-0 in each case). That result includes the owned() needle lookup, so dropping card-runner.test.mjs from the scanned files clears no flag name anywhere else. With the test file dropped from lintSelf there are 2 extra rows (:3098 --filter= and :625 "nope"). With sketch-lint.mjs dropped there is 1 extra (:654 --diff-filter=). With no launchesGame filter there are 46 extra. Today the filter lets in card-runner.test.mjs, sketch-smoke.mjs and sketch-smoke.test.mjs; with /--flags/ it lets in only the two sketch-smoke files.
(4) In a scratch copy I ran the fixture test (node --test --test-name-pattern='lintSketch reads every file kind'). It passes at the tip, and it also passes at the tip with the test file dropped from lintSelf, which is the gap the lead names. With the plan applied it passes, and these mutants fail it: drop the test-file entry from lintSelf (+'L3 scripts/sketch-lint.test.mjs:1'); drop the sketch-lint.mjs entry (+'L3 scripts/sketch-lint.mjs:1'); drop the `!lintSelf.has` check (both extra rows); drop the launchesGame check (+'L3 scripts/other.mjs:1'); `/(?!)/` in place of `/--flags/` (-'L3 scripts/launch.mjs:1'). Putting the old three-part regex back stays green, which is expected.
(5) Overlap: G55's lead (LEAD-376) puts its check in scripts/check-agents.mjs and .claude/settings.json, so it shares no file with G56. T32, G52 and T34 do not touch sketch-lint.mjs or sketch-lint.test.mjs. Other pins on these files are only paths and timeouts (scripts/ci/node-tests.mjs:98-99, sketch-fast.test.mjs selection fixtures, pre-push imports of BASELINE_PATH), and none depends on the regex. dated-records.json does not list either file. G56 can land in any order.
(6) Rule 4: LEAD-375 itself offers "or delete the parts no real script needs", and ruling es lets reviewed sweep units delete. The brief still has to name the deletion explicitly so G56 counts as the named-delete exception.

**What the brief must carry.**
- Name the deletion explicitly as this unit's delete under writer rule 4 and ruling es: the `SMOKE_FLAGS` and `tuning\.gd` parts of `launchesGame` at scripts/sketch-lint.mjs:52. Nothing else may be deleted, and both lintSelf entries stay.
- The new plant must be named exactly `sketch-lint.test.mjs` under the fixture's `scripts/` and contain both `--flags` and `--bogus=1`, so that lintSelf is the only thing excluding it. Without `--flags`, the lintSelf mutant would still pass.
- Commit order: the plant first (it must pass on unchanged code, work-order step 3), then the regex narrowing. The 23 expected rows stay exactly as they are.
- The writer runs every mutant and lists each result in the PR text: drop the test-file entry from lintSelf; drop the sketch-lint.mjs entry; drop `!lintSelf.has(file.path) && `; drop ` && launchesGame.test(file.text)`; replace `/--flags/` with `/(?!)/`. All five must fail the fixture test. The PR text also says that putting the two parts back stays green (it only widens the pattern) and that this is accepted.
- The PR text gives the evidence: SMOKE_FLAGS admits only sketch-smoke.mjs and sketch-smoke.test.mjs, which --flags already admits. tuning\.gd adds only scripts/card-runner.test.mjs, through a Markdown table string at line 40 that holds no `--name=` flag literal and no tuning-key call. `npm run sketch:lint` gives the same L3 rows as the base (2, both baselined), and scripts/sketch-lint.baseline.json is unchanged.
- Run the whole of `node --test scripts/sketch-lint.test.mjs` in a real worktree, not a partial scratch tree, plus `npm run sketch:lint`, `npm run lint:js`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, `npm test` and one plain `npm run sketch:fast -- --base origin/entropy/gate`.
- The files the unit may change are only scripts/sketch-lint.mjs and scripts/sketch-lint.test.mjs. Do not edit STRUCTURE-SWEEP.md, pool.tsv or units.tsv; the Gate records the landing.
