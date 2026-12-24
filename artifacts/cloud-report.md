# Comparison runs, branch claude/enemy-hits-runs (from bc8cfb3065)

Measuring only: no game file or test changed. All seven steps have a result file in `artifacts/cloud-runs/results/`. None is missing. Last result commit: 4a7928e8f.

## Notes

- Changed `run.sh` once (`bare` step, commit 3c6829f9a): it now copies `tests/support/level_ground.gd` into the older checkout, because the copied body push test loads it. The first `bare-body` was exit 1, 0 s, `Parse Error: Preload file "res://tests/support/level_ground.gd" does not exist.` The whole step ran again; the table shows the second run.
- The first import of this checkout failed twice (`second import was not clean (exit SIGABRT); no stamp written`): Godot aborts at the end of the pass. All 4964 `.import` files had their outputs, so the runs went ahead. The other checkouts imported normally.
- The native `horde_stepper` library did not load here (needs GLIBC 2.43): all runs used the script path.
- `bare-body`, from its log: assertion at `rigid_ball.gd:187`, after `solid_watch.gd` reported a 180.00 m/s solid contact with a chaser. No test summary line.
- Both `enemy_ground_contact_test` exit 134 runs, from their logs: signal 11 in `_stand` (line 105). Not run again.
- Ring `health`: 27 hits, all old state at pace 14, are 10000 each from `heat_cook_off`.
- Not proven: each run is a single run; nothing was looked at on a screen or listened to.

## Ring (all exit 0, 0 script errors)

| state | pace | seed | hits | health | glances | attacks | beaten | ball m/s | s |
|---|---|---|---|---|---|---|---|---|---|
| new | 10 | 1 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 86 |
| new | 10 | 2 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 93 |
| new | 10 | 3 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 89 |
| new | 10 | 4 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 87 |
| new | 10 | 5 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 82 |
| new | 10 | 6 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 94 |
| new | 10 | 7 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 83 |
| new | 10 | 8 | 15 | 150.0 | 0 | 18 | 0 of 4 | 9.9 | 79 |
| new | 14 | 1 | 3 | 30.0 | 17 | 25 | 3 of 4 | 13.9 | 93 |
| new | 14 | 2 | 1 | 10.0 | 17 | 24 | 3 of 4 | 13.9 | 89 |
| new | 14 | 3 | 3 | 30.0 | 18 | 25 | 3 of 4 | 13.9 | 90 |
| new | 14 | 4 | 3 | 30.0 | 16 | 24 | 3 of 4 | 13.9 | 84 |
| new | 14 | 5 | 4 | 40.0 | 15 | 25 | 3 of 4 | 13.9 | 88 |
| new | 14 | 6 | 3 | 30.0 | 17 | 25 | 3 of 4 | 13.9 | 90 |
| new | 14 | 7 | 3 | 30.0 | 17 | 25 | 3 of 4 | 13.9 | 83 |
| new | 14 | 8 | 1 | 10.0 | 17 | 24 | 3 of 4 | 13.9 | 90 |
| old | 10 | 1 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 81 |
| old | 10 | 2 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 80 |
| old | 10 | 3 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 75 |
| old | 10 | 4 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 75 |
| old | 10 | 5 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 80 |
| old | 10 | 6 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 78 |
| old | 10 | 7 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 74 |
| old | 10 | 8 | 0 | 0.0 | 0 | 12 | 4 of 4 | 9.9 | 70 |
| old | 14 | 1 | 3 | 29999.7 | 0 | 26 | 4 of 4 | 13.8 | 88 |
| old | 14 | 2 | 4 | 40.0 | 0 | 30 | 3 of 4 | 13.8 | 84 |
| old | 14 | 3 | 6 | 59999.4 | 1 | 53 | 2 of 4 | 13.8 | 86 |
| old | 14 | 4 | 7 | 69999.3 | 0 | 60 | 1 of 4 | 13.8 | 86 |
| old | 14 | 5 | 4 | 39999.6 | 0 | 33 | 4 of 4 | 13.8 | 95 |
| old | 14 | 6 | 3 | 30.0 | 0 | 24 | 4 of 4 | 13.8 | 87 |
| old | 14 | 7 | 5 | 40009.6 | 0 | 54 | 2 of 4 | 13.8 | 82 |
| old | 14 | 8 | 3 | 29999.7 | 0 | 43 | 3 of 4 | 13.8 | 87 |

## All other runs

