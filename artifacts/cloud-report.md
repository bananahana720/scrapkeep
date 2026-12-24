# Ball tests 2: report

Checkout `bc543c3b` against comparison `accca08c`. 56 tests: 45 green, 10 red, 1 timeout. Nothing was repaired; no game or test file changed.

## Lines only this checkout has

- `harpoon_break` (not on comparison): 9 checks, "smash landed true ..., broken false" for drill_crew, foreman and linker, each at 22.5, 26.0 and 30.0 m/s. Not rerun.
- `enemy_body_push` (not on comparison): `Solid contact ... (chaser) 180.00 m/s, step 418 travel (0.0, 2.0, 0.0) m`, then `Assertion failed` at `rigid_ball.gd:192`. The test stops with no result line. Same error when run alone.
- `side_step`: timed out at 600 s in the list; passed alone, 175 checks, 0 script errors, but took 601 s against its own 600 s limit. Comparison has 130 checks, 421 s. No failing line.
- `landing_shockwave`: script error, previously freed object passed to `_kinds` (test line 166). Passed alone with no error, so intermittent.
- `archetype_synergies_elevation`: tick 16.000 ms against a 16.0 ms budget. Passed 56/56 alone, so load.
- `attack_facts_enemy`: no new failing check. `[timeline]` fails on both with a different md5 (here 9e3a0e43, comparison 5e63b7bc). Comparison fails 6, this checkout 3.
- `cable_crew`, `enemy_lamp_swarm_asset`: same failing lines on both.
- `enemy_clips`: nothing extra here; comparison has one more failure.
- `trace_readonly`: same on both once directory names are made equal (the raw diff below is paths only).

## Limits

The native `horde_stepper` library does not load here (needs GLIBC 2.43), so crowds ran on the slower script path on both sides. No pictures, frame times or sound.

## Reruns, one at a time

```
rerun alone mine archetype_synergies_elevation exit 0, script errors 0, 36 s: archetype_synergies_elevation_test: PASS (56 checks)
rerun alone mine landing_shockwave exit 0, script errors 0, 39 s: landing_shockwave_test: PASS
rerun alone mine enemy_body_push exit 1, script errors 1, 43 s: 
ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1414 (chaser) shape 0 at (0.024222, 4.379826, -39.84246), 180.00 m/s, step 418 travel (0.0, 2.0, 0.0) m turn 0.00 deg
SCRIPT ERROR: Assertion failed.
Thu Dec 24 19:00:42 UTC 2026
rerun alone mine side_step exit 0, script errors 0, 601 s: side_step_test: PASS (175 checks)
Thu Dec 24 19:10:43 UTC 2026
```

## result.txt

