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

Lines 2 to 4: not run yet.
