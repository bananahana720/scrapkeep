# Scope of unit T10, round 40

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** T10 (LEAD-183): the release-gate producers test stops reading the calendar. It passes a fixed day to the real tally through a new `--today YYYY-MM-DD` flag on scripts/gate/tally.mjs, and scripts/gate/release-gate-receipt.mjs forwards that flag. The live gate never passes it, so it still judges overdue ledger rows as of the real day.

**Why.** Confirmed in the code at 57138f3fb. The test "release-gate: runs real scripts/gate/tally.mjs (no --wave), passes CLEAN plan, and catches planted RED shard" (scripts/gate/sitting-producers.test.mjs, line 467) runs the real tally twice. The first path is releaseGateProduce -> runTally, which spawns tally.mjs with cwd=root. The second is the receipt command line (okCli, line 500), which must exit 0. tally.mjs main (lines 189-221) calls checkLedger(root, { promotion: true, notRun, requireChecks: true }) and passes no `today`, so checkLedger falls back to new Date() (scripts/known-failing.mjs line 382). With promotion true, every row past its review date that is not on the weekly list is a failure, so the receipt is not clean and the test goes red with no file changed. checkTally also takes `today` (default new Date(), line 136), and main never passes it either. The test's makeFullReleasePlan dates the weekly sweep row with new Date() (line 435). There is no existing seam. tally.mjs takes no date option and no env (`git grep -n -P 'process\.env\.[A-Z_]*(TODAY|DATE|NOW|CLOCK)' 57138f3fb -- scripts` printed 0 lines). Its ledger root is fixed by its own file location (line 9, `const root = path.resolve(dirname(import.meta.url), "..", "..")`), so a separate ledger file cannot be pointed at without copying the scripts tree. Two scripts already use the name `--today YYYY-MM-DD`: known-failing.mjs (lines 439/445) and world1-bands.mjs (lines 636/639), so the new flag follows an existing pattern. The live ledger now has review dates 2026-12-01 (6 rows), 2026-12-05 (2), 2026-12-06 (16) and 2026-12-07 (1), so without this fix the test turns red again on 2 December.

