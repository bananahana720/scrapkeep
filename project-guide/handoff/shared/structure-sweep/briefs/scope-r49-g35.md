# Scope of unit G35, round 49

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G35: pre-push hook stderr and options (LEAD-281, LEAD-253). Node only: scripts/hooks/pre-push.mjs and scripts/hooks/pre-push.test.mjs at b248c795db43245273c6e56cfbaea22086f33062.

**Why.** Both findings hold in the code. LEAD-281: running the hook test at the tip passes 31 of 31 tests and prints 4 stray lines to stderr, 2 for each reason. Two come from the test at line 737 ("the default-branch base of a landing push fails..."), which calls mainBase without errLog at lines 746 and 770. Two come from gatePushPasses (lines 773-785), which calls pushedChanges, and pushedChanges (line 175) passes only { cwd, spawn } on to mainBase (line 183). The second half also holds. With origin/HEAD pointing at origin/main and refs/remotes/origin/main deleted, git 2.56.1's `git for-each-ref refs/remotes/` drops the broken symref without a word and exits 0. remoteBranches then sees no defaults, and mainBase (line 139) gives "the remote names no default branch (git remote set-head origin --auto)", which is the wrong cause and the wrong fix. In that state `git symbolic-ref -q refs/remotes/origin/HEAD` still prints refs/remotes/origin/main and exits 0; with no origin/HEAD it exits 1 and prints nothing. LEAD-253: executeHookPlan's `dated = () => ({ ok: true, ranLabels: [] })` (line 337) means a caller that leaves `dated` out silently skips the dated-records check. The only caller is the hook's own main (lines 523-530), and no test pins that it passes `dated`, because the spawned-hook tests send empty input and get no labels. I built the whole plan in a scratch copy: 42 lines added and 7 removed across the two files. All 31 tests pass and stderr is empty (0 lines). I then broke the change on purpose to check that each new test catches it. With main's `dated:` removed, 2 spawned-hook tests fail. With the errLog pass-through removed, 2 gatePushPasses tests fail. It is a small change for one writer that removes noise from every `npm test` and pins a check that could otherwise be skipped without anyone noticing.

**Files it would change.**
- scripts/hooks/pre-push.mjs
- scripts/hooks/pre-push.test.mjs

**Searches it ran.**
- git -C <probe> grep -n -P 'pushedChanges|executeHookPlan|runDatedRecords|\bmainBase\(' b248c795d -- ':!scripts/hooks/pre-push.mjs' ':!scripts/hooks/pre-push.test.mjs' -> 1 hit, the pool row LEAD-281 only: these four exports have no callers outside the hook and its test
- git -C <probe> grep -n -P 'pre-push\.test|hooks/pre-push' b248c795d -- scripts/ci tests 'scripts/*.mjs' -> 2 hits: scripts/ci/affected.test.mjs:8 imports planHookChecks only (left as is), and scripts/lib/git.test.mjs:377 names the file inside a message string
- git -C <probe> grep -n -P 'set-head|names no default branch|did not compare' b248c795d -- . ':!scripts/hooks' -> 1 hit (the pool row): no doc or page quotes the hook's messages, so no Markdown edit is needed
- git -C <probe> log --oneline b248c795d..origin/entropy/gate -- scripts/hooks -> empty: no newer hook change on the integration branch. G33, which owned both files, landed at 493db2510
- In-flight briefs (C15, B11, V8, K3, D7, T16) on origin/entropy/briefs: scripts/hooks/pre-push(.test).mjs appears only in C15's and B11's lists of what G33 owned, and G33 has landed. No in-flight unit owns either file
- git -C <probe> show b248c795d:scripts/hooks/pre-push.test.mjs | grep -n -P 'executeHookPlan\(|runPushed\(|dated:' -> 9 direct executeHookPlan calls without `dated` (lines 260, 295, 358, 366, 373, 383, 390, 408, 473 inside runPushed) plus the stand-in script at 1101; 3 runPushed calls already pass `dated` (523-534)
- Scratch run of `node scripts/hooks/pre-push.test.mjs` at the tip: 31 pass; stderr had 2x 'it has no single merge base with refs/remotes/origin/main' and 2x 'the remote names no default branch'
- Scratch git probe (git 2.56.1): after `git update-ref -d refs/remotes/origin/main`, `git for-each-ref refs/remotes/` prints nothing and exits 0 (a glob pattern does the same; an exact pattern only warns 'ignoring dangling symref'); `git symbolic-ref -q refs/remotes/origin/HEAD` prints refs/remotes/origin/main and exits 0; after `git remote set-head origin --delete` it exits 1 and prints nothing

