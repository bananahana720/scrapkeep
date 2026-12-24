# Tube tests, commit 46f2228f3a7ed7a4e27b3e546d25f1b4849ebfb9

Each run: `--headless --audio-driver Dummy --fixed-fps 90`, own XDG_DATA_HOME, at most three side by side, limit 30 minutes. One import. No code or test changed.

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

Note: 4 of 4 logs say a native library could not be opened (slower script path).

## Table (4 of 8 runs finished)

| check | runs red / runs made |
|---|---|
| caisson_hit_test, whole run (exit not 0 or SCRIPT ERROR) | 0 / 0 |
| tube_mouth_test, whole run (exit not 0 or SCRIPT ERROR) | 2 / 2 |
| tube_mouth_test: at 90 a second a ball from anywhere in front comes in | 2 / 2 |
| water_tube_test, whole run (exit not 0 or SCRIPT ERROR) | 0 / 2 |

A check not named in the table was red in no finished run.

Not finished yet: caisson_hit_test run 1, caisson_hit_test run 2, caisson_hit_test run 3, caisson_hit_test run 4.
