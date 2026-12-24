import not clean

All four steps ran: 72 runs, every one exit 0 with 0 script errors, 72 complete RING lines. Failing import line, first checkout only: `the second import was not clean (exit SIGABRT); no stamp written`. It had 4964 imported files; I did not repeat it. The two other checkouts imported in 1 pass.

**Changed:** nothing for a player. For a builder: four result files, unedited, in `artifacts/cloud-runs/results/`. No game file, test or `run.sh` changed.

**Commit:** `fd1abc2ac` (last results) on `claude/enemy-hits-ring`.

**Checks:** `sketch-lint pass: 0 findings`; `Node architecture checks passed: 330 JS/MJS files`. No tests and no `sketch:load` run, since no game file or test changed.

**States:** trunk = `160ed9cd83`, standing = `544609b4ec`, both = the branch head (game as at `0938ce5c19`).

**Reading the table:** at 10 m/s the script also starts each seed 45° × seed round the ring. "Health taken" could mean two fields, so both are shown: `health` (player) and `took` (machines). Some trunk 14 m/s runs print very large player values with `heat_cook_off`; copied as printed.

**Not proven:** the native `horde_stepper` library did not load in any of the 72 runs (`GLIBC_2.43' not found`), so the slower script path ran. Nothing was seen on a screen.

**Open:** nothing from this job.