**Files it would change.**
- scripts/gate/tally.mjs
- scripts/gate/release-gate-receipt.mjs
- scripts/gate/sitting-producers.test.mjs
- project-guide/handoff/GATE.md (optional, one clause naming tally's --today; see unsettled)

**Searches it ran.**
- git show 57138f3fb:project-guide/handoff/shared/structure-sweep/pool.tsv | grep -n 'LEAD-183' -> 1 row (line 402, kind T, risk med, open)
- git grep -n -P 'KNOWN-FAILING|known.failing|knownFailing|review|Date|now|env\.|argv|options|opts' 57138f3fb -- scripts/gate/tally.mjs -> 12 hits; no --today, no env; checkLedger imported at line 5 and called at line 220 with no today
- git grep -n -P 'export|today|Date|env|LEDGER|KNOWN-FAILING|review|promotion' 57138f3fb -- scripts/known-failing.mjs -> checkLedger(root, {today=new Date()..., promotion, notRun, requireChecks}) line 379; CLI --today/--root lines 432-445; ISO_DATE at line 19 is not exported
- git grep -n -P 'known-failing|KNOWN-FAILING|checkLedger|pastReview|mainRedLedger' 57138f3fb -- scripts package.json ... -> 22 files; the ones that judge review dates: tally.mjs (promotion failure), known-failing.mjs CLI --promotion, sketch-fast.mjs mainRedLedger (line 1759, whyNotKnown past-review), check-docs.mjs checkLedgerStage line 345 (no promotion, so past-review is only info), ledger-audit.mjs line 118 (overdue count, dev-console --strict)
- git grep -n -P 'process\.env\.SCRAPKEEP_' 57138f3fb -- scripts -> 2 in machine-lock.mjs, 7 in sketch-smoke.test.mjs (precedent for an env seam exists but none is date-related)
- git grep -n -P 'tally\.mjs|runTally|release-gate-receipt' 57138f3fb -- scripts '*.md' -> runTally is called only by produce; produce by the test and the receipt's main; tally main is spawned by pc.mjs line 1165 (tallyArgs = [--wave?, --plan, file], no date) and gate.test.mjs line 1194 (asserts only node-row PROBLEM lines, so it does not depend on the calendar)
- git grep -n -P '\-\-today' 57138f3fb -- scripts GATE.md CONTRIBUTING.md (non-test) -> known-failing.mjs 439/445, world1-bands.mjs 636/639
- git grep -n -P 'ISO_DATE\s*=' 57138f3fb -- scripts -> 1 (known-failing.mjs:19, module-private)
- git grep -n -P 'tallyArgs' 57138f3fb -- scripts/gate/pc.mjs -> 3 lines, no date passed
- git show 6d0123ea4b025d0f0b8c2775748ce723ab766967 --stat | grep scripts/ -> 0 lines (G23 touches nothing under scripts/)
- git grep -n -P 'checkLedger|today' 57138f3fb -- scripts/known-failing.test.mjs -> every checkLedger/mainRedLedger call passes a fixed today; line 212 reads the live ledger with today 2026-11-09 and no promotion, so it does not depend on the calendar

**Parts.**
- **scripts/gate/tally.mjs main().** Read an optional `--today YYYY-MM-DD` from argv. Default: new Date().toISOString().slice(0, 10). Refuse a malformed value by throwing, which main's catch already turns into exit 2. Validate with a round-trip, not a regex alone, because a regex accepts 2026-13-01 and that would give a NaN age that checkWeeklySweep never flags. The check is `new Date(day).toISOString().slice(0, 10) === day` inside try. Use the same message wording as known-failing.mjs: "--today takes a date written YYYY-MM-DD". Pass `today: new Date(day)` to checkTally and `today: day` to checkLedger. new Date('YYYY-MM-DD') is UTC midnight and checkWeeklySweep reads only getUTC* fields, so the default path behaves exactly as before. Add `[--today YYYY-MM-DD]` to the usage error string. No change to checkTally, checkWeeklySweep or checkLedger signatures. They already take `today`.
- **scripts/gate/release-gate-receipt.mjs.** runTally(planPath, { cwd = root, today } = {}) appends ["--today", today] to the spawn args when today is set. produce({ planPath, head, cwd = root, run = runTally, today } = {}) passes { cwd, today } to both run() calls (main plan and planted plan). In parseArgs, add `"--today": { key: "today" }` to valueFlags and `today: null` to defaults, and add `[--today YYYY-MM-DD]` to the usage string. No other change. The real gate path (no flag) is unchanged.
- **scripts/gate/sitting-producers.test.mjs.** Add one constant, e.g. `const GATE_DAY = "2026-11-28";`. Any day on or before today is safe for good: pastReview is strict (review < today), parseLedger refuses review < added, and a row is only ever re-dated forward. makeFullReleasePlan's default `today` becomes GATE_DAY in place of new Date(), so the weekly sweep row's age is 0. In the real-tally test, add `today: GATE_DAY` to the three releaseGateProduce calls (main, deferred, wrongHead), and add "--today", GATE_DAY to the okCli and missCli argv. badCli is unchanged, since it exits 2 before tally runs. No assertion is removed or loosened. Add a small guard in the same test: runCli("scripts/gate/tally.mjs", ["--plan", planPath, "--today", "2026-13-01"]) gives status 2. That proves a bad day is refused and can never silently pass the gate. Optionally also prove the day is honoured (see unsettled). The stub test at line 529 needs no change.
- **Where the live ledger's overdue review dates are still caught (no change, confirm in the PR text).** (1) scripts/gate/tally.mjs at every wave gate and release gate. pc.mjs line 1162-1165 runs it with no --today, so checkLedger(promotion: true) makes a past-review non-weekly row a failure and refuses CLEAN. GATE.md lines 114 and 161 say so: 'A row past its review date holds the next promotion.' (2) `node scripts/known-failing.mjs --promotion`, a promotion step (GATE.md line 108). (3) sketch:fast's mainRedLedger (sketch-fast.mjs line 1759, known-failing.mjs whyNotKnown line 273): when a test fails, a row past its date no longer counts it as a known red, on every PR. (4) Information only: `npm run check:docs` (check-docs.mjs line 345, no promotion, so past-review is info) and `dev-console ledger-audit --strict`. After the change, plain `npm test` on a branch no longer goes red at midnight. The promotion still holds on an overdue row, which is what GATE.md assigns it.

**Left, with reasons.**
- Giving the test its own ledger file: tally's root is fixed by its own file location (tally.mjs line 9), and checkLedger reads root/LEDGER_FILE. A separate ledger would mean copying scripts/ plus sketches/core-loop test lists into a temp tree (symlinks resolve back through import.meta.url), which is far more code and more fragile than a date flag. Leave it.
- An env-var seam (e.g. SCRAPKEEP_GATE_TODAY read in tally main): weighed and rejected. It changes only two files, but it is a hidden global that a real gate shell could carry by accident and so hide overdue rows. It would also force the test to mutate process.env for the in-process releaseGateProduce calls. The explicit flag shows up in every command line and matches the two existing `--today` flags.
- checkTally, checkWeeklySweep, checkLedger, pastReview: they already take `today`, so no signature change.
- scripts/gate/gate.test.mjs line 1176 test (tally command refuses CLEAN beside a red node row): it asserts only node-row PROBLEM lines, so overdue rows do not affect it. Leave it.
- pc.mjs: it must keep calling tally without --today so the real gate judges the real day.
- Exporting ISO_DATE from known-failing.mjs for reuse: tally needs the round-trip check anyway, so importing the regex saves nothing. Leave known-failing.mjs untouched.
- KNOWN-FAILING.tsv: no row change. Re-dating stays the coordinator's job.

**Done looks like.** The real-tally release-gate test passes whatever today's date is and whatever the live ledger's review dates are. Proof: it passes as written, and it passes again when the writer temporarily runs `node scripts/gate/tally.mjs --plan <plan> --today 2026-12-20` by hand and sees ledger PROBLEM lines, which shows the default path still catches overdue rows (do not commit that probe). `node scripts/gate/tally.mjs --plan X` with no flag behaves byte-for-byte as before. tally.mjs refuses a malformed --today with exit 2. release-gate-receipt.mjs forwards --today and is unchanged without it. No assertion is removed or loosened. No src/ file, no comment, and no package.json is touched. The PR text names the four places listed above that still judge live review dates.

**Focused tests.**
- node --test scripts/gate/sitting-producers.test.mjs
- node --test scripts/gate/gate.test.mjs
- node --test scripts/gate/pc.test.mjs
- node --test scripts/known-failing.test.mjs
- npm test (writer rules: changed scripts/)
- npm run format:check
- npm run lint:js
- npm run sketch:lint
- one plain `npm run sketch:fast -- --base origin/entropy/gate` after the last commit
- npm run check:docs and npm run check:project only if GATE.md is edited

**Risks.**
- Gate integrity: `--today` on tally could be used to pass a real gate with overdue rows. Mitigations: pc.mjs never passes it, and the flag shows on the command line. A one-line `NOTE judged as of <day>, not the real day` printed when the flag is set would make it visible in any tally output. gradeTallyRun reads only PROBLEM/CLEAN/release lines, so a NOTE line is safe. Optional.
- The round-trip validation must be wrapped in try, because toISOString throws RangeError on an invalid Date. The throw must reach main's catch (exit 2), not crash with a stack trace. The existing catch already prints 'gate tally: <message>'.
- The test still reads the live ledger's structure and the live test lists through gateLists. A broken ledger row (bad parse, missing test file) still reds it. That depends on the tree, not the calendar, and check-docs fails on the same thing, so this is accepted rather than a regression.
- Interface growth: produce and runTally each gain one optional `today` argument and the receipt CLI gains one flag, used today only by the test. This is the smallest explicit path, because okCli must exit 0 through the receipt CLI. Worth naming for the reviewer under rule 7.
- No overlap with the other candidates: G24 (scripts/lib/machine-lock.mjs), G25 (scripts/sketch-fast.mjs), B8 (tools/bot_driver.gd) and G26 (sketches/core-loop/tools comments) touch none of these files. G23 (6d0123ea4) changes nothing under scripts/.

**Not settled.**
- Whether GATE.md should name tally's `--today` (one clause near line 158/161: 'it judges review dates and the weekly sweep's age as of that day; the gate never passes it, tests do'). Rule 6 argues for one home for the fact, but the change is then also a docs change that needs check:docs and check:project. Coordinator's call.
- Whether to add a positive guard that the day is honoured, e.g. releaseGateProduce with today '2099-01-01' and the plan's weekly row dated GATE_DAY expecting pass false with 'days ago'. It depends on the live weekly list being non-empty (weeklyCount > 0), which I did not count at 57138f3fb, so it could be vacuous. A fixture-only tally test is not possible without a ledger seam. The malformed-date exit-2 guard is the only guard that does not depend on the tree.
- Whether to print the NOTE line when --today is set (see risks). It is optional and changes no receipt grading.
- I did not run any test. This is a read-only scope, so I have not seen the test pass with the fixed day. The claim that the only calendar inputs are checkLedger's today, checkTally's today and makeFullReleasePlan's today comes from reading the code: tally main lines 189-221 and checkTally/checkWeeklySweep lines 74-100 and 128-187.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No caller is missed that would break a test. The wide searches agree with the scope. `git grep -n -P 'tally\.mjs' 57138f3fb -- . ':!*.md'` shows that tally main is spawned only by pc.mjs:1165 (tallyArgs, no date), gate.test.mjs:1194 and release-gate-receipt.mjs:33. `git grep -n -P 'release-gate-receipt' 57138f3fb -- .` shows that the receipt is imported or run only by sitting-producers.test.mjs. The other hit is a survey note in structure-sweep/scripts.md. Nothing outside the three files pins the usage strings or the files: `git grep -n -P 'sitting-producers|release-gate-receipt|gate/tally' 57138f3fb -- scripts tools sketches .github` found only pc.mjs's own lines.
- The scope lists four places that still judge live review dates. It misses a fifth: the sitting band row `ledger-reviewed`, 'known-failing rows past their review date', max 0, status gate (scripts/world1-bands.rows.json lines 416-424). world1-bands.mjs ledgerRow (lines 399-410) computes it with the real day (line 606) unless `--today` is passed. The PR text should name it beside tally, `known-failing.mjs --promotion`, sketch:fast mainRedLedger and check-docs/ledger-audit.
- The production producer of the release-gate sitting row is pc.mjs (world1-bands.rows.json line 432, `node scripts/gate/pc.mjs run ... --tally`), not release-gate-receipt.mjs. So only the test runs the receipt CLI, and the receipt's new `--today` exists only for the test. The reviewer should see this under rule 7. It is still the smallest path that keeps the okCli exit-0 assertion.