| run | exit | s | script errors |
|---|---|---|---|
| own-mind | 1 | 56 | 0 |
| own-mind-held | 0 | 60 | 1 |
| own-body | 0 | 214 | 0 |
| own-stand | 0 | 91 | 0 |
| repaired | 0 | 500 | 0 |
| mind-repaired | 0 | 43 | 0 |
| bare-stand | 0 | 82 | 0 |
| bare-roll | 0 | 80 | 0 |
| bare-pack | 0 | 70 | 0 |
| bare-mind | 0 | 48 | 0 |
| bare-mind-push | 1 | 53 | 1 |
| bare-body | 1 | 41 | 1 |
| 5370094860-enemy_mind_test | 0 | 63 | 36 |
| 5370094860-enemy_prop_crew_test | 0 | 58 | 0 |
| 5370094860-enemy_ground_contact_test | 1 | 83 | 0 |
| 5370094860-pack_telegraph_record_test | 1 | 89 | 0 |
| 5370094860-attack_facts_enemy_test | 1 | 67 | 1 |
| 5370094860-enemy_body_push_test | - | - | - |
| 5370094860-harpoon_break_test | - | - | - |
| cf34315ab0-enemy_mind_test | 1 | 58 | 36 |
| cf34315ab0-enemy_prop_crew_test | 1 | 55 | 0 |
| cf34315ab0-enemy_ground_contact_test | 134 | 46 | 0 |
| cf34315ab0-pack_telegraph_record_test | 1 | 80 | 0 |
| cf34315ab0-attack_facts_enemy_test | 1 | 67 | 593 |
| cf34315ab0-enemy_body_push_test | 0 | 235 | 0 |
| cf34315ab0-harpoon_break_test | 1 | 151 | 0 |
| 018348298e-enemy_mind_test | 1 | 64 | 36 |
| 018348298e-enemy_prop_crew_test | 1 | 53 | 0 |
| 018348298e-enemy_ground_contact_test | 134 | 43 | 0 |
| 018348298e-pack_telegraph_record_test | 1 | 65 | 0 |
| 018348298e-attack_facts_enemy_test | 1 | 61 | 593 |
| 018348298e-enemy_body_push_test | 0 | 201 | 0 |
| 018348298e-harpoon_break_test | 1 | 151 | 0 |

## Failing lines

**own-mind**
```
[adapts within the run] no second adaptation in 8 s: ["ram"] -> FAIL
enemy_mind_test: FAIL (1)
```

**own-mind-held**
```
SCRIPT ERROR: Invalid access to property or key 'player' on a base object of type 'previously freed'.
```

**bare-mind-push**
```
[adapts within the run] no second adaptation in 8 s: ["ram"] -> FAIL
enemy_mind_test: FAIL (1)
SCRIPT ERROR: Invalid access to property or key 'ctx' on a base object of type 'previously freed'.
```

**bare-body**
```
SCRIPT ERROR: Assertion failed.
```

**5370094860-enemy_mind_test**
```
36x SCRIPT ERROR: Cannot call method 'has_method' on a null value.
```

**5370094860-enemy_ground_contact_test**
```
[hooker stands on the slope] hooker on the slope: sinks 0.00 m, floats 0.52 m -> FAIL
[hooker stands on the flat] hooker on the flat: sinks 0.65 m, floats 0.10 m -> FAIL
[mag_trapper stands on the slope] mag_trapper on the slope: sinks 0.00 m, floats 0.38 m -> FAIL
enemy_ground_contact_test: FAIL (3 of 21 checks)
```

**5370094860-pack_telegraph_record_test**
```
[mag_trapper recovery lasts the shared value] measured 0.000 s, RECOVERY 0.75 s, within one tick -> FAIL
[mag_trapper stands still and starts nothing in recovery] drift 0.000 m (at most 0.25), warned inside false -> FAIL
[ramp_flipper recovery lasts the shared value] measured 1.211 s, RECOVERY 0.75 s, within one tick -> FAIL
[boom_tender recovery measured] no recover in 1500 frames -> FAIL
[pit_jaw stands still and starts nothing in recovery] drift 5.400 m (at most 0.25), warned inside false -> FAIL
[line_cutter pre-shoot is its warn] record 0.75, warn_seconds 0.90 -> FAIL
[kite_drone pre-shoot is its warn] record 0.80, warn_seconds 0.90 -> FAIL
[splitter_pod recovery measured] no recover in 1500 frames -> FAIL
pack_telegraph_record_test: FAIL (8 of 272 checks)
```

**5370094860-attack_facts_enemy_test**
```
[chaser0_phases] phases ["windup", "strike", "cancelled"] -> FAIL
[chaser1_phases] phases ["windup"] -> FAIL
[overlap] 1 attacks open at once -> FAIL
SCRIPT ERROR: Out of bounds get index '1' (on base: 'Array')
[timeline] attack timing and lane geometry match base (md5 a45ccb1e9d12f5a0edbebd6875fbc245) -> FAIL
attack_facts_enemy_test: FAIL (4)
```

**5370094860-enemy_body_push_test**
```
this part does not have the test
```

**5370094860-harpoon_break_test**
```
this part does not have the test
```

