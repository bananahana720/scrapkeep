# Scope of unit E5, round 49

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** E5: the run state's entrance codec (CORE-20's last part), sketches/core-loop/src/core/run_state.gd lines 1078-1399 at b248c795d

**Why.** Recommendation: leave it, and close CORE-20 with a reason. A move cannot land under the lint's rules unless it adds a layer, and it would also break rule 7. Details:

(1) The codec is RunState writing and reading its own state. to_entrance_doc and from_entrance_doc read or write eight private fields: _snapshot, _heft_class, _wear_accum, _seen_wardens, _tallies, _loaded_class_id, _stage_starts and _pocket_draw_entrance_doc. They also call snapshot(), tallies(), class_id(), ingots_to_doc(), ingots_from_doc(), reset_ingots() and the static _start_pick_from(). A static codec "over a RunState" in another file would either reach into those private members (rule 7 forbids it) or make them public (rule 7: never widen an interface to save lines).

(2) The lint's layer rule blocks any new home in src/core. The codec loads src/build/panels.gd and consumables.gd (lines 1254 and 1257), src/build/parts.gd (line 1383), src/world/pockets/pocket_draw.gd (lines 1105, 1243, 1394) and src/world/trade_pockets.gd (lines 1147, 1171, 1247, 1395). run_state.gd keeps every one of those loads for its other code: Panels at 311/526/535, Consumables at 540/566, trade_pockets at 46/182/908/1001, pocket_draw at 972, parts at 193/1034. So the 5 baselined upward pairs (lines 603-607 of scripts/sketch-lint.baseline.json) would stay, and a src/core/run_entrance.gd would add up to 5 new ones. The baseline may not grow, and lint rule L20 says "never list the pair".

(3) The lint's cycle rule (L16) blocks the validator-only slice too. validate_entrance_doc and _entrance_range_error need RunState's constants HEFT_CLASS_AT, INGOT_TIERS and CONSUMABLE_SLOTS_DEFAULT/MAX, and from_entrance_doc needs ENTRANCE_KEYS and ENTRANCE_OPTIONAL. So run_entrance.gd and run_state.gd would load each other, and run_state.gd is in no cycle today: it has no L16 baseline entry. Getting around that means moving those constants (more callers churn) or passing the four validators in as callables (a new layer).

(4) A src/world home would turn flow.gd's calls into upward loads instead. So the ~320 lines are not worth a layer, new coupling and ~30 renamed callers. The codec already sits in the module that owns the state, beside the same to_doc / validate_doc / from_doc shape that pocket_draw.gd and trade_pockets.gd use.

Formal model pages: the codec carries modelled state, and the pages cite its names. EarnedSave models death_save_spent and the parts, carried by to_entrance_doc, to_cleared_doc and from_entrance_doc. Rewards models the settled list, restored by from_entrance_doc. Both name those three functions, and validate_entrance_doc is never cited. A full move would mean editing EarnedSave.tla, Rewards.tla, the coverage pages and the replay script, and adding the new file to the coverage pages that scripts/gate/model-receipts.test.mjs checks.

Byte-for-byte proof: tests/run_save_bytes_test.gd already pins the written doc text and checks that a pinned save loads and writes the same text back. Any future move would use that test as its proof.

**Files it would change.**
- (none)

