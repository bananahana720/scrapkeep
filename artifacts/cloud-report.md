import not clean

# Heavy machine tests

Test only, nothing repaired. Red: 9 of 18 on `536aa6d4d0`, 7 of 18 on `b8fb57f77b`. Control `a8c9dc8bd3`.

**Read first:** `machine_slope` checks far less than it seems, on both commits. Line 174 does not overwrite the `way` that the contact measurement already set, so line 103 errors (60 SCRIPT ERRORs) and stops. For 10 machine kinds only "lies along it" runs. It is not on the control. The plated brute red is 0.90 m on `536`, 0.82 m on `b8fb` (limit 0.63 m).

Against the control:
- Same lines on all three: `impact_families`, `enemy_clips`, `enemy_body_cues`, `trough_wreck`, two `machine_bodies` lines.
- `enemy_plated_brute_windup`: same six checks on all three, some numbers differ.
- `536` only, new: two `machine_bodies` "fights exactly as the body it replaced" lines.
- `536` `enemy_contact_fit`: same 14 lines as control. Green on `b8fb`.
- `536` `enemy_ground_contact`: `hooker` sinks 0.90 m, control 0.76 m. Green on `b8fb`.

Several test files differ between these commits, so a line that disappears may be a changed test.

**Not proven:** the native crowd library does not load here (GLIBC 2.43), so crowds ran on the script path. Nothing was seen on a screen: the plated brute and machines on slopes need eyes. Tests new on `b8fb` but not on the list were not run.

**Also:** the second import pass crashed (SIGABRT) at `536`; all 1801 declared outputs existed. The other two imports were clean. `b8fb` lacks `machine_stand_still_test.gd.uid`.

## Runs

### 536aa6d4d0 enemy_plated_brute_asset: green
`enemy_plated_brute_asset_test: PASS` · exit 0 · 31 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 horde_roster: green
`horde_roster_test: PASS (37 checks)` · exit 0 · 36 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 enemy_plated_brute_windup: RED
`enemy_plated_brute_windup_test: FAIL (6 of 91 checks)` · exit 1 · 67 s · SCRIPT ERROR lines: 0
```
[same] [60 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same] [60 Hz continuous commit] root turn 0.918, largest turn 0.208, final 0.106 rad, floor false -> FAIL
[same] [90 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same check, other numbers] [90 Hz continuous commit] root turn 0.954, largest turn 0.276, final 0.133 rad, floor false -> FAIL
[same] [120 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same check, other numbers] [120 Hz continuous commit] root turn 0.963, largest turn 0.310, final 0.137 rad, floor false -> FAIL
```

### 536aa6d4d0 impact_families: RED
`impact_families_test: FAIL (2 of 47 checks)` · exit 1 · 38 s · SCRIPT ERROR lines: 0
```
[same] [the Warden sheds its own collar on a posture break]  -> FAIL
[same] [the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
```

### 536aa6d4d0 enemy_ground_contact: RED
`enemy_ground_contact_test: FAIL (1 of 21 checks)` · exit 1 · 76 s · SCRIPT ERROR lines: 0
```
[same check, other numbers] [hooker stands on the flat] hooker on the flat: sinks 0.90 m, floats 0.01 m -> FAIL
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
[same] [seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
[same] [planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
```

