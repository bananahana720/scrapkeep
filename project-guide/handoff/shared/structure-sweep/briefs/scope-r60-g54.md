# Scope of unit G54, round 60

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G54: The lint fixture pins the two filters on the scripts scan (LEAD-365)

**Why.** LEAD-365 is real, and I confirmed it on a scratch copy of bf1dd2847. The fixture test "lintSketch reads every file kind its rules scan..." (scripts/sketch-lint.test.mjs, around lines 2529-2598) puts only one file under scripts/: launch.mjs, containing `--flags` and `--bogus=1`. In lintSketch, scripts/sketch-lint.mjs builds flagFiles (around line 2402) with `.filter((file) => !lintSelf.has(file.path) && launchesGame.test(file.text))`. launch.mjs passes both halves of that filter. At the tip I ran mutant A, `(file) => launchesGame.test(file.text)` with the lintSelf check removed: the test passes (pass 1, fail 0). I ran mutant B, `(file) => !lintSelf.has(file.path)` with the launchesGame check removed: it also passes (pass 1, fail 0). So either filter can be deleted and the test stays green. Fixing this means planting two more files under scripts/ in that one test, about 6 lines. No new layer and no new test.

**Files it would change.**
- scripts/sketch-lint.test.mjs

**Searches it ran.**
- git grep -n -P 'lintSelf|launchesGame' bf1dd2847 -- scripts: 3 hits. scripts/sketch-lint.mjs:52 (`const launchesGame = /SMOKE_FLAGS|--flags|tuning\.gd/`), :2373 (`const lintSelf = new Set(["scripts/sketch-lint.mjs", "scripts/sketch-lint.test.mjs"])`) and :2404 (the flagFiles filter). No other user, and no test names either one.
- git grep -n -P 'launch\.mjs|bogus|fixture|lintSketch' bf1dd2847 -- scripts/sketch-lint.test.mjs: the only plant under scripts/ is launch.mjs at lines 2558-2561. The expected list holds 23 rows; the L3 rows are scripts/launch.mjs:1, tests/home_test.gd:1 and tools/home.sh:1.
- git show bf1dd2847:scripts/sketch-lint.mjs lines 136-138 and 141-175: L3 marks `--x=` (flagLiteral) unless x is a FLAGS name, is matched by parsedFlag (begins_with/startsWith/... followed by `("--x=`), or appears quoted as `"x"` in some flag file. The planned plant texts do neither of the last two, so `bogus` stays unowned. That keeps the plants from cancelling each other or the existing rows.
- pool.tsv rows LEAD-365 (open, no unit), LEAD-362 (G51, landed) and LEAD-359 (G48, landed): read in full. LEAD-365 names exactly the two plants.
- pool.tsv rows with status open or claimed that mention sketch-lint: 2 (LEAD-144 and LEAD-365). Rows for G52, G53, T34, D15 and C25 that mention sketch-lint: none. scripts/ci/dated-records.json mentions sketch-lint 0 times.

**Parts.**
- **Plant the two files the lead names in the fixture test.** In scripts/sketch-lint.test.mjs, inside the test "lintSketch reads every file kind its rules scan: ...", replace the single `writeFileSync(path.join(tmp, "scripts", "launch.mjs"), 'const args = ["--flags", "--bogus=1"];\n')` call with a loop that writes three files:
    for (const [name, text] of [
      ["launch.mjs", 'const args = ["--flags", "--bogus=1"];\n'],
      ["sketch-lint.mjs", 'const args = ["--flags", "--bogus=1"];\n'],
      ["other.mjs", 'const args = ["--bogus=1"];\n'],
    ]) {
      writeFileSync(path.join(tmp, "scripts", name), text);
    }
The planted sketch-lint.mjs must contain `--flags`. If it did not, launchesGame would still drop it with the lintSelf filter gone, and mutant A would stay green. other.mjs must contain none of SMOKE_FLAGS, `--flags` or `tuning.gd`. The 23 expected rows do not change: with both filters in place neither new file is linted. The writer must not change the `mkdirSync(path.join(tmp, "scripts"), ...)` line, any other plant or the assert.
- **Which plant catches which mutant (checked on a scratch copy with the planned change).** Filters intact: pass 1, fail 0. Mutant A, lintSelf check removed (`(file) => launchesGame.test(file.text)`): fails with the extra row `L3 scripts/sketch-lint.mjs:1`. Mutant B, launchesGame check removed (`(file) => !lintSelf.has(file.path)`): fails with the extra row `L3 scripts/other.mjs:1`. Mutant C, both removed (`(file) => true`): fails with both extra rows. Without the change, A and B both pass at the tip.

