# Scope of unit K8, round 54

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** K8 (LEAD-314): the Warden's charge fields. The plan drops the charge object and does two small parts: the dam's charge catch-up arithmetic moves out of warden_reactor.gd into warden.gd, and W12's Warden reach guard is widened to cover _charge_time and _charge_len.

**Why.** LEAD-314 holds at 42dcc1af3. src/combat/warden.gd keeps three fields: `var _charging` (line 99), `var _charge_time` (line 100) and `var _charge_len := PULSE_TELEGRAPH` (line 115). Inside warden.gd they are used on 21 lines: _step_pulse 726-753, _pulse 850-853, charge_fraction 947, judge_hit 991, _begin_stagger 1103-1105, and state_name and is_charging 171-175.

Option 1, a charge object (an inner class or a new file with on, time and length, plus start, advance, fraction and clear), leaves MORE code. It adds about 8 to 12 lines of class, every one of the ~17 in-file uses becomes `_charge.x`, and nothing is deleted. The tests that stage a charge would still reach a private (`w._charge.on = true`), and the guard regex would have to change shape. Leave it.

Option 2, a public set of test-staging calls (set_charging(on), set_charge_time(s), charge_length() or charge_left()), adds three public calls that only tests use. They would make public a state the game never reaches: charging with no ring and no hook. W12's scope (scope-r51-w12.md, lines 72-77 and 136) weighed set_charging and turned it down for the same reason. There is also a catch: `charge_fraction()==0.0` cannot replace warden_posture_test's `_warden._charge_time == 0.0` check without weakening it, because it is already 0 when not charging. Leave it.

What is worth doing is small.
(a) The only reach from src into a charge field outside warden.gd is src/combat/warden_reactor.gd:194, `warden._charge_time = maxf(0.0, warden.pulse_clock() - (warden.cycle_now() - seconds))`. That is Warden-state arithmetic done in the mount driver. Its only real caller passes `seconds = _charge_len` (warden.gd:753 `_hook("on_charge", [self, _charge_len])`), so the expression can move into warden.gd as one call with bit-identical operands and order. Deep-module rule 7.
(b) W12's guard (WARDEN_REACH in tests/unit/bmb_seams_case.gd) names only `_charging|_pulse_clock`. A new reach into `_charge_time` or `_charge_len` from src, tests or tools passes unseen today. Widening the alternation and pinning the 19 remaining lines per file closes that gap. This is the guard the lead implies, and it is small.

The other two items in the lead stay. tests/player_fx_test.gd `_hold_charge` (lines 710-714) reaches WeaponDriver's `_charge_armed`, `_charging` and `_charge`, and the same test sets `_recover_s` on 4 lines. A public WeaponDriver.hold_charge would serve one test only. Driving the real tap-charge trigger instead would change what the test exercises and its timing. Leave it, and keep its existing per-line allowance in WARDEN_ALLOWED. tools/bot_driver.gd:2117 `sheet._face_heading(target)` and 2123 `target._charge_len - target._charge_time` belong to B12 this round. Leave both, and pin 2123 in the widened allowance.

Net size of the unit: about 20 changed lines in 4 files, adding one 2-line public call and removing one cross-file private write and the ratchet stand-in's dummy field.

**Files it would change.**
- sketches/core-loop/src/combat/warden.gd
- sketches/core-loop/src/combat/warden_reactor.gd
- sketches/core-loop/tests/warden_ratchet_test.gd
- sketches/core-loop/tests/unit/bmb_seams_case.gd
- scripts/sketch-lint.baseline.json (regenerated with the tool only, if anything changes)