**Searches it ran.**
- git -C probe show b248c795d:sketches/core-loop/src/core/run_state.gd | grep -n -P '^(func|static func|const|var)': 1404 lines. The codec is lines 1078-1399: ENTRANCE_SCHEMA 1078, ENTRANCE_KEYS 1079, ENTRANCE_OPTIONAL 1087, to_entrance_doc 1090, to_cleared_doc 1166, _entrance_kind_ok 1185, validate_entrance_doc 1216, _entrance_range_error 1296, from_entrance_doc 1323. merge_retries_spent (1401) is not codec.
- git log -3 -- run_state.gd: d0270145f (E4, RunState.stash), 7e83df673, 363b75449
- git grep -c -P '\bENTRANCE_KEYS\b' (likewise ENTRANCE_OPTIONAL, ENTRANCE_SCHEMA, _entrance_kind_ok, _entrance_range_error, _pocket_draw_entrance_doc): used only inside run_state.gd (5, 5, 4, 9, 2 and 6 lines), plus 2 mentions in the frozen survey core.md. _pocket_draw_entrance_doc is shared with begin (181) and snapshot (971-972).
- git grep -c -P '\bto_entrance_doc\b': 64 lines. src: flow.gd:668 only. 21 test files (among them tests/bot_cadence_band_test.gd, owned by B11, and w50_systems_opt_regression_test.gd). Formal pages: EarnedSave.tla, earnedsave-coverage.md, rewards-findings.md, replay/reward_lost_on_continue.gd. Also CONTRACTS.md:853, the verify-game page save-and-continue.md and the frozen core.md.
- git grep -c -P '\bto_cleared_doc\b': 6 lines: flow.gd:1038 and 1191, tests/moss_last_call_test.gd, EarnedSave.tla, CONTRACTS.md:859
- git grep -c -P '\bfrom_entrance_doc\b': 61 lines: flow.gd:524, 17 test files, EarnedSave.tla, Rewards.tla:160, coverage.md:12, earnedsave-coverage.md, rewards-coverage.md:47, rewards-findings.md, the replay script, and the frozen core.md
- git grep -c -P '\bvalidate_entrance_doc\b': 46 lines: flow.gd:487, 19 test files, no formal page, no CONTRACTS row. pool.tsv and core.md mention it.
- git grep over tools, scripts and sketches/core-loop/scripts for the codec names: 0 callers
- git grep -n -P 'run_state' over scripts: sketch-lint.baseline.json L20 lines 603-607 (run_state -> consumables, panels, parts, pocket_draw, trade_pockets); model-receipts.test.mjs requires run_state.gd on the run-always-ends and rewards-banked-once coverage pages; scripts/ci/affected.mjs:15 lists run_state.gd
- grep of run_state.gd for Panels|Consumables|pocket_draw.gd|trade_pockets.gd|parts.gd: 19 lines, both inside and outside the codec, so no edge leaves run_state.gd if the codec moves
- git show scripts/sketch-lint.mjs: L20 (lines 1634-1690) refuses upward layer loads, with layers 'core,movement,build,combat,boss,world,...'. L16 (line 1479) refuses dependency cycles. run_state.gd has no L16 baseline entry.
- git grep -n -P 'run_entrance\.gd|RunEntrance': 0 hits
- git show tests/run_save_bytes_test.gd: it pins the written entrance-doc text (WRITTEN) and a loaded doc that must write back the same text (LOADED)
- grep of the six in-flight briefs (C15, B11, V8, K3, D7, T16) for codec callers and run_state: only B11's tests/bot_cadence_band_test.gd calls to_entrance_doc. The rest list E4's landed files and CONTRACTS.md rows (C15's boss scripts row; E4's run state section has landed).

**Parts.**
- **Close CORE-20 as left (the only part).** No code change. The Gate sets CORE-20 to 'left' in project-guide/handoff/shared/structure-sweep/pool.tsv, a live page and not a dated record. The reason: the entrance codec is RunState serialising its own private state (8 private fields). A separate file in src/core adds up to 5 upward pairs to the L20 lint list (panels, consumables, parts, pocket_draw, trade_pockets), and run_state.gd keeps all 5 for its other code. Loading RunState's constants back would make a 2-file L16 cycle. Avoiding both needs a callable hand-in layer or public members. tests/run_save_bytes_test.gd already pins the save text.
- **Rejected: full move to src/core/run_entrance.gd.** Would rename callers in flow.gd (lines 487, 524, 668, 1038, 1191), about 26 test files, EarnedSave.tla, Rewards.tla, coverage.md, earnedsave-coverage.md, rewards-coverage.md, rewards-findings.md, replay/reward_lost_on_continue.gd and CONTRACTS.md:853/859. The new file would reach into 8 private fields and add up to 5 L20 pairs. Leave.
- **Rejected: validator-only slice (constants, _entrance_kind_ok, validate_entrance_doc, _entrance_range_error; about 150 lines).** Pure static code with no private reach, but it adds 4 L20 pairs (panels, consumables, pocket_draw, trade_pockets), makes an L16 cycle through HEFT_CLASS_AT, INGOT_TIERS and CONSUMABLE_SLOTS_* in one direction and ENTRANCE_KEYS/OPTIONAL in the other, and renames 46 call lines across flow.gd and 19 test files. Leave.

**Left, with reasons.**
- The whole entrance codec stays in src/core/run_state.gd: see 'why'. It is the module that owns the state, and every move adds L20 pairs, an L16 cycle or a private reach.
- _pocket_draw_entrance_doc: the dictionary returned in a doc is updated in place by snapshot() at lines 971-972. Changing that is a behaviour change to saved data, not structure; out of scope.
- Stale line anchors in the formal pages, a note only: rewards-coverage.md:47 cites run_state.gd:1302 for the settled restore, which is now line 1379 (settled.assign). rewards-findings.md:137 cites run_state.gd:1112 for settled being optional, which is now ENTRANCE_OPTIONAL at line 1087. These belong to the formal skill's next sync, not to E5.