**Left, with reasons.**
- The test title. It already says 'L3 in tests, tools and scripts/'. The two filters now show up in the failing row, so renaming the title adds diff and gives nothing.
- The second lintSelf entry, scripts/sketch-lint.test.mjs. The lead names only sketch-lint.mjs. Dropping just the test.mjs entry from the Set stays green after this unit. A third plant would pin it, but that goes past the lead; record it as a follow-up note.
- The other two alternatives of launchesGame, SMOKE_FLAGS and tuning\.gd. Only `--flags` is pinned. Narrowing the regex to `--flags` would pass. This is outside the lead; leave it as a note.
- scripts/sketch-lint.mjs itself: the filters are correct, and this unit only adds coverage.
- pool.tsv and the sweep records: the coordinator writes those, not the writer.

**Done looks like.** The only change is in scripts/sketch-lint.test.mjs: the fixture test now also plants scripts/sketch-lint.mjs (with `--flags` and `--bogus=1`) and scripts/other.mjs (`--bogus=1` without `--flags`). The 23 expected rows are unchanged, and `node --test scripts/sketch-lint.test.mjs` passes. The PR text records the mutant check: deleting `!lintSelf.has(file.path) &&` at scripts/sketch-lint.mjs:2404 fails the test with `L3 scripts/sketch-lint.mjs:1`, and deleting `&& launchesGame.test(file.text)` fails it with `L3 scripts/other.mjs:1`. The writer reverts both mutants before committing. oxfmt --check and oxlint are clean. No comment is added, and no other file changes.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- node --test --test-name-pattern='lintSketch reads every file kind' scripts/sketch-lint.test.mjs (once with each of the two mutants applied by hand, to see it fail; revert after)
- node_modules/.bin/oxfmt -c scripts/ci/oxfmt.json --check scripts/sketch-lint.test.mjs
- node_modules/.bin/oxlint -c scripts/ci/oxlint.json scripts/sketch-lint.test.mjs
- node scripts/ci/node-tests.mjs --shuffle (the test uses mkdtemp with rmSync in finally; unchanged)
- npm run sketch:fast -- --base <the base the brief names> (rule 4)

**Risks.**
- Scratch check: the whole scripts/sketch-lint.test.mjs run gave 118 passes and 4 failures both before and after the change, with the same four failing tests: the git-by-hand allowlist, the isMain helper, readBaselineAt, and TADR-014 layer order. Those depend on the real repository's git history and docs, which my archive copy lacks. The writer should confirm all four pass in a real worktree.
- oxfmt --check and oxlint passed on the scratch copy with the planned loop exactly as written above. If the writer writes it differently, run oxfmt again.
- Overlap: no file-level overlap with G52, G53, T34 or D15. None of their pool rows names sketch-lint. G52 is about test selection in CI and sketch-fast (scripts/ci/node-tests.mjs and related). If it changes how node test files are picked, it could change how this file is chosen but not its contents. In-flight units: C25 edits scripts/sketch-lint.baseline.json, which is not this file. C26, C27, T31 and T32 are all in sketches/ or docs. G54 can land in any order. If G52 turns out to touch scripts/sketch-lint.test.mjs, land G54 first: it is a 6-line hunk far from any test-selection code.

**Not settled.**
- Whether C25's brief also edits scripts/sketch-lint.test.mjs (for example the L26 test near line 2293 that reads the real tree). Its listed files do not include it. Even if it does, its hunks would sit far from lines 2558-2561.
- Whether the coordinator wants the third plant (scripts/sketch-lint.test.mjs) in this unit as well. It is not in the lead; I recommend recording it as a new lead rather than widening G54.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor: the scout says 'the whole scripts/sketch-lint.test.mjs run gave 118 passes and 4 failures' on its scratch copy. That count depends on what went into the archive; on mine (scripts, sketches/core-loop src/design-v3/tools/tests, adr) it was 109 passes and 13 failures. The set of failing tests was identical before and after the change (14 '✖' lines each, diffed equal). The conclusion holds: the change adds no failure. The absolute counts mean nothing outside a real worktree.
- Line cites are close but not exact. The flagFiles filter lambda is at scripts/sketch-lint.mjs:2404 (the array starts at 2400). The fixture test runs from 2529 to about 2599, and the plant being replaced is lines 2558-2561. The writer should match on text, not on line numbers.

