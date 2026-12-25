import not clean

# Heavy machine tests (in progress)

Test only, nothing repaired. The second import pass crashed (SIGABRT, no stamp); all 1801 declared import outputs exist at `536aa6d4d0`.
The native `horde_stepper` library does not load here (needs GLIBC 2.43): crowds ran on the script path.

## Runs

### 536aa6d4d0 enemy_plated_brute_asset: green
`enemy_plated_brute_asset_test: PASS` · exit 0 · 31 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 horde_roster: green
`horde_roster_test: PASS (37 checks)` · exit 0 · 36 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 enemy_plated_brute_windup: RED
`enemy_plated_brute_windup_test: FAIL (6 of 91 checks)` · exit 1 · 67 s · SCRIPT ERROR lines: 0
```
[60 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[60 Hz continuous commit] root turn 0.918, largest turn 0.208, final 0.106 rad, floor false -> FAIL
[90 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[90 Hz continuous commit] root turn 0.954, largest turn 0.276, final 0.133 rad, floor false -> FAIL
[120 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[120 Hz continuous commit] root turn 0.963, largest turn 0.310, final 0.137 rad, floor false -> FAIL
```

### 536aa6d4d0 impact_families: RED
`impact_families_test: FAIL (2 of 47 checks)` · exit 1 · 38 s · SCRIPT ERROR lines: 0
```
[the Warden sheds its own collar on a posture break]  -> FAIL
[the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
```

### 536aa6d4d0 enemy_ground_contact: RED
`enemy_ground_contact_test: FAIL (1 of 21 checks)` · exit 1 · 76 s · SCRIPT ERROR lines: 0
```
[hooker stands on the flat] hooker on the flat: sinks 0.90 m, floats 0.01 m -> FAIL
```

### 536aa6d4d0 plate_cue: green
`plate_cue_test: PASS` · exit 0 · 33 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 machine_slope: RED
`machine_slope_test: FAIL (1 of 90 checks)` · exit 1 · 69 s · SCRIPT ERROR lines: 60
```
[plated_brute on 30 degrees, looking across is hit where it is drawn] SlamPadRight, 0.90 m, on the level -0.05 m, it leans 0.58 m, and 0.00 m under its hull -> FAIL
60 x SCRIPT ERROR: Invalid access to property or key '(a vector)' on a base object of type 'Dictionary'. at: _compare (res://tests/machine_slope_test.gd:103)
```

### 536aa6d4d0 status_marks: green
`status_marks_test: PASS` · exit 0 · 37 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 tom2_status_transforms: green
`tom2_status_transforms_test: PASS` · exit 0 · 34 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 enemy_clips: RED
`enemy_clips_test: FAIL (2 of 380 checks)` · exit 1 · 57 s · SCRIPT ERROR lines: 0
```
[seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
[planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
```

### 536aa6d4d0 off_shift: green
`off_shift_test: PASS (114 checks)` · exit 0 · 159 s · SCRIPT ERROR lines: 0
