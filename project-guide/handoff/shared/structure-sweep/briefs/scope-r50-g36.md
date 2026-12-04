# Scope of unit G36, round 50

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G36: parseCliArgs refuses a dash-led value, the same way flagValue already does (LEAD-286). LEAD-285 is left with no code change.

**Why.** LEAD-286 is real but small. At the tip, parseCliArgs (scripts/lib/cli.mjs:57 and :63) takes the next argv entry as a value even when it starts with a dash. I ran parseCliArgs on a scratch copy with tally's spec. `--plan p.md --today --wave` gives today="--wave" and wave=false, so the error is the misleading "--today takes a date written YYYY-MM-DD". `--plan --wave` gives plan="--wave", which drops the flag and then fails with ENOENT on a file named "--wave". Every case still exits 2, so the only harm is a wrong message and a dropped flag. The same module already has flagValue (cli.mjs:15-18), which refuses a missing, empty or dash-led next value with "<flag> requires <needs>". Calling it from parseCliArgs leaves one rule in one module and adds no code.

LEAD-285 is not worth a change. (1) At the tip, nothing makes an old-style claim. The only claim maker is machine-lock.mjs:219, which writes ticket names (`claim-${Date.now()}-${slots}-${process.pid}-`). Old names (`claim-${process.pid}-`) come only from origin/main (machine-lock.mjs:207) and from checkouts made before G24 (f0370285d is not on origin/main). Once the sweep stage is promoted to main, they come only from stale worktrees, so the problem goes away by itself. (2) The pool row says "a stale one waits for its process to end", and that is wrong. slotsAhead (machine-lock.mjs:76) checks the folder's age first. It sweeps any claim untouched for STALE_CLAIM_MS (90 s) whether or not its process is alive. The landed test "a crashed or hung waiter does not hold the queue" (sketch-smoke.test.mjs ~867-892) already proves this with "claim-1-hung", which is not a ticket name, a live pid and an old mtime. (3) A live old-version waiter refreshes its claim's mtime on every poll and takes the first slot that frees (main has no queue), so it simply goes first and then leaves the claim list. The only waste is a slot left idle while an old-version waiter with a smaller SMOKE_SLOTS waits. (4) The other two options are worse. Treating the old claim as a ticket is impossible, because its name carries no time and no slot count. Ignoring it would reverse G34 part 2 (77e871db9, LEAD-223), which made the conservative choice on purpose. The names test (sketch-smoke.test.mjs:975-985) already pins that choice by planting "claim-12345-678901" and "claim-54321-abc123" with a live pid. If the Gate wants a test that plants an old-style claim: that test already does it. A writer can copy its `plant(name, String(process.pid))` helper (mkdirSync(dir) + writeFileSync(path.join(dir, name), pid)), but it adds nothing new.

**Files it would change.**
- scripts/lib/cli.mjs
- scripts/lib/cli.test.mjs
- scripts/gate/sitting-producers.test.mjs

