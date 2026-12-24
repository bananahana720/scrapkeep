import not clean (second pass SIGABRT, 4964 imported files, not repeated, no stamp)

# Low tube proof 2

Commit under test: 8214b3b0 (origin/t3/tube-skirt).
The native library horde_stepper did not load here (needs GLIBC_2.43); the script path ran.
tube_skirt_test prints at most 12 HELD lines per tube; the count in its UNDER line is the total.

PASS lines longer than 300 characters are cut in the middle; FAIL lines are whole.
FITS lines are left out; each ROOM line has the count and the first four places.
water_tube.gd was swapped for runs 3 only and is back at the commit's state.
Run again alone: ring_tube_3 and ring_tube_2 printed the same PASS/FAIL, ROOM, UNDER and HELD lines; water_tube differed only in "got 3, want 4" (first run "got 2").

| run | exit | result |
| --- | --- | --- |
| ring_tube_3 | 1 | not as expected |
| ring_tube_3_alone | 1 | not as expected |
| ring_tube_1 | 0 | as expected |
| ring_tube_2 | 1 | not as expected |
| ring_tube_2_alone | 1 | not as expected |
| water_tube | 1 | not as expected |
| water_tube_alone | 1 | not as expected |
| tube_lens | 0 | as expected |
| tube_find | 0 | as expected |
| tube_mouth | 1 | as expected (only the known red line) |
| caisson_ride | 1 | not as expected |
| park_sinkhole_hole_walls | 0 | as expected |
| red_ring_tube_3 | 1 | as expected |
| red_ring_tube_1 | 1 | as expected |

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

## ring_tube_3_alone

1. extra: ring_tube_3 run again with nothing else running. Exit 1, 1 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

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

## ring_tube_2_alone

1. extra: ring_tube_2 run again with nothing else running. Exit 1, 1 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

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

## water_tube_alone

2. extra: water_tube run again with nothing else running. Exit 1, 2 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