**Searches it ran.**
- git grep -c -P '\b(_charging|_charge_time|_charge_len)\b' ${TIP} -- sketches/core-loop scripts -> 22 files. Most are unrelated fields with the same name: plated_brute 10, weapon_driver 13, hold_relay 6, warden_mind 5, mind_dress 3, waking_dress 3, player_ball 5 (a _charging() func). warden.gd has 21.
- git grep -n -P '\b(_charging|_charge_time|_charge_len)\b' ${TIP} -- sketches/core-loop scripts ':!sketches/core-loop/src/combat/warden.gd' ':!*.md' -> Warden reaches from outside warden.gd: src/combat/warden_reactor.gd:194 (write of _charge_time); tests flume_line_posture 204 and 208, landing_shockwave 41, park_reactor_prelaunch 30, 31, 35 and 44, park_reactor_rhythm 48, warden_bodies 299, warden_mantle_surface 51-52, warden_posture 185, warden_reactor_test 420, windup_rows 149, 150, 157 and 159; tools/bot_driver.gd:2123. Also the stand-in field warden_ratchet_test.gd:40 `var _charge_time` (declaration only, never read) and the Node fixture scripts/ci/selection-mutation.test.mjs:206 (a string it mutates on purpose; leave it).
- git grep -n -P '^(?![ \t]*#)[^\n]*?(?:\.|["\x27])_(charging|pulse_clock|charge_time|charge_len)\b' ${TIP} -- sketches/core-loop/src sketches/core-loop/tests sketches/core-loop/tools, first capture per line -> 20 lines in 13 files: warden_reactor.gd:194 charge_time; flume_line_posture charging x2; landing_shockwave charging; park_reactor_prelaunch charging, charge_time, charge_time, charging; park_reactor_rhythm charging; player_fx charging; warden_bodies charge_time; warden_mantle_surface charging, charge_time; warden_posture charge_time; warden_reactor_test charge_time; windup_rows charging, charge_time, charging, charging; tools/bot_driver.gd charge_len. The 11 charging lines equal today's WARDEN_ALLOWED exactly.
- git grep -n -P '\.on_charge\(|"on_charge"' ${TIP} -- sketches/core-loop -> warden.gd:753 (the hook, passes _charge_len), dam_gates_test.gd:155 (Reactor stand-in with spec {}, so _is_dam is false and it never reaches line 194), warden_ratchet_test.gd:125, 133 and 165 (Mount stand-in with park_landmark, reactor and dam_face, so it reaches line 194; that is why it declares _charge_time), warden_reactor_test.gd:432-433 (a wrapper that forwards the real warden and seconds unchanged).
- git show ${TIP}:sketches/core-loop/src/combat/warden_reactor.gd lines 192-203 -> `seconds` is used only on line 194, so it becomes unused. Rename it `_seconds`, as in warden_mind.gd:76 `func on_charge(_warden, seconds: float)` and its own use.
- git show ${TIP}:sketches/core-loop/tests/warden_ratchet_test.gd | grep _charge_time -> only line 40 (the declaration). Nothing reads it.
- git grep -n -P 'CONTACT_KINDS\s*:?=' ${TIP} -- sketches/core-loop/src -> warden.gd:34 is ["stomp","slam"], a different list from BossAttacks/combat.gd ["stomp","ram","slam"], so K7 (LEAD-319) has no reason to touch warden.gd.
- git grep -n -P 'set_pulse_clock|pulse_clock\(\)|charge_fraction' ${TIP} -- '*.md' -> only the frozen survey files boss-movement-build.md and combat.md and research ATTACK-READS.md. No live page lists Warden calls, so no doc edit is needed.
- git show ${TIP}:scripts/sketch-lint.baseline.json, Warden entries -> L14 warden.gd:_drivers_requested and warned_variants, L14 warden_reactor.gd:_line_reference and _sheet_shader, L16 warden.gd (preload cycle), L20 warden_reactor -> enemy_boss_craft. An untyped method call adds no preload edge, so no list should grow.
- git -C briefs show origin/entropy/briefs:.../scope-r51-w12.md -> lines 72-77 and 136 weigh and reject a bare Warden.set_charging; line 180 records the 'hold a charge at a point' lead this unit answers.