**Searches it ran.**
- git grep -n -P 'parseCliArgs\(' ${TIP}: 11 lines. Three real callers: scripts/dated-records.mjs:239 (values --base, --head with default head HEAD), scripts/gate/tally.mjs:190 (flag --wave, values --plan, --today) and scripts/godot-home.mjs:155 (flag --bin only, so the change does not affect it). Also the definition at cli.mjs:20 and 5 lines in cli.test.mjs. scripts/worktree-sandbox.mjs:869/886 has its own local function with the same name; it is not the shared one and is not affected.
- git grep -c -P 'parseCliArgs' ${TIP}: 6 files (dated-records 2, tally 2, godot-home 2, cli 1, cli.test 8, worktree-sandbox 2). No other importer.
- git grep -n -P '\bflagValue\b' ${TIP}: 17 lines. The definition is at cli.mjs:15; callers are sketch-fast.mjs (5 calls), sketch-lint.mjs (2) and sketch-smoke.mjs (3); cli.test.mjs:64-72 already pins its dash refusal. None of these change.
- git grep -n -P '"--(today|plan|base|head)"' ${TIP} -- scripts test files: dated-records.test.mjs passes only real refs or SHAs (plus 'no-such-ref' and 'no-such-head'), and its lines 312-313 expect '--base' and '--base=' to be refused. sitting-producers.test.mjs:555-576 is the tally's --today refusal table; :583 refuses an unknown argument; :599-602 has runTally with today:'' expecting '--today requires a value' (flagValue gives the same text). gate.test.mjs:1194 calls tally with '--plan', file. No test passes a dash-led value, so nothing turns red.
- git grep -n -P 'tally\.mjs|dated-records\.mjs' ${TIP} -- scripts package.json .github: the internal callers are pc.mjs:1162-1165 (tallyArgs [--wave] --plan <planFile>), release-gate-receipt.mjs:28-45 (runTally: --plan, --today), pre-push.mjs:438 (dated-records --base <sha> --head <sha>) and ci.yml:137 (dated-records --base "$PR_BASE_..."). None of them passes a dash-led value.
- git grep -n -P 'claim-' ${TIP} -- scripts tools sketches/core-loop/tools: 25 lines. The only creator is machine-lock.mjs:219 (ticket shape). The rest are readers (machine-lock.mjs:33, 68, 73) and test plants in sketch-smoke.test.mjs.
- git grep -n -P 'mkdtempSync\(path\.join\(directory|claim-\$\{' origin/main -- scripts: 1 line, origin/main machine-lock.mjs:207 `claim-${process.pid}-`. Main still makes old-style claims. `git merge-base --is-ancestor f0370285d origin/main` reports that G24 is not on main.
- git grep -n -P 'acquireSlot|acquireMachine|holdQuietSync|machine-lock' ${TIP}: the lock's callers are sketch-fast.mjs:1901, sketch-smoke.mjs:519, sketch-nightly.mjs:526 and gate/display-run.mjs:71, and all of them go through acquireSlot. frametime-check.mjs uses holdQuietSync, which makes no claim. worktree-sandbox.mjs's acquireSlotLock is a separate lock.
- git grep -n -P 'sketch-smoke\.slots|SCRAPKEEP_LOCK_DIR' ${TIP} -- scripts tools: only machine-lock.mjs:18 builds the slot folder; the rest are env and test lines.
- git show 5755267e2 (G34 merge) and its commits 6bc92f52c (tally to parseCliArgs) and 77e871db9 (slotsAhead checks the name before the order): read in full.
- Each of the seven in-flight briefs grepped for 'scripts/lib/cli|scripts/gate/tally|sitting-producers|machine-lock|sketch-smoke.test': C15, G35, T17 and V9 have no hits. V8, D7 and T16 name those files only as owned by unit G34, which has landed at the tip. G35 edits scripts/hooks/pre-push.mjs, which imports only isMain from cli.mjs; that function is unchanged.

**Parts.**
- **Pin first (commit 1).** Add assertions that fail on the unchanged code. In scripts/lib/cli.test.mjs, in the test 'parseCliArgs parses flags, values, ...' after line 108, assert `parseCliArgs(["--base", "--json"], spec)` throws /--base requires a value/ and `parseCliArgs(["--tag", "-x"], spec)` throws /--tag requires a value/. Rename the test only if its title then misstates what it checks. In scripts/gate/sitting-producers.test.mjs, add `[["--today", "--wave"], noValue]` to the --today refusal table (lines 561-569). That proves end to end that the tally refuses a dash-led --today with exit 2 and empty stdout. Optionally add `["--plan", "--wave"]` to the unknown-argument test at :583 and expect /--plan requires a value/. Rule 3 says pin first, but these assertions are new behaviour, so they fail before the fix. Put them in the same commit as the fix and say so in the PR.
- **Fix (same commit).** In scripts/lib/cli.mjs parseCliArgs, in both the `values` branch (lines 57-58) and the `multi` branch (lines 63-64), replace `const value = inlineValue !== null ? inlineValue : argv[++i];` with `const value = inlineValue ?? flagValue(argv, ++i, "a value");` and shorten the next line's test to `if (value === "")`, which still refuses an empty `--x=`. flagValue builds its message from argv[at-1], the flag itself, so every existing 'requires a value' message and test stays the same. An inline `--today=-1` still reaches the caller, which is explicit and is refused by tally's own date check. Verified on a scratch copy: the four refusals and the existing parse case all behave as the test expects. Do not merge the two branches into one helper: that adds indirection for two lines.
- **LEAD-285: leave.** No code change. In the PR text and the report, say: nothing at the tip makes an old-style claim; main does, until the stage is promoted; a stale one is swept after 90 s whatever its process (pinned by the claim-1-hung test); a live one just goes first; the names test at sketch-smoke.test.mjs:975-985 already plants claim-12345-678901 and claim-54321-abc123 and pins the block, which G34/LEAD-223 chose. The Gate marks the pool row as closed with no change.

