Import not clean: the second pass crashed (SIGABRT), 4,939 files are there.

**Change.** No works truck stands, drives or strikes inside a landmark's boss fight. Commit de51e6076.

`reach_m` feeds the beacon ring, the boss's reach, the scrap trail and prop placing. It is too small alone: the boss measures it from where he stands. The picker now takes the widest of `reach_m` (from beacon and every boss post), dock and gates, at least 28 m, plus 13 m for round and blow.

Seeds of 1,000 with a truck in the fight before; now 0 everywhere:

| Park | reach_m | ground used | before |
|---|---|---|---|
| crown | 120 | 165 | 613 |
| islands | 120 | 139 | 489 |
| dam | 30 | 108 | 139 |
| sinkhole | 45 | 83 | 84 |
| track | 60 | 115 | 65 |
| pit | 42 | 75 | 47 |
| test | 30 | 108 | 42 |
| kilns | 30 | 72 | 28 |
| flume | 30 | 71 | 19 |

Every park keeps 2 to 3 trucks.

**Tests**
- neutral_works_fight_clear (new, 200 seeds, 9 parks): PASS, 67 checks. Old code: FAIL, 14 of 67.
- neutral_works_experience: PASS, 22, before and after
- tom2_neutral_world_life: PASS, 33, before and after
- living_map_director_elevation: PASS, 113, before and after
- sketch:lint, check:docs, sketch:load: pass
- Red with and without this change: stage_entry_stall_guard, 1 of 52 (`stage2 parity: set_dressing_batches`, one extra BrokenRock); world_momentum, 1 of 664 (`every place that pushes the ball is driven here`).

**Time per pick**, median: about 9 to 15 µs; islands 49 to 62, crown 78 to 106.

**Open**
- Boss code goes wider than the row in two parks. Islands: rope feet at 161, 174 and 302 m. Pit: engages to 80 m. Trucks can still stand there; closing it needs a wider row value.
- Nobody has looked at it on a screen.
