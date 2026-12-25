import not clean

(Second import pass ended with SIGABRT; all 4939 import records have their output files. No import mark written.)

# Falling machine lets the ball through: test run on 211d8e169

IN PROGRESS. Test only, nothing repaired. The native crowd library `horde_stepper` does not load here (GLIBC_2.43 missing), so crowd code runs on the slower script path.

Runs recorded: 13. Red: 5.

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
| f-b0-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=0 --place=open --hz=90` | NO RESULT LINE:  | 0 | 0 |
| f-b1-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=1 --place=open --hz=90` | NO RESULT LINE:  | 0 | 0 |
| f-b2-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=2 --place=open --hz=90` | NO RESULT LINE:  | 0 | 0 |
| f-b3-open-90 | machine_falls_on_ball | `--fixed-fps 60 -- --full --each-case --body=3 --place=open --hz=90` | NO RESULT LINE:  | 0 | 0 |

## Failing lines

### f-b4-open-60
```
[60 Hz, open, ball at 0 m/s, plated_brute  false: the ball goes on as if it were alone] 0.84 m/s and 0.06 m off -> FAIL
-- cases past a limit:
CASE 60 open 0 m/s ["plated_brute", "", false] drop=3.0 side=(0.0, 1.3) deepest=-1.00 push=0.84 stray=0.06 held=0.15
```

### f-b0-open-90
```
```

### f-b1-open-90
```
```

### f-b2-open-90
```
```

### f-b3-open-90
```
```