**Parts.**
- **Part 1 (LEAD-281, stray lines): pushedChanges passes errLog on to mainBase.** scripts/hooks/pre-push.mjs: pushedChanges(ranges, { cwd = root, spawn = spawnSync, errLog = console.error } = {}) and `mainBase: mainBase(range, { cwd, spawn, errLog })`. pushedChanges already takes an options object, and errLog is already an option of mainBase, executeHookPlan and removeStaleCopies, so this follows an existing pattern and adds no new layer. main keeps calling pushedChanges(ranges) and still reports to console.error. Test: in gatePushPasses, pass `errLog: (line) => said.push(line)` to pushedChanges and assert exactly one line is said. That pins the pass-through: without it both gatePushPasses tests fail. In the line-737 test, give the two calls that report (lines 746 and 770) an errLog; a collector with an assertion on the line is better than a no-op. Rejected: mocking console.error in the tests (t.mock.method) widens nothing but leaves the pass-through unpinned.
- **Part 2 (LEAD-281, wrong reason): tell a missing origin/HEAD from one whose tracking ref is gone.** scripts/hooks/pre-push.mjs: in mainBase, when lines.length === 0, choose the reason with one extra git call, made only on this rare reporting path: `git symbolic-ref -q refs/remotes/origin/HEAD`. If it exits 1 with empty stderr, keep the current text, 'the remote names no default branch (git remote set-head origin --auto)'. If it exits 0, say it names a ref this clone lacks, e.g. 'origin/HEAD names refs/remotes/origin/main, which this clone does not have (git fetch origin)'. Any other git failure throws, the same way soleMergeBase handles its errors (status 1 with empty stderr means null; anything else is rethrown). The prototype used a small private noDefaultReason({ cwd, spawn }) next to soleMergeBase; inlining it is also fine. remoteBranches cannot tell the two causes apart, since for-each-ref drops the broken symref, so this extra call is the cheapest exact signal. The current message already names origin, so hard-coding origin matches it. Rejected: one message worded to cover both causes (no extra call, but it cannot give the right fix for each). Test: at the end of 'a landing push when the remote names no default branch...', run `g("remote", "set-head", "origin", "main")` and `g("update-ref", "-d", "refs/remotes/origin/main")`, then call mainBase with a collecting errLog and assert the new line exactly.
- **Part 3 (LEAD-253): executeHookPlan requires `dated`, so leaving it out fails loudly and the spawned-hook tests pin that main passes it.** scripts/hooks/pre-push.mjs: drop the no-op default `dated = () => ({ ok: true, ranLabels: [] })` and, at the very top of executeHookPlan (before any plan is read, so an empty push also reaches it), add `if (typeof dated !== "function") throw new Error("executeHookPlan needs the dated-records step")`, in the style of 'planHookChecks needs the pushed tree's file test'. main is unchanged. Pin: the existing spawned-hook tests ('a hook stopped by SIGTERM...' and 'a stale copy that cannot be removed...') run main with empty input and assert exit 0. If main stopped passing `dated`, the hook would exit 2 and both would fail, which the scratch check above confirmed. Test edits add a stand-in and loosen no assertion: `dated: () => ({ ok: true, ranLabels: [] })`, or one shared const, in runPushed's defaults (line 473), the 2 calls at 260/295, the 5 calls at 358-390, the run helper at 408, and one line in the stand-in script built at 1101. Rejected: (a) a default that runs runDatedRecords on the plans. In pushRepo's temp repo there is no scripts/ci/dated-records.json, so datedRecordPaths returns null and the real step would run (and fail) in every runPushed test, and the line-258 test's exact labels and spawn count would change, which means editing expected values. (b) Exporting a main-wiring helper to test it, which adds a layer.

**Left, with reasons.**
- executeHookPlan's `drift = () => []` default has the same shape, but LEAD-253 does not name it, and leaving drift out only loses a warning; it never skips a check. Leave it; the writer may list it as a follow-up.
- Other remotes than origin: remoteBranches reads every remote's HEAD, but the reason and its advice name origin, as they already do. Leave it; this repository has a single remote.
- scripts/ci/affected.test.mjs imports only planHookChecks, which this unit does not change. Leave it.

