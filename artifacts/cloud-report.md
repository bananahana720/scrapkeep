# Tube tests, commit 46f2228f3a7ed7a4e27b3e546d25f1b4849ebfb9

Each run: `--headless --audio-driver Dummy --fixed-fps 90`, own XDG_DATA_HOME, at most three side by side, limit 30 minutes. One import. No code or test changed.

Import: `node scripts/import-stamp.mjs import` ended with "the second import was not clean (exit SIGABRT); no stamp written". One more direct `--editor --import`, run to read the output, also aborted (exit 134), after the file scan, at editor layout loading. All 4964 files named by the .import files exist. The tests were run on that import.

## caisson_hit_test, run 1

Exit code 1 (18:25:57 to 18:51:36 UTC)

```
caisson_hit_test: FAIL (2 of 123 checks)
[mouth 1, 60 Hz: after a landing that hits nothing W never pushes back or sideways] 75 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 50 degrees off the travel, swung 0 from the landing -> FAIL
no SCRIPT ERROR line
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 32 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 75 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 32 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 50 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 23 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 32 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 164 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## tube_mouth_test, run 1

Exit code 1 (18:25:57 to 18:27:22 UTC)

```
tube_mouth_test: FAIL (1 of 11 checks)
[at 90 a second a ball from anywhere in front comes in] [{ "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.9799976348877, "where": (48.0, -80.0, -290.0) }] -> FAIL
no SCRIPT ERROR line
```

Balls that did not get in (or were stopped): in the FAIL lines above, with x, start speed, slowest speed and place.

## water_tube_test, run 1

Exit code 0 (18:25:57 to 18:26:47 UTC)

```
water_tube_test: PASS (38 checks)
no FAIL line
no SCRIPT ERROR line
```

## caisson_hit_test, run 2

Exit code 1 (18:26:47 to 18:51:55 UTC)

```
caisson_hit_test: FAIL (3 of 123 checks)
[mouth 1, 60 Hz: after a landing that hits nothing W never pushes back or sideways] 83 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 73 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 50 degrees off the travel, swung 0 from the landing -> FAIL
no SCRIPT ERROR line
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 10 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 83 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 12 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 73 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 30 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 50 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 180 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## tube_mouth_test, run 2

Exit code 1 (18:27:22 to 18:28:59 UTC)

```
tube_mouth_test: FAIL (1 of 11 checks)
[at 90 a second a ball from anywhere in front comes in] [{ "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.9799976348877, "where": (48.0, -80.0, -290.0) }] -> FAIL
no SCRIPT ERROR line
```

Balls that did not get in (or were stopped): in the FAIL lines above, with x, start speed, slowest speed and place.

## water_tube_test, run 2

Exit code 0 (18:28:59 to 18:30:00 UTC)

```
water_tube_test: PASS (38 checks)
no FAIL line
no SCRIPT ERROR line
```

## caisson_hit_test, run 3

Exit code 1 (18:30:00 to 18:56:14 UTC)

```
caisson_hit_test: FAIL (3 of 123 checks)
[mouth 1, 60 Hz: after a landing that hits nothing W never pushes back or sideways] 78 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 47 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 2, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 66 degrees off the travel, swung 0 from the landing -> FAIL
no SCRIPT ERROR line
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 33 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 78 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 3 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 6 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 47 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 7 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 66 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 166 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## caisson_hit_test, run 4

Exit code 1 (18:51:36 to 19:16:17 UTC)

```
caisson_hit_test: FAIL (3 of 123 checks)
[mouth 1, 60 Hz: after a landing that hits nothing W never pushes back or sideways] 79 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 47 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 166 degrees off the travel, swung 0 from the landing -> FAIL
no SCRIPT ERROR line
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 33 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 79 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 12 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 47 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 7 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 166 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 162 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

Note: 8 of 8 logs say a native library could not be opened (slower script path).

## Table (8 of 8 runs finished)

| check | runs red / runs made |
|---|---|
| caisson_hit_test, whole run (exit not 0 or SCRIPT ERROR) | 4 / 4 |
| caisson_hit_test: mouth 1, 120 Hz: after a landing that hits nothing W never pushes back or sideways | 2 / 4 |
| caisson_hit_test: mouth 1, 60 Hz: after a landing that hits nothing W never pushes back or sideways | 4 / 4 |
| caisson_hit_test: mouth 1, 90 Hz: after a landing that hits nothing W never pushes back or sideways | 4 / 4 |
| caisson_hit_test: mouth 2, 120 Hz: after a landing that hits nothing W never pushes back or sideways | 1 / 4 |
| tube_mouth_test, whole run (exit not 0 or SCRIPT ERROR) | 2 / 2 |
| tube_mouth_test: at 90 a second a ball from anywhere in front comes in | 2 / 2 |
| water_tube_test, whole run (exit not 0 or SCRIPT ERROR) | 0 / 2 |

A check not named in the table was red in no finished run.
