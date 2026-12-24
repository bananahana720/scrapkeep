import not clean: the second import pass crashed (SIGABRT), no stamp written, 4973 imported files, not repeated.

# Control run: claude/run-at-work-control

Start commit accca08cc2be6d291ac7defe0474e8c4c7a13ea2. No game file changed, nothing repaired.
The native horde_stepper library did not load (needs GLIBC_2.43), so crowd tests ran the slower script path.

Result: 21 green, 8 red, 0 not run yet.

- machine_bodies: exit 124 is the 400 s limit (four tests were running at once). No failing check up to the cut (218 PASS lines). Not run again.
- ink_outline: its own last line says PASS (74 checks); red only for the SCRIPT ERROR (at res://tests/ink_outline_test.gd:494, in _mounted).
- The import wrote three untracked .uid files under tests/; they were deleted, not committed.

| group | test | result | exit | seconds |
|---|---|---|---|---|
| 1 | attack_rows_test | RED | 1 | 5 |
| 1 | unit_suite_test | RED | 1 | 34 |
| 1 | off_shift_test | RED | 1 | 154 |
| 1 | enemy_camps_test | green | 0 | 53 |
| 1 | death_warm_test | green | 0 | 17 |
| 1 | tom2_mob_animations_test | RED | 1 | 46 |
| 1 | sound_twins_test | green | 0 | 17 |
| 1 | content_registry_reach_test | green | 0 | 4 |
| 2 | leader_debris_test | green | 0 | 97 |
| 2 | machine_bodies_test | RED | 124 | 401 |
| 2 | machine_pieces_test | green | 0 | 138 |
| 2 | enemy_clips_test | RED | 1 | 87 |
| 2 | enemy_shader_autoregister_test | green | 0 | 41 |
| 2 | park_machines_test | green | 0 | 17 |
| 2 | impact_families_test | RED | 1 | 47 |
| 2 | impact_roster_test | green | 0 | 6 |
| 2 | horde_correctness_regression_test | green | 0 | 52 |
| 3 | bake_warm_test | green | 0 | 22 |
| 3 | first_warm_test | green | 0 | 20 |
| 3 | first_draws_test | green | 0 | 24 |
| 3 | spawn_warm_test | green | 0 | 18 |
| 3 | look_after_warm_test | green | 0 | 22 |
| 3 | ink_outline_test | RED | 0 | 22 |
| 3 | near_lens_test | green | 0 | 47 |
| 3 | paint_keep_test | green | 0 | 82 |
| 3 | spine_event_kinds_test | green | 0 | 0 |
| 3 | test_batch_reset_test | green | 0 | 29 |
| 3 | line_director_test | green | 0 | 9 |
| 3 | world_director_test | green | 0 | 4 |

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

### off_shift_test

```
[nothing of the lamp_swarm hangs about the ball] longest 0.34 s -> FAIL
off_shift_test: FAIL (1 of 102 checks)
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

### machine_bodies_test

```
(no FAIL or SCRIPT ERROR line; last lines follow)
WARNING: ACE music: missing /home/user/scrapkeep/sketches/core-loop/assets/music_ace/spillway/calm.drums.ogg; playing the synth engine instead
     at: push_warning (core/variant/variant_utility.cpp:1033)
     GDScript backtrace (most recent call first):
         [0] ace_ready (res://src/presentation/audio.gd:2223)
         [1] _ace_stage (res://src/presentation/audio.gd:2332)
         [2] _flush_flow (res://src/presentation/audio.gd:7097)
         [3] _process (res://src/presentation/audio.gd:1433)
[silent] near_miss arrived
```

### enemy_clips_test

```
[seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
[planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
enemy_clips_test: FAIL (2 of 380 checks)
```

### impact_families_test

```
[the Warden sheds its own collar on a posture break]  -> FAIL
[the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
impact_families_test: FAIL (2 of 47 checks)
```

### ink_outline_test

```
SCRIPT ERROR: Invalid call. Nonexistent 'bool' constructor.
```