**Done looks like.** At the tip of the branch, `node --test scripts/hooks/pre-push.test.mjs` passes every test (31 at the tip, plus any the writer adds), and stderr has no 'did not compare' line: 0, down from 4. The hook gives 'the remote names no default branch (git remote set-head origin --auto)' only when origin has no HEAD symref, and a new exact-line assertion covers the case where origin/HEAD names a deleted tracking ref. pushedChanges takes errLog and passes it to mainBase, and gatePushPasses asserts the one line. executeHookPlan throws 'executeHookPlan needs the dated-records step' when `dated` is missing, and every test call passes a stand-in. The writer shows in the pull request text, in a scratch copy, that removing `dated:` from main makes the two spawned-hook tests fail and that removing the errLog pass-through makes the two gatePushPasses tests fail. One commit per part. No comment is added and no expected value is edited. Only the two files change.

**Focused tests.**
- node --test scripts/hooks/pre-push.test.mjs (check stderr is empty: `2>err.txt; grep -c 'did not compare' err.txt` gives 0)
- node --test scripts/ci/affected.test.mjs (imports planHookChecks from the hook)
- node scripts/ci/node-tests.mjs --shuffle
- node scripts/ci/format-changed.mjs --base origin/entropy/gate (oxfmt will rewrap the longer mainBase line in the line-737 test; run the formatter)
- npm run lint:js
- npm test
- npm run sketch:fast -- --base origin/entropy/gate (one plain call after the last commit)

**Risks.**
- The dated pin relies on the two spawned-hook tests, which skip when process.getuid is missing (Windows, NO_UID). On the Mac and the Linux PC they run, so the pin holds where the project works.
- The extra symbolic-ref call runs only when the remote's default lines list is empty. In the hook's own `git` call it can throw on an unexpected git failure, turning a skipped comparison into exit 2. That matches soleMergeBase and the sweep's rule that a check fails when it cannot read its input.
- The hook guards every push in the sweep. The writer must push from a checkout where the new hook passes, and the Gate stacks it with the pre-push hook active, so a mistake would show at once rather than hide.
- Test churn: about 10 one-line `dated` stand-ins. They are mechanical, but a reviewer must see that no assertion or expected value changed.

**Not settled.**
- The exact wording of the new reason (proposed: 'origin/HEAD names refs/remotes/origin/main, which this clone does not have (git fetch origin)'). Whether to also suggest `git remote set-head origin --auto` for a default branch renamed on the remote is the writer's call; no doc quotes either message.
- Whether noDefaultReason is a private function or is inlined in mainBase: both are about 10 lines; the writer picks the shorter after formatting.
- Overlap with this round's other candidates: none at the file level. E5 (run_state.gd entrance codec), T17 (GDScript tests and statics), and V9 (w50_asset_hooks.gd and tests/unit/world_reach_ins_case.gd) are GDScript. W11 rechecks WORLD-10 (activities.gd) and at most touches lint records. The hook imports baselineGrowth and renamesSince from scripts/sketch-lint.mjs, but G35 does not edit that file. G35 can land in any order. None of the six in-flight units (C15, B11, V8, K3, D7, T16) owns either hook file, and G33, which did, has landed (493db2510).

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Small miscount: 'runPushed calls already pass dated (523-534)' should be 2 calls (line 523, whose dated is at 527, and line 534), not 3. The call at line 537, `assert.deepEqual(runPushed(work, [pushed]), { ok: true, ranLabels: [] })`, relies on the default. It still passes only because the plan puts the `dated` stand-in into runPushed's defaults. This does not break the plan, but the brief should name that line so a writer who adds `dated` per call instead of in runPushed does not miss it.

