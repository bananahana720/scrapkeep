# Scope of unit W12, round 51

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** W12: tools and tests stop reaching the Warden's private _charging and _pulse_clock (LEAD-298)

**Why.** LEAD-298 holds at 907000eae. Merge 823dbf93d (T16) moved src/combat/warden_reactor.gd onto warden.is_charging() and warden.pulse_clock() and closed the src scan in tests/unit/bmb_seams_case.gd (_check_closed_reach_ins) against `._charging`, `._pulse_clock` and their quoted forms. That scan reads only res://src, so tools and tests still reach the two fields. The widened pattern `^(?![ \t]*#).*?(?:\.|["'])_(charging|pulse_clock)\b` matches 98 lines in 26 files under tests and tools, and 0 in src.

Most of the work is mechanical. Readers switch to the two getters that already exist. Every _pulse_clock writer (37 lines in 16 files: 14 tests plus tools/perf_bench.gd and tools/stress_capture.gd) is served by one public setter beside the getter, `func set_pulse_clock(seconds: float) -> void: _pulse_clock = seconds`. It does the same assignment, so no behaviour or pinned number changes. Two tools call it, so it is not for tests only. bmb_seams_case._check_explicit_setters already uses this pattern with Parts.set_seams and Synergies.set_table.

A helper in tests/support was weighed and rejected for three reasons: tools cannot depend on tests, the helper could only do warden.set("_pulse_clock") (the reach hidden in a string, which the brief rules out), and it would add a layer.

Once the getters and setter are in, the scan can widen to src, tests and tools with a small fixed allowance list. That makes the rule last.

**Files it would change.**
- sketches/core-loop/src/combat/warden.gd
- sketches/core-loop/tools/bot_driver.gd
- sketches/core-loop/tools/perf_bench.gd
- sketches/core-loop/tools/stress_capture.gd
- sketches/core-loop/tools/warden_states_capture.gd
- sketches/core-loop/tests/unit/bmb_seams_case.gd
- sketches/core-loop/tests/flume_line_posture_test.gd
- sketches/core-loop/tests/landing_shockwave_test.gd
- sketches/core-loop/tests/park_reactor_rhythm_test.gd
- sketches/core-loop/tests/park_reactor_sheet_test.gd
- sketches/core-loop/tests/telegraph_timing_mind_test.gd
- sketches/core-loop/tests/telegraph_timing_reactor_test.gd
- sketches/core-loop/tests/telegraph_timing_swarm_test.gd
- sketches/core-loop/tests/threat_sites_test.gd
- sketches/core-loop/tests/w45_perf_cpu_unit2_test.gd
- sketches/core-loop/tests/warden_anchor_test.gd
- sketches/core-loop/tests/warden_bodies_test.gd
- sketches/core-loop/tests/warden_hook_test.gd
- sketches/core-loop/tests/warden_mind_test.gd
- sketches/core-loop/tests/warden_posture_test.gd
- sketches/core-loop/tests/warden_ratchet_test.gd
- sketches/core-loop/tests/warden_reactor_test.gd
- sketches/core-loop/tests/warden_swarm_test.gd

