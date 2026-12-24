import not clean (second pass SIGABRT, 4964 imported files, not repeated, no stamp)

# Low tube proof 2

Commit under test: 8214b3b0 (origin/t3/tube-skirt).
The native library horde_stepper did not load here (needs GLIBC_2.43); the script path ran.
tube_skirt_test prints at most 12 HELD lines per tube; the count in its UNDER line is the total.

PASS lines longer than 300 characters are cut in the middle; FAIL lines are whole.

| run | exit | result |
| --- | --- | --- |
| ring_tube_3 | 1 | not as expected |
| ring_tube_1 | 0 | as expected |
| ring_tube_2 | 1 | not as expected |
| water_tube | 1 | not as expected |
| tube_find | 0 | as expected |
| tube_lens | - | not finished |
| tube_mouth | - | not finished |
| caisson_ride | - | not finished |
| park_sinkhole_hole_walls | - | not finished |
| red_ring_tube_3 | - | not finished |
| red_ring_tube_1 | - | not finished |

## ring_tube_3

1. must be green. Exit 1, 1 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

```
ROOM ring_tube_3: 0 places under a bank or low pipe where a ball fits []
[ring_tube_3: no room for a ball under its bank or low pipe] 0, [] -> PASS
ROADS 1499 places tried, 0 shut by the fill []
[no road runs into the fill] [] -> PASS
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 8 still under
HELD ring_tube_3 s -5 side -1 at 0 m/s, hands, ends (-34.9, -98.6, 301.5)
HELD ring_tube_3 s -5 side -1 at 0 m/s, keys, ends (-32.8, -97.7, 302.3)
HELD ring_tube_3 s -5 side +1 at 0 m/s, hands, ends (-47.9, -98.7, 313.5)
HELD ring_tube_3 s -5 side +1 at 0 m/s, keys, ends (-46.7, -97.7, 315.4)
HELD ring_tube_3 s -3 side -1 at 0 m/s, hands, ends (-34.9, -98.6, 301.5)
HELD ring_tube_3 s -3 side -1 at 0 m/s, keys, ends (-32.8, -97.7, 302.3)
HELD ring_tube_3 s -3 side +1 at 0 m/s, hands, ends (-47.9, -98.7, 313.5)
HELD ring_tube_3 s -3 side +1 at 0 m/s, keys, ends (-46.1, -97.7, 314.9)
[ring_tube_3: balls were tried] 510 -> PASS
[ring_tube_3: no ball stays under the tube] 8 of 510, ["s -5 side -1 at 0 m/s, hands, ends (-34.9, -98.6, 301.5)", "s -5 side -1 at 0 m/s, keys, ends (-32.8, -97.7, 302.3)", "s -5 side +1 at 0 m/s, hands, ends (-47.9, -98.7, 313.5)", "s -5 side +1 at 0 m/s, keys, ends (-46.7, -97.7, 315.4)"] -> FAIL
ROLLED (-45.0, 318.0): 1 balls reached it, 0 caught
[no ball that rolls to (-45.0, 318.0) is caught] (1, 0) -> PASS
PLACE (-45.0, 318.0): no room for a ball there, rock or bore fills it
ROLLED (-43.0, 318.0): 1 balls reached it, 0 caught
[no ball that rolls to (-43.0, 318.0) is caught] (1, 0) -> PASS
PLACE (-43.0, 318.0): no room for a ball there, rock or bore fills it
ROLLED (-43.0, 320.0): 3 balls reached it, 0 caught
[no ball that rolls to (-43.0, 320.0) is caught] (3, 0) -> PASS
[the place (-43.0, 320.0) is not a closed room a ball fits in] (-43.0, -96.8, 320.0) -> PASS
PLACE (-43.0, 320.0): 8 of 8 pushed balls got away, set 2.2 m over the ground
[the place (-43.0, 320.0) lets a ball out] 8 of 8 -> PASS
ROLLED (-41.0, 320.0): 4 balls reached it, 0 caught
[no ball that rolls to (-41.0, 320.0) is caught] (4, 0) -> PASS
PLACE (-41.0, 320.0): no room for a ball there, rock or bore fills it
ROLLED (-46.0, 304.0): 0 balls reached it, 0 caught
[no ball that rolls to (-46.0, 304.0) is caught] (0, 0) -> PASS
PLACE (-46.0, 304.0): no room for a ball there, rock or bore fills it
ROLLED (-37.0, 328.0): 5 balls reached it, 0 caught
[no ball that rolls to (-37.0, 328.0) is caught] (5, 0) -> PASS
[the place (-37.0, 328.0) is not a closed room a ball fits in] (-37.0, -96.7, 328.0) -> PASS
PLACE (-37.0, 328.0): 8 of 8 pushed balls got away, set 2.3 m over the ground
[the place (-37.0, 328.0) lets a ball out] 8 of 8 -> PASS
ROLLED (-44.9, 367.4): 16 balls reached it, 0 caught
[no ball that rolls to (-44.9, 367.4) is caught] (16, 0) -> PASS
[the place (-44.9, 367.4) is not a closed room a ball fits in] (-44.9, -98.9, 367.4) -> PASS
PLACE (-44.9, 367.4): 8 of 8 pushed balls got away, set 0.1 m over the ground
[the place (-44.9, 367.4) lets a ball out] 8 of 8 -> PASS
ROLLED (-36.61, 366.39): 12 balls reached it, 0 caught
[no ball that rolls to (-36.61, 366.39) is caught] (12, 0) -> PASS
[the place (-36.61, 366.39) is not a closed room a ball fits in] (-36.6, -99.0, 366.4) -> PASS
PLACE (-36.61, 366.39): 8 of 8 pushed balls got away, set 0.1 m over the ground
[the place (-36.61, 366.39) lets a ball out] 8 of 8 -> PASS
ROLLED (-39.0, 344.0): 12 balls reached it, 0 caught
[no ball that rolls to (-39.0, 344.0) is caught] (12, 0) -> PASS
[the place (-39.0, 344.0) is not a closed room a ball fits in] (-39.0, -99.1, 344.0) -> PASS
PLACE (-39.0, 344.0): 8 of 8 pushed balls got away, set 0.1 m over the ground
[the place (-39.0, 344.0) lets a ball out] 8 of 8 -> PASS
ROLLED (-39.0, 346.0): 11 balls reached it, 0 caught
[no ball that rolls to (-39.0, 346.0) is caught] (11, 0) -> PASS
[the place (-39.0, 346.0) is not a closed room a ball fits in] (-39.0, -99.1, 346.0) -> PASS
PLACE (-39.0, 346.0): 8 of 8 pushed balls got away, set 0.0 m over the ground
[the place (-39.0, 346.0) lets a ball out] 8 of 8 -> PASS
ROLLED (-39.0, 348.0): 11 balls reached it, 0 caught
[no ball that rolls to (-39.0, 348.0) is caught] (11, 0) -> PASS
[the place (-39.0, 348.0) is not a closed room a ball fits in] (-39.0, -99.1, 348.0) -> PASS
PLACE (-39.0, 348.0): 8 of 8 pushed balls got away, set 0.1 m over the ground
[the place (-39.0, 348.0) lets a ball out] 8 of 8 -> PASS
tube_skirt_test: FAIL (1 of 30 checks)
```

