# Scope of unit G48, round 58

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G48: tests for two tooling gaps: L25 wiring (LEAD-359) and receipts name scope (LEAD-353)

**Why.** LEAD-359 is a real gap. No test runs `lintSketch` on a tree that holds an offence. The seven test calls are all `lintSketch("core-loop")` on the clean real tree, so dropping any of the three `lintL25(...)` calls or the three `lintL17(...)` calls in `lintSketch`, or emptying the src `.json` extension list, passes every test. I planted all 8 of those mutations in a scratch copy of the proposed code: the new fixture test fails on each one and passes on the unmutated code.

LEAD-353 is partly wrong in detail. The real-tree test "every name a model's spec or coverage page cites lives in one of its covered files" already fails on both mutations today. With the whole line instead of `line.slice(at)` it flags 5 extra names, such as 'run-always-ends choose'. With `text` instead of `live` it flags 14 or more, such as commit SHAs in the sync history. That protection comes from what the pages happen to contain, though, and the fixture test whose title says it "skips the sync history" catches neither mutation. Two asserts of about 8 lines tie both rules to that fixture test. I checked that each assert fails on its mutation and passes on the unchanged code.

Both parts are Node only, touch three files and change nothing a player sees or hears.

**Files it would change.**
- scripts/sketch-lint.mjs
- scripts/sketch-lint.test.mjs
- scripts/gate/model-receipts.test.mjs

**Searches it ran.**
- git grep -n -P 'L25|L17|lintSketch|export ' 0367db83 -- scripts/sketch-lint.mjs: lintL17 is defined at line 1817 and called 3 times (2138 tests .gd, 2147 tests .py/.sh, 2196 tools files with a .py/.sh/.gd extension). lintL25 is defined at 1835 and called 3 times (2161 src .gd, 2175 src .json, 2194 tools SOURCE_EXTENSIONS). lintSketch is at 2128 and called once in the script (main, 2254).
- git grep -n -P 'lintSketch' 0367db83 -- scripts/sketch-lint.test.mjs: 7 calls (lines 1104, 1546, 1564, 2021, 2161, 2203, 3105/3107). Every one is lintSketch("core-loop") filtered to one rule. The only L17 call is the real-tree check at 2203. No call uses a fixture tree.
- git grep -c -P 'mkdtemp' 0367db83 -- 'scripts/*.test.mjs' 'scripts/**/*.test.mjs': 40 or more test files use mkdtempSync. In scripts/sketch-lint.test.mjs (around line 2694) the L18 test builds tmp/sketches/core-loop/src, runs `git init` and calls lintTrackedUids("sketches/core-loop", tmp). That is the fixture pattern to copy, and the `repoRoot = root` default parameter it uses is the precedent for the same parameter on lintSketch. No test builds a whole fixture sketch for lintSketch.
- git grep -c/-o -P '[\w/.-]*\.md(?::|#L)\d+' 0367db83 over the file kinds L25 skips: 0 hits in src .tscn (5 files, 79 KB), .tres (30, 55 KB) and .gdshader (10, 24 KB), in tools .json (19, 428 KB) and tools .md (22), and in tests .json (24). Tests .gd have 8 hits on 3 lines, all in tests/unit/code_citations_case.gd, which plants pointers on purpose.
- git grep -n -P 'citedNames|Sync history' 0367db83 -- scripts/gate/: citedNames is defined at model-receipts.mjs:430. The test uses it at lines 239 (unhomedNames) and 263-272 (fixture test).
- git grep -n -P '\bL25\b' 0367db83 outside sketch-lint: only the D12 records (STRUCTURE-SWEEP.md:409, units.tsv:213, pool.tsv:578). D12's wording, 'in src or tools', stays true if L25 is widened, so no doc edit is needed.
- Pool rows for the other candidates (LEAD-163 and LEAD-173 for G50, LEAD-355 for G47): to check for file overlap.

