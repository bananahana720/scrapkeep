# Low tube proof (test run, no game or test code changed)

Commit under test: 055a50be3ef5c8d53bd244ae94228f9f51b4f54b. 4 cores, Godot 4.7.2, headless. Finished 18:59 UTC.

| Line | Expected | Result | |
|---|---|---|---|
| 1: ring_tube_3, 1, 2 | green | all three red | **not as expected** |
| 2: ring_tube_3, 1 on the old water_tube.gd | red | both red | as expected |
| 3: five other tests | green | caisson_ride red (2 of 176), four green | **not as expected** |
| 4: line 1 at 90 fps | green | all three red, same stuck balls as line 1 | **not as expected** |

Balls that stayed, by starting speed:

| Run | 0 m/s | 5 | 15 | 25 |
|---|---|---|---|---|
| commit, ring_tube_3 (95 of 510) | 95 | 0 | 0 | 0 |
| commit, ring_tube_1 (95 of 712) | 95 | 0 | 0 | 0 |
| commit, ring_tube_2 (88 of 600) | 88 | 0 | 0 | 0 |
| old file, ring_tube_3 (75 of 510) | 57 | 16 | 2 | 0 |
| old file, ring_tube_1 (117 of 712) | 63 | 39 | 9 | 6 |

ring_tube_3 has more stuck balls with the commit (95) than on the old file (75).

Not proven: whether caisson_ride fails without this commit (not run; it is not in KNOWN-FAILING.tsv).

Setup:
- `node scripts/import-stamp.mjs import` failed: its second pass ended with SIGABRT, no stamp. A logged direct import also aborted (exit 134) after its file scan had nothing left to import. All 4964 import outputs are present; the tests ran on that.
- The native horde library did not load (needs GLIBC_2.43); the slower script path ran.
- The test prints at most 12 stuck balls per tube. The full lists below come from a scratch copy outside the repo whose only change is that print limit; counts match the real runs, and so do the first 12 lines.
- The old-file swap of line 2 was made twice: the first full-list command for ring_tube_1 did not start (my shell mistake). water_tube.gd is back at the commit.

## Line 1 (60 fps): not as expected

