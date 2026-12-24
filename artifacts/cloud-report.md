# Tube tests, how often red

Commit under test: accca08cc2be6d291ac7defe0474e8c4c7a13ea2. No game code and no test changed.
Godot 4.7.2 headless, --audio-driver Dummy, --fixed-fps 90, own XDG_DATA_HOME per run, at most 3 side by side on 4 cores. 8 of 8 runs ended; written 19:24 UTC.
The caisson_hit_test header says `solo`; here it ran beside other tests, as the job allows.
Import: the second import pass exited with SIGABRT and wrote no stamp; all 4973 .import files with outputs have them on disk. Imported once.
Runs with a 'horde_stepper' library message: 8.
Red = exit code not 0, or a SCRIPT ERROR line.
In the tube_mouth ball lines: x is the start lane, speed the start speed, slowest the lowest speed reached (m/s), where the place of that lowest speed (not the end place; the test keeps no other).

## water_tube_test, run 1

Exit code 0. 18:26:53 to 18:27:43 UTC, 50 s. green.

```
Verdict: water_tube_test: PASS (38 checks)
FAIL lines (0):
SCRIPT ERROR lines (0):
```

## tube_mouth_test, run 1

Exit code 1. 18:26:53 to 18:28:20 UTC, 87 s. RED.

```
Verdict: tube_mouth_test: FAIL (1 of 11 checks)
FAIL lines (1):
[at 90 a second a ball from anywhere in front comes in] [{ "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.99471855163574, "where": (48.0, -80.0, -290.0) }] -> FAIL
SCRIPT ERROR lines (0):
Balls that did not get in, outside the plants (1):
at 90 a second a ball from anywhere in front comes in: { "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.99471855163574, "where": (48.0, -80.0, -290.0) }
```

## tube_mouth_test, run 2

Exit code 1. 18:28:20 to 18:29:43 UTC, 83 s. RED.

```
Verdict: tube_mouth_test: FAIL (1 of 11 checks)
FAIL lines (1):
[at 90 a second a ball from anywhere in front comes in] [{ "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.99471855163574, "where": (48.0, -80.0, -290.0) }] -> FAIL
SCRIPT ERROR lines (0):
Balls that did not get in, outside the plants (1):
at 90 a second a ball from anywhere in front comes in: { "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.99471855163574, "where": (48.0, -80.0, -290.0) }
```

## water_tube_test, run 2

Exit code 0. 18:29:43 to 18:30:27 UTC, 44 s. green.

```
Verdict: water_tube_test: PASS (38 checks)
FAIL lines (0):
SCRIPT ERROR lines (0):
```

## caisson_hit_test, run 1

Exit code 1. 18:26:53 to 18:54:49 UTC, 1676 s. RED.

```
Verdict: caisson_hit_test: FAIL (2 of 112 checks)
FAIL lines (2):
[mouth 2, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 61 degrees off the travel, swung 0 from the landing -> FAIL
[plant: today's keys turn it red] 9 of 9 still hit -> FAIL
SCRIPT ERROR lines (0):
LANDING lines (10):
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 13 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 33 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 3 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 61 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 26 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 20 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 175 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## caisson_hit_test, run 2

Exit code 1. 18:27:43 to 18:56:00 UTC, 1697 s. RED.

```
Verdict: caisson_hit_test: FAIL (1 of 111 checks)
FAIL lines (1):
[steered away it misses: S held hits none] got 4, want 0 -> FAIL
SCRIPT ERROR lines (0):
LANDING lines (10):
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 2 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 3 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 9 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 31 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 20 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 6 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 5 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 3 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 164 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## caisson_hit_test, run 3

Exit code 1. 18:30:27 to 18:58:47 UTC, 1700 s. RED.

```
Verdict: caisson_hit_test: FAIL (3 of 111 checks)
FAIL lines (3):
[steered away it misses: S held hits none] got 1, want 0 -> FAIL
[mouth 2, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 175 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 0, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 56 degrees off the travel, swung 0 from the landing -> FAIL
SCRIPT ERROR lines (0):
LANDING lines (10):
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 6 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 19 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 16 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 34 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 18 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 175 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 56 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 5 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 2 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 168 degrees, push swung 0 in the air and 0 from the landing, view turned 0
```

## caisson_hit_test, run 4

Exit code 124 (30 minute limit). 18:54:49 to 19:24:49 UTC, 1800 s. RED.

```
Verdict: (no verdict line)
FAIL lines (2):
[mouth 2, 90 Hz: after a landing that hits nothing W never pushes back or sideways] 92 degrees off the travel, swung 0 from the landing -> FAIL
[mouth 1, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 85 degrees off the travel, swung 0 from the landing -> FAIL
SCRIPT ERROR lines (0):
LANDING lines (10):
LANDING mouth 0 at 60 Hz: landed true, push against travel at most 1 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 60 Hz: landed true, push against travel at most 21 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 60 Hz: landed true, push against travel at most 21 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 3 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 90 Hz: landed true, push against travel at most 5 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 90 Hz: landed true, push against travel at most 92 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 85 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 0 degrees, push swung 0 in the air and 0 from the landing, view turned 0
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 171 degrees, push swung 0 in the air and 0 from the landing, view turned 0
Last 15 lines of output:
LANDING mouth 0 at 120 Hz: landed true, push against travel at most 4 degrees, push swung 0 in the air and 0 from the landing, view turned 0
[mouth 0, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 4 degrees off the travel, swung 0 from the landing -> PASS
LANDING mouth 1 at 120 Hz: landed true, push against travel at most 85 degrees, push swung 0 in the air and 0 from the landing, view turned 0
[mouth 1, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 85 degrees off the travel, swung 0 from the landing -> FAIL
LANDING mouth 2 at 120 Hz: landed true, push against travel at most 0 degrees, push swung 0 in the air and 0 from the landing, view turned 0
[mouth 2, 120 Hz: after a landing that hits nothing W never pushes back or sideways] 0 degrees off the travel, swung 0 from the landing -> PASS
LANDING mouth 0 at 90 Hz: landed true, push against travel at most 171 degrees, push swung 0 in the air and 0 from the landing, view turned 0
[plant: today's keys push against the travel] 171 degrees -> PASS
HIT mouth 0, W held, 14 m/s in at 90 Hz: out after 7.1 s at 37.5 m/s, closest 6.6 m, hit
[silent] near_miss air
HIT mouth 0, W held, 20 m/s in at 90 Hz: out after 6.1 s at 42.5 m/s, closest 6.5 m, hit
[silent] near_miss air
HIT mouth 0, W held, 28 m/s in at 90 Hz: out after 6.1 s at 40.3 m/s, closest 6.8 m, hit
[silent] warden_dry fight
[silent] near_miss screen
```

## Table

| check | red | runs made | planned |
|---|---|---|---|
| caisson_hit_test | 4 | 4 | 4 |
| tube_mouth_test | 2 | 2 | 2 |
| water_tube_test | 0 | 2 | 2 |

caisson_hit_test run 4 was stopped at the 30 minute limit (exit 124, no verdict line). It is counted red for the 2 FAIL lines it had printed by then; 75 of the 81 HIT rides the other runs print were done.
