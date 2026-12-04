# Scope of unit C27, round 59

A read-only scout scoped this unit and a second read-only agent tried to break the scope. Both read the integration tip named in the unit's brief. Where the check below corrects the scope, the check wins; where either one disagrees with the brief, the brief wins.

## The scout's scope

**Unit.** C27: the Warden's two mount drivers (src/combat/warden_reactor.gd, src/combat/warden_swarm.gd) stop reaching Warden and Enemy private members, and the Warden reach-in guard stops exempting them. LEAD-59 (the capture tool's reaches into the effects owner) is left out.

**Why.** The spawner half of LEAD-32 is already done, and so is the direct test of the effects pools in LEAD-59. `git grep -n -P '_trail_deal' 9971417d3 -- sketches/core-loop` finds one hit, DESIGN-NOTES.md:1314, which is a log record and not code. tests/unit/combat_helper_owners_case.gd line 12 sets COMBAT_REACH_LEFT to [] and checks it at lines 127-129, so no file under src reaches combat._* or spawner._* any more.

The other places LEAD-32 names are not reaches into another owner:
- windup_rows.gd reads only the public field names listed in ROWS.
- arena_waking_dress.gd's `dress._prepare()` and `dress._build()` run inside its own static `attach`.
- waking.gd's only hit is `super._top()`.
- speed_bank_test.gd's `_run` is the test's own variable.
- warden_states_capture.gd has 0 reaches.

Real private reaches left in src:
- warden_reactor.gd: 8 `warden._posture` and 2 `warden._in_play()`.
- warden_swarm.gd: 2 `warden._posture` and 1 `warden._flat_to_ball()`.
- warden_look.gd: 1 `warden._plate_material`.

tests/unit/warden_reach_ins_case.gd lets these through on purpose: `outside_warden()` (line 46) exempts every `src/combat/warden*.gd` file. That covers the two mount drivers, which own none of the guarded state. Removing their 13 reaches costs two small public calls on Warden, one swap to a public call Warden already has, two test stubs and a narrower exemption. That fits one writer and tightens a guard.

LEAD-59 is not worth doing now. The 17 reach lines in tools/fx_capture.gd serve one developer tool that quits when run headless (line 51), and no test loads it (the only mention is a comment at tests/kill_look_test.gd:7). The only call that would remove the reaches is a freeze-and-release pair on Vfx and KillMark that only this tool would use. Round 55 and unit K5 came to the same conclusion. So the two leads do not belong in one unit.

**Files it would change.**
- sketches/core-loop/src/combat/warden.gd
- sketches/core-loop/src/combat/warden_reactor.gd
- sketches/core-loop/src/combat/warden_swarm.gd
- sketches/core-loop/tests/park_reactor_phase_quarters_test.gd
- sketches/core-loop/tests/warden_ratchet_test.gd
- sketches/core-loop/tests/unit/warden_reach_ins_case.gd
- sketches/core-loop/CONTRACTS.md

