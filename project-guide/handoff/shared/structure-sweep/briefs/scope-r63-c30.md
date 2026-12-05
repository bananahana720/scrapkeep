# Scope of unit C30, round 63

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C30: One test keeps the rogue ids of DeathCause.ROGUES and Rogue.ROWS equal (LEAD-386)

**Why.** LEAD-386 (pool.tsv line 605, kind C, risk low, status open, no unit yet) says the rogue ids are listed twice: in `DeathCause.ROGUES` (src/core/death_cause.gd:11, names for the death line) and in `Rogue.ROWS` (src/combat/rogue.gd, the per-rogue data). Nothing checks that the two sets match. A rogue added only to `Rogue.ROWS` would get no name on the death line (`DeathCause._who` returns "") and would show a bare id in `Combat.kind_label` (combat.gd:4513-4517, the only other reader of `DeathCause.ROGUES`).

Deriving one table from the other costs more and buys nothing:
- `DeathCause` cannot read `Rogue.ROWS`. Under TADR-014 `core` is layer 1 and `combat` is layer 4, so that load would break lint rule L20.
- `Rogue.ROWS` cannot take its keys from `DeathCause.ROGUES`. ROWS holds per-rogue data, and a GDScript const cannot be built by a loop. It would have to become a static var or a function, and 42 places read `Rogue.ROWS`/`Rogue.MODELS` (`git grep -n -P 'Rogue\.ROWS|Rogue\.MODELS' fa8e6dcb1 -- sketches/core-loop | wc -l` printed 42).
- Moving ROWS down into `src/core` would put combat data in the shared-facts layer.

The test is three added lines and changes no game code.

I chose the place for the check from these searches:
- `git grep -n -P 'DeathCause\.ROGUES|ROGUES\b' fa8e6dcb1 -- sketches/core-loop` printed 5 hits: death_cause.gd 11, 87 and 88, and combat.gd 4514 and 4515. So the only readers are `DeathCause._who` and `Combat.kind_label`.
- `git grep -n -P 'DeathCause' fa8e6dcb1 -- sketches/core-loop/tests` found 6 test files. None of them loads both tables. `death_cause_test.gd` loads DeathCause but not Rogue, and it starts with d, so it belongs to candidate T37.
- `tests/dev_boundaries_owners_test.gd` also starts with d (T37), and it loads neither table.
- `tests/table_invariants_test.gd` already preloads Rogue at line 19, and its `_rogues_are_bosses` (lines 127-130) loops over `Rogue.ROWS`. No in-flight unit or round-63 candidate owns it. So the check goes there.

**Files it would change.**
- sketches/core-loop/tests/table_invariants_test.gd

**Searches it ran.**
- git grep -n 'LEAD-386' on pool.tsv at fa8e6dcb1 printed 1 row: line 605, `LEAD-386 leads C low open`, no unit
- git grep -n -P 'DeathCause\.ROGUES|ROGUES\b' fa8e6dcb1 -- sketches/core-loop printed 5 hits (design-v3 excluded): death_cause.gd lines 11, 87 and 88; combat.gd lines 4514 and 4515
- git grep -n -P 'Rogue\.ROWS|Rogue\.MODELS' fa8e6dcb1 -- sketches/core-loop | wc -l printed 42. 27 hits are in tests/, and table_invariants_test.gd:128 is the `_rogues_are_bosses` loop
- git grep -n -P 'DeathCause' fa8e6dcb1 -- sketches/core-loop/tests | cut -d: -f2 | sort | uniq -c printed 6 files: death_cause_test 21, death_summary_loop_test 4, experimental_live_game_test 3, old_works_screens_hand_test 2, spine_arena_retry_test 2, w50_all_worlds_map_standard_test 5. None preloads Rogue
- git grep -n -P 'BOSS_KINDS\s*:?=' fa8e6dcb1 -- sketches/core-loop/src printed 2 hits: elements.gd:44, which lists all three rogue ids, and ink_outline.gd:21, which lists no rogues
- git grep -n -P 'fast-lane sources|smoke:' fa8e6dcb1 -- tests/table_invariants_test.gd printed 0 hits, so there are no tool-read markers to keep
- git grep -n -P 'table_invariants' fa8e6dcb1 -- scripts tools tests printed 2 hits outside the file: selection-mutation.test.mjs:203 (the folder-guard list) and sketch-fast.timings.json:1190
- git grep -n -P 'L20' showed rule L20 in scripts/sketch-lint.mjs:28. adr/TADR-014-source-layer-order.md puts core in layer 1 and combat in layer 4, and a script may load only its own layer or one below

