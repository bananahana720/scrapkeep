import not clean

(Second import pass ended with SIGABRT; all 4939 import records have their output files. No import mark written.)

# Falling machine lets the ball through: test run on 211d8e169

IN PROGRESS. Test only, nothing repaired. The native crowd library `horde_stepper` does not load here (GLIBC_2.43 missing), so crowd code runs on the slower script path.

Runs recorded: 57. Red: 11.

Body numbers: 0 chaser, 1 chaser (leads a pack), 2 chaser plated, 3 hooker, 4 plated_brute, 5 plated_brute (leads a pack), 6 ballast_heavy, 7 mag_trapper, 8 drill_crew.

| run | test | options | result line | s | SCRIPT ERROR |
|---|---|---|---|---|---|
| f-b0-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 54 | 0 |
| f-b1-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 52 | 0 |
| f-b2-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 55 | 0 |
| f-b3-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 57 | 0 |
| f-b4-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=open --hz=60` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 54 | 0 |
| f-b5-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 68 | 0 |
| f-b6-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 65 | 0 |
| f-b7-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 69 | 0 |
| f-b8-open-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=open --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 68 | 0 |
| f-b0-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=open --hz=90` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 87 | 0 |
| f-b1-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=open --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 89 | 0 |
| f-b2-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=open --hz=90` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 85 | 0 |
| f-b3-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=open --hz=90` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 91 | 0 |
| f-b4-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=open --hz=90` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 84 | 0 |
| f-b5-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=open --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 77 | 0 |
| f-b6-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=open --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 85 | 0 |
| f-b7-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=open --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 82 | 0 |
| f-b8-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=open --hz=90` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 91 | 0 |
| f-b0-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 88 | 0 |
| f-b1-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 90 | 0 |
| f-b2-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 90 | 0 |
| f-b3-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 90 | 0 |
| f-b4-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 90 | 0 |
| f-b5-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 92 | 0 |
| f-b6-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 93 | 0 |
| f-b7-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 91 | 0 |
| f-b8-deck-60 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=deck --hz=60` | machine_falls_on_ball_test: PASS (6 checks) | 91 | 0 |
| f-b0-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=open --hz=120` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 95 | 0 |
| f-b1-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=open --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 100 | 0 |
| f-b2-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=open --hz=120` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 91 | 0 |
| f-b3-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=open --hz=120` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 92 | 0 |
| f-b4-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=open --hz=120` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 95 | 0 |
| f-b5-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=open --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 95 | 0 |
| f-b6-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=open --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 91 | 0 |
| f-b7-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=open --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 89 | 0 |
| f-b8-open-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=open --hz=120` | machine_falls_on_ball_test: FAIL (1 of 6 checks) | 91 | 0 |
| f-b0-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 87 | 0 |
| f-b1-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 95 | 0 |
| f-b2-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 95 | 0 |
| f-b3-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 97 | 0 |
| f-b4-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 91 | 0 |
| f-b5-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 96 | 0 |
| f-b6-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 96 | 0 |
| f-b7-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 95 | 0 |
| f-b8-deck-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=deck --hz=90` | machine_falls_on_ball_test: PASS (6 checks) | 95 | 0 |
| f-b0-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 76 | 0 |
| f-b1-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 86 | 0 |
| f-b2-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 87 | 0 |
| f-b3-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 84 | 0 |
| f-b4-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=4 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 97 | 0 |
| f-b5-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=5 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 100 | 0 |
| f-b6-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=6 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 100 | 0 |
| f-b7-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=7 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 97 | 0 |
| f-b8-deck-120 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=8 --place=deck --hz=120` | machine_falls_on_ball_test: PASS (6 checks) | 105 | 0 |
| o-60 | machine_on_ball | `--fixed-fps 60 -- --hz=60` | machine_on_ball_test: PASS (24 checks) | 96 | 0 |
| o-90 | machine_on_ball | `--fixed-fps 60 -- --hz=90` | machine_on_ball_test: PASS (24 checks) | 100 | 0 |
| o-120 | machine_on_ball | `--fixed-fps 60 -- --hz=120` | machine_on_ball_test: PASS (24 checks) | 103 | 0 |

## Failing lines

### f-b4-open-60
```
[60 Hz, open, ball at 0 m/s, plated_brute  false: the ball goes on as if it were alone] 0.84 m/s and 0.06 m off -> FAIL
-- cases past a limit:
CASE 60 open 0 m/s ["plated_brute", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.06 held=0.15
```

### f-b0-open-90
```
[90 Hz, open, ball at 0 m/s, chaser  false: the ball goes on as if it were alone] 0.79 m/s and 0.01 m off -> FAIL
-- cases past a limit:
CASE 90 open 0 m/s ["chaser", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.79 stray=0.01 held=0.18
```

### f-b2-open-90
```
[90 Hz, open, ball at 0 m/s, chaser plated false: the ball goes on as if it were alone] 0.79 m/s and 0.01 m off -> FAIL
-- cases past a limit:
CASE 90 open 0 m/s ["chaser", "plated", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.79 stray=0.01 held=0.18
```

### f-b3-open-90
```
[90 Hz, open, ball at 0 m/s, hooker  false: the ball goes on as if it were alone] 0.84 m/s and 0.06 m off -> FAIL
-- cases past a limit:
CASE 90 open 0 m/s ["hooker", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.06 held=0.12
```

### f-b4-open-90
```
[90 Hz, open, ball at 0 m/s, plated_brute  false: the ball goes on as if it were alone] 0.84 m/s and 0.06 m off -> FAIL
-- cases past a limit:
CASE 90 open 0 m/s ["plated_brute", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.06 held=0.14
```

### f-b8-open-90
```
[90 Hz, open, ball at 0 m/s, drill_crew  false: the ball goes on as if it were alone] 0.66 m/s and 0.12 m off -> FAIL
-- cases past a limit:
CASE 90 open 0 m/s ["drill_crew", "", false] drop=0.6 side=(0.0, 1.3) deepest=-1.00 push=0.66 stray=0.12 held=0.17
```

### f-b0-open-120
```
[120 Hz, open, ball at 0 m/s, chaser  false: the ball goes on as if it were alone] 0.84 m/s and 0.01 m off -> FAIL
-- cases past a limit:
CASE 120 open 0 m/s ["chaser", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.01 held=0.17
```

### f-b2-open-120
```
[120 Hz, open, ball at 0 m/s, chaser plated false: the ball goes on as if it were alone] 0.84 m/s and 0.01 m off -> FAIL
-- cases past a limit:
CASE 120 open 0 m/s ["chaser", "plated", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.01 held=0.17
```

### f-b3-open-120
```
[120 Hz, open, ball at 0 m/s, hooker  false: the ball goes on as if it were alone] 0.84 m/s and 0.08 m off -> FAIL
-- cases past a limit:
CASE 120 open 0 m/s ["hooker", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.08 held=0.12
```

### f-b4-open-120
```
[120 Hz, open, ball at 0 m/s, plated_brute  false: the ball goes on as if it were alone] 0.84 m/s and 0.05 m off -> FAIL
-- cases past a limit:
CASE 120 open 0 m/s ["plated_brute", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.05 held=0.14
```

### f-b8-open-120
```
[120 Hz, open, ball at 0 m/s, drill_crew  false: the ball goes on as if it were alone] 0.84 m/s and 0.07 m off -> FAIL
-- cases past a limit:
CASE 120 open 0 m/s ["drill_crew", "", false] drop=0.6 side=(0.0, 1.3) deepest=-1.00 push=0.67 stray=0.07 held=0.17
CASE 120 open 0 m/s ["drill_crew", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.02 held=0.18
```