**Searches it ran.**
- git show 907000eae:project-guide/handoff/shared/structure-sweep/pool.tsv | grep LEAD-298 -> one row, status open, kind A, risk medium; the text matches the brief.
- git diff 823dbf93d^1 823dbf93d (T16) -> warden_reactor.gd lines 133 and 194 now call is_charging() and pulse_clock(); bmb_seams_case drops the two warden_reactor allowances and adds "\"_charging\"" and "\"_pulse_clock\"" to `forbidden` and scan_pattern; the scan roots stay ["res://src"]; dam_gates_test's Reactor and warden_ratchet_test's Mount stand-ins gained is_charging()/pulse_clock().
- git grep -c -P '(?<![\w])_(charging|pulse_clock)\b' 907000eae -- sketches/core-loop/tools sketches/core-loop/tests scripts -> 28 files (one is the Node fixture scripts/ci/selection-mutation.test.mjs:162, a string the test mutates on purpose; leave it).
- Widened scan pattern: git grep -n -P "^(?![ \t]*#).*?(?:\.|[\"'])_(charging|pulse_clock)\b" 907000eae -- sketches/core-loop/tests sketches/core-loop/tools -> 98 lines in 26 files; same pattern over sketches/core-loop/src -> 0.
- _pulse_clock writes: git grep -n -P '\._pulse_clock\s*=(?!=)|set\("_pulse_clock"' -> 37 lines: landing_shockwave 1, park_reactor_rhythm 2, park_reactor_sheet 1, telegraph_timing_mind 1, telegraph_timing_reactor 7, telegraph_timing_swarm 1, threat_sites 1, warden_anchor 3, warden_bodies 1, warden_hook 2, warden_mind 3, warden_posture 3, warden_reactor 6, warden_swarm 3, tools/perf_bench.gd:830 1, tools/stress_capture.gd:389 1. Values: cycle-minus-telegraph (17 lines), 0.0 (16 lines), and 1.0, 1.5, PULSE_CYCLE, and cycle-minus-telegraph-minus-0.05. So a meaning-named call such as 'start a charge now' cannot serve them all without changing numbers; a setter can.
- _pulse_clock reads: git grep -n -P '\._pulse_clock(?!\s*=(?!=))' -> 9 lines: bmb_seams_case 1 (its literal), warden_hook 175-176, warden_posture 186, 187, 215, 225, 226, tools/bot_driver.gd:2123.
- _charging reads: git grep -n -P '\._charging(?!\s*=(?!=))' -> 39 lines in 13 files: flume_line_posture 1, telegraph_timing_mind 2, telegraph_timing_reactor 2, telegraph_timing_swarm 2, bmb_seams_case 1, warden_anchor 4, warden_hook 2, warden_mind 3, warden_posture 5, warden_reactor 9, warden_swarm 3, tools/bot_driver.gd 2 (lines 2123 and 2127), tools/warden_states_capture.gd 3 (179, 182 and 191; the lead missed this tool).
- _charging writes: git grep -n -P '\._charging\s*=(?!=)' -> 14 lines. On real Wardens, 10 lines in 6 tests: flume_line_posture 204 and 208, landing_shockwave 41, park_reactor_prelaunch 30 and 44, park_reactor_rhythm 48, warden_mantle_surface 51, windup_rows 149, 157 and 159. On a stand-in's own field: w45_perf_cpu_unit2 181 (FakeWarden) and warden_ratchet 132 and 166 (Mount). On a different class: player_fx_test 713 `driver._charging` (WeaponDriver's own private field, not the Warden).
- Quoted forms: git grep -n -P '"_(charging|pulse_clock)"' -> tools/perf_bench.gd:830, tools/stress_capture.gd:389 (warden.set("_pulse_clock", ...)) and the .mjs fixture.
- Compound writes: git grep -n -P '_pulse_clock\s*[-+*/]=' -> only warden.gd:737 (its own step).
- Receiver check: every Warden in the touched tests and tools comes from game.flow.warden, combat.spawn_enemy("warden"), WardenScript.new(), Warden.new() or the test's _spawn helper. The only stand-ins are w45 FakeWarden and warden_ratchet Mount; tests/doubles/spine_spawner_double.gd already has is_charging().
- tools/bot_driver.gd:2123/2127 sit in _anchor_fight (func at 2091), in the _sheet_warden branch (reactor + dam_face + park_landmark + mount_driver.sheet_live), so only a real Warden reaches them. They are not tree picks. B12's done-grep names only tree_policy|tree_picks|late_offer_*|_tree_rng|_wire_tree|_answer_pending_tree|_on_tree_offered|_on_world_one_tree_offered, so the line stays in bot_driver.
- Pushed in-flight branches (git fetch; diff from merge-base): only C15 (origin/entropy/c15-mind-deck-in-combat) shares a file, tests/threat_sites_test.gd, in the DESCRIPTORS hunk at line 84; W12 edits line 231. C16, G36, T17 and V9 share nothing. B12, T18 and K4 are not pushed.
- T18's seven Recorder cases (git grep -l -P '^class Recorder' -- tests/unit): bot_driver_sources_case, contraption_builders_case, core_palette_colours_case, model_loads_case, run_state_writers_case, source_scan_case, warden_reach_ins_case. bmb_seams_case is not among them, and none of T18's eleven tests are W12 files.
- Other closed-scan tokens in tests and tools: git grep -c -P '^[^#\n]*(\.(_pickup_material|_rest|_takeover_cd|_center|_dropping)\b|\._refit\(|"_look"|"_kit")' -> about 65 files. So only the Warden pair can widen to tests and tools, not the whole closed scan.
- git grep -l -P 'res://src/combat/warden\.gd' -- tests -> 62 tests, all picked by the plain sketch:fast call once warden.gd changes.
- git grep -n -P '"(pulse_clock|is_charging|visual_rig)"' -- tests tools scripts -> only bmb_seams_case:169 (has_method check); no pinned list of Warden methods to update.
- No live doc names the fields or getters (CONTRACTS.md, ARCHITECTURE.md and src/combat/README.md: 0 hits), so no doc edit is needed.
- enemy.gd has no member named `charging` (git grep -n -P '\bcharging\b' -- src/combat/enemy.gd -> 0), so FakeWarden can rename its own field.

