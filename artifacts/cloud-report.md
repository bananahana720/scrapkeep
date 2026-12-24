# Low tube proof (test run, no game or test code changed)

Commit under test: 055a50be3ef5c8d53bd244ae94228f9f51b4f54b. Machine: 4 cores, Godot 4.7.2, headless.

Setup notes:
- `node scripts/import-stamp.mjs import` failed: second pass ended with SIGABRT, no stamp. A second, logged Godot import also aborted (exit 134) after its file scan had nothing left to import. All 4964 import outputs are present, so the tests were run on it.
- The native horde library did not load here (needs GLIBC_2.43); the slower script path runs.

## Line 1 (must be green): NOT AS EXPECTED, all three red

The test prints at most 12 HELD lines per tube. Full lists follow after line 2.

### ring_tube_3: exit 1
```
         [2] _run (res://tests/tube_skirt_test.gd:55)
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 95 still under
HELD ring_tube_3 s -9 side -1 at 0 m/s, hands, ends (-30.7, -99.0, 306.0)
HELD ring_tube_3 s -9 side -1 at 0 m/s, keys, ends (-28.9, -99.0, 303.5)
HELD ring_tube_3 s -9 side +1 at 0 m/s, hands, ends (-42.9, -99.0, 317.8)
HELD ring_tube_3 s -9 side +1 at 0 m/s, keys, ends (-45.4, -99.0, 319.6)
HELD ring_tube_3 s -7 side -1 at 0 m/s, hands, ends (-31.7, -99.0, 304.2)
HELD ring_tube_3 s -7 side -1 at 0 m/s, keys, ends (-28.6, -99.0, 303.6)
HELD ring_tube_3 s -7 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 316.7)
HELD ring_tube_3 s -7 side +1 at 0 m/s, keys, ends (-45.4, -99.0, 319.6)
HELD ring_tube_3 s -3 side -1 at 0 m/s, hands, ends (-37.9, -99.0, 304.6)
HELD ring_tube_3 s -3 side -1 at 0 m/s, keys, ends (-51.1, -98.8, 292.5)
HELD ring_tube_3 s -3 side +1 at 0 m/s, hands, ends (-44.0, -99.0, 310.5)
HELD ring_tube_3 s -1 side -1 at 0 m/s, hands, ends (-40.0, -99.0, 303.9)
[ring_tube_3: balls were tried] 510 -> PASS
[ring_tube_3: no ball stays under the tube] 95 of 510, ["s -9 side -1 at 0 m/s, hands, ends (-30.7, -99.0, 306.0)", "s -9 side -1 at 0 m/s, keys, ends (-28.9, -99.0, 303.5)", "s -9 side +1 at 0 m/s, hands, ends (-42.9, -99.0, 317.8)", "s -9 side +1 at 0 m/s, keys, ends (-45.4, -99.0, 319.6)"] -> FAIL
PLACE (-45.0, 318.0): no room for a ball there
PLACE (-43.0, 318.0): no room for a ball there
PLACE (-43.0, 320.0): 8 of 8 pushed balls got away, set 2.2 m over the ground
[the place (-43.0, 320.0) lets a ball out] 8 of 8 -> PASS
PLACE (-41.0, 320.0): no room for a ball there
PLACE (-46.0, 304.0): no room for a ball there
PLACE (-37.0, 328.0): no room for a ball there
tube_skirt_test: FAIL (1 of 4 checks)
```

