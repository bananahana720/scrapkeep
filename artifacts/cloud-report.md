import not clean

# Cloud worker: run-at-work, commit d8e5eca0

Import: second pass crashed (SIGABRT), no stamp written. The native horde_stepper library does not load here (needs GLIBC_2.43), so crowd tests ran on the slower script path. No game file changed.

| test | result | exit | s |
|---|---|---|---|
| attack_rows | green | 0 | 6 |
| unit_suite | red | 1 | 46 |
| camp_work | green | 0 | 303 |
| wreck_pose | green | 0 | 141 |
| off_shift | green | 0 | 214 |

Not finished yet: enemy_camps, death_warm, tom2_mob_animations, sound_twins, content_registry_reach, leader_debris, machine_bodies, machine_pieces, enemy_clips, enemy_shader_autoregister, park_machines, impact_families, impact_roster, horde_correctness_regression, bake_warm, first_warm, first_draws, spawn_warm, look_after_warm, ink_outline, near_lens, paint_keep, spine_event_kinds, test_batch_reset, line_director, world_director, plant_unused_warden, plant_legacy-save, plant_listed-trick, plant_lost-page, plant_line-comes-straight-back

## Failing lines

### unit_suite

```
[presentation listener coverage] got ["pack_offshift"], want [] -> FAIL
unit_suite_test: FAIL (1 of 1152 checks)
```
