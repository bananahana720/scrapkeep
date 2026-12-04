# Scope of unit B10, round 45

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** B10 (TT-14, next cut of tools/bot_driver.gd): move the gate-leg prop-avoidance code (_gate_round_props, _gate_probe, _body_shapes, _prop_footprint, plus its two detour fields and four constants) word for word into a new tools/bot_gate_props.gd. The driver keeps one call to steer round props and one call to cancel a detour.

**Why.** Of the seams TT-14 leaves (_graph_path, the tree picks, the notes and the gate group), the prop-avoidance slice of the gate group is the only one that is whole and has no callers outside the driver. Its scope, read at 76d7704ab:

- **Size.** tools/bot_driver.gd is 4,155 lines. The block is 3254-3351 (98 lines, no comments). It has two fields (_gate_detour and _gate_detour_left, lines 255-256) and four constants used only inside it (GATE_PROBE at 104, GATE_TURN at 106, GATE_MARGIN at 107, GATE_DETOUR_SECONDS at 112).
- **Contact with the rest of the driver.** It reads _island_gates (passed per call), calls _count (passed as a Callable, the same way BotClimb gets Callable(self, "_ground_point")) and calls _flat. The rest of the driver touches it at four places: the call at 3181, and _gate_detour_left = 0.0 at 3119 (_on_offers), 3183 (the else branch of _to_gate) and 3224 (_switch_gate).
- **No outside callers.** None of the moved names appears outside the driver. No subclass overrides any of them. Nothing reads them by string. game is never reassigned (0 hits for `.game =`).
- **Nothing else changes.** It draws no random numbers and touches no signals. The physics ray queries run in the same order. The expected cut is about 100 lines off the driver, to about 4,055.

Why the other seams are left:
- **The tree picks** (_wire_tree, _on_world_one_tree_offered, _on_tree_offered, _answer_pending_tree, about 60 lines) have the widest outside surface:
  - tree_policy is set in bot_run.gd, self_play.gd (3 places), alpha_capture.gd, tests/trees/tree_bot_run.gd and bot_cadence_band_test.gd.
  - tree_picks is read in 4 test files, start() and record().
  - late_offer_policy and late_offer_counts are used in late_offer_test and bot_run.gd.
  - bot_run.gd:432 reads `_driver._tree_rng.state`.
  - Two tests call the private _answer_pending_tree or _on_tree_offered.
  
  Moving it means about 10 files change or forwarders stay behind.
- **The notes** are written from every hand: 85 _note lines and 46 _count calls in the driver, and _note is named in 20 outside files. A file move would rewrite most of the driver.
- **_graph_path** is one 27-line function. tools/bot_loops.gd:192 reaches it as `_driver._graph_path`, and tests/bot_rogue_rib_test.gd:103 overrides it in a subclass. Its real fault is `game.world.activities.get("_graph")`, a private read by string, and the fix for that is a public graph call in src/world/activities.gd, not a bot file.
- **The rest of the gate group** is tangled:
  - _to_gate shares _act, _climbing, _dips, _fight_way_up, _fight_climb, _boost_clock, source, _goal, trace and ticks.
  - _choose_gate draws from the driver's rng.
  - _gate_runup writes _goal and _gate_run, which _to_gate and trace_snapshot read.
  - bot_flume_gate0_test and bot_flume_exit_test write _offers, _gate_pick, _gate_time, _gate_hop and _gate_run directly and call _to_gate.

**Files it would change.**
- sketches/core-loop/tools/bot_driver.gd
- sketches/core-loop/tools/bot_gate_props.gd (new)
- sketches/core-loop/tools/bot_gate_props.gd.uid (new)
- scripts/challenge/gates-lib.test.mjs (only the exact preload list at lines 481-489)

