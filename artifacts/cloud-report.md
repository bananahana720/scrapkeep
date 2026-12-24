import not clean (both trees: the second pass ended in SIGABRT; 4964/4964 and 4973/4973 import outputs exist)

# Long tests, part b ("mine" = scratch/measure-long-1224 at ffc5f728, "control" = accca08c)

No game file or test was changed. No picture, frame or sound was judged.

**The two bot tests' reds in result.txt are a machine problem.** Child games held about 1.35 GB each, four tests ran at once under a 14.3 GB limit, and the kernel killed them (exit 9). `child_runs.gd` assumes 750 MB a child. The kernel log no longer reaches back to the posture run; its exit 9 and its answer alone point to the same cause.

Run again one at a time (an extra beyond the job), with no new memory kill:

| test | mine | control |
|---|---|---|
| alpha_posture_bands | PASS 13 of 13 | FAIL 1 of 13: `every alpha fight broke its Warden`, reach completionist [31.8, -1.0] |
| bot_fairness | FAIL 2 of 102: `drain leaves F2`, `fast_tax leaves F1` | FAIL 2 of 102: `unplanted F2 is measured`, `fast_tax leaves F1` |

- `fast_tax leaves F1 within 0.15` fails on both trees (planted 0.694 mine, 0.718 control; unplanted 1.0).
- `crawling_ball` has no control answer: the copied test needs `YARD_TABLE`, which accca08c lacks.
- `side_step`, `fight_places`, `archetype_synergies_elevation`: green on both in the long run.
- Elevation is close to its 16 ms budget: one of six runs alone failed.
- `horde_stepper` did not load (needs GLIBC 2.43), so crowds ran on the slower script path.
- Not proven: whether the remaining reds repeat; each ran once alone.
- No pull request. Local paths below are shortened.

## Elevation alone, three times each
```
mine run 1: exit 0, script errors 0, elapsed=15.900 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: PASS (56 checks) (load at start 0.58)
control run 1: exit 1, script errors 0, elapsed=18.500 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: FAIL (1 of 56 checks) (load at start 0.86)
mine run 2: exit 0, script errors 0, elapsed=12.000 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: PASS (56 checks) (load at start 1.01)
control run 2: exit 0, script errors 0, elapsed=11.500 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: PASS (56 checks) (load at start 1.00)
mine run 3: exit 0, script errors 0, elapsed=13.100 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: PASS (56 checks) (load at start 1.00)
control run 3: exit 0, script errors 0, elapsed=11.600 ms/tick budget=16.0 ms, archetype_synergies_elevation_test: PASS (56 checks) (load at start 1.07)
```

## Bot tests one at a time
```
mine alpha_posture_bands alone: exit 0, script errors 0, 488 s, new memory kill no: alpha_posture_bands_test: PASS (13 checks)
control alpha_posture_bands alone: exit 1, script errors 0, 485 s, new memory kill no: alpha_posture_bands_test: FAIL (1 of 13 checks)
mine bot_fairness alone: exit 1, script errors 0, 1308 s, new memory kill no: bot_fairness_test: FAIL (2 of 102 checks)
control bot_fairness alone: exit 1, script errors 0, 1335 s, new memory kill no: bot_fairness_test: FAIL (2 of 102 checks)
```