### ring_tube_3: exit 1
```
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 95 still under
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
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 95 still under
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 95 of 712, ["s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)", "s -3 side -1 at 0 m/s, keys, ends (-79.0, -98.0, 363.7)", "s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)", "s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

### ring_tube_2: exit 1
```
[ring_tube_2: nothing solid in the bore] [] -> PASS
UNDER ring_tube_2: 600 balls, 0 with no room, 88 still under
[ring_tube_2: balls were tried] 600 -> PASS
[ring_tube_2: no ball stays under the tube] 88 of 600, ["s -6 side -1 at 0 m/s, hands, ends (48.9, -99.1, 324.0)", "s -6 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.7)", "s -6 side +1 at 0 m/s, hands, ends (40.1, -99.0, 311.6)", "s -6 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

## Line 2 (old water_tube.gd, 46f2228f): as expected

The test started on the old file without errors.

### ring_tube_3, old file: exit 1
```
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 75 still under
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

### ring_tube_1, old file: exit 1
```
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 117 still under
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 117 of 712, ["s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)", "s -3 side -1 at 5 m/s, hands, ends (-61.4, -99.0, 356.5)", "s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)", "s -3 side +1 at 5 m/s, hands, ends (-60.0, -99.0, 365.2)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

## Line 3: not as expected

Four side by side, caisson_ride alone after. park_sinkhole_hole_walls names no fps and got none. The caisson FAIL lines give no speed or mode.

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

## Line 4 (90 fps; the project runs physics at 90 steps in both lines): not as expected

### ring_tube_3: exit 1
```
[ring_tube_3: nothing solid in the bore] [] -> PASS
UNDER ring_tube_3: 510 balls, 258 with no room, 95 still under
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
[ring_tube_1: nothing solid in the bore] [] -> PASS
UNDER ring_tube_1: 712 balls, 0 with no room, 95 still under
[ring_tube_1: balls were tried] 712 -> PASS
[ring_tube_1: no ball stays under the tube] 95 of 712, ["s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)", "s -3 side -1 at 0 m/s, keys, ends (-79.0, -98.0, 363.7)", "s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)", "s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

### ring_tube_2: exit 1
```
[ring_tube_2: nothing solid in the bore] [] -> PASS
UNDER ring_tube_2: 600 balls, 0 with no room, 88 still under
[ring_tube_2: balls were tried] 600 -> PASS
[ring_tube_2: no ball stays under the tube] 88 of 600, ["s -6 side -1 at 0 m/s, hands, ends (48.9, -99.1, 324.0)", "s -6 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.7)", "s -6 side +1 at 0 m/s, hands, ends (40.1, -99.0, 311.6)", "s -6 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)"] -> FAIL
tube_skirt_test: FAIL (1 of 3 checks)
```

## Every stuck ball: lines 1 and 4 (the 60 and 90 fps lists are identical)

### ring_tube_3: 95 stayed
```
s -9 side -1 at 0 m/s, hands, ends (-30.7, -99.0, 306.0)
s -9 side -1 at 0 m/s, keys, ends (-28.9, -99.0, 303.5)
s -9 side +1 at 0 m/s, hands, ends (-42.9, -99.0, 317.8)
s -9 side +1 at 0 m/s, keys, ends (-45.4, -99.0, 319.6)
s -7 side -1 at 0 m/s, hands, ends (-31.7, -99.0, 304.2)
s -7 side -1 at 0 m/s, keys, ends (-28.6, -99.0, 303.6)
s -7 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 316.7)
s -7 side +1 at 0 m/s, keys, ends (-45.4, -99.0, 319.6)
s -3 side -1 at 0 m/s, hands, ends (-37.9, -99.0, 304.6)
s -3 side -1 at 0 m/s, keys, ends (-51.1, -98.8, 292.5)
s -3 side +1 at 0 m/s, hands, ends (-44.0, -99.0, 310.5)
s -1 side -1 at 0 m/s, hands, ends (-40.0, -99.0, 303.9)
s -1 side -1 at 0 m/s, keys, ends (-51.3, -98.8, 292.3)
s -1 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 308.4)
s 1 side -1 at 0 m/s, hands, ends (-42.0, -99.0, 302.9)
s 1 side +1 at 0 m/s, hands, ends (-45.6, -99.0, 306.4)
s 3 side -1 at 0 m/s, hands, ends (-43.7, -99.0, 301.9)
s 3 side -1 at 0 m/s, keys, ends (-52.9, -98.6, 289.7)
s 3 side +1 at 0 m/s, hands, ends (-46.6, -99.0, 304.6)
s 5 side -1 at 0 m/s, hands, ends (-45.3, -99.0, 300.6)
s 5 side -1 at 0 m/s, keys, ends (-55.3, -98.4, 289.6)
s 5 side +1 at 0 m/s, hands, ends (-47.8, -99.0, 303.0)
s 7 side +1 at 0 m/s, hands, ends (-49.2, -99.0, 301.6)
s 9 side -1 at 0 m/s, keys, ends (-51.6, -98.4, 292.4)
s 9 side +1 at 0 m/s, hands, ends (-50.6, -99.0, 300.1)
s 11 side -1 at 0 m/s, hands, ends (-52.6, -99.0, 301.2)
s 11 side -1 at 0 m/s, keys, ends (-58.7, -98.8, 294.7)
s 11 side +1 at 0 m/s, hands, ends (-52.1, -99.0, 301.1)
s 13 side -1 at 0 m/s, hands, ends (-57.9, -98.8, 293.5)
s 13 side -1 at 0 m/s, keys, ends (-58.4, -98.8, 293.0)
s 15 side -1 at 0 m/s, hands, ends (-57.4, -98.9, 294.7)
s 15 side -1 at 0 m/s, keys, ends (-51.9, -98.1, 292.5)
s 17 side -1 at 0 m/s, hands, ends (-58.6, -98.8, 294.0)
s 17 side -1 at 0 m/s, keys, ends (-57.4, -98.8, 293.1)
s 17 side +1 at 0 m/s, hands, ends (-58.6, -98.8, 294.0)
s 19 side -1 at 0 m/s, hands, ends (-57.6, -98.9, 294.8)
s 19 side -1 at 0 m/s, keys, ends (-55.7, -98.6, 291.8)
s 19 side +1 at 0 m/s, hands, ends (-57.6, -98.9, 294.8)
s 37 side -1 at 0 m/s, hands, ends (-70.3, -98.3, 275.4)
s 37 side -1 at 0 m/s, keys, ends (-68.6, -98.0, 280.3)
s 37 side +1 at 0 m/s, hands, ends (-69.3, -98.5, 282.7)
s 39 side -1 at 0 m/s, hands, ends (-71.0, -98.3, 275.4)
s 39 side -1 at 0 m/s, keys, ends (-69.2, -98.1, 274.8)
s 39 side +1 at 0 m/s, hands, ends (-71.8, -98.5, 280.9)
s 41 side -1 at 0 m/s, hands, ends (-73.5, -98.3, 275.6)
s 43 side -1 at 0 m/s, hands, ends (-74.8, -98.4, 276.2)
s 43 side -1 at 0 m/s, keys, ends (-71.0, -97.9, 272.5)
s 43 side +1 at 0 m/s, hands, ends (-74.8, -98.4, 276.2)
s 57 side -1 at 0 m/s, keys, ends (-92.5, -97.9, 258.3)
s 57 side +1 at 0 m/s, keys, ends (-107.7, -97.5, 242.9)
s 59 side -1 at 0 m/s, hands, ends (-84.1, -98.1, 266.3)
s 59 side -1 at 0 m/s, keys, ends (-93.3, -97.8, 257.4)
s 59 side +1 at 0 m/s, hands, ends (-84.1, -98.1, 266.3)
s 59 side +1 at 0 m/s, keys, ends (-103.6, -97.6, 247.3)
s 61 side -1 at 0 m/s, keys, ends (-108.7, -96.8, 231.8)
s 61 side +1 at 0 m/s, hands, ends (-86.0, -98.1, 265.4)
s 63 side -1 at 0 m/s, keys, ends (-109.2, -96.8, 231.8)
s 63 side +1 at 0 m/s, hands, ends (-87.7, -98.0, 263.4)
s 63 side +1 at 0 m/s, keys, ends (-114.9, -97.2, 233.6)
s 65 side -1 at 0 m/s, hands, ends (-86.8, -97.8, 255.2)
s 65 side +1 at 0 m/s, hands, ends (-89.4, -98.0, 261.7)
s 65 side +1 at 0 m/s, keys, ends (-114.3, -96.9, 236.3)
s 67 side -1 at 0 m/s, hands, ends (-87.1, -97.8, 255.0)
s 67 side +1 at 0 m/s, hands, ends (-91.1, -97.9, 260.3)
s 67 side +1 at 0 m/s, keys, ends (-114.4, -96.9, 237.2)
s 69 side -1 at 0 m/s, hands, ends (-88.8, -97.7, 253.6)
s 69 side +1 at 0 m/s, hands, ends (-92.7, -97.9, 258.9)
s 71 side -1 at 0 m/s, hands, ends (-90.3, -97.7, 252.3)
s 71 side -1 at 0 m/s, keys, ends (-107.9, -97.1, 233.7)
s 71 side +1 at 0 m/s, hands, ends (-94.2, -97.8, 257.4)
s 71 side +1 at 0 m/s, keys, ends (-112.2, -97.2, 238.2)
s 73 side -1 at 0 m/s, hands, ends (-91.4, -97.7, 251.1)
s 73 side -1 at 0 m/s, keys, ends (-107.1, -97.2, 234.4)
s 73 side +1 at 0 m/s, hands, ends (-95.6, -97.8, 256.0)
s 73 side +1 at 0 m/s, keys, ends (-111.8, -97.3, 238.5)
s 75 side -1 at 0 m/s, hands, ends (-92.8, -97.6, 249.6)
s 75 side +1 at 0 m/s, hands, ends (-97.0, -97.8, 254.5)
s 75 side +1 at 0 m/s, keys, ends (-112.5, -97.2, 238.1)
s 77 side -1 at 0 m/s, hands, ends (-94.2, -97.6, 248.1)
s 77 side -1 at 0 m/s, keys, ends (-114.1, -97.2, 232.4)
s 77 side +1 at 0 m/s, hands, ends (-98.4, -97.7, 253.0)
s 77 side +1 at 0 m/s, keys, ends (-113.4, -97.2, 231.9)
s 79 side +1 at 0 m/s, hands, ends (-99.9, -97.7, 251.3)
s 79 side +1 at 0 m/s, keys, ends (-115.1, -97.2, 233.4)
s 95 side -1 at 0 m/s, hands, ends (-106.2, -97.2, 235.4)
s 95 side -1 at 0 m/s, keys, ends (-112.1, -97.1, 230.9)
s 95 side +1 at 0 m/s, hands, ends (-111.2, -97.4, 239.7)
s 95 side +1 at 0 m/s, keys, ends (-111.1, -96.8, 231.2)
s 97 side -1 at 0 m/s, hands, ends (-107.9, -97.2, 234.0)
s 97 side -1 at 0 m/s, keys, ends (-114.6, -96.4, 235.7)
s 97 side +1 at 0 m/s, hands, ends (-112.4, -97.3, 239.1)
s 97 side +1 at 0 m/s, keys, ends (-111.2, -96.8, 231.2)
s 99 side -1 at 0 m/s, hands, ends (-109.3, -97.2, 233.0)
s 99 side -1 at 0 m/s, keys, ends (-114.1, -97.2, 232.4)
s 99 side +1 at 0 m/s, keys, ends (-113.5, -97.2, 231.9)
```

### ring_tube_1: 95 stayed
```
s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)
s -3 side -1 at 0 m/s, keys, ends (-79.0, -98.0, 363.7)
s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)
s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)
s -1 side +1 at 0 m/s, hands, ends (-55.1, -99.0, 365.8)
s 1 side -1 at 0 m/s, hands, ends (-58.9, -99.0, 355.6)
s 1 side -1 at 0 m/s, keys, ends (-78.9, -98.6, 360.7)
s 1 side +1 at 0 m/s, hands, ends (-57.3, -99.0, 364.9)
s 3 side -1 at 0 m/s, hands, ends (-60.7, -99.0, 356.9)
s 3 side -1 at 0 m/s, keys, ends (-79.1, -98.6, 364.4)
s 3 side +1 at 0 m/s, hands, ends (-59.4, -99.0, 364.3)
s 3 side +1 at 0 m/s, keys, ends (-78.1, -99.0, 367.6)
s 5 side -1 at 0 m/s, hands, ends (-62.6, -99.0, 357.7)
s 5 side +1 at 0 m/s, hands, ends (-61.5, -99.0, 364.1)
s 7 side -1 at 0 m/s, hands, ends (-64.5, -99.0, 358.3)
s 7 side -1 at 0 m/s, keys, ends (-78.1, -99.0, 367.6)
s 7 side +1 at 0 m/s, hands, ends (-63.5, -99.0, 364.2)
s 9 side -1 at 0 m/s, hands, ends (-66.5, -99.0, 358.7)
s 9 side -1 at 0 m/s, keys, ends (-78.0, -99.0, 367.7)
s 9 side +1 at 0 m/s, hands, ends (-65.4, -99.0, 364.8)
s 11 side -1 at 0 m/s, hands, ends (-68.4, -99.0, 359.3)
s 11 side -1 at 0 m/s, keys, ends (-78.1, -99.0, 367.4)
s 11 side +1 at 0 m/s, hands, ends (-67.3, -99.0, 365.4)
s 13 side -1 at 0 m/s, hands, ends (-70.3, -99.0, 360.1)
s 13 side +1 at 0 m/s, hands, ends (-69.3, -99.0, 366.0)
s 15 side -1 at 0 m/s, hands, ends (-72.2, -99.0, 361.0)
s 15 side -1 at 0 m/s, keys, ends (-78.0, -98.9, 361.2)
s 17 side -1 at 0 m/s, hands, ends (-74.0, -99.0, 362.0)
s 19 side -1 at 0 m/s, hands, ends (-75.8, -99.0, 363.4)
s 19 side -1 at 0 m/s, keys, ends (-75.6, -98.1, 361.9)
s 19 side +1 at 0 m/s, hands, ends (-75.8, -99.0, 363.4)
s 21 side -1 at 0 m/s, hands, ends (-77.8, -99.0, 363.7)
s 21 side -1 at 0 m/s, keys, ends (-77.2, -98.9, 361.3)
s 21 side +1 at 0 m/s, hands, ends (-77.8, -99.0, 363.7)
s 23 side -1 at 0 m/s, hands, ends (-79.8, -99.0, 364.1)
s 23 side +1 at 0 m/s, hands, ends (-79.8, -99.0, 364.1)
s 33 side +1 at 0 m/s, hands, ends (-89.5, -99.0, 366.3)
s 35 side -1 at 0 m/s, hands, ends (-91.6, -99.0, 366.1)
s 35 side -1 at 0 m/s, keys, ends (-92.2, -98.9, 368.2)
s 35 side +1 at 0 m/s, hands, ends (-91.6, -99.0, 366.1)
s 37 side +1 at 0 m/s, hands, ends (-93.3, -99.0, 368.2)
s 39 side -1 at 0 m/s, hands, ends (-96.1, -99.0, 363.6)
s 39 side +1 at 0 m/s, hands, ends (-95.0, -99.0, 370.0)
s 41 side -1 at 0 m/s, hands, ends (-97.8, -99.0, 365.5)
s 43 side -1 at 0 m/s, hands, ends (-99.5, -99.0, 367.5)
s 43 side +1 at 0 m/s, hands, ends (-99.5, -99.0, 367.5)
s 45 side -1 at 0 m/s, hands, ends (-101.4, -99.0, 367.9)
s 45 side +1 at 0 m/s, hands, ends (-101.4, -99.0, 367.9)
s 55 side -1 at 0 m/s, keys, ends (-122.9, -99.0, 374.5)
s 55 side +1 at 0 m/s, hands, ends (-111.2, -99.0, 370.4)
s 55 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 57 side -1 at 0 m/s, hands, ends (-113.3, -99.0, 370.0)
s 57 side -1 at 0 m/s, keys, ends (-114.1, -99.0, 370.3)
s 57 side +1 at 0 m/s, hands, ends (-113.3, -99.0, 370.0)
s 57 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 59 side -1 at 0 m/s, hands, ends (-115.2, -99.0, 370.3)
s 59 side -1 at 0 m/s, keys, ends (-121.7, -99.0, 373.9)
s 59 side +1 at 0 m/s, hands, ends (-115.2, -99.0, 370.3)
s 59 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 61 side -1 at 0 m/s, keys, ends (-122.2, -99.0, 367.6)
s 61 side +1 at 0 m/s, hands, ends (-117.0, -99.0, 371.6)
s 61 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 63 side -1 at 0 m/s, keys, ends (-122.2, -99.0, 367.6)
s 63 side +1 at 0 m/s, hands, ends (-118.9, -99.0, 372.7)
s 63 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 65 side -1 at 0 m/s, hands, ends (-121.8, -99.0, 367.7)
s 65 side -1 at 0 m/s, keys, ends (-122.2, -99.0, 367.6)
s 65 side +1 at 0 m/s, hands, ends (-120.7, -99.0, 373.6)
s 65 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 67 side +1 at 0 m/s, hands, ends (-122.6, -99.0, 374.4)
s 67 side +1 at 0 m/s, keys, ends (-122.9, -99.0, 374.4)
s 69 side -1 at 0 m/s, hands, ends (-125.6, -99.0, 368.9)
s 69 side -1 at 0 m/s, keys, ends (-138.8, -99.0, 374.5)
s 69 side +1 at 0 m/s, hands, ends (-124.5, -99.0, 375.0)
s 69 side +1 at 0 m/s, keys, ends (-139.5, -98.8, 372.5)
s 71 side -1 at 0 m/s, hands, ends (-127.6, -99.0, 369.4)
s 71 side -1 at 0 m/s, keys, ends (-137.8, -98.7, 372.0)
s 71 side +1 at 0 m/s, hands, ends (-126.5, -99.0, 375.4)
s 71 side +1 at 0 m/s, keys, ends (-138.9, -98.6, 372.7)
s 73 side -1 at 0 m/s, hands, ends (-129.5, -99.0, 369.8)
s 73 side -1 at 0 m/s, keys, ends (-137.5, -99.0, 376.5)
s 73 side +1 at 0 m/s, hands, ends (-128.5, -99.0, 375.7)
s 73 side +1 at 0 m/s, keys, ends (-138.7, -99.0, 375.5)
s 75 side -1 at 0 m/s, hands, ends (-131.5, -99.0, 370.1)
s 75 side -1 at 0 m/s, keys, ends (-136.4, -98.5, 377.5)
s 75 side +1 at 0 m/s, hands, ends (-130.5, -99.0, 376.0)
s 75 side +1 at 0 m/s, keys, ends (-138.8, -99.0, 374.4)
s 77 side -1 at 0 m/s, hands, ends (-133.5, -99.0, 370.5)
s 77 side -1 at 0 m/s, keys, ends (-139.0, -99.0, 373.7)
s 77 side +1 at 0 m/s, hands, ends (-132.4, -99.0, 376.4)
s 77 side +1 at 0 m/s, keys, ends (-137.8, -98.3, 371.5)
s 79 side -1 at 0 m/s, hands, ends (-135.3, -99.0, 371.1)
s 79 side -1 at 0 m/s, keys, ends (-138.9, -99.0, 373.9)
s 79 side +1 at 0 m/s, hands, ends (-134.4, -99.0, 376.5)
s 79 side +1 at 0 m/s, keys, ends (-137.8, -98.6, 376.6)
```

### ring_tube_2: 88 stayed
```
s -6 side -1 at 0 m/s, hands, ends (48.9, -99.1, 324.0)
s -6 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.7)
s -6 side +1 at 0 m/s, hands, ends (40.1, -99.0, 311.6)
s -6 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
s -4 side -1 at 0 m/s, hands, ends (49.6, -99.0, 321.7)
s -4 side -1 at 0 m/s, keys, ends (51.6, -98.7, 324.3)
s -4 side +1 at 0 m/s, hands, ends (42.6, -99.0, 311.6)
s -4 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
s -2 side -1 at 0 m/s, hands, ends (50.7, -99.0, 319.4)
s -2 side -1 at 0 m/s, keys, ends (50.1, -98.7, 325.6)
s -2 side +1 at 0 m/s, hands, ends (44.8, -99.0, 311.3)
s -2 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
s 0 side -1 at 0 m/s, hands, ends (51.7, -99.0, 317.4)
s 0 side -1 at 0 m/s, keys, ends (51.5, -98.7, 324.3)
s 0 side +1 at 0 m/s, hands, ends (47.0, -99.0, 310.9)
s 0 side +1 at 0 m/s, keys, ends (39.3, -98.7, 309.1)
s 2 side -1 at 0 m/s, hands, ends (52.9, -99.0, 315.6)
s 2 side -1 at 0 m/s, keys, ends (52.1, -98.6, 322.7)
s 2 side +1 at 0 m/s, hands, ends (49.2, -99.0, 310.5)
s 2 side +1 at 0 m/s, keys, ends (38.7, -98.9, 309.9)
s 4 side -1 at 0 m/s, hands, ends (54.6, -99.0, 314.6)
s 4 side -1 at 0 m/s, keys, ends (51.6, -98.8, 324.4)
s 4 side +1 at 0 m/s, hands, ends (50.5, -99.0, 309.0)
s 4 side +1 at 0 m/s, keys, ends (40.6, -98.8, 308.8)
s 8 side -1 at 0 m/s, hands, ends (57.0, -99.0, 311.1)
s 8 side +1 at 0 m/s, hands, ends (54.5, -99.0, 307.6)
s 10 side -1 at 0 m/s, hands, ends (58.5, -99.0, 309.7)
s 10 side +1 at 0 m/s, hands, ends (56.0, -99.0, 306.2)
s 12 side -1 at 0 m/s, hands, ends (59.9, -99.0, 308.3)
s 12 side -1 at 0 m/s, keys, ends (66.1, -97.8, 304.9)
s 12 side +1 at 0 m/s, hands, ends (57.4, -99.0, 304.9)
s 14 side -1 at 0 m/s, hands, ends (61.3, -99.0, 306.7)
s 14 side +1 at 0 m/s, hands, ends (58.8, -99.0, 303.3)
s 16 side -1 at 0 m/s, hands, ends (62.3, -99.0, 304.7)
s 16 side +1 at 0 m/s, hands, ends (62.3, -99.0, 304.7)
s 18 side -1 at 0 m/s, hands, ends (63.9, -99.0, 303.6)
s 18 side -1 at 0 m/s, keys, ends (65.8, -97.2, 304.4)
s 18 side +1 at 0 m/s, hands, ends (63.9, -99.0, 303.6)
s 20 side -1 at 0 m/s, hands, ends (65.5, -99.0, 302.4)
s 20 side +1 at 0 m/s, hands, ends (65.5, -99.0, 302.4)
s 36 side -1 at 0 m/s, hands, ends (78.6, -98.8, 294.1)
s 36 side +1 at 0 m/s, hands, ends (78.6, -98.8, 294.1)
s 38 side +1 at 0 m/s, hands, ends (78.8, -98.8, 293.0)
s 40 side +1 at 0 m/s, hands, ends (79.1, -98.7, 290.2)
s 42 side -1 at 0 m/s, hands, ends (83.3, -98.8, 292.8)
s 42 side +1 at 0 m/s, hands, ends (83.3, -98.8, 292.8)
s 58 side -1 at 0 m/s, hands, ends (96.3, -98.5, 283.4)
s 58 side -1 at 0 m/s, keys, ends (107.6, -98.1, 267.8)
s 58 side +1 at 0 m/s, hands, ends (96.3, -98.5, 283.4)
s 58 side +1 at 0 m/s, keys, ends (104.3, -98.2, 270.8)
s 60 side -1 at 0 m/s, hands, ends (97.6, -98.5, 280.3)
s 60 side +1 at 0 m/s, hands, ends (97.6, -98.5, 280.3)
s 60 side +1 at 0 m/s, keys, ends (111.0, -97.9, 265.0)
s 62 side -1 at 0 m/s, keys, ends (113.9, -97.7, 263.6)
s 62 side +1 at 0 m/s, hands, ends (98.7, -98.4, 277.4)
s 62 side +1 at 0 m/s, keys, ends (110.5, -98.0, 265.9)
s 64 side -1 at 0 m/s, keys, ends (114.9, -97.7, 264.0)
s 64 side +1 at 0 m/s, hands, ends (99.9, -98.3, 275.6)
s 64 side +1 at 0 m/s, keys, ends (114.1, -97.7, 264.3)
s 66 side -1 at 0 m/s, keys, ends (113.5, -97.3, 264.0)
s 66 side +1 at 0 m/s, hands, ends (101.2, -98.3, 273.9)
s 66 side +1 at 0 m/s, keys, ends (116.8, -97.9, 269.3)
s 68 side -1 at 0 m/s, keys, ends (114.5, -97.8, 263.6)
s 68 side +1 at 0 m/s, hands, ends (102.6, -98.2, 272.4)
s 68 side +1 at 0 m/s, keys, ends (117.5, -97.8, 267.6)
s 70 side -1 at 0 m/s, hands, ends (107.5, -98.4, 276.7)
s 70 side -1 at 0 m/s, keys, ends (114.6, -98.0, 263.8)
s 70 side +1 at 0 m/s, hands, ends (104.1, -98.2, 271.0)
s 70 side +1 at 0 m/s, keys, ends (113.2, -97.7, 264.2)
s 72 side -1 at 0 m/s, hands, ends (109.1, -98.3, 275.3)
s 72 side -1 at 0 m/s, keys, ends (116.1, -98.0, 264.9)
s 72 side +1 at 0 m/s, hands, ends (105.8, -98.2, 269.7)
s 72 side +1 at 0 m/s, keys, ends (117.8, -98.0, 267.2)
s 74 side -1 at 0 m/s, hands, ends (110.7, -98.3, 274.1)
s 74 side -1 at 0 m/s, keys, ends (115.5, -97.8, 263.7)
s 74 side +1 at 0 m/s, hands, ends (107.5, -98.1, 268.4)
s 74 side +1 at 0 m/s, keys, ends (117.3, -97.9, 268.0)
s 76 side -1 at 0 m/s, hands, ends (112.3, -98.3, 272.9)
s 76 side -1 at 0 m/s, keys, ends (115.8, -98.0, 264.5)
s 76 side +1 at 0 m/s, hands, ends (108.8, -98.1, 267.4)
s 76 side +1 at 0 m/s, keys, ends (117.1, -97.4, 268.6)
s 78 side -1 at 0 m/s, hands, ends (113.9, -98.2, 272.1)
s 78 side -1 at 0 m/s, keys, ends (114.9, -97.8, 263.9)
s 78 side +1 at 0 m/s, hands, ends (110.8, -98.1, 266.2)
s 78 side +1 at 0 m/s, keys, ends (117.4, -97.8, 268.1)
s 80 side -1 at 0 m/s, keys, ends (115.6, -98.0, 263.6)
s 80 side +1 at 0 m/s, hands, ends (112.5, -98.1, 265.3)
s 80 side +1 at 0 m/s, keys, ends (116.2, -97.6, 270.0)
```

## Every stuck ball: line 2 (old file)

### ring_tube_3, old file: 75 stayed
```
s -9 side -1 at 0 m/s, hands, ends (-30.9, -99.0, 306.1)
s -9 side -1 at 0 m/s, keys, ends (-28.5, -99.0, 303.7)
s -9 side +1 at 0 m/s, hands, ends (-42.8, -99.0, 317.6)
s -9 side +1 at 0 m/s, keys, ends (-45.2, -99.0, 319.9)
s -7 side -1 at 0 m/s, hands, ends (-31.7, -99.0, 304.2)
s -7 side -1 at 0 m/s, keys, ends (-28.7, -99.0, 303.6)
s -7 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 316.7)
s -7 side +1 at 0 m/s, keys, ends (-45.1, -99.0, 320.0)
s -3 side -1 at 0 m/s, hands, ends (-37.9, -99.0, 304.6)
s -3 side -1 at 5 m/s, hands, ends (-43.7, -99.0, 300.1)
s -3 side +1 at 0 m/s, hands, ends (-44.0, -99.0, 310.5)
s -1 side -1 at 0 m/s, hands, ends (-40.0, -99.0, 303.9)
s -1 side -1 at 5 m/s, hands, ends (-52.9, -99.1, 300.0)
s -1 side +1 at 0 m/s, hands, ends (-44.7, -99.0, 308.4)
s -1 side +1 at 5 m/s, hands, ends (-47.3, -99.0, 303.1)
s 1 side -1 at 0 m/s, hands, ends (-42.0, -99.0, 302.9)
s 1 side +1 at 0 m/s, hands, ends (-45.6, -99.0, 306.4)
s 1 side +1 at 5 m/s, hands, ends (-51.8, -99.0, 299.0)
s 3 side -1 at 0 m/s, hands, ends (-43.7, -99.0, 301.9)
s 3 side -1 at 5 m/s, keys, ends (-87.4, -96.5, 262.9)
s 3 side +1 at 0 m/s, hands, ends (-46.6, -99.0, 304.6)
s 3 side +1 at 5 m/s, hands, ends (-54.9, -98.9, 297.5)
s 5 side -1 at 0 m/s, hands, ends (-45.3, -99.0, 300.6)
s 5 side +1 at 0 m/s, hands, ends (-47.8, -99.0, 303.0)
s 5 side +1 at 5 m/s, hands, ends (-57.1, -98.9, 295.8)
s 7 side +1 at 0 m/s, hands, ends (-49.2, -99.0, 301.6)
s 7 side +1 at 5 m/s, hands, ends (-52.6, -99.0, 299.8)
s 9 side +1 at 0 m/s, hands, ends (-50.6, -99.0, 300.1)
s 11 side +1 at 0 m/s, hands, ends (-52.1, -99.0, 301.1)
s 13 side -1 at 0 m/s, hands, ends (-57.9, -98.8, 293.5)
s 15 side -1 at 0 m/s, hands, ends (-57.4, -98.9, 294.7)
s 17 side -1 at 0 m/s, hands, ends (-58.6, -98.8, 294.0)
s 17 side +1 at 0 m/s, hands, ends (-58.6, -98.8, 294.0)
s 17 side +1 at 5 m/s, hands, ends (-57.8, -98.9, 295.3)
s 17 side +1 at 15 m/s, hands, ends (-69.1, -98.5, 281.0)
s 19 side -1 at 0 m/s, hands, ends (-57.6, -98.9, 294.8)
s 19 side +1 at 0 m/s, hands, ends (-57.6, -98.9, 294.8)
s 19 side +1 at 0 m/s, keys, ends (-42.7, -97.3, 300.3)
s 19 side +1 at 5 m/s, hands, ends (-52.5, -98.8, 292.8)
along into the end at s 21, 3.5 m -1 at 5 m/s, keys, ends (-52.9, -96.8, 290.8)
along into the end at s 21, 3.5 m -1 at 15 m/s, hands, ends (-38.3, -99.0, 302.3)
s 35 side +1 at 5 m/s, hands, ends (-70.3, -98.5, 282.1)
s 37 side -1 at 0 m/s, hands, ends (-70.3, -98.3, 275.4)
s 37 side +1 at 0 m/s, hands, ends (-69.3, -98.5, 282.7)
s 39 side -1 at 0 m/s, hands, ends (-71.0, -98.3, 275.4)
s 39 side -1 at 0 m/s, keys, ends (-86.0, -98.0, 263.0)
s 41 side -1 at 0 m/s, hands, ends (-73.5, -98.3, 275.6)
s 43 side -1 at 0 m/s, hands, ends (-74.8, -98.4, 276.2)
s 43 side +1 at 0 m/s, hands, ends (-74.8, -98.4, 276.2)
along into the end at s 45, 1.0 m -1 at 5 m/s, hands, ends (-75.3, -98.3, 275.8)
along into the end at s 45, 3.5 m -1 at 5 m/s, hands, ends (-70.3, -98.3, 275.4)
s 59 side -1 at 0 m/s, hands, ends (-84.1, -98.1, 266.3)
s 59 side +1 at 0 m/s, hands, ends (-84.1, -98.1, 266.3)
s 61 side +1 at 0 m/s, hands, ends (-86.0, -98.1, 265.4)
s 63 side +1 at 0 m/s, hands, ends (-87.9, -98.0, 264.5)
s 65 side -1 at 0 m/s, hands, ends (-86.8, -97.8, 255.2)
s 67 side -1 at 0 m/s, hands, ends (-87.1, -97.8, 255.0)
s 69 side -1 at 0 m/s, hands, ends (-88.8, -97.7, 253.6)
s 69 side -1 at 5 m/s, hands, ends (-99.2, -97.4, 242.2)
s 71 side -1 at 0 m/s, hands, ends (-90.3, -97.7, 252.3)
s 71 side -1 at 5 m/s, hands, ends (-103.1, -97.3, 238.1)
s 73 side -1 at 0 m/s, hands, ends (-91.4, -97.7, 251.1)
s 75 side -1 at 0 m/s, hands, ends (-92.8, -97.6, 249.6)
s 77 side -1 at 0 m/s, hands, ends (-94.2, -97.6, 248.1)
s 79 side -1 at 0 m/s, hands, ends (-95.6, -97.5, 246.6)
s 81 side -1 at 0 m/s, hands, ends (-97.0, -97.5, 245.1)
s 83 side -1 at 0 m/s, hands, ends (-98.4, -97.5, 243.6)
s 85 side -1 at 0 m/s, hands, ends (-99.8, -97.4, 242.2)
s 87 side -1 at 0 m/s, hands, ends (-101.2, -97.4, 240.7)
s 89 side -1 at 0 m/s, hands, ends (-102.5, -97.3, 239.2)
s 91 side -1 at 0 m/s, hands, ends (-103.7, -97.3, 238.0)
s 93 side -1 at 0 m/s, hands, ends (-104.4, -97.3, 237.2)
s 95 side -1 at 0 m/s, hands, ends (-106.1, -97.2, 235.5)
s 97 side -1 at 0 m/s, hands, ends (-107.9, -97.2, 234.0)
s 99 side -1 at 0 m/s, hands, ends (-109.3, -97.2, 233.0)
```

### ring_tube_1, old file: 117 stayed
```
s -3 side -1 at 0 m/s, hands, ends (-57.0, -99.0, 353.6)
s -3 side -1 at 5 m/s, hands, ends (-61.4, -99.0, 356.5)
s -3 side +1 at 0 m/s, hands, ends (-53.1, -99.0, 366.8)
s -3 side +1 at 5 m/s, hands, ends (-60.0, -99.0, 365.2)
s -1 side -1 at 0 m/s, hands, ends (-57.2, -99.0, 354.0)
s -1 side -1 at 5 m/s, hands, ends (-63.6, -99.0, 358.2)
s -1 side +1 at 0 m/s, hands, ends (-55.1, -99.0, 365.8)
s -1 side +1 at 5 m/s, hands, ends (-62.7, -99.0, 364.0)
s 1 side -1 at 0 m/s, hands, ends (-58.9, -99.0, 355.6)
s 1 side -1 at 5 m/s, hands, ends (-67.8, -99.0, 359.1)
s 1 side +1 at 0 m/s, hands, ends (-57.3, -99.0, 364.9)
s 1 side +1 at 5 m/s, hands, ends (-66.8, -99.0, 365.1)
s 3 side -1 at 0 m/s, hands, ends (-60.7, -99.0, 356.9)
s 3 side -1 at 5 m/s, hands, ends (-71.4, -99.0, 359.8)
s 3 side +1 at 0 m/s, hands, ends (-59.4, -99.0, 364.3)
s 3 side +1 at 5 m/s, hands, ends (-69.2, -99.0, 366.0)
s 5 side -1 at 0 m/s, hands, ends (-62.6, -99.0, 357.7)
s 5 side +1 at 0 m/s, hands, ends (-61.5, -99.0, 364.1)
s 7 side -1 at 0 m/s, hands, ends (-64.5, -99.0, 358.3)
s 7 side -1 at 5 m/s, hands, ends (-75.9, -99.0, 360.7)
s 7 side +1 at 0 m/s, hands, ends (-63.5, -99.0, 364.2)
s 9 side -1 at 0 m/s, hands, ends (-66.5, -99.0, 358.7)
s 9 side -1 at 5 m/s, hands, ends (-78.4, -99.0, 361.9)
s 9 side +1 at 0 m/s, hands, ends (-65.4, -99.0, 364.8)
s 11 side -1 at 0 m/s, hands, ends (-68.4, -99.0, 359.3)
s 11 side +1 at 0 m/s, hands, ends (-67.3, -99.0, 365.4)
s 13 side -1 at 0 m/s, hands, ends (-70.3, -99.0, 360.1)
s 13 side +1 at 0 m/s, hands, ends (-69.3, -99.0, 366.0)
s 15 side -1 at 0 m/s, hands, ends (-72.2, -99.0, 361.0)
s 15 side -1 at 25 m/s, keys, ends (-119.9, -98.0, 374.5)
s 17 side -1 at 0 m/s, hands, ends (-74.0, -99.0, 362.0)
s 19 side -1 at 0 m/s, hands, ends (-75.8, -99.0, 363.4)
s 19 side +1 at 0 m/s, hands, ends (-75.8, -99.0, 363.4)
s 21 side -1 at 0 m/s, hands, ends (-77.8, -99.0, 363.7)
s 21 side +1 at 0 m/s, hands, ends (-77.8, -99.0, 363.7)
s 23 side -1 at 0 m/s, hands, ends (-79.8, -99.0, 364.1)
s 23 side -1 at 15 m/s, keys, ends (-49.5, -97.3, 371.6)
s 23 side +1 at 0 m/s, hands, ends (-79.8, -99.0, 364.1)
along into the end at s 25, 1.0 m -1 at 5 m/s, hands, ends (-71.3, -99.0, 360.6)
along into the end at s 25, 3.5 m -1 at 5 m/s, hands, ends (-68.1, -99.0, 358.4)
along into the end at s 25, 1.0 m +1 at 5 m/s, hands, ends (-77.9, -99.0, 365.0)
s 33 side -1 at 0 m/s, hands, ends (-89.6, -99.0, 365.8)
s 33 side +1 at 0 m/s, hands, ends (-89.6, -99.0, 365.8)
along into the end at s 33, 3.5 m -1 at 15 m/s, keys, ends (-101.4, -97.0, 364.2)
s 35 side -1 at 0 m/s, hands, ends (-91.6, -99.0, 366.1)
s 35 side -1 at 0 m/s, keys, ends (-46.7, -97.4, 371.6)
s 35 side -1 at 5 m/s, keys, ends (-118.1, -98.3, 373.8)
s 35 side +1 at 0 m/s, hands, ends (-91.6, -99.0, 366.1)
s 35 side +1 at 5 m/s, hands, ends (-91.3, -99.0, 365.6)
s 37 side +1 at 0 m/s, hands, ends (-93.3, -99.0, 368.2)
s 37 side +1 at 5 m/s, hands, ends (-92.7, -99.0, 368.7)
s 39 side -1 at 0 m/s, hands, ends (-96.1, -99.0, 363.6)
s 39 side +1 at 0 m/s, hands, ends (-95.0, -99.0, 370.0)
s 39 side +1 at 5 m/s, hands, ends (-93.7, -99.0, 370.2)
s 41 side -1 at 0 m/s, hands, ends (-97.8, -99.0, 365.5)
s 41 side -1 at 0 m/s, keys, ends (-114.7, -98.4, 373.8)
s 43 side -1 at 0 m/s, hands, ends (-99.5, -99.0, 367.5)
s 43 side +1 at 0 m/s, hands, ends (-99.5, -99.0, 367.5)
s 45 side -1 at 0 m/s, hands, ends (-101.4, -99.0, 367.9)
s 45 side +1 at 0 m/s, hands, ends (-101.4, -99.0, 367.9)
along into the end at s 47, 1.0 m -1 at 5 m/s, hands, ends (-98.8, -99.0, 365.7)
along into the end at s 47, 1.0 m +1 at 5 m/s, hands, ends (-101.2, -99.0, 368.8)
along into the end at s 47, 1.0 m +1 at 25 m/s, hands, ends (-120.0, -99.0, 373.8)
s 55 side -1 at 0 m/s, hands, ends (-111.3, -99.0, 369.6)
s 55 side +1 at 0 m/s, hands, ends (-111.3, -99.0, 369.6)
along into the end at s 55, 1.0 m +1 at 5 m/s, hands, ends (-122.7, -99.0, 375.5)
along into the end at s 55, 3.5 m +1 at 5 m/s, hands, ends (-122.8, -99.0, 375.3)
s 57 side -1 at 0 m/s, hands, ends (-113.3, -99.0, 370.0)
s 57 side +1 at 0 m/s, hands, ends (-113.3, -99.0, 370.0)
s 57 side +1 at 5 m/s, hands, ends (-114.4, -99.0, 369.5)
s 59 side -1 at 0 m/s, hands, ends (-115.2, -99.0, 370.3)
s 59 side -1 at 5 m/s, hands, ends (-122.9, -99.0, 368.2)
s 59 side +1 at 0 m/s, hands, ends (-115.2, -99.0, 370.3)
s 59 side +1 at 5 m/s, hands, ends (-116.3, -99.0, 372.2)
s 61 side -1 at 5 m/s, hands, ends (-122.9, -99.0, 368.2)
s 61 side -1 at 15 m/s, hands, ends (-122.9, -99.0, 368.2)
s 61 side -1 at 25 m/s, hands, ends (-122.9, -99.0, 368.2)
s 61 side +1 at 0 m/s, hands, ends (-117.0, -99.0, 371.6)
s 61 side +1 at 5 m/s, hands, ends (-118.2, -99.0, 373.8)
s 63 side -1 at 5 m/s, hands, ends (-122.9, -99.0, 368.2)
s 63 side -1 at 15 m/s, hands, ends (-122.9, -99.0, 368.2)
s 63 side -1 at 25 m/s, hands, ends (-122.9, -99.0, 368.2)
s 63 side +1 at 0 m/s, hands, ends (-118.9, -99.0, 372.7)
s 63 side +1 at 5 m/s, hands, ends (-121.1, -99.0, 375.1)
s 63 side +1 at 15 m/s, keys, ends (-99.0, -97.2, 364.4)
s 65 side -1 at 0 m/s, hands, ends (-121.8, -99.0, 367.7)
s 65 side -1 at 15 m/s, hands, ends (-122.9, -99.0, 368.2)
s 65 side -1 at 25 m/s, hands, ends (-122.9, -99.0, 368.2)
s 65 side +1 at 0 m/s, hands, ends (-120.7, -99.0, 373.6)
s 67 side -1 at 5 m/s, hands, ends (-122.9, -99.0, 368.1)
s 67 side -1 at 15 m/s, hands, ends (-122.9, -99.0, 368.2)
s 67 side -1 at 25 m/s, hands, ends (-122.9, -99.0, 368.2)
s 67 side +1 at 0 m/s, hands, ends (-122.6, -99.0, 374.4)
s 67 side +1 at 5 m/s, hands, ends (-122.7, -99.0, 374.8)
s 69 side -1 at 0 m/s, hands, ends (-125.6, -99.0, 368.9)
s 69 side -1 at 5 m/s, hands, ends (-138.2, -99.0, 371.2)
s 69 side +1 at 0 m/s, hands, ends (-124.5, -99.0, 375.0)
s 69 side +1 at 5 m/s, hands, ends (-122.9, -99.0, 374.6)
s 71 side -1 at 0 m/s, hands, ends (-127.6, -99.0, 369.4)
s 71 side -1 at 5 m/s, hands, ends (-139.0, -99.0, 371.4)
s 71 side +1 at 0 m/s, hands, ends (-126.5, -99.0, 375.4)
s 73 side -1 at 0 m/s, hands, ends (-129.5, -99.0, 369.8)
s 73 side +1 at 0 m/s, hands, ends (-128.5, -99.0, 375.7)
s 75 side -1 at 0 m/s, hands, ends (-131.5, -99.0, 370.1)
s 75 side +1 at 0 m/s, hands, ends (-130.5, -99.0, 376.1)
s 77 side -1 at 0 m/s, hands, ends (-133.5, -99.0, 370.5)
s 77 side +1 at 0 m/s, hands, ends (-132.4, -99.0, 376.4)
s 79 side -1 at 0 m/s, hands, ends (-135.3, -99.0, 371.1)
s 79 side -1 at 5 m/s, hands, ends (-138.6, -99.0, 370.6)
s 79 side +1 at 0 m/s, hands, ends (-134.4, -99.0, 376.5)
s 79 side +1 at 5 m/s, hands, ends (-137.3, -99.0, 378.0)
along into the end at s 81, 1.0 m -1 at 5 m/s, hands, ends (-128.8, -99.0, 369.2)
along into the end at s 81, 3.5 m -1 at 5 m/s, hands, ends (-128.8, -99.0, 369.2)
along into the end at s 81, 1.0 m +1 at 5 m/s, hands, ends (-127.6, -99.0, 376.0)
along into the end at s 81, 1.0 m +1 at 15 m/s, hands, ends (-100.3, -99.0, 371.7)
along into the end at s 81, 3.5 m +1 at 5 m/s, hands, ends (-127.6, -99.0, 376.0)
along into the end at s 81, 3.5 m +1 at 15 m/s, hands, ends (-100.3, -99.0, 371.7)
```