**Parts.**
- **Preload DeathCause in the test.** In sketches/core-loop/tests/table_invariants_test.gd, add `const DeathCause := preload("res://src/core/death_cause.gd")` after the `const Rogue := preload(...)` line (line 19).
- **Per-rogue name check inside the existing loop.** In `_rogues_are_bosses`, inside `for id in Rogue.ROWS:`, after the BOSS_KINDS check, add `_t.check("rogue %s has a death-line name" % id, DeathCause.ROGUES.has(id))`. It fails when a rogue is in ROWS but not in ROGUES.
- **Size check after the loop.** After the loop, at function indent, add `_t.eq("death-line rogue names match the rogue rows", DeathCause.ROGUES.size(), Rogue.ROWS.size())`. It fails when a rogue is in ROGUES but not in ROWS. With the per-id check it covers both directions, and neither check depends on key order. Two lines, so no helper. Add no comment, and leave the existing comment above the function as it is.

**Left, with reasons.**
- Do not derive either table's keys from the other. src/core cannot load src/combat (TADR-014, lint L20). Making `Rogue.ROWS` derived would turn a const into a static var or function read in 42 places, which is more code and a new layer.
- Do not use the one-line `_t.eq(.., DeathCause.ROGUES.keys(), Rogue.ROWS.keys())`. It also fails when the keys are only reordered, which changes nothing a player sees. Some tests read `Rogue.ROWS.keys()[0]`, so the order is real, but this check is about which rogues exist, not their order.
- Do not touch tests/death_cause_test.gd or tests/dev_boundaries_owners_test.gd. Both start with d and belong to candidate T37.
- Leave `Elements.BOSS_KINDS` (elements.gd:44) alone. It is a third list of rogue ids, but it holds non-rogue ids too, and `_rogues_are_bosses` already checks it one way. No change there is needed.

**Done looks like.** On `tests/table_invariants_test.gd` at fa8e6dcb1 plus the 3 added lines, the test passes with 381 checks. It fails with a fourth rogue in `Rogue.ROWS` only. It also fails with a fourth rogue in `DeathCause.ROGUES` only. No other file changes and no comment is added.

I showed all of this in a scratch copy: /private/tmp/claude-501/-Users-hanabanana-projects-scrapkeep/79707b26-2e8f-437b-9fb1-2b0abf19b2b0/scratchpad/c30 (archive of fa8e6dcb1 sketches/core-loop, HOME set to a scratch folder, `--headless --import` took 25 s, then `-s tests/table_invariants_test.gd`):
- base: exit 0, `table_invariants_test: PASS (381 checks)`, `[death-line rogue names match the rogue rows] got 3, want 3 -> PASS`.
- plantA: `rogue_fourth` added to `Rogue.ROWS`, and also to `Elements.BOSS_KINDS` so that only the new check can catch it. Exit 1, `FAIL (2 of 383 checks)`: `[rogue rogue_fourth has a death-line name] -> FAIL` and `got 3, want 4 -> FAIL`.
- plantB: `rogue_fourth` added to `DeathCause.ROGUES` only. Exit 1, `FAIL (1 of 381 checks)`: `got 4, want 3 -> FAIL`.
- restored: exit 0, PASS (381 checks).

`node --test scripts/ci/selection-mutation.test.mjs` on the scratch copy with the edit passed 19 of 19 (7 s).

Order with other units: no file overlap with D17, T35, B14, T36, T37 (d tests), T38 (f/g), T39 (h/j/k), G59 (the batch driver) or G60 (check:agents). C30 can land in any order. The writer should still confirm that G59's file list does not include tests/table_invariants_test.gd.

**Focused tests.**
- tests/table_invariants_test.gd (run alone: godot --headless -s tests/table_invariants_test.gd; expect PASS (381 checks))
- tests/death_cause_test.gd (reads DeathCause.ROGUES through DeathCause.line; it should not change, run as a sanity check)
- node --test scripts/ci/selection-mutation.test.mjs (table_invariants_test.gd is in its folder-guard list)
- npm run sketch:lint
- npm run sketch:fast -- --base <the unit's base>

**Risks.**
- New rogues must now go into both tables. A future unit that adds a rogue will fail this test until DeathCause.ROGUES has a name for it. That is the point of the check, and the failure message names the missing id.
- Adding a DeathCause preload means sketch:fast also picks this test when src/core/death_cause.gd or anything it preloads changes (event_kinds.gd, lore_rows.gd, pilot_story.gd). The cost is small: the timings file pins the test at 900.