**Claims in the scope that are wrong.**
- The scope puts tally's `const root = ...` at line 9. It is line 10 (line 9 is the cli.mjs import). This is cosmetic.
- The G23 overlap search, `git show 6d0123ea4 --stat`, read only G23's tip commit (part 3 of 3). The conclusion still holds: `git diff --stat $(git merge-base 57138f3fb 6d0123ea4) 6d0123ea4 -- scripts project-guide` prints nothing, so none of G23's three commits touches scripts/ or GATE.md. A plain `git diff 57138f3fb 6d0123ea4` looks like it touches scripts/ci/selection-mutation.test.mjs and scripts/sketch-lint.baseline.json, but those changes come from the gate tip, which is not an ancestor of G23.
- The 'done' proof says that running `tally.mjs --plan <plan> --today 2026-12-20` by hand 'shows the default path still catches overdue rows'. It does not. It shows that the flag is honoured. The default path is proven by reading the code (no flag gives today = new Date(), as before) and by pc.mjs never passing the flag.
- In the unsettled list, the scope says the positive guard 'could be vacuous' because it did not count the weekly list. I counted it: project-guide/handoff/WEEKLY.tsv has 26 entries at 57138f3fb (27 lines including the header). So weeklyCount > 0, and the guard is not vacuous today.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scope's plan is the smallest one that works, and I would keep it. A separate ledger file is not possible because tally fixes its root from its own location (line 10). An env seam is a hidden global that a real gate shell could carry. Using the existing `run` injection in produce() would still leave okCli going through the real receipt CLI on the real day.

