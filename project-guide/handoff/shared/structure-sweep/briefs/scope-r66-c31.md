# Scope of unit C31, round 66

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C31: _reenter_space carries its Jolt quirk tag, and a test checks Rogue.MODELS holds every row id (LEAD-399, LEAD-394)

**Why.** LEAD-399: `_reenter_space` (sketches/core-loop/src/combat/combat.gd:601, its only caller is spawn_enemy at line 565) works around Jolt (project.godot line 28 sets 3d/physics_engine="Jolt Physics"). The only explanation was the header of tests/spawn_physics_place_test.gd. T45 deleted it in commit 0fada0a53. Before that it was the function comment from d2eab4b35, which the G23 src strip removed. combat.gd has 0 `# quirk:` lines today, so a reader cannot see why the function leaves the physics space and joins it again. LEAD-394: `Rogue.MODELS` and `Rogue.ROWS` (src/combat/rogue.gd lines 34 and 16) each hold rogue_crane, rogue_skip and rogue_tender. `MODELS[...]` is read without `.get` at rogue.gd:409 (_build_model), 430 (_model_scene) and 479 (_pose_model), and in tests/enemy_rogue_asset_test.gd:34 and :60. I measured both directions in Godot 4.7.2 headless on a scratch copy. A row with no model already turns enemy_rogue_asset_test red (exit 1, 3 FAIL checks, 2 SCRIPT ERROR 'Invalid access to key rogue_skip'), but only through side effects. A model with no row (planted `rogue_ghost`) passes every test (exit 0, 0 FAIL). One explicit key-set check names the cause and closes the second direction for two lines of test code.

**Files it would change.**
- sketches/core-loop/src/combat/combat.gd
- sketches/core-loop/tests/enemy_rogue_asset_test.gd

