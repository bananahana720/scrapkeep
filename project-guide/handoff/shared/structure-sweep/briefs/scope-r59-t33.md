# Scope of unit T33, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T33: check labels that hold a closing bracket (LEAD-356)

**Why.** The lead is right about the failure but wrong about how big it is. A check line is `[label] detail -> PASS|FAIL`, and two parsers read the label differently. `failedChecks` in scripts/known-failing.mjs uses `/^\[(.+?)\] .*-> FAIL\b/`, which stops at the first `] `. `failingChecks` in scripts/sketch-fast.mjs uses `/^\s*\[([^\]]+)\]/`, which stops at any `]`. So any label that holds brackets gets cut short.

Static scan of 9971417d3: 34,262 label call sites in sketches/core-loop/tests. 40 of them have `]` inside a string literal, across 23 files. About 80 more build the label at run time from an Array, PackedArray, Rect2 or AABB. That figure comes from a type guess and has false positives both ways, so the full run-time set cannot be listed by reading. Examples: clutter_kit_asset_test:77 (CK-5, printed three times from a loop), enemy_winch_drone_asset_test:302 (DR-1), tripo_variants_test:154, the word_room_test Rect2 labels and park_horizon_boxes_test.

Godot prints every container balanced (`[...]`, Rect2 as `[P: .., S: ..]`). So a parser that reads the label up to the `]` that closes the opening `[` gets every one of these right with no call-site edits. Only one literal label has unbalanced brackets: table_invariants_test.gd:179, "relic %s cooldown in (0, 1]". `failedChecks` already reads it whole, and a fallback to today's lazy regex keeps that.

