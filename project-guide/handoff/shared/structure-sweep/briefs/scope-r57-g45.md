# Scope of unit G45, round 57

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** G45: model-receipts checks public cited names (LEAD-351, plus the public-name point of LEAD-184)

**Why.** LEAD-351 holds. `citedNames` in scripts/gate/model-receipts.mjs (line 430 at 80ed26881) collects only names that begin with an underscore, using `/(?<![\w\]>])_+[A-Za-z]\w*/g`. Its only callers are in scripts/gate/model-receipts.test.mjs: the `unhomedNames` helper (line 239) and the test at line 263. That helper drives the test "every underscore-led name a model's spec or coverage page cites lives in one of its covered files" (line 245). So public citations go unchecked. For example, references/coverage.md lines 7, 10 and 36 cite `sketches/core-loop/src/game.gd` `screen_key`, and RunFlow.tla line 26 cites `game.screen_key`. I tested this on a scratch copy. I renamed screen_key to route_screen_key in both game.gd and its one caller, ui/screens.gd:1349. On the unchanged script all 29 tests still pass. With the change below, the test fails on 'run-always-ends screen_key'.

LEAD-184 (open, unassigned) makes the same point first: the pages cite public names such as bolt_record, fire_line and run_balance that nothing checks. This unit closes that point. LEAD-184's other points stay open; see "leave".

The fix is small: about 4 lines in one function and 3 test lines. It adds no layer and does not change the signature. Of the patterns I measured, it is the only one that adds about 195 checked names without flagging any false misses.

**Files it would change.**
- scripts/gate/model-receipts.mjs
- scripts/gate/model-receipts.test.mjs
- .agents/skills/scrapkeep-verify-formal/SKILL.md

**Searches it ran.**
- git grep -n -w 'citedNames' 80ed26881 -> 6 hits: pool.tsv:570 (LEAD-351), model-receipts.mjs:430 (definition), model-receipts.test.mjs:21 (import), :239 (unhomedNames), :263-265 (three asserts). produce()/buildReceipt never call it, so no TLC receipt output changes
- git grep -n -w 'screen_key' 80ed26881 -- .agents/skills/scrapkeep-verify-formal -> 5 hits: models/RunFlow.tla:26, references/coverage.md:7,10,36, references/lessons.md:11, replay/new_run_under_swipe.gd:40
- git grep -n -w screen_key 80ed26881 -- sketches/core-loop/src -> 4 hits: game.gd:1156,1161,1213 (definition) and ui/screens.gd:1349 (caller game.screen_key)
- git grep -n -P 'underscore-led' 80ed26881 -> 3 hits: .agents/skills/scrapkeep-verify-formal/SKILL.md:16, model-receipts.test.mjs:240 (assert message), :245 (test title)
- git grep -n -P 'citedNames|model-receipts' on pool.tsv -> LEAD-351 (open) and LEAD-184 (open, same first point plus 4 more); LEAD-37/119/151 unrelated
- pool rows with unit C22/C23/G46/T27/D12/T28 -> none assigned yet; only T25 rows (LEAD-313, LEAD-342) are in flight
- Node probes on a scratch archive (scripts, .agents/skills/scrapkeep-verify-formal, sketches/core-loop/src) over all 11 ROWS, counting names not found in any covered file: every lower-case word containing an underscore found 357 new names, 97 unhomed (noise); any backticked lower-case word found 359, 39 unhomed (commit hashes, cfg names, prose); `<word>.<name>` with no filter found 144, 36 unhomed (md, mjs, sh, TLA record fields); `<covered-basename>.<name>` found 65 public names, 0 unhomed, but needs a second parameter and picks up `gd` from `game.gd`; a backticked name right after a backticked src path found 18 public names, 0 unhomed; a bullet line `- path.gd:` found 159, 0 unhomed; CHOSEN, a backticked `[a-z][a-z0-9_]*` anywhere after the first backticked src path on a line, 0 unhomed (`svWon` was the one miss before upper case was excluded)
- Cited names per row, before -> after: total 288 -> 483. run-always-ends 26->46, rewards 26->41, hazards 5->5, flood 10->10, destructibles 20->36, yard-lock 31->59, earned-save 16->31, deferred 61->95, brindle 19->19, sound 31->67, weapon-cadence 43->74
- node --test scripts/gate/model-receipts.test.mjs on the scratch copy: unchanged code 29/29 pass; with the change and new asserts 29/29 pass; new test file on unchanged script: test 15 fails (pass 28, fail 1); full rename plant of screen_key in game.gd and screens.gd: after fails test 14 on 'run-always-ends screen_key', before passes 29/29