Trims and settlements:
1. Drop the optional NOTE line. The flag already shows on the command line, and pc.mjs never passes it.
2. Keep the round-trip date check, not world1-bands' regex plus Date.parse. Node confirms that Date.parse('2026-02-30') is a real number, while the round-trip of 2026-02-30 gives 2026-03-02 and fails, and 2026-13-01 throws RangeError.
3. Add the positive guard, since the weekly list is not empty. Call releaseGateProduce({ planPath, head: actualHead, cwd: root, today: "2026-11-27" }) on the GATE_DAY plan (weekly row dated 2026-11-28) and assert pass === false. This proves the day reaches tally without leaning on the live ledger. Matching /after today/ on measured is optional, because measured shows only the first problem.
4. A fixed GATE_DAY of "2026-11-28" is safe. All 25 live rows review on 2026-12-01 or later, and pastReview is strict (review < today). The added dates run to 2026-11-29, after GATE_DAY, but nothing compares added with today, so that is harmless.
5. Leave GATE.md unless the coordinator asks for it. The flag is a test hook, and pc.mjs, the gate's real command, never takes it.

**What the brief must carry.**
- Base 57138f3fb on entropy/gate. The writer may change scripts/gate/tally.mjs, scripts/gate/release-gate-receipt.mjs and scripts/gate/sitting-producers.test.mjs, and GATE.md only if the coordinator rules for it. Do not touch pc.mjs, known-failing.mjs, world1-bands.mjs, KNOWN-FAILING.tsv or WEEKLY.tsv.
- In tally.mjs main, pass `today: new Date(day)` (a Date) to checkTally and `today: day` (a string) to checkLedger. With no flag, `day` is `new Date().toISOString().slice(0, 10)`, so behaviour is unchanged: checkWeeklySweep reads only getUTC* fields, and checkLedger's own default is that same string. Validate inside the existing try so that a bad value exits 2 with 'gate tally: --today takes a date written YYYY-MM-DD', not a stack trace. Add `[--today YYYY-MM-DD]` to the usage string.
- In release-gate-receipt.mjs, parseArgs output is spread straight into produce(args), so add `"--today": { key: "today" }` to valueFlags and `today: null` to defaults. runTally appends the flag only when today is truthy, and produce passes { cwd, today } to both run() calls. Without the flag the receipt behaves exactly as before.
- In the test, add GATE_DAY = "2026-11-28" and make it makeFullReleasePlan's default day. Pass today: GATE_DAY to the three real-tally releaseGateProduce calls, and add '--today', GATE_DAY to the okCli and missCli argv. Add two guards: a malformed `--today 2026-13-01` on tally.mjs exits 2, and today '2026-11-27' against the GATE_DAY plan gives pass false. Remove or loosen no assertion. The stub test at line 529 is unchanged.
- The PR text must name the five places that still judge live review dates, with when each runs: (1) tally.mjs at every wave and release gate, run by pc.mjs:1162-1165 with no --today; (2) `node scripts/known-failing.mjs --promotion` (GATE.md line 108); (3) sketch:fast mainRedLedger/whyNotKnown on every PR when a test fails (known-failing.mjs line 273); (4) the sitting band row `ledger-reviewed` in scripts/world1-bands.rows.json (gate, max 0), computed by world1-bands.mjs ledgerRow with the real day; (5) information only: check-docs.mjs checkLedgerStage line 345 and dev-console ledger-audit --strict.
- To prove the flag is honoured, run by hand `node scripts/gate/tally.mjs --plan <plan> --today 2026-12-20` and see ledger PROBLEM lines (do not commit this). Do not describe that run as proof of the default path.
- Add no comments. Change nothing under sketches/core-loop/src (G23) and nothing in scripts/sketch-fast.mjs (G25) or scripts/lib/machine-lock.mjs (G24). Do not edit package.json; the `gate:tally` script needs no change.
- Focused checks: node --test scripts/gate/sitting-producers.test.mjs scripts/gate/gate.test.mjs scripts/gate/pc.test.mjs scripts/known-failing.test.mjs; npm test; npm run format:check; npm run lint:js; one `npm run sketch:fast -- --base origin/entropy/gate` after the last commit. Run every command in the foreground to completion.