Renaming labels at the call sites (the lead's suggestion) is worse on every count. It touches about 60 test files and can never be shown complete. It collides with T31 (c* tests) and T32 (p* tests) on files like clutter_kit_asset_test, companion_*, challenge_dials_stage_test, park_* and pressure_rows_test. Every renamed label would also show up in sketch-fast's "checks removed" report.

Checks behind those numbers:
- `git grep -c -P 'print\("\[%s\]' 9971417d3 -- sketches/core-loop/tests`: 389 files with their own printer (394 lines).
- `git grep -l -P 'support/t\.gd' 9971417d3 -- sketches/core-loop/tests`: 1086 files.
- `git grep -n -P '(?:check|eq|near|report)\w*\((?:[^"]*,\s*)?"[^"]*\][^"]*"' 9971417d3 -- sketches/core-loop/tests`: 41 lines in 24 files.
- KNOWN-FAILING.tsv: no check-column entry holds a bracket, so ledger matching does not change.
- scripts/lib/fast-diff-checks.mjs `checkLabels`/`removedChecks` (the "removed-check report" the lead names) reads string literals from test source, not printed output. Brackets do not break it and it stays as it is.

Prototype in scratch: a balanced reader with the lazy-regex fallback returned the whole label for the CK-5 shape, the `(0, 1]` label, a Rect2 label, and `[pin within 2 s] got [1, 2] want [3] -> FAIL` (gives `pin within 2 s`).

**Files it would change.**
- scripts/known-failing.mjs
- scripts/sketch-fast.mjs
- scripts/gate/gate.test.mjs
- scripts/sketch-fast.test.mjs

**Searches it ran.**
- git grep -n -P 'failedChecks|failingChecks' 9971417d3 -- scripts sketches -> definitions known-failing.mjs:219 and sketch-fast.mjs:858; callers known-failing.mjs:238 (whatFailed), sketch-fast.mjs:1158 (godotRun) and :1193 (interpretBatchOutput); tests gate.test.mjs (5 hits) and sketch-fast.test.mjs (2 hits); known-failing.test.mjs 0
- git grep -n -P '\\[' 9971417d3 -- scripts/*.mjs scripts/**/*.mjs sketches/core-loop/tools/*.gd | grep PASS|FAIL -> only two general label readers (known-failing.mjs:228, sketch-fast.mjs:866); contact-orders-receipt.mjs:25 reads one fixed receipt form and is not affected
- git grep -c -P 'print\("\[%s\]' 9971417d3 -- sketches/core-loop/tests -> 389 files / 394 lines with their own printer (TT-07 owns moving them)
- git grep -l -P 'support/t\.gd' 9971417d3 -- sketches/core-loop/tests -> 1086 files
- git grep -n -P '(?:check|eq|near|report)\w*\((?:[^"]*,\s*)?"[^"]*\][^"]*"' 9971417d3 -- sketches/core-loop/tests -> 41 lines, 24 files (scratch scanner of the label argument: 40 labels in 23 files, 1 unbalanced: table_invariants_test.gd:179)
- git grep -n -P '\(0, 1\]' 9971417d3 -- sketches/core-loop/tests -> 1
- scratch scanner of %s arguments typed as Array/Packed*Array/Rect2/AABB or wrapped in str()/var_to_str/JSON.stringify -> 80 hits including the 3 named in the lead (clutter_kit_asset_test:77, enemy_winch_drone_asset_test:302, tripo_variants_test:154); a type guess with false positives and misses
- git show 9971417d3:project-guide/handoff/KNOWN-FAILING.tsv -> no check-column entry holds [ or ]
- git show 9971417d3:scripts/ci/dated-records.json | grep -c 'known-failing|sketch-fast|gate.test' -> 0
- git diff 9971417d3...origin/entropy/t25-tree-bot-cap-and-picks -- scripts -> sketch-fast.mjs +10 lines in PATH_RULES at line ~159 and selection-mutation.test.mjs; no change near failingChecks (858) or the imports (56); sketch-fast.test.mjs not touched

**Parts.**
- **one label reader in known-failing.mjs.** Add and export `printedLabel(line)` in scripts/known-failing.mjs. Name it `printedLabel`, not `checkLabel`, so it does not collide with `checkLabels` in scripts/lib/fast-diff-checks.mjs, which reads source labels. For a line that starts with `[`, it walks the brackets and returns the text up to the `]` that brings the depth back to zero, provided a space follows that `]`. Otherwise it returns `line.match(/^\[(.+?)\] /)?.[1] ?? null`, today's regex without the `-> FAIL` tail. In `failedChecks`, replace the regex at line 228 with `printedLabel(line) ?? \`unlabelled failing line: ${line}\``. The FAIL/PASS line filter above it stays as it is.
- **sketch-fast reads labels through the same owner.** In scripts/sketch-fast.mjs `failingChecks` (line 858), replace `/^\s*\[([^\]]+)\]/.exec(line)` with `printedLabel(line.trimStart())`. Keep its own fallback for unlabelled lines (`line.replace(/->\s*FAIL.*$/, "").trim()`), its line filter and its sort. Do not merge it into `failedChecks`: the two differ on unlabelled lines, on `-> PASS` after `-> FAIL`, and on `^FAIL` lines, and the existing test pins "plain line 3". Add `printedLabel` to the existing import from ./known-failing.mjs at line 56.
- **pin the reading.** In scripts/gate/gate.test.mjs, next to the failedChecks cases near lines 251 and 294, add one test. It feeds a CK-5-shaped line (`[CK-5 rock_a / rock_b normalized proportions [0.1, 0.2, 0.3] / [0.4, 0.5, 0.6] differ by over 15%] -> FAIL`), a Rect2-shaped label, the half-open `[relic x cooldown in (0, 1]] got 2 -> FAIL`, and `[pin within 2 s] got [1, 2] want [3] -> FAIL`, and asserts each whole label. In scripts/sketch-fast.test.mjs, add one sibling of the test at line ~909 asserting `failingChecks` returns the same whole CK-5 label. These new cases fail on the unchanged code by design: this is a parser fix. Every existing case stays unchanged and green.
- **renaming labels at the call sites.** Leave it. No label needs renaming once the reader balances brackets. The only unbalanced literal label (table_invariants_test.gd:179) already reads whole through the fallback. Renames would touch about 60 files, overlap T31 and T32, and show up as removed checks in the sketch-fast report.
- **a refusal in tests/support/t.gd or in a parser.** Leave it, and give the reasons in the pull request text. A t.gd guard would cover only the 1086 files that use t.gd, not the 389 with their own printer. It would add a branch to every check for a case that occurs zero times today (an unbalanced `]` followed by a space). A parser cannot refuse, because it cannot tell where such a label ends. The new node cases are the guard.

**Left, with reasons.**
- Rewording any test label (clutter_kit_asset_test CK-5, enemy_winch_drone_asset_test DR-1, tripo_variants_test:154, the 40 literal-bracket labels and the roughly 80 run-time ones): the balanced reader makes them parse whole, so no .gd file changes
- Guard in tests/support/t.gd check(): covers only the 1086 files that use t.gd, never fires today, and adds a branch to every check
- Merging sketch-fast's failingChecks into failedChecks: they differ on unlabelled lines, PASS-after-FAIL lines and ^FAIL lines, and the existing sketch-fast.test.mjs case pins "plain line 3". That merge would change tool output, which this sweep does not do
- scripts/lib/fast-diff-checks.mjs checkLabels/removedChecks: reads source literals and brackets do not break it, despite what the lead says
- Moving the 389 own-printer tests onto t.gd: that is TT-07, not this unit

**Done looks like.** `printedLabel` is exported from scripts/known-failing.mjs and is the only label reader used by both `failedChecks` and sketch-fast's `failingChecks`. The two old label regexes are gone (known-failing.mjs:228, sketch-fast.mjs:866). A printed label holding balanced brackets (Array, PackedArray, Rect2 or AABB values, or literal intervals like `[0.5, 2.0]`) comes back whole from both parsers. Labels without brackets, unlabelled lines and the half-open `(0, 1]` label come back exactly as before. New cases in scripts/gate/gate.test.mjs and scripts/sketch-fast.test.mjs pin this, and every existing case passes unchanged. No .gd file, ledger row or doc page changes. One plain `npm run sketch:fast -- --base origin/entropy/gate`, plus `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate` and `npm run lint:js`, all green.

**Focused tests.**
- node --test scripts/gate/gate.test.mjs
- node --test scripts/sketch-fast.test.mjs
- node --test scripts/known-failing.test.mjs
- node scripts/ci/node-tests.mjs --shuffle (Node tests that import known-failing.mjs: gate.test, sketch-fast.test, known-failing.test, sitting-producers.test, ledger-audit.test)

**Risks.**
- sketch-fast caches base runs per base tree in .git/sketch-fast/base-runs-<tree>.json, and settleBaseEntry/classifyFailure compare the stored labels with the head's. Suppose a cached base entry was written by the old parser for a test red on base with a bracket label. The first head run with the new parser could then report it as a new failing check once. This only happens when the cache entry predates the change for that same base tree. After landing, the next base tree gets a new cache file.
- File overlap with T25 (in flight): T25 owns scripts/sketch-fast.mjs, but its diff is a 10-line PATH_RULES hunk near line 159. T33 touches line ~56 (import) and line ~866, so git should merge cleanly. Land T25 first; T33's writer bases on the tip after T25, or the Gate merges after T25. T25 does not touch sketch-fast.test.mjs.
- No file overlap with T31 or T32 (they edit tests/c*.gd and tests/p*.gd; this unit edits no .gd), with C25, C26, C27 (src/), with D14 (pages) or with G51 (lint fixture sketch and sketch-lint tests). T29 edits tests/b*.gd, so no overlap.
- A label with an unbalanced `]` followed by a space ("x] y") would still be read short. There are zero today and nothing refuses one; the pull request should name this limit.
- The change alters what two tools report for bracket labels. That is a tooling fix, not a change to gameplay or to any pinned number, but the pull request text should say so for the review panel.

**Not settled.**
- I could not settle by reading that no label holding an unbalanced bracket is built at run time, for example a String argument that itself contains `[` or `]`. Only a full test run with the printed lines scanned would show it, and that is too heavy for this scope. The fallback regex keeps today's result for any such line, so nothing gets worse.
- I did not run the real node tests; I only ran a scratch prototype of the reader. The writer confirms that the new cases fail before the change and pass after it.
- Whether the coordinator wants the reader in scripts/known-failing.mjs (already imported by sketch-fast) or in scripts/lib/godot-test-runner.mjs (which owns judging test output). I chose known-failing.mjs because both callers already import from it and it adds no new import edge.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- scripts/gate/shard.mjs:974 (`whatFailed(runs)` passed into `classifyFailure`, then to `uncoveredChecks` at shard.mjs:191). This is the gate's own ledger match, and `printedLabel` changes it. The scout named only known-failing.mjs:238. Nothing breaks: KNOWN-FAILING.tsv has no check entry with `[` or `]`, and `globToRegExp` star patterns still match the longer labels. The PR text should still say the gate shard reads labels through the same path.
- scripts/sketch-fast.mjs:1165, :1178 and :1202 (`runFailure` -> `whatFailed` -> `failedChecks`). These are the known-red-on-main judgement in sketch-fast, separate from `failingChecks`. Both readers in sketch-fast change together, which is the point, but the brief should name both paths.
- Other readers of FAIL lines checked and not affected: scripts/gate/*-receipt.mjs (contact-orders, core-feel, map-standard, sitting-played, six-pilots, snag-sweep, sound-recipes, stand-ins, words-on-screen) all match fixed labels or `endsWith("-> FAIL")`. Also not affected: godot-test-runner.mjs:332/377, which counts lines, and sketch-export.mjs:118, sketch-nightly.mjs:465, tools/blender/dig_stone/verify.py and .github/workflows (no label parsing).

**Claims in the scope that are wrong.**
- The `done` line says the half-open `(0, 1]` label comes back exactly as before. That holds for `failedChecks`, not for sketch-fast's `failingChecks`. Today `/^\s*\[([^\]]+)\]/` reads the real line `[relic x cooldown in (0, 1]] 0.0 -> FAIL` as `relic x cooldown in (0, 1`. With `printedLabel` the balanced walk sees `]]`, so it falls back to the lazy regex and returns `relic x cooldown in (0, 1]`. That is a fix, but it is a change. The sketch-fast.test.mjs case should assert the whole label for this shape too, and `done` should be reworded.
- Not every non-bracket label in `failingChecks` comes back as before. A line `[a]-> FAIL` (no space after `]`) returns `a` today and `[a]` after the change: `printedLabel` needs `] ` in both branches, so it returns null and `failingChecks` falls back to its whole-line form. Zero printers in tests/ or tools/ produce this shape: `git grep -n -P '"\[%s\][^ ]'` gives 0, and `git grep -n -P '\]-> ?(FAIL|%s)'` gives 0. So it is a note for the PR text, not a blocker.
- Minor: the lead row (pool.tsv LEAD-356) names only `failedChecks` and the three test files. The "sketch-fast's removed-check report" in the computed candidate text is not in the row. The scout's correction holds: `checkLabels`/`removedChecks` in scripts/lib/fast-diff-checks.mjs read source literals and are unaffected.

**Overlap with the unit in flight.**
- T25 (in flight) owns scripts/sketch-fast.mjs. I checked its diff with `git diff 9971417d3...origin/entropy/t25-tree-bot-cap-and-picks -- scripts/sketch-fast.mjs`. It has one hunk, `@@ -159,6 +159,16 @@ export const PATH_RULES`, and no change near the import at line 56 or `failingChecks` at lines 858-871. It does not touch sketch-fast.test.mjs. The textual merge should be clean. Land T25 first and base T33 on the tip after it, or have the Gate merge T33 after T25.
- T29 (origin/entropy/t29-tests-b-comments): 129 files, all tests/b*.gd. No overlap.
- No file overlap with T31 (tests/c*.gd), T32 (tests/p*.gd), C25 (L26 reads .gd only: `lintL26(srcFiles, toolFiles)`), C26, C27 (src/), D14 (pages) or G51 (lint fixture sketch and sketch-lint tests). This unit edits no .gd file and no page.

**The plan the check recommends.** The scout's plan is the smallest whole fix, and I found nothing with less code. Renaming labels at the call sites (the lead's idea) would touch at least clutter_kit_asset_test, which T31 owns, and could never be shown complete. Folding `failingChecks` into `failedChecks` would change pinned output ("plain line 3", `>> ` lines, `^FAIL` lines, PASS-after-FAIL). A regex with nested groups would still need the lazy fallback and handles only fixed depth.

I prototyped the reader in scratch (/private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/t33probe/bin/proto.mjs): `printedLabel` (balanced walk that needs `] `, else `/^\[(.+?)\] /`) wired into both readers.
- Every existing case comes back unchanged: gate.test.mjs:173-177, :251-254 and :294-297, and sketch-fast.test.mjs:909-915.
- CK-5, a Rect2 label and `[pin within 2 s] got [1, 2] want [3]` come back whole from both readers.
- `[x [ y] d` (unbalanced open) gives `x [ y`, as before.

Re-ran searches: the 41-line / 24-file literal scan matches. The `(0, 1]` grep finds one hit, table_invariants_test.gd:179. 1086 files load t.gd.

I also scanned every string literal in tests/ and tools/ in scratch for unbalanced brackets: 29 hits. The other 28 are regexes or `]` join helpers (combat_pattern_test:111 and combat_turret_test:250 build balanced `[...]` text), not labels. So table_invariants:179 is the only unbalanced label literal.

Keep the scout's parts as written, with the fixes under must_add_to_brief.

**What the brief must carry.**
- Say outright that this unit changes what two tools report: the labels `failedChecks` and sketch-fast's `failingChecks` return for bracket labels. It is a tooling fix allowed under hard limit 1. It changes no gameplay, no pinned number and no expected value of an existing test. Work-order step 3 is reversed here: the existing cases are the pin and must pass unchanged before and after, and the new cases are meant to fail on the unchanged code. The writer runs them on base first and pastes that red into the PR.
- Correct the done line: the half-open `(0, 1]` label is unchanged only through `failedChecks`. Through `failingChecks` it changes from `relic x cooldown in (0, 1` to `relic x cooldown in (0, 1]`. Add this exact printed shape, `[relic x cooldown in (0, 1]] 0.0 -> FAIL`, to the new sketch-fast.test.mjs case as well as the gate.test.mjs one.
- Name the indirect consumers that change with it: scripts/gate/shard.mjs:974 (`whatFailed` -> `uncoveredChecks`, the gate's ledger match) and sketch-fast.mjs:1165/1178/1202 (`runFailure`). Neither needs an edit. The PR text should say both now read whole labels, and that KNOWN-FAILING.tsv has no check entry holding `[` or `]`, so no ledger row's match changes.
- Name the one other behaviour change in `failingChecks`: `[a]-> FAIL` (no space after the bracket) goes from `a` to `[a]`. No printer produces that shape today (both greps give 0). Put it in the PR text beside the existing limit that an unbalanced `]` followed by a space is still read short.
- Note in the PR text that some labels carry measured values: CK-5 holds the sorted proportions, tripo_variants_test:154 holds the two key lists, and DR-1 holds the angles. After this change, more of each value is part of the label that sketch-fast compares between base and head. A base-red test whose values differ on the head can now show a 'new failing check' more easily. The labels already held some values when cut short, so this is a note for a later lead, not part of this unit.
- Keep the sketch-fast base-run cache risk the scout named. .git/sketch-fast/base-runs-<tree>.json stores checks parsed by the old reader for the gate tip. T33's own sketch:fast run against origin/entropy/gate can call a base-red bracket-label test pr-red once. If that happens, rerun with the cache entry ignored before calling it red, and do not edit the cache by hand.
- Writer command shape: no comments added, `printedLabel` placed beside `failedChecks` in scripts/known-failing.mjs, import added to the existing line at sketch-fast.mjs:56, old regexes at known-failing.mjs:228 and sketch-fast.mjs:866 deleted in the same commit. Checks: `node --test scripts/gate/gate.test.mjs scripts/sketch-fast.test.mjs scripts/known-failing.test.mjs`, one plain `npm run sketch:fast -- --base origin/entropy/gate`, `npm test`, `node scripts/ci/format-changed.mjs --base origin/entropy/gate`, `npm run lint:js`. No docs change: GATE.md:103 already defines the check as the text 'between the square brackets of a -> FAIL line', which the new reader matches better.
