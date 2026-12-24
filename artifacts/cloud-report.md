import not clean: the second import pass crashed (SIGABRT), no stamp written, 4973 imported files, not repeated.

# Control run: claude/run-at-work-control

Start commit accca08cc2be6d291ac7defe0474e8c4c7a13ea2. No game file changed, nothing repaired.
The native horde_stepper library did not load (needs GLIBC_2.43), so crowd tests ran the slower script path.

So far: 4 green, 3 red, 22 not run yet.

| group | test | result | exit | seconds |
|---|---|---|---|---|
| 1 | attack_rows_test | RED | 1 | 5 |
| 1 | unit_suite_test | RED | 1 | 34 |
| 1 | off_shift_test | not run yet | | |
| 1 | enemy_camps_test | green | 0 | 53 |
| 1 | death_warm_test | green | 0 | 17 |
| 1 | tom2_mob_animations_test | RED | 1 | 46 |
| 1 | sound_twins_test | green | 0 | 17 |
| 1 | content_registry_reach_test | green | 0 | 4 |
| 2 | leader_debris_test | not run yet | | |
| 2 | machine_bodies_test | not run yet | | |
| 2 | machine_pieces_test | not run yet | | |
| 2 | enemy_clips_test | not run yet | | |
| 2 | enemy_shader_autoregister_test | not run yet | | |
| 2 | park_machines_test | not run yet | | |
| 2 | impact_families_test | not run yet | | |
| 2 | impact_roster_test | not run yet | | |
| 2 | horde_correctness_regression_test | not run yet | | |
| 3 | bake_warm_test | not run yet | | |
| 3 | first_warm_test | not run yet | | |
| 3 | first_draws_test | not run yet | | |
| 3 | spawn_warm_test | not run yet | | |
| 3 | look_after_warm_test | not run yet | | |
| 3 | ink_outline_test | not run yet | | |
| 3 | near_lens_test | not run yet | | |
| 3 | paint_keep_test | not run yet | | |
| 3 | spine_event_kinds_test | not run yet | | |
| 3 | test_batch_reset_test | not run yet | | |
| 3 | line_director_test | not run yet | | |
| 3 | world_director_test | not run yet | | |

## Failing lines

### attack_rows_test

```
[existing row values pinned] ROWS hash 2546585313, expected 3878315850 -> FAIL
attack_rows_test: FAIL (1)
```

### unit_suite_test

```
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (1 of 1152 checks)
```

### tom2_mob_animations_test

```
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
[burrower seats EnemyClips]  -> FAIL
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
[drill_crew seats EnemyClips]  -> FAIL
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
[prop_crew seats EnemyClips]  -> FAIL
[drill_crew death plays mechanical collapse clip before scatter]  -> FAIL
SCRIPT ERROR: Invalid access to property or key 'basis' on a base object of type 'Nil'.
SCRIPT ERROR: Invalid access to property or key '_procedural' on a base object of type 'Node3D (machine_body.gd)'.
SCRIPT ERROR: Invalid access to property or key 'transform' on a base object of type 'Nil'.
[mob animation and breakup without engine errors] ["_driver_joint Invalid access to property or key \'_procedural\' on a base object of type \'Node3D (machine_body.gd)\'. ", "_driver_joint Invalid access to property or key \'_procedural\' on a base object of type \'Node3D (machine_body.gd)\'. ", "_driver_joint Invalid access to property or key \'_procedural\' on a base object of type \'Node3D (machine_body.gd)\'. ", "_check_articulated_parts Invalid access to property or key \'basis\' on a base object of type \'Nil\'. ", "_driver_joint Invalid access to property or key \'_procedural\' on a base object of type \'Node3D (machine_body.gd)\'. ", "_check_planted_traps Invalid access to property or key \'transform\' on a base object of type \'Nil\'. "] -> FAIL
tom2_mob_animations_test: FAIL (5 of 66 checks)
```