**Parts.**
- **1. lintSketch takes a repository root (scripts/sketch-lint.mjs).** Change `export function lintSketch(sketch)` to `export function lintSketch(sketch, repoRoot = root)`. Inside it: `directory = path.join(repoRoot, "sketches", sketch)`, `findings.push(...lintTrackedUids(relative, repoRoot))`, and the scripts scan for flagFiles becomes `sources(path.join(repoRoot, "scripts"), SOURCE_EXTENSIONS, repoRoot)`. The private helper `function sources(directory, extensions)` becomes `sources(directory, extensions, repoRoot = root)` and uses `path.relative(repoRoot, entry.full)`. Pass repoRoot at all 6 `sources(...)` calls in lintSketch. Leave the main() `--layers` call, which keeps the default. This widening only serves the test, but it follows the precedent already in this file: lintTrackedUids(relative, repoRoot = root), readBaselineAt({cwd = root}) and renamesSince({cwd = root}). No caller moves, because the default keeps main() and the 7 test calls unchanged. I rejected three alternatives. A temporary sketch under the real sketches/ folder would write into the repository while tests run. A copy of the scripts/ tree in a temp folder would also need game-defs.mjs's reads of the core-loop source. Splitting lintSketch into read and dispatch would add a layer. In a scratch copy, lintSketch("core-loop") returned the same per-rule counts before and after this change, and scripts/sketch-lint.test.mjs gave 113 passes and 1 failure on both versions. The failure is a test that fails in the scratch copy only and is unrelated to this change.
- **2. Widen L25 to src .tscn, .tres and .gdshader and to tools .json (scripts/sketch-lint.mjs).** Change the src data loop to `sources(path.join(directory, "src"), new Set([".json", ".tscn", ".tres", ".gdshader"]), repoRoot)`, which adds no lines. Add one loop after `toolFiles`: `for (const file of sources(path.join(directory, "tools"), new Set([".json"]), repoRoot)) findings.push(...lintL25(file.path, file.text));`. Do not add .json to SOURCE_EXTENSIONS, because that would feed JSON to L3, L13, L17 and lintPreloadedTestSupport. The tree has 0 hits for all four kinds, so the widening adds no findings and needs no baseline change; the files it adds come to about 590 KB. This part is optional: if the writer drops it, also drop the four matching fixture files and expected rows in part 3.
- **3. Fixture sketch test (scripts/sketch-lint.test.mjs).** Add one test, "lintSketch runs L25 on src code and data and on tools, and L17 on tests and tools scripts", placed after the L25 test at about line 2207. It uses mkdtempSync(os.tmpdir()) and a `put(rel, text)` helper that writes under tmp/sketches/fixture.

Fixture files:
- `src/movement/tuning.gd`: parseTuning throws unless it finds both a FLAGS name and a row key, so the file holds `const FLAGS := {\n\t"seed": 0,\n}\nconst ROWS := [{"key": "speed"}]\n`.
- One `PARK.md:7x` pointer each in src/pointer.gd, src/pointer.json, src/pointer.tscn, src/pointer.tres (on line 2) and src/pointer.gdshader.
- `/home/andrew/...` in tests/home_test.gd, tests/home.py and tests/home.sh.
- tools/home.py holds both a home path and a .md pointer.
- tools/pointer.json holds a pointer.

Then run `git(["init","-q"], {cwd: tmp})`, which lintTrackedUids needs, filter `lintSketch("fixture", tmp)` to L17 and L25, map each finding to `${rule} ${path}:${line}`, sort, and deepEqual against these 11 rows:
- L17: tests/home.py:1, tests/home.sh:1, tests/home_test.gd:1, tools/home.py:1
- L25: src/pointer.gd:1, .gdshader:1, .json:1, .tres:2, .tscn:1, tools/home.py:1, tools/pointer.json:1

Clean up with rmSync in `finally`. A sketch name other than core-loop skips the NAMES.md, bindings.gd and batch-driver reads, and all six L17 and L25 calls run for any sketch name. I ran this exact test in scratch: it passed on the proposed code, and failed on each of 8 planted mutations (each of the 4 lintL25 calls and 3 lintL17 calls replaced by `void 0;`, and the src data extension set emptied).
- **4. citedNames scope asserts (scripts/gate/model-receipts.test.mjs).** In the test "the name check fails on a name no covered file holds, skips the sync history ...", add two asserts right after `assert.deepEqual(citedNames(listed), ["gone_public", "screen_key"]);`:
- `assert.deepEqual(citedNames("`before_path` in `sketches/core-loop/src/game.gd`: `screen_key`\n"), ["screen_key"]);`
- `assert.deepEqual(citedNames("`screen_key`\n\n## Sync history\n\n`sketches/core-loop/src/game.gd`: `moved_public`\n"), []);`

No existing expectation changes. In scratch, on the unchanged code the test passed. With `line.slice(at)` replaced by `line`, it failed, returning before_path. With `live.split` replaced by `text.split` in the `cited` line, it failed, returning moved_public. model-receipts.mjs itself is not changed.

