# Scope of unit G40, round 53

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G40: token-diff's stale `// lint:` pragma and batchable()'s nameless refusal (LEAD-199). LEAD-200 is left to the LEAD-170 comment slices, with no list of accepted differences.

**Why.** LEAD-199 is real and small. I checked both halves at d769d034f.
(1) Where the pragma lives: lexJsLike in scripts/token-diff.mjs (lines 365-378) still pushes a PRAGMA token for `// lint:` in .mjs/.js/.ts, and also in .gdshader/.gdshaderinc, which go through lexJsLike with allowRegex:false. The judge disagrees. MACHINE_PREFIXES in scripts/lib/comment-lines.mjs keeps `# lint:` only for .gd (reader tests/presentation_random_lint_test.gd). comment-lines.test.mjs:239 pins "// lint: is other in every kind, since no tool reads it" and asserts that only one MACHINE_PREFIXES row holds "lint:". So stripFile in scripts/strip-comments.mjs:126 refuses such a file.
(2) I proved the change on a scratch copy. Deleting the 9-line pragma branch makes strip-comments delete `// lint: keep` from a .mjs file (exit 0, file becomes "export const a = 1;\n"). A probe also showed a .gdshader holding `// lint:` goes from refused to stripped. `node --test scripts/token-diff.test.mjs scripts/strip-comments.test.mjs` gives 23/23 on the base and 21 pass, 2 fail after the change. The two failures are exactly the two tests that pin the old behaviour: token-diff.test.mjs:85 (the assertion at 111-112 that removing `// lint:` changes tokens) and strip-comments.test.mjs:275 (expects "refused pragma.mjs: stripping would change its code tokens"). Flipping those two is the planted test, and both fail on the base.
(3) The nameless message: batchable(source) in scripts/lib/godot-test-runner.mjs:177 calls codeOf(source, ".gd", "a test"), and codeOf's message is `cannot judge the comments of ${where}`. Callers (git grep -c -P '\bbatchable\(' over scripts): godot-test-runner.mjs 1, sketch-fast.mjs 2 (line 623 in commentReaders, line 2167 in canBatch), sketch-smoke.mjs 1 (line 586, where `rel` is in scope), sketch-fast.test.mjs 14, sketch-smoke.test.mjs 4. sketch-fast already builds its index through codeOfFile(rel), which names the file first, so the nameless path really surfaces through sketch-smoke.
LEAD-200 is not worth a list. I ran `node scripts/sketch-fast.mjs --comment-readers` on a git-archive scratch copy of the tip: exit 1, "18 of 1617 tests read differently", down from 19.
- 14 differ only on batch verdict (as-is false, code true), because a comment holds "warm" or "cold": beacon_open_level, bubble_gives_way, buff_ledger, call_in, hero_assets, intro_lines, lore_unlock, rivet_kit, screens_first_last, title_thump, ui_caller_bubble, ui_corner_column, ui_lore_wiring, w46_hud_findings.
- 1 differs on both batch verdict and names: panels_drop_sim loses res://tools/bot_run.gd.
- 3 differ only on names: posture_bands_swarm loses posture_sweep.gd, sitting_played_run loses bot_loops.gd, tally_look loses tally.json.
Counting with the judge, these come from 20 whole-line comments in those 18 files.
Since G22, the live picker and batchable read only code. So a difference is not a regression signal. It marks a leftover narrating comment that the CONTRIBUTING rule already forbids, and LEAD-170's remaining top-level tests slices delete exactly those. A checked-in list would add a data file, the code to read it and upkeep in every tests slice, and the slices drive it to empty anyway. Clearing the differences inside G40 is possible: `strip-comments --dry-run` on the 18 files would delete 491 lines, and `--candidates` flags 16 possible quirk lines to judge first. But that is a tests comment slice, not a Node unit. Leave it.

**Files it would change.**
- scripts/token-diff.mjs
- scripts/token-diff.test.mjs
- scripts/strip-comments.test.mjs
- scripts/lib/godot-test-runner.mjs
- scripts/sketch-fast.mjs
- scripts/sketch-fast.test.mjs
- scripts/sketch-smoke.mjs
- CONTRIBUTING.md

**Searches it ran.**
- git grep -n -P 'lint:|lexJsLike|pragma' d769d034f -- scripts/token-diff.mjs scripts/token-diff.test.mjs scripts/lib/comment-lines.mjs scripts/lib/comment-lines.test.mjs scripts/lib/godot-test-runner.mjs scripts/sketch-smoke.mjs -> PRAGMA branches at token-diff.mjs:182-186 (lexGd # smoke:/# lint:) and 369-373 (lexJsLike // lint:); comment-lines.mjs keeps only '# lint:' for .gd; comment-lines.test.mjs:239-244 pins // lint: as other in .mjs/.gdshader/.gdshaderinc; token-diff.test.mjs:85-112 pins // lint: as kept
- git grep -n -F '// lint:' d769d034f (excluding pool.tsv) -> 9 hits: CONTRIBUTING.md:41, comment-lines.test.mjs 3, strip-comments.test.mjs 1, token-diff.test.mjs 4; no // lint: in any live source file
- git grep -n 'cannot judge' d769d034f -- scripts -> comment-lines.mjs:333 (the message), comment-lines.test.mjs:404/408, sketch-fast.test.mjs:136/196; batchable passes the fixed string 'a test' (godot-test-runner.mjs:178) and sketch-fast.test.mjs:1662-1665 pins /a test: an unclosed string/
- git grep -n -P 'codeOf|batchable' d769d034f -- scripts sketches/core-loop/tools -> callers of batchable: sketch-fast.mjs:623 and :2167, sketch-smoke.mjs:586; tests sketch-fast.test.mjs 14 calls, sketch-smoke.test.mjs 4
- git grep -n -P 'token-diff|PRAGMA' d769d034f -- scripts '*.json' '*.md' ':!project-guide' -> only strip-comments.mjs imports diffTokenStreams/lexByExtension (line 126); CONTRIBUTING.md:41 documents the // lint: pragma; package.json check:token-diff
- git grep -n -F -e 'except // lint' -e 'dropping a lint pragma' -e 'cannot judge the comments of a test' d769d034f -> only the two test titles and the pool row; no doc pins the test names
- git diff 7fcfc8f36^1 7fcfc8f36 -- scripts/token-diff.mjs -> G38 changed only parseTokenDiffArgs (flagValue for --base/--root); the lexer is untouched, so no conflict
- node scripts/sketch-fast.mjs --comment-readers on a git-archive scratch copy of d769d034f -> exit 1, 'comment readers: 18 of 1617 tests read differently once their comments are gone'
- node scripts/strip-comments.mjs --dry-run / --candidates on the 18 differing tests (scratch) -> would delete 491 lines in 18 files, 16 quirk candidates
- scratch probe of stripFile after deleting the lexJsLike pragma branch -> pragma.mjs and a .gdshader holding // lint: now strip; a .gd with a trailing '# smoke:' on line 1 is still refused (lexGd keeps it as PRAGMA, the judge calls it other); no such trailing or indented '# smoke:' in any .gd under sketches/core-loop in lines 1-5
- grep of the eight in-flight briefs (C15, B12, W12, T19, K6, B13, G39, T20) for the G40 files and the 18 differing tests -> none owns any of them; sketch-fast.mjs and token-diff.mjs appear there only under the landed G33 and G38
- pool rows LEAD-308/190/309/227/277/218/310/311 -> D9, V10, T21 and C17 touch stage pages, tests/unit/*_case.gd, park_props, scripts/lib/git.test.mjs, scripts/gate/display-run*, run_state; no file overlap with G40

**Parts.**
- **Drop the // lint: pragma from lexJsLike.** In scripts/token-diff.mjs lexJsLike, in the `//` comment branch, delete the `body` slice, the `/^\s*lint:(.*)$/` match and the PRAGMA push, so the branch only skips to the end of the line. Keep prevCodeToken's PRAGMA skip, because the shebang PRAGMA (the `text.startsWith("#!")` needle that comment-lines' `#!` row names) still exists. Keep normalizePragma, which lexGd still uses. lexGd is unchanged.
- **Flip the two tests that pin the old pragma (planted).** scripts/token-diff.test.mjs:85: retitle to say // lint: is stripped like any other line comment. The assertion at 111-112 becomes `changed === false` for removing `// lint: keep this`. Add the same check through lexJsLike(..., { allowRegex: false }) for a shader line with `// lint:`. scripts/strip-comments.test.mjs:275: keep the token-guard refusal case but give it an input where the lexer and the judge still disagree, a .gd file whose line 1 is `var x := 1 # smoke: solo` (verified on scratch: still refused). Add a case where `// a header\nexport const a = 1; // lint: keep\n` in pragma.mjs strips to `export const a = 1;\n` with exit 0 and the lines `pragma.mjs 2` and `total .: deleted 2 in 1 of 1 files` (verified on scratch). Both new assertions fail on the base.
- **Name the file in batchable's refusal.** scripts/lib/godot-test-runner.mjs: `export function batchable(source, test) { return batchableText(codeOf(source, ".gd", test)); }`. codeOf's own default ("the text") covers the one-argument test calls, so nothing new is added. Pass the path at every caller: sketch-fast.mjs:623 `batchable(files.get(test), test)`, sketch-fast.mjs:2167 `batchable(sourceOf(sketchDir, row.test), row.test)`, sketch-smoke.mjs:586 `batchable(source, rel)`. sketch-fast.test.mjs:1662-1665: call it with "tests/x_test.gd" and expect /cannot judge the comments of tests\/x_test\.gd: an unclosed string/. On the base this fails, because the message says 'a test'.
- **Docs line.** CONTRIBUTING.md:41 (the check:token-diff row): drop ", and `// lint:`" so the row says it normalizes `# smoke:` (lines 1-5) and `# lint:` pragmas. CONTRIBUTING.md is not in scripts/ci/dated-records.json. Run check:docs and check:project.
- **LEAD-200: leave to LEAD-170 (records only, no writer code).** No list and no code. The Gate's records should note on LEAD-200 (or fold it into LEAD-170) the measurement at d769d034f: 18 of 1617 tests, the names listed in 'why', from 20 whole-line comments. They clear when the top-level tests comment slices of LEAD-170 strip those files. The slice that takes the last of them can tighten sketch-fast.test.mjs's CLI test (line 220, `run.status === (differ === 0 ? 0 : 1)`) to `run.status === 0`, which gives a guard with no list.

**Left, with reasons.**
- LEAD-200's accepted-differences list: it adds a data file, a reader and upkeep in every tests slice, for a tool whose differences are no longer regressions (the live picker and batchable read only code since G22). LEAD-170's slices take the count to 0, and then a one-line test tightening gives the guard.
- Stripping the 18 differing tests inside G40: 491 lines and 16 quirk candidates in 18 test files is a LEAD-170 tests slice, not a Node unit.
- lexGd keeps a trailing or indented `# smoke:` in lines 1-5 that isSolo (SOLO_MARKER /^#\s*smoke:\s*solo\b/ at column 0) and the judge (head 5, column 0) never read. It is the same class of drift but has no instance in the tree, and it is now the only natural input left for strip-comments' token-guard refusal test. Record it as a new lead rather than fix it here; if it is ever fixed, the refusal test needs another input.
- The --comment-readers mode itself: once LEAD-170 finishes, raw and code readings are identical by construction, so the mode becomes a delete candidate for that slice's brief (rule 4 forbids G40 deleting it).

**Done looks like.** Done means all of the following, and no file under sketches/ changes, so scripts/sketch-lint.baseline.json is untouched:
- lexJsLike emits no PRAGMA for `// lint:` in any JS-like or shader kind, so strip-comments deletes a `// lint:` comment from a .mjs or .gdshader file instead of refusing it.
- token-diff.test.mjs and strip-comments.test.mjs assert the new behaviour and fail on the base.
- strip-comments still has a test proving the token-guard refusal, with a .gd trailing `# smoke:` input.
- batchable(source, test) names the file in its refusal; all three callers (sketch-fast.mjs:623 and :2167, sketch-smoke.mjs:586) pass the path; sketch-fast.test.mjs pins the named message and fails on the base.
- CONTRIBUTING.md:41 no longer lists `// lint:` as a pragma.

**Focused tests.**
- node --test scripts/token-diff.test.mjs scripts/strip-comments.test.mjs scripts/lib/comment-lines.test.mjs scripts/sketch-fast.test.mjs scripts/sketch-smoke.test.mjs
- npm run sketch:fast -- --base origin/entropy/gate (one plain call; Node-only change, so it runs the lint, docs check and the Node tests reached)
- npm test; node scripts/ci/format-changed.mjs --base origin/entropy/gate; npm run lint:js
- npm run check:docs; npm run check:project (CONTRIBUTING.md changed)

**Risks.**
- Flipping strip-comments.test.mjs:275 as written would remove the only test of the token-guard refusal branch (strip-comments.mjs:126). The writer must keep a refusal case with the `.gd` trailing `# smoke:` input, or reviewers will rightly call it a weakened test.
- sketch-fast.test.mjs is large and changes often (G38 just edited it). Only lines 1662-1665 change, so a merge conflict is unlikely; no in-flight unit owns it.
- The --comment-readers CLI test (sketch-fast.test.mjs:206) runs on the real tree. G40 does not change its result, but a unit landing alongside that adds a test comment with 'warm'/'cold' raises the count. It still passes, since it asserts status === (differ ? 1 : 0).
- CONTRIBUTING.md is shared, and every brief names it for 'Editing conventions'. G40 edits only line 41 (the token-diff row), so a textual conflict is unlikely.

**Not settled.**
- Whether the Gate wants LEAD-200 marked folded into LEAD-170 or kept open with the 18-test list. This is a records call, not writer work.
- Whether the trailing `# smoke:` drift in lexGd should become a new lead. I found no instance in the tree, and it doubles as the refusal test's input.
- Overlap with D9, V10, T21 and C17: none at the file level. I judged this from their pool rows and the files their leads name, not from their scope pages. G40 can land in any order with them.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- None that change the plan. Small precision points: (a) sketch-fast.mjs:623 (commentReaders) can never surface the refusal from batchable. `read(indexFromFiles(files))` runs codeOfFile(rel) first on every file and throws a message that already names the file. sketch-fast.test.mjs:196 pins that message. :2167 (canBatch) sits behind an index that codeOfFile also built, so it is only reachable in a defensive sense. Passing the path at those two callers keeps the signature uniform and adds no new behaviour; only sketch-smoke.mjs:586 actually shows the refusal without a name. (b) batchable is also re-exported from sketch-fast.mjs:72 and sketch-smoke.mjs:80. sketch-smoke.test.mjs calls it as smoke.batchable(...) with one argument at :1936-1940 (4 calls). They stay valid, because the second argument is optional and codeOf falls back to 'the text'.

**Overlap with the unit in flight.**
- None. G40 owns scripts/token-diff.mjs, scripts/token-diff.test.mjs, scripts/strip-comments.test.mjs, scripts/lib/godot-test-runner.mjs, scripts/sketch-fast.mjs, scripts/sketch-fast.test.mjs, scripts/sketch-smoke.mjs and CONTRIBUTING.md:41. Among the in-flight briefs, these files appear only under G38, which has landed (merge 7fcfc8f36, which changed only parseTokenDiffArgs). T19's brief says 'Do not touch scripts/sketch-fast.mjs'. Every brief cites CONTRIBUTING.md only for 'Editing conventions'. T19 adds a machine-read `# fast-lane sources:` header to tests/sound_own_recipes_test.gd; the judge keeps that header, so it does not change the --comment-readers count.
- Other candidates this round: the pool rows of D9 (LEAD-310/311: park stage pages, src/core/lore_rows.gd, alpha_defs.gd, tests/unit/code_citations_case.gd), V10 (LEAD-308/190: tests/unit/world_reach_ins_case.gd, park_props.gd, park_props_test.gd), T21 (LEAD-309/227: scripts/lib/git.test.mjs, scripts/gate/display-run.mjs and its test, scripts/water-flow-stills.mjs, picture-proof.md) and C17 (LEAD-277/218: run_state) name no G40 file. They can land in any order.

**The plan the check recommends.** The scope's plan stands; I found nothing that leaves less code. One optional trim: thread the path only into sketch-smoke.mjs:586, the only caller where the refusal without a name can actually show. I would still keep all three callers for one uniform signature, since each is a one-token edit. Do not simplify prevCodeToken or delete normalizePragma. prevCodeToken's PRAGMA skip still serves the shebang token at index 0; without it, a regex on the line after `#!` would lex as division. lexGd still uses normalizePragma. Do not also fix the lexGd drift on a trailing or indented `# smoke:` inside G40. That drift is now the only natural input for strip-comments' token-guard refusal test, so record it as a lead instead.

**What the brief must carry.**
- Verified on a scratch copy (git archive of d769d034f, scripts + package.json): `node --test scripts/token-diff.test.mjs scripts/strip-comments.test.mjs` gives pass 23 / fail 0 on the base. After deleting the 9-line `// lint:` branch in lexJsLike (token-diff.mjs:367-375: the body slice, the pragmaMatch and the PRAGMA push), it gives pass 21 / fail 2. The two failures are exactly 'lexJsLike handles templates, regex vs division, and strips // and /* */ except // lint:' (token-diff.test.mjs:85, assertion :111-112) and 'a strip that would change code tokens, such as dropping a lint pragma token-diff keeps, is refused' (strip-comments.test.mjs:275). Both titles must be retitled, because each names the old behaviour.
- Verified with the strip-comments CLI on scratch after the change: pragma.mjs (`// a header\nexport const a = 1; // lint: keep\n`) prints `pragma.mjs 2` and becomes `export const a = 1;\n`. A .gd file `var x := 1 # smoke: solo\nextends SceneTree\n` prints `refused t.gd: stripping would change its code tokens` and exits 1. Put each case in its own temporary folder so the expected output lines stay exact. A probe of lexGd/codeOf showed that an indented `\t# smoke: solo` on lines 1-5 also still disagrees. A trailing `# lint:` in a .gd file does not (the judge's `# lint:` row has no head, so it is machine at any column, which matches lexGd and presentation_random_lint_test's `ends_with("# lint: ")`). A .gdshader `// lint:` no longer disagrees.
- Keep the shebang code in lexJsLike exactly as it is. MACHINE_PREFIXES' `#!` row in scripts/lib/comment-lines.mjs names reader scripts/token-diff.mjs, fn lexJsLike, needle `text.startsWith("#!")`. Keep normalizePragma and prevCodeToken too.
- No comment may be added under scripts/. comment-lines.test.mjs's 'every comment left in the scripts is one the judge keeps' enforces this. That test runs `git ls-files`, so it fails in a non-git scratch archive (status 128); run it in the writer's worktree only.
- The new strip-comments refusal case depends on the lexGd trailing/indented `# smoke:` drift: lexGd keeps any `# smoke:` on lines 1-5 at any column, but the judge requires column 0. The brief must say this so the reviewer does not read it as a weakened test, and the Gate should record the drift as a new lead noting that fixing it needs another refusal input. Live instances at the tip: `git grep -n -P '(\S.*#\s*smoke:|^\s+#\s*smoke:)' d769d034f -- '*.gd'` filtered to lines 1-5 gives 0. `git grep -n -F '// lint:'` over .gdshader/.gdshaderinc/.mjs/.js/.ts (excluding the test files) gives 0.
- batchable(source, test): pass `rel` at sketch-smoke.mjs:586, `test` at sketch-fast.mjs:623 and `row.test` at sketch-fast.mjs:2167. Change sketch-fast.test.mjs:1662-1665 to pass 'tests/x_test.gd' and expect /cannot judge the comments of tests\/x_test\.gd: an unclosed string/. The other one-argument calls (14 in sketch-fast.test.mjs, 4 in sketch-smoke.test.mjs) stay as they are. Only one other file pins a 'cannot judge' message: comment-lines.test.mjs:404/408, which already pins 'the text' and a named path. Both are unaffected.
- CONTRIBUTING.md:41 currently reads '...while normalizing `# smoke:` (lines 1-5), `# lint:`, and `// lint:` pragmas.' Change it to '`# smoke:` (lines 1-5) and `# lint:` pragmas.' CONTRIBUTING.md is not in scripts/ci/dated-records.json (0 matches). No other .md/.json/skill page names `// lint:` or quotes this row; structure-sweep/scripts.md:25 describes token-diff without the pragma, so it stays.
- LEAD-200: no writer code. The Gate records the measured 18 of 1617 (down from 19) against LEAD-170 (still open, with the top-level tests slices left after T11). It also notes that the slice clearing the last of them tightens sketch-fast.test.mjs's CLI assertion (the `run.status === (Number(total[1]) === 0 ? 0 : 1)` line, about :220) to status 0.
