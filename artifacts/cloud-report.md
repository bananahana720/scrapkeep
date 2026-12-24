import not clean (both trees): "the second import was not clean (exit SIGABRT); no stamp written"

# Ball fair ring

Measurement only: no game file or test changed. "mine" is def77363, "control" is accca08c. All 32 games finished with exit 0; no script error or contact-watch line.

Per game, mean of 8 seeds:

| pace | side | beaten | machine hits | glances | heat hits |
|---|---|---|---|---|---|
| 14 m/s | mine | 4.00 | 0.00 | 3.00 | 0.00 |
| 14 m/s | control | 3.75 | 1.00 | 0.00 | 0.00 |
| 22 m/s | mine | 4.00 | 0.00 | 1.12 | 0.00 |
| 22 m/s | control | 4.00 | 0.00 | 0.00 | 0.50 |

At 14 m/s the control takes one chaser hit in every game; mine takes none and has three glancing chaser lunges. At 22 m/s neither side takes a machine hit.

Test (control tree only): `chaser_lobber_plated_brute_hooker_secondary_test: PASS (21 checks)`. The script does not record its exit code.

Not proven:
- The native `horde_stepper` library did not load, so crowds ran the slower script path.
- Mine at 14 m/s gave only 6 distinct event logs from 8 seeds, so the seeds are not fully independent samples.
- The table counts contacts, not speed lost. Feel and picture need somebody with a screen.

Notes: lint and node-arch ran after the measurement, not before the first commit, to keep the run alone; both passed. The untracked `zz_ring.gd` copies were removed afterwards.

## result.txt

```
control 14 1 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 2 beaten 3 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 3 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 4 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 5 beaten 3 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 6 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 7 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 14 8 beaten 4 hits 1 glances 0 heat 0 {'chaser': 1} {} 
control 22 1 beaten 4 hits 0 glances 0 heat 0 {} {} 
control 22 2 beaten 4 hits 0 glances 0 heat 1 {'heat_cook_off': 1} {} 
control 22 3 beaten 4 hits 0 glances 0 heat 0 {} {} 
control 22 4 beaten 4 hits 0 glances 0 heat 1 {'heat_cook_off': 1} {} 
control 22 5 beaten 4 hits 0 glances 0 heat 0 {} {} 
control 22 6 beaten 4 hits 0 glances 0 heat 1 {'heat_cook_off': 1} {} 
control 22 7 beaten 4 hits 0 glances 0 heat 1 {'heat_cook_off': 1} {} 
control 22 8 beaten 4 hits 0 glances 0 heat 0 {} {} 
mine 14 1 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 2 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 3 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 4 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 5 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 6 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 7 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 14 8 beaten 4 hits 0 glances 3 heat 0 {} {'chaser lunge': 3} 
mine 22 1 beaten 4 hits 0 glances 2 heat 0 {} {'chaser lunge': 2} 
mine 22 2 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 3 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 4 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 5 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 6 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 7 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
mine 22 8 beaten 4 hits 0 glances 1 heat 0 {} {'chaser lunge': 1} 
MEAN 14 control n=8 beaten 3.75 (3 to 4), hits 1.00 (1 to 1), glances 0.00 (0 to 0), heat 0.00 (0 to 0)
MEAN 14 mine n=8 beaten 4.00 (4 to 4), hits 0.00 (0 to 0), glances 3.00 (3 to 3), heat 0.00 (0 to 0)
MEAN 22 control n=8 beaten 4.00 (4 to 4), hits 0.00 (0 to 0), glances 0.00 (0 to 0), heat 0.50 (0 to 1)
MEAN 22 mine n=8 beaten 4.00 (4 to 4), hits 0.00 (0 to 0), glances 1.12 (1 to 2), heat 0.00 (0 to 0)
== the brute's test on the control
chaser_lobber_plated_brute_hooker_secondary_test: PASS (21 checks)
```

## exits.txt

```
control-14-1 exit 0
mine-22-1 exit 0
mine-14-1 exit 0
control-22-1 exit 0
mine-14-2 exit 0
control-14-2 exit 0
mine-22-2 exit 0
control-22-2 exit 0
mine-14-3 exit 0
mine-22-3 exit 0
control-14-3 exit 0
control-22-3 exit 0
mine-14-4 exit 0
control-14-4 exit 0
mine-22-4 exit 0
control-22-4 exit 0
mine-14-5 exit 0
control-14-5 exit 0
control-22-5 exit 0
mine-22-5 exit 0
mine-14-6 exit 0
mine-22-6 exit 0
control-14-6 exit 0
control-22-6 exit 0
mine-14-7 exit 0
control-14-7 exit 0
mine-22-7 exit 0
control-22-7 exit 0
mine-14-8 exit 0
control-14-8 exit 0
mine-22-8 exit 0
control-22-8 exit 0
```