**Overlap with the unit in flight.**
- None at the file level. Briefs r46-c15.md (line 45) and r47-b11.md (line 47) list scripts/hooks/pre-push.mjs and pre-push.test.mjs only as G33's files, and G33 has landed (493db2510).
- I checked every origin/entropy/* branch after fetching: `git log b248c795d..<branch> -- scripts/hooks scripts/lib/git.mjs scripts/dated-records.mjs` prints nothing on any of them. No pushed branch of an in-flight unit changes these files.
- D7 adds tests/unit/code_citations_case.gd, which rewrites `file.gd:N` tokens. I searched pages for `pre-push.mjs:<n>` citations and found none, so moving lines in the hook breaks no citation.
- This round's other candidates: E5, T17 and V9 are GDScript only. W11 at most touches lint records, activities.gd or sketch-lint. The hook imports BASELINE_PATH, baselineGrowth and renamesSince from scripts/sketch-lint.mjs, but G35 does not edit that file. No overlap, and G35 can land in any order.

**The plan the check recommends.** The plan holds. I rebuilt it in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g35-guard (Node 26.13.1, git 2.56.1).
- At the tip: 31 of 31 tests pass and stderr has 4 lines. The test at line 737 prints 2 and the two gatePushPasses tests print 1 each.
- With all three parts applied: 31 pass, stderr has 0 lines, and oxfmt --check and oxlint are clean.
- Breaking each part on purpose: removing main's `dated:` fails exactly 2 tests, 'a hook stopped by SIGTERM...' and 'a stale copy that cannot be removed...'. Reverting the errLog pass-through fails exactly 2 tests, the 'no single merge base...' and 'remote names no default branch...' tests.
- The git probe repeats the scout's result. When refs/remotes/origin/main is gone, `for-each-ref refs/remotes/` prints nothing and exits 0. `symbolic-ref -q refs/remotes/origin/HEAD` exits 0 when origin/HEAD is a dangling symref. It exits 1 with no stderr when there is no origin/HEAD or when origin/HEAD is a plain ref. It exits 128 when there is no repository.

A version with less code for Part 3, in /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/g35-plain: replace `dated = () => ({ ok: true, ranLabels: [] }),` with a bare `dated,` and add no guard. A caller that leaves it out then fails with a TypeError at `const records = dated();`. Every plan, an empty push included, reaches that line, so the hook's main still exits 2 when `dated` is missing and the same 2 spawned-hook tests fail. This also removes the need to edit the stand-in script near line 1101: that stand-in is killed inside a child call before it reaches `dated()`, so it needs no stand-in line. Result: 43 lines added and 7 removed, against 45 and 7 for the guard; same pins, same 0 stderr lines. The cost is a plainer error ('pre-push: dated is not a function') than 'executeHookPlan needs the dated-records step'. Since main is the only caller, I would take the bare `dated,`, but either is acceptable.

Part 2: `gitOptional` in scripts/lib/git.mjs would be shorter, but it treats every failure as null and so hides a git failure. Keep the scout's try/catch that rethrows anything other than status 1 with empty stderr, as soleMergeBase does.

Part 1 is as scoped.

**What the brief must carry.**
- Name line 537 of the test, `assert.deepEqual(runPushed(work, [pushed]), { ok: true, ranLabels: [] })`. It relies on the `dated` default. Put the stand-in in runPushed's defaults (line 473) and not in each call, so this line keeps working unchanged.
- Part 3: allow, and prefer, the version without a guard: a bare `dated,` with no default. It keeps the same two spawned-hook tests as the pin, and the stand-in script near line 1101 then needs no `dated` line. If the writer keeps the explicit guard, the stand-in at 1101 must get `dated: () => ({ ok: true, ranLabels: [] })`. Without it, the stand-in throws before it reaches the child call and the SIGTERM test fails with 'the stand-in hook ended before it reached a child call'.
- List exactly which executeHookPlan calls need the stand-in: lines 260 and 295; the grown, shrunk, swapped, split and moved calls at 358, 366, 373, 383 and 390; the run helper at 408; and runPushed at 473. Calls that already pass `dated` (523 and 534) stay as they are.
- Part 2 must rethrow any symbolic-ref failure other than status 1 with empty stderr, and must not use gitOptional, which swallows every failure. Only origin is checked, as in the current message.
- The checks were run at the tip with `node scripts/hooks/pre-push.test.mjs`. The test imports scripts/lib/game-defs.mjs, which reads sketches/core-loop/src/core at import time, so a scratch copy needs that folder as well as scripts. In the real checkout this does not matter.
- Done adds: `node --test scripts/hooks/pre-push.test.mjs 2>err.txt; grep -c 'did not compare' err.txt` prints 0, and stderr is empty overall. The pull request text gives the two sabotage results: removing main's `dated:` fails the two spawned-hook tests, and reverting the errLog pass-through fails the two gatePushPasses tests.
- The writer pushes from a non-landing branch, so the new mainBase code does not run on its own push. The Gate's push to entropy/gate is the first push where it runs, so the Gate should check that push's hook output for a stray reason line.
