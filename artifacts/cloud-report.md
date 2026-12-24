# Trestle test: this commit against the parent's source

Commit 1351a23c6eaa. Test: tests/park_trestle_under_rescue_test.gd. Its first five lines name no --fixed-fps, so none was used. Own XDG_DATA_HOME per run, 30 minute limit.

Set-up: the import's editor step ends in SIGABRT on this machine (import-stamp tried twice: "the second import was not clean", no stamp; one direct pass: exit 134). All 4973 imported files are present; the tests ran on them. The horde_stepper native library did not load (GLIBC_2.43 missing), in every run.

## 1. This commit

### now 1: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

### now 2: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

## 2. Parent's source (accca08cc2be)

git diff --name-status accca08cc2 HEAD -- sketches/core-loop/src: M src/world/safe_ground.gd, M src/world/terrain.gd; no new files. Both were set to the parent state; the test started and ran; HEAD restored afterwards (git status on src clean).

### old 1: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

### old 2: exit 1, FAIL
```
[a ball under the standing trough stays on the floor] highest 5.3, floor 4.1 -> PASS
[a ball under the standing trough is never teleported] largest one-tick move 0.0 m -> PASS
[the ride starts at the mouth]  -> PASS
[a ball beside the spans as they fall stays on the floor] highest 4.4, floor 3.2 -> PASS
[a ball beside the spans as they fall is never teleported] largest one-tick move 0.0 m -> PASS
[the ride was lost at once, and every span still came down] [1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0] -> FAIL
[a ball under the floor is still rescued] ball (-456.8055, 110.7904, -645.7572), floor there 109.0 -> PASS
park_trestle_under_rescue_test: FAIL (1 of 7 checks)
```

## Failing spans

The one red check is "the ride was lost at once, and every span still came down", in all four runs: spans 0 and 1 came down, spans 2 to 10 still stand (9 of 11).

The test prints neither places nor where the ball ended. These come from one extra run per state of a copy of the test with print lines added (not committed). Its PASS/FAIL lines matched the runs above; its output was the same in both states.

Ball at the end of the 48 s fall: (-108.9, 3.3, 87.9). Water front: 1529.8 m along the trough.

| standing span | along trough, m | middle (x, y, z) |
|---|---|---|
| 2 | 384.7–477.0 | (-113.9356, 41.01974, 30.58345) |
| 3 | 477.0–569.3 | (-40.42131, 37.87814, 82.20207) |
| 4 | 569.3–661.7 | (-33.80509, 31.67272, 171.1049) |
| 5 | 661.7–754.0 | (48.65443, 24.64795, 209.7525) |
| 6 | 754.0–780.0 | (67.37329, 20.63622, 262.2245) |
| 7 | 780.0–794.0 | (64.76368, 17.42528, 281.4984) |
| 8 | 794.0–872.5 | (64.62276, 12.24743, 326.5125) |
| 9 | 872.5–950.9 | (128.2512, 9.28185, 366.202) |
| 10 | 950.9–1029.4 | (186.6824, 6.038432, 412.8619) |

## Table

| span | now 1 | now 2 | old 1 | old 2 |
|---|---|---|---|---|
| 0 | down | down | down | down |
| 1 | down | down | down | down |
| 2 | stands | stands | stands | stands |
| 3 | stands | stands | stands | stands |
| 4 | stands | stands | stands | stands |
| 5 | stands | stands | stands | stands |
| 6 | stands | stands | stands | stands |
| 7 | stands | stands | stands | stands |
| 8 | stands | stands | stands | stands |
| 9 | stands | stands | stands | stands |
| 10 | stands | stands | stands | stands |