**cf34315ab0-enemy_mind_test**
```
36x SCRIPT ERROR: Cannot call method 'has_method' on a null value.
[adapts within the run] no second adaptation in 8 s: ["ram"] -> FAIL
enemy_mind_test: FAIL (1)
```

**cf34315ab0-enemy_prop_crew_test**
```
[the roof hits a ball on the floor under it] hit [false], hp 99999.0 to 99999.0 -> FAIL
enemy_prop_crew_test: FAIL (1 of 18 checks)
```

**cf34315ab0-enemy_ground_contact_test**: none in the result file.

**cf34315ab0-pack_telegraph_record_test**
```
[mag_trapper recovery lasts the shared value] measured 0.000 s, RECOVERY 0.75 s, within one tick -> FAIL
[mag_trapper stands still and starts nothing in recovery] drift 0.000 m (at most 0.25), warned inside false -> FAIL
[ramp_flipper recovery lasts the shared value] measured 1.211 s, RECOVERY 0.75 s, within one tick -> FAIL
[boom_tender recovery lasts the shared value] measured 2.011 s, RECOVERY 0.75 s, within one tick -> FAIL
[pit_jaw stands still and starts nothing in recovery] drift 5.400 m (at most 0.25), warned inside false -> FAIL
pack_telegraph_record_test: FAIL (5 of 276 checks)
```

**cf34315ab0-attack_facts_enemy_test**
```
112x SCRIPT ERROR: Invalid assignment of property or key 'emission_energy_multiplier' with value of type 'float' on a base object of type 'Nil'.
[lobber_glow_independent] the glow was forced to 77 and the fact re-polled in the same tick on 0 wind-up ticks; progress still equalled the charge [] -> FAIL
481x SCRIPT ERROR: Invalid access to property or key 'emission_energy_multiplier' on a base object of type 'Nil'.
[lobber_kill_cancels] a killed lobber wind-up publishes ["windup", "strike", "recover", "windup", "strike", "recover"] -> FAIL
[timeline] attack timing and lane geometry match base (md5 9e3a0e43229669dd3bebbdc058d77a0a) -> FAIL
attack_facts_enemy_test: FAIL (3)
```

**cf34315ab0-harpoon_break_test**
```
[burrower breaks to a smash at 22.5 m/s] smash landed false at 0.0 m/s, broken false -> FAIL
[burrower breaks to a smash at 26.0 m/s] smash landed false at 0.0 m/s, broken false -> FAIL
[burrower breaks to a smash at 30.0 m/s] smash landed false at 0.0 m/s, broken false -> FAIL
[drill_crew breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
[drill_crew breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
[drill_crew breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
[kite_drone breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
[pit_jaw breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
[pit_jaw breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
[pit_jaw breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
[splitter_pod breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
[splitter_pod breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
[splitter_pod breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
[swarm_remnant breaks to a smash at 22.5 m/s] smash landed true at 22.5 m/s, broken false -> FAIL
[swarm_remnant breaks to a smash at 26.0 m/s] smash landed true at 26.0 m/s, broken false -> FAIL
[swarm_remnant breaks to a smash at 30.0 m/s] smash landed true at 30.0 m/s, broken false -> FAIL
```

**018348298e-enemy_mind_test**: the same 3 lines as cf34315ab0-enemy_mind_test.

**018348298e-enemy_prop_crew_test**
```
[the roof hits a ball on the floor under it] hit [false], hp 99999.0 to 99999.0 -> FAIL
enemy_prop_crew_test: FAIL (1 of 18 checks)
```

**018348298e-enemy_ground_contact_test**: none in the result file.

**018348298e-pack_telegraph_record_test**: the same 6 lines as cf34315ab0-pack_telegraph_record_test.

**018348298e-attack_facts_enemy_test**: the same 6 lines as cf34315ab0-attack_facts_enemy_test.

**018348298e-harpoon_break_test**: the same 16 lines as cf34315ab0-harpoon_break_test.

## Measurement lines of the runs without a pass or fail

```
own-stand: step4 | run_down | 0 m/s | hits [16] in 60 s | 16 cost health | closest [1.12, 1.2, 1.2, 1.2, 1.32, 1.32, 1.32, 1.32] | under 0.6 s: 0 | corner cutters at once 0
bare-stand: step4 | run_down | 0 m/s | hits [1] in 60 s | 1 cost health | closest [] | under 0.6 s: 0 | corner cutters at once 0
bare-roll: step4 | run_down | 10 m/s | hits [1, 1, 1] in 60 s | 3 cost health | closest [] | under 0.6 s: 0 | corner cutters at once 0
bare-pack: pack | lobber+chaser+chaser+chaser | open | sits | 40 attacks | 80.0 a minute | 39 hits | first after 0.1 s | longest quiet 1.5 s | alive 4
```