**Overlap with the unit in flight.**
- None at the file level. I checked every unmerged origin/entropy/* branch against the tip with `git diff --name-only $(merge-base) $b -- scripts/sketch-lint.test.mjs scripts/sketch-lint.mjs`: no branch touches either file.
- C25 (origin/entropy/c25-delete-forwarding-copies) changes only scripts/sketch-lint.baseline.json under scripts/ (39 files, +81/-169). This settles the scout's open question. The real-tree L26 test at scripts/sketch-lint.test.mjs:2289 asserts `raw.length > 0`, and it stays satisfied: the L26 baseline holds 33 entries and C25 removes 16, so C25 does not need to edit the test file.
- Among this round's candidates: G52 (LEAD-368) targets scripts/sketch-fast.mjs and possibly scripts/ci/node-tests.mjs. Both name scripts/sketch-lint.test.mjs only as a path string in tables or fixtures (node-tests.mjs:98-99, sketch-fast.test.mjs:2455-2479), so the files do not overlap. G53 (.agents/hooks/safety-gate.mjs), T34 (tree_bot_test and timings) and D15 (ROSTER-LOOK and hero_assets_test.gd) do not overlap either. G54 can land in any order.

**The plan the check recommends.** The scout's plan is already the smallest whole fix: one hunk in scripts/sketch-lint.test.mjs that replaces a 4-line writeFileSync with a 7-line loop, a net gain of 3 lines. Two separate writeFileSync calls would each wrap to 4 lines under oxfmt, which is more code. Dropping launch.mjs is not an option: with only the two new plants, the filters-intact run reports no scripts/ row, so deleting the whole scripts/ scan would stay green. All three plants are needed. I applied the loop exactly as the scout wrote it on a scratch copy of bf1dd2847 and checked it: oxfmt --check clean, oxlint clean, intact test passes. Each mutant on the filter lambda: A, `(file) => launchesGame.test(file.text)`, fails with the extra row 'L3 scripts/sketch-lint.mjs:1'. B, `(file) => !lintSelf.has(file.path)`, fails with 'L3 scripts/other.mjs:1'. C, `(file) => true`, fails with both. On the unchanged tip test, A and B both pass, which confirms the lead. Mutant D, dropping "scripts/sketch-lint.test.mjs" from lintSelf, still passes, and so does mutant E, narrowing launchesGame to /--flags/. Both match the scout's leave list and belong in follow-up notes, not this unit.

**What the brief must carry.**
- Base: bf1dd2847346b003f1e6c54c6ce3924333138a8e or the then-current gate tip. Confirm with `git rev-parse HEAD` before the first write. Only scripts/sketch-lint.test.mjs may change.
- The exact replacement. Replace the old text (lines 2558-2561 at the tip): `    writeFileSync(\n      path.join(tmp, "scripts", "launch.mjs"),\n      'const args = ["--flags", "--bogus=1"];\n',\n    );`. New text: `for (const [name, text] of [["launch.mjs", 'const args = ["--flags", "--bogus=1"];\n'], ["sketch-lint.mjs", 'const args = ["--flags", "--bogus=1"];\n'], ["other.mjs", 'const args = ["--bogus=1"];\n']]) { writeFileSync(path.join(tmp, "scripts", name), text); }`, formatted by oxfmt as the scout wrote it. The expected array (23 rows), the title, the mkdirSync line and every other plant stay unchanged.
- Mutant check, done by hand and reverted before commit. The sed patterns are on scripts/sketch-lint.mjs:2404. Change `(file) => !lintSelf.has(file.path) && launchesGame.test(file.text),` to `(file) => launchesGame.test(file.text),`: expect a failure naming 'L3 scripts/sketch-lint.mjs:1'. Change it to `(file) => !lintSelf.has(file.path),`: expect a failure naming 'L3 scripts/other.mjs:1'. Run `git diff --exit-code scripts/sketch-lint.mjs` afterwards to prove both mutants are reverted.
- Run the full `node --test scripts/sketch-lint.test.mjs` in the real worktree, not in an archive copy. In an archive copy, tests that need git history, the adr pages and the real tree fail for environmental reasons (13 or 4 depending on what was copied), and those failures say nothing about this change.
- Record two follow-up notes in the report, not in code. (1) Dropping 'scripts/sketch-lint.test.mjs' from lintSelf leaves this fixture green. It may be caught only by the real-tree `npm run sketch:lint`, since the real test file contains `--flags` and `--bogus=1`; I did not verify that. (2) The SMOKE_FLAGS and tuning\.gd alternatives of launchesGame are not pinned: narrowing the regex to /--flags/ stays green.
- Rule-4 checks: `npm run sketch:fast -- --base <stage>`, `node scripts/ci/node-tests.mjs --shuffle`, and oxfmt and oxlint with the scripts/ci configs. No comment added, no package.json edit, nothing a player sees changes.