**Parts.**
- **1. Warden owns the dam's charge catch-up.** In src/combat/warden.gd, add one public call after set_pulse_clock() (line 182), for example `func carry_clock_into_charge() -> void:` with the body `_charge_time = maxf(0.0, _pulse_clock - (cycle_now() - _charge_len))`. In src/combat/warden_reactor.gd on_charge (line 192), line 194 becomes `warden.carry_clock_into_charge()` and the parameter `seconds` becomes `_seconds` (it is now unused; warden_mind.gd uses the same convention). In tests/warden_ratchet_test.gd's Mount stand-in, `var _charge_time := 0.0` (line 40) is deleted and replaced by `func carry_clock_into_charge() -> void: pass` (mistake 13: every object that reaches the dam path of on_charge must have the call; nothing read that field). dam_gates_test's Reactor never takes the dam branch, and warden_reactor_test's wrapper passes a real Warden, so neither needs the call. Why nothing changes: on the only real path `seconds` is `_charge_len` (warden.gd:753), and pulse_clock() returns `_pulse_clock`. The operands, their order and the call point are identical, so the float result is bit-identical. No added comment, no other caller.
- **2. Guard: W12's Warden reach scan covers all three charge fields.** In tests/unit/bmb_seams_case.gd: WARDEN_REACH's alternation becomes `_(charging|pulse_clock|charge_time|charge_len)`. WARDEN_PLANT gains a dotted `_charge_time` read and a quoted `_charge_len` read, each split as `"_" + "charge_time"`, plus one near miss such as `._charge_times` that must not match. The control's expected list on line 171 becomes the four captured names in plant order; its label stays. WARDEN_ALLOWED, which compares one entry per matching line, becomes: flume_line_posture [charging, charging]; landing_shockwave [charging]; park_reactor_prelaunch [charging, charge_time, charge_time, charging]; park_reactor_rhythm [charging]; player_fx [charging]; warden_bodies [charge_time]; warden_mantle_surface [charging, charge_time]; warden_posture [charge_time]; warden_reactor_test [charge_time]; windup_rows [charging, charge_time, charging, charging]; res://tools/bot_driver.gd [charge_len]. warden_reactor.gd is not in the list, because part 1 removed it. The check still fails on an empty read, since the whole map is compared. Show it failing with the old two-name pattern, and with part 1 reverted on a scratch copy (src/combat/warden_reactor.gd [charge_time] appears). Commit the guard first with warden_reactor.gd allowed, then shrink the list in part 1's commit.
- **3. Charge object.** Leave it. It adds a class and changes every in-file use without deleting anything, and the tests would still reach a private through it.
- **4. Test-staging setters (set_charging, set_charge_time, charge_left).** Leave them. They are test-only public calls that make public a state the game never reaches, and W12's scope weighed set_charging and turned it down. The remaining reaches stay pinned per line by part 2.
- **5. player_fx_test reach into WeaponDriver (_charge_armed, _charging, _charge, _recover_s).** Leave it. A public WeaponDriver.hold_charge would serve one test, and driving the real tap-charge trigger would change what the test exercises. Its line stays in WARDEN_ALLOWED as now.
- **6. tools/bot_driver.gd sheet._face_heading and _charge_len - _charge_time.** Leave them: B12 owns bot_driver.gd this round. Line 2123 is pinned in part 2's allowance. After B12 merges, rerun the part 2 grep, including over the new tools/bot_tree_picks.gd.

**Left, with reasons.**
- The charge object: it adds code and removes none.
- Test-staging setters for _charging, _charge_time and _charge_len: test-only widening that W12's scope already turned down.
- tests/player_fx_test.gd lines 710-714 and the 4 lines that set WeaponDriver._recover_s: one test, and no honest seam on the game class.
- WeaponDriver's repeated _charge/_charging/_charge_armed resets (weapon_driver.gd 266-268, 295-297, 312-314, 615-617, 642-644, 654-655, 677-678): each is mixed with other field resets, so a helper saves only a few lines, and the lead does not cover it. Not proposed.
- tools/bot_driver.gd:2117 sheet._face_heading(target) and 2123's _charge_len - _charge_time: B12 owns the file. A later unit could give WardenReactor a public face heading and the Warden a time-left read once B12 lands.
- scripts/ci/selection-mutation.test.mjs:206 'enemy.get("_charging")': a fixture string the test mutates on purpose.