**Parts.**
- **scripts/gate/model-receipts.mjs citedNames.** Keep the underscore match. Also collect, from each line of the page above its `## Sync history` heading that holds a backticked `${SRC}/` path, every backticked name matching `[a-z][a-z0-9_]*` from that path to the end of the line. Return the sorted union. Tested body:
  const live = text.split(/^## Sync history[ \t]*$/m)[0];
  const cited = live.split("\n").flatMap((line) => {
    const at = line.indexOf(`\`${SRC}/`);
    return at < 0 ? [] : [...line.slice(at).matchAll(/`([a-z][a-z0-9_]*)`/g)].map((m) => m[1]);
  });
  return [...new Set([...(live.match(/(?<![\w\]>])_+[A-Za-z]\w*/g) ?? []), ...cited])].sort();
The pattern takes snake_case names only. It skips TLA names (CamelCase), constants (UPPER), paths and cfg names (they contain / or -), and dotted calls. The signature citedNames(text) does not change and no other caller exists. Specs gain nothing, because no spec line holds a backticked src path. Add no comment.
- **scripts/gate/model-receipts.test.mjs, test at line 258.** After the line `assert.deepEqual(unhomedNames({ spec, page, files: [home, "var _gone := 0\n"] }), []);`, add (it must come after `home` is defined):
  const listed = "- `sketches/core-loop/src/game.gd`: `screen_key`, `gone_public` (`cfg-name`)\nprose `not_cited`\n";
  assert.deepEqual(citedNames(listed), ["gone_public", "screen_key"]);
  assert.deepEqual(unhomedNames({ spec, page: listed, files: [home, "func screen_key(k):\n\tpass\n"] }), ["gone_public"]);
This fails on the unchanged script and passes after the change, as checked on the scratch copy. Let oxfmt wrap the long lines. If it fits, extend the test title to say it also covers public names on a covered-path line.
- **scripts/gate/model-receipts.test.mjs, lines 240 and 245.** Change the wording only. Line 240's message 'the spec and the page cite no underscore-led name' becomes '... cite no name'. Line 245's title 'every underscore-led name a model's spec or coverage page cites ...' becomes 'every name a model's spec or coverage page cites ...'. No check changes. Nothing else greps these titles; 'underscore-led' has 3 hits in the tree.
- **.agents/skills/scrapkeep-verify-formal/SKILL.md line 16.** Rule 3 says the test 'fails on every underscore-led name a spec or coverage page still cites'. Change it to say the test fails on every underscore-led name, and every backticked lower-case name on a coverage-page line after a backticked covered path, that none of that page's covered files holds. Keep the `## Sync history` clause. SKILL.md is not in scripts/ci/dated-records.json, so it may be edited.
- **records.** The writer's report should say that LEAD-351 is closed and that LEAD-184's public-name point is closed while its other points stay open. The Gate writes the pool.tsv status itself.

**Left, with reasons.**
- The spec-side form `game.screen_key` in RunFlow.tla:26 stays unchecked. Catching it needs the covered-file basenames passed in as a second parameter, which widens the interface. The coverage page's own citation of screen_key (coverage.md:7,10,36) is now checked, so a rename is caught there.
- Rows hazards-hit-everyone, flood-never-held and brindle-presses gain no names. Their pages cite public names in class-dotted form (`HazardHits.strike`) or in prose, not after a backticked path line. That form is left out because the broader patterns flagged up to 97 false misses.
- LEAD-184's other points stay open. First, NODE_PATH_RULES in scripts/sketch-fast.mjs maps no covered file to this test; T25 owns that file, so this unit cannot change it. Second, coveredFiles reads the sync history. Changing that alters which files produce() diffs for drift, so it is a separate unit. Third, a name counts as present anywhere in any covered file rather than in the file it is cited with. A stricter per-file check is a bigger change.
- Guard against a commit hash on a covered-path line. A letter-led hex token such as `fcaa784b6` would match `[a-z][a-z0-9_]*`. Today no hash sits on such a line above a `## Sync history` heading (I checked all 11 pages), so the probe found 0 misses. A hash-exclusion lookahead would be code for a case that does not exist yet.