**Done looks like.** CORE-20 is marked left in pool.tsv with the reason above. No source, test or formal page changes. Overlap with this round's other candidates (W11, G35, T17, V9): none, because E5 touches no file. Even a pursued move would not share a file with them: W11 and G35 are lint and pre-push scripts, T17 is test stand-ins and statics, V9 is w50_asset_hooks.gd and the string-reach guard. With in-flight units, a pursued move would share only tests/bot_cadence_band_test.gd (B11), which calls to_entrance_doc, and CONTRACTS.md (C15 owns the boss scripts row only), so it would have to land after B11.

**Focused tests.**
- None needed for a leave. If the codec is ever moved, the proof is tests/run_save_bytes_test.gd (pinned written and loaded save text), tests/run_entrance_doc_test.gd, tests/invariant_guards_test.gd, tests/run_resume_worlds_test.gd, tests/run_save_interrupt_test.gd, the formal replay reward_lost_on_continue.gd, node scripts/sketch-lint.mjs --sketch core-loop (L16 and L20) and node --test scripts/gate/model-receipts.test.mjs.

**Risks.**
- If the Gate overrides and moves the codec anyway: the save format must stay byte for byte (the codec builds keys with doc.merge(..., true) after copying in extra, so key order and the in-place _pocket_draw_entrance_doc alias must survive). The rewards-banked-once and earned-save model rows would need fresh TLC receipts, because their coverage pages would gain a new file.

**Not settled.**
- I did not run the lint on a scratch copy with a trial run_entrance.gd. The L20 and L16 verdicts come from reading lintL20 and lintL16 and the baseline: run_state.gd keeps every one of its five upward loads outside the codec.
- Not checked: whether Godot 4.7.2 would even accept a run_state <-> run_entrance preload cycle at parse time. It doesn't matter, because L16 refuses it first.
- Whether pool.tsv's status column takes 'left' or another word for a closed-with-reason row: I did not read STRUCTURE-SWEEP.md's status vocabulary. The Gate should use whatever word the pool already uses.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- No code callers were missed. I re-ran the name counts at b248c795d over the whole tree: to_entrance_doc 64 lines in 31 files, from_entrance_doc 61 in 28, validate_entrance_doc 46 in 22, to_cleared_doc 6 in 5, ENTRANCE_KEYS 7 in 2 (run_state.gd and the frozen core.md), ENTRANCE_OPTIONAL 5 in 1, ENTRANCE_SCHEMA 4 in 1. A string-reach search (call/has_method style quoted names) returned 0. Over .tscn, .tres, tools/, scripts/ and sketches/core-loop/tools/, the only hit was the test name run_entrance_doc_test in scripts/sketch-fast.timings.json, which a leave does not affect.
- Missed pin that the closure itself would break: scripts/structure-sweep.mjs, which runs under `npm run check:docs` and so in the pre-push hook. Its POOL_STATUSES list is landed, in flight, open, closed and 'waits on Andrew', so the status 'left' fails. Its NEEDS_REASON list includes 'closed', so a closed row whose id STRUCTURE-SWEEP.md does not name outside the generated blocks also fails. And its LINE_CITATION check covers every line of STRUCTURE-SWEEP.md, rejecting 'line N', 'lines N' and 'file.gd:N'. The scope's reason text is full of line numbers, such as 'lines 1078-1399', 'run_state.gd:1302' and 'line 1254'.
- The live bullet on STRUCTURE-SWEEP.md, 'Round 48 started ... CORE-20's last part, the run state's entrance codec, waits for unit E4, which owns run_state.gd', goes stale once E4 has landed and CORE-20 is closed. The scope does not mention it.