**Done looks like.** At the end:
- `git grep -n -P '\._charge_time\b' -- sketches/core-loop/src` prints nothing.
- warden_reactor.gd's on_charge calls warden.carry_clock_into_charge() (or the chosen name), and its parameter is `_seconds`.
- warden.gd has exactly one new public func, and its body is the moved expression.
- warden_ratchet_test's Mount has no `_charge_time` field and has the no-op call.
- In bmb_seams_case, WARDEN_REACH names all four private names. The planted control compares the four captured names and fails with the old pattern. WARDEN_ALLOWED equals the 19 lines listed in part 2 (src/combat/warden_reactor.gd absent), and that check fails if part 1 is reverted.
- No check label changes; only the control's expected list and the allowance grow, because the pattern widened. No comment is added and no other file changes. scripts/sketch-lint.baseline.json only shrinks or stays the same.
- One plain `npm run sketch:fast -- --base origin/entropy/gate` passes, as do npm run sketch:lint and npm test.

**Focused tests.**
- unit_suite_test (bmb_seams_case)
- every_script_compiles_test
- warden_ratchet_test
- dam_gates_test
- warden_reactor_test
- warden_hook_test
- telegraph_timing_reactor_test
- park_reactor_window_test
- park_reactor_launch_test
- park_reactor_prelaunch_test
- park_reactor_rhythm_test
- park_reactor_sheet_test
- posture_bands_reactor_test
- warden_posture_test

**Risks.**
- File overlap with G42: LEAD-322 is the `if text.is_empty(): return` and the empty candidate list in `_check_closed_reach_ins` of tests/unit/bmb_seams_case.gd, the function that also holds the WARDEN_REACH check (lines 170-176). The edits are on different lines but are adjacent. G42 should land first and K8 then merges it; if the Gate wants one fewer unit, part 2 could ride with G42 instead and K8 keeps only part 1. No file overlap with K7 (combat.gd, juice.gd, player_fx.gd, dispatcher, foreman, linker, splitter, dig_combat_test, combat README; warden.gd's own CONTACT_KINDS is a different list), G41 (scripts/ci and scripts/gate) or T22 (attack_budget_test, fub_enemy_materials_test, anim_tell_fit_test, scripts/lib/git.test.mjs).
- B12 edits tools/bot_driver.gd. The allowance is keyed by file, so it holds unless B12 moves _anchor_fight's line 2123, which B12's tree-pick move should not. Rerun the part 2 grep after merging B12 and add res://tools/bot_tree_picks.gd only if it reaches a charge field.
- Unused-parameter warning: if `seconds` is not renamed `_seconds`, Godot warns. every_script_compiles_test may treat that as a failure.
- Mistake 13: any stand-in reaching WardenReactor.on_charge's dam branch must have the new call. Only warden_ratchet_test's Mount does today. The writer reruns the on_charge grep after merging the tip.
- warden.gd is preloaded widely, so the plain sketch:fast call picks a large selection and will be slow. Make one call.

**Not settled.**
- Unknown whether any existing test fails if the dam's catch-up line is removed, which matters for the 'pin first' rule. Reading shows the move is exact: same operands, same order, and seconds == _charge_len on the only real path. The writer should state that in the PR. If they want a pin, warden_ratchet_test's free-standing `Held extends warden.gd` could hold one, but reading the charge back needs either a private read or charge_fraction() with _charging set, which adds an allowance line. Not settled whether that is worth it.
- The new call's name. carry_clock_into_charge() is a suggestion; it should say what the dam wants (the charge starts from the clock's overshoot).
- Not run in Godot. Settled by reading only.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- tests/warden_ratchet_test.gd Mount stand-in: `func pulse_clock()` (lines 44-45) and `func cycle_now()` (lines 48-49) exist only to serve warden_reactor.gd:194. That line is the only call to pulse_clock() or cycle_now() in warden_reactor.gd (searched with grep on the file; the other hit is is_charging at line 133, which stays). Nothing else the test calls on Mount (on_charge, on_pulse, in_sheet, _sheet_foot, step, rest_floor, on_exit, lane_offset) reaches them. Once part 1 lands, both stand-in methods are dead and should be deleted in the same commit as the `_charge_time` field. Mount then loses three members and gains one no-op. The scope only mentions the field. This is a missed deletion, not a break: leaving them breaks no test, it just leaves code.