**Left, with reasons.**
- LEAD-285 (machine-lock.mjs slotsAhead old-style claim): leave. It clears once main is promoted, a stale claim is already swept after 90 s, the behaviour is pinned on purpose by G34's names test, and both other options are impossible (treat it as a ticket) or reverse LEAD-223 (ignore it).
- Inline dash values (`--today=-1`): keep accepting them. They are explicit and each caller validates its own value.
- worktree-sandbox.mjs's private parseCliArgs: a different function with its own grammar, outside this finding.
- Merging parseCliArgs's values and multi branches into one helper: it would add a layer to save two lines.

**Done looks like.** parseCliArgs refuses a value that is missing, empty or starts with a dash when the value comes from the next argument. It does this by calling flagValue, so cli.mjs has one rule. The new assertions in cli.test.mjs and sitting-producers.test.mjs pass. Every existing test in cli.test.mjs, sitting-producers.test.mjs, dated-records.test.mjs, gate.test.mjs, pc.test.mjs and godot-home.test.mjs passes unchanged. No message text changes for an input that was already refused. The PR text records LEAD-285 as left, with the evidence above. Shared files with the four sibling candidates: none. K4, T18, C16 and B12 are all GDScript files under src/, tools/ and tests/. Shared files with the seven in-flight units: none. G34 owned tally.mjs and sitting-producers.test.mjs and has landed; G35 touches pre-push.mjs, which only imports isMain. G36 can land in any order.