### 536aa6d4d0 off_shift: green
`off_shift_test: PASS (114 checks)` · exit 0 · 159 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 enemy_contact_fit: RED
`enemy_contact_fit_test: FAIL (14 of 223 checks)` · exit 1 · 44 s · SCRIPT ERROR lines: 0
```
[same] [chaser rolling contact] worst 0.494 m, drawn/solid 2.018/1.998 2.218/1.998 2.022/1.998 2.389/1.998 2.492/1.998 2.389/1.998 2.022/1.998 2.218/1.998 -> FAIL
[same] [mag_trapper rolling contact] worst 2.457 m, drawn/solid 2.710/3.999 2.473/3.365 2.134/1.824 3.234/1.798 4.255/1.798 3.234/1.798 2.134/1.824 2.473/3.365 -> FAIL
[same] [hooker rolling contact] worst 1.715 m, drawn/solid 2.492/1.798 2.374/1.798 1.967/1.798 2.292/1.798 3.513/1.798 2.292/1.798 1.967/2.178 2.659/1.798 -> FAIL
[same] [ramp_flipper rolling contact] worst 1.214 m, drawn/solid 3.012/1.798 2.446/1.798 2.780/1.798 2.789/1.798 2.194/1.798 2.789/1.798 2.780/1.798 2.446/1.798 -> FAIL
[same] [drill_crew rolling contact] worst 0.875 m, drawn/solid 2.330/2.060 2.427/2.517 2.064/2.108 2.389/2.791 5.247/4.373 2.389/2.791 2.064/2.108 2.427/2.517 -> FAIL
[same] [lamp_swarm rolling contact] worst 0.661 m, drawn/solid 2.459/1.798 1.436/1.798 2.288/1.798 1.980/1.798 1.431/1.798 1.846/1.798 1.440/1.798 1.574/1.798 -> FAIL
[same] [mag_trapper crew rolling contact] worst 3.229 m, drawn/solid 3.293/5.045 2.982/4.042 2.539/2.077 3.797/2.077 5.306/2.077 3.797/2.077 2.539/2.077 2.982/4.042 -> FAIL
[same] [mag_trapper leader rolling contact] worst 3.921 m, drawn/solid 4.009/6.296 3.615/4.780 3.042/2.398 3.825/2.398 6.319/2.398 3.825/2.398 3.042/2.398 3.615/4.780 -> FAIL
[same] [hooker crew rolling contact] worst 1.844 m, drawn/solid 2.635/1.879 2.503/1.879 2.042/1.879 2.431/1.879 3.724/1.879 2.431/1.879 2.042/2.297 2.780/1.879 -> FAIL
[same] [hooker leader rolling contact] worst 1.931 m, drawn/solid 3.371/2.262 3.368/2.262 2.468/2.262 3.152/2.262 4.192/2.262 3.152/2.262 2.334/2.793 3.378/2.262 -> FAIL
[same] [drill_crew crew rolling contact] worst 1.378 m, drawn/solid 2.714/2.429 3.040/3.048 2.383/2.497 2.914/3.400 6.694/5.316 2.914/3.400 2.383/2.497 3.040/3.048 -> FAIL
[same] [drill_crew leader rolling contact] worst 3.543 m, drawn/solid 3.246/2.835 3.779/3.667 2.712/2.925 3.612/4.093 8.358/4.815 3.612/4.093 2.712/2.925 3.779/3.667 -> FAIL
[same] [prop_crew crew rolling contact] worst 0.283 m, drawn/solid 1.820/1.958 2.541/5.606 2.143/1.994 2.675/2.391 1.820/1.996 2.675/2.391 2.143/1.994 2.541/5.606 -> FAIL
[same] [prop_crew leader rolling contact] worst 0.487 m, drawn/solid 2.097/2.189 3.075/6.674 2.517/2.244 3.226/2.739 2.097/2.244 3.226/2.739 2.517/2.244 3.075/6.674 -> FAIL
```

### 536aa6d4d0 enemy_body_cues: RED
`enemy_body_cues_test: FAIL (3 of 27 checks)` · exit 1 · 36 s · SCRIPT ERROR lines: 0
```
[same] [BC-1 chaser wind-up wears will_break] emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0) -> FAIL
[same] [BC-1 chaser cue pulses as the row says] row motion pulse, swung false -> FAIL
[same] [BC-1 chaser break wears interrupted] state recover, emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0), row shape star -> FAIL
```

### 536aa6d4d0 machine_pieces: green
`machine_pieces_test: PASS (86 checks)` · exit 0 · 115 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 contact_order: green
`contact_order_test: PASS` · exit 0 · 36 s · SCRIPT ERROR lines: 0