**Not settled.**
- I could not run sketch-lint on the scratch copy: it calls git and stops with 'not a git repository'. The writer runs `npm run sketch:lint` in its worktree. I expect no lint impact, because tests/ is above every layer under TADR-014 and L20 does not read tests.
- I did not run sketch:fast. It needs the writer's worktree and the gate.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- No missed reader of DeathCause.ROGUES. `git grep -n -P 'ROGUES\b' fa8e6dcb1 -- . ':!*.md'` printed 7 hits. Two are pool.tsv and units.tsv prose (LEAD-155, LEAD-386, C28). The other five are the ones the scout named: death_cause.gd 11, 87 and 88, and combat.gd 4514 and 4515.
- The scope says tests/dev_boundaries_owners_test.gd 'loads neither table'. It preloads neither one directly, but line 112 pins `Combat.kind_label("rogue_crane") == "Gate Crane No. 14"`, and that reads DeathCause.ROGUES through combat.gd:4514. The plan does not touch that file (it belongs to T37), so nothing breaks.
- The tests that pin the rogue names by text are death_cause_test.gd:42, 43 and 82, dev_boundaries_owners_test.gd:112 and flow_sequence_pin_test.gd:39 (WANT_DEATH). I found them with `git grep -n -P 'kind_label|Gate Crane No|Haul Skip No|Cable Tender No' fa8e6dcb1 -- sketches/core-loop/tests sketches/core-loop/tools scripts`. The plan changes no table, so none of them is affected.
- More lists of rogue ids exist outside the two tables and are not part of this unit: enemy.gd:35 and :37 (_NON_ORDINARY), foreman.gd:442, tune_moments.gd:31-35, work_orders.gd:213/223/233, pilot_story_rows.gd:295/311/319/702/732/762, event_kinds.gd:264-274, and Rogue.MODELS (rogue.gd:34), which has the same keys as ROWS. I found them with `git grep -n -P 'rogue_(crane|skip|tender)' fa8e6dcb1 -- 'sketches/core-loop/src/*.gd'`. These are a possible future lead, not a reason to widen C30.

**Claims in the scope that are wrong.**
- Small error: the scope says dev_boundaries_owners_test.gd loads neither table. It does reach DeathCause.ROGUES indirectly, through Combat.kind_label at line 112. The conclusion still holds: that file belongs to T37, so the check goes in table_invariants_test.gd.
- Not wrong, just not stated: 381 is the check count after the edit. The test at fa8e6dcb1 runs 377 checks: the edit adds one per-id check for each of the 3 rogues, plus one size check. The scout's scratch logs confirm this: base.log and restored.log show 'PASS (381 checks)', plantA.log shows 'FAIL (2 of 383 checks)' and plantB.log shows 'FAIL (1 of 381 checks)'. No file pins the number 381; `git grep '381'` over tests/ and sketch-fast.timings.json found only unrelated hash and transform strings.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The scout's plan is the smallest one: 3 added lines in one file and no game code. Deriving one table's keys from the other is correctly ruled out. src/core cannot load src/combat (TADR-014, lint rule L20, scripts/sketch-lint.mjs:28), and turning Rogue.ROWS into a derived value would make a const into a static var or function, which is more code and a new layer. One small choice is left. With the new checks inside `_rogues_are_bosses`, the function name and the comment above it (table_invariants_test.gd:125-126, about BOSS_KINDS and frost-lock) cover only half of what the function checks. The writer may not add a comment, so either (a) keep the checks in the function as the lead row says and let the check labels carry the reason ('has a death-line name'), or (b) rename the function to something neutral like `_rogue_rows` and update its call at line 44, leaving the comment alone. Both stay inside the one file. I would take (a), since it changes the fewest lines. No other plan leaves less code.

**What the brief must carry.**
- Base is fa8e6dcb1 (or the gate tip at brief time). The only file the unit changes is sketches/core-loop/tests/table_invariants_test.gd. Confirm the base with `git rev-parse HEAD` before the first write.
- Exact edits: add `const DeathCause := preload("res://src/core/death_cause.gd")` after line 19 (`const Rogue := ...`). Inside `for id in Rogue.ROWS:` in `_rogues_are_bosses`, add `_t.check("rogue %s has a death-line name" % id, DeathCause.ROGUES.has(id))`. After the loop, add `_t.eq("death-line rogue names match the rogue rows", DeathCause.ROGUES.size(), Rogue.ROWS.size())`. Add no comment. Do not change the existing comment at lines 125-126.
- Expected result: the test goes from 377 to 381 checks and passes. Show the plant in a scratch copy, not in a commit. A fourth rogue in Rogue.ROWS alone (and also in Elements.BOSS_KINDS, so that only the new check can catch it) must fail 2 checks. A fourth rogue in DeathCause.ROGUES alone must fail 1 check.
- Do not touch tests/death_cause_test.gd or tests/dev_boundaries_owners_test.gd (T37 owns the d tests), or any in-flight file of D17, T35, B14 or T36. No file overlaps T38, T39, G59 or G60, so C30 can land in any order.
- Do not compare `.keys()` arrays directly, because that would also fail on a change of key order alone. Do not derive either table from the other (TADR-014, L20).
- Checks: run the test alone headless with HOME set to a scratch folder under artifacts/local/, then `node --test scripts/ci/selection-mutation.test.mjs` (table_invariants_test.gd is in its folder-guard list at line 203; adding a preload does not change that list), `npm run sketch:lint`, and one plain `npm run sketch:fast -- --base origin/entropy/gate`. The pull request text says that the new DeathCause preload means sketch:fast will now also pick this test when death_cause.gd or its preloads (event_kinds.gd, lore_rows.gd, pilot_story.gd) change.
- Report the other lists of rogue ids (enemy.gd:35/37, foreman.gd:442, tune_moments.gd:31-35, work_orders.gd, pilot_story_rows.gd, event_kinds.gd:264-274, Rogue.MODELS) in the pull request text as a possible follow-up lead. Do not change them.