```
[the park's builder makes the tube] got 3, want 4 -> FAIL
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

## tube_lens

2. must be green. Exit 0, 0 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
[every one of them changes hands] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { " ... -> PASS
[the eye does not step when the lens changes hands] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "o ... -> PASS
[and the look stays the player's] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { " ... -> PASS
[plant: without the easing it steps] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 1.21, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 },  ... -> PASS
[within 25 degrees the picture opens a little at most] [{ "look": -25.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.04, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0. ... -> PASS
[35 degrees to a side most of the ball is seen] [{ "look": -35.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.03, "o ... -> PASS
[50 degrees to a side some of the ball is seen all the way] [{ "look": -50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.03, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.31, "some_ ... -> PASS
[plant: a picture that never opens loses all of it] [{ "look": 50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.04, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.74,  ... -> PASS
tube_lens_test: PASS (8 checks)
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

## tube_mouth

2. must be green (one known red line). Exit 1, 1 FAIL lines, 0 SCRIPT ERROR lines: as expected (only the known red line).

```
[two walls stand at the mouth]  -> PASS
[mouth_wing_east ends inside the opening] 13.0 of 20.0 -> PASS
[mouth_wing_west ends inside the opening] 14.6 of 20.0 -> PASS
[every ball finds the mouth] [] -> PASS
[no ball that just rolls ahead is stopped by a wall] [] -> PASS
[at 60 a second a ball from anywhere in front comes in] [] -> PASS
[at 90 a second a ball from anywhere in front comes in] [{ "x": -25.0, "speed": 60.0, "stick": (0.7, 0.7), "in_s": -1.0, "slowest": 7.9799976348877, "where": (48.0, -80.0, -290.0) }] -> FAIL
[at 120 a second a ball from anywhere in front comes in] [] -> PASS
[plant: a wall that starts near and leans over traps balls] none rested -> PASS
[plant: walls that end at the rim stop a ball] all came in -> PASS
[plant: and slow one that just rolls ahead]  -> PASS
tube_mouth_test: FAIL (1 of 11 checks)
```

## caisson_ride

2. must be green. Exit 1, 7 FAIL lines, 0 SCRIPT ERROR lines: not as expected.

```
[the layout draws a bowl at the caisson] (40.0, 4.0) -> PASS
[three mouths at the caisson]  -> PASS
[ring_tube_1 rolls in from side -1] (-14.48282, -5.88373, -6.408063) -> PASS
[ring_tube_1 rolls in from side 1] (-14.47097, 5.880662, -6.408649) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [[1.28, 0.8], [-1.1, 1.0], [1.28, 0.9], [-1.1, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.21666666666667 -> PASS
[rides the upper return hands off] 2.68333333333333 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.7 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.8 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.8 m/s at 1 m, out after 4.9 s, passed 0.6 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.8 m/s at 1 m, out after 4.8 s, passed 1.2 m off -> PASS
[ring_tube_2 rolls in from side -1] (-5.973498, -27.42741, -9.00411) -> FAIL
[ring_tube_2 rolls in from side 1] (-15.00354, 5.876082, -6.936008) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [[0.49, 0.4], [0.99, 0.5]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.21666666666667 -> PASS
[rides the upper return hands off] 2.76666666666667 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 5.0 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 5.0 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.8 m/s at 1 m, out after 5.0 s, passed 1.5 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.8 m/s at 1 m, out after 4.8 s, passed 1.3 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.70445, -5.8971, -6.30873) -> PASS
[ring_tube_3 rolls in from side 1] (-14.63705, 5.949689, -6.25759) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [[1.8, 0.8], [-0.44, 0.5], [-0.44, 0.5]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.33333333333333 -> PASS
[rides the upper return hands off] 3.16666666666667 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.8 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.6 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.7 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.6 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 5.8 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.8 m/s at 1 m, out after 5.8 s, passed 1.0 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 5.7 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.8 m/s at 1 m, out after 5.7 s, passed 0.5 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (44.98428, 21.64386, -13.73695) -> FAIL
[a roll that slides along the east edge lands inside the bore] (6.063047, 1.578404, -5.73322) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.050517, 1.919019, -4.414391) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.207318, 1.185001, -5.968169) -> PASS
[a roll that skims the west apron enters the mouth] 1.03632164001465 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (-17.99481, -9.751294, -6.341017) -> PASS
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.91645, -5.889803, -7.080986) -> PASS
[ring_tube_1 rolls in from side -1] (-14.45383, -5.945737, -6.323966) -> PASS
[ring_tube_1 rolls in from side 1] (-14.45955, 5.942453, -6.328046) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.21111111111111 -> PASS
[rides the upper return hands off] 2.63333333333333 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.5 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.3 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.5 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.2 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.6 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.6 s, passed 1.3 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.4 s, passed 0.5 m off -> PASS
[ring_tube_2 rolls in from side -1] (-5.940927, -27.53133, -9.006817) -> FAIL
[ring_tube_2 rolls in from side 1] (-15.33527, 5.936806, -7.078316) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.21111111111111 -> PASS
[rides the upper return hands off] 2.7 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.3 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.2 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.7 s, passed 0.7 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.6 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.6 s, passed 1.5 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.64758, -5.921911, -6.233077) -> PASS
[ring_tube_3 rolls in from side 1] (-14.59776, 5.945473, -6.209021) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.31111111111111 -> PASS
[rides the upper return hands off] 3.07777777777778 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.1 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.2 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.2 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.1 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 5.6 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.9 m/s at 1 m, out after 5.6 s, passed 1.0 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 5.4 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.9 m/s at 1 m, out after 5.4 s, passed 1.1 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (45.46825, 20.44673, -15.05358) -> FAIL
[a roll that slides along the east edge lands inside the bore] (6.068907, 1.587885, -5.630684) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.001151, 1.86911, -4.667984) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.152987, 0.136912, -6.974146) -> PASS
[a roll that skims the west apron enters the mouth] 1.00675392150879 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (62.18582, -22.65266, -14.7061) -> FAIL
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.91626, -5.866252, -7.058075) -> PASS
[ring_tube_1 rolls in from side -1] (-14.43715, -5.976075, -6.282673) -> PASS
[ring_tube_1 rolls in from side 1] (-14.4413, 5.972511, -6.286503) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [[-0.81, 0.8], [-0.81, 0.8]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.2 -> PASS
[rides the upper return hands off] 2.63333333333333 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.5 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.1 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.2 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.0 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.5 s, passed 0.8 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.5 s, passed 1.0 m off -> PASS
[ring_tube_2 rolls in from side -1] (-5.909359, -27.5122, -9.009391) -> FAIL
[ring_tube_2 rolls in from side 1] (-14.83956, 5.965402, -6.896313) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [[1.65, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.2 -> PASS
[rides the upper return hands off] 2.69166666666667 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.6 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.6 s, passed 0.8 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.7 s, passed 1.3 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.69467, -5.933858, -6.332464) -> PASS
[ring_tube_3 rolls in from side 1] (-14.70942, 5.951494, -6.322034) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.3 -> PASS
[rides the upper return hands off] 3.08333333333333 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.1 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.2 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.1 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 5.2 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.9 m/s at 1 m, out after 5.2 s, passed 0.7 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 5.3 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.9 m/s at 1 m, out after 5.3 s, passed 0.7 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (45.76176, 19.60558, -15.67988) -> FAIL
[a roll that slides along the east edge lands inside the bore] (6.095076, 1.605877, -5.672401) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.074713, 1.702381, -4.374724) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.113257, -0.739956, -6.712609) -> PASS
[a roll that skims the west apron enters the mouth] 1.06220054626465 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (-17.89388, -9.521794, -6.342658) -> PASS
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.90996, -5.886054, -7.037445) -> PASS
caisson_ride_test: FAIL (7 of 176 checks)
```

## park_sinkhole_hole_walls

2. must be green. Exit 0, 0 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
[the Warden's tubes are in the map] 3 -> PASS
[the west wall is solid but for the tubes] 0 ways through, the first [] -> PASS
[the west wall is open where a tube runs] 52 ways -> PASS
[PLANTED: with the body away the west wall is found open]  -> PASS
[the east wall is solid but for the tubes] 0 ways through, the first [] -> PASS
[the east wall is open where a tube runs] 20 ways -> PASS
[PLANTED: with the body away the east wall is found open]  -> PASS
[tube 0: no body in the bore] 0 places, the first [] -> PASS
[tube 0: no drawn rock in the bore] 0 places, the first [] -> PASS
[PLANTED: tube 0, a slab across it is found]  -> PASS
[tube 1: no body in the bore] 0 places, the first [] -> PASS
[tube 1: no drawn rock in the bore] 0 places, the first [] -> PASS
[PLANTED: tube 1, a slab across it is found]  -> PASS
[tube 2: no body in the bore] 0 places, the first [] -> PASS
[tube 2: no drawn rock in the bore] 0 places, the first [] -> PASS
[PLANTED: tube 2, a slab across it is found]  -> PASS
park_sinkhole_hole_walls_test: PASS (16 checks)
```