### 536aa6d4d0 machine_bodies: RED
`machine_bodies_test: FAIL (4 of 241 checks)` · exit 1 · 367 s · SCRIPT ERROR lines: 0
```
[same] [the nearest 12 of 28 are drawn whole]  -> FAIL
[same] [all of them take up a new pose within a second] 1 stood frozen -> FAIL
[new] [burrower fights exactly as the body it replaced] tick 0: [(14.98479, 58.51823, -160.6811), (-0.122611, 0.0, -2.246657), [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0), O: (14.98479, 58.51823, -160.6811)], 0, 1, {  }, "", 1.0, 0.8, 1.1, 1.4] versus [(14.98479, 58.51823, -160.6811), (-0.122577, 0.0, -2.246659), [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0), O: (14.98479, 58.51823, -160.6811)], 0, 1, {  }, "", 1.0, 0.8, 1.1, 1.4] -> FAIL
[new] [prop_crew fights exactly as the body it replaced] tick 0: [(8.899263, 61.18326, -159.9999), (-2.014639, 0.0, 0.009398), [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0), O: (8.899263, 61.18326, -159.9999)], 4, 1, {  }, "", 1.0, 0.8, 1.1, 1.3] versus [(8.899263, 61.18326, -159.9999), (-2.014639, 0.0, 0.009394), [X: (1.0, 0.0, 0.0), Y: (0.0, 1.0, 0.0), Z: (0.0, 0.0, 1.0), O: (8.899263, 61.18326, -159.9999)], 4, 1, {  }, "", 1.0, 0.8, 1.1, 1.3] -> FAIL
```

### 536aa6d4d0 trough_wreck: RED
`trough_wreck_test: FAIL (1 of 162 checks)` · exit 1 · 135 s · SCRIPT ERROR lines: 0
```
[same] [span 9 half 1, 25 m/s: no piece of the trough stops the ball] ["Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body"] -> FAIL
```

### 536aa6d4d0 attack_budget: green
`attack_budget_test: PASS (24 checks)` · exit 0 · 173 s · SCRIPT ERROR lines: 0

### b8fb57f77b enemy_ground_contact: green
`enemy_ground_contact_test: PASS (21 checks)` · exit 0 · 79 s · SCRIPT ERROR lines: 0
```
[gone] [hooker stands on the flat] hooker on the flat: sinks 0.76 m, floats 0.01 m -> FAIL
```

### b8fb57f77b enemy_plated_brute_asset: green
`enemy_plated_brute_asset_test: PASS` · exit 0 · 33 s · SCRIPT ERROR lines: 0

### b8fb57f77b machine_pieces: green
`machine_pieces_test: PASS (93 checks)` · exit 0 · 121 s · SCRIPT ERROR lines: 0

### b8fb57f77b off_shift: green
`off_shift_test: PASS (114 checks)` · exit 0 · 161 s · SCRIPT ERROR lines: 0

### b8fb57f77b horde_roster: green
`horde_roster_test: PASS (37 checks)` · exit 0 · 44 s · SCRIPT ERROR lines: 0

### b8fb57f77b enemy_plated_brute_windup: RED
`enemy_plated_brute_windup_test: FAIL (6 of 91 checks)` · exit 1 · 73 s · SCRIPT ERROR lines: 0
```
[same] [60 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same] [60 Hz continuous commit] root turn 0.918, largest turn 0.208, final 0.106 rad, floor false -> FAIL
[same] [90 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same check, other numbers] [90 Hz continuous commit] root turn 0.954, largest turn 0.204, final 0.133 rad, floor false -> FAIL
[same] [120 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[same check, other numbers] [120 Hz continuous commit] root turn 0.935, largest turn 0.192, final 0.109 rad, floor false -> FAIL
```

### b8fb57f77b impact_families: RED
`impact_families_test: FAIL (2 of 47 checks)` · exit 1 · 42 s · SCRIPT ERROR lines: 0
```
[same] [the Warden sheds its own collar on a posture break]  -> FAIL
[same] [the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
```

### b8fb57f77b plate_cue: green
`plate_cue_test: PASS` · exit 0 · 38 s · SCRIPT ERROR lines: 0

### b8fb57f77b status_marks: green
`status_marks_test: PASS` · exit 0 · 50 s · SCRIPT ERROR lines: 0

### b8fb57f77b machine_slope: RED
`machine_slope_test: FAIL (1 of 120 checks)` · exit 1 · 90 s · SCRIPT ERROR lines: 60
```
[plated_brute on 30 degrees, looking across is hit where it is drawn] SlamPadRight, 0.82 m, on the level -0.05 m, it leans 0.58 m, and 0.00 m under its hull -> FAIL
60 x SCRIPT ERROR: Invalid access to property or key '(a vector)' on a base object of type 'Dictionary'. at: _compare (res://tests/machine_slope_test.gd:103)
```