**Left, with reasons.**
- Do not widen L25 to tests .gd. The only hits are the deliberate planted pointers in tests/unit/code_citations_case.gd (3 lines, 8 matches), so it would need an exemption, and tests are not code a page cites.
- Do not widen L25 to tools .md. Those are docs, not code or data. Stale pointers in pages are D13's domain, and tools/matchup_lab.md belongs to in-flight C22.
- Do not widen the L25 regex to a capital L form (`.md:L12`) or the prose form 'line 12'. The prose form gives false positives in ordinary text, and no hit is known.
- Leave the third part of LEAD-353 (dotted or called names after a covered path, such as `profile.earn` and `flow.physics_step`, are unchecked) for its own unit. Widening citedNames changes what the real-tree name test checks and may surface real misses that need page edits; that is not test-only work. Keep LEAD-353 open with that remainder.
- Do not edit model-receipts.mjs or any lint rule body.
- Do not edit pool.tsv, units.tsv or STRUCTURE-SWEEP.md. The Gate writes those records.

**Done looks like.** - scripts/sketch-lint.mjs: lintSketch(sketch, repoRoot = root) and sources(..., repoRoot = root) are in place, and L25 also reads src .tscn, .tres and .gdshader and tools .json.
- scripts/sketch-lint.test.mjs: a new fixture-sketch test pins all 3 L25 call sites, all 3 L17 call sites and the widened file kinds (11 exact rows). In the PR text the writer shows it failing on at least two planted mutations: a dropped lintL25 call and an emptied src data set.
- scripts/gate/model-receipts.test.mjs: the fixture test has two new asserts, one for a name before the src path on its line and one for a public name in `## Sync history`, each shown failing on its planted mutation.
- `npm run sketch:lint` passes with no baseline change.
- The checks named below pass.
- No other file changes.

**Focused tests.**
- node --test scripts/sketch-lint.test.mjs
- node --test scripts/gate/model-receipts.test.mjs
- npm run sketch:lint
- npm test
- node scripts/ci/format-changed.mjs --base origin/entropy/gate
- npm run lint:js
- npm run sketch:fast -- --base origin/entropy/gate (one plain call)

**Risks.**
- File overlap with G49 and G50. G49's new lint rule and G50's widening of L23 (LEAD-163 and LEAD-173) will almost certainly edit lintSketch in scripts/sketch-lint.mjs and add tests to scripts/sketch-lint.test.mjs. I did not read their plans, so this is inferred from the pool rows. Land G48 first: it is small, and G49 and G50 can then add their own rule's offence to the fixture sketch instead of building a second fixture.
- No overlap with in-flight T25 (it owns scripts/sketch-fast.mjs and scripts/ci/selection-mutation.test.mjs) or C22. C22 owns tools/matchup_lab.md, which the plan leaves out of L25 on purpose. No overlap with T29, T30, G47, C24 or D13; G47 works in tests/support/source_scan.gd.
- Prettier will rewrap the long sources(...) lines. The writer must run format-changed.
- The fixture test runs `git init` in a temp folder, the same as the existing L18 test. It strips GIT_DIR through cwdDecidesRepository, so it is safe under the pre-push hook.

**Not settled.**
- I could not see G49's or G50's own plans, so the overlap is inferred from their pool leads and titles, not confirmed.
- The one failing scripts/sketch-lint.test.mjs test in scratch ("only the shared helper decides whether a script is the one being run") failed the same way before and after the change. I took it to be the scratch copy's partial tree and did not confirm that it passes in a full checkout.
- Whether the Gate wants part 2 (the L25 widening) in this unit or only the wiring test: it is optional, and dropping it removes 4 fixture files and 4 expected rows.
- The scratch copy and probe scripts are at /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g48: the fixture test is scripts/g48-fixture.test.mjs there, and patch359.mjs, patch353.mjs and mut.mjs are in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- The 'leave' reason for tests .gd is wrong: tests .gd do not hold only 8 hits on 3 lines in tests/unit/code_citations_case.gd. `git grep -n -P '[\w/.-]*\.md(?::|#L)\d+' 0367db83 -- 'sketches/core-loop/tests/*.gd'` prints 57 lines in 48 files (65 matches). Almost all are in comments, such as boss_dress_test.gd:18 `w10-arenas.md:33` and highdraft_light_test.gd:88 `PARK.md:629`. Only code_citations_case.gd:68 is outside a comment. Seven of the files start with b or r (boss_dress, bot_chain_hand, build_synergy, burden_parts, burden_sweep, relay_charge, restart_latency), so T29 and T30 strip those comments. The conclusion still holds: do not widen L25 to tests .gd. Widening would add about 57 offences and need a baseline, or wait for the comment strips. The reason in the brief must be corrected.
- Minor: the src extension census also has 1 `.gdshaderinc` (and tools has 1). Part 2 widens to `.gdshader` but leaves `.gdshaderinc` out with no reason given. Both have 0 hits.

