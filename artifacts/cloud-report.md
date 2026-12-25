import not clean

(Second pass crashed on both trees; all 4939 files are there.)

# Falling machine lets the ball through: test run on 211d8e169

Test only, nothing repaired. 67 runs on the commit, 3 on 481194cc5f. For a player: a falling machine does not press the ball underground; in one case it still nudges it.

**The ball stays up:** in 54 falling-machine runs (864 cases) it never went under the ground, and no body held it a second or more.

**Red:** `machine_falls_on_ball --full`: 43 pass, 11 fail one check, "the ball goes on as if it were alone". Always a resting ball on open ground with the machine landing 1.3 m off it, side=(0.0, 1.3): pushed 0.66 to 0.84 m/s, limit 0.50. Bodies 0, 2, 3, 4, 8 at 90 and 120 Hz; body 4 also at 60. All deck runs pass. The default run (no `--full`) skips that offset.

**`machine_on_ball`:** PASS (24 checks) at 60, 90, 120.

**Other ten:** 7 pass. 3 red with identical failing lines on 481194cc5f, so not from this commit:
- `enemy_contact_fit`: 14 of 223, all "rolling contact"
- `machine_bodies`: 2 of 220 (drawn whole, new pose within a second)
- `cable_crew`: 53 checks pass, one SCRIPT ERROR (`energy` on null, test line 173)

**Not proven:** whether that push happens without this commit (the falling test was not run on the old one). The native crowd library did not load (GLIBC_2.43), so the slower script path ran. No screen: someone should watch a machine land just beside a resting ball.

**Open:** is that nudge a fault, or is the limit too tight there?

Table: 70 runs (rows starting base- are 481194cc5f). Red rows: 17.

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
| l-enemy_contact_fit | enemy_contact_fit | `none` | enemy_contact_fit_test: FAIL (14 of 223 checks) | 80 | 0 |
| l-machine_bodies | machine_bodies | `none` | machine_bodies_test: FAIL (2 of 220 checks) | 435 | 0 |
| l-ball_inside_body | ball_inside_body | `none` | ball_inside_body_test: PASS (10 checks) | 79 | 0 |
| l-contact_order | contact_order | `none` | contact_order_test: PASS | 75 | 0 |
| l-cable_crew | cable_crew | `--fixed-fps 90` | cable_crew_test: PASS (53 checks) | 114 | 1 |
| l-rogue_fisher | rogue_fisher | `none` | rogue_fisher_test: PASS | 74 | 0 |
| l-hung_machine | hung_machine | `none` | hung_machine_test: PASS (57 checks) | 20 | 0 |
| l-boss_momentum | boss_momentum | `none` | boss_momentum_test: PASS | 132 | 0 |
| l-miniboss_leap | miniboss_leap | `none` | miniboss_leap_test: PASS (73 checks) | 8 | 0 |
| l-camp_work | camp_work | `none` | camp_work_test: PASS (192 checks) | 294 | 0 |
| base-enemy_contact_fit | enemy_contact_fit @481194cc5f | `none` | enemy_contact_fit_test: FAIL (14 of 223 checks) | 51 | 0 |
| base-machine_bodies | machine_bodies @481194cc5f | `none` | machine_bodies_test: FAIL (2 of 220 checks) | 374 | 0 |
| base-cable_crew | cable_crew @481194cc5f | `--fixed-fps 90` | cable_crew_test: PASS (53 checks) | 92 | 1 |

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

### l-enemy_contact_fit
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

### l-machine_bodies
```
[the nearest 12 of 28 are drawn whole]  -> FAIL
[all of them take up a new pose within a second] 1 stood frozen -> FAIL
```

### l-cable_crew
```
SCRIPT ERROR: Attempt to call function 'energy' in base 'null instance' on a null instance.
          at: _towed (res://tests/cable_crew_test.gd:173)
```

### base-enemy_contact_fit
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

### base-machine_bodies
```
[the nearest 12 of 28 are drawn whole]  -> FAIL
[all of them take up a new pose within a second] 1 stood frozen -> FAIL
```

### base-cable_crew
```
SCRIPT ERROR: Attempt to call function 'energy' in base 'null instance' on a null instance.
          at: _towed (res://tests/cable_crew_test.gd:173)
```

## Skip / xfail lines

### l-ball_inside_body
```
SKIP control Fin.L
SKIP control Fin.R
```

### l-rogue_fisher
```
SKIP control Fin.L
SKIP control Fin.R
```