**Searches it ran.**
- git show T:sketches/core-loop/tools/bot_driver.gd | wc -l -> 4155. bot_cadence.gd 256 lines, bot_climb.gd 182 lines.
- grep -n -P '^(static )?func ' on the driver -> gate group at 3114-3351: _on_offers 3114, _choose_gate 3131, _to_gate 3151, _switch_gate 3220, _gate_runup 3230, _gate_probe 3254, _body_shapes 3266, _prop_footprint 3278, _gate_round_props 3304. Tree picks at 520-579. Notes at 754-935 and 1179-1236. _graph_path at 1943. _flat (static) at 4121.
- git grep -c -w for each tree name (files:counts). tree_policy: driver 6, bot_cadence_band_test 5, trees/tree_bot_run 1, alpha_capture 1, bot_run 1, self_play 3. late_offer_policy: driver 6, late_offer_test 1, bot_run 1. late_offer_counts: driver 5, late_offer_test 3. _tree_rng: driver 3, bot_run 1. _answer_pending_tree: driver 4, bot_cadence_band_test 4. _on_tree_offered: driver 4, late_offer_test 4. _on_world_one_tree_offered and _wire_tree: driver only.
- git grep -n -w _graph_path -> driver 4 (definition plus calls at 1112, 1766, 1924), tools/bot_loops.gd:192 `_driver._graph_path`, tests/bot_rogue_rib_test.gd:103 subclass override. src/world/director.gd's 6 hits are an unrelated var of the same name. The function reads activities.get("_graph"), and git grep '"_graph"|\b_graph\b' also shows tests/stage_entry_budget_test.gd:258 and tests/trade_pockets_test.gd:299 reading activities._graph.
- Note names, counted with grep -c -P '\bNAME\b' on the driver and git grep -l outside it. _note: 85 lines and 20 files. _count: 46 lines. set_note: 9 lines and 3 files. boss_note: 22 lines and 4 files. noted: 1 line and 27 files. stage_notes: 3 lines and 5 files. fight_start_of: 3 lines and 4 files.
- git grep -n -P '\b(_on_offers|_choose_gate|_to_gate|_switch_gate|_gate_runup|_gate_probe|_body_shapes|_prop_footprint|_gate_round_props|_gate_presses|_gate_foe|_offers|_gate_pick|_gate_time|_gate_hop|_gate_detour|_gate_detour_left|_gate_run|_gate_run_clock|_gate_on_top|_island_gates|_gate_falls|GATE_[A-Z_]+)\b' outside the driver. Bot-related hits only: bot_flume_exit_test.gd:157,188-192 and bot_flume_gate0_test.gd:112,147-151,158,160 (_to_gate plus five gate fields); bot_skill_bar_test.gd:251,266 and traversal_measure_test.gd:761 (_gate_presses); bot_explore_by_test and bot_gate_leg_limit_test (GATE_LIMIT). Zero hits for _gate_probe, _body_shapes, _prop_footprint, _gate_round_props, _gate_detour, _gate_detour_left, GATE_PROBE, GATE_TURN, GATE_MARGIN and GATE_DETOUR_SECONDS.
- Inside the driver, grep -n -P for the moved names: the four constants are used only in 3254-3351. _gate_detour is used only in the block. _gate_detour_left is also written at 3119, 3183 and 3224. _island_gates is read in the block at 3318. GATE_PROBE_NEAR (3180) stays.
- git grep -n -P '"_?(gate_detour|gate_detour_left|island_gates|gate_probe|body_shapes|prop_footprint|gate_round_props)"' -> 0 string-named reads.
- git grep -n -P 'func (_count|_flat|_on_offers|_to_gate|_gate_\w+|_body_shapes|_prop_footprint)\(' outside the driver -> _count is overridden in bot_brindle_rings_test:144,175, bot_charge_read_test:75 and bot_charge_recover_test:75. No moved function is overridden. 13 files extend BotDriver.
- git grep -n -P '\b(driver|drv|_driver|d|bot)\.game\s*=[^=]' -> 0.
- The guards. bot_cadence_band_test.gd:573, bot_skill_bar_test.gd:142 and weapon_driver_test.gd:278 match `res://tools/[a-z0-9_]+\.gd`. scripts/challenge/gates-lib.mjs:406 matches `tools\/[\w/]+\.gd`. scripts/challenge/gates-lib.test.mjs:481-489 asserts the exact list of 7 files (driver, kite, fairness, loops, brindle_rings, climb, cadence).
- The guard patterns run over lines 3254-3351 (AUDIO_READS, beat, weapon_driver._, special_*/line_*/bay_pick key writes, clock) -> 0 hits. grep -c '#' on the block -> 0.
- Duplicate check: git grep for 'Vector2(a.x - b.x, a.z - b.z).length()' -> 5 src copies (fabricators, tally_kit, activities, overtime, stage_locks), 5 test copies and the driver's. None is public.
- git show T:scripts/sketch-lint.baseline.json | grep bot_ -> 0 entries.
- git show T:scripts/ci/affected.mjs: GODOT_HUB_PATTERN names tools/bot_driver.gd only.
- git fetch origin; git diff --stat T...origin/entropy/t14-test-gaps (head 9fa200a2e) -> 12 files, none of them mine. origin/entropy/v6-public-calls-not-private-names is not pushed. The r44-v6 brief and scope name no tools/bot_* file. The r44-t14 brief names tests/matchup_lab_test.gd, which B10 does not touch.
- No B9 b9-before or b9-after folder survives under the repository (find to depth 8 -> none), so I could not read whether its 9000-tick rows reach a gate leg.

