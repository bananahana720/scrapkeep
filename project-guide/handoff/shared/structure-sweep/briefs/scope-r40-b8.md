# Scope of unit B8, round 40

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** B8: the climb route planner leaves tools/bot_driver.gd for a new tools/bot_climb.gd. This is the second split of TT-14. The cadence fire hand is left for a later unit.

**Why.** At 57138f3fb, tools/bot_driver.gd has 4,547 lines and no inner classes. `grep -n -P '^(class |\tclass )'` finds none, because B6 moved the only ones. The driver splits into these groups:
- 426-628: setup, signal wiring and tree picks.
- 630-890: tick, finish and stage entry.
- 891-1056, 1204-1265 and 4517-4547: notes and telemetry.
- 1057-1203: the explorer's rogue and rib hunt.
- 1266-1511: plan, roam and traverse hands.
- 1512-1636: the policies.
- 1637-2156: activities.
- 1852-2015: the climb planner, inside the activities span.
- 2182-2960: the Warden fight (latch, harpoon, chain, charge watch and fight climb).
- 2950-3299: the boss (weak points, charge lane, pickups, ramp).
- 3300-3538: gates and prop avoidance.
- 3539-3681: act, threats and escape.
- 3690-3790: plant and turret.
- 3791-3991: casts.
- 3992-4096: _drive.
- 4097-4307: the cadence fire hand.
- 4309-4365: card and tally hands.
- 4366-4547: walls, look, aim, contact and record.

The climb planner is the cleanest seam: _climb_route, _cable_mouths, _climb_route_any, _kickers_within and the static _kicker_height, at lines 1852-2015, 164 lines in one block.
- It reads only four driver members: `game.ctx.terrain` (lines 1853, 1963, 1983), `_mind_slope()` (1859), `_ground_point()` (1957) and `_route_lips`, which it writes at 1944 and 1955.
- It uses eight constants. Six are used nowhere else. CLIMB_STEP is also used once in _dips (2878), and CLIMB_LEVEL once in _climbing (2872).
- It draws no random numbers and has no comment lines; the whole driver has none.
- Inside the driver, it is called from _approach (1795, 1799) and _fight_way_up (2895). `_route_lips` is read by _kicker_jump (2906) and _to_gate (3383), and cleared in _on_stage_entered (865).
- Outside the driver, only two tests call it: bot_basin_exit_test lines 85 and 88, and bot_flume_exit_test lines 117, 131, 132 and 135 (the last is `BotDriver._kicker_height`).
- Nothing reaches it by string: a quoted-name grep finds 0.
- Nothing in its text matches any guard that reads the driver's text. I ran the audio and beat patterns, `weapon_driver._`, the router-key pattern, the fairness-copy pattern and SHEET_HAND_REACH over the block, and each matched 0. So moving it out leaves no guard blind in practice.
- The survey row TT-14, in tools-tests.md line 266, names this same group as the next seam.

**Files it would change.**
- sketches/core-loop/tools/bot_driver.gd
- sketches/core-loop/tools/bot_climb.gd (new)
- sketches/core-loop/tools/bot_climb.gd.uid (new; Godot import writes it, and B6 committed bot_brindle_rings.gd.uid the same way)
- sketches/core-loop/tests/bot_basin_exit_test.gd (line 88 only)
- sketches/core-loop/tests/bot_flume_exit_test.gd (lines 117, 131, 132 and 135, plus one const preload)