**Done looks like.** The unit is done when citedNames returns underscore names plus backticked snake_case names that follow a backticked sketches/core-loop/src path on the same line, above `## Sync history`. The new asserts must fail on base 80ed26881 and pass after the change. `node --test scripts/gate/model-receipts.test.mjs` must pass 29/29 on the tree as it stands: no existing coverage page or spec newly fails, because every one of the 195 added names is found in a covered file. A full rename of screen_key in game.gd and screens.gd must make the test fail with 'run-always-ends screen_key'. SKILL.md rule 3 describes the wider check. Lint and format must be clean.

**Focused tests.**
- node --test scripts/gate/model-receipts.test.mjs
- node --test scripts/gate/model-receipts.test.mjs with the new asserts against the base script first (expect 1 failure in the name-check test), then against the changed script (expect 29/29)
- Scratch plant, not committed: rename screen_key in sketches/core-loop/src/game.gd and src/ui/screens.gd, then run the test and expect a failure naming 'run-always-ends screen_key'; revert
- npm run lint:js and npm run format:check (oxlint and oxfmt over scripts)
- npm run check:skills (SKILL.md edit)
- npm run check:docs
- npm run sketch:fast -- --base <stage> (rule 4)

**Risks.**
- No receipt in the tree newly fails. All 11 ROWS pages and specs pass with the change, and 288 checked names become 483. TLC receipt output is unaffected because produce() and buildReceipt never call citedNames.
- Future coverage-page edits get stricter. Any backticked lower-case word on a line holding a covered path must now exist in a covered file. That is intended, but a writer citing a prose word in backticks on such a line will hit it.
- Presence is still checked against any covered file. A half-done rename that leaves a caller in another covered file still passes (this is LEAD-184's last point). A complete rename is caught.
- Overlap with in-flight T25: none at the file level. T25 owns tests/tree_bot_test.gd, tests/seed_replay_test.gd, scripts/sketch-fast.mjs and scripts/ci/selection-mutation.test.mjs, none of which G45 touches.
- Overlap with other candidates: D12 (Markdown pointers in code and data) may touch scripts/gate/model-receipts.mjs. It holds `.md` pointers in the ROWS `coverage` fields and in the findJar error text that says 'see .agents/skills/scrapkeep-verify-formal/SKILL.md'. D12 might also edit SKILL.md. Those hunks are separate from citedNames and SKILL.md line 16, so either order merges cleanly. Land G45 first because it is smaller, and have D12 rebase. I see no file overlap with C22, C23, G46, T27 or T28 from their titles; their scoping should confirm this.

**Not settled.**
- I did not see the file lists of D12 and G46, so the overlap with them is inferred from their titles only.
- I did not run oxfmt or oxlint in the scratch copy (no node_modules there). The writer must let oxfmt wrap the long new test lines.
- Whether to also close LEAD-184's coveredFiles-reads-sync-history point here. It changes which files produce() diffs for drift, so I left it out as behaviour beyond this lead.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor miscount only: `git grep -n -w citedNames 80ed26881` prints 7 lines, not 6 (pool.tsv:570, model-receipts.mjs:430, model-receipts.test.mjs:21, 239, 263, 264, 265). The callers are the ones the scope names, so the plan is unaffected.
- 'about 195 checked names' is the sum over rows (288 -> 483). Across rows it is 159 distinct public names. About 30 of them (row:name pairs) have no func, var, const or signal definition in any covered file and match only as a string or a usage. Examples: sound-arbiter-safe `dead`, `idle`, `menu`, `launch`, `radio`, `warden_engaged`; weapon-cadence-safe `run_ended`, `run_started`, `mounted`, `dismounted`; yard-lock-safe `horizon_optic`, `long_barrel`, `focus_lens`, `within_m`. Short common words like `idle` and `menu` pass almost trivially. This is LEAD-184's 'present anywhere, even in a string' point, which the scope already leaves open. It does not break anything, but 'closes the public-name point' slightly overstates how strong the check is.

**Overlap with the unit in flight.**
- T25 (tests/tree_bot_test.gd, tests/seed_replay_test.gd, scripts/sketch-fast.mjs, scripts/ci/selection-mutation.test.mjs): no file overlap. G45 does not need sketch-fast.mjs, because the model-receipts test already runs in CI on any src change: scripts/ci/affected.mjs sets node=true when the change touches a Godot path, and a scripts/ change matches NODE_PATTERN.
- C22 (cancel_attack and the rest of LEAD-307) and C23 (_parts): no file overlap, and no interaction through the new check. `git grep -P '\b_?(knocked_speed|end_attack|clear_telegraph|rest|on_player_hit|on_slammed|parts|cancel_attack)\b'` over the coverage pages and .tla specs finds only TLA variables (`rest`, `parts` in RunFlow and HazardCycle), prose and one `build/parts.gd` path. No covered page cites any of these as a backticked name after a src path, so making them public cannot trip the widened check.
- D12 (Markdown pointers in code and data) may touch scripts/gate/model-receipts.mjs at the findJar error text (line 586, '... see .agents/skills/scrapkeep-verify-formal/SKILL.md'), and possibly SKILL.md. Those hunks are separate from citedNames (line 430) and SKILL.md line 16. Land G45 first because it is smaller, and have D12 rebase.
- G46, T27, T28: from the titles, no file overlap is expected. Their file lists were not available, so this is not settled.

**The plan the check recommends.** None smaller worth taking; the plan holds as scoped. I re-ran it on a scratch archive of 80ed26881 (scripts, .agents/skills/scrapkeep-verify-formal, sketches/core-loop/src). Base: 29/29 pass. The scoped citedNames body plus the three new asserts: 29/29 pass. The new asserts against the base script: 28 pass and 1 fails (the 'the name check fails on a name no covered file holds...' test). Plant: renaming screen_key to route_screen_key in game.gd and ui/screens.gd (0 old names left) gives 1 failure with actual ['run-always-ends screen_key']. Per-row counts match the scope exactly (288 -> 483). All of LEAD-184's example names (bolt_record, fire_line, detonate, run_balance) and LEAD-351's screen_key are now checked. Spec files gain nothing: `git grep -c '`sketches/core-loop/src/'` over models/*.tla gives 0, and the 11 coverage pages have 3 to 37 such lines each. Writing the line filter as one multiline regex would save about a line and read no better, so keep the scoped body.

**What the brief must carry.**
- Base 80ed26881efb151c7280099e6982008c72f3e644. The files the writer may change are scripts/gate/model-receipts.mjs (citedNames only, line 430), scripts/gate/model-receipts.test.mjs (lines 240 and 245 wording, plus three asserts after line 269's `unhomedNames(... [home, "var _gone := 0\n"])` line) and .agents/skills/scrapkeep-verify-formal/SKILL.md (line 16, rule 3 only). Leave pool.tsv to the Gate.
- `SRC` is already a module-level const in model-receipts.mjs (line 11), so citedNames needs no new import or parameter. Keep the signature `citedNames(text)`.
- Rewording line 240 to '... cite no name' keeps the existing `assert.throws(..., /cite no/)` at line 273 matching. Check this. Nothing else pins the test title: `git grep -P 'lives in one of its covered files|underscore-led'` finds only the test file and SKILL.md:16.
- Run oxfmt (`npm run format:check`, or the repo's format fixer) after the edit. The new test lines and the final `return` line in citedNames run past the print width, and the writer must not hand-wrap them against the formatter.
- State the known limit in the report without fixing it. About 30 of the added names, such as `idle`, `menu`, `dead`, `run_ended` and `horizon_optic`, match covered files only as strings or uses, because the check is presence anywhere. That is LEAD-184's last point, which stays open, along with its NODE_PATH_RULES point (scripts/sketch-fast.mjs belongs to T25) and its coveredFiles-reads-sync-history point.
- Warn in SKILL.md rule 3, or at least in the report, that a backticked lower-case word or a letter-led commit hash after a backticked covered path, above `## Sync history`, now has to exist in a covered file. Today there are 0 such misses across all 11 pages. yardlock-coverage.md line 90 holds a hash before the path, so it is not caught.
- Checks: `node --test scripts/gate/model-receipts.test.mjs` passes 29/29 after the change. The new asserts must fail on the base script first (expect pass 28, fail 1). Run the scratch screen_key rename plant, which is not committed. Then run `npm run lint:js`, `npm run format:check`, `npm run check:skills`, `npm run check:docs` and `npm run sketch:fast -- --base <stage>`, each in the foreground to completion.