**Claims in the scope that are wrong.**
- (none)

**Overlap with the unit in flight.**
- G42 (LEAD-322) edits `_check_closed_reach_ins` in tests/unit/bmb_seams_case.gd, at the `if text.is_empty(): return` near line 161 and the candidate list near line 157. K8 part 2 edits lines 45-56 (WARDEN_REACH, WARDEN_PLANT, WARDEN_ALLOWED) and line 171 (the control's expected list). The two sets of edits are at least 8 lines apart, so a three-way merge should apply cleanly. Land G42 first; K8 merges it and reruns unit_suite_test. Another option is that part 2 rides with G42 and K8 keeps only part 1.
- No file overlap with K7, G41 or T22. Pool rows checked: LEAD-319/323/315 cover combat.gd, juice.gd, player_fx.gd, dispatcher, foreman, linker, splitter, dig_combat_test and the combat README. LEAD-312/229/318 cover scripts/ci and scripts/gate. LEAD-324/321/317 cover attack_budget_test, fub_enemy_materials_test, anim_tell_fit_test and scripts/lib/git.test.mjs.
- None of the in-flight units owns a K8 file. B12 owns tools/bot_driver.gd, but its brief (r50-b12.md) moves only the tree picks into tools/bot_tree_picks.gd. `_anchor_fight`, which holds line 2123 (`target._charge_len - target._charge_time`) and line 2117 (`sheet._face_heading`), stays in bot_driver.gd, so the per-file allowance `res://tools/bot_driver.gd: [charge_len]` survives B12. D9 edits the stage pages and code_citations_case.gd. Those pages cite warden.gd and warden_reactor.gd by symbol name only (`_begin_stagger`, `guard_kind`, `_step_slag`, `POUR_OFFSET` and others), none of which K8 removes or renames, and they cite no line numbers of these files. V10 (world_reach_ins_case, park_sites, park_props) and C17 (stake_devices, run state, CONTRACTS line) do not touch any Warden file. world_reach_ins_case has no charge-field pattern.

**The plan the check recommends.** The scope's plan is the least-code option. A charge object adds a class and deletes nothing. Test-only setters widen the public interface, and W12's scope already turned set_charging down. Doing the catch-up for every Warden inside _step_pulse would change behaviour for non-dam Wardens. A driver flag would add a layer.

One refinement leaves less code. In part 1's commit, delete the Mount stand-in's `pulse_clock()` and `cycle_now()` in tests/warden_ratchet_test.gd together with `var _charge_time`, and add only `func carry_clock_into_charge() -> void: pass`. That is a net -3 members in the stand-in instead of -1.

Everything else as scoped:
- Part 2 (the guard) is committed first with `res://src/combat/warden_reactor.gd: [\"charge_time\"]` allowed.
- Part 1 then removes that entry.
- The parameter `seconds` becomes `_seconds`.
- The new Warden call goes after set_pulse_clock(), with body `_charge_time = maxf(0.0, _pulse_clock - (cycle_now() - _charge_len))`.

The result is bit-identical. On the only real path, warden.gd:753 calls `_hook(\"on_charge\", [self, _charge_len])` right after line 745 sets `_charge_len`. pulse_clock() is never overridden: the only other `func pulse_clock` or `func cycle_now` in the tree is the ratchet Mount. The call point and the operand order stay the same.

**What the brief must carry.**
- Delete Mount.pulse_clock() and Mount.cycle_now() in tests/warden_ratchet_test.gd along with `var _charge_time` (line 40), because part 1 removes their only caller (warden_reactor.gd:194). Before deleting, confirm with `git grep -n -P 'cycle_now|pulse_clock' -- sketches/core-loop/src/combat/warden_reactor.gd` that nothing in the file still calls them. Run warden_ratchet_test after the change: a missing method would raise a script error.
- Settle the rule 3 pin question before part 1 (work order 3: pin first when no existing test would catch a change). On a scratch copy, delete warden_reactor.gd:194 and run warden_ratchet_test, warden_reactor_test, park_reactor_rhythm_test, park_reactor_sheet_test and telegraph_timing_reactor_test. If one goes red, name it in the PR as the pin. If all stay green, add a small pin in warden_ratchet_test before part 1. It should use the existing `Held extends warden.gd` with spec park_landmark, family reactor and mounting dam_face, and zero chunks lost (lane 0, so no sheet is drawn). Have Held start a charge inside its own body: an undotted `_charging = true` inside the subclass does not trip WARDEN_REACH. Then call `set_pulse_clock(cycle_now() - pulse_telegraph(stage) + k)` and `Reactor.new().on_charge(held, held.pulse_telegraph(stage))`, and check charge_fraction() against k / len. The pin must pass on the unchanged code first.
- The searches behind the allowance, rerun at the tip. A perl replica of the widened WARDEN_REACH, taking the first capture per line over src, tests and tools (*.gd, as SourceScan walks them), prints 12 files and 20 lines: warden_reactor [charge_time]; landing_shockwave [charging]; park_reactor_prelaunch [charging, charge_time, charge_time, charging]; warden_posture [charge_time]; warden_reactor_test [charge_time]; player_fx [charging]; warden_bodies [charge_time]; park_reactor_rhythm [charging]; flume_line_posture [charging, charging]; warden_mantle_surface [charging, charge_time]; windup_rows [charging, charge_time, charging, charging]; tools/bot_driver [charge_len]. After part 1 this is 19 lines in 11 files, exactly the scope's list. The first capture on each existing `_charging` line does not change, so today's 11 entries survive as they are.
- The new plant lines in WARDEN_PLANT must keep the field names split (`"_" + "charge_time"`). bmb_seams_case.gd is itself under res://tests, which the scan reads, so an unsplit dotted or quoted name in that file would count against its own allowance. A near miss such as `._charge_times` may stay literal, because `\b` rejects it.
- The scan checks must fail on empty input (writer rule). The allowance check fails on an empty read because the whole map is compared against a non-empty WARDEN_ALLOWED. The plant check fails if the pattern does not compile, because SourceScan.search returns [] and the expected list holds 4 names. Say both in the PR. No new scan code path is added.
- Name stand-in audit (mistake 13) and the searches behind it. `git grep -n -P 'on_charge'` over sketches/core-loop and scripts shows four kinds of non-src caller. dam_gates_test.gd:155's Reactor has spec {}, so _is_dam is false and the call is not needed. warden_ratchet_test.gd:125, 133 and 165's Mount reaches the dam branch and needs the call. warden_reactor_test.gd:431-433's wrapper forwards a real Warden. warden_hook_test.gd:42 is a recorder driver that is not WardenReactor. No `"on_charge"` string or callv exists outside warden.gd:753. Other dam_face stand-ins (park_reactor_ride_clamp_test:33, park_reactor_sheet_test:34, objectives_case:91, park_reactor_sheet_bot_test:101 and tools/kinetic_sheet_capture.gd) never call on_charge. Rerun this grep after merging the tip.
- No live page needs an edit. No .md outside the frozen survey files names on_charge, _charge_time, set_pulse_clock or the dam catch-up. The stage pages that code_citations_case reads cite warden.gd and warden_reactor.gd only by names K8 keeps, and no scene, .tres, formal model or dated record names these fields. WeaponCadence.tla mentions _charging, but that is the WeaponDriver's field.
- Optional, and small: line 183 of bmb_seams_case, `Warden exposes is_charging/pulse_clock/visual_rig`, already pins the Warden's public calls with has_method. Do not change its label. Changing a label is not allowed, and the new call is already exercised by the ratchet stand-in and the real dam path.
- After B12 lands, rerun the widened WARDEN_REACH capture over tools/, including tools/bot_tree_picks.gd. Its brief moves tree picks only, so no new entry is expected.