## red_ring_tube_3

3. must be red, water_tube.gd from 46f2228f. Exit 1, 2 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
ROOM ring_tube_3: 168 places under a bank or low pipe where a ball fits ["(-113.7, -97.1, 231.2)", "(-112.9, -97.1, 231.2)", "(-114.4, -97.1, 232.0)", "(-114.4, -97.1, 232.7)"]
[ring_tube_3: no room for a ball under its bank or low pipe] 168, ["(-113.7, -97.1, 231.2)", "(-112.9, -97.1, 231.2)", "(-114.4, -97.1, 232.0)", "(-114.4, -97.1, 232.7)"] -> FAIL
ROADS 1499 places tried, 0 shut by the fill []
[no road runs into the fill] [] -> PASS
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 75 still under
HELD ring_tube_3 s -9 side -1 at 0 m/s, hands, ends (-30.9, -99.0, 306.1)
HELD ring_tube_3 s -9 side -1 at 0 m/s, keys, ends (-28.5, -99.0, 303.7)
HELD ring_tube_3 s -9 side +1 at 0 m/s, hands, ends (-42.8, -99.0, 317.6)
HELD ring_tube_3 s -9 side +1 at 0 m/s, keys, ends (-45.2, -99.0, 319.9)
HELD ring_tube_3 s -7 side -1 at 0 m/s, hands, ends (-31.7, -99.0, 304.2)
HELD ring_tube_3 s -7 side -1 at 0 m/s, keys, ends (-28.7, -99.0, 303.6)
HELD ring_tube_3 s -7 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 316.7)
HELD ring_tube_3 s -7 side +1 at 0 m/s, keys, ends (-45.1, -99.0, 320.0)
HELD ring_tube_3 s -3 side -1 at 0 m/s, hands, ends (-37.9, -99.0, 304.6)
HELD ring_tube_3 s -3 side -1 at 5 m/s, hands, ends (-43.7, -99.0, 300.1)
HELD ring_tube_3 s -3 side +1 at 0 m/s, hands, ends (-44.0, -99.0, 310.5)
HELD ring_tube_3 s -1 side -1 at 0 m/s, hands, ends (-40.0, -99.0, 303.9)
[ring_tube_3: balls were tried] 510 -> PASS
[ring_tube_3: no ball stays under the tube] 75 of 510, ["s -9 side -1 at 0 m/s, hands, ends (-30.9, -99.0, 306.1)", "s -9 side -1 at 0 m/s, keys, ends (-28.5, -99.0, 303.7)", "s -9 side +1 at 0 m/s, hands, ends (-42.8, -99.0, 317.6)", "s -9 side +1 at 0 m/s, keys, ends (-45.2, -99.0, 319.9)"] -> FAIL
ROLLED (-45.0, 318.0): 3 balls reached it, 0 caught
[no ball that rolls to (-45.0, 318.0) is caught] (3, 0) -> PASS
PLACE (-45.0, 318.0): no room for a ball there, rock or bore fills it
ROLLED (-43.0, 318.0): 0 balls reached it, 0 caught
[no ball that rolls to (-43.0, 318.0) is caught] (0, 0) -> PASS
PLACE (-43.0, 318.0): no room for a ball there, rock or bore fills it
ROLLED (-43.0, 320.0): 3 balls reached it, 0 caught
[no ball that rolls to (-43.0, 320.0) is caught] (3, 0) -> PASS
[the place (-43.0, 320.0) is not a closed room a ball fits in] (-43.0, -96.8, 320.0) -> PASS
PLACE (-43.0, 320.0): 8 of 8 pushed balls got away, set 2.2 m over the ground
[the place (-43.0, 320.0) lets a ball out] 8 of 8 -> PASS
ROLLED (-41.0, 320.0): 4 balls reached it, 0 caught
[no ball that rolls to (-41.0, 320.0) is caught] (4, 0) -> PASS
PLACE (-41.0, 320.0): no room for a ball there, rock or bore fills it
ROLLED (-46.0, 304.0): 6 balls reached it, 0 caught
[no ball that rolls to (-46.0, 304.0) is caught] (6, 0) -> PASS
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
tube_skirt_test: FAIL (2 of 30 checks)
```

## red_ring_tube_1

3. must be red, water_tube.gd from 46f2228f. Exit 1, 2 FAIL lines, 0 SCRIPT ERROR lines: as expected.

```
ROOM ring_tube_1: 88 places under a bank or low pipe where a ball fits ["(-38.3, -99.2, 344.1)", "(-37.6, -99.3, 344.1)", "(-39.1, -99.1, 344.9)", "(-38.3, -99.2, 344.9)"]
[ring_tube_1: no room for a ball under its bank or low pipe] 88, ["(-38.3, -99.2, 344.1)", "(-37.6, -99.3, 344.1)", "(-39.1, -99.1, 344.9)", "(-38.3, -99.2, 344.9)"] -> FAIL
ROADS 1499 places tried, 0 shut by the fill []
[no road runs into the fill] [] -> PASS
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 117 still under
HELD ring_tube_1 s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)
HELD ring_tube_1 s -3 side -1 at 5 m/s, hands, ends (-61.4, -99.0, 356.5)
HELD ring_tube_1 s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)
HELD ring_tube_1 s -3 side +1 at 5 m/s, hands, ends (-60.0, -99.0, 365.2)
HELD ring_tube_1 s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)
HELD ring_tube_1 s -1 side -1 at 5 m/s, hands, ends (-63.6, -99.0, 358.2)
HELD ring_tube_1 s -1 side +1 at 0 m/s, hands, ends (-55.1, -99.0, 365.8)
HELD ring_tube_1 s -1 side +1 at 5 m/s, hands, ends (-62.7, -99.0, 364.0)
HELD ring_tube_1 s 1 side -1 at 0 m/s, hands, ends (-58.9, -99.0, 355.6)
HELD ring_tube_1 s 1 side -1 at 5 m/s, hands, ends (-67.8, -99.0, 359.1)
HELD ring_tube_1 s 1 side +1 at 0 m/s, hands, ends (-57.3, -99.0, 364.9)
HELD ring_tube_1 s 1 side +1 at 5 m/s, hands, ends (-66.8, -99.0, 365.1)
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 117 of 712, ["s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)", "s -3 side -1 at 5 m/s, hands, ends (-61.4, -99.0, 356.5)", "s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)", "s -3 side +1 at 5 m/s, hands, ends (-60.0, -99.0, 365.2)"] -> FAIL
tube_skirt_test: FAIL (2 of 5 checks)
```