**Searches it ran.**
- git grep -n -P '_trail_deal' 9971417d3 -- sketches/core-loop -> 1 hit, DESIGN-NOTES.md:1314 (a log record), 0 in code
- git show 9971417d3:sketches/core-loop/tests/unit/combat_helper_owners_case.gd -> COMBAT_REACH_LEFT = [] at line 12, checked at 127-129 (no src reach into combat._ or spawner._)
- git grep -n -o -P '(?<![A-Za-z0-9_.])(warden|w|enemy|target|boss|vfx|fx|spawner|module|owner_module|host)\._[a-z]\w*' 9971417d3 -- sketches/core-loop/src -> warden_reactor 8 _posture + 2 _in_play; warden_swarm 2 _posture + 1 _flat_to_ball; warden_look 1 _plate_material; tarn_claw 9 _knock (already listed in REACH_LEFT); rivet_kit 1 enemy._on_slammed; highdraft_fx/spillway_fx/world_fx/world_fx_word 14 reaches into their own class (out of scope)
- git grep -n -o -P '(?<!self|super)\.\_[a-z]\w*' 9971417d3 -- warden_reactor.gd warden_swarm.gd warden_mind.gd -> reactor 10, swarm 3 into Warden plus 4 into its own instance (driver._slab, _post_break_target x2, _step_pool_rise, from an inner class), mind 0
- git grep -n -P '(var|func|const|signal)\s+(_slab|_post_break_target|_step_pool_rise|_face_heading|_line_on|_sheet_view|_camera_declared)\b' -- enemy.gd warden.gd warden_kit.gd warden_look.gd -> 0, so the narrowed guard will not flag the swarm driver's reads of its own members
- git grep -c -P '(?<![A-Za-z0-9_])\w+\._posture\b' 9971417d3 -- sketches/core-loop -> src: warden_reactor 7 lines, warden_swarm 2; tests: 37 files, about 150 lines (boss.gd declares its own _posture, so test hits mix the two owners)
- git grep -c -P '\._in_play\b' 9971417d3 -- sketches/core-loop -> only warden_reactor.gd:2
- git grep -n -P '(?<![A-Za-z0-9_])_in_play\(' -> enemy.gd declares it; callers in 18 src/combat files, several of them under gameplay source-hash pins (enemy_*_asset_test.gd GAMEPLAY/BASE_LOGIC_SHA), so a rename is rejected
- git grep -c -P '\._flat_to_ball\b' -> src: only warden_swarm.gd:1 (tests: 10 files, not guarded); warden.gd:954 has a public flat_to_ball() that returns _flat_to_ball() when target != null
- git grep -n -P 'replace_posture\(' -> warden.gd (declaration) and warden_reactor.gd x2 only
- git grep -n -P '^\s*(var _posture|func _in_play|func _flat_to_ball|func flat_to_ball)\b' 9971417d3 -- tests tools -> stubs with _posture: park_reactor_phase_quarters_test.gd:14 and warden_ratchet_test.gd:40
- git grep -l -P '^\s+var mounting\b' -- tests tools -> 7 files; only warden_ratchet_test's Mount reaches the dam branch of reactor.step (line 164, fleet = null); dam_gates_test's Reactor stub has spec {}, so it takes neither the dam nor the flume branch
- git grep -n -P '_hook\("step"|mount_driver\.step\(|driver\.step\(' -> warden.gd:330 runs only after the `_in_play()` check at line 326, but dam_gates_test and park_reactor_contact_grace_test call step directly, so the _in_play term must keep its exact meaning
- git grep -n -P 'res://src/combat/warden(_reactor|_swarm)?\.gd' -- tests tools (no preloads) -> no test hashes the text of warden.gd, warden_reactor.gd or warden_swarm.gd
- git grep -n -w -P 'posture_rules|in_fight' 9971417d3 -- sketches/core-loop -> 3 hits, all a local variable in tests/field_tips_test.gd; no clash
- git grep -n -P '\b[a-z_]+\._[a-z]\w*' 9971417d3 -- tools/fx_capture.gd -> 17 lines into vfx._bursts, _fx, _glyphs, _draw_glyph and kill_mark._slots, _draw
- git grep -n -P '\.(_fx|_bursts|_glyphs|_draw_glyph|_slots)\b|kill_mark\._' -- sketches/core-loop (outside vfx.gd and kill_mark.gd) -> fx_capture 17, stress_capture 1, 9 test files into Vfx/KillMark privates (world_fx tests reach WorldFx's own _bursts; eye_film_view reaches abilities._slots)
- git grep -n -P 'tools/fx_capture|fx_capture\.gd' -- tests scripts -> only a comment at tests/kill_look_test.gd:7; no test runs the tool
- git grep -n -P '_boss_module\(\)' -> flow.gd 8 sites, plus 14 outside (tools: day_arc_capture 3, look_harness 3, w12_light_capture 2, keyline_floor_capture 1; tests: spine_worlds 2, stub_boss_read 2, structure_rows 1)
- git grep -n -P 'func arena_center' -> waking.gd:243 returns _center, the same value look_harness and w12_light_capture read as m._center
- CONTRACTS.md:704 describes the guard as 'outside src/combat/warden*.gd'; CONTRACTS.md is not listed in scripts/ci/dated-records.json

**Parts.**
- **Warden owner calls (src/combat/warden.gd).** Add two public calls next to posture() and staggered() at about line 962. (1) `func posture_rules() -> BossPosture: return _posture`: the mount drivers own the BossPosture subclasses (DamPosture, FlumePosture) and their fields (contact_drain_delay, line_held, drain_rate_scale), so they need the object. (2) `func in_fight() -> bool: return fleet != null and fleet.ctx.flow.engaged() and _in_play() and hp > 0.0`: the same four terms in the same order as the reactor's two copies, so short-circuiting and evaluation stay the same. Keep replace_posture() as it is. Delete nothing else.
- **Reactor driver (src/combat/warden_reactor.gd).** In step(): lines 113 and 127 become `if not warden.posture_rules() is DamPosture/FlumePosture`. Lines 115-116 become `var engaged: bool = warden.in_fight()`. Lines 129-130 become `var held: bool = warden.in_fight() and _line_on(warden)`. Lines 117, 131 and 132 write through warden.posture_rules(). In phase_chunks_left() (lines 143-147), bind `var rules = warden.posture_rules()` once and use it for the `is DamPosture` test and for posture / FULL. That removes 10 reaches.
- **Swarm driver (src/combat/warden_swarm.gd).** In _step_hoist (lines 129-132): `warden._posture` becomes `warden.posture_rules()` (2 places). `warden._flat_to_ball().length()` becomes `warden.flat_to_ball().length()`, Warden's existing public call. The value is the same because the same expression already checks `warden.target != null and is_instance_valid(warden.target)`. The inner class's reads of its own driver (`driver._slab`, `_post_break_target`, `_step_pool_rise`) stay, since they are members of the same file.
- **Test stubs that mirror the Warden.** tests/park_reactor_phase_quarters_test.gd: give class Stub `func posture_rules(): return _posture`. phase_chunks_left reads it for both the dam and the generic stub. tests/warden_ratchet_test.gd: give class Mount `func posture_rules(): return _posture` and `func in_fight() -> bool: return false`. Its fleet is null, so the old expression was false at its first term; line 164 drives the dam branch of step with this stub. No expected value changes.
- **Guard (tests/unit/warden_reach_ins_case.gd).** Narrow outside_warden(path) so that it exempts only res://src/combat/warden.gd, warden_kit.gd and warden_look.gd, the Warden owner files apart from enemy.gd. enemy.gd is checked today and stays checked. warden_mind.gd, warden_reactor.gd and warden_swarm.gd become checked; REACH_LEFT stays {tarn_claw.gd: [_knock]}. Add one fixture-control assertion: outside_warden is true for warden_reactor.gd, warden_swarm.gd, warden_mind.gd and enemy.gd, and false for warden.gd, warden_kit.gd and warden_look.gd. Pin it first: with the narrowed exemption on the unchanged drivers, the case must fail and list reactor {_in_play, _posture} and swarm {_flat_to_ball, _posture}; after parts 2 and 3 it passes.
- **Contract sentence (sketches/core-loop/CONTRACTS.md:704).** Change 'outside `src/combat/warden*.gd`' to name the three exempt owner files (warden.gd, warden_kit.gd, warden_look.gd), so that the page matches the guard. Run npm run check:docs and npm run check:project.

**Left, with reasons.**
- LEAD-59, the 17 reach lines in tools/fx_capture.gd into Vfx._bursts, _fx, _glyphs and _draw_glyph and KillMark._slots and _draw, plus 1 in tools/stress_capture.gd. The only call that would remove them is a freeze-at-a-fraction and release pair on Vfx and KillMark that only this tool would use. The tool quits when run headless and no test runs it, so sketch:fast could not show that nothing changed. K5 and round 55 judged it the same way. Recommend the coordinator mark the row left for that reason. The tests' reaches into the same members (9 files) are not guarded.
- The warden_look.gd reach `warden._plate_material(...)` (line 75). It stays exempt as a Warden owner file. Making Enemy._plate_material public would rename it in mind_hand, miniboss, plated_brute, rogue and vault, several of which sit under gameplay source-hash pins.
- The tool reaches LEAD-32 names: bot_driver.gd about 9 (into flow, player, boss, activities, the reactor's _face_heading), look_harness.gd about 14, and w12_light_capture.gd 3. Each would need a public call for one tool. The real shared one is flow._boss_module(), with 14 outside sites in 5 tools and 3 tests; propose it as a new lead for a public boss_module() on flow.gd, which is a formally modelled file. Swapping m._center for m.arena_center() at 3 sites is not worth it alone, because the same lines still reach flow._boss_module().
- tarn_claw.gd's 9 writes to enemy._knock (REACH_LEFT). That is a separate knock-vector API and belongs to its own lead.
- Renaming Enemy._in_play to a public name. It has callers in 18 src/combat files, many inside gameplay hash pins. Warden.in_fight() removes the only outside reach instead.
- Renaming Warden._posture. About 150 test lines across 37 files, mixed with boss.gd's own _posture. tally_kit_test and tally_set_piece_test read get("_posture") by string, which would silently return null. Tests are not guarded.
- replace_posture() stays. A combined install-and-return call would still need posture_rules() for phase_chunks_left and the swarm, so it would add code.

**Done looks like.** git grep -n -P '\b\w+\._(posture|in_play|flat_to_ball)\b' -- sketches/core-loop/src prints nothing. Warden declares exactly two new public functions, posture_rules() and in_fight(), and nothing is renamed or deleted. tests/unit/warden_reach_ins_case.gd exempts only warden.gd, warden_kit.gd and warden_look.gd, has a fixture control for that, and still lists only tarn_claw.gd in REACH_LEFT. Before the driver edits, the case failed with the narrowed exemption; after them it passes. The two stubs gain only the mirrored methods, and no expected value or assertion changes. CONTRACTS.md:704 matches the guard. These pass: one plain `npm run sketch:fast -- --base origin/entropy/gate`, `npm run sketch:lint`, `npm run check:docs` and `npm run check:project`. The draft pull request against entropy/gate says that LEAD-32's spawner and `_trail_deal` parts were already gone, and that LEAD-59 is left with the reason above.

**Focused tests.**
- tests/unit_suite_test.gd (runs tests/unit/warden_reach_ins_case.gd and combat_helper_owners_case.gd)
- tests/warden_reactor_test.gd
- tests/park_reactor_phase_quarters_test.gd
- tests/warden_ratchet_test.gd
- tests/dam_gates_test.gd
- tests/park_reactor_contact_grace_test.gd
- tests/flume_line_posture_test.gd
- tests/park_reactor_sheet_test.gd
- tests/park_reactor_ride_clamp_test.gd
- tests/posture_bands_reactor_test.gd
- tests/posture_bands_swarm_test.gd
- tests/warden_swarm_test.gd
- tests/telegraph_timing_swarm_test.gd
- tests/park_warden_wiring_test.gd
- tests/bot_latch_arm_test.gd (a slow bot test that drives the swarm's headframe hoist; run it only if the plain call does not pick it)

**Risks.**
- File-level overlap with T32, which strips comments from tests/p*.gd and so touches tests/park_reactor_phase_quarters_test.gd. T32 deletes the comment lines 8-11 (and possibly 37-38); C27 adds one line inside class Stub after line 16. The hunks are not adjacent, so either order merges cleanly. Land T32 first if it is ready, since C27's one-line addition is the trivial rebase. There is no other file overlap with T31, C25 (combat.gd _hp_of, stage_defs and the rest), C26 (the B6 files: waking_dress, consumables, reactor_relic, swarm_remnant, arena_waking_dress, bake_look, enemy_boss_craft, hero_assets, w50_asset_hooks), G51, T33, or the in-flight T25 and T29.
- D14 (design-page pointers and claims left outside D13) might also edit sketches/core-loop/CONTRACTS.md. If it touches line 704, the later of the two units rebases that one sentence.
- in_fight() must keep the reactor's term order (fleet != null, flow.engaged(), _in_play(), hp > 0.0), because tests call driver.step directly on stubs whose fleet is null.
- `not warden.posture_rules() is DamPosture` relies on `is` binding tighter than `not`, as the current `not warden._posture is DamPosture` already does.
- warden.gd is loaded very widely, so the plain sketch:fast call will pick many tests. Make one call (allow ten to twenty minutes) and rerun a red alone before calling it red.
- Tier G30 of sketch:fast picks tests whose stand-ins lack a method a changed script newly calls. The two stubs named above are the ones found. If another stub reaches the dam or flume branch of step, phase_chunks_left or the swarm's _step_hoist, it will fail loudly and needs the same mirrored method.

**Not settled.**
- I did not run Godot. Which of park_reactor_ride_clamp_test's and park_reactor_sheet_test's four stub classes reach reactor.step was settled by reading: neither file calls .step( and neither stub declares _posture. A stub that runs the dam or flume branch would show up in the writer's focused run.
- Whether the narrowed warden_reach_ins_case pattern flags anything else in warden_mind.gd, warden_reactor.gd or warden_swarm.gd that my dotted-name scan missed, for example a chained read like a.b._x of a name an owner declares. The scan of `.\_[a-z]` in those three files found only the reaches listed, so this is unlikely. The writer's planted run settles it.
- The names posture_rules() and in_fight() are suggestions and clash with nothing. The writer may choose others under the same shape.
- Whether the coordinator wants LEAD-59 closed as left or kept open for a later Vfx test-surface unit. The 9 test files reaching Vfx and KillMark privates would be the reason to keep it open.

## The check of the scope

**Holds:** yes.

**Callers or pins the scope missed.**
- (none)

**Claims in the scope that are wrong.**
- Minor: the scout's done check `git grep -n -P '\b\w+\._(posture|in_play|flat_to_ball)\b' -- sketches/core-loop/src` finds exactly the 12 driver lines at 9971417d3 (reactor 113, 116, 117, 127, 130, 131, 132, 144, 146; swarm 129, 130, 132), so it is a sound done check. None of the scout's other claims turned out wrong. I re-derived each one below.

**Overlap with the unit in flight.**
- T32 (comment strip of tests/p*.gd) edits tests/park_reactor_phase_quarters_test.gd: comment lines 8-11, and the comment at 34-35 inside _run. C27 adds one method line to class Stub after line 16. The hunks do not touch, so either order merges. Land T32 first if it is ready.
- D14 may edit sketches/core-loop/CONTRACTS.md. C27 changes one clause on line 704, which is a long single-line paragraph. If D14 rewrites that paragraph, the later unit rebases it by hand.
- No file overlap with T31, C25 (the L26 baseline at scripts/sketch-lint.baseline.json lines 694-728 lists no warden, enemy or reactor key), C26, G51, T33 (none of the three test files C27 edits has a check label with a ']' or ')'), T25 or T29. bot_latch_arm_test.gd (a b* file, owned by T29) is only run as a focused test, not edited.

**The plan the check recommends.** The plan holds, and I found no smaller one that keeps behaviour.

The swarm reads the generic posture and phase_chunks_left reads stubs that the driver never installed. Because of that, keeping a driver-side reference to the DamPosture it installs would not remove the need for a getter, and it would go stale if Warden.setup rebuilds _posture. Per-field setters on Warden would add more code than one getter.

One way to make it smaller: write outside_warden(path) from the existing OWNERS constant instead of a second hard-coded list, for example `return path == "res://src/combat/enemy.gd" or not OWNERS.has(path)`. Any equivalent works. The point is to keep one list of owner files.

**What the brief must carry.**
- Change the label of the guard's main assertion in tests/unit/warden_reach_ins_case.gd. Today it says 'only the listed src files outside combat/warden*.gd read Warden, WardenLook, WardenKit or Enemy privates'. Name the three exempt owner files instead, so the label matches the narrowed rule. The scout's part 5 does not mention the label.
- Evidence for the planted run: I ran a Node copy of the guard's regex over a scratch archive of src at 9971417d3. The Warden owners declare 231 private names (enemy.gd, warden.gd, warden_kit.gd, warden_look.gd; DECLARATION is line-anchored, so indented declarations count too). Every src hit of the pattern: tarn_claw.gd _knock (9 lines, in REACH_LEFT); warden_look.gd _plate_material (line 75, an exempt owner file); warden_reactor.gd _posture (lines 113, 117, 127, 131, 132, 144, 146 twice) and _in_play (116, 130); warden_swarm.gd _posture (129, 132) and _flat_to_ball (130). warden_mind.gd and enemy.gd have 0. So with the narrowed exemption, the failing case must list exactly reactor [_in_play, _posture] and swarm [_flat_to_ball, _posture], and nothing else.
- The narrowed exemption must keep warden_look.gd exempt, because of its reach `warden._plate_material(...)`. Otherwise the case goes red on a reach this unit leaves in place.
- Stubs: only two stand-ins reach the changed code paths. In tests/warden_ratchet_test.gd, class Mount (line 164 `d.step(m, ...)`, spec park_landmark true, mounting dam_face, fleet null) needs both posture_rules() and in_fight(); in_fight() returns false to match fleet == null. In tests/park_reactor_phase_quarters_test.gd, class Stub needs posture_rules() only. Other driver users checked: dam_gates_test's Reactor stub has spec {}, so it takes neither the dam nor the flume branch. park_reactor_ride_clamp_test and park_reactor_sheet_test never call step or phase_chunks_left. isle_tip_test (under_island) and objectives_case have no headframe mounting. park_reactor_contact_grace_test and pf41_pf42_pf43_dig_test step real Wardens. kinetic_sheet_capture.gd calls only _show_sheet.
- in_fight() must evaluate `fleet != null and fleet.ctx.flow.engaged() and _in_play() and hp > 0.0` in that order. In the flume branch, `_line_on(warden)` stays in the reactor after `warden.in_fight() and`.
- Pins checked that the change does not trip. The 4 `w.get("_posture")` reads in tally_kit_test.gd (702, 868) and tally_set_piece_test.gd (350, 373) stay valid, because _posture is not renamed. test_tool_owners_test.gd:95 checks `._posture.posture` reads under tests and tools only, and the stub edits add none. combat_helper_owners_case and bmb_seams_case pin nothing the change touches. park_graph's TOOL_FILES hash does not include warden*.gd. No test hashes the text of warden.gd, warden_reactor.gd or warden_swarm.gd. L26 does not apply, because it flags only static or underscore-named one-line forwarders. No new preload is needed (BossPosture is already preloaded at warden.gd:10), so no L16 cycle changes. CONTRACTS.md is not in scripts/ci/dated-records.json.
- Optional: add tests/test_tool_owners_test.gd to the focused tests, since it scans `._posture.posture` reads in tests.
- Name note: Warden already has a public `fight() -> String` at warden.gd:958, and `in_fight()` sits close to it. The writer may pick another name. No name clash was found for posture_rules or in_fight; the only hits are a local variable in tests/field_tips_test.gd.