**Focused tests.**
- node --test scripts/lib/cli.test.mjs
- node --test scripts/gate/sitting-producers.test.mjs
- node --test scripts/dated-records.test.mjs
- node --test scripts/gate/gate.test.mjs scripts/gate/pc.test.mjs
- node --test scripts/godot-home.test.mjs
- npm run lint:js
- node scripts/ci/format-changed.mjs --base origin/entropy/gate
- npm test (Node suite; the change touches no file the game loads, so the brief should waive Godot and sketch:fast as G35's does)

**Risks.**
- Tool behaviour changes on purpose: a value that starts with a dash after --plan, --today, --base or --head now exits 2 with '<flag> requires a value'. Before, it exited 2 with a date, file or git error. The brief must say so, like G35's 'This unit changes tool behaviour on purpose'.
- The new assertions fail on the base, so 'see it pass on the unchanged code' (work order 3) cannot hold for them; the writer says so in the PR.
- Very small unit: one session finishes it quickly. The Gate may prefer to bundle it with another Node-only lead rather than run a review for a four-line diff.

**Not settled.**
- Whether sitting-producers.test.mjs is the right home for the tally assertion or whether cli.test.mjs alone is enough. Reading the code settles the behaviour; whether one end-to-end case per caller is wanted is a taste call for the Gate.
- I did not run cli.test.mjs itself on a scratch copy. It walks the whole repository (filesReadingArgv1), so I ran only a parseCliArgs probe against the changed function. That probe settles the parse results, not the full test file.
- How the pool row for LEAD-285 gets closed with no unit (status value and wording) is the Gate's call.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No caller of the shared parseCliArgs was missed. `git grep -n -P 'parseCliArgs' 4362600` printed the same 18 lines: dated-records.mjs:7/239, gate/tally.mjs:8/190, godot-home.mjs:5/155, cli.mjs:20, cli.test.mjs (8 lines), and worktree-sandbox.mjs:869/886, which is a private function with the same name.
- Indirect caller the scope did not name: scripts/gate/release-gate-receipt.mjs. It parses its own `--today` with parseReceiptArgs (scripts/gate/receipt-cli.mjs:36), which refuses a `--` prefix but not a single `-`. It then passes the value to tally through runTally (release-gate-receipt.mjs:30-38, `["--today", today]`). After the fix, `release-gate-receipt.mjs --today -1` gets "--today requires a value" from the tally instead of "--today takes a date written YYYY-MM-DD". It is still refused, with the same exit path, and no test passes such a value. Running `git grep -n -P 'today:\s*"-|runTally\('` found only sitting-producers.test.mjs:604 (today: ""), which does not change.
- Not a caller, but the same rule is copied in other scripts. Running `git grep -n -P 'startsWith\("--?"\)' 4362600 -- scripts ':!*.test.mjs'` found a hand-written check for a missing or dash-led next value in format-changed.mjs:37, ensure-node-modules.mjs:84, hooks/pre-push.mjs:496 (owned by G35), sketch-fast.mjs:285, token-diff.mjs:638 and :643 (all check a single `-`), and receipt-cli.mjs:36, world1-bands.mjs:612 and music/lyria-tune.mjs:146 (these check `--`). G36 should not take these on. They are a new lead for the pool, because pre-push.mjs belongs to G35 and the others would make the unit much wider.

**Claims in the scope that are wrong.**
- Minor: the scope says "cli.mjs has one rule". That is true inside cli.mjs, but the scripts still hold about nine copies of the same check, listed under missed callers. The PR text should not say the repository has one rule.
- Minor, and it does not change the plan: in slotsAhead, an old-style live claim sets `ahead` to Infinity, not to the slot count (machine-lock.mjs, `Number(ticket?.[1] ?? Infinity)`), so a new-version waiter tries no slot at all. The scope's conclusion still holds. On origin/main, acquireSlot renames the claim folder into `slot-N` when it takes a slot (`renameSync(claim, slot)`), so the old claim leaves the waiting list as soon as its process gets a slot. While it waits, it touches its claim on every poll (main line 226). Both versions use the same folder, `/tmp/scrapkeep-sketch-smoke.slots` (line 18 on both refs). G24 f0370285d is not on origin/main (`merge-base --is-ancestor` exited 1). The pool row's "a stale one waits for its process to end" is wrong, as the scope says: a claim untouched for 90 s is swept whether its process is alive or not.

**Overlap with the unit in flight.**
- None at the file level. Diffing each pushed in-flight branch against the tip (`git diff --stat 4362600...origin/entropy/<branch>`) showed no change to scripts/lib/cli.mjs, scripts/gate/*, scripts/dated-records*, scripts/godot-home* or scripts/lib/machine-lock.mjs. Only T17 and C15 touch scripts/sketch-lint.baseline.json, which G36 does not touch. G35's brief limits it to scripts/hooks/pre-push.mjs and pre-push.test.mjs. pre-push.mjs imports only isMain from cli.mjs, and at :438 it spawns dated-records with SHA values, which never start with a dash. pre-push.mjs:496 has its own copy of the dash check; leave it to G35's file and log it as a lead.
- No overlap with the sibling candidates K4, T18, C16 or B12. They are GDScript work under src/, tools/ and tests/, and none of their pool rows (LEAD-167/288/289/290, LEAD-287/224, LEAD-220/78, TT-14) names a file under scripts/. G36 can land in any order.

**The plan the check recommends.** Keep the scope's plan. It already leaves the least code: in parseCliArgs (scripts/lib/cli.mjs:57 and :63), replace `const value = inlineValue !== null ? inlineValue : argv[++i];` with `const value = inlineValue ?? flagValue(argv, ++i, \"a value\");` and shorten the next line to `if (value === \"\")`. I applied this to a scratch copy with perl (2 replacements) and ran a probe:
- The existing parse case is unchanged.
- `--base`, `--base=` and `--tag` still say \"requires a value\".
- `--base --json`, `--tag -x`, `--today --wave`, `--today \"\"`, `--plan --wave` and `--base --` are now refused with \"<flag> requires a value\".
- `--today=-1` still passes through to the caller's own check.

Do not unify parseCliArgs with parseReceiptArgs or the other copies of the check in this unit. That is a separate, wider lead.

Delete candidates for the PR report only, under writer rule 4: no caller uses parseCliArgs's `multi` or `allowPositionals` options at the tip. dated-records uses `defaults`; tally and godot-home use only `flags` and `values`. The writer lists them; deleting them is a separate delete unit.

LEAD-285: leave it, as the scope says.

**What the brief must carry.**
- Say that this unit changes tool behaviour on purpose, because writer hard limit 1 ("Structure only") would otherwise forbid it. G35's brief has the same kind of line. List the changes: (a) tally.mjs `--today` or `--plan` followed by a value that starts with `-` now exits 2 with "<flag> requires a value"; (b) dated-records.mjs `--base` or `--head` followed by a dash-led value gives "could not run: bad arguments: <flag> requires a value"; (c) through release-gate-receipt.mjs, `--today -1` now gets the tally's "--today requires a value" instead of its date error; (d) godot-home.mjs does not change because it has flags only. Inline `--x=-1` values still reach the caller.
- Say that work order 3 (pin first, see it pass on the unchanged code) cannot hold for the new assertions, because they pin new behaviour. They go in the same commit as the fix, and the PR says so. Every existing assertion in cli.test.mjs (lines 106-111), sitting-producers.test.mjs (555-608) and dated-records.test.mjs (the '--base' and '--base=' case near 308-316) must pass unchanged, with the same message text.
- Files the writer may change: scripts/lib/cli.mjs, scripts/lib/cli.test.mjs and scripts/gate/sitting-producers.test.mjs. Adding `["--base", "--head"]` to the dated-records.test.mjs refusal loop (scripts/dated-records.test.mjs) is optional; it expects /bad arguments: --base requires a value/. Nothing else may change, and no Markdown page changes: `git grep` for parseCliArgs, flagValue and parseReceiptArgs in *.md printed 0 lines.
- Do not touch scripts/hooks/pre-push.mjs (G35 owns it), receipt-cli.mjs or the other scripts that copy the dash check. List those copies in the report as a new lead: format-changed.mjs:37, ensure-node-modules.mjs:84, pre-push.mjs:496, sketch-fast.mjs:285, token-diff.mjs:638/643, receipt-cli.mjs:36 (checks `--` only), world1-bands.mjs:612 and lyria-tune.mjs:146.
- List as delete candidates, without deleting them: parseCliArgs's `multi` and `allowPositionals` options have no caller outside cli.test.mjs.
- LEAD-285 is closed with no change. The PR text gives the evidence: nothing at the tip makes a `claim-<pid>-` name (the only maker is machine-lock.mjs acquireSlot, which makes tickets); origin/main still does, because G24 f0370285d is not on main; a stale claim is swept after STALE_CLAIM_MS whatever its process (the claim-1-hung test at sketch-smoke.test.mjs:878); a live old waiter leaves the list when it renames its claim into a slot; and the names test at sketch-smoke.test.mjs:978-979 pins the block that LEAD-223 chose. The pool row's "a stale one waits for its process to end" is wrong.
- Checks: run the Node checks only (the cli, sitting-producers, dated-records, gate, pc and godot-home tests, npm test, npm run lint:js and format-changed against origin/entropy/gate). Waive Godot and sketch:fast as G35's brief does, because no file the game loads changes. Run every command in the foreground.