**Overlap with the unit in flight.**
- None with T25. G48 does not touch scripts/sketch-fast.mjs or scripts/ci/selection-mutation.test.mjs, and nothing in them depends on lintSketch's signature.
- None with C22. G48 leaves tools/matchup_lab.md, tools/power_read.gd and tools/attack_sheet_core.gd alone, and L25 is not widened to tools .md.
- Same files as candidate G49 (a new lint rule for one-line forwarding copies). It will almost certainly edit lintSketch in scripts/sketch-lint.mjs and add tests to scripts/sketch-lint.test.mjs. Land G48 first, so G49 can plant its own offence in the fixture sketch.
- Possibly the same file as G50. If it moves src/world/camp_hub.gd, it edits the L6 light-owner list at scripts/sketch-lint.mjs:310. If it widens L23 past core, it edits the `lintL23(srcFiles)` call inside lintSketch. Those hunks differ from G48's (lines 2119-2215), so the risk is a rebase, not a logic conflict. Land G48 first.
- Possibly the same file as G47, only if G47 picks LEAD-355's 'scan' option as a Node lint rule rather than typing the parameter in tests/support/source_scan.gd.
- No overlap with T29, T30, C24 or D13. D13 edits design pages, and none of the files G48 touches is listed in scripts/ci/dated-records.json (0 `scripts/` entries).

**The plan the check recommends.** The scout's plan holds, and I found no plan with less code that is also coherent.

I weighed one smaller variant: keep `sources()` root-relative and pass repoRoot only for `directory`, the scripts dir and lintTrackedUids. That changes 3 lines instead of about 9. But the fixture findings would then carry `../../../../var/...` paths that do not match `relative`, so the test would have to rebuild paths. Rejected.

Running lintSketch on a relative sketch name that escapes `sketches/` fails, because lintTrackedUids runs `git ls-files` from the real root on a path outside the repository. So a repoRoot parameter is needed. It follows the precedent already in the file: `lintTrackedUids(relative, repoRoot = root)`, `readBaselineAt({cwd = root})` and `renamesSince({cwd = root})`.

Part 2 (widening L25) is cheap. Measured in scratch, lintSketch took 1547-1556 ms after the change against 1537-1679 ms before, and `sketch:lint` runs in the pre-push hook. If it is kept, add `.gdshaderinc` to the src set. Dropping it is acceptable if the Gate wants the least code.

Verified independently in a fresh scratch archive of 0367db83 with scripts/sketch-lint.mjs patched (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g48sk):
- Per-rule lintSketch("core-loop") counts are identical before and after.
- scripts/sketch-lint.test.mjs gives 113 passes and 1 failure on the patched copy. The failure is "walked only 194 tracked .mjs, .cjs and .js files": the scratch copy is not a full tree, so the failure is unrelated to the change.
- The fixture test passes, and fails on each of the 3 planted lintL25 call drops.
- The two citedNames asserts pass on the unchanged code. They fail with ['before_path','screen_key'] when `line.slice(at)` becomes `line`, and with ['moved_public'] when `live.split` becomes `text.split`.
- The real-tree test "every name a model's spec or coverage page cites…" also fails on both citedNames mutations, as the scout said.

**What the brief must carry.**
- Correct the reason for not widening L25 to tests .gd. There are about 57 comment pointers in 48 test files, removed over time by the comment-strip units (T29 and T30 take 7 of them), plus the planted ones in code_citations_case.gd. It is not '3 lines only'.
- If part 2 is kept, add `.gdshaderinc` to the src data set: 1 src file, 0 hits. Otherwise state why it is left out.
- `sources()` walks the disk, not `git ls-files`, so untracked data files in a local checkout get linted too. This is already true for .gd and .py. I found 0 ignored or untracked .json, .tscn, .tres or .gdshader files under src or tools in the main checkout, so this needs no action, only awareness.
- The fixture test's `/home/andrew/` literals are fine only because scripts/godot-home.test.mjs scans non-test scripts. Keep them in scripts/sketch-lint.test.mjs and nowhere else.
- Everything the test needs is already imported in scripts/sketch-lint.test.mjs: `git` from ./lib/git.mjs, plus mkdirSync, mkdtempSync, rmSync, writeFileSync, os and path. Add no new import.
- Run node scripts/ci/format-changed.mjs: prettier will rewrap the `put("src/movement/tuning.gd", ...)` line and the longer `sources(...)` calls.
- Land order: G48 before G49 (and before G50 or G47 if either touches scripts/sketch-lint.mjs). Later lint units add their offence to the fixture sketch instead of building a second one.
- Keep LEAD-353 open for the dotted and called names remainder (`profile.earn`, `flow.physics_step`). Record in the PR that the real-tree name test already catches both citedNames mutations today, and that the new asserts tie each rule to the fixture rather than to the pages' current content.