### b8fb57f77b tom2_status_transforms: green
`tom2_status_transforms_test: PASS` · exit 0 · 43 s · SCRIPT ERROR lines: 0

### b8fb57f77b enemy_contact_fit: green
`enemy_contact_fit_test: PASS (231 checks)` · exit 0 · 49 s · SCRIPT ERROR lines: 0
```
[gone] [chaser rolling contact] worst 0.494 m, drawn/solid 2.018/1.998 2.218/1.998 2.022/1.998 2.389/1.998 2.492/1.998 2.389/1.998 2.022/1.998 2.218/1.998 -> FAIL
[gone] [mag_trapper rolling contact] worst 2.457 m, drawn/solid 2.710/3.999 2.473/3.365 2.134/1.824 3.234/1.798 4.255/1.798 3.234/1.798 2.134/1.824 2.473/3.365 -> FAIL
[gone] [hooker rolling contact] worst 1.715 m, drawn/solid 2.492/1.798 2.374/1.798 1.967/1.798 2.292/1.798 3.513/1.798 2.292/1.798 1.967/2.178 2.659/1.798 -> FAIL
[gone] [ramp_flipper rolling contact] worst 1.214 m, drawn/solid 3.012/1.798 2.446/1.798 2.780/1.798 2.789/1.798 2.194/1.798 2.789/1.798 2.780/1.798 2.446/1.798 -> FAIL
[gone] [drill_crew rolling contact] worst 0.875 m, drawn/solid 2.330/2.060 2.427/2.517 2.064/2.108 2.389/2.791 5.247/4.373 2.389/2.791 2.064/2.108 2.427/2.517 -> FAIL
[gone] [lamp_swarm rolling contact] worst 0.661 m, drawn/solid 2.459/1.798 1.436/1.798 2.288/1.798 1.980/1.798 1.431/1.798 1.846/1.798 1.440/1.798 1.574/1.798 -> FAIL
[gone] [mag_trapper crew rolling contact] worst 3.229 m, drawn/solid 3.293/5.045 2.982/4.042 2.539/2.077 3.797/2.077 5.306/2.077 3.797/2.077 2.539/2.077 2.982/4.042 -> FAIL
[gone] [mag_trapper leader rolling contact] worst 3.921 m, drawn/solid 4.009/6.296 3.615/4.780 3.042/2.398 3.825/2.398 6.319/2.398 3.825/2.398 3.042/2.398 3.615/4.780 -> FAIL
[gone] [hooker crew rolling contact] worst 1.844 m, drawn/solid 2.635/1.879 2.503/1.879 2.042/1.879 2.431/1.879 3.724/1.879 2.431/1.879 2.042/2.297 2.780/1.879 -> FAIL
[gone] [hooker leader rolling contact] worst 1.931 m, drawn/solid 3.371/2.262 3.368/2.262 2.468/2.262 3.152/2.262 4.192/2.262 3.152/2.262 2.334/2.793 3.378/2.262 -> FAIL
[gone] [drill_crew crew rolling contact] worst 1.378 m, drawn/solid 2.714/2.429 3.040/3.048 2.383/2.497 2.914/3.400 6.694/5.316 2.914/3.400 2.383/2.497 3.040/3.048 -> FAIL
[gone] [drill_crew leader rolling contact] worst 3.543 m, drawn/solid 3.246/2.835 3.779/3.667 2.712/2.925 3.612/4.093 8.358/4.815 3.612/4.093 2.712/2.925 3.779/3.667 -> FAIL
[gone] [prop_crew crew rolling contact] worst 0.283 m, drawn/solid 1.820/1.958 2.541/5.606 2.143/1.994 2.675/2.391 1.820/1.996 2.675/2.391 2.143/1.994 2.541/5.606 -> FAIL
[gone] [prop_crew leader rolling contact] worst 0.487 m, drawn/solid 2.097/2.189 3.075/6.674 2.517/2.244 3.226/2.739 2.097/2.244 3.226/2.739 2.517/2.244 3.075/6.674 -> FAIL
```