### ring_tube_1: exit 1
```
         [2] _run (res://tests/tube_skirt_test.gd:55)
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 95 still under
HELD ring_tube_1 s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)
HELD ring_tube_1 s -3 side -1 at 0 m/s, keys, ends (-79.0, -98.0, 363.7)
HELD ring_tube_1 s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)
HELD ring_tube_1 s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)
HELD ring_tube_1 s -1 side +1 at 0 m/s, hands, ends (-55.1, -99.0, 365.8)
HELD ring_tube_1 s 1 side -1 at 0 m/s, hands, ends (-58.9, -99.0, 355.6)
HELD ring_tube_1 s 1 side -1 at 0 m/s, keys, ends (-78.9, -98.6, 360.7)
HELD ring_tube_1 s 1 side +1 at 0 m/s, hands, ends (-57.3, -99.0, 364.9)
HELD ring_tube_1 s 3 side -1 at 0 m/s, hands, ends (-60.7, -99.0, 356.9)
HELD ring_tube_1 s 3 side -1 at 0 m/s, keys, ends (-79.1, -98.6, 364.4)
HELD ring_tube_1 s 3 side +1 at 0 m/s, hands, ends (-59.4, -99.0, 364.3)
HELD ring_tube_1 s 3 side +1 at 0 m/s, keys, ends (-78.1, -99.0, 367.6)
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 95 of 712, ["s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)", "s -3 side -1 at 0 m/s, keys, ends (-79.0, -98.0, 363.7)", "s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)", "s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

### ring_tube_2: exit 1
```
         [2] _run (res://tests/tube_skirt_test.gd:55)
[ring_tube_2: nothing solid in the bore] [] -> PASS
UNDER ring_tube_2: 600 balls, 0 with no room, 88 still under
HELD ring_tube_2 s -6 side -1 at 0 m/s, hands, ends (48.9, -99.1, 324.0)
HELD ring_tube_2 s -6 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.7)
HELD ring_tube_2 s -6 side +1 at 0 m/s, hands, ends (40.1, -99.0, 311.6)
HELD ring_tube_2 s -6 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
HELD ring_tube_2 s -4 side -1 at 0 m/s, hands, ends (49.6, -99.0, 321.7)
HELD ring_tube_2 s -4 side -1 at 0 m/s, keys, ends (51.6, -98.7, 324.3)
HELD ring_tube_2 s -4 side +1 at 0 m/s, hands, ends (42.6, -99.0, 311.6)
HELD ring_tube_2 s -4 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
HELD ring_tube_2 s -2 side -1 at 0 m/s, hands, ends (50.7, -99.0, 319.4)
HELD ring_tube_2 s -2 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.6)
HELD ring_tube_2 s -2 side +1 at 0 m/s, hands, ends (44.8, -99.0, 311.3)
HELD ring_tube_2 s -2 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
[ring_tube_2: balls were tried] 600 -> PASS
[ring_tube_2: no ball stays under the tube] 88 of 600, ["s -6 side -1 at 0 m/s, hands, ends (48.9, -99.1, 324.0)", "s -6 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.7)", "s -6 side +1 at 0 m/s, hands, ends (40.1, -99.0, 311.6)", "s -6 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

## Line 2 (must be red, water_tube.gd from 46f2228f): as expected, both red

Run after line 1 had ended. The test started on the old file without errors. water_tube.gd is back to HEAD. Stuck balls, old file / HEAD: ring_tube_3 75 / 95 (more stuck on HEAD), ring_tube_1 117 / 95.

### ring_tube_3 on the old file: exit 1
```
         [2] _run (res://tests/tube_skirt_test.gd:55)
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
PLACE (-45.0, 318.0): no room for a ball there
PLACE (-43.0, 318.0): no room for a ball there
PLACE (-43.0, 320.0): no room for a ball there
PLACE (-41.0, 320.0): no room for a ball there
PLACE (-46.0, 304.0): no room for a ball there
PLACE (-37.0, 328.0): no room for a ball there
tube_skirt_test: FAIL (1 of 3 checks)
```

### ring_tube_1 on the old file: exit 1
```
         [2] _run (res://tests/tube_skirt_test.gd:55)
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
tube_skirt_test: FAIL (1 of 3 checks)
```

## Line 3 (must be green): NOT AS EXPECTED, caisson_ride red (2 of 176 checks); the other four green

Four ran side by side, caisson_ride alone afterwards. park_sinkhole_hole_walls names no fps and got none. caisson_ride is not listed in KNOWN-FAILING.tsv; it was not run without this commit. Its two FAIL lines give what the test printed (no speed or mode).

### caisson_ride: exit 1
```
[the layout draws a bowl at the caisson] (40.0, 4.0) -> PASS
[three mouths at the caisson]  -> PASS
[ring_tube_1 rolls in from side -1] (-14.46994, -5.878492, -6.41104) -> PASS
[ring_tube_1 rolls in from side 1] (-14.48131, 5.880105, -6.411709) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [[1.28, 0.9], [-1.1, 0.5], [1.28, 0.8], [-1.1, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.23333333333333 -> PASS
[rides the upper return hands off] 2.66666666666667 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.8 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.7 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.8 m/s at 1 m, out after 4.9 s, passed 0.5 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.8 m/s at 1 m, out after 4.8 s, passed 1.0 m off -> PASS
[ring_tube_2 rolls in from side -1] (-15.20784, -5.876035, -6.928211) -> PASS
[ring_tube_2 rolls in from side 1] (-15.16534, 5.963739, -6.876175) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [[0.49, 0.5], [0.6, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.21666666666667 -> PASS
[rides the upper return hands off] 2.76666666666667 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.9 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 5.0 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.8 m/s at 1 m, out after 5.0 s, passed 0.8 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.8 m/s at 1 m, out after 4.8 s, passed 1.0 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.64921, -5.904567, -6.292157) -> PASS
[ring_tube_3 rolls in from side 1] (-14.63705, 5.949689, -6.25759) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [[1.8, 0.7], [-0.44, 0.5], [-0.44, 0.5]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.33333333333333 -> PASS
[rides the upper return hands off] 3.16666666666667 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.8 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.5 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.6 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.5 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.8 m/s at 1 m, out after 5.8 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.8 m/s at 1 m, out after 5.8 s, passed 1.1 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.8 m/s at 1 m, out after 5.6 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.8 m/s at 1 m, out after 5.6 s, passed 0.7 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (6.305495, -0.360179, -0.935518) -> PASS
[a roll that slides along the east edge lands inside the bore] (6.063047, 1.578404, -5.73322) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.050517, 1.919019, -4.414391) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.040472, 0.45198, -6.37002) -> PASS
[a roll that skims the west apron enters the mouth] 1.03632164001465 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (-17.99468, -9.751079, -6.341048) -> PASS
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.91645, -5.889803, -7.080986) -> PASS
[ring_tube_1 rolls in from side -1] (-14.4449, -5.946388, -6.321384) -> PASS
[ring_tube_1 rolls in from side 1] (-14.4582, 5.942421, -6.327721) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.21111111111111 -> PASS
[rides the upper return hands off] 2.64444444444444 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.4 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.3 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.4 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.2 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.8 s, passed 0.3 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.5 s, passed 1.2 m off -> PASS
[ring_tube_2 rolls in from side -1] (-15.38151, -5.961172, -7.066278) -> PASS
[ring_tube_2 rolls in from side 1] (-15.4791, 5.95699, -7.085725) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.21111111111111 -> PASS
[rides the upper return hands off] 2.7 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.1 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.7 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.7 s, passed 1.2 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.6 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.6 s, passed 1.0 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.62063, -5.926345, -6.224833) -> PASS
[ring_tube_3 rolls in from side 1] (-14.62034, 5.939494, -6.217402) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.31111111111111 -> PASS
[rides the upper return hands off] 3.06666666666667 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.1 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.2 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.0 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.8 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 5.4 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.9 m/s at 1 m, out after 5.4 s, passed 0.7 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 5.3 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.9 m/s at 1 m, out after 5.3 s, passed 0.8 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (6.252475, -0.47791, -0.814755) -> PASS
[a roll that slides along the east edge lands inside the bore] (6.060098, 1.585914, -5.630419) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.001151, 1.86911, -4.667984) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.106563, -0.304959, -6.903782) -> PASS
[a roll that skims the west apron enters the mouth] 1.01121711730957 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (62.1988, -22.58008, -14.66213) -> FAIL
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.92322, -5.839726, -7.062486) -> PASS
[ring_tube_1 rolls in from side -1] (-14.43715, -5.976075, -6.282673) -> PASS
[ring_tube_1 rolls in from side 1] (-14.44119, 5.972697, -6.286171) -> PASS
[clears ring_tube_1]  -> PASS
[a ride through ring_tube_1 that stays low still hits] [[-0.81, 1.1], [-0.81, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (0.000004, 90.0, -0.000001) along (0.0, 1.0, -0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_1 within ten seconds] 1.2 -> PASS
[rides the upper return hands off] 2.64166666666667 -> PASS
[ring_tube_1, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.6 s -> PASS
[ring_tube_1, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.2 s -> PASS
[ring_tube_1, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 4.3 s -> PASS
[ring_tube_1, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.1 s -> PASS
[ring_tube_1, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_1, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.5 s, passed 1.4 m off -> PASS
[ring_tube_1, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_1, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.5 s, passed 0.9 m off -> PASS
[ring_tube_2 rolls in from side -1] (-15.17046, -5.981693, -6.820114) -> PASS
[ring_tube_2 rolls in from side 1] (-15.51016, 5.973589, -7.071992) -> PASS
[clears ring_tube_2]  -> PASS
[a ride through ring_tube_2 that stays low still hits] [[1.61, 1.0]] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 89.99999, 0.0) along (-0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_2 within ten seconds] 1.2 -> PASS
[rides the upper return hands off] 2.69166666666667 -> PASS
[ring_tube_2, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 1 m, out after 4.4 s -> PASS
[ring_tube_2, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 4.2 s -> PASS
[ring_tube_2, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 4.5 s -> PASS
[ring_tube_2, holding back from 9 m/s: out within 12 s and can still hit] slowest 8.9 m/s at 1 m, out after 4.5 s, passed 0.8 m off -> PASS
[ring_tube_2, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 4.6 s -> PASS
[ring_tube_2, holding back from 24 m/s: out within 12 s and can still hit] slowest 23.9 m/s at 1 m, out after 4.6 s, passed 1.1 m off -> PASS
[ring_tube_3 rolls in from side -1] (-14.69467, -5.933858, -6.332464) -> PASS
[ring_tube_3 rolls in from side 1] (-14.69609, 5.953452, -6.317369) -> PASS
[clears ring_tube_3]  -> PASS
[a ride through ring_tube_3 that stays low still hits] [] -> PASS
[most flights intercept the tender]  -> PASS
[a slipping ball is carried up the bore] (-0.000003, 90.0, -0.000005) along (0.0, 1.0, 0.0) -> PASS
[plant: a push across the bore is not that]  -> PASS
[recovers from a fall inside ring_tube_3 within ten seconds] 1.3 -> PASS
[rides the upper return hands off] 3.075 -> PASS
[ring_tube_3, pushing on from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.4 s -> PASS
[ring_tube_3, pushing on from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.3 s -> PASS
[ring_tube_3, hands off from 9 m/s: through at 8 m/s or more] slowest 9.0 m/s at 0 m, out after 5.1 s -> PASS
[ring_tube_3, hands off from 24 m/s: through at 8 m/s or more] slowest 24.0 m/s at 1 m, out after 5.0 s -> PASS
[ring_tube_3, holding back from 9 m/s: through at 5 m/s or more] slowest 8.9 m/s at 1 m, out after 5.3 s -> PASS
[ring_tube_3, holding back from 9 m/s: out within 13 s and can still hit] slowest 8.9 m/s at 1 m, out after 5.3 s, passed 0.7 m off -> PASS
[ring_tube_3, holding back from 24 m/s: through at 5 m/s or more] slowest 23.9 m/s at 1 m, out after 5.5 s -> PASS
[ring_tube_3, holding back from 24 m/s: out within 13 s and can still hit] slowest 23.9 m/s at 1 m, out after 5.5 s, passed 1.0 m off -> PASS
[a jump wide of the east mouth lands inside the bore] (6.007259, -0.775675, -0.891289) -> PASS
[a roll that slides along the east edge lands inside the bore] (6.095061, 1.606182, -5.672348) -> PASS
[a ball that skates across the east mouth lands inside the bore] (6.074713, 1.702381, -4.374724) -> PASS
[a ball that skates across the high mouth lands inside the bore] (6.008986, 0.212842, -6.896446) -> PASS
[a roll that skims the west apron enters the mouth] 1.06215286254883 -> PASS
[a short roll climbs into west from (-28.63, -106.66, 355.48)] (62.18581, -22.64054, -14.70238) -> FAIL
[a short roll climbs into west from (-29.84, -105.54, 352.34)] (-17.90996, -5.886054, -7.037445) -> PASS
caisson_ride_test: FAIL (2 of 176 checks)
```

### water_tube: exit 0
```
[the park's builder makes the tube]  -> PASS
[one frame never makes more than one piece of it] 11 pieces, 1 at once -> PASS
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
[60 Hz: every plain roll goes over the ceiling and out] ["out over 6.6 s 54 m/s", "out over 6.8 s 39 m/s", "out over 7.3 s 35 m/s"] -> PASS
[60 Hz: no ball gets through the wall] ["out over 6.6 s 54 m/s", "out over 6.8 s 39 m/s", "out over 7.3 s 35 m/s"] -> PASS
[90 Hz: every plain roll goes over the ceiling and out] ["out over 6.6 s 51 m/s", "out over 6.7 s 52 m/s", "out over 7.1 s 45 m/s"] -> PASS
[90 Hz: no ball gets through the wall] ["out over 6.6 s 51 m/s", "out over 6.7 s 52 m/s", "out over 7.1 s 45 m/s"] -> PASS
[120 Hz: every plain roll goes over the ceiling and out] ["out over 6.6 s 49 m/s", "out over 6.6 s 52 m/s", "out over 7.2 s 46 m/s"] -> PASS
[120 Hz: no ball gets through the wall] ["out over 6.6 s 49 m/s", "out over 6.6 s 52 m/s", "out over 7.2 s 46 m/s"] -> PASS
[a resting ball is carried out hands off] ["out over 10.0 s 30 m/s", "out over 7.9 s 29 m/s", "out 5.2 s 29 m/s", "out 3.3 s 19 m/s", "out 1.7 s 17 m/s"] -> PASS
[full motion: a quarter of the ball at most is ever out of sight] [{ "most": 0.0, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.19, "some_s": 0.14 }, { "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.07 }, { "most": 0.19, "some_s": 0.1 }] -> PASS
[full motion: and more than a little of it only for a moment] [{ "most": 0.0, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.19, "some_s": 0.14 }, { "most": 0.08, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.07 }, { "most": 0.19, "some_s": 0.1 }] -> PASS
[full motion: looking steeply down, half the ball or more is seen] [{ "most": 0.27, "some_s": 0.07 }, { "most": 0.27, "some_s": 0.13 }, { "most": 0.31, "some_s": 0.17 }, { "most": 0.27, "some_s": 0.06 }, { "most": 0.23, "some_s": 0.1 }, { "most": 0.31, "some_s": 0.14 }] -> PASS
[reduced motion: a quarter of the ball at most is ever out of sight] [{ "most": 0.12, "some_s": 0.01 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.12, "some_s": 0.14 }, { "most": 0.04, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.04 }, { "most": 0.23, "some_s": 0.09 }] -> PASS
[reduced motion: and more than a little of it only for a moment] [{ "most": 0.12, "some_s": 0.01 }, { "most": 0.15, "some_s": 0.08 }, { "most": 0.12, "some_s": 0.14 }, { "most": 0.04, "some_s": 0.0 }, { "most": 0.15, "some_s": 0.04 }, { "most": 0.23, "some_s": 0.09 }] -> PASS
[reduced motion: looking steeply down, half the ball or more is seen] [{ "most": 0.27, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.14 }, { "most": 0.35, "some_s": 0.17 }, { "most": 0.27, "some_s": 0.08 }, { "most": 0.31, "some_s": 0.11 }, { "most": 0.35, "some_s": 0.14 }] -> PASS
[plant: a lens that never slides loses the ball] [{ "most": 1.0, "some_s": 0.33 }, { "most": 1.0, "some_s": 0.33 }, { "most": 1.0, "some_s": 0.39 }, { "most": 1.0, "some_s": 0.23 }, { "most": 1.0, "some_s": 0.3 }, { "most": 1.0, "some_s": 0.33 }] -> PASS
[plant: a lens that slides without minding the wall hides the ball] [{ "most": 0.65, "some_s": 1.02 }, { "most": 0.81, "some_s": 0.3 }, { "most": 1.0, "some_s": 1.04 }, { "most": 0.58, "some_s": 0.32 }, { "most": 0.81, "some_s": 0.46 }, { "most": 1.0, "some_s": 0.97 }] -> PASS
[a 60 degree bend carries a roll over the ceiling and out] ["out over 6.4 s 46 m/s", "out over 5.9 s 39 m/s", "out over 6.5 s 42 m/s"] -> PASS
[plant: still water leaves a resting ball inside] ["in 5.0 s 0 m/s", "in 5.0 s 0 m/s"] -> PASS
[plant: slow water never reaches the ceiling] ["in 8.0 s 13 m/s", "in 8.0 s 10 m/s", "in 8.0 s 13 m/s"] -> PASS
water_tube_test: PASS (38 checks)
```

### tube_lens: exit 0
```
[every one of them changes hands] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.04, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.56, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.01, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.04, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.04, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.15, "some_s": 0.1, "opened": 1.1 }, { "look": 60.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.05, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.8, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.01, "where": "184 m, 3 pictures after", "turned": 0.0, "most": 0.12, "some_s": 0.03, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.0, "where": "182 m, 1 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.01, "where": "182 m, 3 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.04, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.01, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }] -> PASS
[the eye does not step when the lens changes hands] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.04, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.56, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.01, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.04, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.04, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.15, "some_s": 0.1, "opened": 1.1 }, { "look": 60.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.05, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.8, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.01, "where": "184 m, 3 pictures after", "turned": 0.0, "most": 0.12, "some_s": 0.03, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.0, "where": "182 m, 1 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.01, "where": "182 m, 3 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.04, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.01, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }] -> PASS
[and the look stays the player's] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.05, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.04, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.56, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 0.01, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.04, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.04, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.15, "some_s": 0.1, "opened": 1.1 }, { "look": 60.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.05, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.8, "opened": 28.0 }, { "look": 180.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.01, "where": "184 m, 3 pictures after", "turned": 0.0, "most": 0.12, "some_s": 0.03, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 0.0, "where": "182 m, 1 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.03, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 0.01, "where": "182 m, 3 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.06, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 60.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.04, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 180.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 0.01, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }] -> PASS
[plant: without the easing it steps] [{ "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 2, "step": 1.21, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 34.0), "changes": 2, "step": 0.92, "where": "-21 m, 0 pictures after", "turned": 0.0, "most": 0.12, "some_s": 0.17, "opened": 0.0 }, { "look": 0.0, "v": (0.0, 0.0, 14.0), "changes": 1, "step": 1.34, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -8.0, -33.0), "changes": 1, "step": 1.25, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }, { "look": 0.0, "v": (0.0, -4.0, -19.0), "changes": 1, "step": 1.32, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 0.0 }] -> PASS
[within 25 degrees the picture opens a little at most] [{ "look": -25.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.01, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.0, "some_s": 0.0, "opened": 5.7 }, { "look": 0.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.15, "some_s": 0.09, "opened": 1.4 }, { "look": 25.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.12, "opened": 5.3 }, { "look": -25.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.04, "some_s": 0.0, "opened": 4.5 }, { "look": 0.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.15, "some_s": 0.07, "opened": 1.6 }, { "look": 25.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.19, "some_s": 0.09, "opened": 6.8 }] -> PASS
[35 degrees to a side most of the ball is seen] [{ "look": -35.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.02, "opened": 13.2 }, { "look": 35.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.19, "opened": 10.7 }, { "look": -35.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "182 m, 0 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.01, "opened": 13.0 }, { "look": 35.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.16, "opened": 11.1 }] -> PASS
[50 degrees to a side some of the ball is seen all the way] [{ "look": -50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.03, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.27, "some_s": 0.19, "opened": 27.3 }, { "look": 50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.03, "where": "184 m, 3 pictures after", "turned": 0.0, "most": 0.65, "some_s": 0.52, "opened": 28.0 }, { "look": -50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.02, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.23, "some_s": 0.19, "opened": 26.3 }, { "look": 50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.03, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 0.46, "some_s": 0.48, "opened": 28.0 }] -> PASS
[plant: a picture that never opens loses all of it] [{ "look": 50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.04, "where": "184 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.69, "opened": 0.0 }, { "look": 50.0, "v": (0.0, 0.0, 38.0), "changes": 2, "step": 0.04, "where": "183 m, 3 pictures after", "turned": 0.0, "most": 1.0, "some_s": 0.64, "opened": 0.0 }] -> PASS
tube_lens_test: PASS (8 checks)
```

### tube_find: exit 0
```
[a ball that only rolls through never sees it] ["seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.94 bare), taken 0, slowest 20", "seen 0.000 s (0.00 drawn, 1.17 bare), taken 0, slowest 35", "seen 0.000 s (0.00 drawn, 1.20 bare), taken 0, slowest 36", "seen 0.000 s (0.00 drawn, 1.19 bare), taken 0, slowest 31", "seen 0.000 s (0.02 drawn, 1.68 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.49 bare), taken 0, slowest 27", "seen 0.000 s (0.00 drawn, 1.67 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 28", "seen 0.000 s (0.01 drawn, 1.70 bare), taken 0, slowest 22", "seen 0.000 s (0.01 drawn, 1.54 bare), taken 0, slowest 26", "seen 0.000 s (0.06 drawn, 1.98 bare), taken 0, slowest 19", "seen 0.000 s (0.04 drawn, 1.97 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.60 bare), taken 0, slowest 23"] -> PASS
[and never takes it] ["seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.94 bare), taken 0, slowest 20", "seen 0.000 s (0.00 drawn, 1.17 bare), taken 0, slowest 35", "seen 0.000 s (0.00 drawn, 1.20 bare), taken 0, slowest 36", "seen 0.000 s (0.00 drawn, 1.19 bare), taken 0, slowest 31", "seen 0.000 s (0.02 drawn, 1.68 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.49 bare), taken 0, slowest 27", "seen 0.000 s (0.00 drawn, 1.67 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 28", "seen 0.000 s (0.01 drawn, 1.70 bare), taken 0, slowest 22", "seen 0.000 s (0.01 drawn, 1.54 bare), taken 0, slowest 26", "seen 0.000 s (0.06 drawn, 1.98 bare), taken 0, slowest 19", "seen 0.000 s (0.04 drawn, 1.97 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.60 bare), taken 0, slowest 23"] -> PASS
[plant: with no rims it would be in the picture] ["seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.94 bare), taken 0, slowest 20", "seen 0.000 s (0.00 drawn, 1.17 bare), taken 0, slowest 35", "seen 0.000 s (0.00 drawn, 1.20 bare), taken 0, slowest 36", "seen 0.000 s (0.00 drawn, 1.19 bare), taken 0, slowest 31", "seen 0.000 s (0.02 drawn, 1.68 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.49 bare), taken 0, slowest 27", "seen 0.000 s (0.00 drawn, 1.67 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 28", "seen 0.000 s (0.01 drawn, 1.70 bare), taken 0, slowest 22", "seen 0.000 s (0.01 drawn, 1.54 bare), taken 0, slowest 26", "seen 0.000 s (0.06 drawn, 1.98 bare), taken 0, slowest 19", "seen 0.000 s (0.04 drawn, 1.97 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.60 bare), taken 0, slowest 23"] -> PASS
[plant: drawn for a lens in the tray it would be in the picture] ["seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.94 bare), taken 0, slowest 20", "seen 0.000 s (0.00 drawn, 1.17 bare), taken 0, slowest 35", "seen 0.000 s (0.00 drawn, 1.20 bare), taken 0, slowest 36", "seen 0.000 s (0.00 drawn, 1.19 bare), taken 0, slowest 31", "seen 0.000 s (0.02 drawn, 1.68 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.90 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.49 bare), taken 0, slowest 27", "seen 0.000 s (0.00 drawn, 1.67 bare), taken 0, slowest 23", "seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 28", "seen 0.000 s (0.01 drawn, 1.70 bare), taken 0, slowest 22", "seen 0.000 s (0.01 drawn, 1.54 bare), taken 0, slowest 26", "seen 0.000 s (0.06 drawn, 1.98 bare), taken 0, slowest 19", "seen 0.000 s (0.04 drawn, 1.97 bare), taken 0, slowest 19", "seen 0.000 s (0.00 drawn, 1.60 bare), taken 0, slowest 23"] -> PASS
[half the balls that only hold two keys reach it] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 0.933 s (0.93 drawn, 1.50 bare), taken 0, slowest 27", "seen 0.622 s (0.62 drawn, 1.19 bare), taken 1, slowest 26", "seen 0.456 s (0.46 drawn, 1.16 bare), taken 1, slowest 22", "seen 0.500 s (0.50 drawn, 0.73 bare), taken 1, slowest 33", "seen 0.633 s (0.63 drawn, 0.77 bare), taken 1, slowest 32", "seen 1.311 s (1.31 drawn, 1.31 bare), taken 0, slowest 34", "seen 0.811 s (0.81 drawn, 1.28 bare), taken 0, slowest 33", "seen 0.489 s (0.49 drawn, 1.09 bare), taken 1, slowest 26"] -> PASS
[they see it first] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 0.933 s (0.93 drawn, 1.50 bare), taken 0, slowest 27", "seen 0.622 s (0.62 drawn, 1.19 bare), taken 1, slowest 26", "seen 0.456 s (0.46 drawn, 1.16 bare), taken 1, slowest 22", "seen 0.500 s (0.50 drawn, 0.73 bare), taken 1, slowest 33", "seen 0.633 s (0.63 drawn, 0.77 bare), taken 1, slowest 32", "seen 1.311 s (1.31 drawn, 1.31 bare), taken 0, slowest 34", "seen 0.811 s (0.81 drawn, 1.28 bare), taken 0, slowest 33", "seen 0.489 s (0.49 drawn, 1.09 bare), taken 1, slowest 26"] -> PASS
[and take it once] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 0.933 s (0.93 drawn, 1.50 bare), taken 0, slowest 27", "seen 0.622 s (0.62 drawn, 1.19 bare), taken 1, slowest 26", "seen 0.456 s (0.46 drawn, 1.16 bare), taken 1, slowest 22", "seen 0.500 s (0.50 drawn, 0.73 bare), taken 1, slowest 33", "seen 0.633 s (0.63 drawn, 0.77 bare), taken 1, slowest 32", "seen 1.311 s (1.31 drawn, 1.31 bare), taken 0, slowest 34", "seen 0.811 s (0.81 drawn, 1.28 bare), taken 0, slowest 33", "seen 0.489 s (0.49 drawn, 1.09 bare), taken 1, slowest 26"] -> PASS
[and rolls on] ["seen 0.867 s (0.87 drawn, 1.34 bare), taken 0, slowest 29", "seen 1.478 s (1.48 drawn, 1.50 bare), taken 0, slowest 28", "seen 0.933 s (0.93 drawn, 1.50 bare), taken 0, slowest 27", "seen 0.622 s (0.62 drawn, 1.19 bare), taken 1, slowest 26", "seen 0.456 s (0.46 drawn, 1.16 bare), taken 1, slowest 22", "seen 0.500 s (0.50 drawn, 0.73 bare), taken 1, slowest 33", "seen 0.633 s (0.63 drawn, 0.77 bare), taken 1, slowest 32", "seen 1.311 s (1.31 drawn, 1.31 bare), taken 0, slowest 34", "seen 0.811 s (0.81 drawn, 1.28 bare), taken 0, slowest 33", "seen 0.489 s (0.49 drawn, 1.09 bare), taken 1, slowest 26"] -> PASS
[plant: with no help in steering nobody gets there] ["seen 0.000 s (0.00 drawn, 1.47 bare), taken 0, slowest 27", "seen 0.000 s (0.00 drawn, 1.50 bare), taken 0, slowest 28", "seen 0.000 s (0.00 drawn, 1.19 bare), taken 0, slowest 33"] -> PASS
[not drawn for a lens inside the tray, drawn again outside]  -> PASS
[nothing is left where it was]  -> PASS
[it is back for the next visit, and is a rare part]  -> PASS
tube_find_test: PASS (12 checks)
```

### park_sinkhole_hole_walls: exit 0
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

Line 4: running. Full HELD lists: still to come.