**Searches it ran.**
- Every search ran at 57138f3fb in the probe checkout with git -C.
- Mentions of the driver, apart from its preload: `git grep -n -P 'bot_driver' 57138f3fb -- sketches/core-loop/tests sketches/core-loop/tools scripts`. Eight places read the driver's text or constants: scripts/challenge/gates.mjs:36 and 242 (its DRIVER constant), scripts/challenge/gates-lib.test.mjs:467, scripts/challenge/lib.test.mjs:1132, tests/bot_cadence_band_test.gd:571 (_check_tarn_deaf_bot_source), tests/bot_skill_bar_test.gd:140 (_scan_source), tests/weapon_driver_test.gd:275 and tests/park_reactor_bot_hand_test.gd:44 (get_script_constant_map, SHEET_HAND_REACH). Two more name it: scripts/ci/affected.mjs:15 (hub pattern) and tools/bot_run.gd:204 (profile scope string). All other hits are comments or ledger rows.
- Files that name the driver in code: `git grep -n -P '^[^#]*res://tools/bot_driver\.gd' 57138f3fb -- 'sketches/core-loop/tests/*.gd' 'sketches/core-loop/tests/**/*.gd' 'sketches/core-loop/tools/*.gd'`. 83 files: 65 top-level tests (9 marked `# smoke: bots`, 56 on the fast lane, about 2,066 s summed from scripts/sketch-fast.timings.json), plus 17 tools and one unit case. The driver is a hub (more than 25 tests name it).
- Climb names outside the driver: `git grep -n -P '_climb_route\b|_climb_route_any|_kickers_within|_kicker_height|_cable_mouths|_route_lips|_mind_slope\b|\bCLIMB_STEP|CLIMB_PAD|\bCLIMB_SLOPE\b|CLIMB_SLOPE_RETRY|SLOPE_SLACK|KICKER_LAUNCH|\bCLIMB_LEVEL|CABLE_CLEAR' 57138f3fb -- sketches/core-loop scripts .agents`. Code callers are only bot_basin_exit_test:85 and 88 and bot_flume_exit_test:117, 131, 132 and 135. The other hits are each test's own constants (dig_zone, dig_deep_zone, highdraft_crown_zone, bot_plant_climb, w50_map_w2), traversal_line.gd's string KICKER_LAUNCH (a different thing), comments and one lane-ledger row.
- Quoted names (get, call, has_method): `git grep -n -P '["'](_climb_route|_climb_route_any|_kickers_within|_kicker_height|_cable_mouths|_route_lips)["']'` found 0. The same search for the cadence names also found 0.
- Constant reads through the driver: `git grep -n -P '(BotDriver|_driver|drv|driver)\.(CLIMB_|SLOPE_SLACK|KICKER_LAUNCH|CABLE_CLEAR)'` found 0. Only one test reads the driver's constant map, park_reactor_bot_hand_test, and it reads SHEET_HAND_REACH only.
- Driver subclasses: `git grep -n -P 'extends\s+("res://tools/bot_driver\.gd"|BotDriver)'` found 14 (12 test doubles, plus matchup_lab.gd and priority_proof.gd). All of them call super(...) from _init or define no _init. Two override _ground_point (bot_charge_recover_test, bot_sling_drop_test). None overrides a climb function. bot_rogue_rib_test overrides _graph_path.
- Driver members the climb block uses, from a grep over lines 1852-2015 of the driver: game.ctx.terrain at 1853, 1963 and 1983; _mind_slope() at 1859; _ground_point( at 1957; _route_lips at 1944 and 1955. No other driver member is used.
- Text guards over the climb block, each grep run over lines 1852-2015: the AUDIO_READS patterns from scripts/challenge/gates-lib.mjs:358 matched 0, `weapon_driver._` 0, the router-key regex from bot_skill_bar_test 0, the fairness-copy regex from lib.test.mjs 0, SHEET_HAND_REACH 0. Over the cadence block (4097-4307): weapon_driver 2 hits, `source.press[` writes 18, TRIGGER_BEATS 2.
- Cadence callers: `git grep -n -P '_cadence_|_roll_cadence_window|cadence_fire_hand'`. Outside the driver: bot_cadence_band_test calls drv._cadence_fire_hand() 9 times and _roll_cadence_window twice (line 135), and bot_skill_bar_test:277 calls it once. Inside the driver: _drive (4092) and _turret (3726) call it, _throw_hold (618-624) writes _cadence_lob_*, and _on_stage_entered (809-817) resets 9 fields.
- Formal-model coverage: `git grep -n -w -P 'bot|bot_driver|tools' 57138f3fb -- .agents/skills/scrapkeep-verify-formal/` found 3 hits, none about the driver (YardLock.tla:19 and two yardlock-findings lines). WeaponCadence.tla models src weapon_driver triggers, not the bot's hand. No model covers tools/bot_driver.gd.
- Hashes: `git grep -n -P '(sha256|md5|hash_file|HashingContext|sha1)' -- tests scripts`, filtered to tools/ and the two tests, found 1 hit: park_graph_test calling tool.sources_sha256. That tool's TOOL_FILES (park_graph.gd:66) does not include the driver, so nothing hashes the driver or the two tests.
- G23 overlap: `git diff --name-only a30d6d487 6d0123ea4b` (a30d6d487 is G23's merge base) touches no file under tools/ or scripts/, and neither of the two tests.
- Lint: sketch-lint rule L14 (lintL14) applies only to files with a `static var`. bot_climb.gd has none, so no reset in test_batch_driver is needed. The lint baseline has no row for the driver or the two tests.

**Parts.**
- **New tools/bot_climb.gd.** The file starts with `extends RefCounted`. It holds the eight constants moved from the driver with their values unchanged: CLIMB_STEP 4.0, CLIMB_PAD 100.0, CLIMB_SLOPE 0.5, CLIMB_SLOPE_RETRY [0.6, 0.75], SLOPE_SLACK 0.001, KICKER_LAUNCH 8.0, CABLE_CLEAR 2.0 and CLIMB_LEVEL 1.5. It has three fields: `var game`, `var lips: Array[Vector3] = []` and `var _ground: Callable`, set by `func _init(game_ref, ground_point: Callable)`. Lines 1852-2015 of the driver move in word for word. Six lines change, and nothing else:
(1) `func _climb_route(from, to, slope := CLIMB_SLOPE)` becomes `func route(from: Vector3, to: Vector3, legacy: bool, slope := CLIMB_SLOPE) -> Array[Vector3]`.
(2) The line `var legacy := _mind_slope()` (1859) is deleted, since legacy is now the argument.
(3) `out.append(_ground_point(at.x, at.y))` (1957) becomes `out.append(_ground.call(at.x, at.y))`.
(4) `_route_lips.clear()` (1944) and `_route_lips.append(out.back())` (1955) become `lips.clear()` and `lips.append(out.back())`.
(5) `_climb_route_any(from, to)` becomes `route_any(from: Vector3, to: Vector3, legacy: bool) -> Array[Vector3]`.
(6) Its two inner calls become `route(from, to, legacy)` and `route(from, to, legacy, slope)`.
_cable_mouths, _kickers_within and the static _kicker_height keep their names and bodies. The body keeps `game.ctx.terrain`, so those lines stay as they are. The class adds no comment. Commit the .uid file that the Godot import writes.
- **Driver keeps one small call.** In tools/bot_driver.gd:
- Add `const BotClimb := preload("res://tools/bot_climb.gd")` next to the BrindleRings const (line 21).
- Delete the eight constants (lines 192-197, 201 and 203).
- Replace `var _route_lips: Array[Vector3] = []` (326) with `var _climber`.
- In _init (436), after `game = game_ref`, add `_climber = BotClimb.new(game, Callable(self, "_ground_point"))`. This is the same pattern as `_fair.setup(game, Callable(self, "boss_hazards"))`. A Callable that names the method keeps the _ground_point overrides in bot_sling_drop_test and bot_charge_recover_test working.
- Delete _climb_route, _cable_mouths, _kickers_within and _kicker_height.
- Keep `_climb_route_any(from: Vector3, to: Vector3) -> Array[Vector3]` as the driver's one small call: `return _climber.route_any(from, to, _mind_slope())`. Its three driver call sites (1795, 1799, 2895) and bot_basin_exit_test:85 stay as they are. The planner changes no state while it runs, so _mind_slope() is read once per call instead of once per retry and gives the same value.
- `_route_lips.clear()` (865) becomes `_climber.lips.clear()`. `for lip in _route_lips` at 2906 and 3383 becomes `for lip in _climber.lips`.
- _dips (2878) reads `BotClimb.CLIMB_STEP` and _climbing (2872) reads `BotClimb.CLIMB_LEVEL`.
All of this goes in one commit, so the move, its callers and the deletions land together.
- **Two tests call the new owner.** These lines change only to call the new owner of the old code; no expected value changes.
- bot_basin_exit_test:88 (inside a print): `_driver._climb_route(start, _target)` becomes `_driver._climber.route(start, _target, false)`.
- bot_flume_exit_test:117 and 132: same change, `_driver._climber.route(..., false)`.
- bot_flume_exit_test:131: `_driver._kickers_within(` becomes `_driver._climber._kickers_within(`.
- bot_flume_exit_test:135: `BotDriver._kicker_height(` becomes `BotClimb._kicker_height(`, and the test gets `const BotClimb := preload("res://tools/bot_climb.gd")` beside its BotDriver preload.
The literal false matches what the old code computed. Both tests run on stage 1 (basin) or stage 2 (the test asserts it is park_flume), and `_mind_slope()` is true only when `_note.stage == MIND_STAGE`, which is 5. No comment lines change.
- **Proof that the move is word for word.** In the pull request text, include a diff of the old lines against the new file, showing only the six listed edits: `git show <base>:sketches/core-loop/tools/bot_driver.gd | sed -n '1852,2015p'` against the moved functions in bot_climb.gd. Also show `git grep -n -P '_route_lips|_cable_mouths|_kickers_within|_kicker_height|_climb_route\(' -- sketches/core-loop/tools/bot_driver.gd`. Afterwards that grep should print nothing. A separate grep for `_climb_route_any` should print only its definition and its three calls.

**Left, with reasons.**
- The cadence fire hand (_roll_cadence_window and _cadence_fire_hand, lines 4097-4307, 211 lines). Leave it for its own unit, after LEAD-208. It is the code that four text guards over bot_driver.gd were written for: the deaf-bot beat scan in bot_cadence_band_test:571, gates.mjs DRIVER and gates-lib.test.mjs:467; weapon_driver_test:275, since the hand reads combat.weapon_driver.state_snapshot(); and bot_skill_bar_test:140, since the hand makes 18 `source.press[` writes. Moving it would leave those guards blind unless they are widened first. It also needs five inputs (game, source, _totals, band, seed_value). _throw_hold (618-624) writes two of its fields, _on_stage_entered (809-817) resets nine, and 12 test call sites call drv._cadence_fire_hand or _roll_cadence_window. The right order is LEAD-208 (the guards read a list of bot files), then the cadence move.
- _graph_path (2129-2155), which survey TT-14 groups with the climb code. bot_loops.gd:192 calls `_driver._graph_path`, and the test double in bot_rogue_rib_test.gd:103 overrides it. Moving it would break that override or need a hook.
- The tree pick handlers (535-600). The public fields tree_policy, tree_picks, late_offer_policy and late_offer_counts are reached from about ten files (tree_picks alone: 34 hits in 8 files), and bot_cadence_band_test and late_offer_test call _answer_pending_tree and _on_tree_offered.
- Notes and telemetry (891-1056, 1204-1265, record 4517-4547). 23 files call noted and set_note since B6, and record() fixes the shape of the run record.
- _body_shapes and _prop_footprint (3452-3489). They are stateless but only about 40 lines, and _gate_round_props writes _gate_detour and _gate_detour_left and calls _count, so the gate group is not cleanly separable. Not worth a file.
- Comments in the two tests that name `_climb_route` (bot_basin_exit_test:13, bot_flume_exit_test:17 and 20). Leave them unchanged, since this unit adds or edits no comment.

**Done looks like.** The unit is done when all of the following hold:
- tools/bot_climb.gd exists with its .uid. It holds the eight constants, route, route_any, _cable_mouths, _kickers_within and _kicker_height, and differs from the old driver lines 1852-2015 only in the six listed lines.
- tools/bot_driver.gd no longer has those four functions, the eight constants or _route_lips. It has const BotClimb, `var _climber` built in _init, and a one-line _climb_route_any. Its four `_route_lips` uses read `_climber.lips`, and its two constant uses read BotClimb.
- The two tests call the new owner, with no expected value changed.
- The driver shrinks by about 170 lines, to roughly 4,380.
- Nothing a player sees or hears changes, and the planner draws no random numbers, so no draw order changes.
- No package.json edit, no src file and no comment line is touched.
- A plain `npm run sketch:fast -- --base origin/entropy/gate` passes, as do the separate named call below, `npm run sketch:lint`, and the pre-push hook.
- A draft pull request is open against entropy/gate.

**Focused tests.**
- Times are from scripts/sketch-fast.timings.json.
- tests/bot_basin_exit_test.gd (13.8 s, solo): a changed test, so the plain fast check always runs it. It checks that a climb route to the stage 1 Warden exists and ends at the shelf's level, then drives out of the basin.
- tests/bot_flume_exit_test.gd (23.0 s, solo): a changed test, always run. It checks the stage 2 exit route climbs the grade and that the kicker route goes high on the ramp, using _kickers_within and _kicker_height.
- tests/crown_warden_bot_test.gd (108.7 s, solo): exercises the fight climb (_fight_way_up to _climb_route_any) in a stage 6 run. A rough copy of the fast check's 900 s budget, using the timings file, leaves it out, so run it in a separate call: `npm run sketch:fast -- --base origin/entropy/gate --test crown_warden_bot`.
- Kept by the same rough copy at tier 1, because they name the driver: highdraft_warden_bot_test (72.7 s), highdraft_gate_bot_test (70.1 s), bot_highdraft_lift_test (37.6 s), bot_explorer_activities_test (22.5 s, the activity _approach path), bot_plant_climb_test (0.8 s), bot_charge_recover_test (0.8 s) and bot_sling_drop_test (0.7 s; both override _ground_point).
- tests/every_script_compiles_test.gd (48.4 s, always run): compiles the new file.
- The folder-guard tests run because a tools/ script changed (unit G12). No test is marked bots.

**Risks.**
- `Callable(self, "_ground_point")` must be built in _init after `game = game_ref`. All 14 subclasses call super(...) or define no _init, so it is built for every double. A lambda would also honor the overrides, but the named Callable follows the BotFairness precedent.
- If bot_flume_exit_test:135 keeps `BotDriver._kicker_height`, it fails when the script compiles, not as a check. Every caller has to move in the same commit.
- The .uid file has to come from the Godot import (`HOME=$PWD/artifacts/local/mac-home node scripts/import-stamp.mjs import`, or the import the fast check runs) and be committed. Without it a later import writes a different uid.
- crown_warden_bot_test is likely left out of the plain fast check by its budget, so the named call is what proves the fight climb.
- On overlap with the other candidates: none shares a file. G24 is scripts/lib/machine-lock.mjs, G25 scripts/sketch-fast.mjs, and T10 scripts/gate/. G26 is the tools/ comment slice and leaves B8's files; bot_driver.gd has no comment lines, and bot_climb.gd is new. G23 touches only src/ and the tests that hash src text, neither of B8's two tests. If G25 lands first, B8's fast-check plan may change but no file conflicts.
- Unrelated reds the writer may meet: LEAD-202 (posture_bands_mind_test is red on Linux), LEAD-211 (trace_readonly_test fails now and then under load) and the sound_twin leak. Rerun any of these once alone, and on the base, before calling it red.

**Not settled.**
- The real fast-check selection. I copied only the budget step (900 s, width 16 or 8, summing the timings of the 56 fast-lane tests that name the driver). I did not count the eight always-run tests, the folder guards or the canaries, which take budget first, so a few more tier-1 tests may be left out than the copy shows.
- Whether `var _climber` should carry the type `BotClimb` (`var _climber: BotClimb`, using the preloaded const as a type). Either works. B6 left _rings without a type.
- Whether the two tests should pass the literal false or `_driver._mind_slope()`. Both give the same value on stages 1 and 2. I recommend false, since it adds no new reach into a private driver member.
- Whether B8 should also add bot_climb.gd (and LEAD-208's bot_brindle_rings.gd and bot_loops.gd) to the deaf-bot and audio text guards. Nothing in the climb block matches those guards today, so I left it to LEAD-208 instead of widening this unit into scripts/challenge.
- The survey's suggested guard, extending the D5 giant-file check in scripts/deep-sweep.mjs to tools/. It is outside this unit's files and not small, so it is not in the plan.
- I did not run Godot. Every claim here comes from reading git at 57138f3fb.

## The check of the scope

**Holds:** no.

**Callers or pins the scope missed.**
- No code caller was missed. At 57138f3fb, `git grep -n -P '_climb_route|_kickers_within|_kicker_height|_cable_mouths|_route_lips|_mind_slope\b' 57138f3fb -- . ':!sketches/core-loop/tools/bot_driver.gd'` printed 14 lines in 5 files: bot_basin_exit_test.gd (4), bot_flume_exit_test.gd (6), docs/decisions.tsv (2), structure-sweep/tools-tests.md (1) and tools/coordinator/lane-ledger.tsv (1). The test hits are the scout's code lines plus comments. The other three files are ledgers or the survey.
- A quoted-name search for the old and new names (`["'&](_?climb_route|_?kickers_within|_?kicker_height|_?cable_mouths|_?route_lips|_climber|bot_climb)`) printed 0 across the whole repo, .tscn and .tres files included. `\b(_climber|BotClimb|bot_climb)\b` also printed 0, so the new names collide with nothing.
- The scout's list of moved constants missed one live page. sketches/core-loop/design-v3/park/stages/2-park_flume.md:49 says "tools/bot_driver.gd's climb route reads seated kickers". After the move that page names the wrong owner. It is a doc pin, not a code caller.
- Other readers of the driver's text, all rechecked: gates.mjs:36/242 (driverAudioReads), gates-lib.test.mjs:467, lib.test.mjs:1132 (fairness copy), bot_cadence_band_test:571, bot_skill_bar_test:140 (router keys), weapon_driver_test:275 (`weapon_driver._`), park_reactor_bot_hand_test:44 (constant map, SHEET_HAND_REACH only). There are also two non-text name uses, bot_run.gd:204 and redteam lib.mjs:248, which are only a profiler scope name. Nothing in the climb block matches any of them, so moving it out leaves no guard blind.
- Whole-folder tools scanners were checked: test_tool_owners_test, every_script_compiles_test, the unit/*_case SourceScan users, sketch-lint L14/L21 (its walker over preloaded tools) and deep-sweep D2 (reach-ins on added tools lines; advisory, run inside sketch:fast). None of them breaks on the plan. D2 stays at 0 only because the driver reads a public field on the climber, not a field with a leading underscore.

**Claims in the scope that are wrong.**
- The plan does not compile as written. Edit (4) turns `_route_lips` into a member called `lips`. But `_climb_route` already has a local `var lips := {}` (driver line 1906, the Dictionary of kicker lip ids that is read at 1953 by `lips.has(id)`). Inside `route()`, the local shadows the member, so `lips.clear()` at old line 1944 would empty the local Dictionary, and `lips.append(out.back())` at old line 1955 calls `append` on a Dictionary. The GDScript analyzer rejects that call, so tools/bot_climb.gd would fail to compile. Then every_script_compiles_test fails, every test that preloads the driver fails (83 files), and the driver could never fill its lips list. The fix is to give the member a name no local uses, for example `route_lips`. The two edited lines become `route_lips.clear()` and `route_lips.append(out.back())`, and the driver reads `_climber.route_lips` at old lines 865, 2906 and 3383. A public name also keeps deep-sweep D2 at 0. Keeping `_route_lips` would make the driver read `_climber._route_lips`, a reach into a private member, which breaks rule 7 and raises a D2 lead.
- "Six lines change" is really eight edited lines in six groups: the 1852 signature, the deleted 1859, 1944, 1955, 1957, the 1972 signature, and the inner calls at 1973 and 1977. The count does not affect the plan, but the word-for-word diff in the pull request should list eight.
- "The cadence fire hand is left" and the seam list check out. No inner classes remain, the driver has 0 comment lines (`grep -c '^\s*#'` printed 0) and 4,547 lines. The constant lines are right: 192-197, 201 and 203, with KICKER_JUMP_AT 198, CLIMB_REACHED 199, ROUTE_REACHED 200 and FIGHT_CLIMB_REPLAN 202 staying in the driver. The driver subclasses check out too: 13 classes in 11 test files plus matchup_lab and priority_proof. Each either calls super(game_ref, ...) or defines no _init. Only bot_charge_recover_test and bot_sling_drop_test override _ground_point, and nothing overrides _mind_slope, _in_mind_stage or any climb function.

**Overlap with the unit in flight.**
- None. G23 at 6d0123ea4b (merge base a30d6d487) touches 78 src files plus 10 tests: device_props_asset, the 7 enemy_*_asset tests, palette_materials_pin and scrap_pickup_asset. It touches no tools/ or scripts/ file and neither bot_basin_exit_test nor bot_flume_exit_test.
- G24 (scripts/lib/machine-lock.mjs), G25 (scripts/sketch-fast.mjs) and T10 (scripts/gate/) share no file with B8. If G25 lands first, only B8's fast-check selection could change.
- G26 (the tools comment slice) must leave tools/bot_driver.gd and tools/bot_climb.gd out of its list. The driver has no comment lines and bot_climb.gd is new, so even a careless G26 would not conflict there. The two B8 tests are under tests/, outside G26's folder.

**The plan the check recommends.** Keep the scout's plan and change one thing: name the climber's field `route_lips`, not `lips`, so it does not collide with the local `var lips := {}` in route(). The rest stands.
- tools/bot_climb.gd starts with `extends RefCounted` and holds the eight constants, `var game`, `var route_lips: Array[Vector3] = []` and `var _ground: Callable`. It has `_init(game_ref, ground_point: Callable)`, plus route(from, to, legacy: bool, slope := CLIMB_SLOPE), route_any(from, to, legacy: bool), _cable_mouths, _kickers_within and the static _kicker_height, moved word for word apart from the eight listed lines.
- The driver gets `const BotClimb := preload(...)` and `var _climber`, built in _init right after `game = game_ref` as `BotClimb.new(game, Callable(self, "_ground_point"))`. This follows the BotFairness precedent. A method Callable keeps only the object id, so it makes no RefCounted cycle, and the _ground_point overrides in the two test doubles still apply.
- `_climb_route_any(from, to)` becomes a one-line `return _climber.route_any(from, to, _mind_slope())`. Lines 865, 2906 and 3383 read `_climber.route_lips`. _dips and _climbing read `BotClimb.CLIMB_STEP` and `BotClimb.CLIMB_LEVEL`.
- The tests move as the scout says: basin:88, flume:117, 131, 132 and 135, plus a BotClimb preload in the flume test.
I weighed two alternatives:
- Dropping the driver wrapper and calling `_climber.route_any(..., _mind_slope())` at the three call sites saves three lines. But it spreads the legacy read across three places and makes bot_basin_exit_test reach `_driver._mind_slope()`, so keep the wrapper.
- Passing the driver itself, as BotLoops.new(self, game) does, would turn the planner into a reach into driver privates. That is worse than one Callable.
Leave the cadence hand, _graph_path, the tree picks, telemetry and the gate group, for the scout's reasons. Each one checked out.

**What the brief must carry.**
- Name the climber's lip list `route_lips` (public), never `lips` or `_route_lips`. route() has a local `var lips := {}` (old driver line 1906, read by `lips.has(id)` at 1953). A member called `lips` is shadowed there, and `lips.append` on a Dictionary fails to compile. After the move, `git grep -n -P '\blips\b' -- sketches/core-loop/tools/bot_climb.gd` must show only the local Dictionary's lines (its declaration and its three uses), and `route_lips` at its declaration and the two edited lines.
- The word-for-word proof lists eight edited lines, not six: the route signature, the deleted `var legacy := _mind_slope()`, `route_lips.clear()`, `route_lips.append(out.back())`, `_ground.call(at.x, at.y)`, the route_any signature and its two inner route(...) calls. Anything else that differs from old driver lines 1852-2015 is a fault.
- Build `_climber` in _init on the line straight after `game = game_ref`, with `Callable(self, "_ground_point")`. A lambda or a direct bound reference is not the fix, because bot_charge_recover_test and bot_sling_drop_test override _ground_point.
- Either change sketches/core-loop/design-v3/park/stages/2-park_flume.md:49 ("tools/bot_driver.gd's climb route") to name tools/bot_climb.gd, and then run `npm run check:docs` and `npm run check:project`, or leave it and list it in the report as a stale doc line. The coordinator should pick one in the brief. I recommend the one-word edit, so the page names the right owner (rule 6).
- Leave the comments in the two tests that name `_climb_route` (bot_basin_exit_test:13, bot_flume_exit_test:16-20) untouched, and list them in the report as stale wording, not delete candidates.
- No test runs the legacy (stage 5, MIND_STAGE) branch of the planner directly. The bool is threaded through unchanged, and nothing between retries changes `_mind_slope_spent`, so the change keeps behaviour. Say this in the pull request text, since no focused test proves it.
- Commit the .uid file the Godot import writes for tools/bot_climb.gd, as B6 did for bot_brindle_rings.gd (commit 534ee8f48).
- Keep the named extra call `npm run sketch:fast -- --base origin/entropy/gate --test crown_warden_bot` (108.7 s solo) next to the one plain call. Under plan(), a solo test is charged its full time against the 900 s budget, so the plain call may defer it.