### b8fb57f77b enemy_clips: RED
`enemy_clips_test: FAIL (2 of 380 checks)` · exit 1 · 64 s · SCRIPT ERROR lines: 0
```
[same] [seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
[same] [planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
```

### b8fb57f77b machine_bodies: RED
`machine_bodies_test: FAIL (2 of 258 checks)` · exit 1 · 427 s · SCRIPT ERROR lines: 0
```
[same] [the nearest 12 of 28 are drawn whole]  -> FAIL
[same] [all of them take up a new pose within a second] 1 stood frozen -> FAIL
```

### b8fb57f77b enemy_body_cues: RED
`enemy_body_cues_test: FAIL (3 of 27 checks)` · exit 1 · 40 s · SCRIPT ERROR lines: 0
```
[same] [BC-1 chaser wind-up wears will_break] emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0) -> FAIL
[same] [BC-1 chaser cue pulses as the row says] row motion pulse, swung false -> FAIL
[same] [BC-1 chaser break wears interrupted] state recover, emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0), row shape star -> FAIL
```

### b8fb57f77b contact_order: green
`contact_order_test: PASS` · exit 0 · 42 s · SCRIPT ERROR lines: 0

### b8fb57f77b trough_wreck: RED
`trough_wreck_test: FAIL (1 of 162 checks)` · exit 1 · 138 s · SCRIPT ERROR lines: 0
```
[same] [span 9 half 1, 25 m/s: no piece of the trough stops the ball] ["Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body"] -> FAIL
```

### b8fb57f77b attack_budget: green
`attack_budget_test: PASS (24 checks)` · exit 0 · 176 s · SCRIPT ERROR lines: 0

### a8c9dc8bd3 impact_families: RED
`impact_families_test: FAIL (2 of 47 checks)` · exit 1 · 45 s · SCRIPT ERROR lines: 0
```
[the Warden sheds its own collar on a posture break]  -> FAIL
[the falling roof keeps its warning while the crew sheds its tools]  -> FAIL
```

### a8c9dc8bd3 enemy_plated_brute_windup: RED
`enemy_plated_brute_windup_test: FAIL (6 of 79 checks)` · exit 1 · 64 s · SCRIPT ERROR lines: 0
```
[60 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[60 Hz continuous commit] root turn 0.918, largest turn 0.208, final 0.106 rad, floor false -> FAIL
[90 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[90 Hz continuous commit] root turn 1.204, largest turn 0.380, final 0.383 rad, floor false -> FAIL
[120 Hz stripes clear the fists at contact, outer flash remains] inf -> FAIL
[120 Hz continuous commit] root turn 0.976, largest turn 0.316, final 0.150 rad, floor false -> FAIL
```

### a8c9dc8bd3 enemy_ground_contact: RED
`enemy_ground_contact_test: FAIL (1 of 21 checks)` · exit 1 · 75 s · SCRIPT ERROR lines: 0
```
[hooker stands on the flat] hooker on the flat: sinks 0.76 m, floats 0.01 m -> FAIL
```

### a8c9dc8bd3 enemy_clips: RED
`enemy_clips_test: FAIL (2 of 380 checks)` · exit 1 · 64 s · SCRIPT ERROR lines: 0
```
[seated clip enemy skips double WindupPoses transform] clips=true wound=false tilted=false -> FAIL
[planted control: unseated enemy tilts via WindupPoses] clips=true wound=false tilted=false -> FAIL
```

### a8c9dc8bd3 enemy_body_cues: RED
`enemy_body_cues_test: FAIL (3 of 27 checks)` · exit 1 · 42 s · SCRIPT ERROR lines: 0
```
[BC-1 chaser wind-up wears will_break] emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0) -> FAIL
[BC-1 chaser cue pulses as the row says] row motion pulse, swung false -> FAIL
[BC-1 chaser break wears interrupted] state recover, emission (0.0, 0.0, 0.0, 1.0), row colour (0.5451, 0.9412, 0.8275, 1.0), row shape star -> FAIL
```