| state | pace | seed | hits | glances | attacks | per machine-second | beaten (s) | rams | player health lost | machine health taken | air |
|---|---|---|---|---|---|---|---|---|---|---|---|
| trunk | 10 | 1 | chaser 1 | 0 | 8 | 0.46 | 4/4: 1.9, 2.6, 6.2, 6.7 | 8 | 10.0 | 186 | 0% |
| trunk | 10 | 2 | 0 | 0 | 7 | 0.43 | 4/4: 0.8, 1.2, 6.7, 7.5 | 8 | 0.0 | 186 | 0% |
| trunk | 10 | 3 | chaser 2 | 0 | 7 | 0.44 | 4/4: 1.2, 1.9, 4.5, 8.0 | 8 | 20.0 | 186 | 0% |
| trunk | 10 | 4 | chaser 1 | 0 | 13 | 0.43 | 4/4: 5.4, 6.0, 7.4, 11.6 | 8 | 10.0 | 186 | 0% |
| trunk | 10 | 5 | 0 | 0 | 12 | 0.40 | 4/4: 4.7, 7.1, 7.6, 10.8 | 9 | 0.0 | 186 | 0% |
| trunk | 10 | 6 | chaser 1 | 0 | 8 | 0.42 | 4/4: 1.4, 4.0, 6.6, 7.2 | 8 | 10.0 | 186 | 0% |
| trunk | 10 | 7 | 0 | 0 | 9 | 0.43 | 4/4: 0.9, 3.3, 6.6, 10.2 | 8 | 0.0 | 186 | 0% |
| trunk | 10 | 8 | 0 | 0 | 12 | 0.43 | 4/4: 2.6, 7.5, 8.7, 9.2 | 9 | 0.0 | 186 | 0% |
| trunk | 14 | 1 | heat_cook_off 3 | 0 | 26 | 0.30 | 4/4: 2.1, 12.0, 19.9, 54.1 | 8 | 29999.7 | 186 | 0% |
| trunk | 14 | 2 | heat_cook_off 4 | 0 | 30 | 0.29 | 3/4: 2.1, 20.0, 20.3 | 7 | 40.0 | 139 | 0% |
| trunk | 14 | 3 | heat_cook_off 6 | chaser lunge 1 | 53 | 0.33 | 2/4: 2.1, 38.5 | 6 | 59999.4 | 104 | 0% |
| trunk | 14 | 4 | heat_cook_off 7 | 0 | 60 | 0.33 | 1/4: 2.1 | 4 | 69999.3 | 45 | 0% |
| trunk | 14 | 5 | heat_cook_off 4 | 0 | 33 | 0.33 | 4/4: 2.1, 28.0, 28.4, 41.9 | 8 | 39999.6 | 186 | 0% |
| trunk | 14 | 6 | heat_cook_off 3 | 0 | 24 | 0.31 | 4/4: 2.1, 12.0, 19.9, 44.2 | 8 | 30.0 | 186 | 0% |
| trunk | 14 | 7 | heat_cook_off 5 | 0 | 54 | 0.33 | 2/4: 2.1, 41.9 | 6 | 40009.6 | 95 | 0% |
| trunk | 14 | 8 | heat_cook_off 3 | 0 | 43 | 0.31 | 3/4: 2.1, 33.9, 41.7 | 8 | 29999.7 | 141 | 0% |
| trunk | 22 | 1 | 0 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 7 | 0.0 | 186 | 0% |
| trunk | 22 | 2 | heat_cook_off 1 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 6 | 10.0 | 186 | 0% |
| trunk | 22 | 3 | 0 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 7 | 0.0 | 186 | 0% |
| trunk | 22 | 4 | heat_cook_off 1 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 6 | 10.0 | 186 | 0% |
| trunk | 22 | 5 | 0 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 7 | 0.0 | 186 | 0% |
| trunk | 22 | 6 | heat_cook_off 1 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.1 | 5 | 10.0 | 186 | 0% |
| trunk | 22 | 7 | heat_cook_off 1 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.1 | 5 | 10.0 | 186 | 0% |
| trunk | 22 | 8 | 0 | 0 | 9 | 0.45 | 4/4: 1.9, 3.7, 5.1, 9.2 | 7 | 0.0 | 186 | 0% |
| standing | 10 | 1 | 0 | 0 | 2 | 0.01 | 1/4: 1.8 | 1 | 0.0 | 42 | 0% |
| standing | 10 | 2 | 0 | 0 | 1 | 0.01 | 1/4: 1.1 | 1 | 0.0 | 42 | 0% |
| standing | 10 | 3 | 0 | 0 | 1 | 0.01 | 2/4: 1.1, 1.4 | 2 | 0.0 | 90 | 0% |
| standing | 10 | 4 | chaser 1, lobber 1 | 0 | 4 | 0.02 | 1/4: 5.4 | 1 | 20.0 | 42 | 0% |
| standing | 10 | 5 | chaser 1, lobber 1 | 0 | 3 | 0.02 | 1/4: 4.7 | 1 | 20.0 | 42 | 0% |
| standing | 10 | 6 | lobber 1 | 0 | 2 | 0.02 | 2/4: 1.1, 4.0 | 2 | 10.0 | 90 | 0% |
| standing | 10 | 7 | lobber 1 | 0 | 2 | 0.02 | 2/4: 0.9, 3.3 | 2 | 10.0 | 90 | 0% |
| standing | 10 | 8 | 0 | 0 | 2 | 0.01 | 1/4: 2.5 | 1 | 0.0 | 42 | 0% |
| standing | 14 | 1 | 0 | chaser lunge 3 | 8 | 0.25 | 4/4: 2.1, 8.6, 9.8, 11.7 | 4 | 0.0 | 186 | 0% |
| standing | 14 | 2 | 0 | chaser lunge 3 | 8 | 0.25 | 4/4: 2.1, 8.6, 9.8, 11.6 | 4 | 0.0 | 186 | 0% |
| standing | 14 | 3 | 0 | chaser lunge 3 | 8 | 0.25 | 4/4: 2.1, 8.6, 9.8, 11.7 | 4 | 0.0 | 186 | 0% |
| standing | 14 | 4 | chaser 1 | chaser lunge 2 | 8 | 0.23 | 4/4: 2.1, 9.5, 10.7, 12.6 | 4 | 10.0 | 186 | 0% |
| standing | 14 | 5 | chaser 2 | chaser lunge 1 | 8 | 0.23 | 4/4: 2.1, 9.5, 10.7, 12.6 | 4 | 20.0 | 186 | 0% |
| standing | 14 | 6 | 0 | chaser lunge 3 | 8 | 0.25 | 4/4: 2.1, 8.6, 9.8, 11.7 | 4 | 0.0 | 186 | 0% |
| standing | 14 | 7 | chaser 1 | chaser lunge 3 | 10 | 0.21 | 4/4: 2.1, 9.7, 12.9, 22.4 | 4 | 10.0 | 186 | 0% |
| standing | 14 | 8 | chaser 1 | chaser lunge 2 | 8 | 0.23 | 4/4: 2.1, 9.5, 10.7, 12.6 | 4 | 10.0 | 186 | 0% |
| standing | 22 | 1 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.4, 8.8 | 3 | 0.0 | 138 | 0% |
| standing | 22 | 2 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.8, 8.8 | 3 | 0.0 | 138 | 0% |
| standing | 22 | 3 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.8, 8.8 | 3 | 0.0 | 138 | 0% |
| standing | 22 | 4 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 8.8 | 2 | 0.0 | 90 | 0% |
| standing | 22 | 5 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 9.2 | 2 | 0.0 | 90 | 0% |
| standing | 22 | 6 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.4, 8.7 | 3 | 0.0 | 138 | 0% |
| standing | 22 | 7 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.8, 8.7 | 3 | 0.0 | 138 | 0% |
| standing | 22 | 8 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 6.8, 8.8 | 3 | 0.0 | 138 | 0% |
| both | 10 | 1 | chaser 1 | 0 | 3 | 0.02 | 1/4: 1.8 | 1 | 10.0 | 42 | 0% |
| both | 10 | 2 | 0 | 0 | 1 | 0.01 | 1/4: 1.1 | 1 | 0.0 | 42 | 0% |
| both | 10 | 3 | 0 | 0 | 1 | 0.01 | 2/4: 1.1, 1.4 | 2 | 0.0 | 90 | 0% |
| both | 10 | 4 | chaser 1, lobber 1 | 0 | 4 | 0.02 | 1/4: 5.4 | 1 | 20.0 | 42 | 0% |
| both | 10 | 5 | chaser 1, lobber 1 | 0 | 3 | 0.02 | 1/4: 4.7 | 1 | 20.0 | 42 | 0% |
| both | 10 | 6 | lobber 1 | 0 | 2 | 0.02 | 2/4: 1.1, 4.0 | 2 | 10.0 | 90 | 0% |
| both | 10 | 7 | chaser 1, lobber 1 | 0 | 3 | 0.02 | 2/4: 0.9, 3.3 | 2 | 20.0 | 90 | 0% |
| both | 10 | 8 | 0 | 0 | 2 | 0.01 | 1/4: 2.5 | 1 | 0.0 | 42 | 0% |
| both | 14 | 1 | chaser 1 | chaser lunge 3 | 8 | 0.21 | 4/4: 2.1, 9.0, 12.1, 14.8 | 4 | 10.0 | 186 | 0% |
| both | 14 | 2 | 0 | chaser lunge 3 | 7 | 0.23 | 4/4: 2.1, 7.6, 8.8, 11.9 | 4 | 0.0 | 186 | 0% |
| both | 14 | 3 | 0 | chaser lunge 4 | 8 | 0.21 | 4/4: 2.1, 9.0, 11.9, 14.6 | 4 | 0.0 | 186 | 0% |
| both | 14 | 4 | 0 | chaser lunge 4 | 8 | 0.21 | 4/4: 2.1, 8.9, 11.9, 14.6 | 4 | 0.0 | 186 | 0% |
| both | 14 | 5 | 0 | chaser lunge 3 | 7 | 0.23 | 4/4: 2.1, 7.6, 8.9, 11.9 | 4 | 0.0 | 186 | 0% |
| both | 14 | 6 | chaser 1 | chaser lunge 2 | 7 | 0.23 | 4/4: 2.1, 7.6, 8.9, 11.9 | 4 | 10.0 | 186 | 0% |
| both | 14 | 7 | chaser 1 | chaser lunge 2 | 7 | 0.23 | 4/4: 2.1, 7.6, 8.9, 11.9 | 4 | 10.0 | 186 | 0% |
| both | 14 | 8 | 0 | chaser lunge 4 | 8 | 0.21 | 4/4: 2.1, 8.9, 11.9, 14.6 | 4 | 0.0 | 186 | 0% |
| both | 22 | 1 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 4.9 | 2 | 0.0 | 90 | 0% |
| both | 22 | 2 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 4.9, 9.7 | 3 | 0.0 | 138 | 0% |
| both | 22 | 3 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 4.9, 9.7 | 3 | 0.0 | 138 | 0% |
| both | 22 | 4 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 4.9, 9.7 | 3 | 0.0 | 138 | 0% |
| both | 22 | 5 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 4.9 | 2 | 0.0 | 90 | 0% |
| both | 22 | 6 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 4.9 | 2 | 0.0 | 90 | 0% |
| both | 22 | 7 | 0 | chaser lunge 1 | 3 | 0.02 | 2/4: 1.9, 4.9 | 2 | 0.0 | 90 | 0% |
| both | 22 | 8 | 0 | chaser lunge 2 | 4 | 0.05 | 3/4: 1.9, 4.9, 9.7 | 3 | 0.0 | 138 | 0% |