## result.txt, whole
```
control RED alpha_posture_bands exit 1, script errors 0, 130 s: alpha_posture_bands_test: FAIL (12 of 13 checks)
control GREEN archetype_synergies_elevation exit 0, script errors 0, 39 s: archetype_synergies_elevation_test: PASS (56 checks)
control RED bot_fairness exit 1, script errors 0, 1329 s: bot_fairness_test: FAIL (47 of 102 checks)
control RED crawling_ball exit 1, script errors 1, 0 s: 
SCRIPT ERROR: Parse Error: Cannot find member "YARD_TABLE" in base "res://src/game.gd".
          at: GDScript::reload (res://tests/crawling_ball_test.gd:39)
ERROR: Failed to load script "res://tests/crawling_ball_test.gd" with error "Parse error".
   at: load (modules/gdscript/gdscript_resource_format.cpp:46)
control GREEN fight_places exit 0, script errors 0, 265 s: fight_places_test: PASS (15 checks)
control GREEN side_step exit 0, script errors 0, 1314 s: side_step_test: PASS (130 checks)
mine RED alpha_posture_bands exit 1, script errors 0, 156 s: alpha_posture_bands_test: FAIL (12 of 13 checks)
mine GREEN archetype_synergies_elevation exit 0, script errors 0, 42 s: archetype_synergies_elevation_test: PASS (56 checks)
mine RED bot_fairness exit 1, script errors 0, 1296 s: bot_fairness_test: FAIL (48 of 102 checks)
mine GREEN crawling_ball exit 0, script errors 0, 441 s: crawling_ball_test: PASS (15 checks)
mine GREEN fight_places exit 0, script errors 0, 258 s: fight_places_test: PASS (15 checks)
mine GREEN side_step exit 0, script errors 0, 1601 s: side_step_test: PASS (175 checks)
copied to the control: crawling_ball
== alpha_posture_bands: < only mine, > only control, same 12
== bot_fairness: < only mine, > only control, same 18
< [F1 planted reads below unplanted] planted 0.366, unplanted -1.0 -> FAIL
< [F1's pooled share reads below unplanted] planted 0.47, unplanted -1.0 -> FAIL
> [F1 drops below the line with the drain planted] share <null> -> FAIL
> [F1 planted reads below unplanted] planted <null>, unplanted 1.0 -> FAIL
< [F3 planted reads below unplanted] planted 0.0, unplanted -1.0 -> FAIL
> [F3 drops below the line with the ringless spawn] first_hit {  } -> FAIL
> [F3 planted reads below unplanted] planted -1.0, unplanted 31.31 -> FAIL
< [drain leaves F3 within 0.5 s] planted 12.84, unplanted -1.0 -> FAIL
> [drain leaves F3 within 0.5 s] planted -1.0, unplanted 31.31 -> FAIL
< [drain seed 40301 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/drain-40301/bots.ndjson -> FAIL
> [drain seed 40301 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/drain-40301/bots.ndjson -> FAIL
> [drain seed 40302 child ran] exit 9, timeout false -> FAIL
> [drain seed 40302 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/drain-40302/bots.ndjson -> FAIL
< [drain seed 40303 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/drain-40303/bots.ndjson -> FAIL
> [drain seed 40303 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/drain-40303/bots.ndjson -> FAIL
< [drain seed 40304 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/drain-40304/bots.ndjson -> FAIL
< [fast_tax leaves F1 within 0.15] planted <null>, unplanted -1.0 -> FAIL
< [fast_tax leaves F3 within 0.5 s] planted -1.0, unplanted -1.0 -> FAIL
> [drain seed 40304 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/drain-40304/bots.ndjson -> FAIL
> [fast_tax leaves F1 within 0.15] planted <null>, unplanted 1.0 -> FAIL
> [fast_tax leaves F3 within 0.5 s] planted -1.0, unplanted 31.31 -> FAIL
< [fast_tax seed 40301 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/fast_tax-40301/bots.ndjson -> FAIL
> [fast_tax seed 40301 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/fast_tax-40301/bots.ndjson -> FAIL
< [fast_tax seed 40302 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/fast_tax-40302/bots.ndjson -> FAIL
> [fast_tax seed 40302 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/fast_tax-40302/bots.ndjson -> FAIL
< [fast_tax seed 40303 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/fast_tax-40303/bots.ndjson -> FAIL
> [fast_tax seed 40303 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/fast_tax-40303/bots.ndjson -> FAIL
< [fast_tax seed 40304 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/fast_tax-40304/bots.ndjson -> FAIL
> [fast_tax seed 40304 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/fast_tax-40304/bots.ndjson -> FAIL
< [plain seed 40301 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/plain-40301/bots.ndjson -> FAIL
> [plain seed 40301 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/plain-40301/bots.ndjson -> FAIL
< [plain seed 40302 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/plain-40302/bots.ndjson -> FAIL
< [plain seed 40303 child ran] exit 9, timeout false -> FAIL
< [plain seed 40303 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/plain-40303/bots.ndjson -> FAIL
> [plain seed 40302 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/plain-40302/bots.ndjson -> FAIL
< [plain seed 40304 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/plain-40304/bots.ndjson -> FAIL
< [ringless leaves F1 within 0.15] planted 0.981, unplanted -1.0 -> FAIL
> [plain seed 40304 record carries fairness] 0 rows in <run>:control-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28176/plain-40304/bots.ndjson -> FAIL
> [ringless leaves F1 within 0.15] planted <null>, unplanted 1.0 -> FAIL
< [ringless seed 40301 record carries fairness] 0 rows in <run>:mine-bot_fairness/godot/app_userdata/core-loop/bot-fairness-28177/ringless-40301/bots.ndjson -> FAIL
```