**Claims in the scope that are wrong.**
- 'The Gate sets CORE-20 to left in pool.tsv' is wrong. 'left' is not a valid status: pool.tsv uses 'closed' (27 rows already have it, for example UI-05, VF-01 and LEAD-259), and scripts/structure-sweep.mjs refuses any other word.
- The reason does not go in pool.tsv. Under STRUCTURE-SWEEP.md section 'The surveys and the task pool', a closed row 'has its reason on this page'. The existing closures are bullets such as '- **UI-05 is closed.** ...' under 'Decisions Andrew can overturn', and the checker fails if the id is not named there.
- The 'done' line says 'No source, test or formal page changes' and treats pool.tsv as the only file that changes. The closure also changes STRUCTURE-SWEEP.md: a new closed bullet, the stale round 48 sentence, and the counts block that `node scripts/structure-sweep.mjs --write` regenerates (105 open becomes 104, 27 closed becomes 28).
- These claims check out at b248c795d: the codec sits between ENTRANCE_SCHEMA and from_entrance_doc, just before merge_retries_spent; it reaches 8 private fields (_snapshot, _heft_class, _wear_accum, _seen_wardens, _tallies, _loaded_class_id, _stage_starts, _pocket_draw_entrance_doc) and calls the static _start_pick_from; run_state.gd has exactly 5 L20 baseline pairs (consumables, panels, parts, pocket_draw, trade_pockets) and no L16 entry; and the code outside the codec keeps every one of those loads: Panels and Consumables preloaded at the top, trade_pockets in the trade_memory default, begin and the trade decision, pocket_draw in snapshot, and parts.bind_run in begin and restore. The leave verdict stands.

**Overlap with the unit in flight.**
- None at the writer level: a closure touches no source or test file. A move would have shared tests/bot_cadence_band_test.gd with B11, which calls to_entrance_doc.
- The only files the closure touches are coordinator records: project-guide/handoff/shared/structure-sweep/pool.tsv and project-guide/handoff/STRUCTURE-SWEEP.md. Every landing this round (C15, B11, V8, K3, D7, T16, and candidates W11, G35, T17, V9) also edits them through the Gate. So put the closure in the Gate's own records commit and rerun `node scripts/structure-sweep.mjs --write` after the last merge. It has no landing-order constraint with any candidate.

**The plan the check recommends.** The leave verdict stands, and no unit or writer is needed. Do not give E5 a row in units.tsv. In its next records commit on entropy/gate, the Gate (1) sets CORE-20's status in pool.tsv to 'closed'. Optionally it also fills the empty unit cell with 'P2 moved the pilot story's checker'; P2 has landed, so the checker accepts that. (2) The Gate adds one bullet under 'Decisions Andrew can overturn' on STRUCTURE-SWEEP.md, in the form '- **CORE-20 is closed** (4 December 2026). ...'. The bullet gives the reason by function and field name, never by line number: from_entrance_doc and to_entrance_doc are RunState writing and reading its own private fields. A file of its own in src/core would either reach into those fields or widen RunState. It would also add upward-load pairs that the lint baseline may not grow (to panels.gd, consumables.gd, parts.gd, pocket_draw.gd and trade_pockets.gd, every one of which run_state.gd keeps for its other code). And splitting out only the validators would make a load cycle through HEFT_CLASS_AT, INGOT_TIERS, CONSUMABLE_SLOTS_* and ENTRANCE_KEYS. tests/run_save_bytes_test.gd already pins the save text. (3) The Gate rewrites the round 48 sentence that says the codec 'waits for unit E4'. (4) It runs `node scripts/structure-sweep.mjs --write`, then `node scripts/structure-sweep.mjs` (or `npm run check:docs`), and pushes through the pre-push hook. The frozen core.md stays untouched; it is listed in scripts/ci/dated-records.json.

**What the brief must carry.**
- Use the pool status 'closed', not 'left'. The accepted words are landed, in flight, open, closed and 'waits on Andrew' (POOL_STATUSES in scripts/structure-sweep.mjs).
- Put the reason in a bullet on project-guide/handoff/STRUCTURE-SWEEP.md under 'Decisions Andrew can overturn' that names CORE-20 outside the generated blocks. The NEEDS_REASON check fails without it.
- Write no line numbers anywhere on STRUCTURE-SWEEP.md (the LINE_CITATION check rejects 'line N', 'lines N' and 'x.gd:N'). Name functions, constants and files, or give a git grep pattern.
- Update the round 48 bullet that says CORE-20's codec 'waits for unit E4', so the page does not hold two contradicting facts.
- Run `node scripts/structure-sweep.mjs --write` to regenerate the counts and rounds blocks, then run the check (`npm run check:docs`) before pushing.
- Do not edit project-guide/handoff/shared/structure-sweep/core.md. It is frozen in scripts/ci/dated-records.json.
- The stale run_state.gd and flow.gd line anchors in .agents/skills/scrapkeep-verify-formal/references/rewards-coverage.md and rewards-findings.md belong to a later formal-skill sync, not to this closure. Many of those anchors are stale, not only the codec ones.