```
mine GREEN aicraft_harmony exit 0, script errors 0, 6 s: aicraft_harmony_test: PASS (57 checks)
mine RED archetype_synergies_elevation exit 1, script errors 0, 69 s: archetype_synergies_elevation_test: FAIL (1 of 56 checks)
mine RED attack_facts_enemy exit 1, script errors 593, 88 s: attack_facts_enemy_test: FAIL (3)
mine GREEN body_run_warning exit 0, script errors 0, 87 s: body_run_warning_test: PASS (34 checks)
mine GREEN codex_coverage exit 0, script errors 0, 8 s: codex_coverage_test: PASS (327 checks)
mine GREEN combat_bolt exit 0, script errors 0, 44 s: combat_bolt_test: PASS
mine RED cable_crew exit 0, script errors 1, 85 s: cable_crew_test: PASS (53 checks)
mine GREEN combat_delivered_damage exit 0, script errors 0, 42 s: combat_delivered_damage_test: PASS
mine GREEN combat_pattern exit 0, script errors 0, 40 s: combat_pattern_test: PASS
mine GREEN attack_budget_late exit 0, script errors 0, 238 s: attack_budget_late_test: PASS (21 checks)
mine GREEN combat_vault exit 0, script errors 0, 50 s: combat_vault_test: PASS
mine GREEN customization_system exit 0, script errors 0, 14 s: customization_system_test: PASS (272 checks)
mine GREEN enemy_anchor_crew_asset exit 0, script errors 0, 3 s: enemy_anchor_crew_asset_test: PASS (70 checks)
mine GREEN combat_rogue exit 0, script errors 0, 87 s: combat_rogue_test: PASS
mine GREEN contact_order exit 0, script errors 0, 44 s: contact_order_test: PASS
mine RED enemy_body_push exit 1, script errors 1, 46 s: 
mine GREEN enemy_camps exit 0, script errors 0, 51 s: enemy_camps_test: PASS (427 checks)
mine RED enemy_clips exit 1, script errors 0, 64 s: enemy_clips_test: FAIL (1 of 380 checks)
mine GREEN enemy_deflector_asset exit 0, script errors 0, 40 s: enemy_deflector_asset_test: PASS
mine GREEN chaser_circled exit 0, script errors 0, 261 s: chaser_circled_test: PASS (24 checks)
mine RED enemy_lamp_swarm_asset exit 1, script errors 0, 3 s: enemy_lamp_swarm_asset_test: FAIL (4 of 85 checks)
mine GREEN enemy_drill_crew exit 0, script errors 0, 39 s: enemy_drill_crew_test: PASS (29 checks)
mine GREEN enemy_gyro_jammer_asset exit 0, script errors 0, 37 s: enemy_gyro_jammer_asset_test: PASS
mine GREEN enemy_ramp_flipper_asset exit 0, script errors 0, 3 s: enemy_ramp_flipper_asset_test: PASS (0 failures)
mine GREEN enemy_reactor_asset exit 0, script errors 0, 3 s: enemy_reactor_asset_test: PASS
mine GREEN enemy_plated_brute_asset exit 0, script errors 0, 35 s: enemy_plated_brute_asset_test: PASS
mine GREEN enemy_mind exit 0, script errors 0, 51 s: enemy_mind_test: PASS
mine GREEN enemy_lobber_windup exit 0, script errors 0, 71 s: enemy_lobber_windup_test: PASS (84 checks)
mine GREEN enemy_swarm_remnant_asset exit 0, script errors 0, 35 s: enemy_swarm_remnant_asset_test: PASS
mine GREEN feel_rumble_carve exit 0, script errors 0, 41 s: feel_rumble_carve_test: PASS
mine GREEN flail_swing exit 0, script errors 0, 46 s: flail_swing_test: PASS (13 checks)
mine GREEN enemy_winch_drone_windup exit 0, script errors 0, 74 s: enemy_winch_drone_windup_test: PASS (31 checks)
mine GREEN harpoon_line exit 0, script errors 0, 49 s: harpoon_line_test: PASS
mine GREEN hung_machine exit 0, script errors 0, 16 s: hung_machine_test: PASS (57 checks)
mine GREEN kind_wiring exit 0, script errors 0, 3 s: kind_wiring_test: PASS (5 checks)
mine GREEN horde_correctness_regression exit 0, script errors 0, 47 s: horde_correctness_regression_test: PASS (77 checks)
mine GREEN highdraft_roster exit 0, script errors 0, 75 s: highdraft_roster_test: PASS (45 checks)
mine RED landing_shockwave exit 0, script errors 1, 44 s: landing_shockwave_test: PASS
mine RED harpoon_break exit 1, script errors 0, 156 s: harpoon_break_test: FAIL (9)
mine GREEN lobber_cover exit 0, script errors 0, 55 s: lobber_cover_test: PASS (23 checks)
mine GREEN park_cover_tags exit 0, script errors 0, 10 s: park_cover_tags_test: PASS (28 checks)
mine GREEN knockback_feel exit 0, script errors 0, 111 s: knockback_feel_test: PASS
mine GREEN pod_volley exit 0, script errors 0, 62 s: pod_volley_test: PASS (4 checks)
mine GREEN on_the_hook exit 0, script errors 0, 128 s: on_the_hook_test: PASS (79 checks)
mine GREEN run_tier_dials exit 0, script errors 0, 65 s: run_tier_dials_test: PASS (283 checks)
mine GREEN ram_survivor exit 0, script errors 0, 111 s: ram_survivor_test: PASS (49 checks)
mine GREEN splitter_pod_rig exit 0, script errors 0, 45 s: splitter_pod_rig_test: PASS (36 checks)
mine GREEN ram_finishes exit 0, script errors 0, 216 s: ram_finishes_test: PASS (85 checks)
mine GREEN telegraph_held_looks exit 0, script errors 0, 3 s: telegraph_held_looks_test: PASS (5 checks)
mine GREEN tom2_enemy_attack_vfx exit 0, script errors 0, 3 s: tom2_enemy_attack_vfx_test: PASS (37 checks)
mine GREEN tarn_kit exit 0, script errors 0, 45 s: tarn_kit_test: PASS (33 checks)
mine GREEN w47_e2_swatter_boom_tender_netcaster_jolt_layer exit 0, script errors 0, 155 s: w47_e2_swatter_boom_tender_netcaster_jolt_layer_test: PASS (25 checks)
mine GREEN machine_bodies exit 0, script errors 0, 469 s: machine_bodies_test: PASS (220 checks)
mine GREEN wear_fraction_debt exit 0, script errors 0, 15 s: wear_fraction_debt_test: PASS (4 checks)
mine RED trace_readonly exit 1, script errors 0, 326 s: trace_readonly_test: FAIL (32 of 41 checks)
mine TIMEOUT side_step exit 124, script errors 0, 600 s: 
control ABSENT enemy_body_push
control GREEN archetype_synergies_elevation exit 0, script errors 0, 44 s: archetype_synergies_elevation_test: PASS (56 checks)
control RED enemy_lamp_swarm_asset exit 1, script errors 0, 4 s: enemy_lamp_swarm_asset_test: FAIL (4 of 85 checks)
control RED attack_facts_enemy exit 1, script errors 594, 66 s: attack_facts_enemy_test: FAIL (6)
control ABSENT harpoon_break
control RED enemy_clips exit 1, script errors 0, 69 s: enemy_clips_test: FAIL (2 of 380 checks)
control RED cable_crew exit 0, script errors 1, 93 s: cable_crew_test: PASS (53 checks)
control GREEN landing_shockwave exit 0, script errors 0, 51 s: landing_shockwave_test: PASS
control RED trace_readonly exit 1, script errors 0, 336 s: trace_readonly_test: FAIL (32 of 41 checks)
control GREEN side_step exit 0, script errors 0, 421 s: side_step_test: PASS (130 checks)
== archetype_synergies_elevation: < only mine, > only control
< [dense 36-enemy multi-archetype proc tick stays within 60 fps frame budget] elapsed=16.000 ms/tick budget=16.0 ms over 10 rounds max_depth=1 -> FAIL
== attack_facts_enemy: < only mine, > only control
> SCRIPT ERROR: Out of bounds get index '1' (on base: 'Array')
> [chaser0_phases] phases ["windup", "strike", "cancelled"] -> FAIL
> [chaser1_phases] phases ["windup"] -> FAIL
< [timeline] attack timing and lane geometry match base (md5 9e3a0e43229669dd3bebbdc058d77a0a) -> FAIL
> [overlap] 1 attacks open at once -> FAIL
> [timeline] attack timing and lane geometry match base (md5 5e63b7bc85c4f7fa83996359b6f1c47f) -> FAIL
== cable_crew: < only mine, > only control
same failing lines, 1
== enemy_body_push: < only mine, > only control
< ERROR: Solid contact /root/@Node3D@2/@CharacterBody3D@1414 (chaser) shape 0 at (0.024222, 4.379826, -39.84246), 180.00 m/s, step 418 travel (0.0, 2.0, 0.0) m turn 0.00 deg
< SCRIPT ERROR: Assertion failed.
== enemy_clips: < only mine, > only control
> [planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
== enemy_lamp_swarm_asset: < only mine, > only control
same failing lines, 4
== landing_shockwave: < only mine, > only control
< SCRIPT ERROR: Invalid type in function '_kinds' in base 'SceneTree (landing_shockwave_test.gd)'. The Object-derived class of argument 1 (previously freed) is not a subclass of the expected argument class.
== harpoon_break: < only mine, > only control
< [drill_crew breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
< [drill_crew breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
< [drill_crew breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
< [foreman breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
< [foreman breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
< [foreman breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
< [linker breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
< [linker breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
< [linker breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
== trace_readonly: < only mine, > only control
< [cannon plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: ver
> [cannon plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-
< [cannon trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: ver
> [cannon trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-
< [cannon tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/h
< [floor plain child completed] exit 0, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
< [floor trace child completed] exit 0, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
< [kest plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: versi
> [cannon tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/h
> [floor plain child completed] exit 0, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
> [floor trace child completed] exit 0, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
> [kest plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-li
< [kest trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: versi
> [kest trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-li
< [kest tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/hom
< [rivet plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [kest tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/hom
> [rivet plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [rivet trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [rivet trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [rivet tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
< [sable plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [rivet tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
> [sable plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [sable trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [sable trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [sable tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
< [tally plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [sable tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
> [tally plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [tally trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: vers
> [tally trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-l
< [tally tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
< [tarn plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: versi
> [tally tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/ho
> [tarn plain child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-li
< [tarn trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-linux-gnu/libm.so.6: versi
> [tarn trace child completed] exit 3, timeout false, errors ["ERROR: Can\'t open dynamic library: /home/user/scrapkeep/artifacts/local/control/sketches/core-loop/native/horde_stepper/bin/libhorde_stepper.linux.template_release.x86_64.so. Error: /lib/x86_64-li
< [tarn tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/hom
> [tarn tracing leaves the full result byte-identical] plain 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a, trace 44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a; evidence /home/user/scrapkeep/artifacts/local/measure-out/hom
== side_step: < only mine, > only control
same failing lines, 0
```