### a8c9dc8bd3 enemy_contact_fit: RED
`enemy_contact_fit_test: FAIL (14 of 223 checks)` · exit 1 · 53 s · SCRIPT ERROR lines: 0
```
[chaser rolling contact] worst 0.494 m, drawn/solid 2.018/1.998 2.218/1.998 2.022/1.998 2.389/1.998 2.492/1.998 2.389/1.998 2.022/1.998 2.218/1.998 -> FAIL
[mag_trapper rolling contact] worst 2.457 m, drawn/solid 2.710/3.999 2.473/3.365 2.134/1.824 3.234/1.798 4.255/1.798 3.234/1.798 2.134/1.824 2.473/3.365 -> FAIL
[hooker rolling contact] worst 1.715 m, drawn/solid 2.492/1.798 2.374/1.798 1.967/1.798 2.292/1.798 3.513/1.798 2.292/1.798 1.967/2.178 2.659/1.798 -> FAIL
[ramp_flipper rolling contact] worst 1.214 m, drawn/solid 3.012/1.798 2.446/1.798 2.780/1.798 2.789/1.798 2.194/1.798 2.789/1.798 2.780/1.798 2.446/1.798 -> FAIL
[drill_crew rolling contact] worst 0.875 m, drawn/solid 2.330/2.060 2.427/2.517 2.064/2.108 2.389/2.791 5.247/4.373 2.389/2.791 2.064/2.108 2.427/2.517 -> FAIL
[lamp_swarm rolling contact] worst 0.661 m, drawn/solid 2.459/1.798 1.436/1.798 2.288/1.798 1.980/1.798 1.431/1.798 1.846/1.798 1.440/1.798 1.574/1.798 -> FAIL
[mag_trapper crew rolling contact] worst 3.229 m, drawn/solid 3.293/5.045 2.982/4.042 2.539/2.077 3.797/2.077 5.306/2.077 3.797/2.077 2.539/2.077 2.982/4.042 -> FAIL
[mag_trapper leader rolling contact] worst 3.921 m, drawn/solid 4.009/6.296 3.615/4.780 3.042/2.398 3.825/2.398 6.319/2.398 3.825/2.398 3.042/2.398 3.615/4.780 -> FAIL
[hooker crew rolling contact] worst 1.844 m, drawn/solid 2.635/1.879 2.503/1.879 2.042/1.879 2.431/1.879 3.724/1.879 2.431/1.879 2.042/2.297 2.780/1.879 -> FAIL
[hooker leader rolling contact] worst 1.931 m, drawn/solid 3.371/2.262 3.368/2.262 2.468/2.262 3.152/2.262 4.192/2.262 3.152/2.262 2.334/2.793 3.378/2.262 -> FAIL
[drill_crew crew rolling contact] worst 1.378 m, drawn/solid 2.714/2.429 3.040/3.048 2.383/2.497 2.914/3.400 6.694/5.316 2.914/3.400 2.383/2.497 3.040/3.048 -> FAIL
[drill_crew leader rolling contact] worst 3.543 m, drawn/solid 3.246/2.835 3.779/3.667 2.712/2.925 3.612/4.093 8.358/4.815 3.612/4.093 2.712/2.925 3.779/3.667 -> FAIL
[prop_crew crew rolling contact] worst 0.283 m, drawn/solid 1.820/1.958 2.541/5.606 2.143/1.994 2.675/2.391 1.820/1.996 2.675/2.391 2.143/1.994 2.541/5.606 -> FAIL
[prop_crew leader rolling contact] worst 0.487 m, drawn/solid 2.097/2.189 3.075/6.674 2.517/2.244 3.226/2.739 2.097/2.244 3.226/2.739 2.517/2.244 3.075/6.674 -> FAIL
```

### a8c9dc8bd3 machine_bodies: RED
`machine_bodies_test: FAIL (2 of 220 checks)` · exit 1 · 356 s · SCRIPT ERROR lines: 0
```
[the nearest 12 of 28 are drawn whole]  -> FAIL
[all of them take up a new pose within a second] 1 stood frozen -> FAIL
```

### a8c9dc8bd3 trough_wreck: RED
`trough_wreck_test: FAIL (1 of 162 checks)` · exit 1 · 141 s · SCRIPT ERROR lines: 0
```
[span 9 half 1, 25 m/s: no piece of the trough stops the ball] ["Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body", "Footings_Span10_Body"] -> FAIL
```