## ring_tube_1

1. must be green. Exit 0, 0 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
ROOM ring_tube_1: 0 places under a bank or low pipe where a ball fits []
[ring_tube_1: no room for a ball under its bank or low pipe] 0, [] -> PASS
ROADS 1499 places tried, 0 shut by the fill []
[no road runs into the fill] [] -> PASS
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 0 still under
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 0 of 712, [] -> PASS
tube_skirt_test: PASS (5 checks)
```

## ring_tube_2

1. must be green. Exit 1, 1 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

```
ROOM ring_tube_2: 0 places under a bank or low pipe where a ball fits []
[ring_tube_2: no room for a ball under its bank or low pipe] 0, [] -> PASS
ROADS 1499 places tried, 0 shut by the fill []
[no road runs into the fill] [] -> PASS
[ring_tube_2: nothing solid in the bore] [] -> PASS
UNDER ring_tube_2: 600 balls, 0 with no room, 9 still under
HELD ring_tube_2 s -6 side +1 at 0 m/s, hands, ends (36.8, -98.1, 307.4)
HELD ring_tube_2 s -6 side +1 at 0 m/s, keys, ends (37.0, -97.3, 307.4)
HELD ring_tube_2 s -4 side -1 at 0 m/s, hands, ends (53.8, -98.2, 326.4)
HELD ring_tube_2 s -4 side -1 at 0 m/s, keys, ends (53.7, -97.3, 326.2)
HELD ring_tube_2 s -4 side +1 at 0 m/s, hands, ends (37.8, -98.4, 306.4)
HELD ring_tube_2 s -4 side +1 at 0 m/s, keys, ends (39.0, -96.9, 306.5)
HELD ring_tube_2 s -2 side -1 at 0 m/s, keys, ends (53.3, -97.1, 326.3)
HELD ring_tube_2 s -2 side +1 at 0 m/s, hands, ends (41.1, -97.7, 306.3)
HELD ring_tube_2 s -2 side +1 at 0 m/s, keys, ends (37.8, -96.9, 306.8)
[ring_tube_2: balls were tried] 600 -> PASS
[ring_tube_2: no ball stays under the tube] 9 of 600, ["s -6 side +1 at 0 m/s, hands, ends (36.8, -98.1, 307.4)", "s -6 side +1 at 0 m/s, keys, ends (37.0, -97.3, 307.4)", "s -4 side -1 at 0 m/s, hands, ends (53.8, -98.2, 326.4)", "s -4 side -1 at 0 m/s, keys, ends (53.7, -97.3, 326.2)"] -> FAIL
tube_skirt_test: FAIL (1 of 5 checks)
```

## water_tube

2. must be green. Exit 1, 2 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

```
[the park's builder makes the tube] got 2, want 4 -> FAIL
[one frame never makes more than one piece of it] 12 pieces, 1 at once -> PASS
[and it is the park's row]  -> PASS
[the tube has the lens]  -> PASS
[the first retry picture uses the rock camera]  -> PASS
[the same tube can take the lens again]  -> PASS
[things are set down on the rock at -20 m] -60.4 over -64.4 -> PASS
[a thing inside finds the floor under it at -20 m] -84.300003088754 -> PASS
[things are set down on the rock at 20 m] -67.1 over -68.3 -> PASS
[a thing inside finds the floor under it at 20 m] -84.3000030517578 -> PASS
[things are set down on the rock at 77 m] -67.1 over -68.3 -> PASS
[a thing inside finds the floor under it at 77 m] -84.3000030517578 -> PASS
[things are set down on the rock at 120 m] -67.1 over -68.3 -> PASS
[a thing inside finds the floor under it at 120 m] -84.3000030517578 -> PASS
[open ground beside the hill is untouched] got -86.363639831543, want -86.363639831543 within 0.01 -> PASS
[the lens stays in the bore wherever the ball is]  -> PASS
[plant: a lens nobody holds leaves the bore] 369 -> PASS
[plant: a ball beside the bore counts as a leak]  -> PASS
[a boosted ball passes fewer than three rings of lamps a second]  -> PASS
[the lamps come on ahead of the ball]  -> PASS
[60 Hz: every plain roll goes over the ceiling and out] ["out over 6.6 s 48 m/s", "out over 6.8 s 44 m/s", "out over 7.2 s 37 m/s"] -> PASS
[60 Hz: no ball gets through the wall] ["out over 6.6 s 48 m/s", "out over 6.8 s 44 m/s", "out over 7.2 s 37 m/s"] -> PASS
[90 Hz: every plain roll goes over the ceiling and out] ["out over 6.7 s 45 m/s", "out over 6.6 s 49 m/s", "out over 7.0 s 50 m/s"] -> PASS
[90 Hz: no ball gets through the wall] ["out over 6.7 s 45 m/s", "out over 6.6 s 49 m/s", "out over 7.0 s 50 m/s"] -> PASS
[120 Hz: every plain roll goes over the ceiling and out] ["out over 6.6 s 47 m/s", "out over 6.5 s 55 m/s", "out over 7.0 s 51 m/s"] -> PASS
[120 Hz: no ball gets through the wall] ["out over 6.6 s 47 m/s", "out over 6.5 s 55 m/s", "out over 7.0 s 51 m/s"] -> PASS
[a resting ball is carried out hands off] ["out over 10.0 s 27 m/s", "out over 7.9 s 30 m/s", "out 5.2 s 32 m/s", "out 3.3 s 19 m/s", "out 1.7 s 17 m/s"] -> PASS
[full motion: a quarter of the ball at most is ever out of sight] [{ "most": 0.0, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.23, "some_s": 0.11 }, { "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.06 }, { "most": 0.19, "some_s": 0.1 }] -> PASS
[full motion: and more than a little of it only for a moment] [{ "most": 0.0, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.23, "some_s": 0.11 }, { "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.06 }, { "most": 0.19, "some_s": 0.1 }] -> PASS
[full motion: looking steeply down, half the ball or more is seen] [{ "most": 0.19, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.13 }, { "most": 0.35, "some_s": 0.17 }, { "most": 0.27, "some_s": 0.07 }, { "most": 0.31, "some_s": 0.11 }, { "most": 0.31, "some_s": 0.12 }] -> PASS
[reduced motion: a quarter of the ball at most is ever out of sight] [{ "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.12 }, { "most": 0.12, "some_s": 0.02 }, { "most": 0.15, "some_s": 0.06 }, { "most": 0.23, "some_s": 0.09 }] -> FAIL
[reduced motion: and more than a little of it only for a moment] [{ "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.12 }, { "most": 0.12, "some_s": 0.02 }, { "most": 0.15, "some_s": 0.06 }, { "most": 0.23, "some_s": 0.09 }] -> PASS
[reduced motion: looking steeply down, half the ball or more is seen] [{ "most": 0.27, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.14 }, { "most": 0.35, "some_s": 0.17 }, { "most": 0.27, "some_s": 0.09 }, { "most": 0.31, "some_s": 0.1 }, { "most": 0.31, "some_s": 0.13 }] -> PASS
[plant: a lens that never slides loses the ball] [{ "most": 1.0, "some_s": 0.36 }, { "most": 1.0, "some_s": 0.33 }, { "most": 1.0, "some_s": 0.39 }, { "most": 1.0, "some_s": 0.33 }, { "most": 1.0, "some_s": 0.28 }, { "most": 1.0, "some_s": 0.33 }] -> PASS
[plant: a lens that slides without minding the wall hides the ball] [{ "most": 0.65, "some_s": 1.19 }, { "most": 0.81, "some_s": 0.47 }, { "most": 1.0, "some_s": 1.01 }, { "most": 0.58, "some_s": 0.48 }, { "most": 0.81, "some_s": 0.29 }, { "most": 1.0, "some_s": 0.98 }] -> PASS
[a 60 degree bend carries a roll over the ceiling and out] ["out over 6.4 s 50 m/s", "out over 5.6 s 47 m/s", "out over 6.4 s 43 m/s"] -> PASS
[plant: still water leaves a resting ball inside] ["in 5.0 s 0 m/s", "in 5.0 s 0 m/s"] -> PASS
[plant: slow water never reaches the ceiling] ["in 8.0 s 13 m/s", "in 8.0 s 9 m/s", "in 8.0 s 14 m/s"] -> PASS
water_tube_test: FAIL (2 of 38 checks)
```

## tube_find

2. must be green. Exit 0, 0 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
[a ball that only rolls through never sees it] ["seen 0.000 s (0.00 drawn, 1.86 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 22", "seen 0.000 s (0.00 drawn, 1.2 ... -> PASS
[and never takes it] ["seen 0.000 s (0.00 drawn, 1.86 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 22", "seen 0.000 s (0.00 drawn, 1.23 bare), taken 0, slowest  ... -> PASS
[plant: with no rims it would be in the picture] ["seen 0.000 s (0.00 drawn, 1.86 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 22", "seen 0.000 s (0.00 drawn, 1 ... -> PASS
[plant: drawn for a lens in the tray it would be in the picture] ["seen 0.000 s (0.00 drawn, 1.86 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 22", "seen 0.000  ... -> PASS
[half the balls that only hold two keys reach it] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 1.111 s (1.11 drawn,  ... -> PASS
[they see it first] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 1.111 s (1.11 drawn, 1.54 bare), taken 0, slowest 2 ... -> PASS
[and take it once] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 1.111 s (1.11 drawn, 1.54 bare), taken 0, slowest 26 ... -> PASS
[and rolls on] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 1.111 s (1.11 drawn, 1.54 bare), taken 0, slowest 26", " ... -> PASS
[plant: with no help in steering nobody gets there] ["seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 31", "seen 0.000 s (0.00 drawn, 1.49 bare), taken 0, slowest 26", "seen 0.000 s (0.00 drawn, 1.21 bare), taken 0, slowest 33"] -> PASS
[not drawn for a lens inside the tray, drawn again outside]  -> PASS
[nothing is left where it was]  -> PASS
[it is back for the next visit, and is a rare part]  -> PASS
tube_find_test: PASS (12 checks)
```