**Searches it ran.**
- git grep -n -P '_reenter_space' TIP -- sketches/core-loop: 2 hits, both in src/combat/combat.gd (call at 565, definition at 601)
- git log --oneline -S _reenter_space TIP -- sketches/core-loop/tests: 0 commits. The note never named the function. It was found with git log on tests/spawn_physics_place_test.gd: 0fada0a53 (T45 strip) deleted the 7-line header that explained the Jolt velocity read (item_fuzz seed 2751, 500 m/s shove). d2eab4b35 added the function and its original 2-line comment
- git show TIP:sketches/core-loop/project.godot | grep -i jolt: line 28 3d/physics_engine="Jolt Physics"
- git grep -n -P '# quirk:' TIP -- sketches/core-loop: 164 lines. In src/combat/combat.gd: 0. Format is `# quirk: <one sentence>` at column 0 above the function (e.g. enemy.gd:110, enemy.gd:969)
- git grep -n -P '(?i)jolt' TIP -- sketches/core-loop/src | grep quirk: 3 existing Jolt quirk tags (event_ground.gd:373, park_terrain.gd:870, :906)
- git grep -n -P 'Rogue\.MODELS|(?<![A-Z_])MODELS\[' TIP -- sketches/core-loop ':!sketches/core-loop/assets': 6 hits. 3 in rogue.gd (409, 430, 479), 2 in tests/enemy_rogue_asset_test.gd (34, 60), 1 unrelated local const in tests/special_rig_test.gd:24. assets/registry.d/rogue_*.json (3) and registry.json (3) name 'rogue.gd (MODELS, ...)' as their loader in text only
- git grep -n -P 'rogue_(crane|skip|tender)' TIP -- sketches/core-loop/src: 36 hits in 12 files (elements.gd BOSS_KINDS, enemy.gd:35 kind list and :37 _NON_ORDINARY, foreman.gd:442, rogue.gd, death_cause.gd ROGUES, event_kinds.gd E34-E39, pilot_story_rows.gd, work_orders.gd, tune_moments.gd 31-36, windup_rows.gd 78-82, rogue_director.gd:7 KINDS)
- git grep -n -P 'Rogue\.ROWS|RogueDirector\.KINDS|_NON_ORDINARY' TIP -- sketches/core-loop/{tests,tools,src}: 40 hits. Tests that already loop over every Rogue.ROWS id: enemy_rogue_asset_test:25, rogue_phase_test:26, fleet_rogue_hand_test:164, attack_rows_test:171, windup_rows_test:39, combat_rogue_test:17, table_invariants_test:129 (C30's check, in _rogues_are_bosses)
- git grep -c -P 'combat\.gd:\d+' TIP -- .: 27 files cite combat.gd by line number. The code-citation check (tests/unit/code_citations_case.gd) pins only the fixed history token 'combat.gd:488' on 4-park_sinkhole.md, which sits above line 601, so it is unaffected. CUSTOMIZE.md:347 cites combat.gd:2551-2552, which D21 replaces with a name
- git grep -n -P 'quirk' TIP -- scripts tests tools (non-.gd): no test pins a count of quirk tags. scripts/lib/comment-lines.mjs QUIRK_TAG '.gd': /^# quirk: \S/
- node scripts/strip-comments.mjs --dry-run on a scratch combat.gd with the proposed tag: 'would delete 0 in 0 of 1 files' (the judge classes it as quirk)
- Godot 4.7.2 headless on a scratch copy (HOME in scratchpad, import 15 s), running tests/enemy_rogue_asset_test.gd with the proposed check. Clean: exit 0, 0 FAIL, check PASS. Planted extra MODELS key rogue_ghost: exit 1, 1 FAIL (the new check alone; without it the test passes with exit 0). Planted rogue_skip removed from MODELS: exit 1, 4 FAIL (the new check plus the existing three), 2 SCRIPT ERROR

**Parts.**
- **LEAD-399: quirk tag at _reenter_space.** In sketches/core-loop/src/combat/combat.gd, add exactly one line at column 0, directly above `static func _reenter_space(body: CollisionObject3D) -> void:` (line 601): `# quirk: Jolt reads a kinematic body moved after it entered its space as a velocity over the next step, which shoves whatever stands along the move.` No other line in combat.gd changes. The token stream is identical, and spawn_enemy's place-before-add_child already has spawn_physics_place_test pinning it, so it needs no second tag.
- **LEAD-394: Rogue.MODELS key-set check.** In sketches/core-loop/tests/enemy_rogue_asset_test.gd `_run()`, right after `game.ctx.calm = true` and before `for kind in Rogue.ROWS:`, add `_check(Rogue.MODELS.size() == Rogue.ROWS.size() and Rogue.ROWS.keys().all(func(id): return Rogue.MODELS.has(id)),` with the continuation line `"every rogue row has a model and every model a row")`, using the file's own `_check(ok, label)`. It goes in this file, not beside C30 in tests/table_invariants_test.gd, because T51 strips table_invariants_test.gd this round. This file is the test that already owns rogue model assembly and both MODELS reads in tests, and no in-flight or round-66 unit owns it. Do not order-compare keys(), because a harmless reorder would turn it red. Show it red in the PR text on the two planted cases above: an extra MODELS key and a row with its model removed. Revert both plants.
- **LEAD-394 secondary lists (judged, left).** Leave. elements.gd BOSS_KINDS is held by C30's table_invariants check. windup_rows.gd rogue rows are walked by windup_rows_test:39 over Rogue.ROWS keys. rogue_director.gd KINDS maps each world to a ROWS id, checked in rogue_director_test:18. The tune_moments anthem keys are checked per kind through Audio.miniboss_tune == row.anthem in combat_rogue_test:94. enemy.gd:35 (kind list), enemy.gd:37 _NON_ORDINARY and foreman.gd:442 are unpinned, and a missing rogue there gives quiet wrong behaviour. The structural fix is to derive them from Rogue.ROWS, but rogue.gd extends enemy.gd, so enemy.gd cannot preload rogue.gd without a cycle. That fix is its own lead, not two lines here. The writer should add one pool row for it in the PR report, not in this unit.

**Left, with reasons.**
- tests/table_invariants_test.gd (T51 owns it this round; the MODELS check lives in enemy_rogue_asset_test.gd instead)
- spawn_enemy's place-before-add_child in combat.gd (no second tag; spawn_physics_place_test pins it)
- enemy.gd kind list and _NON_ORDINARY, foreman.gd:442 rogue list (cycle with rogue.gd; separate lead)
- the 27 pages that cite combat.gd by line number (they drift by one below line 601; D20/D21 and later doc units replace line cites with names; never edit a dated-records page)
- DESIGN-NOTES.md:3040, which already records the re-entry call

**Done looks like.** combat.gd has one `# quirk:` line directly above `_reenter_space`, and `node scripts/strip-comments.mjs --dry-run sketches/core-loop/src/combat/combat.gd` reports 0 deletions. enemy_rogue_asset_test.gd has one new `_check` for the MODELS/ROWS key sets that passes on the tip. The PR text shows that check FAIL on both planted cases (an extra MODELS key, where the test was green before, and a removed rogue_skip model), with both plants reverted. `node scripts/token-diff.mjs` against the base shows only the test's added tokens. The focused tests and `npm run sketch:fast -- --base entropy/gate` pass, and one independent review passes. No file of T47, T49, G61, T50 to T52, D20, D21, G63 or G64 is touched.

**Focused tests.**
- sketches/core-loop/tests/enemy_rogue_asset_test.gd
- sketches/core-loop/tests/spawn_physics_place_test.gd
- node scripts/strip-comments.mjs --dry-run sketches/core-loop/src/combat/combat.gd
- node scripts/token-diff.mjs
- npm run sketch:fast -- --base entropy/gate (one call; combat.gd picks a wide slate)

**Risks.**
- The combat.gd change selects a large sketch:fast slate even though the token stream is unchanged; batch everything in one invocation.
- Adding the line shifts every combat.gd line from 601 on by one, so stale line cites on design pages drift one more line. No check reads them except the fixed history token combat.gd:488, which is unaffected.
- No file-level overlap with any round-66 candidate or in-flight unit (T47, T49, G61). D21 edits CUSTOMIZE.md, which cites combat.gd:2551-2552 by line, but D21 turns that into a name, so either can land first. The two C31 parts are independent and fit one writer in one short session.

**Not settled.**
- I did not run windup_rows_test, rogue_director_test or combat_rogue_test with a planted rogue to prove they catch a missing rogue in their tables; that judgement comes from reading the cited lines only.
- I did not check whether sketch:fast's picker selects enemy_rogue_asset_test for a rogue.gd-only change. The writer names it as a focused test either way.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor naming slip: the scout calls enemy.gd:35 'the kind list'. It is `RING_OUT_KEPT` (lines 34-35, with `_ring_out_kept` built from it at :36), and `_NON_ORDINARY` is at :37. The judgement to leave it is still right, but a follow-up lead should name `RING_OUT_KEPT`.
- Minor: the scout lists `node scripts/token-diff.mjs` with no base. Its default base is origin/main (`resolveDefaultBase`, token-diff.mjs:556), so it would compare against the whole entropy history and not against the unit's base. The CLI takes `--base <rev>` (token-diff.mjs:631).
- Wording only: the 'leave' part says the writer should 'add one pool row' for the enemy.gd/foreman.gd lists. Writers do not write canonical records. The writer should name the new lead in the PR report, and the coordinator adds the row to pool.tsv.

**Overlap with the unit in flight.**
- (none)

**The plan the check recommends.** The plan holds. One smaller form of the test line: `_check(Rogue.MODELS.has_all(Rogue.ROWS.keys()) and Rogue.ROWS.has_all(Rogue.MODELS.keys()), \"every rogue row has a model and every model a row\")`. It has no lambda and no size compare, still ignores key order, and catches both directions. I checked Dictionary.has_all on const dictionaries in Godot 4.7.2 headless on a scratch project: equal key sets print true, an extra key prints false. Put it where the scout says, in `_run()` of sketches/core-loop/tests/enemy_rogue_asset_test.gd, after `game.ctx.calm = true` and before `for kind in Rogue.ROWS:`, so it runs before the spawn that errors on a missing model. The quirk tag goes in sketches/core-loop/src/combat/combat.gd exactly as proposed, at column 0 directly above `static func _reenter_space` (line 601, one caller, spawn_enemy at line 565). It is 148 characters; the longest existing src quirk tags run 146 to 162, and no line-length lint covers .gd files. Its wording follows the note T45 deleted in 0fada0a53 ('Jolt reads a kinematic body moved after it entered as a velocity over the next step'), and enemy.gd extends CharacterBody3D, so 'kinematic' is accurate. No overlap at the file level with T47, T49, G61, T50, T51 (table_invariants_test.gd and boss.gd, not combat.gd), T52, D20, D21, G63 or G64, so C31 can land in any order. D21's CUSTOMIZE cite combat.gd:2551-2552 drifts by one line, but D21 replaces it with a name.

**What the brief must carry.**
- Run the token compare as `node scripts/token-diff.mjs --base <the brief's base commit>`, not with no base. With no base it compares against origin/main.
- Prefer `Rogue.MODELS.has_all(Rogue.ROWS.keys()) and Rogue.ROWS.has_all(Rogue.MODELS.keys())` inside the file's own `_check(ok, label)`, placed before the `for kind in Rogue.ROWS:` loop. Add no comment with it.
- Exact tag line, at column 0 directly above `static func _reenter_space(body: CollisionObject3D) -> void:` in sketches/core-loop/src/combat/combat.gd: `# quirk: Jolt reads a kinematic body moved after it entered its space as a velocity over the next step, which shoves whatever stands along the move.` No other line of combat.gd changes, and `node scripts/strip-comments.mjs --dry-run sketches/core-loop/src/combat/combat.gd` reports 0 deletions.
- Prove the new check red on two plants in a scratch copy, never committed: an extra MODELS key such as rogue_ghost (the test is green today without the check), and rogue_skip removed from MODELS. Report the exit code and FAIL count for each, and say whether each plant was red before the check existed.
- Do not edit project-guide/handoff/shared/structure-sweep/pool.tsv. Name the follow-up lead in the PR report instead: enemy.gd `RING_OUT_KEPT` and `_NON_ORDINARY`, and the rogue list at foreman.gd:442, are unpinned copies of the Rogue.ROWS ids.
- Do not touch tests/table_invariants_test.gd (T51 owns it this round) or any file of T47, T49, G61, T50, T52, D20, D21, G63 or G64.
- Confirm the base with `git rev-parse HEAD` before the first write. Run every shell, Godot and test command in the foreground to completion, and run the focused tests plus `npm run sketch:fast -- --base entropy/gate` in one sketch:fast invocation.