**Parts.**
- **1. Pin the guard first (bmb_seams_case).** In tests/unit/bmb_seams_case.gd add, after PROBE_PLANT, `const WARDEN_REACH := "(?m)^(?![ \\t]*#)[^\\n]*?(?:\\.|[\"'])_(charging|pulse_clock)\\b"` (the same shape as BALL_REACH), a WARDEN_PLANT that splits each private name in its string literal ("_" + "charging"), as T16 did, because this file sits under the scanned res://tests root, and a fixed allowance map. In _check_closed_reach_ins add:
(a) a planted control that compares captured names, not a count. Lines: a dotted read, a quoted warden.set("_"+"pulse_clock", ...), a `_charging_ring` decoy and a comment line. Expect ["charging", "pulse_clock"]. This avoids the gap LEAD-297 reports for the probe control.
(b) `SourceScan.captures(t, ["res://src", "res://tests", "res://tools"], WARDEN_REACH)`, folded to path -> sorted names and compared with t.eq to the allowance map.
In the same commit delete the four Warden tokens from `forbidden` and the `|_charging|_pulse_clock` and `|\"_charging\"|\"_pulse_clock\"` pieces of scan_pattern, because the wider check replaces them and still covers src. Run the case on the unchanged callers and show the new check red (26 files today), then move the callers. The 'Warden exposes is_charging/pulse_clock/visual_rig' label stays byte for byte.
- **2. One setter on Warden.** In src/combat/warden.gd add `func set_pulse_clock(seconds: float) -> void:` with the body `_pulse_clock = seconds`, right after pulse_clock() (line 178). No other src change. No src caller calls it; its callers are 2 tools and 14 tests. It sets a real point in the Warden's own cycle, and the Warden then charges through its own path (ring, core ring, on_charge hook).
- **3. Tools.** In tools/perf_bench.gd:830 and tools/stress_capture.gd:389, `warden.set("_pulse_clock", X)` becomes `warden.set_pulse_clock(X)`; warden is the untyped game.flow.warden. In tools/warden_states_capture.gd:179, 182 and 191, `_warden._charging` becomes `_warden.is_charging()`. In tools/bot_driver.gd:2123, `target._charging` becomes `target.is_charging()` and `target._pulse_clock` becomes `target.pulse_clock()`; in 2127, `target._charging` becomes `target.is_charging()`. Leave `_charge_len` and `_charge_time` on line 2123: they have no getter and are not part of LEAD-298 (report them as a new lead). These lines stay in _anchor_fight and do not move with B12's tree picks. Land after B12 and re-find the lines after merging its tip.
- **4. Tests: readers and clock writers.** In the 14 test files that write _pulse_clock, change each `X._pulse_clock = V` to `X.set_pulse_clock(V)` with V unchanged, 35 lines. Change every Warden read of `._charging` to `.is_charging()` and of `._pulse_clock` to `.pulse_clock()`, about 45 lines. Files: flume_line_posture (read at 202 only), landing_shockwave (clock at 40), park_reactor_rhythm (50, 76), park_reactor_sheet (110), telegraph_timing_mind, telegraph_timing_reactor, telegraph_timing_swarm, threat_sites (231; typed Node3D, already calls warden._step_pulse, so the untyped call is legal), warden_anchor, warden_bodies, warden_hook, warden_mind, warden_posture, warden_reactor and warden_swarm. Labels, messages and values stay byte for byte.
- **5. Stand-ins drop the private name.** tests/w45_perf_cpu_unit2_test.gd FakeWarden: `var _charging` becomes `var charging`, is_charging() returns it, and line 181 becomes `warden.charging = true`. tests/warden_ratchet_test.gd Mount: the same rename at 39, 43, 132 and 166. Both are the stand-ins' own fields. No src caller reads them by name: winding_up() goes through WindupRows/is_charging(), and the reactor calls is_charging().
- **6. The _charging writers: leave them, allowed by name.** Allowance map after the unit, 7 files and 11 lines: tests/flume_line_posture_test.gd, landing_shockwave_test.gd, park_reactor_prelaunch_test.gd, park_reactor_rhythm_test.gd, warden_mantle_surface_test.gd and windup_rows_test.gd, each ["charging"] (they inject a charging state), plus tests/player_fx_test.gd ["charging"] (WeaponDriver's own _charging, which matches by name only).
Why leave them: three of the six also write _charge_time and read _charge_len, so a public set_charging(on) would not free them, and it would make public a state the game never reaches (charging with no ring and no hook).
Alternative for the Gate: add `set_charging(on: bool)` on Warden (+3 lines), move the 10 lines and shrink the map to player_fx alone. Either way, record a new lead: 'hold a charge at a point' (_charging, _charge_time, _charge_len) for those six tests and bot_driver:2123, plus player_fx_test's reach into WeaponDriver (_charging, _charge, _charge_armed).

**Left, with reasons.**
- The _charging writes in the six real-Warden tests (flume_line_posture, landing_shockwave, park_reactor_prelaunch, park_reactor_rhythm, warden_mantle_surface, windup_rows) are allowed by name. The honest seam would set charging and charge time together, which is outside LEAD-298. A bare set_charging would be a second setter used only by tests, and three of those tests would still reach _charge_time.
- bot_driver.gd:2123 `_charge_len - _charge_time`: there is no getter, and it is outside the lead. Record a new lead.
- player_fx_test.gd:713 `driver._charging`, `_charge`, `_charge_armed`: these are WeaponDriver's private fields, a different owner. Allow them in the scan and record a new lead.
- scripts/ci/selection-mutation.test.mjs:162 `'enemy.get("_charging")'`: a fixture string the Node test mutates on purpose. The .gd scan does not read .mjs.
- tests/unit/warden_reach_ins_case.gd: do not widen it. It is T18's file, and its pattern catches every Warden private, so widening it would flag hundreds of test lines.
- The rest of the closed scan (_rest, _center, _dropping, _look, _kit and the other tokens) stays src-only: about 65 test and tool files reach those names.

**Done looks like.** The plan has 23 files: warden.gd, 4 tools, 17 tests and bmb_seams_case. One writer can do it in one session: the edits are mechanical, about 85 lines, and one plain call proves them.

Done looks like:
- `git grep -n -P "^(?![ \t]*#).*?(?:\.|[\"'])_(charging|pulse_clock)\b" -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools` prints exactly 11 lines in 7 files, every one a `._charging =` write in the allowance list. Today it prints 98 lines in 26 files.
- `git grep -n -P '(?<![\w])_pulse_clock\b' -- sketches/core-loop/tests sketches/core-loop/tools` prints nothing.
- warden.gd gains only set_pulse_clock (2 lines plus spacing).
- bmb_seams_case's new check compares path -> names with the fixed map over all three roots. Its planted control compares captured names. The case was shown red on the base callers before they moved. The four Warden tokens are gone from the src-only list and pattern, and no existing label changed.
- No value, label or message changed. No comment was added. The lint baseline does not change.

Landing order:
- After B12, which owns tools/bot_driver.gd; W12's 2-line edit is in _anchor_fight, far from the tree picks.
- After C15, which shares tests/threat_sites_test.gd in a different hunk.
- After G37 of this round, which shares tests/unit/bmb_seams_case.gd in _check_ball_reach_ins and the constant block. G37 should land first, and W12 puts its check in _check_closed_reach_ins.
- D8, K5 and T19 share no file with W12.

**Focused tests.**
- unit_suite_test (bmb_seams_case)
- every_script_compiles_test (tools compile)
- flume_line_posture_test
- landing_shockwave_test
- park_reactor_rhythm_test
- park_reactor_sheet_test
- telegraph_timing_mind_test
- telegraph_timing_reactor_test
- telegraph_timing_swarm_test
- threat_sites_test
- w45_perf_cpu_unit2_test
- warden_anchor_test
- warden_bodies_test
- warden_hook_test
- warden_mind_test
- warden_posture_test
- warden_ratchet_test
- warden_reactor_test
- warden_swarm_test
- park_reactor_prelaunch_test (drives bot _fight into the sheet branch at bot_driver:2123)
- park_reactor_bot_hand_test
- park_reactor_launch_test
- park_reactor_window_test
- park_reactor_sheet_bot_test
- w45_combat_formal_fixes_test (loads tools/stress_capture.gd)
- windup_rows_test and warden_mantle_surface_test (unchanged; allowed by name; extra --test call only if the plain call does not pick them)

**Risks.**
- The plain sketch:fast call picks the 62 tests that name src/combat/warden.gd plus 7 solo tests (telegraph_timing_reactor and park_reactor_rhythm at 360 s, telegraph_timing_swarm at 360 s, flume at 180 s). Expect a long run and launch it once in the background, as the brief says.
- If the planted literals are not split, the new scan matches its own file (bmb_seams_case lies under res://tests).
- The scan matches by field name, not by receiver type, so it cannot tell WeaponDriver._charging (player_fx_test) from the Warden's. A file in the allowance list could slip a Warden read back in unseen.
- B12 shifts bot_driver line numbers, and K4 edits enemy.gd, which FakeWarden extends. After merging the tip, re-run the greps and check the FakeWarden `charging` rename does not collide with anything K4 adds.
- tools/perf_bench.gd, stress_capture.gd and warden_states_capture.gd call on untyped vars, so a misspelt call fails only when the tool runs. every_script_compiles_test will not catch it. Prove by reading, or with one short run of each tool on a scratch HOME if the reviewer asks.
- Mistake 13 of the brief: any object that reaches the new calls must have them. Every receiver found is a real Warden or one of the two renamed stand-ins. The writer re-runs the search after merging, in case a new stand-in has appeared.

**Not settled.**
- The Gate should choose between a six-file allowance for the _charging writers (my recommendation) and a public Warden.set_charging(on) that shrinks the allowance to player_fx_test alone.
- I did not settle whether to keep the Warden tokens in the src-only scan as well as the new three-root scan. I recommend deleting them from the src-only list, because the new scan covers src and one rule should have one home.
- I did not run Godot. I settled by reading that the untyped calls on a `Node3D`-typed var compile, using threat_sites_test, which already calls warden._step_pulse on one.
- B12, T18 and K4 are not pushed, so I could not diff them. The shared-file claims for them rest on their briefs' file lists.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Nothing is materially wrong. All the counts reproduce at 907000eae. The widened pattern `^(?![ \t]*#).*?(?:\.|["'])_(charging|pulse_clock)\b` over src, tests and tools prints 98 lines in 26 files, and 0 of them are in src. There are 35 _pulse_clock write lines in 14 tests plus 2 tools, which makes 37. There are 14 `._charging =` writes. The quoted forms appear only at perf_bench:830 and stress_capture:389.
- One understatement: the scope calls the allowance 'path -> sorted names'. If that folds to one entry per name, a new Warden `_charging` read added to one of the 7 allowed files passes unseen. The risk is listed but nothing in the plan closes it. It must pin one entry per matching line (or a count per path). SourceScan.captures returns one row per line for this `^`-anchored pattern, because search_all cannot match twice from one line start, so the line count is the natural pin.
- 'No live doc names the fields or getters' is true for the Warden fields. Six maintained docs (not structure-sweep pages) cite warden.gd by line number: PARK.md 376, 6-park_crown.md 349 and 535-540, E1-DENSITY.md 424-426 and 507, POLES-FLAILS.md 512-522, and LANDMARK-CARDS.md 555-563. The new 3-line setter after line 179 makes each of them drift 3 lines further. No guard checks those numbers, and D8 (LEAD-293) is the unit that removes the crown page's line numbers, so nothing breaks. It is a note, not a blocker.

**Overlap with the unit in flight.**
- C15 (pushed as origin/entropy/c15-mind-deck-in-combat) shares tests/threat_sites_test.gd. C15 edits the DESCRIPTORS list at line 84 and W12 edits line 231. These are different hunks, so W12 should land after C15. No other pushed branch (C16, G36, T17, V9) touches any W12 file or adds a new _charging or _pulse_clock reach: a diff of each from its merge-base shows 0 added lines that match.
- B12 (not pushed) owns tools/bot_driver.gd. Lines 2123 and 2127 are in _anchor_fight, inside the _sheet_warden branch, and are not tree picks. B12's done-grep does not name them, so they stay in bot_driver. W12 lands after B12 and finds the lines again after merging.
- K4 (not pushed) edits src/combat/enemy.gd, which FakeWarden extends. enemy.gd has no member named `charging` today, and K4's brief adds none. Re-check after merging.
- T18 owns tests/support/source_scan.gd and seven Recorder cases. bmb_seams_case is not one of them. T18 only appends a Recorder class and write() after the existing functions and leaves captures(), matching() and search() unchanged, so W12's SourceScan calls still work.
- This round: G37 (LEAD-297) shares tests/unit/bmb_seams_case.gd, because it edits the PROBE_PLANT and PROBE_REACH control in _check_ball_reach_ins and the constant block where the scope puts WARDEN_REACH. G37 lands first. T19 (LEAD-284, the park_reactor_entry_test leak) has an unknown fix site; if the leak is a Warden ring or core ring, T19 could touch src/combat/warden.gd. The Gate should ask T19's scope for its file list. If it touches warden.gd, land W12 second. D8 and K5 share no file.

**The plan the check recommends.** The code side of the scope (parts 2 to 6) is the least-code plan. The setter is the only call that serves all 37 writers without changing a value. A tests/support helper would be a string set() or a layer, and tools cannot load it. I re-checked the readers, the setter, the stand-in renames and the _charging-writer allowance, and they hold.

There is one possibly smaller home for the guard. It also avoids the file G37 owns, so the Gate should weigh it: put the tests-and-tools half in tests/test_tool_owners_test.gd `_check_public_read_seams`. That function already scans ROOTS ["res://tests","res://tools"] with a split-literal pattern, for exactly this kind of rule ('no unlisted file reaches a private field; use the public read seam'). Its `_check_allowlist` already fails on unexpected files and on stale allowlist entries. Because the allowlist is non-empty, it also fails when the roots read nothing.

The change there is one const ALLOWED_WARDEN_PRIVATE_WRITES (7 files), one SourceScan.matching line and one _check_allowlist line. A planted control still has to be added, as SourceScan.search on a split-literal plant comparing captured names. bmb_seams_case would then stay as it is, keeping its src-only Warden tokens. The cost is that the rule has two homes, src in bmb_seams_case and tests/tools in test_tool_owners_test, where the scope's version has one 3-root check.

If the Gate wants one home (the scope's choice), keep the bmb_seams_case plan. Then:
- Land it after G37.
- Pin rows per line, not names per path.
- Keep the T16 label and the other src tokens byte for byte.

Either way, set_charging stays out. The six _charging writers stay allowed by name, and the 'hold a charge at a point' seam (_charging, _charge_time, _charge_len, also bot_driver:2123) and player_fx_test's WeaponDriver reach are recorded as new leads.

**What the brief must carry.**
- The allowance pins one entry per matching line (or a line count per path), not a set of names. For example, flume_line_posture holds 2 lines, windup_rows 3, park_reactor_prelaunch 2, and landing_shockwave, park_reactor_rhythm, warden_mantle_surface and player_fx 1 each, for 11 lines in all. A Warden read added later to an allowed file must then fail. Show this by planting one extra `._charging` read in an allowed file on a scratch copy, or in the planted control.
- Split every literal in the new constants and the plant so the scan does not match its own file (bmb_seams_case and test_tool_owners_test both sit under res://tests), following the precedent of BALL_PLANT and test_tool_owners_test's "\\._pos" + "ture". WARDEN_REACH itself is safe, because `)_(charging` has no dot or quote before the underscore. Before deleting the four Warden tokens from bmb_seams_case's `forbidden` list and scan_pattern, check that no src line uses a prefix form (`._charging_x`): `git grep -c -P '[."]_(charging|pulse_clock)\w'` over src, tests and tools prints nothing today, so deleting them loses no coverage.
- Selection effect to state in the PR: tools/perf_bench.gd, stress_capture.gd, warden_states_capture.gd and bot_driver.gd newly call is_charging, pulse_clock and set_pulse_clock. The tier-2 stand-in lever in scripts/sketch-fast.mjs (selectTests, from about line 705) will also pick the tests that load a double whose methods all exist in warden.gd but lack these calls. tests/doubles/spine_spawner_double.gd's DoubleEnemy (is_dead, is_charging, knock, flash; about 17 tests) is the likely case. Expect a longer plain call, which is expected and not a fault.
- No test runs tools/warden_states_capture.gd, and no test reaches the Warden path of tools/perf_bench.gd: stage_entry_budget_test names perf_bench only in comments, and scripts/checkpoint.mjs and sketch-nightly run it outside sketch:fast. Their calls are on untyped variables, so every_script_compiles_test cannot catch a misspelt call. Before the PR, make one short run of perf_bench's warden scene on a scratch HOME, or prove by reading that flow.warden is always a warden.gd instance: flow._spawn_warden calls spawner.spawn_enemy("warden"), and no W12 tool uses the spine double.
- Name these focused tests for the bot line: park_reactor_prelaunch_test, park_reactor_sheet_bot_test, park_reactor_bot_hand_test, park_reactor_launch_test, park_reactor_window_test (these name bot_driver), plus bot_latch_arm_test, posture_bands_mind_test, posture_bands_swarm_test and sable_bot_hands_test, which mention _anchor_fight or _sheet_warden. Name w45_combat_formal_fixes_test, which loads stress_capture.gd and checks only its private-array text, not _pulse_clock.
- Landing order: after C15 (threat_sites_test), B12 (bot_driver), G37 (bmb_seams_case, if the guard stays there), and T19 if its leak fix touches warden.gd. Re-run the 98-line grep after merging each, in case a new stand-in or a new reach has appeared.
- Record three new leads: (1) a 'hold a charge at a point' seam for _charging, _charge_time and _charge_len (park_reactor_prelaunch, warden_mantle_surface, windup_rows, and bot_driver:2123's `_charge_len - _charge_time`); (2) player_fx_test:713's reach into WeaponDriver's _charging, _charge and _charge_armed; (3) bot_driver:2122's `sheet._face_heading(target)`, a private reach into the reactor sheet driver on the same block of lines.