**Parts.**
- **1. Pin before (evidence only, not committed).** Before any change, on the base, run the 16 rows B9 ran into artifacts/local/b10-before/<pilot>-<band>. Each row: HOME=<scratch mac-home> $GODOT_BIN --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/bot_run.gd -- --policy=skipper --seeds=1 --table=park --gate=1 --ticks=9000 --pilot=<p> --band=<expert|novice> --out=<abs>. The pilots are pylon_engineer, runner_gunner, demolitions_caster, tarn, tally and remembered_cannon. Add B9's completionist pylon_engineer pair and the TRIGGER_LOB_SNAP pilot's pair. The rows land in <out>/bots.ndjson. Show from these rows that the moved code ran: at least one row has a stage with a non-null exit_s, and the stage and boss notes add up to more than 0 gate_detours plus gate_backouts. If the 9000-tick rows never reach a gate, raise --ticks on both sides until the stage limit (240 s) plus the gate limit (90 s) fit; the row's game_seconds gives the tick rate. Add rows until one shows a detour, and name that row.
- **2. New owner tools/bot_gate_props.gd (with its .uid).** - extends RefCounted. It holds the four constants GATE_PROBE, GATE_TURN, GATE_MARGIN and GATE_DETOUR_SECONDS, moved word for word, plus `var game`, `var _count: Callable` and the fields _gate_detour and _gate_detour_left.
- _init(game_ref, count: Callable).
- One public call to steer round a prop, e.g. `round_props(ball, target, delta, island_gates) -> Vector3`, which was _gate_round_props. Its only edits: _island_gates becomes the parameter, and _count("k") becomes _count.call("k").
- One public call to drop a detour, e.g. `cancel_detour()`, which sets _gate_detour_left = 0.0.
- _gate_probe, _body_shapes and _prop_footprint stay private, word for word.
- It needs a private static _flat with exactly the driver's body, `Vector2(a.x - b.x, a.z - b.z).length()`. Never use distance_to, which rounds differently in float32. Name this copy in the pull request, since no public planar-distance helper exists to call.
- It preloads no tools script.
- **3. The driver hands the slice over.** - Add `const BotGateProps := preload("res://tools/bot_gate_props.gd")` after the BotCadence preload at line 21, so that the guards' preload lists only grow at the end.
- Add `var _gate_props: BotGateProps`, built in _init right after `game = game_ref` with Callable(self, "_count"). The three test subclasses that override _count still get their override.
- At line 3181: `target = _gate_props.round_props(ball_at, target, delta, _island_gates)`.
- At 3119, 3183 and 3224: `_gate_props.cancel_detour()`.
- Delete lines 3254-3351, the two vars at 255-256 and the four constants at 104, 106, 107 and 112. GATE_PROBE_NEAR, _island_gates and every other gate field stay. Leave no forwarder.
- **4. The one caller outside the driver.** In scripts/challenge/gates-lib.test.mjs, append "tools/bot_gate_props.gd" to the exact audit.files list at lines 481-489. Without this, `npm test` goes red. Change no other guard. The three Godot guards and gates-lib.mjs read every tools script the driver preloads, one level deep, so they pick up the new file unchanged.
- **5. Prove nothing changed.** Rerun the same rows on the head into artifacts/local/b10-after/. Compare them with a small node script file under artifacts/local/ (no heredoc). For each folder, read bots.ndjson, delete the top-level keys wall_seconds, run_id and comic_page (skill_band_test's IGNORED list minus band), and compare the JSON line by line. Every row must match. Put the row count and the gate_detours, gate_backouts and exit_s figures in the pull request.
- **6. Checks.** - One plain `npm run sketch:fast -- --base <tip>`. It picks the 67 test files that name res://tools/bot_driver.gd, including bot_flume_gate0_test, bot_flume_exit_test and bot_gate_leg_limit_test, which drive _to_gate through the moved code on the flume.
- One extra named call for the bot-marked tests: --test bot_skill_bar_test --test bot_cadence_band_test --test skill_band_test --test posture_bands_test --test posture_bands_reactor_test. GATE.md asks for the two posture tests on any driver change.
- npm run sketch:lint (expect no baseline change; confirm with --write-baseline and git diff), npm test, npm run lint:js, and node scripts/ci/format-changed.mjs --base <tip>.
- Tell the Gate that the bot shards and bands rerun at landing.

**Left, with reasons.**
- The tree picks: about 10 outside files set or read tree_policy, tree_picks, late_offer_policy, late_offer_counts or _tree_rng.state, and two tests call private hands. A move needs either forwarders, which the rules forbid, or a wide caller move worth less than the 60 lines it frees.
- The notes: 85 _note lines and 46 _count calls in the driver, and 20 outside files name _note. They are written from every hand, so this is not a file-move seam. Recommend closing it as left in TT-14.
- _graph_path: one function, overridden by tests/bot_rogue_rib_test.gd:103 and reached by tools/bot_loops.gd:192. Moving it alone adds a file for 27 lines. Its real fault is `activities.get("_graph")`, a private read by string, which tests/stage_entry_budget_test.gd:258 and tests/trade_pockets_test.gd:299 also make. Propose a new lead: src/world/activities.gd gives a public graph call. That is outside this unit and outside V6's folders.
- The rest of the gate group (_on_offers, _choose_gate, _to_gate, _switch_gate, _gate_runup, _gate_presses, _gate_foe): it is tied to _act, the climb state, _goal, the driver's rng and trace_snapshot, and two flume tests write five of its fields directly.
- LEAD-257 (the guards read only one level deep): this unit need not fix it. bot_gate_props.gd is preloaded directly by the driver and preloads no tools script, and its name matches both the narrow Godot pattern and gates-lib's pattern. It stays open for its own unit.
- tests/matchup_lab_test.gd, which T14 edits: not touched. tools/matchup_lab.gd's DuelDriver overrides none of the moved functions.
- scripts/ci/affected.mjs and scripts/sketch-fast.mjs (LEAD-255, in G33): B10 does not edit them. See risks for the land order.

**Done looks like.** - tools/bot_gate_props.gd and its .uid exist. They own _gate_detour, _gate_detour_left, GATE_PROBE, GATE_TURN, GATE_MARGIN and GATE_DETOUR_SECONDS and the four functions, moved word for word apart from the Callable count and the island_gates parameter.
- tools/bot_driver.gd has no _gate_round_props, _gate_probe, _body_shapes, _prop_footprint, _gate_detour or _gate_detour_left and none of those four constants (git grep -c shows 0). It holds one preload, one field, one call at the old 3181 site and three cancel_detour() calls, and drops to about 4,055 lines.
- gates-lib.test.mjs lists the new file. No test expectation changed, and no comment was added.
- Every before and after bot row matches, apart from wall_seconds, run_id and comic_page, and at least one of them shows a gate detour or backout.
- The plain sketch:fast call, the named bot call (each test passes or fails only its KNOWN-FAILING row), the lint, npm test, lint:js and the format check pass.

**Focused tests.**
- sketches/core-loop/tests/bot_flume_gate0_test.gd
- sketches/core-loop/tests/bot_flume_exit_test.gd
- sketches/core-loop/tests/bot_gate_leg_limit_test.gd
- sketches/core-loop/tests/bot_skill_bar_test.gd (key-write guard; bot-marked, needs the named call)
- sketches/core-loop/tests/bot_cadence_band_test.gd (deaf-bot guard; bot-marked)
- sketches/core-loop/tests/weapon_driver_test.gd (reach-in guard)
- sketches/core-loop/tests/skill_band_test.gd (bot-marked)
- sketches/core-loop/tests/posture_bands_test.gd (bot-marked; GATE.md)
- sketches/core-loop/tests/posture_bands_reactor_test.gd (GATE.md)
- sketches/core-loop/tests/bot_charge_read_test.gd and bot_charge_recover_test.gd (they override _count)
- sketches/core-loop/tests/unit_suite_test.gd
- scripts/challenge/gates-lib.test.mjs (npm test)

**Risks.**
- The proof may not reach the moved code. The 9000-tick park rows may end before any gate leg, and park stage 1 may have no prop inside the 9 m probe. Then the rows prove nothing about this slice. Part 1 makes the writer show a detour or backout before the move, and add ticks or rows until one does.
- The copy of _flat must be the exact expression Vector2(a.x - b.x, a.z - b.z).length(). distance_to stores the float32 components before subtracting and can differ in the last bit, which would move the detour picks.
- Callable(self, "_count").call(key) depends on the method's default argument `by := 1.0`. Godot 4 fills a default argument through Callable.call. If the writer doubts it, pass 1.0 explicitly; the value is the same.
- Land order. B10 shares no file with V6 (not pushed; owns src/presentation, src/ui and its listed owners) or with T14 (pushed head 9fa200a2e, 12 files, none of them B10's), so it can land after both. Among this round's candidates, it overlaps none of C15, S10 or W9 at the file level.
- G33 is the one to coordinate with. Its LEAD-255 adds the driver's split files to GODOT_HUB_PATTERN in scripts/ci/affected.mjs and to the fast check's follow rule. If G33 lists the files by name, its brief should also name tools/bot_gate_props.gd, or better, derive the list from the driver's preload lines. Then B10 never edits affected.mjs. Land B10 before G33, or tell G33 the new file's name.
- A later change to tools/bot_gate_props.gd alone will pick no test until G33 lands (LEAD-255). Say so in the pull request.

**Not settled.**
- Whether B9's 9000-tick skipper rows reach a gate leg or record any gate_detours. B9's evidence folders are gone, and I did not run Godot because it would have meant a full import and 16 runs. The writer settles it in part 1.
- Whether reviewers accept a private _flat copy in the new file. The other choice is to inline the same expression at its two call sites. Either way it adds a copy; a shared planar-distance helper would be its own unit.
- How G33 will express LEAD-255 (file names or the driver's preloads), which decides whether G33's brief must name bot_gate_props.gd.
- The names of the two new public calls (round_props and cancel_detour are suggestions). The rule is to name them for what the driver wants.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Part 6 says the plain sketch:fast call 'picks the 67 test files that name res://tools/bot_driver.gd'. git grep -l -F 'res://tools/bot_driver.gd' over tests/ prints 67 files, and 66 of them match tests/*_test.gd. The call does not run all of them. selectTests adds them at tier 1, or tier 0 for source readers. plan() then sends every test marked '# smoke: bots' to the bot lane: posture_bands_test, bot_skill_bar_test, skill_band_test and alpha_posture_bands_w23_test. It also defers any tier-1 test that does not fit the 900 s budget to the staging full gate. The writer cannot assume that bot_flume_gate0_test, bot_flume_exit_test and bot_gate_leg_limit_test ran. Those three are the only tests that drive _to_gate through the moved code.
- Part 6 and focused_tests call bot_cadence_band_test 'bot-marked', and the named call implies posture_bands_reactor_test is too. Neither is. bot_cadence_band_test has no '# smoke:' line in its first five lines. posture_bands_reactor_test is '# smoke: solo timeout=360s'. Both name bot_driver.gd, so the plain call already picks them. Naming them again does no harm, but the stated reason is wrong.
- Part 1 asks rows to show 'gate_detours plus gate_backouts > 0'. On --table=park, gate_backouts can never happen. The backout branch needs _island_gates. _on_offers sets that only when the stage map has_method('_islands'), and git grep -l 'func _islands' finds only src/world/map_highdraft.gd and map_highdraft_crown.gd (plus highdraft_scenery.gd). Only gate_detours can prove anything on the park rows.
- Risks/unsettled treat 'whether 9000-tick rows reach a gate leg' as an open question. It is almost certainly no. The gate leg runs only in flow state 'gates' (driver line 693-695, after the stage clears). 9000 ticks at --fixed-fps 90 is 100 s of game time. Ruling ax puts the flume skipper median at 154 s for one stage, and the stage limit is 240 s. B9's sixteen 9000-tick rows almost certainly never ran _to_gate. Copying them proves nothing about this slice.

**Overlap with the unit in flight.**
- T14 (origin/entropy/t14-test-gaps, head 9fa200a2e, re-fetched): it changes 12 files: stand-ins-receipt.mjs, sketch-lint.baseline.json, lamp_swarm.gd, dig_combat/hero_warden_assets/matchup_lab/pilot_reactions/prim_census/priority_proof/warden_reactor_asset tests, unit/display_owner_case.gd and tools/test_batch_driver.gd. None is a B10 file. B10 must not write the sketch-lint baseline, so T14's one-line removal there cannot conflict.
- V6 (entropy/v6-public-calls-not-private-names): not pushed. Its brief and its scope (scope-r44-v6.md at ce6206063) name no tools/bot_* file and no gates-lib file. Its string-name guard rows go in tests/unit/world_reach_ins_case.gd over res://src. No overlap.
- Round candidates: none share a file with B10. C15's boss loads reach tools/attack_sheet_core.gd, kinetic_sheet_capture.gd and test_batch_driver.gd, not bot files. W9's apply_swap has no hits under tools/bot_*. S10 will very likely edit tools/bot_run.gd (lines 247, 250, 277 and 429 read _game.presentation.audio) and tools/bot_options.gd. B10 does not edit them, but it runs bot_run.gd for its before and after rows, and line 429 writes music_clock into every row. If S10 lands while B10 is in flight, B10 must rerun both sides on the same tip. G33 (LEAD-255) may edit scripts/ci/affected.mjs and scripts/sketch-fast.mjs. B10 edits neither. B10 should land first, or G33's brief should derive the driver's split files from its preload lines so that bot_gate_props.gd is covered.

**The plan the check recommends.** The slice and design hold: one RefCounted owner, a Callable to _count (as BotClimb uses for _ground_point), island_gates passed per call, and cancel_detour() at 3119, 3183 and 3224. I found no plan that leaves less code. Two smaller alternatives fall short:
- A static-only file of the three geometry helpers would leave the detour state and _gate_round_props in the driver. It moves about 50 lines and makes the seam less whole.
- Passing _totals as B9 did is wrong here. _count writes to boss_note or _note, and three test subclasses override it (bot_brindle_rings_test:144,175, bot_charge_read_test:75, bot_charge_recover_test:75). The Callable keeps those overrides.

The plan that should change is the proof (part 1 and part 5). Drop the 9000-tick cap and run rows that must take a gate. Use bot_run.gd's --until=1 (bot_run.gd:330 finishes once run.stage > 1), or --stages=1, with no --ticks, so every row that clears stage 1 drives _to_gate within GATE_PROBE_NEAR of the gate. Keep the same six pilots by two bands on --table=park --gate=1. Require that at least one row records gate_detours > 0. Backouts cannot happen on park maps.

Support it with the three flume and gate tests, which already drive _to_gate and _gate_round_props on the flume lip with fixed starts. Name them in the extra named call so they always run.

Compare rows key for key after deleting wall_seconds, run_id and comic_page. Keep band. Note that stage notes hold the counts as floats (by=1.0).

**What the brief must carry.**
- Proof rows must reach a gate. Run tools/bot_run.gd with --until=1 (or --stages=1) and no --ticks cap, keeping --policy=skipper --seeds=1 --table=park --gate=1 and the 6 pilots by expert/novice, plus B9's completionist pylon_engineer pair and the TRIGGER_LOB_SNAP pilot's pair. Run on the base before any change and on the head after. In the pull request, name at least one row where stages[0].gate_detours > 0. gate_backouts are impossible on park maps (island gates exist only on map_highdraft and map_highdraft_crown), so do not wait for one. If no row shows a detour, add seeds until one does, and name it.
- Run the before and after rows on the same tip. If you merge a newer origin/entropy/gate before your final push, rerun both sides on the merged tip. S10 may change tools/bot_run.gd, which writes music_clock into each row.
- Add bot_flume_gate0_test, bot_flume_exit_test and bot_gate_leg_limit_test to the extra named sketch:fast call, beside bot_skill_bar_test, skill_band_test, posture_bands_test and posture_bands_reactor_test. Add --base-check to that call so a red is compared with the base. The plain call can defer tier-1 tests past its 900 s budget, and the bot-marked tests go to the bot lane and do not run there. bot_cadence_band_test and weapon_driver_test are not bot-marked; the plain call picks them, so check its receipt lists them.
- Search for the constants with -w (git grep -n -w GATE_PROBE). GATE_PROBE is a prefix of GATE_PROBE_NEAR (line 105, used at 3180), which stays in the driver. Expect exactly lines 104, 3312, 3345 and 3346 for GATE_PROBE.
- Generate tools/bot_gate_props.gd.uid with a Godot import (scripts/sketch-lint.mjs:1804 fails a .gd with no tracked .uid), and commit both files in the same commit as the driver change and the gates-lib.test.mjs list entry.
- The new file holds no static var. It keeps a private static _flat whose body is exactly Vector2(a.x - b.x, a.z - b.z).length(). It holds `var game` untyped, as BotClimb does: bot_rogue_rib_test's SpyGame is a RefCounted with no get_world_3d, so _init must only store game and call nothing on it.
- Leave the GDScript guards (bot_cadence_band_test:573, bot_skill_bar_test:142, weapon_driver_test:278) and gates-lib.mjs:406 unchanged. They pick up the new preload by themselves. Append 'tools/bot_gate_props.gd' as the last entry of the exact list in scripts/challenge/gates-lib.test.mjs:481-489, and add the driver's preload after the BotCadence line so the list order matches.
- Do not touch tools/bot_run.gd, tools/bot_options.gd (S10), scripts/ci/affected.mjs or scripts/sketch-fast.mjs (G33), tests/matchup_lab_test.gd or tools/test_batch_driver.gd (T14). Do not touch any page in scripts/ci/dated-records.json; the survey tools-tests.md:266, which names these functions, is a dated record. In the pull request, say that a later change to tools/bot_gate_props.gd alone picks no test until LEAD-255 lands.
